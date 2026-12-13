---
title: "SDL2: platform layer, event loop and media integration"
topic: "libraries/cpp/sdl2"
scope: "How to use SDL2 as a portable window, input, audio and platform layer, and how to handle its main-thread, subsystem and resource rules"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://wiki.libsdl.org/SDL2/FrontPage
  - https://wiki.libsdl.org/SDL2/SDL_Init
  - https://wiki.libsdl.org/SDL2/SDL_CreateRenderer
  - https://wiki.libsdl.org/SDL2/SDL_PollEvent
  - https://wiki.libsdl.org/SDL2/SDL_OpenAudioDevice
  - https://wiki.libsdl.org/SDL2/SDL_GameControllerOpen
  - https://wiki.libsdl.org/SDL2/MigrationGuide
related:
  - references/languages/cpp/cpp.md
  - references/application-types/games/game-development.md
  - references/application-types/games/graphics-apis.md
  - references/application-types/media/advanced-multimedia.md
---

# SDL2

Simple DirectMedia Layer 2 (SDL2) is a C platform layer: it opens windows,
creates a graphics context, delivers input, plays audio and exposes game
controllers, threads and timers behind one API on Linux, Windows, macOS and
other targets. It is not a game engine, a scene graph or a UI toolkit. The value
is a small, stable boundary between an application and platform-specific
services. The risks are main-thread rules, unsynchronised audio callbacks,
resource lifetime and assuming that a renderer or driver behaves the same on
every machine.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Building a game, emulator, media tool or kiosk app that needs a native window
  and input without adopting a full engine.
- Choosing SDL2 instead of SDL3, GLFW, Qt or a platform-native toolkit.
- Diagnosing a window that never receives events, a renderer that falls back to
  software, or audio that clicks or deadlocks.
- Packaging a native application that depends on SDL2 shared libraries.
- Read `references/application-types/games/game-development.md` for the game
  architecture and `references/application-types/media/advanced-multimedia.md`
  for codec and pipeline decisions. This page owns the SDL2 boundary.

## The model

SDL2 is organised into subsystems:

```text
application
  ├─ SDL_Init / SDL_Quit          process-wide lifecycle
  ├─ video subsystem              windows, displays, renderers, GL contexts
  ├─ event subsystem              keyboard, mouse, touch, window, quit
  ├─ audio subsystem              device, callback or queue
  ├─ game controller subsystem    mapping and hot-plug
  ├─ timer / thread / filesystem  small platform helpers
  └─ platform backends            X11, Wayland, Win32, Cocoa, ...
```

Each subsystem has its own init flag and its own shutdown. `SDL_Init` is
reference-counted internally for some subsystems, but `SDL_Quit` is not a
per-object destructor: objects created by a subsystem should be destroyed before
the subsystem is shut down. A simple process lifecycle is:

```text
SDL_Init -> create window/renderer/audio -> event loop -> destroy objects -> SDL_Quit
```

The event loop is the application's clock and dispatch point. On many platforms
the window and event functions must run on the main thread. Do not create a
window on a worker thread and expect event delivery to work everywhere. Offload
decoding, simulation and file I/O to workers; marshal results back to the main
thread through a queue or an SDL event.

### Renderer versus raw graphics API

SDL2's `SDL_Renderer` is a 2D abstraction over a platform backend. It can use
Direct3D, Metal, OpenGL, Vulkan or a software fallback depending on the build and
the `SDL_RENDERER_*` flags. It is appropriate for 2D sprites, simple UI and
prototypes. For a custom 3D pipeline, create an OpenGL context or use a graphics
API directly; SDL2 supplies the window and input, not the scene renderer.

The renderer is not a promise of GPU acceleration. Request accelerated and
vsync flags, then check what was created. A software fallback is valid on a
machine without a suitable driver, but it changes performance and should be
reported in diagnostics.

