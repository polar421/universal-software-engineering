---
title: "Multimedia engineering: pipelines, clocks, codecs and real-time media"
topic: "application-types/media/advanced-multimedia"
scope: "How to design, build, debug and verify audio, video and image pipelines with FFmpeg, GStreamer, PipeWire and platform media stacks"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://ffmpeg.org/documentation.html
  - https://gstreamer.freedesktop.org/documentation/
  - https://docs.pipewire.org/
  - https://learn.microsoft.com/windows/win32/medfound/microsoft-media-foundation-sdk
  - https://developer.apple.com/documentation/avfoundation
related:
  - references/application-types/games/graphics-apis.md
  - references/application-types/desktop/advanced-desktop.md
  - references/application-types/media/media-and-system-applications.md
  - references/platforms/linux/desktop-integration.md
---

# Multimedia engineering

Multimedia software is clocked dataflow. A source produces samples or frames,
a graph transforms them, and a sink presents or stores them against a clock.
Almost every hard bug is a disagreement about time, format or ownership rather
than a missing codec. This page covers the production mechanics behind players,
recorders, editors, transcoders, streamers and real-time audio tools. It supports
**coverage level 3 (advanced engineering)**; runtime internals of a specific
codec or GPU driver are out of scope and are linked where relevant.

## Contents

