---
title: "Linux GPU and presentation: detection, initialization, rendering and frames"
topic: "platforms/linux/production-gpu-presentation"
scope: "Diagnose NVIDIA, AMD and Intel graphics through DRM, GBM, Mesa, EGL, OpenGL and Vulkan, separate detection from initialization and rendering, and verify actual frame presentation without inventing benchmarks"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.kernel.org/gpu/drm-kms.html
  - https://docs.kernel.org/gpu/drm-uapi.html
  - https://www.khronos.org/egl/
  - https://www.khronos.org/opengl/
  - https://www.khronos.org/vulkan/
  - https://docs.mesa3d.org/
  - https://wayland.freedesktop.org/
  - https://download.nvidia.com/XFree86/Linux-x86_64/
  - https://rocm.docs.amd.com/
related:
  - references/platforms/linux/linux-first-linux-hardware-gpu.md
  - references/application-types/games/advanced-graphics.md
  - references/languages/families/gpu-and-accelerator.md
  - references/engineering/performance/performance.md
  - labs/linux-gpu-presentation/README.md
---

# Linux GPU and presentation

“The GPU works” is four different claims:

1. **Detection**: the kernel and userspace can enumerate a GPU, a DRM card, a
   render node and a driver.
2. **Initialization**: an API such as EGL, OpenGL, Vulkan or a compute runtime
   creates a device/context successfully.
3. **Rendering**: commands execute and produce expected pixels or data in an
   offscreen target.
4. **Presentation**: a rendered frame reaches a surface the user can see, via a
   window system, a DRM plane or a compositor.

A successful `lspci`, `vulkaninfo` or `glxinfo` proves detection or
initialization, not rendering. An offscreen FBO proves rendering, not
presentation. A screenshot proves that the compositor displayed something; it
does not prove the application used a particular GPU path unless the vendor,
renderer and frame are correlated. Keep these rows separate.

## Workflow

1. Inventory hardware and kernel drivers: PCI IDs, DRM cards/render nodes,
   loaded modules, firmware, Mesa/NVIDIA/AMD userspace versions.
2. Enumerate each API separately: Vulkan physical devices, EGL client APIs and
   vendor, OpenGL/GLES renderer strings.
3. Create a surfaceless context and render to an offscreen target. Verify the
   pixel digest, not just the absence of an error.
4. Present to a real window when a display is available. Record the window
   subsystem, swap result, a back-buffer read and a compositor screenshot.
5. State explicitly when front-buffer readback is unavailable. A black
   `glReadPixels(GL_FRONT)` on XWayland is a limitation, not a failed frame.
6. Exercise failure paths: no display, bad shader, unsupported API, missing
   render node. A probe that only succeeds is not a diagnostic.
7. Benchmark only after correctness. Report the workload, sample count, GPU,
   driver and variance; do not convert a microbenchmark into a product claim.

## Detection

Start with the hardware and kernel:

```bash
lspci -nnk | grep -A3 -Ei 'vga|3d|display'
ls -l /dev/dri
cat /sys/class/drm/card*/device/vendor /sys/class/drm/card*/device/device
readlink -f /sys/class/drm/card*/device/driver
```

Expected names:

- `/dev/dri/card0` is a DRM master-capable card node;
- `/dev/dri/renderD128` is a render node for compute/offscreen work;
- `nvidia`, `amdgpu` and `i915`/`xe` are kernel drivers, not API vendors;
- an NVIDIA proprietary stack may expose `nvidia-drm` and NVIDIA EGL rather
  than Mesa;
- an AMD GPU may use `amdgpu` with RADV (Vulkan) and RadeonSI (OpenGL);
- Intel may use `i915` or `xe` with ANV (Vulkan) and iris (OpenGL).

`lspci` proves the PCI device exists. It does not prove the kernel driver bound
or userspace can open the render node. Check `dmesg` for firmware/driver errors
and `lsmod` for the loaded module. In a container, `/dev/dri` may be absent even
though the host has a GPU; that is a container limitation, not a hardware
failure.

## DRM, KMS and GBM