SDL2 is in maintenance while development focuses on SDL3. Use SDL2 when an
existing dependency or platform requires its ABI; for a new project, evaluate
SDL3 or `sdl2-compat` before committing to the older API.

## Working knowledge

### Initialise and create a window

```c
#include <SDL2/SDL.h>
#include <stdio.h>

int main(void)
{
    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO | SDL_INIT_GAMECONTROLLER) != 0) {
        fprintf(stderr, "SDL_Init: %s\n", SDL_GetError());
        return 1;
    }

    SDL_Window *window = SDL_CreateWindow(
        "example",
        SDL_WINDOWPOS_CENTERED,
        SDL_WINDOWPOS_CENTERED,
        1280, 720,
        SDL_WINDOW_RESIZABLE | SDL_WINDOW_ALLOW_HIGHDPI
    );
    if (window == NULL) {
        fprintf(stderr, "SDL_CreateWindow: %s\n", SDL_GetError());
        SDL_Quit();
        return 1;
    }

    SDL_Renderer *renderer = SDL_CreateRenderer(
        window, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC
    );
    if (renderer == NULL) {
        fprintf(stderr, "SDL_CreateRenderer: %s\n", SDL_GetError());
        SDL_DestroyWindow(window);
        SDL_Quit();
        return 1;
    }

    SDL_DestroyRenderer(renderer);
    SDL_DestroyWindow(window);
    SDL_Quit();
    return 0;
}
```

This example is illustrative and was not compiled or executed in this batch.
Check every SDL call that can fail. `SDL_CreateRenderer` can fail even when a
window exists; the fallback policy is an application decision. On some platforms
the process entry point is wrapped by SDL's `main` macro; keep `main` compatible
with the platform's expected signature.

### Event loop

```c
int running = 1;
while (running) {
    SDL_Event event;
    while (SDL_PollEvent(&event)) {
        switch (event.type) {
        case SDL_QUIT:
            running = 0;
            break;
        case SDL_KEYDOWN:
            if (event.key.keysym.scancode == SDL_SCANCODE_ESCAPE)
                running = 0;
            break;
        case SDL_WINDOWEVENT:
            if (event.window.event == SDL_WINDOWEVENT_SIZE_CHANGED) {
                /* Recompute the viewport or render target. */
            }
            break;
        default:
            break;
        }
    }

    SDL_SetRenderDrawColor(renderer, 20, 24, 32, 255);
    SDL_RenderClear(renderer);
    /* Draw the frame. */
    SDL_RenderPresent(renderer);
}
```

`SDL_PollEvent` drains pending events and returns 0 when the queue is empty.
`SDL_WaitEvent` blocks until an event arrives; it is appropriate for an idle UI
but not for a continuous game loop without a timeout. Do not call
`SDL_PumpEvents` and then assume it dispatches your callbacks; the event loop is
still yours.

Use scancodes for physical key positions and keycodes for layout-dependent
symbols. Do not hard-code keycodes from one keyboard layout. Handle focus loss,
window close, resize and display-scale changes; a game that only handles
`SDL_QUIT` will behave badly on a laptop or a remote desktop.

### Renderer and textures

```c
SDL_Texture *texture = SDL_CreateTexture(
    renderer,
    SDL_PIXELFORMAT_RGBA32,
    SDL_TEXTUREACCESS_STREAMING,
    width, height
);

void *pixels = NULL;
int pitch = 0;
if (SDL_LockTexture(texture, NULL, &pixels, &pitch) != 0) {
    fprintf(stderr, "SDL_LockTexture: %s\n", SDL_GetError());
}
/* Write width*height pixels into pixels, respecting pitch. */
SDL_UnlockTexture(texture);

SDL_RenderClear(renderer);
SDL_RenderCopy(renderer, texture, NULL, NULL);
SDL_RenderPresent(renderer);
```

