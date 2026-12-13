---
title: "Media and system applications: clocks, codecs, devices and privileged access"
topic: "application-types/media/media-and-system-applications"
scope: "Engineering audio/video, imaging, file-management, monitoring, security, virtualization and audio-plugin applications, with pipeline models, platform APIs, packaging and test limits"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://gstreamer.freedesktop.org/documentation/
  - https://ffmpeg.org/documentation.html
  - https://docs.pipewire.org/
  - https://libvips.github.io/libvips/
  - https://libvirt.org/docs.html
  - https://docs.kernel.org/admin-guide/cgroup-v2.html
related:
  - references/platforms/linux/desktop-frameworks.md
  - references/application-types/games/graphics-apis.md
  - references/engineering/performance/performance.md
---

# Media and system applications

These applications sit close to the operating system. Media apps are driven by
clocks and codecs; file managers by change notifications and permissions; system
tools by sampling and privilege; hypervisors by isolation and device models.
The common failure is treating them as ordinary CRUD programs with a progress
bar.

## Contents

- Pipeline, playback, transcoding and PipeWire
- Editing, images, files, monitoring and security
- Virtualization, plugins, packaging and failures

## When to use this page

- Building a player, recorder, transcoder, editor or audio tool.
- Writing a file manager, thumbnailer, launcher or desktop search tool.
- Building a monitor, tray utility or diagnostic tool that samples the OS.
- Choosing between containers and virtual machines, or wrapping QEMU/libvirt.
- Designing an audio plugin or a host that loads untrusted plugins.
- Packaging a media application with codec and sandbox constraints.

Toolkit selection lives in `references/platforms/linux/desktop-frameworks.md` and
`references/platforms/windows/application-frameworks.md`; GPU pipeline details live in
`references/application-types/games/graphics-apis.md`.

## The media pipeline model

A media pipeline is a graph with a clock:

```text
source -> demux -> decode -> convert/resample -> process -> sync -> sink
             |                                   |
          metadata                            compositor
```

Each element negotiates capabilities (format, resolution, sample rate, colour
space). Most "unsupported format" failures are negotiation failures, not missing
codecs. Each buffer carries a presentation timestamp; the sink schedules it
against a clock. A/V sync is a clock problem, not a decode-speed problem.

| Concern | Question |
| --- | --- |
| Time base | Which clock and timestamp domain does each stage use? |
| Latency | How much buffering is allowed before interaction feels wrong? |
| Format | Is conversion done once, at the boundary, or per frame? |
| Colour | Is processing in linear light, and is an ICC profile attached? |
| Audio | Are sample rate, channel layout and sample format explicit? |
| Backpressure | What happens when the sink is slower than the source? |
| Errors | Does a decode error stop the pipeline or skip the frame? |

## Playback and capture with GStreamer

GStreamer is a graph API with command-line tools for diagnosis. Test the graph
before writing UI code:

```bash
gst-launch-1.0 -v videotestsrc ! videoconvert ! autovideosink
gst-launch-1.0 -v audiotestsrc ! audioconvert ! autoaudiosink
```

For a file, let the demuxer and decoder be selected dynamically:

```bash
gst-launch-1.0 filesrc location=sample.mp4 ! qtdemux name=d \
  d.video_0 ! h264parse ! avdec_h264 ! videoconvert ! autovideosink
```

In an application, create a pipeline, connect the bus, and handle `ERROR` and
`EOS` messages without polling from the UI thread. Use `playbin`/`uridecodebin`
for simple playback and an explicit pipeline when you need a specific clock,
sink or processing element.

Capture is the same graph in reverse. A recorder must decide whether it captures
the compositor (portal/PipeWire), a window or the framebuffer; each has different
latency, permission and colour behaviour.

## Transcoding with FFmpeg

FFmpeg is both a CLI and a library stack: `libavformat` (containers),
`libavcodec` (codecs), `libavfilter` (filters), `libswscale` (images) and
`libswresample` (audio). Use the CLI to establish the recipe, then embed the
libraries only if the application needs programmatic control.

```bash
ffprobe -v error -show_entries \
  stream=index,codec_name,width,height,r_frame_rate,sample_rate,channels \
  -of json input.mp4

ffmpeg -i input.mkv -c:v libx264 -crf 20 -preset medium \
  -c:a aac -b:a 160k -movflags +faststart output.mp4
```

Rules that prevent corrupted output:

- Transcode audio and video in one command unless you deliberately want separate
  passes; timestamp discontinuity causes drift.
