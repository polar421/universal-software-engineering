---
title: "Advanced graphics engineering: GPU execution, memory, synchronisation and profiling"
topic: "application-types/games/advanced-graphics"
scope: "How a GPU executes work, how explicit APIs manage memory and hazards, how to pace frames, and how to measure and debug a renderer in production"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.vulkan.org/spec/latest/chapters/synchronization.html
  - https://learn.microsoft.com/en-us/windows/win32/direct3d12/using-resource-barriers-to-synchronize-resource-states-in-direct3d-12
  - https://developer.apple.com/documentation/metal
  - https://www.w3.org/TR/webgpu/
  - https://registry.khronos.org/OpenGL/specs/gl/glspec46.core.pdf
  - https://renderdoc.org/docs/
  - https://docs.mesa3d.org/
related:
  - references/application-types/media/advanced-multimedia.md
  - references/engineering/performance/advanced-performance.md
  - references/application-types/games/graphics-apis.md
  - references/platforms/linux/advanced-linux-integration.md
---

# Advanced graphics engineering

A GPU renderer is a real-time distributed system on one board: the host records
commands, the front end schedules them, shader cores consume resources in order,
and a display engine presents under a deadline. The hard problems are rarely
shader arithmetic; they are residency, hazards, pipeline stalls, presentation
timing and adapter differences.