A streaming texture is for frequently changing pixels. A static texture is
better for sprites and images. Set the blend mode and scale quality deliberately;
the default nearest-neighbour scaling is appropriate for pixel art and often
wrong for UI. `SDL_RenderSetLogicalSize` gives a stable coordinate system while
the window resizes, but it also changes how input coordinates map.

Do not assume `pitch == width * 4`. The driver may pad rows. Write each row using
the reported pitch, and validate dimensions before multiplying them.

### Audio

```c
static void audio_callback(void *userdata, Uint8 *stream, int len)
{
    (void)userdata;
    SDL_memset(stream, 0, (size_t)len); /* silence for this example */
}

SDL_AudioSpec want = {0};
want.freq = 48000;
want.format = AUDIO_S16SYS;
want.channels = 2;
want.samples = 1024;
want.callback = audio_callback;

SDL_AudioSpec have;
SDL_AudioDeviceID dev = SDL_OpenAudioDevice(NULL, 0, &want, &have, 0);
if (dev == 0) {
    fprintf(stderr, "SDL_OpenAudioDevice: %s\n", SDL_GetError());
} else {
    SDL_PauseAudioDevice(dev, 0); /* start playback */
}
```

The callback runs on an audio thread with a hard deadline. Do not allocate,
lock, log, read files or call into the UI from it. Produce samples into the
provided buffer, or use a lock-free ring buffer filled by another thread. A
`len` of zero is possible; handle it. `SDL_OpenAudioDevice` may return a format
different from `want`; use `have` for the actual rate, format and buffer size.

Close the device with `SDL_CloseAudioDevice` before `SDL_Quit`. Pausing is not
closing. If the callback needs shutdown, signal it and wait for the audio thread
to stop before freeing its buffers.

### Game controllers

```c
if (SDL_InitSubSystem(SDL_INIT_GAMECONTROLLER) == 0) {
    for (int i = 0; i < SDL_NumJoysticks(); ++i) {
        if (!SDL_IsGameController(i))
            continue;
        SDL_GameController *pad = SDL_GameControllerOpen(i);
        if (pad != NULL) {
            Sint16 axis = SDL_GameControllerGetAxis(
                pad, SDL_CONTROLLER_AXIS_LEFTX
            );
            (void)axis;
            SDL_GameControllerClose(pad);
        }
    }
}
```

Controllers can be hot-plugged. Handle `SDL_CONTROLLERDEVICEADDED` and
`SDL_CONTROLLERDEVICEREMOVED` instead of enumerating once at startup. Use the
controller mapping database rather than assuming an Xbox layout. Normalise axis
values before applying a dead zone; raw values differ by device.

## Testing and debugging

- Run with `SDL_VIDEODRIVER=dummy` and `SDL_AUDIODRIVER=dummy` for headless CI.
  Dummy drivers prove that initialisation and logic run; they do not prove that a
  window appears or audio is audible.
- Test on the actual target compositor: X11, Wayland, Windows and macOS have
  different focus, scaling and event behaviour.
- Check `SDL_GetError()` after every failing call; it is not valid after a
  successful unrelated call.
- Test window resize, minimise/restore, focus loss, monitor change and a
  non-100% display scale.
- Test a controller disconnect during input, a missing audio device and a
  renderer that falls back to software.
- Use SDL's logging or your own structured log for subsystem versions and chosen
  drivers. Record the SDL version at startup.
- For a hang, inspect whether the main thread is in the event loop, whether the
  audio callback is blocking, and whether a worker is waiting on a mutex held by
  the UI thread.

## Security

- **Untrusted assets:** image, audio and font decoders are native parsers. Keep
  dependencies current, bound dimensions and durations, and do not decode
  attacker-controlled files in a privileged process.
- **File paths:** do not concatenate untrusted names into paths. Use the
  platform's path APIs and validate that the resolved path stays inside the
  intended directory.
- **Network input:** SDL2 is not a network protocol library. Validate packet
  lengths and state before feeding data into rendering or audio code.