- Set `-movflags +faststart` for progressive MP4 playback over HTTP.
- Do not copy a codec into a container that does not support it; remux and
  transcode are different operations.
- Preserve rotation/colour metadata, or explicitly normalise it.
- Treat codec patent/licence terms as a product decision, especially for
  distributed binaries.

## PipeWire and PulseAudio

PipeWire is the modern Linux audio and video graph; PulseAudio clients are
served through compatibility. Use the graph tools before blaming the app:

```bash
pw-top                 # per-node quantum, rate and xrun counters
pw-cli info 0          # graph and driver information
wpctl status           # devices, sinks, sources and default routes
pactl info             # PulseAudio-compatible view
```

Latency is set by the quantum and sample rate, not only by the application
buffer. Small quanta reduce latency and increase CPU wakeups; too small a buffer
causes xruns under load. Test with the real device and a realistic graph, not
only the null sink.

On Windows, choose WASAPI shared or exclusive mode deliberately; on macOS, Core
Audio exposes similar device and clock concepts. Buffer sizes are not portable.

## Non-linear editing

An editor is a database of clips, tracks, effects and transitions plus a renderer.
The timeline model should be independent of the preview widget.

- Use a rational time base (frames or samples), not floating-point seconds.
- Seek by keyframe first, then decode forward to the exact frame.
- Keep proxies for editing and original media for final render; store the
  relationship explicitly.
- Composite in a defined colour space and output with an explicit transfer
  function.
- Separate preview quality from export quality; do not let a preview setting
  leak into the final encode.
- Make renders resumable: a crash at 90% should not discard completed segments.

## Image applications

Image editors combine decode, colour management, a pixel pipeline, undo and
export. For batch work, use a library rather than a GUI automation script.

```bash
# libvips: streaming, low-memory resize
vips resize input.jpg output.jpg 0.5

# ImageMagick: convenient single-image operations
magick input.png -resize 50% -strip output.png
```

OpenCV is appropriate for computer vision, not for colour-accurate photo
editing. A minimal Python read/process/write path:

```python
import cv2

image = cv2.imread("input.png", cv2.IMREAD_COLOR)
if image is None:
    raise SystemExit("could not decode input.png")
gray = cv2.cvtColor(image, cv2.COLOR_BGR2GRAY)
cv2.imwrite("gray.png", gray)
```

Photo applications must apply EXIF orientation, preserve or convert ICC
profiles, and choose gamma-encoded or linear processing. Resizing in the wrong
space changes brightness and edges; a plain 8-bit sRGB pipeline clips HDR and
wide-gamut content silently.

## File managers and desktop integration

A file manager is a permission-sensitive shell over several APIs:

- Enumerate and watch directories without blocking the UI.
- Resolve MIME types and default applications.
- Use the platform trash specification, not a private `.trash` folder.
- Generate thumbnails out of process and cache them with invalidation.
- Move files across filesystems by copy-then-delete with rollback.
- Ask the portal for access when sandboxed; do not assume `$HOME` is writable.

On Linux, GIO/GVfs abstracts local/remote files, mounts and trash. `inotify` has
watch limits and coalesces events; it is not a filesystem journal. Check limits:

```bash
cat /proc/sys/fs/inotify/max_user_watches
inotifywait -m -r "$HOME/Documents"
```

On Windows, `ReadDirectoryChangesW` provides change notifications with its own
buffer and overflow behaviour. On macOS, FSEvents is the directory-tree API.
Every one of them can drop or coalesce events; reconcile with a rescan rather
than assuming a perfect event stream.

## System monitors and diagnostic tools

Sampling is the product. Read counters twice and compute deltas; a single
snapshot of `/proc/stat` is meaningless.

```bash
ps -eo pid,comm,%cpu,%mem --sort=-%cpu | head
cat /proc/pressure/cpu
cat /sys/fs/cgroup/cpu.stat
```

Use cgroup v2 files for container-aware CPU, memory and I/O accounting. Read
`/proc/<pid>/status` and `/proc/<pid>/smaps_rollup` for per-process memory, and
remember that RSS double-counts shared pages. Polling hundreds of processes every
100 ms can cost more CPU than the workload being observed.

eBPF gives kernel-side aggregation without copying every event to user space;
`bpftrace` is useful for diagnosis, not as an unprivileged application runtime:

```bash
sudo bpftrace -e 'tracepoint:syscalls:sys_enter_openat { @[comm] = count(); }'
```