- [Use and model](#when-to-use-this-page) · [Clocks](#time-clocks-and-av-synchronisation) · [Latency](#latency-budgets)
- [FFmpeg](#ffmpeg-recipe-first-library-second) · [GStreamer](#gstreamer-elements-pads-caps-and-the-bus) · [PipeWire](#linux-audio-pipewire-and-pulseaudio) · [Audio](#audio-processing)
- [Video](#video-decode-and-encode) · [Images](#image-processing-and-colour) · [Containers](#containers-and-codecs) · [Hardware](#hardware-acceleration-and-zero-copy)
- [Streaming](#streaming-and-adaptive-delivery) · [Capture](#real-time-capture-monitoring-and-recording) · [Platforms](#platform-notes) · [Performance](#performance-and-testing)
- [Failures](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- Building a player, recorder, transcoder, editor, streamer or audio tool.
- Debugging A/V drift, dropped frames, clicks, colour shifts or seek latency.
- Choosing between a CLI recipe, FFmpeg libraries, GStreamer or a platform API.
- Deciding where conversion, resampling and colour processing belong.
- Adding hardware decode/encode without breaking the software fallback.

Toolkit choices live in `references/application-types/desktop/advanced-desktop.md`; GPU mechanics in
`references/application-types/games/graphics-apis.md`; performance method in
`references/engineering/performance/performance.md`.

## The pipeline model

```text
source -> demux -> decode -> convert -> process -> sync -> sink
             |                 |            |
          metadata         resample      compositor
```

Each stage negotiates a format with its neighbour. A buffer carries a timestamp
and a duration; a sink schedules it against a clock. The graph is pull-based at
the sink and push-based at the source, with queues absorbing short mismatches.
A queue that grows without bound converts a timing problem into a memory leak.

| Concern | Question to answer before writing code |
| --- | --- |
| Time base | Which clock and timestamp domain does each stage use? |
| Format | Is conversion done once at a boundary, or per frame? |
| Ownership | Who frees the buffer, and can it be shared zero-copy? |
| Latency | How much buffering is allowed before interaction feels wrong? |
| Backpressure | What happens when the sink is slower than the source? |
| Errors | Does one bad frame stop the graph, or get skipped and logged? |
| Colour | Is processing in linear light, and is an ICC profile attached? |
| Audio | Are sample rate, channel layout and sample format explicit? |

Three rules prevent most integration bugs:

1. **Negotiate explicitly.** Name the format you need (`NV12`, `yuv420p`, 48 kHz
   stereo) at the boundary and convert once. Do not assume the decoder emits
   the format the encoder wants.
2. **Keep one clock.** Mixing wall-clock timers, device timestamps and PTS
   values produces drift that looks like a codec bug.
3. **Own buffers deliberately.** Copying is safe and expensive; zero-copy needs
   a lifetime contract that survives seek, pause and format change.

## Time, clocks and A/V synchronisation

A decoded frame has a presentation timestamp (PTS) and, for codecs with
reordering, a decode timestamp (DTS). Both are integers in a rational time base,
not seconds. Convert with the stream's time base rather than assuming
milliseconds:

```c
int64_t pts_us = av_rescale_q(frame->pts, stream->time_base, (AVRational){1, 1000000});
```

FFmpeg exposes `AVStream.time_base`; GStreamer uses nanoseconds and
`GstClockTime`. In GStreamer, **stream time** is the position in the media,
**running time** is stream time adjusted by the pipeline base time, and the
**pipeline clock** is what sinks follow. A live source has no meaningful base
time until the pipeline configures it, which is why it reports
`GST_CLOCK_TIME_NONE` where a file pipeline does not.

A/V sync is a master-clock decision. The audio sink is usually master because
glitches are more audible than a repeated video frame; video drops or repeats
frames to follow. Separate pipelines have separate clocks and will drift. After
a seek that resets timestamps, rebase both streams together.

| Symptom | Likely cause | Check |
| --- | --- | --- |
| Audio leads video by a constant offset | Latency compensation missing | Measure with a clap or flash test; apply one offset at the sink |
| Drift grows over time | Independent clocks or timestamp reset | Compare PTS deltas against the pipeline clock over ten minutes |
| Sync is correct until seek | Only one stream rebased | Inspect post-seek PTS on both streams |
| Video stutters while audio is clean | Video sink cannot keep up | Check queue depth, decoder load and display refresh |

For editing, store time as rational frames or samples; 29.97 fps is not exact
in binary floating point and rounding accumulates across cuts.

## Latency budgets

Latency is the sum of every buffer and stage, not a codec property. Worked
example: 48 kHz audio with a 512-frame quantum.

| Stage | Budget |
| --- | ---: |
| Audio quantum (512 frames at 48 kHz) | 10.7 ms |
| Two periods of buffering | 21.3 ms |
| Capture and encode (two video frames at 30 fps) | 66.7 ms |
| Compositor and display (one to two frames at 60 Hz) | 16.7–33.3 ms |
| End-to-end | roughly 105–121 ms |

At 100 ms, interactive monitoring is noticeable: reduce the quantum, bypass the
encode path, or monitor the source directly. Streaming rarely cares next to
segment duration. State the budget; one "low latency" switch cannot serve both.
Measure with a physical event both capture and playback can see, not a callback.

## FFmpeg: recipe first, library second

FFmpeg is a CLI and a library stack. Establish the recipe on the command line,
verify the output with `ffprobe`, then embed only the libraries the application
actually needs.

| Library | Responsibility |
| --- | --- |
| `libavformat` | Containers, demuxing, muxing, I/O |
| `libavcodec` | Decoders and encoders, including hardware contexts |
| `libavfilter` | Frame and sample filters, graph negotiation |
| `libswscale` / `libswresample` | Pixel/sample format, size, rate and layout conversion |
| `libavutil` | Frames, packets, buffers, rationals, errors |

A verified generate-and-probe pair:

```bash
ffmpeg -hide_banner -loglevel error \
  -f lavfi -i testsrc2=size=640x360:rate=30:duration=2 \
  -f lavfi -i sine=frequency=440:sample_rate=48000:duration=2 \
  -c:v libx264 -preset ultrafast -pix_fmt yuv420p \
  -c:a aac -b:a 128k -movflags +faststart source.mp4

ffprobe -v error -show_entries \
  stream=index,codec_name,codec_type,width,height,r_frame_rate,sample_rate,channels,duration \
  -of json source.mp4
```

On this host the probe reported H.264 at 640×360, 30/1, 2.000 s and AAC at
48 kHz, mono, 2.000 s. Always probe the actual file; a successful encode exit
code does not prove the stream layout, duration or colour metadata is correct.

**The decode loop.** The send/receive API is not a callback API. `send_packet`
can return `EAGAIN` while frames are pending, and `receive_frame` can return
`EAGAIN` when it needs more input. Drain after sending a null packet:

```c
AVFormatContext *fmt = NULL;
if (avformat_open_input(&fmt, path, NULL, NULL) < 0) return fail("open");
if (avformat_find_stream_info(fmt, NULL) < 0) return fail("stream info");
const AVCodec *codec = NULL;
int index = av_find_best_stream(fmt, AVMEDIA_TYPE_VIDEO, -1, -1, &codec, 0);
if (index < 0 || !codec) return fail("no video stream");
AVCodecContext *ctx = avcodec_alloc_context3(codec);
if (!ctx) return fail("alloc");
if (avcodec_parameters_to_context(ctx, fmt->streams[index]->codecpar) < 0) return fail("params");
if (avcodec_open2(ctx, codec, NULL) < 0) return fail("open codec");
AVPacket *pkt = av_packet_alloc();
AVFrame *frame = av_frame_alloc();
while (av_read_frame(fmt, pkt) >= 0) {
    if (pkt->stream_index == index) {
        if (avcodec_send_packet(ctx, pkt) < 0) { /* log and decide */ }
        while (avcodec_receive_frame(ctx, frame) == 0) {
            /* consume frame; frame is owned by the decoder until unref */
            av_frame_unref(frame);
        }
    }
    av_packet_unref(pkt);
}
avcodec_send_packet(ctx, NULL);   /* flush */
/* drain receive_frame until AVERROR_EOF */
```

Ownership rules that prevent leaks and use-after-free:

- `avformat_open_input`/`avformat_close_input` and
  `avcodec_alloc_context3`/`avcodec_free_context` are pairs.
- `AVFrame`/`AVPacket` are reference-counted: `av_frame_ref` adds a reference,
  `av_frame_unref` releases it; never free a frame the decoder owns. Filters own
  inputs while the graph is alive; unref only after adding them to the graph.
- Free in reverse order and report `av_strerror`; a generic "decode failed" hides
  whether the cause is I/O, a missing codec or a corrupt packet.

**Filters.** Use `-vf`/`-af` for recipes and a filtergraph for dynamic control;
`scale`, `format`, `fps`, `aresample`, `volume`, `loudnorm` and `zscale` are
common. Order matters: scaling after colour conversion processes the wrong
transfer function, and resampling after a layout change can lose the layout.

**Hardware contexts.** `av_hwdevice_ctx_create` creates a device context and
`av_hwframe_transfer_data` copies between hardware and system memory. Hardware
frames are often opaque, so a filter that needs system memory forces a download.
Plan where the copy happens instead of adding `hwdownload` and wondering where
the speedup went.

## GStreamer: elements, pads, caps and the bus

GStreamer is a graph API of elements connected by pads. Caps describe the data
format on a pad; negotiation finds a format both sides accept. `playbin3` and
`uridecodebin3` build graphs dynamically, which is convenient until you need a
specific clock, sink or processing element.

Diagnose with `gst-launch-1.0` before writing application code:

```bash
gst-inspect-1.0 | head
gst-inspect-1.0 avdec_h264
gst-launch-1.0 -v videotestsrc num-buffers=30 ! \
  video/x-raw,width=320,height=240,framerate=30/1 ! videoconvert ! fakesink
gst-launch-1.0 -q audiotestsrc num-buffers=10 samplesperbuffer=1024 ! \
  audioconvert ! fakesink
```

On this host all three graphs exited 0 with GStreamer 1.28.9 (473 plugins, 1997
features). A file decode also passed: `filesrc location=out.mp4 ! qtdemux !
h264parse ! avdec_h264 ! fakesink`. `gst-discoverer-1.0` reported QuickTime,
H.264 High Profile 640×360/30 and MPEG-4 AAC, duration 2.000 s.

**Application structure.** Create the pipeline, get its bus, connect to
`message::error`, `message::eos` and `message::state-changed`, then set state.
Never poll the bus from a UI thread or block the main loop waiting for a state
change; use the asynchronous message or a bus watch.

```c
GstElement *pipeline = gst_parse_launch("playbin3 uri=file:///tmp/out.mp4", NULL);
GstBus *bus = gst_element_get_bus(pipeline);
gst_bus_add_signal_watch(bus);
g_signal_connect(bus, "message::error", G_CALLBACK(on_error), app);
gst_element_set_state(pipeline, GST_STATE_PLAYING);
```

**States.** `NULL → READY → PAUSED → PLAYING`. `PAUSED` prerolls one buffer so
the first frame is ready; a pipeline stuck before `PAUSED` usually has a cap or
device problem, not a slow decoder. `READY` drops devices; `NULL` frees all.

**Dynamic pads.** `decodebin` exposes pads only after inspecting the stream.
Connect `pad-added`, check caps, and link the matching branch; never assume pad
order or one video plus one audio stream. Handle `pad-removed` on seeks.

**Latency.** Query it rather than guessing:

```c
GstQuery *q = gst_query_new_latency();
if (gst_element_query(pipeline, q)) {
    gboolean live; GstClockTime min, max;
    gst_query_parse_latency(q, &live, &min, &max);
}
gst_query_unref(q);
```

Live pipelines need `gst_pipeline_set_latency` or a latency query handler; a
live source with no latency configured will either add delay or drop buffers.
`GST_MESSAGE_LATENCY` tells the application to re-query.

**Clock.** `gst_pipeline_get_clock` returns the clock sinks follow;
`gst_pipeline_use_clock` selects one and `base-time` anchors running time.
Changing either while playing causes a visible jump; flush or seek first.

## Linux audio: PipeWire and PulseAudio

PipeWire is the modern Linux audio and video graph; PulseAudio clients are served
through `pipewire-pulse`, JACK clients through a compatibility layer. A driver
node sets a **quantum** (frames per cycle) and sample rate; smaller quanta reduce
latency and increase wakeups.

```bash
pw-top                  # nodes, quantum, rate, xrun counters
pw-cli info 0           # graph and driver information
wpctl status            # devices, sinks, sources, default routes
pactl info              # PulseAudio-compatible view
```

`pw-top` is the first tool to open when audio clicks: a rising xrun counter means
the graph missed a deadline. Use a larger quantum, fewer real-time nodes or less
callback work. `PIPEWIRE_QUANTUM=256/48000` requests quantum and rate on builds
that support it; verify the effective value in `pw-top`.

Latency is not just the application buffer: the graph, device period and
resampler contribute. Test the real device, not only a null sink. Windows uses
WASAPI shared/exclusive mode and the audio-engine period; macOS uses Core Audio.
Buffer sizes are not portable.

## Audio processing

Audio is a stream of typed samples with a channel layout and a sample rate.

| Property | Common values | Consequence if wrong |
| --- | --- | --- |
| Sample format | `U8`, `S16LE`, `S32LE`, `F32LE`, planar variants | Clipping, noise, half-volume playback |
| Sample rate | 44.1, 48, 96 kHz | Pitch shift or repeated resampling |
| Channel layout | mono, stereo, 5.1, 7.1 | Wrong speaker mapping, phase issues |
| Interleaving | packed or planar | Channel swap or garbage |
| Timing | frames, not bytes | Drift and broken seek |

**Resample once.** Pick the device rate at the boundary and convert everything
else to it; repeated 44.1↔48 conversions accumulate error and cost CPU. Use a
quality resampler (`libswresample` with sinc/soxr) for offline work, a cheaper
kernel for monitoring when the difference is measured.

**Real-time rules.** The audio callback must not allocate, free, lock, perform
file or network I/O, log, throw, or wait. Copy from a preallocated lock-free ring
buffer, process a fixed block and return; everything else belongs on a worker
thread. Bounded block sizes are mandatory: an unbounded loop is a dropout.

**Denormals and tails.** Reverb and filter tails can decay into denormal floats,
dramatically slower on some CPUs. Enable flush-to-zero/denormals-are-zero where
the platform allows and test the tail, not just the loud part.

**Channel mapping.** A 5.1-to-stereo downmix is a defined matrix, not an average;
keep layout metadata with the samples.

## Video decode and encode

A frame is a pixel format plus a primaries/transfer/matrix triple and a range.
`yuv420p` is the H.264 compatibility default; `yuv444p` preserves chroma at the
cost of support; 10-bit formats are needed for HDR and smooth gradients.

| Codec | Strengths | Costs | Typical use |
| --- | --- | --- | --- |
| H.264/AVC | Universal hardware and browser support | Larger files at equal quality | Compatibility-first delivery |
| H.265/HEVC | Better compression, hardware support | Patent/licensing complexity, patchy browser support | Device and TV delivery |
| AV1 | Royalty-free, strong compression | Slower encode, newer hardware decode | Web and archive delivery |
| VP9 | Royalty-free, WebM | Encode cost, uneven hardware support | WebM/WebRTC |
| ProRes / DNxHR | Edit-friendly, low CPU | Very large files | Intermediate editing |
| FFV1 | Lossless, archival | Huge files | Preservation masters |

**Rate control.** CRF targets quality and lets bitrate vary (files, archives);
CBR with a VBV buffer is for live or capped delivery; two-pass VBR is for a
bitrate target. CRF values are not comparable across encoders.

```bash
ffmpeg -i input.mp4 -c:v libx264 -crf 20 -preset medium \
  -c:a aac -b:a 96k -movflags +faststart out.mp4
```

On this host that produced 60 frames at 640×360, 30/1 from a two-second source.
`+faststart` moves the MP4 index forward so playback can begin before download
finishes. A long GOP saves bitrate and slows seeking: streaming needs keyframes
aligned to segment boundaries, editing needs frequent keyframes or proxies. Set
`-g` and `-keyint_min` deliberately; disable scene-cut insertion for exact
alignment.

**HDR and colour.** HDR needs BT.2020 primaries, PQ or HLG transfer, matrix and
metadata. Tone-mapping to SDR is a deliberate transform, not a `format=yuv420p`
conversion; `zscale` or `libplacebo` with an explicit source peak and target
transfer is typical. Verify output metadata with `ffprobe` and a test pattern on
a known display. Hardware decode need not preserve colour metadata.

## Image processing and colour

Image code has the same questions as video: colour space, alpha and orientation.
Apply EXIF orientation exactly once. Resizing or blurring in gamma-encoded sRGB
instead of linear light changes brightness and edge contrast. Preserve or convert
ICC profiles deliberately, and premultiply alpha before compositing.

| Kernel | Character | Use |
| --- | --- | --- |
| Nearest | Fast, aliased | Pixel art, masks |
| Bilinear | Cheap, soft | Preview |
| Bicubic / Mitchell | Good general balance | Photos |
| Lanczos | Sharp, can ring | Downscale with care |

Use a streaming library for large images; a 500-megapixel panorama need not fit in RAM.

```bash
vips resize frame.png small.png 0.5     # 640x360 -> 320x180
magick frame.png -resize 50% thumb.png  # same result, different pipeline
```

Both produced 320×180 from a 640×360 frame here. `vips` streams and suits batch
or very large images; ImageMagick suits one-off operations. Neither proves
colour correctness; compare a colour chart and an ICC-tagged image.

## Containers and codecs

The container carries tracks, timestamps, metadata and an index; the codec
compresses a track. Remuxing changes the container without re-encoding and is
lossless only when the codec is compatible.

| Container | Tracks | Notes |
| --- | --- | --- |
| MP4 / CMAF | H.264/HEVC/AV1/VP9, AAC/Opus | `+faststart` for progressive; fragmented for DASH/HLS |
| Matroska | Almost anything | Flexible, subtitles, attachments; not a browser format |
| WebM | VP8/VP9/AV1, Vorbis/Opus | Browser-oriented subset of Matroska |
| MPEG-TS | H.264/HEVC, AAC/AC-3 | Broadcast and HLS segments; fixed packet size |
| WAV / AIFF / FLAC | PCM or lossless audio | Simple or archival; large |

Do not put AAC into WebM and expect browser support, or copy an MP4-only codec
into MPEG-TS; let the muxer reject it rather than a player discovering it.

## Hardware acceleration and zero-copy

Hardware paths differ by platform and by driver, not only by codec.

| Platform | Decode | Encode | Notes |
| --- | --- | --- | --- |
| Linux | VA-API, NVDEC, Vulkan Video | VA-API, NVENC, QSV/oneVPL | DMABUF can avoid copies; modifiers must match |
| Windows | DXVA2, D3D11VA, Media Foundation | NVENC, QSV, AMF, Media Foundation | D3D11 textures; COM apartment matters |
| macOS | VideoToolbox | VideoToolbox | `CVPixelBuffer`; Metal interop |
| Browser | WebCodecs / platform decode | WebCodecs | Codec support varies by browser and OS |

`ffmpeg -hwaccels` lists APIs compiled into the build, not devices that exist.
On this host it listed `vdpau cuda vaapi qsv drm opencl vulkan amf`; no device was
opened, so this is not evidence that hardware encode works. Verify separately:

```bash
ffmpeg -hide_banner -hwaccels
ffmpeg -hide_banner -h encoder=h264_vaapi
vainfo                         # if libva-utils is installed
nvidia-smi                     # if an NVIDIA driver is present
gst-inspect-1.0 | grep -E 'va|nv|d3d|vt'
```

Hardware frames are often opaque with a device-specific layout. A filter needing
system memory forces a download; a DMABUF-aware compositor stays zero-copy.
Choose the boundary before optimising, measure the copy, and keep a software
fallback. Log which decoder actually ran; a silent fallback is not a hardware path.

## Streaming and adaptive delivery

Adaptive streaming splits media into segments and offers a rendition ladder. HLS
and DASH need aligned keyframes, consistent timestamps and a gap-free switch.

```bash
ffmpeg -i input.mp4 -c:v libx264 -preset veryfast \
  -g 120 -keyint_min 120 -sc_threshold 0 \
  -b:v 3000k -maxrate 3210k -bufsize 6000k \
  -c:a aac -b:a 128k \
  -f hls -hls_time 4 -hls_playlist_type vod \
  -hls_segment_filename 'seg_%03d.ts' index.m3u8
```

At 30 fps, `-g 120` is a four-second GOP matching `-hls_time 4`. For DASH use
`-f dash -seg_duration 4`; for low latency use CMAF chunks and a supporting
player. Shorter segments switch faster and add request overhead. Audio and
subtitle tracks change the manifest: test a switch at a segment boundary, not
just playback from the start.

## Real-time capture, monitoring and recording

Capture is a graph in reverse, with permissions and device clocks: PipeWire and
the ScreenCast portal on Linux, Windows.Graphics.Capture or Media Foundation on
Windows, ScreenCaptureKit or AVFoundation on macOS. Each prompts differently and
distinguishes display from window differently.

A recorder needs a bounded queue between capture and encode. If encoding falls
behind, drop and count frames; an unbounded queue grows delay and exhausts memory.
Write to a temporary file and rename atomically, or use fragmented MP4 so a crash
leaves a playable prefix. Kill the process mid-recording to test that path.

Direct monitoring (source → device) has lower latency but bypasses effects.
Compensate lip-sync with one measured offset, not a guess. A jitter buffer trades
latency for continuity, adapts to arrival variance, and resamples to absorb clock
drift between capture and playback devices.

## Platform notes

**Linux.** GStreamer, FFmpeg and PipeWire cover most needs. Flatpak apps must use
portals for capture, files and notifications; codecs come from runtime extensions.
VA-API nodes (`/dev/dri/renderD*`) need permission and may be hidden in a sandbox.

**Windows.** Media Foundation, WASAPI, DXVA2/D3D11VA and NVENC/QSV/AMF; COM
apartments and device-removal notifications matter. Codec availability varies by
edition and by Store vs desktop distribution.

**macOS.** AVFoundation, VideoToolbox and Core Audio, with hardened runtime,
notarisation and usage-description keys for capture. Not executed on this host.

## Performance and testing

Measure the property the user experiences, on the same machine and media:

| Application | Primary metrics |
| --- | --- |
| Player | Startup, dropped frames, A/V drift, seek latency, peak RSS |
| Recorder | Dropped samples/frames, encoder queue depth, crash recovery |
| Editor | Scrub latency, render throughput, peak memory, proxy accuracy |
| Transcoder | Frames per second, output size at fixed quality, CPU/GPU utilisation |
| Streamer | Segment duration, switch time, rebuffer ratio, end-to-end latency |
| Audio tool | xruns, callback CPU time, tail behaviour, denormal cost |

Method: fixed input, warm cache, at least five runs, median and worst case, with
FFmpeg/GStreamer/driver/hardware versions recorded. `ffmpeg -benchmark` reports
wall/CPU time; `perf stat`/`perf record` show where time goes; `pw-top` shows audio
deadlines. Perceptual golden-frame comparison catches colour and scaling drift.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Video plays, no audio | No audio sink or unsupported caps | Inspect bus errors and negotiated caps |
| A/V drift grows over time | Separate clocks or reset timestamps | One pipeline clock; rebase both streams on seek |
| Clicks or dropouts | Audio xrun / buffer underrun | Increase quantum, reduce callback work, check `pw-top` |
| Colours shift after processing | Wrong colour space or missing profile | Process in linear light; preserve ICC/colour metadata |
| Hardware decode "works" but is slow | Silent software fallback | Log the active decoder; check device/profile support |
| Recording is corrupt after a crash | Unfinalised container | Fragmented MP4 or atomic temp-file rename |
| Pipeline never starts | Caps negotiation or device failure | Run the graph with `gst-launch-1.0 -v`; read the bus error |
| Memory grows while playing | Unbounded queue or leaked frames | Bound queues; check ownership/refcounts |

## Verification

Executed on this host (CachyOS, Linux x86-64) on 2026-12-05:

- FFmpeg n9.1 generated a two-second 640×360/30 H.264 + 48 kHz mono AAC file
  (`source.mp4`, 509,282 bytes). `ffprobe` reported both streams at 2.000 s.
- A CRF-20 H.264/AAC transcode produced 60 frames at 640×360, 30/1, with
  `+faststart`.
- GStreamer 1.28.9 (473 plugins, 1,997 features) ran `videotestsrc` (30 buffers),
  `audiotestsrc` (10 buffers) and `filesrc → qtdemux → h264parse → avdec_h264 →
  fakesink` with exit 0.
- `gst-discoverer-1.0` identified the MP4 as QuickTime, H.264 High Profile and
  MPEG-4 AAC, duration 2.000 s.
- `vips resize` and `magick -resize 50%` both produced 320×180 from a 640×360
  frame.

Not executed: playback through a real audio device or display, a PipeWire graph
with active nodes, hardware VA-API/NVDEC encode or decode, HLS/DASH playback in
a player, Windows Media Foundation and macOS AVFoundation. `ffmpeg -hwaccels`
listed compiled APIs only; it is not device evidence.

## Sources

- FFmpeg documentation and API reference: <https://ffmpeg.org/documentation.html>
- FFmpeg filters: <https://ffmpeg.org/ffmpeg-filters.html>
- GStreamer documentation: <https://gstreamer.freedesktop.org/documentation/>
- GStreamer application development manual:
  <https://gstreamer.freedesktop.org/documentation/application-development/>
- PipeWire documentation: <https://docs.pipewire.org/>
- Microsoft Media Foundation:
  <https://learn.microsoft.com/windows/win32/medfound/microsoft-media-foundation-sdk>
- Apple AVFoundation:
  <https://developer.apple.com/documentation/avfoundation>

## Related

- `references/application-types/games/graphics-apis.md` for GPU pipelines and shader mechanics.
- `references/application-types/desktop/advanced-desktop.md` for multi-window and desktop architecture.
- `references/application-types/media/media-and-system-applications.md` for player,
  editor, file-manager and system-tool application shapes.
- `references/platforms/linux/desktop-integration.md` for portals, PipeWire and desktop
  permissions.