DRM provides the kernel graphics interface. KMS manages display outputs,
connectors, CRTCs and planes. GBM allocates buffers that can be shared between
EGL and KMS/Wayland. A headless renderer can use EGL surfaceless without KMS;
a compositor uses KMS or a Wayland protocol to present.

Useful checks:

```bash
cat /sys/class/drm/card0-*/status
modetest -M amdgpu -c            # if libdrm-tests installed
eglinfo -B                       # if eglinfo installed
```

Do not open `/dev/dri/card0` from an unprivileged desktop app unless it needs
KMS. A normal windowed app uses the display server; a renderer uses
`/dev/dri/renderD128` through EGL/Vulkan. Raw KMS from an app conflicts with the
compositor and is usually the wrong design.

## EGL and OpenGL

A surfaceless EGL context is the cleanest headless check:

```c
eglGetDisplay(EGL_DEFAULT_DISPLAY);
eglInitialize(display, &major, &minor);
eglBindAPI(EGL_OPENGL_ES_API);
eglChooseConfig(display, config_attribs, &config, 1, &count);
context = eglCreateContext(display, config, EGL_NO_CONTEXT, context_attribs);
eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, context);
```

Extensions such as `EGL_MESA_platform_surfaceless` or
`EGL_KHR_surfaceless_context` determine whether `EGL_NO_SURFACE` works. Query
`eglQueryString(display, EGL_VENDOR)`, `EGL_VERSION` and
`GL_RENDERER`/`GL_VERSION`; the renderer string identifies the driver path.
On a system with both integrated and discrete GPUs, the default device may not
be the one you expect. Use the vendor's device-selection environment only when
the application genuinely supports multiple GPUs, and test both.

Render to an FBO with a known clear color and a simple triangle. Read the pixels
with `glReadPixels`, compute a digest, and compare it to a deterministic expected
value for the same shader and viewport. Do not rely on “no GL error”; many
driver paths silently produce black. Check `glCheckFramebufferStatus`, the
viewport, and the actual pixel values.

## Vulkan

Vulkan enumeration is separate from OpenGL. `vulkaninfo --summary` lists
physical devices, API versions, drivers and queue families. A Vulkan device can
enumerate while a swapchain or surface creation fails, especially under
XWayland or a headless session. For a minimal render test, create an instance,
pick a physical device, create a logical device and a compute or graphics
pipeline, render to an offscreen image, and read it back. For presentation,
create a surface from the window system, a swapchain, acquire an image, submit,
present and wait for the result.

Do not claim a frame was presented because `vkQueuePresentKHR` returned
`VK_SUCCESS`; presentation is asynchronous. Use `vkQueueWaitIdle`, a presentation
engine's completion signal or a compositor screenshot as appropriate. Handle
`VK_ERROR_OUT_OF_DATE_KHR` and `VK_SUBOPTIMAL_KHR` as normal events.

## NVIDIA, AMD and Intel

| Vendor | Kernel | OpenGL | Vulkan | Notes |
| --- | --- | --- | --- | --- |
| NVIDIA | `nvidia`/`nvidia-drm` | NVIDIA GLX/EGL | NVIDIA Vulkan ICD | proprietary userspace; version must match kernel module |
| AMD | `amdgpu` | Mesa RadeonSI | Mesa RADV | firmware and Mesa version matter |
| Intel | `i915`/`xe` | Mesa iris | Mesa ANV | older/newer hardware differs by generation |
| Software | none | llvmpipe | lavapipe | useful for CI, not a GPU claim |

On NVIDIA, check `nvidia-smi`, `modinfo nvidia`, the EGL vendor and the Vulkan
ICD. A driver/userspace version mismatch can initialize one API and fail
another. On AMD/Intel, check `MESA_LOADER_DRIVER_OVERRIDE` isn't hiding the real
driver and inspect `dmesg` for GPU resets. In a container, pass the render node
and the matching userspace libraries; do not infer host GPU access from
`nvidia-smi` alone.

## Headless rendering

