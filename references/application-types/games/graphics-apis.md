---
title: "Graphics APIs: OpenGL, Vulkan, Direct3D, Metal and WebGPU"
topic: "application-types/games/graphics-apis"
scope: "GPU pipeline model, API selection, shaders, synchronisation, presentation and graphics debugging"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://docs.vulkan.org/
  - https://learn.microsoft.com/en-us/windows/win32/direct3d12/
  - https://developer.apple.com/documentation/metal
  - https://www.w3.org/TR/webgpu/
  - https://www.w3.org/TR/WGSL/
  - https://renderdoc.org/docs/
related:
  - references/application-types/games/game-development.md
  - references/engineering/performance/performance.md
  - references/platforms/cross-platform/build-and-test-matrix.md
---

# Graphics APIs

A graphics API is a contract for describing work to a GPU: resources, pipeline
state, commands and synchronisation. The APIs differ in how much they make
explicit. OpenGL manages state for you and hides synchronisation; Vulkan,
Direct3D 12 and Metal require you to declare barriers, ownership and lifetime,
which is why they can be faster and why a missing barrier produces a black
screen or a corrupted frame rather than a helpful error.

This page covers the model shared by modern APIs, how to choose one, and the
failure modes that account for most "nothing renders" reports.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The modern GPU pipeline](#the-modern-gpu-pipeline)
- [API landscape](#api-landscape)
- [Initialisation order](#initialisation-order)
- [Resources, descriptors and pipelines](#resources-descriptors-and-pipelines)
- [Synchronisation](#synchronisation)
- [Presentation and frame pacing](#presentation-and-frame-pacing)
- [Shaders](#shaders)
- [2D and 3D](#2d-and-3d)
- [Debugging and validation](#debugging-and-validation)
- [Failure modes](#failure-modes)
- [Performance](#performance)
- [Platform notes](#platform-notes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Choosing a rendering backend for a game, CAD tool, media application or
  visualisation.
- The window opens but nothing draws, or the image is corrupted on one GPU.
- You need to know why Vulkan/D3D12 code works on one driver and not another.
- You are porting a renderer between Linux, Windows and macOS.
- You need to capture and inspect a frame.

Game-loop and simulation concerns are in `references/application-types/games/game-development.md`;
frame-time measurement is in `references/engineering/performance/performance.md`.

## The modern GPU pipeline

The stages are conceptually the same across APIs:

```text
vertex input -> vertex shader -> primitive assembly -> rasterisation
             -> fragment shader -> depth/stencil test -> colour blend -> framebuffer
```

Modern APIs expose the surrounding machinery explicitly:

| Concept | What it is | Typical objects |
| --- | --- | --- |
| Device | The logical GPU connection | `VkDevice`, `ID3D12Device`, `MTLDevice`, `GPUDevice` |
| Queue | A command stream with a family (graphics, compute, transfer) | `VkQueue`, `ID3D12CommandQueue`, `MTLCommandQueue` |
| Command buffer/list | Recorded commands submitted as a unit | `VkCommandBuffer`, `ID3D12GraphicsCommandList`, `MTLCommandBuffer` |
| Pipeline / PSO | Compiled shader stages plus fixed-function state | `VkPipeline`, `ID3D12PipelineState`, `MTLRenderPipelineState` |
| Descriptor / bind group | How shaders see resources | `VkDescriptorSet`, descriptor heap, `MTLBuffer`, `GPUBindGroup` |
| Barrier / fence / event | Ordering and CPU-GPU synchronisation | `vkCmdPipelineBarrier`, `ID3D12Fence`, `MTLFence`, `GPUCommandBuffer` completion |
| Swapchain | The chain of presentable images | `VkSwapchainKHR`, DXGI swap chain, `CAMetalLayer`, canvas context |

Two rules explain most of the difference from OpenGL:

1. **State is baked into pipeline objects.** Changing blend mode or shader means
   binding a different pipeline, which may compile a new driver program.
2. **Hazards are your responsibility.** Writing a texture and then sampling it
   requires a barrier (or a render-pass dependency) that makes the write visible
   and transitions the layout.

## API landscape

| API | Platforms | Explicitness | Strengths | Costs |
| --- | --- | --- | --- | --- |
| OpenGL | Linux, Windows, macOS (deprecated), mobile via ES | Low | Fast to prototype, huge tutorial base | Global state, driver-dependent behaviour, no compute in old versions |
| Vulkan | Linux, Windows, Android, macOS via MoltenVK | Very high | Explicit control, compute, broad vendor support | Verbose, validation layers required, easy to write races |
| Direct3D 11 | Windows | Medium | Mature, simpler than 12, good tooling | Windows-only, limited explicit control |
| Direct3D 12 | Windows, Xbox | Very high | Low overhead, explicit memory and queues | Verbose, descriptor heaps, PSO management |
| Metal | macOS, iOS, iPadOS | High | Tight OS integration, good tools, Apple GPUs | Apple platforms only |
| WebGPU | Browsers, via native implementations | High | Modern model in the browser, WGSL | Browser support and limits vary; not for native-only features |

Selection heuristics:

- **Shipping a 3D game on Windows and Linux:** Vulkan or D3D12 with a shared
  abstraction, or an engine that already does this.
- **Windows-only tool or game:** D3D11 is still a reasonable default; D3D12 when
  draw-call overhead is the bottleneck.
- **macOS/iOS:** Metal. There is no supported OpenGL path for new work.
- **Browser:** WebGPU where available; WebGL2 as the compatibility fallback.
- **Learning or a small 2D tool:** OpenGL or a wrapper (SDL_Renderer, raylib,
  bgfx) is often the pragmatic choice.

Do not write a Vulkan backend to "be fast" unless you have measured a
draw-call or CPU-submission bottleneck. A well-written OpenGL renderer can be
fast enough for many 2D and mid-size 3D applications.

## Initialisation order

The order is stable across Vulkan and D3D12 in concept:

```text
1. Create instance/device and pick a physical adapter
2. Select queue families (graphics, compute, transfer, present)
3. Create logical device and queues
4. Create surface/window association
5. Create swapchain and acquire images
6. Create render targets (depth, HDR, intermediate)
7. Compile shaders and create pipeline objects
8. Create buffers, textures, samplers and descriptors
9. Record command buffers
10. Submit, wait on fences, present
```

On Vulkan, enumerate physical devices and check features and limits before
creating the device. On D3D12, use the DXGI factory, check the feature level,
and create a descriptor heap large enough for all frames in flight. On Metal,
create the `MTLDevice` from the system default and a `CAMetalLayer` for the
view. On WebGPU, request an adapter, then a device with the required limits and
features.

Log the chosen adapter name, API version, driver version and the limits you
depend on. Half of "works on my machine" reports are resolved by that line.

## Resources, descriptors and pipelines

### Buffers and textures

- Vertex/index buffers live in device-local memory; upload through a staging
  buffer and copy, or use a host-visible upload heap.
- Textures need a format, usage flags, mip count and sample count. Create
  mipmaps with a blit or compute pass, not on the CPU, unless it is a one-off.
- Uniform buffers are small and updated per draw or per frame; use dynamic
  offsets or push constants where available.
- Storage buffers/images are for compute and large data; check the limit.
- Keep a resource state/layout per texture (Vulkan image layout, D3D12 resource
  states) and transition it explicitly.

### Descriptors

A descriptor is a small record telling the shader where a resource lives.
Vulkan uses descriptor sets and layouts; D3D12 uses descriptor heaps and root
signatures; Metal uses argument buffers or direct binding; WebGPU uses bind
groups and pipeline layouts.

Common mistakes:

- A descriptor set layout does not match the shader's declared bindings. The
  pipeline creation may succeed and the draw reads garbage.
- Writing a descriptor for a resource that was destroyed or moved.
- Using a descriptor before the frame's fence has guaranteed the GPU is done
  with the previous contents.
- Allocating a new descriptor every frame instead of recycling per-frame sets.

### Pipelines

Pipeline creation is expensive. Create pipelines at load time, cache them by
their full state (shaders, formats, blend, depth, topology, samples), and never
compile during gameplay if a hitch matters. On D3D12, PSOs are explicit; on
Vulkan, `VkPipeline` creation can take milliseconds; on Metal, pipeline state
creation likewise. Warm the cache with the variants the level actually uses.

## Synchronisation

Modern APIs have three distinct problems that are easy to conflate:

| Problem | Mechanism | Symptom when wrong |
| --- | --- | --- |
| CPU must not overwrite a buffer the GPU is reading | Fences + N frames in flight | Flicker, geometry from the wrong frame |
| GPU write must be visible to a later GPU read | Pipeline barrier / resource barrier | Black textures, stale data |
| Presentation must wait for rendering | Semaphore / swapchain wait | Tearing, device lost, undefined images |

A practical frame with two frames in flight:

```text
frame N:
  wait for fence[N]                     # GPU finished with this slot
  update uniform buffer for slot N
  reset command pool for slot N
  record commands: render into swapchain image
  submit: wait image_available semaphore, signal render_finished, signal fence[N]
  present: wait render_finished
  N = (N + 1) % frames_in_flight
```

Rules:

- One fence per frame slot, not one global fence for everything.
- Never reset a command pool that the GPU may still be executing.
- Transition the swapchain image to `COLOR_ATTACHMENT_OPTIMAL` for rendering and
  to `PRESENT_SRC_KHR` before presenting (Vulkan).
- On D3D12, call `ResourceBarrier` for `PRESENT`/`RENDER_TARGET` transitions and
  use `ID3D12Fence` values per frame.
- On Metal, use `MTLCommandBuffer.addCompletedHandler` or semaphores to bound
  frames in flight.
- A validation layer error about a layout or state is a real bug, not noise.

## Presentation and frame pacing

- **FIFO / vsync on:** no tearing, adds latency, caps to refresh rate.
- **Mailbox:** renders as fast as possible and presents the latest complete
  frame; low latency, no tearing, can waste GPU work.
- **Immediate / vsync off:** lowest latency, tearing, frame pacing depends on
  the compositor.
- Variable refresh rate (VRR) needs the frame time to stay within the display's
  range; a game that alternates 8 ms and 20 ms frames stutters visibly.

Choose present mode per platform and expose it in settings. Do not assume
`IMMEDIATE` is available; check the supported modes. For HDR, use a wide
swapchain format (for example `R16G16B16A16_SFLOAT` or a 10-bit format) and
apply the correct transfer function; presenting linear values to an sRGB
swapchain washes out the image.

## Shaders

| Language | Used by | Compiles to |
| --- | --- | --- |
| GLSL | OpenGL, Vulkan (via glslang) | SPIR-V |
| HLSL | Direct3D, Vulkan via DXC, Metal via cross-compilers | DXIL or SPIR-V |
| Metal Shading Language | Metal | Apple GPU ISA (via Metal compiler) |
| WGSL | WebGPU | Backend-specific (SPIR-V/HLSL/MSL internally) |
| SPIR-V | Vulkan, OpenCL, WebGPU internals | GPU ISA |

A minimal WGSL shader pair:

```wgsl
struct VertexOut {
  @builtin(position) position: vec4<f32>,
  @location(0) uv: vec2<f32>,
};

@vertex
fn vs_main(@location(0) position: vec2<f32>,
           @location(1) uv: vec2<f32>) -> VertexOut {
  var out: VertexOut;
  out.position = vec4<f32>(position, 0.0, 1.0);
  out.uv = uv;
  return out;
}

@group(0) @binding(0) var albedo: texture_2d<f32>;
@group(0) @binding(1) var albedoSampler: sampler;

@fragment
fn fs_main(in: VertexOut) -> @location(0) vec4<f32> {
  return textureSample(albedo, albedoSampler, in.uv);
}
```

Shader debugging rules:

- Compile shaders at build time when possible; runtime compilation is a hitch
  and a source of driver-specific failures.
- Keep a reflection dump of inputs, outputs, bindings and push constants, and
  compare it with the pipeline layout.
- Use `rgba32float` render targets to debug values that are not visible in
  UNORM formats.
- Validate with the API's validation layer, then with the vendor's shader
  compiler (`dxc -Zi`, `glslangValidator`, `spirv-val`).

## 2D and 3D

For 2D, the GPU cost is usually fill rate and draw-call count, not vertex count.
Batch sprites by texture and pipeline, pack atlases, and use instancing for
repeated quads. Text is a texture-atlas problem with its own caching rules.

For 3D, the expensive parts are usually shadow maps, post-processing and
overdraw. Measure before adding effects. A forward renderer is simpler and often
faster for small scenes; deferred rendering pays off with many lights but costs
bandwidth and complicates transparency.

## Debugging and validation

| Tool | Platform | Use |
| --- | --- | --- |
| Vulkan Validation Layers | Linux, Windows, Android | Catch API misuse, layout errors, lifetime bugs |
| `vkconfig` / `VK_LAYER_PATH` | Linux, Windows | Enable and configure validation |
| RenderDoc | Linux, Windows | Capture and inspect draws, resources, pipeline state |
| PIX | Windows, Xbox | D3D12 capture, GPU timing, resource inspection |
| Xcode GPU Frame Capture | macOS, iOS | Metal frame and shader debugging |
| Nsight Graphics | Windows, Linux | NVIDIA GPU profiling and frame debugging |
| `spirv-val`, `glslangValidator`, `dxc` | Cross-platform | Offline shader validation |

A frame capture answers the questions logs cannot: which draw wrote the pixel,
which texture was bound, what the shader received. Learn one capture tool well;
it is faster than adding print statements to a renderer.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Window opens, clear colour shows, no geometry | Pipeline uses wrong vertex format, culling, or depth test | Capture a frame; check stride/offsets, front face, depth compare |
| Black screen only on one GPU | Missing barrier, wrong image layout, unsupported format | Enable validation; check format support and transitions |
| Flickering geometry | Writing a buffer still in use | Fences and N frames in flight |
| Textures sample black | Descriptor not written, sampler missing, UVs wrong | Inspect bindings in RenderDoc; validate descriptor layout |
| Device lost / TDR | Shader loop too long, too much work per submission | Bound loops, split work, check watchdog timeout |
| Works in debug, fails in release | Undefined behaviour or uninitialised memory | Zero-initialise resources; run with validation and ASan where possible |
| Tearing | Present mode immediate or missing vsync | Use FIFO/mailbox; check swapchain present modes |
| Washed-out HDR | Wrong transfer function or format | Use an HDR format and tone-map before present |
| Stutter when a new object appears | Pipeline or shader compiled at runtime | Precompile and cache pipelines during load |

## Performance

- Measure GPU time with timestamp queries, not wall-clock frame time.
- Draw calls are a CPU cost; batch, instance and use indirect draws.
- Bandwidth is usually the limit at high resolution: compressed textures,
  render-target formats and overdraw matter more than shader arithmetic.
- Avoid GPU readback in the frame loop; it stalls the pipeline.
- Keep the number of frames in flight at 2–3; more adds latency without
  throughput.
- Profile on the target GPU. Integrated GPUs have different bottlenecks from
  discrete cards, and laptop power limits change results.

## Platform notes

**Linux.** Vulkan is available through Mesa (AMD/Intel) and the proprietary
NVIDIA driver; feature availability differs. OpenGL via Mesa is mature but
deprecated for new work on some platforms. Use `vulkaninfo` to inspect
capabilities and `MESA_DEBUG=1` for driver messages. Wayland presentation goes
through the compositor; direct scanout and variable refresh depend on the
compositor and driver.

**Windows.** D3D12 requires Windows 10 or later and a WDDM 2.x driver. DXGI
handles adapters and swapchains. Use the debug layer
(`D3D12GetDebugInterface`) during development, and PIX for captures. Windows
may reset the GPU after a long submission (TDR); structure work in bounded
chunks.

**macOS.** Metal is the supported API; OpenGL is deprecated. MoltenVK translates
Vulkan to Metal but is not a full replacement for a native Metal backend.
Notarisation and hardened runtime apply to the app, not the GPU code, but
shipping a renderer that requires unsupported features will fail review or
crash on older GPUs.

**Web.** WebGPU availability and limits vary by browser and adapter. Request only
the features you use, handle `device.lost`, and keep a WebGL2 fallback if the
audience requires it. Browser GPU process crashes are recoverable only if you
handle them.

## Verification

```bash
# Vulkan: enumerate devices and layers
vulkaninfo --summary
VK_LOADER_DEBUG=error,warn ./app

# Validate a SPIR-V module
spirv-val shader.spv

# Compile GLSL to SPIR-V
glslangValidator -V shader.vert -o shader.vert.spv

# Capture a frame (Linux/Windows)
renderdoccmd capture ./app
```

What to check before declaring a renderer working:

1. It draws the expected image on at least one integrated and one discrete GPU.
2. Validation layers report no errors during a full level load and 60 seconds
   of play.
3. Resizing, minimising and restoring the window does not lose the swapchain.
4. Alt-tab and display mode changes do not crash or leak resources.
5. A frame capture shows the intended pipeline, textures and draw count.

## Sources

- Vulkan specification and guides: https://docs.vulkan.org/
- Direct3D 12 programming guide:
  https://learn.microsoft.com/en-us/windows/win32/direct3d12/
- Metal documentation: https://developer.apple.com/documentation/metal
- WebGPU specification: https://www.w3.org/TR/webgpu/
- WGSL specification: https://www.w3.org/TR/WGSL/
- RenderDoc documentation: https://renderdoc.org/docs/

## Related

- `references/application-types/games/game-development.md` — the simulation and frame loop around
  the renderer.
- `references/engineering/performance/performance.md` — measuring GPU and frame time.
- `references/platforms/cross-platform/build-and-test-matrix.md` — building one renderer
  for several platforms and testing it on each.
