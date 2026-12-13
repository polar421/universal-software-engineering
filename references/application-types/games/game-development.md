---
title: "Game development: loops, engines and shipping on Linux and Windows"
topic: "application-types/games/game-development"
scope: "Frame loops, game architecture, physics, assets, netcode, engine choice and platform packaging for real-time games"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://gafferongames.com/post/fix_your_timestep/
  - https://gafferongames.com/post/networked_physics_2004/
  - https://docs.godotengine.org/
  - https://docs.unity3d.com/Manual/index.html
  - https://dev.epicgames.com/documentation/en-us/unreal-engine
  - https://bevyengine.org/learn/
related:
  - references/application-types/games/graphics-apis.md
  - references/engineering/performance/performance.md
  - references/platforms/cross-platform/strategy-and-abstraction.md
  - references/platforms/linux/packaging.md
---

# Game development

A game is a real-time system with a hard deadline every frame: input must be
sampled, simulation advanced, audio mixed and a frame presented before the next
vsync. Most engine-independent game bugs are timing bugs — simulation tied to
frame rate, physics that changes with load, state that cannot be reproduced
from a replay. This page covers the parts that remain true whichever engine or
language you use, and the platform details that decide whether the build runs
on a player's machine.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The frame loop](#the-frame-loop)
- [Architecture that survives content growth](#architecture-that-survives-content-growth)
- [Physics and determinism](#physics-and-determinism)
- [The content pipeline](#the-content-pipeline)
- [Multiplayer](#multiplayer)
- [Engines and frameworks](#engines-and-frameworks)
- [Linux and Windows specifics](#linux-and-windows-specifics)
- [Packaging, modding and anti-cheat](#packaging-modding-and-anti-cheat)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- You are starting a game and choosing between an engine, a framework and a
  custom renderer.
- The simulation behaves differently at 60 Hz and 144 Hz, or after a frame
  spike.
- You need to add multiplayer without rewriting the game around it.
- A build runs on your development machine but not on a clean player machine.
- You are profiling and do not know whether the cost is simulation, rendering
  or asset streaming.

Rendering API details belong in `references/application-types/games/graphics-apis.md`; frame-time
measurement and profilers in `references/engineering/performance/performance.md`.

## The frame loop

Every game repeats: sample input, advance time, simulate, render, present. The
mistake is letting the simulation step be the display frame. Display refresh
varies (60, 120, 144, 240 Hz, variable refresh), stalls happen (shader compile,
asset load, OS scheduling), and a simulation integrated with a variable `dt`
produces different results on different machines.

### Fixed timestep with interpolation

Run the simulation in fixed increments and render at whatever rate the display
allows. Accumulate elapsed real time, consume it in fixed steps, and interpolate
visual state between the last two simulation states.

```c
const double FIXED_DT = 1.0 / 120.0;   /* 120 Hz simulation */
const int    MAX_STEPS = 8;            /* bound the catch-up work */
double accumulator = 0.0;
double previous = now_seconds();

while (running) {
    double current = now_seconds();
    double frame = current - previous;
    previous = current;

    /* A debugger pause or a restored laptop must not fast-forward the game. */
    if (frame > 0.25) frame = 0.25;
    accumulator += frame;

    int steps = 0;
    while (accumulator >= FIXED_DT && steps < MAX_STEPS) {
        input_begin_step();
        simulate(FIXED_DT);
        accumulator -= FIXED_DT;
        steps++;
    }
    if (steps == MAX_STEPS && accumulator >= FIXED_DT) {
        /* Cannot keep up: drop time rather than spiral. Record the event. */
        accumulator = 0.0;
        stats.simulation_behind++;
    }

    double alpha = accumulator / FIXED_DT;
    render(alpha);
    present();
}
```

`alpha` is the fraction of a step already elapsed. Rendering uses
`lerp(previous_state, current_state, alpha)` for positions and view angles. Keep
both states; do not overwrite the previous transform before rendering.

Rules that follow from this design:

- Simulation code never reads wall-clock time. It receives `dt` and uses it.
- Rendering never mutates simulation state.
- Input is sampled once per simulation step, not once per rendered frame, or a
  fast machine will process the same key press twice.
- Anything that must survive a pause (animation, audio) is advanced from the
  same accumulated time, not from `Date.now()` inside a subsystem.

### Frame budget

At 60 Hz a frame has 16.67 ms; at 144 Hz, 6.94 ms. Budget the frame before
optimising, and leave headroom for the OS and the compositor.

| Target | Frame budget | Typical split |
| --- | --- | --- |
| 30 Hz | 33.3 ms | simulation 8, render 20, audio/UI 5 |
| 60 Hz | 16.7 ms | simulation 4, render 10, audio/UI 2 |
| 120 Hz | 8.3 ms | simulation 2, render 5, audio/UI 1 |
| 144 Hz | 6.9 ms | simulation 2, render 4, audio/UI 1 |

These are starting points, not guarantees: GPU cost scales with resolution and
effects, CPU cost with entity count. Measure both, and measure the 99th
percentile frame time rather than the average — stutter is a tail problem.

### Variable timestep is sometimes acceptable

A turn-based game, a tool, or a prototype can integrate with `dt` directly. Do
it deliberately, clamp `dt`, and accept that replays and physics will not be
deterministic. Do not mix the two models in one simulation.

## Architecture that survives content growth

### Data-oriented design and ECS

An entity-component-system stores entities as identifiers and components in
dense arrays, with systems iterating over the components they need. This keeps
memory access sequential and makes behaviour composable. It is not a religion:
a small game with a few dozen objects is easier to write with plain objects.

| Approach | Strength | Cost |
| --- | --- | --- |
| Class hierarchies | Familiar, direct | Fragile with many combinations; deep vtables |
| Component bag per object | Flexible | Pointer chasing, cache misses, unclear ownership |
| ECS (archetype or sparse set) | Cache-friendly, composable, parallelisable | Up-front design, harder debugging, structural changes are expensive |
| Immediate-mode UI + retained game state | Simple | UI state often needs its own retained model |

In an ECS, keep these rules:

- Components are plain data, with no pointers to other components.
- Systems declare read/write access; the scheduler uses that to run them in
  parallel safely.
- Structural changes (add/remove component, spawn/destroy entity) are queued
  and applied at a defined point, not in the middle of iteration.
- Entity IDs carry a generation counter so a stale handle cannot reference a
  recycled entity.

Bevy's `FixedUpdate` schedule, `Time<Fixed>` and queries are one concrete
implementation; Unity's DOTS and Unreal's Mass are others with different
trade-offs. The concepts transfer even when the API does not.

### Update order

Write the order down and keep it stable. A workable default:

```text
input -> intent/commands -> AI -> movement -> physics -> collision resolution
      -> damage/game rules -> animation state -> audio -> UI -> render extraction
```

Reordering systems changes behaviour. If a bug depends on order, encode the
dependency in the scheduler instead of relying on registration order.

## Physics and determinism

Physics engines integrate forces over a timestep. With a fixed timestep the
same inputs and the same initial state produce the same trajectory *on the same
build*, provided the engine is deterministic. Floating-point arithmetic is not
associative, and different compilers, optimisation levels, CPU architectures and
math libraries produce different rounding. Consequences:

- A replay recorded on one machine may diverge on another.
- Lockstep multiplayer across platforms requires fixed-point or integer maths,
  or a deterministic physics library used identically on every client.
- Rollback netcode must re-simulate quickly; physics cost is multiplied by the
  number of rolled-back frames.

Practical rules:

- Use continuous collision detection for fast projectiles; discrete detection
  tunnels through thin walls.
- Put collision layers/masks in data, not in code branches.
- Resolve penetration with a defined order and iteration count; an unordered
  solver produces jitter.
- Sleep bodies that are at rest, and wake them on contact or force.
- Test with a fixed seed and a recorded input trace, then compare state hashes
  at frame N. A hash mismatch is a determinism bug; find the first divergent
  field, not the final position.

## The content pipeline

Assets are source files (`.blend`, `.psd`, `.wav`, `.gltf`) converted into
runtime formats. The pipeline is part of the build, and it must be
reproducible.

| Stage | What to decide |
| --- | --- |
| Import | Which source formats are allowed, who owns the source, how large files are stored |
| Cook/convert | Texture compression, mesh indexing, audio sample rate, shader variants |
| Bundle | What loads together, what streams, what is shared between levels |
| Validate | Missing references, oversized textures, uncompressed audio, duplicate assets |
| Ship | Which assets are in the build, which are DLC or patched later |

Guidance that prevents most pipeline pain:

- Keep source assets out of the runtime bundle; import caches are build
  artifacts and should be disposable.
- Generate stable asset IDs (GUIDs), never reference assets by file path in
  serialized data. Renaming a file must not break a scene.
- Compress textures per usage: BC7/ASTC for colour, BC5 for normal maps, no
  compression for UI masks unless measured.
- Keep audio compressed for long tracks and uncompressed for short,
  latency-sensitive effects.
- Make the cooker deterministic: same inputs, same output bytes, so caches and
  diffs are meaningful.
- Add a content validation step to CI, not a manual checklist.

## Multiplayer

| Model | How it works | Use when | Cost |
| --- | --- | --- | --- |
| Lockstep | All clients simulate the same inputs | RTS, fighting games, deterministic simulation | Any divergence desyncs; input delay |
| Rollback | Predict, re-simulate on late input | Fighting games, fast action | CPU for re-simulation; complex state |
| Client-server authoritative | Server owns state, clients send input | Most online games | Server cost; latency hiding |
| Peer-to-peer | Clients exchange state directly | Co-op, small sessions | Trust, NAT traversal, no central authority |
| Relay | Server forwards without simulating | Session-based games | Latency, but simple trust model |

### Server authority, prediction and reconciliation

The server simulates the truth. The client predicts its own movement locally so
input feels immediate, then reconciles when the server's authoritative state for
that input tick arrives. Reconciliation must replay unacknowledged inputs from
the corrected state; if the prediction was wrong, the correction can be visible.

- Timestamp inputs with a client tick, not wall-clock time.
- Keep an input history long enough to cover the round trip plus jitter.
- Smooth small corrections over several frames; snap only on large errors.
- Never let the client authoritatively decide damage, inventory or currency.

### Tick rate, interpolation and lag compensation

- A 20–30 Hz server tick with client-side interpolation is common for
  shooters; a fighting game may run 60 Hz simulation with rollback.
- Interpolate remote entities between the last two received snapshots, with a
  small buffer (100–200 ms) to absorb jitter. Extrapolation hides loss but
  produces wrong positions; use it sparingly.
- Lag compensation rewinds the server world to the shooter's view time for
  hit registration. It must be bounded (for example 200–250 ms) or high-latency
  players shoot through walls.
- Interest management (relevance sets) is required once player counts exceed
  what a single snapshot can carry.
- Send deltas against an acknowledged baseline, and make the baseline
  recoverable when a packet is lost.

For a deterministic physics-driven game, read Gaffer On Games' networked
physics series before designing the protocol; the failure modes are well
documented there.

## Engines and frameworks

| Tool | Language | Licence model | Best at | Limits to know |
| --- | --- | --- | --- | --- |
| Godot 4 | GDScript, C#, C++ (GDExtension) | MIT | 2D and mid-size 3D, fast iteration, open source | Large open worlds and high-end rendering need custom work |
| Unity | C# | Proprietary, tiered | Broad platform reach, asset store, mobile | Licence terms have changed before; verify current pricing and upgrade churn |
| Unreal Engine | C++, Blueprints | Proprietary, royalty | High-fidelity 3D, consoles, large teams | Heavy toolchain, long build times, C++ complexity |
| Bevy | Rust | MIT/Apache-2.0 | Data-oriented Rust games, ECS clarity | Rapid API change; smaller ecosystem |
| Fyrox | Rust | MIT | Rust 3D engine with editor | Smaller community and middleware |
| Macroquad | Rust | MIT/Apache-2.0 | Small 2D games and prototypes | Minimal tooling; not a full engine |
| SDL3 / SDL2 | C | zlib | Portable window, input, audio, gamepad layer | You build the engine |
| raylib | C | zlib | Learning, tools, 2D prototypes | Not built for large 3D production |

Choose by the constraint that actually binds: team skills, target platforms,
renderer requirements, licence, iteration speed, console certification, or the
need to embed the game in another application. "Most features" is not a
constraint.

### When a custom engine is justified

Write your own renderer and runtime when at least two of these hold:

- The game's core mechanic needs a rendering or simulation technique the
  engines do not expose.
- Binary size, startup time or memory footprint is a product requirement.
- The team already maintains engine-level code and can staff it.
- Licensing or platform restrictions rule out the alternatives.
- The game is small enough that "engine" means a loop, a renderer and an asset
  loader — not an editor, animation system, physics and networking stack.

Otherwise, use an engine. The editor, importer, animation, audio and platform
exporters are years of work that do not differentiate the game.

## Linux and Windows specifics

### Linux

- **Wayland vs X11:** SDL and GLFW select a backend at runtime. Wayland
  restricts global input grabs, window positioning and screen capture; a game
  that needs those must use portals or run under XWayland. Test both.
- **Steam runtime:** native Linux builds should target the Steam Linux Runtime
  container rather than the developer's rolling-release libraries. Building
  against Arch's glibc and shipping to a Debian-stable runtime is a common
  source of `GLIBC_2.xx not found`.
- **Graphics stack:** Mesa provides OpenGL and Vulkan for AMD/Intel; NVIDIA uses
  its proprietary driver for the full feature set. Test on both. Vulkan
  validation layers are available in `vulkan-validation-layers`.
- **Flatpak:** games can be packaged, but the sandbox blocks arbitrary
  executable launches and complicates Proton/Wine bundling. Many games ship as
  a tarball, AppImage or Steam depot instead.
- **Gamepads:** `/dev/input/event*` permissions differ by distribution; SDL's
  evdev backend handles most controllers, but test hot-plug and multiple pads.
- **Audio:** PipeWire is the default on modern desktops; SDL/OpenAL route
  through it. Test device switching and sample-rate changes.

### Windows

- **Runtime dependencies:** ship the VC++ redistributable or link statically;
  a missing `VCRUNTIME140.dll` is a launch failure, not a bug report you want.
- **Graphics:** Direct3D 12 requires Windows 10 or later; Vulkan needs a
  vendor driver. Fall back to D3D11 when the feature level or driver is
  insufficient, and log the chosen adapter.
- **DPI:** declare per-monitor DPI awareness in the manifest; without it,
  Windows bitmap-stretches the window and the game looks blurry.
- **Fullscreen:** exclusive fullscreen behaves differently from borderless;
  alt-tab, HDR and variable refresh rate all change. Test the modes you ship.
- **Antivirus:** unsigned executables that write to disk and inject into other
  processes look like malware. Sign the binary and the installer.
- **Paths:** use `%LOCALAPPDATA%` for saves and caches, not the install
  directory; `Program Files` is not writable by standard users.

## Packaging, modding and anti-cheat

- Ship a reproducible build with a version string visible in the UI and logs.
- Include crash reporting that captures the build ID, GPU/driver, OS version
  and the last 200 log lines. Do not upload save files or personal data by
  default.
- Keep the game data in an archive with a manifest; patch by adding and
  replacing files, not by rewriting the installation.
- A mod API is a compatibility promise. Version it, document it, and test the
  examples in CI. Loading arbitrary native code is a security decision, not
  just a feature.
- Client-side anti-cheat cannot make a client trustworthy. Keep authoritative
  state on the server and treat the client as hostile input.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Physics faster/slower on a high-refresh monitor | Simulation stepped with frame `dt` | Fixed timestep with accumulator |
| Game fast-forwards after alt-tab | Large `dt` consumed in one frame | Clamp frame delta; cap catch-up steps |
| Visible stutter with high average FPS | Frame-time spikes (shader compile, GC, asset load) | Precompile shaders, stream assets, pool allocations; measure p99 |
| Objects tunnel through walls | Discrete collision at high speed | Continuous collision detection or smaller step |
| Replay desyncs on another machine | Float determinism assumptions | Fixed-point/deterministic solver; compare state hashes |
| Controller works on one distro only | evdev permissions / missing udev rules | Ship udev rules or use SDL's gamepad API and test |
| Build fails on the Steam runtime | Linked against newer glibc | Build in the target runtime container |
| Black window on Linux | No GPU context / wrong backend / missing driver | Run with `LIBGL_DEBUG=verbose`, try X11 vs Wayland, check `vulkaninfo` |
| Audio crackles under load | Mixer buffer too small or thread starved | Increase buffer, move mixing off the main thread |
| Save file lost on update | Saved into install directory | Use the platform's per-user data directory |

## Verification

```bash
# Frame pacing and GPU timing (Linux, Mesa)
MESA_DEBUG=1 vblank_mode=0 ./game
# Capture a GPU frame
renderdoccmd capture ./game
# Check linked runtime requirements
ldd ./game | grep -E 'not found|GLIBC'
# Vulkan capability probe
vulkaninfo --summary
# Windows: check the binary's imports and manifest
dumpbin /dependents game.exe
mt.exe -inputresource:game.exe;#1 -out:manifest.xml
```

Behavioural checks that matter more than the build:

1. Run at 30, 60, 144 Hz (or with a frame limiter) and confirm simulation speed
   is identical.
2. Alt-tab, minimise, lock the screen, and restore; the game must not
   fast-forward or lose input focus permanently.
3. Play a recorded input trace twice and compare the final state hash.
4. Install on a clean VM with no compiler or SDK, and launch from the desktop
   entry, not from a terminal.
5. Unplug and replug a gamepad during play; audio device switch while playing.

## Sources

- Gaffer On Games, *Fix Your Timestep!* — the canonical explanation of fixed
  timesteps and interpolation: https://gafferongames.com/post/fix_your_timestep/
- Gaffer On Games, *Networked Physics* — authority, prediction and
  reconciliation: https://gafferongames.com/post/networked_physics_2004/
- Godot documentation: https://docs.godotengine.org/
- Unity manual: https://docs.unity3d.com/Manual/index.html
- Unreal Engine documentation: https://dev.epicgames.com/documentation/en-us/unreal-engine
- Bevy learning materials: https://bevyengine.org/learn/

Engine behaviour and export options change between releases; confirm the version
you have installed rather than relying on this table.

## Related

- `references/application-types/games/graphics-apis.md` — the rendering half of the frame.
- `references/engineering/performance/performance.md` — measuring frame time and tail latency.
- `references/platforms/cross-platform/strategy-and-abstraction.md` — one codebase across
  Linux and Windows without leaking platform assumptions.
- `references/platforms/linux/packaging.md` — AppImage, Flatpak and native packages for
  Linux builds.
