---
title: "GPU presentation and readback: Vulkan rendering, EGL/GBM selection, Wayland frame callbacks and the claim gates"
topic: "platforms/linux/gpu-presentation-and-readback"
scope: "How to prove each GPU claim separately — hardware detected, API initialized, frame rendered, pixels read back, frame presented by a compositor, benchmark measured — and why an offscreen framebuffer, a software ICD or a screenshot is not a presented frame"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://registry.khronos.org/vulkan/specs/latest/html/vkspec.html
  - https://docs.vulkan.org/guide/latest/
  - https://wayland.freedesktop.org/docs/html/
  - https://gitlab.freedesktop.org/wayland/weston/-/blob/main/man/weston.1.xml
  - https://docs.kernel.org/gpu/drm-kms.html
  - https://registry.khronos.org/EGL/
  - https://gitlab.freedesktop.org/mesa/mesa/-/blob/main/docs/envvars.rst
related:
  - references/engineering/operations/scale-index.md
  - references/engineering/method/evidence-at-scale.md
  - references/platforms/linux/production-gpu-presentation.md
  - references/application-types/games/advanced-graphics.md
  - references/platforms/linux/linux-first-linux-hardware-gpu.md
---

# GPU presentation and readback

"GPU rendering works" is six claims stacked on top of each other:

1. a GPU is present and the driver is loaded;
2. the graphics API initialized on that GPU;
3. a frame was rendered by that API;
4. the pixels were read back and verified;
5. a compositor consumed and presented the buffer;
6. the path was measured under a defined workload.

Any one can be true while the next is false. A Vulkan instance can enumerate a
device and fail to create a logical device. A render can succeed into an
offscreen image that no compositor ever sees. A compositor can present a
CPU-uploaded buffer that the GPU never touched. A screenshot can be a stale
front buffer.

`labs/gpu-presentation-pipeline` executed all six gates on one NVIDIA RTX 3060
under CachyOS, with a headless weston 15.0.1 compositor. It did not use a
physical display, did not test AMD or Intel hardware, and did not use dmabuf.
Those boundaries are part of the result.

## Workflow

### 1. Inventory the stack before writing graphics code

```bash
lspci -nnk | grep -A3 -i 'vga\|3d\|display'
ls -l /dev/dri/
cat /sys/class/drm/card*/device/vendor
vulkaninfo --summary
eglinfo -B
```

What to record:

- PCI vendor and device IDs (`0x10de:0x2504` here);
- DRM render node (`/dev/dri/renderD128`) and card node;
- Vulkan ICD files in `/usr/share/vulkan/icd.d/`;
- whether a software ICD (`lvp_icd.*.json`, lavapipe) is installed;
- EGL vendor and client APIs;
- driver version, not just the marketing name.

A `vulkaninfo` that succeeds may be enumerating lavapipe. Check the ICD and the
device name, and never let a software fallback silently satisfy a hardware
claim.

### 2. Select the physical device explicitly

```c
uint32_t count = 0;
vkEnumeratePhysicalDevices(instance, &count, NULL);
VkPhysicalDevice *devices = calloc(count, sizeof(*devices));
vkEnumeratePhysicalDevices(instance, &count, devices);

for (uint32_t i = 0; i < count; i++) {
    VkPhysicalDeviceProperties props;
    vkGetPhysicalDeviceProperties(devices[i], &props);
    /* record props.deviceName, vendorID, deviceID, apiVersion, driverVersion */
}
```

Selection rules must be stated. A reasonable order:

1. reject devices with no graphics queue family;
2. prefer `VK_PHYSICAL_DEVICE_TYPE_DISCRETE_GPU`;
3. prefer the requested vendor if one is named;
4. fail if no device satisfies the rule — do not fall back silently.

The lab's rule is `discrete-then-vendor` and it is unit-tested against synthetic
NVIDIA, AMD and Intel records. Those fixtures prove the selection logic; they do
not prove AMD or Intel hardware.

```text
gpu_device=ok index=0 name="NVIDIA GeForce RTX 3060" vendor=0x10de device=0x2504 type=discrete api=1.4.357 driver=620.73.4.0
gpu_api=ok instance=1.4.357 physical_devices=1 queue_family=0 device_local_mib=12288 device_extensions=290
```

### 3. Render offscreen, then read the pixels back

An offscreen render needs no surface, swapchain or window. That is deliberate:
it isolates rendering from presentation.

```c
/* create VkImage with VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT |
 * VK_IMAGE_USAGE_TRANSFER_SRC_BIT, allocate device-local memory,
 * render into it, then copy to a host-visible buffer. */
VkBufferImageCopy region = {
    .imageSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1},
    .imageExtent = {width, height, 1},
};
vkCmdCopyImageToBuffer(cmd, image, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
                       readback, 1, &region);
```

Details that decide whether the readback is correct:

