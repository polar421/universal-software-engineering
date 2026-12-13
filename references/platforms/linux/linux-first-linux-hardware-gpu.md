---
title: "Linux hardware and GPU integration"
topic: "platforms/linux/linux-first-linux-hardware-gpu"
scope: "DRM/KMS, udev, Mesa, Vulkan/OpenGL, Wayland buffers, headless versus hardware rendering, and hardware evidence that cannot be inferred from a successful window"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.kernel.org/gpu/drm-kms.html
  - https://docs.mesa3d.org/
  - https://docs.vulkan.org/
  - https://wayland.freedesktop.org/
  - https://wiki.archlinux.org/title/Hardware_video_acceleration
related:
  - references/platforms/linux/linux-first-linux-desktop-runtime.md
  - references/platforms/linux/linux-first-linux-debugging-profiling.md
  - references/application-types/games/advanced-graphics.md
  - labs/linux-platform-contract/README.md
---

# Linux hardware and GPU integration

A desktop application that renders a window has not proved that it used the
GPU. It may be on llvmpipe, a software Vulkan implementation, a remote
compositor, XWayland, or a fallback path after a driver failure. On Linux the
display stack, kernel driver, Mesa, compositor and application toolkit each have
their own state.

This page is about making hardware and rendering evidence explicit. The Phase
7 Linux lab connects to Wayland and X11 but does not present a GPU frame; its
headless Weston path is a software renderer. That distinction is part of the
evidence, not a footnote.

## The stack

```text
application (GTK/Qt/SDL/web renderer)
        │  EGL / GLX / Vulkan / wl_shm
        ▼
Mesa or vendor driver  ──►  DRM/KMS kernel driver
        │                         │
        ▼                         ▼
Wayland compositor  ◄────  display controller / GPU
```

On a Wayland session, the compositor is also the display server. A client
renders into buffers and commits them through `wl_surface`; the compositor
composites and presents. On X11, the client or compositor may use GLX/EGL and
the X server handles presentation. XWayland translates X11 to Wayland and adds
another layer.

## Inventory before diagnosis

Start with facts:

```bash
lspci -nnk | grep -A3 -E 'VGA|3D|Display'
ls -l /dev/dri/
cat /sys/class/drm/card*/device/driver/module/drivers 2>/dev/null
glxinfo -B
vulkaninfo --summary
wayland-info | grep -E 'wl_drm|zwp_linux_dmabuf|wl_shm'
```

Record the GPU model, kernel driver, Mesa version, Vulkan ICD and whether the
session is Wayland or X11. `glxinfo` on Wayland commonly reaches XWayland, not
the native Wayland GL path. `vulkaninfo` can load a software ICD even when no
hardware device is available.

## Hardware versus software rendering

| Renderer | How to recognize | What it proves |
| --- | --- | --- |
| Vendor GPU driver | `glxinfo`/`vulkaninfo` names the GPU and driver | Hardware path available |
| Mesa llvmpipe | Renderer says `llvmpipe` | Software rasterizer, useful for CI |
| Mesa lavapipe | Vulkan device says `llvmpipe`/`lavapipe` | Software Vulkan |
| Headless EGL | `EGL_PLATFORM=surfaceless` | Offscreen rendering only |
| Headless Weston | Weston `headless-backend.so` | Protocol and compositor path |
| Xvfb | X11 virtual framebuffer | X11 protocol, no hardware |

A CI runner often has no GPU. A headless smoke test can still catch protocol,
shader compilation and buffer errors. It cannot catch a driver-specific
presentation bug, a monitor scaling issue, a GPU hang or a hardware decoder
failure.

For a deterministic headless test:

```bash
export EGL_PLATFORM=surfaceless
export LIBGL_ALWAYS_SOFTWARE=1
export GALLIUM_DRIVER=llvmpipe
```

Record those variables in the evidence. A test that sets software rendering but
reports "GPU smoke passed" is misleading.

## DRM, KMS and permissions

The kernel exposes GPU devices under `/dev/dri/`. Access is normally granted to
the active local session through logind/udev ACLs. A service outside the
session may need a different group or device policy. Do not add `video` or
`render` group membership casually; understand which device and operation the
application needs.

KMS handles display modesetting. A Wayland compositor usually owns the DRM
master. A client cannot take over the display while the compositor is running.
Direct KMS applications (kiosks, games, embedded) need explicit setup and must
cooperate with the display manager.

## Wayland buffers and explicit synchronization

Wayland clients can share memory (`wl_shm`), use DRM dmabuf (`zwp_linux_dmabuf`),
or use EGL/Vulkan with explicit modifiers. The compositor and driver must agree
on formats and modifiers. Common failure points:

- a client renders with a format the compositor cannot sample;
- missing `zwp_linux_dmabuf` support;
- implicit synchronization races (being replaced by explicit sync protocols);
- hardware video frames imported with an unsupported modifier;
- multi-GPU systems where the render node and display node differ.

Test the actual surface path. A successful `wayland-info` connection only
proves the socket and registry; it does not prove buffer import.

## Hardware video and media

VA-API, VDPAU and NVDEC are separate from OpenGL/Vulkan. Check:

```bash
vainfo
ffmpeg -hwaccels
```

A codec may be present in the container but not supported by the GPU/driver, or
the browser may disable it by policy. Hardware decoding is a matrix of codec,
profile, driver, kernel, userspace library and application. Do not infer it
from a GPU being present.

## udev and hotplug

Device nodes and properties are managed by udev. A desktop app should use a
library or the session's device monitor rather than polling `/dev` blindly.
A service that requires a device at startup should define a `.device`
dependency and handle removal/reinsertion. Test unplug/replug if hotplug is a
requirement.

## Containers and Flatpak

A container does not automatically receive GPU devices. `--device /dev/dri`
or a runtime's device permission is required. Flatpak needs `--device=dri` and
a compatible runtime. Even then, the driver version inside the runtime may
differ from the host's kernel driver.

For Flatpak, test:

```bash
flatpak run --command=sh org.example.App
ls -l /dev/dri
```

If the device is absent, the app must fall back cleanly or report a useful
error. A blank window is not a fallback.

## Benchmarking cautions

A single frame time or a five-second run is not a performance benchmark. For
GPU work, record:

- resolution, refresh rate, scaling and color depth;
- renderer and driver versions;
- vsync/frame pacing settings;
- warm-up and measurement duration;
- percentile frame times, not just average FPS;
- CPU/GPU power and thermal state;
- whether the compositor or XWayland adds copies.

Performance claims require a measurement under a stated workload. The Phase 7
lab does not make one.

## Workflow

1. Inventory the hardware and drivers with `lspci -k`, `glxinfo -B` and
   `vulkaninfo --summary`; record the renderer string, not just the GPU name.
2. Determine whether rendering is hardware or software (`llvmpipe`, `swrast`,
   `zink`) before making any performance claim.
3. Check device permissions and the active DRM/KMS driver; a working EGL
   surfaceless context is not a presented frame.
4. Capture a frame with an explicit renderer and window system, and save the
   image plus the renderer/driver versions.
5. Exercise one failure path (missing device, wrong driver, unsupported
   extension) so the error is observable.
6. Record the host, GPU, driver, Mesa/Vulkan versions and the surfaces that were
   not tested.

## Failure modes

| Symptom | Likely cause | Check |
| --- | --- | --- |
| `glxinfo` works but app is blank | XWayland/EGL path, compositor or surface commit | Print backend and renderer; test native Wayland |
| `vulkaninfo` shows llvmpipe only | No hardware ICD or permission | Check `/dev/dri`, driver packages, `VK_ICD_FILENAMES` |
| App works on one GPU, crashes on another | Modifier/format or driver bug | Test both; log dmabuf modifiers |
| Headless CI passes, desktop fails | Software renderer hides driver bug | Run on hardware; compare renderer strings |
| Flatpak has no GPU | Missing `--device=dri` or runtime mismatch | Inspect inside sandbox; check finish-args |
| Tearing or stutter | Presentation mode, compositor, vsync | Measure frame pacing; test fullscreen/direct scanout |
| Hardware decode unavailable | Codec/profile/driver mismatch | `vainfo`; test a known sample |
| X11 app scaled incorrectly | XWayland DPI or toolkit scaling | Check toolkit scale factor and compositor settings |

## Validation

```bash
wayland-info | head -40
glxinfo -B
vulkaninfo --summary
ls -l /dev/dri/
```

On the evidence host, `wayland-info` connected to KDE Wayland, `glxinfo` and
`vulkaninfo` were available for inspection, and the lab's `wayland-probe`
connected to both the real session and headless Weston. The lab did **not**
create a GPU surface or render a hardware frame. A headless Weston result is
software rendering evidence, not a GPU benchmark.

## Sources and related pages

- DRM/KMS: https://docs.kernel.org/gpu/drm-kms.html
- Mesa: https://docs.mesa3d.org/
- Vulkan: https://docs.vulkan.org/
- Wayland: https://wayland.freedesktop.org/
- Arch hardware video acceleration: https://wiki.archlinux.org/title/Hardware_video_acceleration
- `references/application-types/games/advanced-graphics.md`
- `references/platforms/linux/linux-first-linux-desktop-runtime.md`
- `references/platforms/linux/linux-first-linux-debugging-profiling.md`