This page is Level 4 (specialist mastery) for graphics engineering. It assumes
the API material in `references/application-types/games/graphics-apis.md` and the accelerator
material in `references/languages/families/gpu-and-accelerator.md`; it owns what happens
when those choices meet a real frame deadline.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The GPU execution model](#the-gpu-execution-model)
- [Backend selection at engineering depth](#backend-selection-at-engineering-depth)
- [Device, surface and swapchain lifecycle](#device-surface-and-swapchain-lifecycle)
- [GPU memory engineering](#gpu-memory-engineering)
- [Pipelines and shader compilation](#pipelines-and-shader-compilation)
- [Compute dispatch](#compute-dispatch)
- [Synchronisation and hazards](#synchronisation-and-hazards)
- [Frame pacing and presentation](#frame-pacing-and-presentation)
- [Pass architecture and render graphs](#pass-architecture-and-render-graphs)
- [Resource lifetime and multi-window rendering](#resource-lifetime-and-multi-window-rendering)
- [Profiling and measurement](#profiling-and-measurement)
- [Platform stacks](#platform-stacks)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

Use it when a renderer fails across adapters, misses its frame deadline, stutters
when new content appears, or needs compute, HDR, multiple windows or a VRAM
budget. Use it for device loss, TDR and validation errors that need a root cause.

For API selection and a first triangle read `references/application-types/games/graphics-apis.md`;
for CUDA/SYCL/OpenCL kernel choice read
`references/languages/families/gpu-and-accelerator.md`; for media pipelines read
`references/application-types/media/advanced-multimedia.md`.

## The GPU execution model

The host records work into command buffers. Submission places those buffers on
a queue. The device front end decodes them, schedules workgroups or draw calls
across shader cores, and signals fences when the queue reaches a point. A
separate display engine scans out a presented image.

| Stage | What it does | Engineering consequence |
| --- | --- | --- |
| Command recording | Builds a buffer of state and draw/dispatch commands | Recording cost is CPU time; re-record only what changed |
| Submission | Queues buffers on a queue family | Queue count and family ownership constrain overlap |
| Front end | Fetches vertices, assembles primitives, distributes work | Small draws and state changes cost more than large batches |
| Shader cores | Run warps/waves of fragment, vertex or compute invocations | Occupancy and divergence decide throughput |
| ROP / output merger | Depth/stencil, blend, write to render target | Fill rate and bandwidth dominate at high resolution |
| Display engine | Scans out a presented image | Present mode and composition decide latency and tearing |

A warp (NVIDIA) or wavefront (AMD) executes one instruction across many lanes.
When lanes disagree on a branch, both paths execute with masked lanes. This is
why a shader with a uniform branch is cheap and a per-pixel branch through a
texture lookup can be expensive.

**Latency hiding.** The GPU keeps many warps resident so that a memory stall in
one warp can be filled by another. Occupancy is limited by registers per thread,
shared memory per workgroup, workgroup size and hardware limits. Maximum
occupancy is not automatically fastest: a kernel that uses more registers and
recomputes less can beat a higher-occupancy kernel. Measure both.

**Submission is asynchronous.** A call that records or submits returns before
the GPU has executed anything. Only a fence wait, a query result readback or a
presentation dependency gives you ordering. This is the source of most
"it renders once and then freezes" reports.

**Queues.** A device exposes queue families with capabilities (graphics, compute,
transfer, video). A dedicated transfer queue can overlap uploads with rendering,
but a buffer written there and read on graphics needs a release/acquire ownership
pair, not just a semaphore. Start with one queue that supports graphics, compute
and transfer; add queues only when a profile shows serialisation.

## Backend selection at engineering depth

| Constraint | Reasonable choice | Why not the alternative |
| --- | --- | --- |
| Linux + Windows, explicit control, compute | Vulkan | D3D12 excludes Linux; OpenGL hides too much for predictable pacing |
| Windows-only, low driver overhead | D3D12 | Vulkan adds a portability layer you do not need |
| Apple platforms | Metal | OpenGL is deprecated; MoltenVK is a translation layer with feature gaps |
| Browser, modern GPU features | WebGPU with WebGL2 fallback | WebGL2 lacks compute and modern binding models |
| 2D tool, prototype, teaching | OpenGL or SDL_Renderer/raylib/bgfx | A hand-written Vulkan backend costs weeks before the first pixel |
| Engine already present | The engine's renderer | A custom backend duplicates asset, shader and platform work |

Choose by target platforms and verified paths, not a speed claim. A single
well-tested backend beats two half-tested ones. Do not build a render hardware
interface before the second backend exists; expose only create/destroy,
begin/end pass, bind, draw, dispatch, copy and barrier. An RHI that mirrors every
API feature becomes a third API.

## Device, surface and swapchain lifecycle

The order below is stable across Vulkan, D3D12, Metal and WebGPU in concept.
Deviating from it produces initialisation-order bugs that appear only on some
drivers.

```text
1. Create instance / factory / adapter
2. Enumerate physical adapters and check features, limits, queue families
3. Create logical device and queues
4. Create surface / bind to window handle / configure canvas
5. Create swapchain with format, colour space, present mode, image count
6. Create depth, HDR and intermediate targets at swapchain extent
7. Create pipelines, descriptors, buffers, textures
8. Record and submit; acquire -> render -> present
9. On resize: wait idle, destroy size-dependent targets, recreate swapchain
10. On teardown: wait idle, destroy in reverse order
```

Do not always take adapter 0; hybrid laptops may expose the integrated GPU first.
Let the user choose, and log adapter, API, driver version and the limits you rely
on. Two swapchain images is the minimum; three reduces present stalls but adds
latency, so query the supported range instead of assuming three.

A resize invalidates the swapchain and every target sized to it: wait for the
frame fences, destroy, recreate, then recreate descriptors. Wayland drives the
new size from a configure event; Windows sends `WM_SIZE` before the window can
present. Treat `VK_ERROR_OUT_OF_DATE_KHR`, a DXGI present failure and a WebGPU
canvas reconfiguration as normal: recreate and skip the frame.

## GPU memory engineering

GPU memory is not one pool. Vulkan exposes heaps with flags (`DEVICE_LOCAL`,
`HOST_VISIBLE`, `HOST_COHERENT`); D3D12 exposes default, upload and readback
heaps; Metal has shared and private storage. WebGPU exposes usage, not heaps.

| Allocation | Where it lives | Use | Cost |
| --- | --- | --- | --- |
| Device-local | VRAM | Render targets, textures, vertex/index buffers | Fast GPU access, not CPU-visible |
| Staging / upload | Host-visible | CPU-to-GPU copies | PCIe bandwidth; must be synchronised |
| Readback | Host-visible, cached | GPU-to-CPU results, screenshots | Stalls the pipeline if read mid-frame |
| Uniform | Device-local or host-visible | Per-frame constants | Alignment and update frequency matter |
| Transient | Aliased or suballocated | Render-graph intermediates | Needs barriers and lifetime tracking |

**Suballocation.** Allocating one `VkDeviceMemory` or `ID3D12Heap` per resource
exhausts driver limits and fragments VRAM. Use a suballocator with size classes
and explicit alignment. Respect `minUniformBufferOffsetAlignment`,
`minStorageBufferOffsetAlignment` and `optimalBufferCopyOffsetAlignment`; a
misaligned dynamic uniform offset is a validation error on one driver and
garbage on another.

**Residency.** Vulkan has `VK_EXT_memory_budget` for budget hints. D3D12 exposes
`IDXGIAdapter3::QueryVideoMemoryInfo` with budget and current usage; respect the
budget or the OS will evict. Metal has residency sets for resources that must
stay resident across command buffers. WebGPU handles residency internally but
still fails allocation under pressure.

Transient resources can alias memory when lifetimes do not overlap, but that needs
a graph that tracks first and last use. Budget VRAM by category and keep 5%
headroom; the driver needs room to avoid eviction.

## Pipelines and shader compilation

A pipeline bakes shader stages and fixed-function state. In Vulkan and D3D12,
creation can compile a driver program and take milliseconds; Metal pipeline
state and WebGPU pipeline creation are not free either.

| API | Pipeline object | Cache mechanism | Compilation timing |
| --- | --- | --- | --- |
| OpenGL | Program + VAO + state | Driver program cache | First use, driver-dependent |
| Vulkan | `VkPipeline` | `VkPipelineCache` serialized to disk | Creation time |
| D3D12 | `ID3D12PipelineState` | Driver/OS shader cache | Creation time |
| Metal | `MTLRenderPipelineState` | `MTLBinaryArchive` | Creation time |
| WebGPU | `GPURenderPipeline` | Implementation cache | `createRenderPipelineAsync` |

**Shader sources.** Compile GLSL and HLSL offline to SPIR-V or DXIL where
possible; Metal and WebGPU compile their own shading languages. Offline
compilation turns shader errors into build failures, not first-frame failures,
and lets you validate with `spirv-val` or `dxc -verify`.

**Reflection.** Keep a machine-readable reflection dump of every shader:
entry points, stage inputs/outputs, descriptor bindings, push constants, workgroup
size. Compare it with the pipeline layout at startup. Most "the texture is
black" bugs are a binding mismatch that validation did not catch because the
shader was never run.

**Pipeline permutations.** A renderer with 40 features and 6 states can produce
thousands of pipelines. Define small feature keys, compile during load or in a
background thread, and cap the cache; a first-use compile is a visible hitch even
when the average frame time looks fine.

### Minimal shader pair

The following WGSL pair draws a full-screen triangle and samples a texture. It
is complete and valid WGSL; it was not executed on a GPU in this build.

```wgsl
struct VertexOut {
  @builtin(position) position: vec4<f32>,
  @location(0) uv: vec2<f32>,
};

@vertex
fn vs_main(@builtin(vertex_index) index: u32) -> VertexOut {
  var positions = array<vec2<f32>, 3>(
    vec2<f32>(-1.0, -3.0),
    vec2<f32>(-1.0, 1.0),
    vec2<f32>(3.0, 1.0),
  );
  var out: VertexOut;
  let p = positions[index];
  out.position = vec4<f32>(p, 0.0, 1.0);
  out.uv = p * vec2<f32>(0.5, -0.5) + vec2<f32>(0.5, 0.5);
  return out;
}

@group(0) @binding(0) var src: texture_2d<f32>;
@group(0) @binding(1) var samp: sampler;

@fragment
fn fs_main(in: VertexOut) -> @location(0) vec4<f32> {
  return textureSample(src, samp, in.uv);
}
```

The triangle covers the viewport with one primitive and no vertex buffer. The UV
mapping flips Y for a top-left origin; adjust it for bottom-left textures.

## Compute dispatch

A compute shader runs in workgroups with a local size declared in the shader
and a dispatch size chosen by the host. Invocations are `dispatch * local_size`
in each dimension, clamped by the shader's bounds check.

```glsl
#version 450
layout(local_size_x = 8, local_size_y = 8) in;

layout(binding = 0, rgba8) uniform image2D dst;
layout(binding = 1) uniform sampler2D src;

void main() {
    ivec2 size = imageSize(dst);
    ivec2 p = ivec2(gl_GlobalInvocationID.xy);
    if (p.x >= size.x || p.y >= size.y) return;

    vec2 uv = (vec2(p) + 0.5) / vec2(size);
    vec3 c = texture(src, uv).rgb;
    float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
    imageStore(dst, p, vec4(mix(c, vec3(l), 0.5), 1.0));
}
```

The shader compiles and validates with `glslangValidator -V` and `spirv-val` on
this host. Host dispatch sketch (Vulkan-style; the same sizing applies):

```text
groupCountX = (width  + 7) / 8
groupCountY = (height + 7) / 8
groupCountZ = 1

vkCmdBindPipeline(cmd, VK_PIPELINE_BIND_POINT_COMPUTE, pipeline);
vkCmdBindDescriptorSets(cmd, COMPUTE, layout, 0, 1, &set, 0, nullptr);
vkCmdDispatch(cmd, groupCountX, groupCountY, groupCountZ);
```

Sizing rules:

- Prefer 64–256 invocations per workgroup; too small wastes scheduling, too
  large limits occupancy. Match the shape to memory access: 16×16 for images,
  64×1 for linear buffers. Use `shared` memory for reused tiles and pad arrays
  to avoid bank conflicts.
- Bound the dispatch by the resource size inside the shader, not only on the
  host; a stale size otherwise reads out of bounds.
- For indirect dispatch, write the group counts into a buffer on the GPU and use
  `vkCmdDispatchIndirect` / `ExecuteIndirect` / `dispatchWorkgroupsIndirect`.

## Synchronisation and hazards

Explicit APIs fail at synchronisation. Separate the three problems:

| Hazard | What is at risk | Correct mechanism | Wrong mechanism |
| --- | --- | --- | --- |
| Write-after-read | CPU overwrites a uniform buffer the GPU still reads | Wait on a per-frame fence before writing | `vkDeviceWaitIdle` every frame (correct but slow) |
| Read-after-write | A pass samples a texture written by an earlier pass | Pipeline barrier with correct src/dst stage and access | A fence alone (does not order GPU work) |
| Write-after-write | Two passes write the same target | Barrier or separate targets | Assuming submission order is enough |
| Layout transition | Image read in the wrong layout | `vkCmdPipelineBarrier` with old/new layout | Sampling an attachment layout |
| Queue ownership | Buffer written on transfer, read on graphics | Release/acquire ownership transfer | A semaphore only |
| Presentation | Display reads an image still being rendered | Render-finished semaphore | Presenting immediately after submit |

Stage masks must match reality: a barrier from `COLOR_ATTACHMENT_OUTPUT` to
`FRAGMENT_SHADER` does not protect a compute write; source `COMPUTE_SHADER`.
Prefer a render-graph dependency description to hand-written masks.

A two-frame-in-flight loop:

```text
for each frame:
    fence = fences[frame_index]
    wait(fence, timeout)
    reset(fence)

    acquire(swapchain, &image_index, image_available)
    update uniforms for frame_index
    reset(command_pool[frame_index])

    record:
        transition swapchain image to colour attachment
        render scene and UI
        transition swapchain image to present

    submit:
        wait(image_available)
        signal(render_finished)
        signal(fence)

    present(wait=render_finished)
    frame_index = (frame_index + 1) % frames_in_flight
```

Do not reset a command pool whose buffer is still in flight. Do not write a
uniform buffer slot until its fence has signalled. Do not assume `present`
blocks; it queues a presentation request.

## Frame pacing and presentation

At 60 Hz a frame has 16.67 ms; at 120 Hz, 8.33 ms; at 144 Hz, 6.94 ms. These
are deadlines, not averages you may miss occasionally without effect.

| Present mode | Tearing | Latency | Throughput | Use |
| --- | --- | --- | --- | --- |
| FIFO / vsync | No | Higher (queue depth) | Capped to refresh | Default for most apps |
| Mailbox | No | Low | Uncapped, may waste work | Competitive games, VRR |
| Immediate | Yes | Lowest | Uncapped | Benchmarking, kiosk with control |

**Frame pacing** is the distribution of frame times, not the average. A run that
alternates 8 ms and 24 ms has the same average as a steady 16 ms and looks much
worse. Measure the 99th percentile and the count of missed deadlines.

**Frame budget worksheet** for a 16.67 ms frame (planning only):

| Phase | Budget | What to measure |
| --- | ---: | --- |
| Simulation and animation | 3.0 ms | CPU frame time, job graph |
| Render submission | 2.5 ms | Command recording, draw calls, descriptor updates |
| GPU geometry and shadows | 4.0 ms | Timestamp queries around passes |
| GPU shading and post | 5.0 ms | Per-pass GPU time |
| UI and composition | 1.0 ms | UI render pass |
| Slack | 1.17 ms | Scheduler jitter, driver overhead |

If the total exceeds budget, find the largest pass and attack it; do not optimise
the renderer globally before you know which pass owns the time.

**Frame generation** can look smoother but adds latency, needs motion vectors and
depth, and mis-renders UI; treat it as a quality trade, not a free frame.

## Pass architecture and render graphs

A render graph describes passes and resources, then derives barriers,
transient allocations and pass culling. It is worth building when the renderer
has more than a handful of passes and several platforms.

A minimum viable graph models `Resource(type, format, first use, last use)` and
`Pass(reads, writes, pipeline, callback)`, then topologically orders passes, culls
unused outputs, aliases transients and inserts barriers between producer and
consumer. Every read declares its access (sampled, storage, copy); every write
declares the attachment or storage access. A pass may not read what it writes
without an explicit feedback edge. Debug overlays are passes and must not be
culled. Do not build a graph for a two-pass 2D renderer; the abstraction costs
more than it saves until pass and platform counts justify it.

## Resource lifetime and multi-window rendering

- **One swapchain per surface.** Two windows need two swapchains, each with its
  own image count and present mode. Do not share swapchain images between
  windows.
- **Device sharing.** One device can drive several swapchains; submission is
  serialised per queue. Camera, UI scale and HDR mode belong to the window;
  shared caches need thread-safe access or per-window ownership.
- **Resize and close.** Closing a window with a frame in flight requires waiting
  for that window's fences; a global `waitIdle` stalls every window. Screenshots
  and GPU picking need a readback buffer and a fence, never a live map.

## Profiling and measurement

| Tool | Platform | Answers |
| --- | --- | --- |
| RenderDoc | Linux, Windows, Android | What did this draw bind, and what did it write? |
| PIX | Windows, Xbox | D3D12 GPU timing, counters, resource state |
| Nsight Graphics | Windows, Linux | NVIDIA frame profiling, shader analysis |
| Radeon GPU Profiler | Windows, Linux | AMD wave occupancy, cache and barrier stalls |
| Xcode GPU Frame Capture | macOS, iOS | Metal passes, shaders, counters |
| `vkCmdWriteTimestamp` | Vulkan | Per-pass GPU time |
| D3D12 timestamp query heap | Windows | Per-pass GPU time |

**Measure GPU time with timestamp queries.** Wall-clock frame time includes
vsync waits, CPU submission and compositor scheduling; it is not GPU time. Put
timestamps at pass boundaries, resolve them into a host-visible buffer and read
them a frame or two later to avoid a stall.

**Occlusion queries** answer whether an object contributed pixels; use them for
large occluders, not every mesh. Watch draw calls, dispatches, pipeline binds,
descriptor updates, uploaded bytes, render-target bytes, VRAM versus budget,
pipeline compilations per frame and queue wait time.

## Platform stacks

### Linux

Mesa provides OpenGL and Vulkan for AMD (RADV), Intel (ANV) and software
(lavapipe). The loader reads ICD manifests and `VK_ICD_FILENAMES` can force a
driver for testing. `vulkaninfo` reports limits; `eglinfo` reports EGL/GBM and
`glxinfo -B` reports X11 bindings. On Wayland, presentation and
variable refresh depend on the compositor; zero-copy video import uses DMA-BUF
(`EGL_EXT_image_dma_buf_import`, `VK_EXT_external_memory_dma_buf`). For headless
CI, render offscreen, read back and compare a checksum; that verifies the
pipeline, not presentation.

### Windows

DXGI enumerates adapters and owns swapchains. WARP is a software rasteriser for
CI; vendor drivers differ in limits, so log both. The D3D12
debug layer catches resource-state errors. The GPU watchdog resets the device
after a long submission (TDR), so bound submissions and check
`DXGI_ERROR_DEVICE_REMOVED` and `DXGI_ERROR_DEVICE_RESET` after every present.

### macOS and web

Metal is the supported native API; use `MTLCaptureManager` or Xcode capture.
MoltenVK translates Vulkan but does not expose every Metal feature. WebGPU is
asynchronous at device and pipeline creation: handle `device.lost`, request only
the limits you use, and keep a WebGL2 fallback where needed.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Black screen on one vendor | Missing barrier, wrong layout, unsupported format | Validation layers; check format support and transitions |
| First frame correct, later frames stale | Uniform buffer overwritten before the GPU read it | Per-frame slots plus fences |
| Random geometry corruption | Vertex stride/offset mismatch, missing index buffer bound | Capture a frame; compare input layout with buffer layout |
| Stutter when a material first appears | Pipeline compiled at first use | Precompile permutations during load; persist the cache |
| Device lost / TDR | Shader loop, huge dispatch, excessive submission | Bound loops, split work, reduce per-submit duration |
| Swapchain out-of-date on resize | Targets not recreated | Wait, recreate swapchain and size-dependent resources |
| VRAM grows every frame | Resource leak or descriptor not freed | Track allocations by tag; compare budget before/after a level |
| HDR looks washed out | Linear values presented to an sRGB swapchain or missing tone map | Use an HDR format and tone-map to the display's colour space |
| Validation error only in release | Undefined behaviour or uninitialised memory | Zero-initialise; run debug layers and sanitizers on the CPU side |
| Multi-window flicker | Shared per-window state or missing per-window fences | Separate swapchains and frame state per window |

## Verification

```bash
# Linux: driver and API inventory
vulkaninfo --summary
eglinfo -B

# Enable Vulkan validation during development
VK_INSTANCE_LAYERS=VK_LAYER_KHRONOS_validation ./app
VK_LOADER_DEBUG=error,warn ./app

# Shader validation and compilation
spirv-val shader.spv
glslangValidator -V shader.comp -o shader.comp.spv
dxc -T cs_6_0 -E main shader.hlsl -Fo shader.dxil

# Frame capture
renderdoccmd capture ./app

# GPU utilisation and clocks
nvidia-smi --query-gpu=utilization.gpu,memory.used,clocks.sm --format=csv
intel_gpu_top
```

A renderer is not verified by one successful launch. Check:

1. It draws the expected image on every adapter claimed, or the only adapter
   available with a documented limitation.
2. Validation reports no errors through a content load, resize, minimise/restore
   and 60 seconds of interaction.
3. Timestamp queries show the expected pass order and no unexplained gap, and
   VRAM returns to baseline after leaving a level.
4. A capture shows the intended pipelines and draws; device-loss and out-of-date
   paths were exercised deliberately.

## Sources

- Vulkan synchronisation and barriers: https://docs.vulkan.org/spec/latest/chapters/synchronization.html
- D3D12 resource barriers: https://learn.microsoft.com/en-us/windows/win32/direct3d12/using-resource-barriers-to-synchronize-resource-states-in-direct3d-12
- Metal documentation: https://developer.apple.com/documentation/metal
- WebGPU specification: https://www.w3.org/TR/webgpu/
- OpenGL 4.6 core specification: https://registry.khronos.org/OpenGL/specs/gl/glspec46.core.pdf
- RenderDoc documentation: https://renderdoc.org/docs/
- Mesa documentation: https://docs.mesa3d.org/

## Related

- `references/application-types/games/graphics-apis.md` — API selection and shared pipeline vocabulary.
- `references/application-types/media/advanced-multimedia.md` — video decode/encode sharing GPU memory.
- `references/engineering/performance/advanced-performance.md` — measurement and regression discipline.
- `references/platforms/linux/advanced-linux-integration.md` — Wayland, DMA-BUF and presentation.
