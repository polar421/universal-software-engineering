---
title: "GPU portability on Linux: DRM, PCI, Mesa, EGL, Vulkan and GBM across NVIDIA, AMD and Intel"
topic: "platforms/linux/gpu-portability"
scope: "How to inventory a Linux GPU from sysfs and DRM, classify NVIDIA/AMD/Intel correctly, initialize EGL surfaceless, verify offscreen rendering on hardware and llvmpipe, and keep detection, API initialization, rendering and presentation as separate claims"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.kernel.org/gpu/drm-kms.html
  - https://docs.kernel.org/gpu/amdgpu/index.html
  - https://docs.kernel.org/gpu/i915.html
  - https://docs.mesa3d.org/
  - https://docs.mesa3d.org/drivers/llvmpipe.html
  - https://registry.khronos.org/EGL/
  - https://registry.khronos.org/vulkan/
  - https://gitlab.freedesktop.org/mesa/libgbm
related:
  - references/platforms/linux/production-gpu-presentation.md
  - references/platforms/linux/linux-first-linux-hardware-gpu.md
  - references/application-types/games/advanced-graphics.md
  - references/engineering/performance/performance.md
  - references/platforms/linux/infrastructure-index.md
  - references/engineering/method/evidence-model.md
---

# GPU portability on Linux

## Contents

