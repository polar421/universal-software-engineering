---
title: "GPU and accelerator languages: CUDA, HIP, SYCL, OpenCL, ISPC, eBPF and shaders"
topic: "languages/families/gpu-and-accelerator"
scope: "How accelerator programming models differ, how to build and debug a kernel, and when to use CUDA, HIP, SYCL, OpenCL, ISPC, eBPF or a shading language"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.nvidia.com/cuda/cuda-c-programming-guide/index.html
  - https://rocm.docs.amd.com/projects/HIP/en/latest/
  - https://registry.khronos.org/SYCL/
  - https://registry.khronos.org/OpenCL/
  - https://ispc.github.io/
  - https://docs.ebpf.io/
  - https://www.w3.org/TR/WGSL/
related:
  - references/application-types/games/graphics-apis.md
  - references/languages/cpp/cpp.md
  - references/engineering/performance/performance.md
---

# GPU and accelerator languages

Accelerator programming is not one language family. CUDA C++ and HIP expose a
GPU programming model directly; SYCL and OpenCL describe kernels and buffers
portably; ISPC vectorizes CPU lanes; eBPF runs verified programs in the Linux
kernel; shading languages describe graphics or compute pipelines inside a GPU
API. Choosing the wrong model costs more than choosing the wrong syntax.

