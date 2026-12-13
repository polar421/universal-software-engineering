---
title: "Game engine catalog: choosing a runtime, editor and export path"
topic: "application-types/games/engine-catalog"
scope: "Practical comparison of Godot, Unity, Unreal, Bevy, Fyrox, Macroquad, raylib, SDL, MonoGame, Stride, Defold, GameMaker, LibGDX and Cocos for real projects"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.godotengine.org/
  - https://docs.unity3d.com/
  - https://dev.epicgames.com/documentation/en-us/unreal-engine
  - https://bevyengine.org/learn/
  - https://www.monogame.net/documentation/
  - https://defold.com/manuals/
  - https://libgdx.com/wiki/
related:
  - references/application-types/games/game-development.md
  - references/application-types/games/graphics-apis.md
  - references/languages/rust/rust-gui.md
---

# Game engine catalog

An engine is a content pipeline, a runtime, an editor and a platform export
system. The renderer is only one part. The right choice depends on team skills,
the editor workflow, the platforms you must ship, the licensing model, and how
much of the game is custom simulation versus content.

This page profiles engines and frameworks. Frame loops, ECS design, physics,
netcode and asset pipelines are explained in
`references/application-types/games/game-development.md`; low-level graphics APIs are in
`references/application-types/games/graphics-apis.md`.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Engine or framework](#engine-or-framework)
- [Comparison](#comparison)
- [Godot](#godot)
- [Unity](#unity)
- [Unreal Engine](#unreal-engine)
- [Bevy](#bevy)
- [Fyrox](#fyrox)
- [Macroquad](#macroquad)
- [raylib](#raylib)
- [SDL](#sdl)
- [MonoGame](#monogame)
- [Stride](#stride)
- [Defold](#defold)
- [GameMaker](#gamemaker)
- [LibGDX](#libgdx)
- [Cocos](#cocos)
- [Selection by constraint](#selection-by-constraint)
- [Packaging and stores](#packaging-and-stores)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Starting a game and choosing an engine before writing content.
- Porting a prototype to a platform the current engine does not support well.
- Estimating the cost of a custom engine versus adopting one.
- Auditing an existing project's export, modding or licensing constraints.
- Choosing a framework for a small game jam versus a multi-year product.

For gameplay architecture, read `references/application-types/games/game-development.md` first.

## Engine or framework

| Kind | What it gives you | What you own | Examples |
| --- | --- | --- | --- |
| Full engine/editor | Renderer, physics, audio, assets, scene editor, export | Game design, content, scripts, platform QA | Godot, Unity, Unreal, Defold, GameMaker |
| Framework | Loop, input, rendering primitives, audio | Scene graph, assets, tools, editor, export | raylib, SDL, Macroquad |
| Library/engine hybrid | Some systems and editor, less opinionated | Pipeline and architecture decisions | Bevy, Fyrox, MonoGame, Stride, LibGDX |
| Custom engine | Exactly your systems | Everything, including tools and platform ports | Studios with a specific technical bet |

A small team shipping a 2D game usually loses months building an editor and
asset pipeline that an engine already provides. A team with a custom simulation
may lose more fighting an engine's architecture. Be explicit about which cost
you are accepting.

## Comparison

| Engine | Primary languages | License model | Editor | 2D / 3D | Desktop | Mobile | Console | Best fit |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Godot | GDScript, C#, C++ | MIT | Yes | Both | Linux, Windows, macOS | Android, iOS | Via third parties | Indie 2D/3D, open source |
| Unity | C# | Proprietary, tiered | Yes | Both | Linux, Windows, macOS | Android, iOS | Supported | Broad indie/mobile/console |
| Unreal | C++, Blueprints | Proprietary royalty | Yes | 3D-first | Linux, Windows, macOS | iOS, Android | Supported | High-end 3D |
| Bevy | Rust | MIT/Apache-2.0 | Third-party | Both | Linux, Windows, macOS | Limited | No first-party | Rust ECS, custom code |
| Fyrox | Rust | MIT | Yes | Both | Linux, Windows, macOS | Limited | No | Rust engine with editor |
| Macroquad | Rust | MIT/Apache-2.0 | No | 2D | Linux, Windows, macOS | WASM/Android via ecosystem | No | Small Rust games/prototypes |
| raylib | C, bindings | zlib | No | Both | Linux, Windows, macOS | Android, WASM | No | Learning, tools, small games |
| SDL | C, bindings | zlib | No | 2D/3D via GPU | Linux, Windows, macOS | Android, iOS | Partial | Platform layer, custom engines |
| MonoGame | C# | MS-PL | No | 2D/3D | Linux, Windows, macOS | Android, iOS | Limited | C# framework, XNA-style |
| Stride | C# | MIT | Yes | Both | Windows, Linux | Android/iOS via community | No | C# engine with editor |
| Defold | Lua | Defold License | Yes | 2D | Linux, Windows, macOS | Android, iOS | Supported | Mobile/HTML5 2D |
| GameMaker | GML, GML Visual | Proprietary subscription | Yes | 2D | Windows, macOS, Linux | Android, iOS | Limited | Fast 2D |
| LibGDX | Java, Kotlin | Apache-2.0 | No | 2D/3D | Linux, Windows, macOS | Android, iOS | No | JVM cross-platform games |
| Cocos | TypeScript, C++ | MIT | Yes | Both | Windows, macOS, Linux | Android, iOS | Limited | Web/mobile 2D/3D |

Licence and platform support change. Verify the current terms for your revenue,
team size and target store before committing. "Console supported" usually means
you need developer approval and the vendor's SDK, not just an export button.

## Godot

Godot is an MIT-licensed engine with a scene/node model, GDScript, C# and C++
(GDExtension). The editor is the primary workflow; scenes are text resources and
merge reasonably well in Git.

```bash
# Install the editor from your distro, Steam or the official downloads.
godot --path . --editor          # open the editor
godot --path . --headless --export-release "Linux/X11" build/game.x86_64
```

- **Project shape:** `project.godot`, scenes (`.tscn`), resources (`.tres`),
  scripts and an `export_presets.cfg`.
- **Strengths:** open source, small runtime, fast iteration, good 2D, strong
  community, no royalty.
- **Limits:** 3D rendering is less mature than Unreal; console ports require
  third-party services; C# export adds runtime packaging; large open worlds need
  care.
- **Testing:** GUT or GdUnit4 for unit tests, headless runs for smoke tests, and
  recorded input for deterministic scenes.

## Unity

Unity is a proprietary C# engine with a large asset ecosystem and strong mobile,
console and XR support. The editor is central; prefabs and scenes are YAML assets
that need merge discipline.

```bash
# Unity Hub installs editor versions; the CLI is used for CI.
Unity -batchmode -quit -projectPath . \
  -executeMethod BuildScript.BuildLinux -logFile build.log
```

- **Strengths:** huge ecosystem, mature tooling, broad platform support,
  C# productivity, asset store, strong mobile/console pipelines.
- **Limits:** licence tiers and revenue thresholds, domain-reload iteration
  costs, built-in render pipeline versus URP/HDRP decisions, project upgrade
  risk.
- **Testing:** Unity Test Framework (EditMode/PlayMode), builds in batch mode,
  and device farms. Test on the lowest supported GPU, not just the editor.
- **Version control:** force text serialization, visible meta files, and a
  `.gitignore` for `Library/`, `Temp/`, `Logs/` and build outputs.

## Unreal Engine

Unreal is a C++ engine with Blueprints, a high-end renderer, Nanite/Lumen and a
mature cinematic toolchain. It is 3D-first; 2D is possible but not its main
strength.

```bash
# Linux source build or installed engine; project files are generated per platform.
./GenerateProjectFiles.sh
make
./Engine/Build/BatchFiles/RunUAT.sh BuildCookRun \
  -project="$PWD/MyGame.uproject" -platform=Linux \
  -clientconfig=Development -cook -build -stage -pak -archive \
  -archivedirectory="$PWD/Build"
```

- **Strengths:** rendering fidelity, animation, cinematics, Blueprints for
  designers, console support, large studio workflow.
- **Limits:** royalty/licence terms, heavy editor and build times, C++ compile
  iteration, complexity for small teams, storage and hardware requirements.
- **Testing:** Automation Spec/Simple tests, Functional Tests, Gauntlet for
  CI, and device profiling. Blueprint logic needs the same review as code.
- **Version control:** Git LFS or Perforce for assets; never commit `Binaries/`,
  `DerivedDataCache/`, `Intermediate/` or `Saved/`.

## Bevy

Bevy is a Rust ECS engine with a plugin architecture, a renderer on wgpu and a
rapid release cadence. It is a framework and runtime; the editor is a separate
community effort.

```bash
cargo new my_game
cd my_game
cargo add bevy
cargo run
cargo build --release
```

```rust
use bevy::prelude::*;

fn main() {
    App::new()
        .add_plugins(DefaultPlugins)
        .add_systems(Startup, setup)
        .run();
}

fn setup(mut commands: Commands) {
    commands.spawn(Camera2d);
}
```

- **Strengths:** data-oriented ECS, Rust safety, good 2D/3D foundations, hot
  reloading in some workflows, permissive licence.
- **Limits:** APIs change between releases; editor/tooling is less mature; mobile
  and console support are not first-party; compile times can be significant.
- **Testing:** unit-test systems and resources, use headless apps for logic, and
  pin the Bevy version. Upgrading mid-project is a migration.

## Fyrox

Fyrox is a Rust game engine with a scene editor, renderer, physics and scripting
(GDScript-like). It is a smaller ecosystem than Bevy but offers an integrated
editor.

- **Project:** Cargo project with the engine crate; the editor is distributed
  with the engine releases.
- **Strengths:** Rust with an editor, scene/prefab workflow, useful for small 3D
  and 2D games.
- **Limits:** smaller community, fewer platform exports, documentation and API
  churn. Verify the current release before starting.
- **Use when:** you want Rust and an editor without building your own tooling.

## Macroquad

Macroquad is a minimal Rust 2D framework: a window, input, textures, text,
audio and a draw loop. It is not an engine and has no editor.

```rust
use macroquad::prelude::*;

#[macroquad::main("Hello")]
async fn main() {
    loop {
        clear_background(BLACK);
        draw_text("hello", 20.0, 20.0, 32.0, WHITE);
        next_frame().await;
    }
}
```

- **Strengths:** tiny API, fast prototypes, WASM and desktop targets, easy
  learning curve.
- **Limits:** limited 3D, no scene editor, asset pipeline is yours, mobile
  support requires ecosystem work.
- **Use when:** a game jam, a small 2D game, or a tool where the loop is simple.

## raylib

raylib is a C library with a clean API for 2D/3D drawing, input, audio and
models. Bindings exist for many languages. It is a framework, not an editor.

```c
#include "raylib.h"

int main(void) {
    InitWindow(800, 450, "hello");
    while (!WindowShouldClose()) {
        BeginDrawing();
        ClearBackground(BLACK);
        DrawText("hello", 20, 20, 32, WHITE);
        EndDrawing();
    }
    CloseWindow();
}
```

```bash
cc game.c -lraylib -lm -lpthread -ldl -lrt -lX11 -o game
./game
```

- **Strengths:** simple, portable, good for learning and tools, permissive
  licence, many language bindings.
- **Limits:** no editor, no scene system, limited physics/audio beyond the
  built-ins, console support not first-class.
- **Use when:** you want a small native game and control over the architecture.

## SDL

SDL is a platform abstraction layer: window, input, audio, threads, files and
GPU/2D rendering. It is the foundation many engines and emulators use. SDL3 is
the current major line; SDL2 remains widely deployed.

```c
#include <SDL3/SDL.h>

int main(void) {
    SDL_Init(SDL_INIT_VIDEO);
    SDL_Window *w = SDL_CreateWindow("hello", 800, 450, 0);
    SDL_Event e;
    int run = 1;
    while (run) {
        while (SDL_PollEvent(&e)) if (e.type == SDL_EVENT_QUIT) run = 0;
        SDL_Delay(16);
    }
    SDL_DestroyWindow(w);
    SDL_Quit();
}
```

```bash
cc main.c $(pkg-config --cflags --libs sdl3) -o game
```

- **Strengths:** extremely portable, stable ABI, bindings everywhere, good
  audio/input/thread abstractions, console/embedded ports.
- **Limits:** it is not a game engine; you build scenes, assets and physics.
- **Use when:** writing a custom engine, an emulator, a media tool or a game that
  needs precise platform control.

## MonoGame

MonoGame is an open-source C# framework in the XNA lineage. It provides the game
loop, content pipeline, graphics, audio and input across desktop and mobile.

```bash
dotnet new install MonoGame.Templates.CSharp
dotnet new mgdesktopgl -o MyGame
cd MyGame
dotnet run
```

- **Strengths:** C#/XNA familiarity, content pipeline, desktop/mobile targets,
  permissive licence, good for 2D and modest 3D.
- **Limits:** no editor, smaller ecosystem than Unity, content pipeline can be
  fiddly, console support requires vendor work.
- **Use when:** you want C# without Unity's editor/licence model.

## Stride

Stride is an MIT-licensed C# engine with an editor, scene system, renderer and
scripting. It targets Windows and Linux desktop, with mobile support through
community or older paths.

- **Workflow:** Stride Launcher/Game Studio creates a project; build with
  `dotnet build`, run from the editor or the produced executable.
- **Strengths:** C# engine with an editor, open source, good for desktop 3D/2D.
- **Limits:** smaller community, platform coverage narrower than Unity, fewer
  asset-store integrations.
- **Use when:** C# plus an editor, and desktop is the primary target.

## Defold

Defold is a 2D engine with Lua scripting, a component/scene model and a
bob.jar-based build pipeline. It is known for small binaries and mobile/web
targets.

```bash
java -jar bob.jar --root . --platform js-web build
```

- **Strengths:** small runtime, fast 2D, good mobile/HTML5, hot reload, free
  licence.
- **Limits:** 3D is limited, Lua-only for gameplay, smaller ecosystem, editor is
  the main workflow.
- **Use when:** 2D mobile/web games with a tight runtime budget.

## GameMaker

GameMaker is a proprietary 2D engine with GML and visual scripting. It is
fast to prototype and has strong 2D tooling, but it is not open source and its
export/platform options depend on the licence tier.

- **Workflow:** GameMaker IDE, rooms/objects/sprites, GML events; builds and
  exports are driven from the IDE or the Igor CLI.
- **Strengths:** fast 2D iteration, approachable for designers, console export
  options, large tutorial ecosystem.
- **Limits:** subscription licensing, less suitable for complex 3D, code
  organization can degrade in large projects.
- **Use when:** a small team needs a 2D game shipped quickly and accepts the
  licence.

## LibGDX

LibGDX is a Java/Kotlin framework with a cross-platform backend (LWJGL on
desktop, Android/iOS/HTML backends) and a clear application lifecycle.

```bash
# Generate a project with gdx-liftoff, then:
./gradlew desktop:run
./gradlew desktop:dist
```

- **Strengths:** JVM ecosystem, one codebase for desktop/Android/iOS/HTML,
  mature 2D APIs, Box2D/Freetype extensions.
- **Limits:** no editor, you own the architecture, iOS backend has extra
  tooling, HTML performance varies.
- **Use when:** the team is invested in Java/Kotlin and wants a code-first
  cross-platform game.

## Cocos

Cocos2d-x (C++) and Cocos Creator (TypeScript) target 2D and lightweight 3D,
with strong web/mobile export and an editor in Creator.

- **Workflow:** Cocos Creator editor, TypeScript components, build/export from
  the editor or CLI; Cocos2d-x uses CMake and platform projects.
- **Strengths:** web/mobile 2D, TypeScript workflow, open-source core, smaller
  runtime.
- **Limits:** documentation and ecosystem are less consistent than Unity/Godot;
  native plugin work varies by platform; console support is limited.
- **Use when:** HTML5/mobile 2D is the priority and the team knows TypeScript.

## Selection by constraint

| Constraint | Start with | Why |
| --- | --- | --- |
| First game, 2D, small team | Godot or GameMaker | Editor, export and content pipeline included |
| 3D console/PC, larger team | Unreal or Unity | Rendering, tools and platform support |
| Rust, ECS, code-first | Bevy | Data-oriented architecture and Rust safety |
| C/C++ custom engine | SDL or raylib | Platform layer or simple graphics, you own the rest |
| C# without Unity | MonoGame or Stride | Framework or editor, permissive licences |
| JVM/Android shared code | LibGDX | Mature cross-platform JVM framework |
| HTML5/mobile 2D | Defold or Cocos | Small runtime, web/mobile export |
| WASM demo/prototype | Macroquad or raylib | Simple build, small scope |

## Packaging and stores

- Build a release binary with symbols stripped, then archive the symbols.
- Test on a clean machine without the engine/editor installed.
- Windows: sign the executable and installer; test SmartScreen and antivirus.
- Linux: ship a native build and consider Steam Runtime compatibility; Flatpak
  is possible for tools but not typical for games.
- macOS: sign and notarize the `.app`; test Gatekeeper on a clean account.
- Mobile: follow store signing, privacy manifests and permission declarations.
- Console: developer approval, SDK versions and certification requirements are
  external gates; "export succeeded" is not certification.
- Keep the engine version pinned and record it in the build metadata; engine
  upgrades mid-project are migrations.

## Sources

- Godot documentation: <https://docs.godotengine.org/>
- Unity Manual: <https://docs.unity3d.com/>
- Unreal Engine documentation: <https://dev.epicgames.com/documentation/en-us/unreal-engine>
- Bevy Learn: <https://bevyengine.org/learn/>
- MonoGame documentation: <https://www.monogame.net/documentation/>
- Defold manuals: <https://defold.com/manuals/>
- LibGDX wiki: <https://libgdx.com/wiki/>

## Related

- `references/application-types/games/game-development.md` for loops, ECS, physics, netcode and
  asset pipelines.
- `references/application-types/games/graphics-apis.md` for rendering APIs and shader pipelines.
- `references/languages/rust/rust-gui.md` for Rust UI/rendering choices outside games.