Privilege, kernel and BTF availability vary. A production monitor needs a
documented `/proc` fallback and should not ship unnecessary capabilities.

## Security tools

Security software often needs elevated access, making it a high-value target.
Split the privileged helper from the UI, expose a small typed IPC contract,
authenticate the caller, and log security-relevant actions without secrets.

Use sandboxes and capabilities rather than running everything as root. Validate
paths and archive members, refuse symlink traversal, and treat signatures as one
signal, not proof of safety.

## Emulators and virtualization

Emulators reproduce a machine; hypervisors virtualize one. Both need a device
model, memory map, interrupt model and deterministic time source.

```bash
qemu-system-x86_64 -enable-kvm -m 4096 -smp 4 \
  -drive file=disk.qcow2,if=virtio
virsh list --all
virsh snapshot-create-as guest baseline "before upgrade"
```

KVM provides hardware virtualization; QEMU device emulation; libvirt management
and policy. Use virtio and verify guest drivers. Snapshots are not backups.

Containers share the host kernel and are not a VM-equivalent security boundary.
Use a VM when the threat model requires kernel isolation, a different kernel or
untrusted device passthrough. Test suspend/resume, snapshot restore and upgrades.

## Audio plugins

LV2, VST3 and CLAP differ in licensing, packaging and host APIs. The real-time
thread must not allocate, lock, block on I/O or throw. Pre-allocate buffers, use
lock-free queues for UI/audio communication, and handle denormals and rate changes.

Test with `lv2lint`, `pluginval` (VST3) or the CLAP tools plus a real host. Test
zero-length buffers, bypass, mono/stereo, offline render and rate conversion.

## Packaging and sandboxing

Media applications face codec, patent and sandbox constraints that ordinary
apps do not.

- Flatpak sandboxes files and devices; declare portals and device permissions.
  Codec support comes from runtime extensions, not arbitrary bundled libraries.
- AppImage bundles dependencies but must respect the host audio/display stack.
- Windows installers should not require a system codec pack; use Media Foundation
  or ship a licensed decoder deliberately.
- macOS needs hardened runtime, notarisation and microphone/camera descriptions.

## Performance and testing

Measure the end-to-end property the user experiences:

| Application | Metric |
| --- | --- |
| Player | Startup time, dropped frames, A/V drift, seek latency |
| Recorder | Dropped samples, encoder queue depth, file integrity after crash |
| Editor | Timeline scrub latency, render throughput, peak memory |
| Image tool | Decode+resize time, peak RSS, colour delta |
| Monitor | Sampling overhead, missed intervals, UI update cost |
| Emulator | Guest boot time, frame time, snapshot restore time |
| Audio plugin | xruns, CPU per block, tail behaviour, denormal cost |

Golden-frame comparison catches colour and scaling regressions; hash exact
output only when deterministic. Record hardware, driver, runtime and samples.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Video plays with no audio | Missing audio sink or codec | Inspect pipeline negotiation and bus errors |
| A/V drift after an hour | Independent clocks or timestamp reset | Use one pipeline clock and preserve timestamps |
| Clicks during playback | Buffer underrun/xrun | Increase quantum or reduce real-time work |
| Colours shift after resize | Wrong colour space or missing profile | Process in linear light and preserve ICC |
| File manager misses changes | inotify overflow or coalescing | Rescan on overflow; do not trust a perfect stream |
| VM is slow | Emulated devices or no KVM | Use virtio and hardware virtualization |
| Plugin crashes host | Real-time allocation or ABI mismatch | Preallocate, validate host/plugin ABI |

## Verification

Decode one real file, render one frame or audio block, and verify it with
`ffprobe`, a golden image or an audio analyser. No device behaviour was tested.

## Sources

- GStreamer documentation: <https://gstreamer.freedesktop.org/documentation/>
- FFmpeg documentation: <https://ffmpeg.org/documentation.html>
- PipeWire documentation: <https://docs.pipewire.org/>
- libvips documentation: <https://libvips.github.io/libvips/>
- libvirt documentation: <https://libvirt.org/docs.html>
- Linux cgroup v2 documentation:
  <https://docs.kernel.org/admin-guide/cgroup-v2.html>

## Related

- `references/application-types/games/graphics-apis.md` for GPU and shader pipeline details.
- `references/engineering/performance/performance.md` for profiling and measurement method.
- `references/platforms/linux/desktop-frameworks.md` for toolkit and Wayland choices.