This page covers the models, toolchains, memory rules and debugging paths. The
graphics pipeline itself, swapchains and render passes are in
`references/application-types/games/graphics-apis.md`; CPU profiling is in
`references/engineering/performance/performance.md`.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The accelerator model](#the-accelerator-model)
- [CUDA C++](#cuda-c)
- [HIP](#hip)
- [SYCL](#sycl)
- [OpenCL C](#opencl-c)
- [ISPC: CPU SIMD, not GPU](#ispc-cpu-simd-not-gpu)
- [eBPF C](#ebpf-c)
- [Shading languages](#shading-languages)
- [Portability matrix](#portability-matrix)
- [Performance rules](#performance-rules)
- [Debugging and profiling](#debugging-and-profiling)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Moving a hot numerical, image, audio or simulation kernel to a GPU.
- Choosing between vendor-native CUDA and portable SYCL/OpenCL.
- Porting CUDA to AMD or Intel hardware.
- Adding a compute shader to a graphics application.
- Writing a safe eBPF observability or networking program.
- Diagnosing "it runs on my GPU but not the CI machine".

Read `references/application-types/games/graphics-apis.md` when the question is Vulkan, D3D, Metal,
WebGPU or render-pipeline architecture rather than kernel language choice.

## The accelerator model

A GPU is a throughput machine: thousands of threads grouped into warps (NVIDIA)
or wavefronts (AMD), each with access to a memory hierarchy.

| Memory | Scope | Latency / size | Rule |
| --- | --- | --- | --- |
| Registers | Thread | Fastest, limited | Keep per-thread state small |
| Shared / local | Workgroup / block | Fast, tens of KB | Stage reused tiles; avoid bank conflicts |
| Global / device | Grid | Large, hundreds of GB/s | Coalesce accesses; avoid scattered reads |
| Constant | Grid, read-only | Cached | Small configuration values |
| Host | CPU | PCIe/NVLink transfer | Minimize round trips; overlap with compute |

A kernel launch has overhead. Thousands of tiny launches are slower than one
large launch with a good grid. A copy between host and device is often the
bottleneck; measure it separately.

**Occupancy** is the number of resident warps per SM. It is limited by registers,
shared memory, block size and hardware limits. Maximum occupancy is not always
fastest; a kernel with more registers per thread may still win by avoiding
recomputation.

## CUDA C++

CUDA extends C++ with `__global__` kernels, `__device__` functions, thread/block
indices and a runtime API. It is NVIDIA-only. The compiler is `nvcc`, which
splits host and device code and links against the CUDA runtime.

```cuda
#include <cstdio>

__global__ void add(const float* a, const float* b, float* out, int n) {
    int i = blockIdx.x * blockDim.x + threadIdx.x;
    if (i < n) out[i] = a[i] + b[i];
}

int main() {
    const int n = 1 << 20;
    const size_t bytes = n * sizeof(float);
    float *a, *b, *out;
    cudaMallocManaged(&a, bytes);
    cudaMallocManaged(&b, bytes);
    cudaMallocManaged(&out, bytes);
    for (int i = 0; i < n; ++i) { a[i] = 1.0f; b[i] = 2.0f; }
    add<<<(n + 255) / 256, 256>>>(a, b, out, n);
    cudaDeviceSynchronize();
    std::printf("%f\n", out[0]);
    cudaFree(a); cudaFree(b); cudaFree(out);
}
```

```bash
nvcc -O2 add.cu -o add
./add
```

- **Toolchain:** CUDA Toolkit (`nvcc`, runtime, libraries), a compatible host
  compiler, and a driver new enough for the toolkit. Check the toolkit/driver
  support matrix before upgrading either.
- **Memory:** `cudaMalloc` + `cudaMemcpy` is explicit; `cudaMallocManaged` is
  convenient but page-fault behaviour can hide transfer costs. Prefer explicit
  transfers for predictable performance.
- **Libraries:** cuBLAS, cuFFT, cuRAND, cuSPARSE, NCCL, Thrust and CUB. Use them
  before hand-writing a kernel.
- **Platforms:** Linux and Windows; WSL supports CUDA with a compatible driver.
  macOS is not a CUDA target.

## HIP

HIP is AMD's C++ runtime and language for portable GPU code. It deliberately
mirrors CUDA's programming model; `hipify` can translate many CUDA sources, but
translation is not a guarantee of performance or correctness.

```cpp
#include <hip/hip_runtime.h>

__global__ void add(const float* a, const float* b, float* out, int n) {
    int i = blockIdx.x * blockDim.x + threadIdx.x;
    if (i < n) out[i] = a[i] + b[i];
}

int main() {
    float *a, *b, *out;
    hipMallocManaged(&a, 1024 * sizeof(float));
    hipMallocManaged(&b, 1024 * sizeof(float));
    hipMallocManaged(&out, 1024 * sizeof(float));
    add<<<4, 256>>>(a, b, out, 1024);
    hipDeviceSynchronize();
    hipFree(a); hipFree(b); hipFree(out);
}
```

```bash
hipcc add.hip -o add
./add
```

- **Toolchain:** ROCm on Linux; HIP SDK on Windows for supported GPUs.
- **Portability:** HIP source can target AMD and, with the CUDA backend, NVIDIA.
  Performance tuning remains vendor-specific: wavefront size, cache and matrix
  instructions differ.
- **Libraries:** rocBLAS, rocFFT, rocSPARSE, MIOpen, RCCL. Map CUDA library calls
  deliberately rather than assuming one-to-one performance.

## SYCL

SYCL is a Khronos standard for C++ heterogeneous programming. A queue submits
kernels; buffers/accessors or USM (unified shared memory) move data; the
implementation targets CUDA, HIP, OpenCL or CPU backends depending on the
toolchain.

```cpp
#include <sycl/sycl.hpp>
#include <vector>

int main() {
    sycl::queue q;
    std::vector<float> a(1024, 1.0f), b(1024, 2.0f), out(1024);
    {
        sycl::buffer ba(a), bb(b), bo(out);
        q.submit([&](sycl::handler& h) {
            sycl::accessor aa(ba, h, sycl::read_only);
            sycl::accessor ab(bb, h, sycl::read_only);
            sycl::accessor ao(bo, h, sycl::write_only);
            h.parallel_for(1024, [=](sycl::id<1> i) {
                ao[i] = aa[i] + ab[i];
            });
        });
    }
    return out[0] == 3.0f ? 0 : 1;
}
```

```bash
# Implementation-dependent compiler:
icpx -fsycl add.cpp -o add
./add
```

- **Toolchain:** Intel oneAPI DPC++ (`icpx -fsycl`), AdaptiveCpp, or a vendor
  implementation. The backend determines which devices are available.
- **Portability:** Source portability is real; performance portability is not
  automatic. Test on each backend and inspect generated code.
- **Platforms:** Linux and Windows; CPU backends make CI possible without a GPU.

## OpenCL C

OpenCL is a Khronos standard with a C-based kernel language and a host API. It
runs on GPUs, CPUs, FPGAs and accelerators from multiple vendors. The API is
verbose and the ecosystem has fragmented around vendor SDKs, but it remains the
widest-reaching compute standard.

```c
__kernel void add(__global const float* a,
                  __global const float* b,
                  __global float* out,
                  const int n) {
    int i = get_global_id(0);
    if (i < n) out[i] = a[i] + b[i];
}
```

Host code creates a platform/device/context/queue, builds the program from
source or binary, allocates buffers, sets arguments and enqueues the kernel.
Use `clGetPlatformIDs`, `clGetDeviceIDs`, `clCreateContext`, `clCreateProgramWithSource`,
`clBuildProgram` and `clEnqueueNDRangeKernel`.

- **Toolchain:** vendor ICD loaders and headers, POCL for CPU, Intel oneAPI,
  NVIDIA's OpenCL support, AMD ROCm.
- **Debugging:** build with `-cl-opt-disable` and check the build log; use
  `clinfo` to see platforms and devices.
- **Platforms:** Linux, Windows, macOS (deprecated by Apple but still present on
  some systems). Test the actual ICD, not just compilation.

## ISPC: CPU SIMD, not GPU

ISPC compiles an SPMD program to CPU vector instructions. It is the right tool
when a scalar C loop is the bottleneck and you want portable AVX/NEON code
without intrinsics. It is not a GPU language.

```ispc
export void add(uniform float a[], uniform float b[],
                uniform float out[], uniform int n) {
  foreach (i = 0 ... n)
    out[i] = a[i] + b[i];
}
```

```bash
ispc --target=avx2-i32x8 add.ispc -o add.o
cc main.c add.o -o add
```

- **Targets:** query `ispc --help` for the exact target strings supported by the
  installed version. Different targets produce different binaries.
- **Use it after profiling.** If the loop is memory-bound, SIMD may not help;
  check bandwidth and cache behaviour first.

## eBPF C

eBPF programs are C-like functions compiled to BPF bytecode, verified by the
kernel, then attached to hooks (tracepoints, kprobes, XDP, tc, cgroups). They run
in a restricted virtual machine with bounded loops and no arbitrary kernel
calls. Use libbpf + CO-RE for portable tracing, or a higher-level tool such as
bpftrace for quick diagnostics.

```c
#include <linux/bpf.h>
#include <bpf/bpf_helpers.h>

SEC("tracepoint/syscalls/sys_enter_execve")
int on_execve(void *ctx) {
    bpf_printk("execve called\n");
    return 0;
}

char LICENSE[] SEC("license") = "GPL";
```

```bash
clang -O2 -g -target bpf -c trace.bpf.c -o trace.bpf.o
# Load with a libbpf-based loader or bpftool; inspect with bpftool prog list.
```

- **Toolchain:** clang with BPF target, libbpf, bpftool, kernel BTF
  (`/sys/kernel/btf/vmlinux`), and a kernel with the required helpers.
- **Safety:** the verifier rejects unsafe memory access and unbounded loops;
  "it compiles" is not "it loads". Check verifier logs.
- **Platforms:** Linux only. Windows has a different eBPF implementation and
  macOS does not provide the same interface.

## Shading languages

Shading languages run inside a graphics or compute pipeline, not as standalone
programs.

| Language | API / platform | Use |
| --- | --- | --- |
| GLSL | OpenGL, Vulkan (via SPIR-V) | Cross-platform graphics/compute |
| HLSL | Direct3D, some engines | Windows/Xbox graphics; compiled to DXIL |
| WGSL | WebGPU | Browser and native WebGPU compute/render |
| MSL | Metal | Apple GPUs |
| ShaderLab | Unity | Wraps HLSL/GLSL per platform |
| Slang | D3D/Vulkan/Metal/CUDA targets | Shader development with modules/generics |

```wgsl
@group(0) @binding(0) var<storage, read> a: array<f32>;
@group(0) @binding(1) var<storage, read> b: array<f32>;
@group(0) @binding(2) var<storage, read_write> out: array<f32>;

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let i = id.x;
  out[i] = a[i] + b[i];
}
```

A shader is compiled by the API/driver (or an offline compiler) and bound to a
pipeline. Debugging requires the graphics debugger for that API: RenderDoc for
Vulkan/OpenGL/D3D, PIX for D3D, Xcode's Metal debugger, and browser WebGPU
tooling.

## Portability matrix

| Model | NVIDIA | AMD | Intel | CPU | Apple | Browser | Kernel |
| --- | --- | --- | --- | --- | --- | --- | --- |
| CUDA C++ | Yes | No | No | No | No | No | No |
| HIP | Partial (CUDA backend) | Yes | Limited | No | No | No | No |
| SYCL | Via backend | Via backend | Yes | Yes | Limited | No | No |
| OpenCL C | Yes | Yes | Yes | Yes (POCL) | Deprecated | No | No |
| ISPC | CPU only | CPU only | CPU only | Yes | Yes | No | No |
| eBPF C | No | No | No | No | No | No | Linux |
| WGSL | Via WebGPU | Via WebGPU | Via WebGPU | Software | Via WebGPU | Yes | No |

"Supported" means the vendor or project documents a working backend. It does
not mean your kernel is fast or correct there.

## Performance rules

1. Measure the host baseline first. A GPU kernel that saves 2 ms but adds 3 ms
   of transfer is a loss.
2. Coalesce global-memory accesses so adjacent threads read adjacent addresses.
3. Reuse data in shared/local memory; do not re-read global memory per thread.
4. Avoid divergent branches within a warp/wavefront where the hot path matters.
5. Keep register and shared-memory use under control; check occupancy and spills.
6. Use vendor libraries for dense linear algebra, FFTs and reductions before
   writing your own.
7. Overlap transfer and compute with streams/queues only when the dependency
   graph allows it.
8. Benchmark on the target GPU and driver. Laptop, CI and data-centre GPUs are
   different machines.

## Debugging and profiling

- **CUDA:** `compute-sanitizer` for memory errors and races, Nsight Systems for
  timelines, Nsight Compute for kernel metrics, `cuda-gdb`.
- **HIP/ROCm:** `rocgdb`, `rocprof`, `omniperf`, `compute-sanitizer` where
  supported.
- **SYCL:** backend-specific tools; Intel Advisor/GPA, Nsight for CUDA backend.
- **OpenCL:** `clinfo`, vendor profilers, build logs, `-cl-opt-disable`.
- **ISPC:** inspect generated assembly (`--emit-asm`), compare vector widths,
  and verify with scalar reference code.
- **eBPF:** verifier logs, `bpftool prog dump xlated`, bpftrace for quick
  tracing.
- **Shaders:** RenderDoc/PIX frame captures, pipeline state, shader debuggers.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Kernel silently does nothing | Launch error not checked | Check every API return and `cudaGetLastError`/HIP equivalent |
| Wrong results on some GPUs | Race, missing synchronization or out-of-bounds | Sanitizer, bounds checks, deterministic reference |
| Slow after porting | Different warp size/cache or uncoalesced access | Profile on the target; retune block size and layout |
| Works in CI, fails on user GPU | Driver/toolkit mismatch or unsupported instruction | Check support matrix; compile for a compatible target |
| eBPF program rejected | Unbounded loop, invalid pointer or missing helper | Read verifier log; simplify and use CO-RE |
| Shader compiles but renders black | Binding/layout mismatch or missing barrier | Capture a frame; validate bind groups and pipeline layout |

## Verification

- Build the kernel for the exact target architecture you will ship.
- Run a CPU reference implementation against the same inputs.
- Run `compute-sanitizer` (or the vendor equivalent) in CI where a GPU is
  available.
- Record the driver, toolkit, GPU model and architecture in the test log.
- For shaders, capture a frame and inspect the pipeline, not just the compile
  result.
- If no GPU is available, label the result "compiled only" and do not claim
  runtime correctness.

## Sources

- CUDA C++ Programming Guide: <https://docs.nvidia.com/cuda/cuda-c-programming-guide/index.html>
- HIP documentation: <https://rocm.docs.amd.com/projects/HIP/en/latest/>
- SYCL specification: <https://registry.khronos.org/SYCL/>
- OpenCL: <https://registry.khronos.org/OpenCL/>
- ISPC: <https://ispc.github.io/>
- eBPF documentation: <https://docs.ebpf.io/>
- WGSL specification: <https://www.w3.org/TR/WGSL/>

## Related

- `references/application-types/games/graphics-apis.md` for render pipelines, Vulkan/D3D/Metal and
  presentation.
- `references/languages/cpp/cpp.md` for the C++ host code and ABI around kernels.
- `references/engineering/performance/performance.md` for measuring before and after.