- transition the image to `TRANSFER_SRC_OPTIMAL` with a barrier;
- respect `bufferRowLength` and the memory requirements alignment;
- use a format with a defined channel order (`VK_FORMAT_R8G8B8A8_UNORM` here);
- wait on a fence, not a sleep;
- hash the bytes, not a re-encoded PNG.

The lab writes PPM (`P6`, 8-bit RGB), 512×512, 786,447 bytes, and computes
SHA-256 over the pixel bytes:

```text
render=ok backend=vulkan device="NVIDIA GeForce RTX 3060" size=512x512 pixels=262144 digest=7178674595f28f493a2811b94797b268a6362ea8979c2a654f1094b9776ec18f image=artifacts/render-a.ppm distinct_red_buckets=13
render_deterministic=yes runs=2 size=512x512 digest=7178674595f28f493a2811b94797b268a6362ea8979c2a654f1094b9776ec18f compare=equal
image=ok name=render-a size=512x512 bytes=786447 distinct_colours=93520
```

Determinism is a property of this shader, this driver and this image. A
different driver may rasterize slightly differently; do not turn one digest into
a cross-vendor golden image.

### 4. Keep presentation a separate, real path

A Wayland client presents by creating a surface, attaching a buffer, committing,
and waiting for frame callbacks:

```c
wl_surface_attach(surface, buffer, 0, 0);
wl_surface_damage_buffer(surface, 0, 0, width, height);
wl_surface_commit(surface);
/* the compositor calls frame_done when it has consumed the commit */
```

The lab uses `wl_shm` with `WL_SHM_FORMAT_ARGB8888`, a private
`XDG_RUNTIME_DIR`, a headless weston output at 640×480, and 96 frames:

```text
weston=ok backend=headless socket=p10-gpu-present output=640x480
presentation=ok backend=weston-headless path=wl_shm frames=96 callbacks=96 size=512x512 commit_ms_p50=16.67 commit_ms_p99=16.88 scanout=no shared_memory=yes buffer_digest=893adcb00444b9d69ba4860e5bceabf890fe58c2b686b60ec2e2aabc393838c7
```

The frame callback is the evidence that the compositor consumed the commit. It
is not evidence that a monitor displayed it. `scanout=no` is explicit: weston's
headless backend composites into memory and has no KMS plane.

Two implementation traps:

- **Socket path length.** Wayland sockets live under `XDG_RUNTIME_DIR`; the
  108-byte `sockaddr_un` limit is easy to exceed in a deep project path. The lab
  uses `mkdtemp(prefix="p10-gpu-")` rather than a path inside the repository.
- **Implicit layers.** A host-installed Vulkan layer (vkBasalt, DLSS overlays)
  can inject a device or alter output. The lab sets
  `VK_LOADER_LAYERS_DISABLE=~implicit~` so the recorded digest belongs to its
  own code path.

### 5. If you want zero-copy, use dmabuf — and prove it

The zero-copy path exports a GPU allocation as a DMA-BUF and imports it into the
compositor:

```text
VkImage (VK_EXT_external_memory_dma_buf)
  → vkGetMemoryFdKHR(VK_EXTERNAL_MEMORY_HANDLE_TYPE_DMA_BUF_BIT_EXT)
  → zwp_linux_dmabuf_v1.create_params
  → zwp_linux_buffer_params_v1.create_immediate
  → wl_surface.attach
```

The EGL equivalent is `EGL_EXT_image_dma_buf_import` plus
`EGL_EXT_image_dma_buf_import_modifiers`. The hard parts are format and modifier
negotiation, pitch and offset, and implicit versus explicit fencing. A modifier
the compositor does not support fails at import, not at render.

The lab did not claim dmabuf. Its path is GPU render → host readback → `wl_shm`
upload → compositor. That is real presentation of real rendered pixels, with an
extra copy. Do not describe it as zero-copy or scanout.

### 6. Benchmark the path you actually measured

```text
bench=ok backend=vulkan frames=180 size=512x512 iterations=64 p50_ms=0.208 p95_ms=1.380 p99_ms=1.616 fps=1918.9 timing=wall-clock-cpu readback=no
```

Three disclosures make this honest:

- `timing=wall-clock-cpu` means CPU timestamps around submit/fence wait, not
  `vkCmdWriteTimestamp` GPU timestamps. It includes driver overhead.
- `readback=no` means the benchmark measures render submission, not the
  readback or the compositor.
- The workload is a 512×512 fullscreen shader with 64 iterations on one GPU.
  It is not a game, a compute benchmark or a cross-vendor comparison.

A 16.67 ms commit interval in the presentation path is the compositor's 60 Hz
cadence, not a GPU frame time. Do not mix the two numbers.

### 7. Exercise the negative paths

A probe that only works on the happy path cannot tell you why production failed:

| Injection | Expected result | Observed |
| --- | --- | --- |
| `VK_ICD_FILENAMES=/nonexistent.json` | instance creation fails cleanly | `vulkan=unavailable reason=vkCreateInstance result=-9`, exit 2 |
| device index 99 | no crash, explicit error | `device=missing requested=99 available=1 reason=index-out-of-range`, exit 3 |
| no compositor / no `WAYLAND_DISPLAY` | presentation unavailable, render still works | `presentation=unavailable reason=wayland-connect`, exit 4 |