- **Dynamic libraries:** loading plugins or codecs by name can execute native
  code. Use a fixed search path, verify signatures where the platform supports
  it, and do not load from a user-writable directory.
- **Audio callback:** a blocking or allocating callback can cause a denial of
  service. Keep it bounded and lock-free.
- **Display and input privacy:** screenshots, clipboard and global input can
  capture sensitive data. Request only the capabilities the application needs.

## Performance

- Keep the event loop on the main thread and do heavy work elsewhere.
- Use a static texture for unchanged images and a streaming texture only for
  per-frame pixel updates.
- Batch draw calls where the renderer supports it; do not create a texture per
  sprite per frame.
- Request vsync for a visual app, but do not assume it caps simulation time or
  makes input latency acceptable. Measure frame time and input-to-photon latency
  separately.
- Avoid per-frame allocations. Reuse buffers and pools for sprites, audio and
  decoded assets.
- Choose an audio buffer size that balances latency against underruns. A smaller
  buffer is not automatically better on a loaded machine.
- Check the renderer backend and the display scale. A software renderer at 4K is
  a different performance target from a GPU renderer at 1080p.
- Record SDL version, renderer backend, driver, resolution, scale and audio
  format when reporting a performance result.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Window opens but never processes input | Event loop blocked or created off the main thread | Pump events on the main thread; move work to workers |
| Renderer is unexpectedly slow | Software fallback or vsync mismatch | Log the backend; test the intended GPU path |
| Textures look stretched or blurry | Wrong logical size or scale quality | Set logical size and texture filtering deliberately |
| Audio clicks or underruns | Callback too slow or buffer too small | Reduce work, increase buffer, use a ring buffer |
| Audio deadlocks on shutdown | Callback waits on a lock held by the closing thread | Signal stop, wait, then free; never lock in the callback |
| Controller is not detected | Missing mapping or hot-plug event not handled | Use controller events and mappings |
| Works on X11, fails on Wayland | Different window/input behaviour | Test both; do not assume global coordinates |
| Game crashes on resize | Render target or viewport not recreated | Handle `SDL_WINDOWEVENT_SIZE_CHANGED` and DPI changes |
| Packaged app cannot find SDL | Runtime library not bundled or path wrong | Use the platform's loader rules and test the installed artifact |

## Verification

```bash
pkg-config --modversion sdl2
SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy ./app --smoke
ldd ./app | grep -i SDL
```

Run a smoke test that initialises, creates a window and renderer, processes a
synthetic quit event, shuts down audio and exits. On a real desktop, resize the
window, change the display scale, unplug a controller and close the app while
audio is playing. A headless pass proves initialisation and cleanup only; it does
not prove platform integration.

## Sources

- SDL2, *Front page*: <https://wiki.libsdl.org/SDL2/FrontPage>
- SDL2, `SDL_Init`: <https://wiki.libsdl.org/SDL2/SDL_Init>
- SDL2, `SDL_CreateRenderer`: <https://wiki.libsdl.org/SDL2/SDL_CreateRenderer>
- SDL2, `SDL_PollEvent`: <https://wiki.libsdl.org/SDL2/SDL_PollEvent>
- SDL2, `SDL_OpenAudioDevice`: <https://wiki.libsdl.org/SDL2/SDL_OpenAudioDevice>
- SDL2, `SDL_GameControllerOpen`: <https://wiki.libsdl.org/SDL2/SDL_GameControllerOpen>
- SDL2, migration guide: <https://wiki.libsdl.org/SDL2/MigrationGuide>

## Related

- `references/languages/cpp/cpp.md` — C++ ownership, builds and native deployment.
- `references/application-types/games/game-development.md` — frame loop and game architecture.
- `references/application-types/games/graphics-apis.md` — GPU pipeline and graphics API selection.
- `references/application-types/media/advanced-multimedia.md` — audio/video pipeline and codec boundaries.