Headless is a valid target for CI, servers and image pipelines. It still needs
a working driver path. Two common variants are:

- EGL surfaceless with a render node (GPU-backed where available);
- software rasterization with llvmpipe/lavapipe (portable, slower).

Record which one ran. A headless FBO render on llvmpipe proves the code and
shader, not hardware acceleration. A headless render on the NVIDIA render node
proves GPU initialization and rendering, but not presentation. If no render node
exists, software rendering may still work; label it.

## Presentation

Window-system presentation paths:

- **X11/XWayland**: create a window, GLX or EGL surface, render, swap buffers.
  A compositor screenshot can prove visible pixels. Front-buffer readback may be
  unsupported or return black; do not use it as the only proof.
- **Wayland**: create a `wl_surface` and `xdg_toplevel`, attach a buffer, commit,
  and let the compositor present it. A client cannot read the composited screen
  without a screenshot protocol or compositor tool.
- **KMS**: set a mode and commit a framebuffer to a plane. This takes over the
  display and conflicts with a running compositor; use it only on a dedicated
  test machine or a virtual display.

For a screenshot, capture the window or the root, crop to the client area, and
check that the expected colors differ from the background. Save the image as
evidence with its dimensions and a digest. Do not retain a full desktop capture
that contains unrelated user content.

## Failure modes

| Symptom | Check | Likely cause |
| --- | --- | --- |
| `lspci` sees GPU, EGL fails | `/dev/dri`, `dmesg`, EGL vendor | driver/userspace mismatch, permissions |
| EGL initializes, FBO black | FBO status, viewport, shader compile | wrong target, shader error, no draw |
| Vulkan enumerates, surface fails | surface extensions, session type | no WSI support under XWayland/headless |
| X11 window mapped, screenshot blank | swap, compositor, window ID | wrong window, no draw, capture timing |
| Front buffer black | XWayland/GLX limitation | use back buffer + screenshot instead |
| Works on NVIDIA, fails on Mesa | GLSL version, extension use | vendor-specific assumptions |
| GPU resets under load | `dmesg`, temperature, power | driver/firmware/thermal instability |
| Container cannot see GPU | `/dev/dri`, runtime flags | device not passed through |

## Validation

A GPU lab should print one line per evidence layer:

```text
gpu_vendor=nvidia gpu_driver=nvidia drm_card=1 drm_render=1
vulkan_device=NVIDIA GeForce RTX 3060 api=1.4
egl_platform=surfaceless egl_vendor=NVIDIA gl_renderer=NVIDIA GeForce RTX 3060/PCIe/SSE2
render=ok pixels=65536 digest=d5e8f817d2e4f7dc verify=ok
window_subsystem=x11 window=mapped swap=ok
screenshot=artifacts/presentation.png size=256x256 colors=19727
front_buffer=unavailable reason=xwayland-glx
presentation=compositor-screenshot-verified
```

If `presentation=...` is absent, do not claim a frame was presented. If the
screenshot has one color or matches the background, the frame is not proven.
If the render was llvmpipe, say `gpu_initialized=no` and `software_render=yes`.

## Performance

Only benchmark after the correctness path is stable. Record GPU, driver, API,
resolution, sample count, warmup and variance. `perf stat` on a GPU workload may
measure CPU submission overhead, not GPU time. Use vendor counters or a
timestamp query for GPU time, and state the limitations. A faster frame in a
microbenchmark is not a product speedup. The Phase 8 GPU lab makes no
performance claim.

## Sources and related pages

- Linux kernel DRM/KMS and DRM UAPI documentation.
- Khronos EGL, OpenGL and Vulkan specifications.
- Mesa documentation for drivers, llvmpipe and lavapipe.
- NVIDIA driver documentation and Vulkan ICD expectations.
- Related: `references/platforms/linux/linux-first-linux-hardware-gpu.md`,
  `references/application-types/games/advanced-graphics.md`,
  `references/languages/families/gpu-and-accelerator.md`,
  `references/engineering/performance/performance.md`.
- Executed evidence: `labs/linux-gpu-presentation/README.md`.