Exit codes are part of the interface. A test harness needs to distinguish
"hardware absent" from "API unavailable" from "presentation unavailable".

## Failure modes

| Symptom | Mechanism | Detection | Mitigation |
| --- | --- | --- | --- |
| `vulkaninfo` works but render is slow | Software ICD (lavapipe) selected | ICD filename, device type, renderer string | Remove or de-prioritize software ICD; assert vendor/device |
| Device enumerated, `vkCreateDevice` fails | Missing queue family or extension | Validation layers, `VkResult` | Check queue flags and extensions before creating |
| Black or garbled image | Wrong format, missing barrier, bad row pitch | Digest, distinct-colour count, PPM inspection | Explicit layout transitions, format tests, readback tests |
| Non-deterministic digest | Uninitialized memory, time-based shader, layer injection | Two-run digest compare | Deterministic shader, zero-init, disable implicit layers |
| Compositor never calls frame_done | No commit, wrong surface role, buffer never attached | `presentation=unavailable`, weston log | xdg-shell role, damage, commit, poll timeout |
| dmabuf import fails | Unsupported modifier or format | `zwp_linux_buffer_params_v1.failed` | Negotiate modifiers, fall back to shm, label the path |
| Screenshot looks right but no frame was presented | Stale front buffer or offscreen path | Frame callbacks, commit count | Instrument the compositor path, not the screenshot |
| Benchmark looks impossibly fast | GPU timestamps missing, work optimized away, no fence | Compare with wall clock, disable optimizations | Fence wait, real workload, state timing source |
| Socket connect fails | Path exceeds `sockaddr_un` limit or wrong permissions | `wayland-connect` error | Short private runtime dir, mode 0700 |
| Works on one vendor, fails on another | Format/modifier/driver difference | Vendor fixture tests, real second GPU | Test on hardware; never infer from fixtures |

## Validation

Executed on CachyOS, kernel 7.3.6, NVIDIA driver 620.73.4.0, weston 15.0.1:

| Gate | Evidence |
| --- | --- |
| Hardware detected | `vendor=0x10de device=0x2504 type=discrete`, 12,288 MiB device-local |
| API initialized | Vulkan 1.4.357, 1 physical device, graphics queue family 0, 290 device extensions |
| Rendered | 512×512, 262,144 pixels, digest `717867…`, 13 red buckets |
| Read back | PPM 786,447 bytes, 93,520 distinct colours, two identical runs |
| Presented | 96 frames, 96 `wl_surface.frame` callbacks, weston headless, `scanout=no` |
| Benchmarked | 180 frames, p50 0.208 ms, p95 1.380 ms, p99 1.616 ms, wall-clock CPU |
| Negative paths | missing ICD (exit 2), bad device (exit 3), no compositor (exit 4) |
| Cleanup | weston stopped, private runtime directory removed |

What this does not prove:

- **Physical display or scanout.** No KMS plane, no monitor, no HDMI/DP path.
- **AMD or Intel hardware.** Four synthetic device records exercise selection
  logic only; no AMD/Intel GPU was present.
- **dmabuf or zero-copy.** The path is `wl_shm` with a host readback copy.
- **GPU timestamps.** The benchmark is CPU wall clock around submission.
- **Cross-driver determinism.** One digest on one driver is not a golden image.
- **Compositor variety.** Only weston's headless backend, not GNOME/KDE/Sway,
  and no hardware compositing.
- **Sustained load or thermal behaviour.** 180 frames is a smoke benchmark, not
  a soak or a thermal profile.
- **Multi-GPU or hot-plug.** One device, no runtime device loss.

## Sources and related pages

- Vulkan specification:
  <https://registry.khronos.org/vulkan/specs/latest/html/vkspec.html>.
- Vulkan guide: <https://docs.vulkan.org/guide/latest/>.
- Wayland protocol documentation:
  <https://wayland.freedesktop.org/docs/html/>.
- weston manual:
  <https://gitlab.freedesktop.org/wayland/weston/-/blob/main/man/weston.1.xml>.
- DRM/KMS: <https://docs.kernel.org/gpu/drm-kms.html>.
- EGL registry: <https://registry.khronos.org/EGL/>.
- Mesa environment variables:
  <https://gitlab.freedesktop.org/mesa/mesa/-/blob/main/docs/envvars.rst>.
- Production GPU presentation:
  `references/platforms/linux/production-gpu-presentation.md`.
- Graphics fundamentals: `references/application-types/games/advanced-graphics.md`.
- Hardware inventory:
  `references/platforms/linux/linux-first-linux-hardware-gpu.md`.
- Evidence dimensions: [evidence-at-scale.md](../../engineering/method/evidence-at-scale.md).
- Scale map: [index.md](../../engineering/operations/scale-index.md).