- [Workflow](#workflow)
- [Failure modes](#failure-modes)
- [Validation](#validation)
- [Security and operational notes](#security-and-operational-notes)
- [Sources and related pages](#sources-and-related-pages)

Most "GPU support" claims collapse four different events into one word:

1. the kernel found a device and bound a driver;
2. a graphics API initialized a device or context;
3. a draw produced verified pixels;
4. a frame reached a visible surface.

A machine can pass 1 and 2 and fail 3; a headless server can pass 3 and have no
surface at all; a compositor can present a frame that was rendered by a different
device. Phase 8 separated these for one NVIDIA GPU. This page generalizes the
inventory and portability parts using `labs/gpu-vendor-matrix`, and states
plainly where the evidence stops.

The lab host has one physical GPU: an NVIDIA GA106 RTX 3060 on the proprietary
driver. AMD and Intel classification is verified against fixtures, not hardware.
The software path is Mesa llvmpipe through EGL, not a software Vulkan device.

## Workflow

### 1. Inventory from the kernel, not from a vendor list

The stable entry point is `/sys/class/drm`:

```bash
ls -l /sys/class/drm/
# card1 -> ../../devices/pci0000:00/0000:00:01.0/0000:01:00.0/drm/card1

readlink -f /sys/class/drm/card1/device
cat /sys/class/drm/card1/device/vendor    # 0x10de
cat /sys/class/drm/card1/device/device    # 0x2504
cat /sys/class/drm/card1/device/driver/module/name  # nvidia
ls /dev/dri/                               # card1 renderD128
```

A DRM card path contains both the PCI bridge and the GPU address. The parser
must take the **last** address (`0000:01:00.0`), not the first
(`0000:00:01.0`). Taking the first is a common bug that attributes the GPU to
the wrong PCI slot.

The render node (`renderD128`) is the device a compute or headless renderer
opens; the card node is the one a display server uses for modesetting. They are
not interchangeable, and a render node can exist without a connected display.

### 2. Classify the vendor by PCI ID

| Vendor | PCI vendor ID | Kernel drivers | Userspace driver stack |
| --- | --- | --- | --- |
| NVIDIA | `0x10de` | `nvidia`, `nouveau` | NVIDIA proprietary or Mesa Nouveau/NVK |
| AMD | `0x1002` | `amdgpu`, `radeon` | Mesa RADV (Vulkan), RadeonSI (GL), radeonsi |
| Intel | `0x8086` | `i915`, `xe` | Mesa ANV (Vulkan), Iris (GL) |
| Unknown | anything else | do not guess | report `unknown` |

The lab's classifier also checks driver compatibility, so a `0x10de` device
bound to `amdgpu` is reported as inconsistent rather than silently accepted.
Classification is a parsing decision; it is not proof that the userspace stack
for that vendor is installed or working.

### 3. Ask each API what it sees

DRM tells you the kernel bound a driver. It does not tell you EGL or Vulkan can
use it.

```bash
vulkaninfo --summary
eglinfo -B
```

Observed on the lab host:

```text
vulkan=ok index=0 instance=1.4.363 device=NVIDIA GeForce RTX 3060 type=discrete api=1.4.357 driver=NVIDIA vendor_id=0x10de
egl=ok vendor=NVIDIA client_apis=OpenGL_ES OpenGL renderer=NVIDIA GeForce RTX 3060/PCIe/SSE2
vulkan_icds=1 software_icd=absent
```

`vulkaninfo --summary` can enumerate a device without initializing a swapchain;
that is still useful. The lab treats Vulkan enumeration and EGL context creation
as separate evidence. A missing ICD is reported, not installed.

Vulkan ICD discovery:

```bash
ls /usr/share/vulkan/icd.d/
cat /usr/share/vulkan/icd.d/*.json
```

`VK_ICD_FILENAMES` and `VK_INSTANCE_LAYERS` change what the loader sees. A
failure test points `VK_ICD_FILENAMES` at a nonexistent file and expects
`vulkan=unavailable`, not a crash.

### 4. Initialize EGL without a window

Surfaceless EGL is the smallest path that proves a driver initialized:

```c
display = eglGetPlatformDisplay(EGL_PLATFORM_SURFACELESS_MESA,
                                EGL_DEFAULT_DISPLAY, NULL);
eglInitialize(display, &major, &minor);
eglBindAPI(EGL_OPENGL_ES_API);
context = eglCreateContext(display, config, EGL_NO_CONTEXT, attribs);
```

No X11, Wayland, GBM surface or DRM master is required. A successful context
means the driver loaded and created a GLES context; it does not mean a draw
worked. The lab immediately renders a deterministic scene into an FBO and
verifies the pixels.

To select Mesa's software rasterizer rather than the hardware vendor, set both
the EGL vendor JSON and the software hint:

```bash
__EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json \
LIBGL_ALWAYS_SOFTWARE=1 \
./build/gpu-probe --render artifacts/software.ppm --backend hardware
```

`LIBGL_ALWAYS_SOFTWARE=1` alone is not enough when an explicit hardware display
has already been selected; the Mesa EGL vendor file is what makes the backend
choice honest.

### 5. Render a deterministic scene and verify it

The lab renders a 128×128 RGBA8 FBO with one shader and hashes the RGBA bytes
with FNV-1a. It renders twice and requires the same digest, then checks that the
image is non-uniform (a black frame would also be deterministic).

Observed:

```text
selftest=ok backend=hardware digests=2 digest=5bbdc6f3774ead97 non_uniform=16039
render=ok backend=hardware digest=5bbdc6f3774ead97 pixels=16384 size=128x128
egl_vendor=Mesa Project
gl_renderer=llvmpipe (LLVM 23.1.5, 256 bits)
render=ok backend=mesa-llvmpipe digest=43d725de3445cc8b pixels=16384 size=128x128
```

The two digests differ. That is expected: different rasterizers, different
rounding and precision. The lab reports both and does not claim byte-identical
cross-driver output. A digest is a content check for this scene, not a
cryptographic identity.

### 6. Treat GBM as an allocation path, not a display path

GBM is how a compositor allocates buffers from a DRM device:

```c
device = gbm_create_device(render_node_fd);
gbm_device_get_backend_name(device);
```

Opening the render node and creating a GBM device proves the node is usable for
allocation. It does **not** prove buffer allocation with a specific format
modifier, scanout, DRM master, or compositor import. The lab stops at device
creation and records `gbm=ok node=/dev/dri/renderD128 backend=nvidia`.

### 7. Keep presentation separate

This lab creates no window and no swapchain. `presentation=none` is a deliberate
result, not a missing feature to hide. Presentation needs a display server, a
surface, a swapchain and a compositor capture; Phase 8's
`labs/linux-gpu-presentation` covers one X11/XWayland path on the same NVIDIA
host, including a compositor screenshot. Neither lab proves front-buffer
readback, vsync, frame pacing or a benchmark.

### 8. Test absent hardware with fixtures

The classifier is pure text transformation, so AMD and Intel can be tested
without their hardware:

```text
tests/fixtures/vendors.json      0x10de, 0x1002, 0x8086, 0xffff
tests/fixtures/vulkan-amd.txt    synthetic RADV summary
tests/fixtures/vulkan-intel.txt  synthetic ANV summary
classify=ok nvidia=1 amd=0 intel=0 unknown=0 fixtures=5
```

Fixture tests prove parsing and policy, not driver behavior. A page that says
"AMD supported" because a fixture parsed is lying. The correct statement is:
"the classifier recognizes AMD PCI IDs and RADV summaries; no AMD device was
initialized or rendered."

### 9. Record the failure paths

The lab exercises four:

| Case | Expected observation |
| --- | --- |
| No DRM card in a synthetic sysfs root | exit 3, `failure=no-drm-card` |
| No EGL vendor JSON | exit 2, `failure=no-egl-vendor` |
| `VK_ICD_FILENAMES` points at a missing file | `vulkan=unavailable`, exit 0 because DRM still works |
| Missing render node | reported, no crash |

A failure path that returns 0 but reports the limitation is acceptable when the
command's primary job (inventory) still succeeded. The assertion must be on the
reported line, not only the exit code.

## Failure modes

| Symptom | Likely cause | Next step |
| --- | --- | --- |
| `eglInitialize` fails | no driver, wrong vendor JSON, no render node | `eglinfo -B`, check `/dev/dri`, check `EGL_VENDOR_LIBRARY_FILENAMES` |
| EGL succeeds, render is all zero | no draw, wrong VBO/pointer, FBO incomplete | check `glCheckFramebufferStatus`, clear colour, shader compile |
| `glGetError` after draw | wrong API or context | bind GLES API, use GLES2 entry points |
| Vulkan enumerates but no device | ICD present but loader cannot open it | `VK_LOADER_DEBUG=all`, check ICD JSON path and permissions |
| Software render still uses NVIDIA | only `LIBGL_ALWAYS_SOFTWARE` set | select Mesa EGL vendor JSON as well |
| GBM creation fails | render node permission, driver mismatch | check `ls -l /dev/dri/renderD*`, group membership |
| AMD/Intel fixture parses but hardware absent | fixture is not hardware | report classification only, never "tested" |
| Digest differs between backends | different rasterizer | report both; do not force equality |

## Validation

A credible GPU portability run records, at minimum:

1. **Inventory:** DRM card, PCI address, vendor ID, device ID, bound driver and
   render node.
2. **Classification:** vendor mapping and driver compatibility, including an
   unknown ID and fixtures for absent vendors.
3. **API initialization:** EGL vendor, client APIs, GL/GLES version; Vulkan
   instance/device/API version and ICD count.
4. **Rendering:** a deterministic offscreen draw with two identical digests on
   the same backend, a non-uniform image and a recorded digest.
5. **Second backend:** llvmpipe or another software path, with its own digest and
   an explicit statement that equality is not expected.
6. **Allocation:** GBM device creation on the real render node.
7. **Failures:** no DRM, no EGL vendor, bad Vulkan ICD, missing render node.
8. **Presentation:** either a real compositor capture or `none`.

The lab's exact markers are:

```text
inventory=ok gpus=1 render_nodes=1 vendors=nvidia
classify=ok nvidia=1 amd=0 intel=0 unknown=0 fixtures=5
render=ok backend=hardware digest=5bbdc6f3774ead97
render=ok backend=mesa-llvmpipe digest=43d725de3445cc8b
gbm=ok node=/dev/dri/renderD128 backend=nvidia
matrix=ok hardware=nvidia software=mesa-llvmpipe vendors_detected=1 vendors_classified=5
presentation=none
```

### What this does not prove

- **AMD or Intel hardware.** No `amdgpu`, `radeon`, `i915` or `xe` device was
  opened. Their classification is fixture-tested only.
- **AMD/Intel rendering.** RADV/ANV behavior, shader compiler differences and
  driver bugs are untested.
- **Software Vulkan.** No lavapipe ICD is installed; `vulkan_software=absent`.
- **Presentation.** No window, swapchain, compositor or vsync.
- **Performance.** No frame time, throughput or driver comparison. llvmpipe is
  a correctness fallback, not a benchmark target.
- **Multi-GPU or hotplug.** One GPU, one driver, one kernel.
- **Firmware or kernel module behavior.** The lab reads the bound driver and
  uses it; it does not load, unload or reflash anything.

## Security and operational notes

- Inventory is read-only (`/sys/class/drm`, PCI attributes). GBM opens the
  render node read-write but performs no modeset or DRM master ioctl.
- No root, container privilege or device passthrough is required.
- A compromised driver or firmware can falsify every result on this page. The
  GPU stack is outside the lab's trust boundary.
- `VK_ICD_FILENAMES` and `EGL_VENDOR_LIBRARY_FILENAMES` are user-controlled; a
  malicious ICD JSON can point at arbitrary code. Treat them as configuration,
  not as trusted input.
- Render digests and PPMs are evidence, not release artifacts. They are
  regenerated, not committed.

## Sources and related pages

- Kernel DRM/KMS and amdgpu/i915 documentation:
  <https://docs.kernel.org/gpu/drm-kms.html>, <https://docs.kernel.org/gpu/amdgpu/index.html>.
- Mesa, llvmpipe and libgbm: <https://docs.mesa3d.org/>,
  <https://docs.mesa3d.org/drivers/llvmpipe.html>.
- EGL and Vulkan registries: <https://registry.khronos.org/EGL/>,
  <https://registry.khronos.org/vulkan/>.
- Phase 8 GPU presentation, including the one compositor-captured frame:
  `references/platforms/linux/production-gpu-presentation.md`.
- Linux hardware overview: `references/platforms/linux/linux-first-linux-hardware-gpu.md`.
- Graphics internals: `references/application-types/games/advanced-graphics.md`.
- Evidence model: [evidence-model.md](../../engineering/method/evidence-model.md).
- Infrastructure map: [index.md](infrastructure-index.md).
