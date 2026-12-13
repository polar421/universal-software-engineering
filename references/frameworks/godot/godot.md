---
title: "Godot 4: scene tree, resources, signals and exportable games"
topic: "frameworks/godot/godot"
scope: "How Godot 4 structures a game through scenes, nodes, resources and signals, and how to handle physics, multiplayer, testing, performance and export"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://docs.godotengine.org/en/stable/getting_started/introduction/key_concepts_overview.html
  - https://docs.godotengine.org/en/stable/tutorials/scripting/scene_tree.html
  - https://docs.godotengine.org/en/stable/classes/class_resource.html
  - https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html
  - https://docs.godotengine.org/en/stable/tutorials/networking/high_level_multiplayer.html
  - https://docs.godotengine.org/en/stable/tutorials/export/exporting_projects.html
  - https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html
related:
  - references/application-types/games/game-development.md
  - references/application-types/games/engine-catalog.md
  - references/application-types/games/advanced-graphics.md
---

# Godot 4

Godot builds a game from a tree of nodes grouped into reusable scenes. Scenes are resources, nodes receive lifecycle callbacks from the scene tree, and signals provide decoupled communication. That model is small enough to learn quickly, but it hides important decisions about ownership, scene boundaries, physics timing, resource duplication and network authority.

This page covers Godot's application architecture. General frame-loop, physics and content-pipeline guidance belongs in `references/application-types/games/game-development.md`. Renderer and GPU mechanics belong in `references/application-types/games/advanced-graphics.md`.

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

- Structuring a Godot project beyond a prototype scene.
- Choosing scene boundaries, autoloads and resource ownership.
- Debugging signals that fire twice, nodes that never free, or resources shared between instances.
- Adding physics, input, save data or multiplayer.
- Preparing export presets and headless CI builds.
- Profiling frame time, draw calls, node count or memory.
- Read `references/application-types/games/game-development.md` for engine-neutral game architecture.

## The model

Godot runs a scene tree under a `SceneTree` main loop:

```text
SceneTree (main loop)
└── root Window
    ├── World
    │   ├── Player
    │   └── Enemies
    │       ├── Enemy
    │       └── Enemy
    └── UI
        ├── HUD
        └── PauseMenu
```

A `Node` becomes active when it enters the tree. It receives `_enter_tree()`, then `_ready()` after its children are ready, and `_exit_tree()` when removed. Processing, input, drawing and notifications happen in tree order unless a node changes its process priority. `queue_free()` marks a node for deletion at the end of the frame; `free()` deletes immediately and is unsafe while other code may still hold the node.

A scene is a `PackedScene` resource. Instancing creates a new subtree from the saved scene. The scene's root and its owned children are saved; a runtime-created node is not saved unless its `owner` is set correctly. This matters for tools and for scenes that build themselves at runtime.

| Concept | What it owns | Common mistake |
| --- | --- | --- |
| Node | Behaviour and tree position | Treating every object as a node |
| Scene | Reusable subtree | Editing one instance and expecting all instances to change |
| Resource | Serializable data | Mutating a shared resource at runtime |
| Signal | One-to-many notification | Connecting the same handler twice |
| Autoload | Process-wide service | Turning every manager into a global |
| Group | Cross-tree lookup | Using groups as a hidden dependency graph |
| `@export` | Inspector and save data | Assuming it deep-copies a resource |

Scenes should have one clear responsibility: a player, an enemy, a weapon, a menu, a level chunk. A scene that owns the whole game becomes a second main loop. Compose scenes through exported references and signals instead of deep `get_node("../../..")` paths.

## Working knowledge

### Project layout

```text
game/
├── project.godot
├── scenes/
│   ├── main.tscn
│   ├── world/
│   ├── actors/
│   └── ui/
├── scripts/
│   ├── actors/
│   ├── systems/
│   └── ui/
├── resources/
│   ├── weapons/
│   └── materials/
├── assets/
│   ├── models/
│   ├── textures/
│   └── audio/
├── tests/
└── export_presets.cfg
```

Keep scenes and scripts close to the feature they implement. Put reusable data in custom `Resource` files, not in a global script with dozens of constants. Keep autoloads few: save system, audio bus, settings and network coordinator are common; a global for every gameplay system makes tests and scene reuse harder.

### Lifecycle and signals

```gdscript
extends CharacterBody2D

signal health_changed(current: int)

@export var max_health: int = 100
var health: int = max_health

func _ready() -> void:
    health_changed.emit(health)

func take_damage(amount: int) -> void:
    health = maxi(health - amount, 0)
    health_changed.emit(health)
    if health == 0:
        queue_free()
```

This is illustrative and was not executed for this batch. `maxi` is integer maximum. Emit a signal after the state is consistent, not in the middle of a multi-step mutation. A listener that calls back into the emitter can re-enter the method; guard against recursion and duplicate connections.

```gdscript
func _ready() -> void:
    health_changed.connect(_on_health_changed)

func _on_health_changed(current: int) -> void:
    $HUD/HealthBar.value = current
```

Prefer typed signal connections over string names. If a signal is connected in both the editor and `_ready()`, the handler runs twice. Use `is_connected()` when connection is conditional, or connect once in one place. Disconnect when the listener may outlive the emitter; freed objects are disconnected automatically, but a handler on a longer-lived autoload is not.

### Resources and data

```gdscript
class_name WeaponData
extends Resource

@export var damage: int = 10
@export var cooldown: float = 0.5
@export var projectile: PackedScene
```

Resources are reference-counted data containers. Two nodes that reference the same `.tres` file share one resource by default. If a weapon changes `damage` at runtime, every instance using that resource sees the change, and the change may persist in the editor. Call `duplicate()` for per-instance mutable data, and mark the duplicate as local to the scene when it should not be saved back.

Use `preload()` for assets that must be available immediately and `load()` for optional or path-driven assets. Do not build filesystem paths from untrusted strings. Exported `PackedScene` and `Resource` references are safer than string paths because the editor validates them and the exporter can track dependencies.

### Physics and frame timing

`_process(delta)` runs once per rendered frame. `_physics_process(delta)` runs at the fixed physics rate and is the place for `CharacterBody2D.move_and_slide()`, ray casts and other physics queries. Mixing the two produces jitter or missed collisions. Do not use `delta` to compensate for a frame-dependent input read when the input belongs to physics.

```gdscript
func _physics_process(delta: float) -> void:
    var direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
    velocity = direction * speed
    move_and_slide()
```

Visual interpolation can smooth a low physics rate, but it does not fix a physics query in `_process`. Keep collision shapes simple, use layers and masks deliberately, and test at the target physics tick rate.

### Multiplayer

Godot's high-level multiplayer is built around `MultiplayerAPI` and `SceneMultiplayer`. A node has a `multiplayer` property; the default API is inherited from the scene tree. RPCs are declared with `@rpc` and must be validated on the receiving side. The server should own authoritative state; clients send intent, not final health, score or inventory values.

```gdscript
@rpc("any_peer", "call_local", "reliable")
func request_damage(amount: int) -> void:
    if not multiplayer.is_server():
        return
    if amount <= 0 or amount > 100:
        return
    take_damage(amount)
```

This is illustrative and was not executed. The annotation modes and available peer API depend on the Godot version; verify them in the installed documentation. Do not trust a client's claimed identity or target. Rate-limit RPCs, validate ranges and reject calls from peers that do not own the relevant object.

For spawning and state, use `MultiplayerSpawner` and `MultiplayerSynchronizer` where they fit, or build an explicit snapshot protocol. Late joiners need a full state snapshot, not only future deltas. Test packet loss, latency, duplicate RPCs and host migration if the design claims to support it.

### Export and CI

Godot needs export templates for the target platform. Presets in `export_presets.cfg` choose the platform, architecture, signing identity, textures and included resources. Install templates in the editor or CI image, and install the platform SDK for targets that need one.

```bash
godot --headless --path . --export-release "Linux/X11" build/game.x86_64
godot --headless --path . --export-release "Windows Desktop" build/game.exe
```

The preset names are project-specific; read them from `export_presets.cfg`. `--headless` is required on CI machines without a GPU and useful anywhere a window should not open. A successful export writes a binary and project data, but it does not prove the game launches, renders, loads assets or handles input on the target.

## Testing and debugging

- Test pure gameplay rules in scripts that do not require a scene tree. Keep damage, inventory and scoring independent of nodes where possible.
- Run scene tests headlessly with `godot --headless --path . --script res://tests/run_tests.gd` where the project has a test runner script. Godot has no built-in unit-test framework; teams use community addons or a small headless harness.
- Test scene instantiation, `_ready()` order, signal connections and freeing. A node that is `queue_free()`d can still receive signals until the end of the frame.
- Test physics at the fixed tick rate, not only by watching a window. Assert positions after a known number of physics steps.
- Test export presets on each target. Check that resources, translations, shaders and platform plugins are included.
- Use the debugger, remote scene tree and profiler. For a missing node, check the scene tree at runtime, not only the saved scene.
- For a signal that fires twice, inspect editor connections and `_ready()` connections. For a resource that changes globally, check whether it was duplicated.

## Security

| Risk | Control |
| --- | --- |
| Client-authoritative health, score or currency | Server validates every state change |
| RPC from an unowned peer | Check `multiplayer.get_remote_sender_id()` and object ownership |
| Untrusted resource path | Use typed exports and allowlisted paths; never `load()` raw input |
| PCK or asset encryption treated as DRM | Treat the client as untrusted; do not ship secrets in the package |
| `OS.execute` with user text | Avoid shell execution; use argument arrays and allowlists |
| Malicious mods or plugins | Isolate, sign, permission and version extension code |
| Network flooding | Rate-limit RPCs and validate payload sizes |
| Secrets in exported files | Keep API secrets server-side; client keys are public |

Godot's PCK encryption can raise the cost of casual extraction, but the key must ship with the client. It is not a security boundary. A player controls the executable, memory and network; the server must enforce the rules.

## Performance

Measure frame time, physics time, draw calls, node count, memory and load time on the target hardware. Common costs are too many `_process` callbacks, per-frame `get_node()` lookups, instantiating scenes during gameplay, large textures loaded together, and dynamic nodes that never free.

- Cache node references in `@onready` variables instead of walking the tree each frame.
- Disable processing on idle nodes with `set_process(false)` and `set_physics_process(false)`.
- Use `VisibleOnScreenNotifier` and object pooling for frequently spawned effects.
- Prefer `MultiMesh` for many identical meshes and batch materials where possible.
- Preload stable assets; load large optional assets asynchronously and release them when unused.
- Profile before changing renderer settings. A lower shadow resolution will not fix a script that scans every enemy each frame.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Signal handler runs twice | Connected in editor and in code | Connect once; check `is_connected()` |
| Node still exists after death | `free()` inside a signal or physics callback | Use `queue_free()` and guard callbacks |
| Shared weapon data changes everywhere | Resource mutated in place | `duplicate()` per instance |
| Player jitters on slopes | Physics movement in `_process` | Move to `_physics_process`; tune shapes |
| Export fails | Missing templates or platform SDK | Install templates and SDK; read export log |
| Game runs in editor, not exported | Resource path or plugin not exported | Check export filters and dependencies |
| Multiplayer spawns duplicate players | Spawner and manual spawn both run | Choose one authority and one spawn path |
| Late joiner sees wrong state | Only deltas are sent | Send a full snapshot on join |

## Verification

This page is documentation-only. No Godot project, scene, test or export was run for this batch. When implementing it, verify:

```bash
godot --headless --path . --export-release "Linux/X11" build/game.x86_64
```

Then launch the exported build on each claimed platform, enter a scene, exercise movement, damage, save/load and one network path, then quit and relaunch. Record the Godot version, export template version, renderer and platform. An editor play session is not an export test.

## Sources

- Godot key concepts: <https://docs.godotengine.org/en/stable/getting_started/introduction/key_concepts_overview.html>
- Using the scene tree: <https://docs.godotengine.org/en/stable/tutorials/scripting/scene_tree.html>
- Resource class: <https://docs.godotengine.org/en/stable/classes/class_resource.html>
- GDScript reference: <https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_basics.html>
- High-level multiplayer: <https://docs.godotengine.org/en/stable/tutorials/networking/high_level_multiplayer.html>
- Exporting projects: <https://docs.godotengine.org/en/stable/tutorials/export/exporting_projects.html>
- Command line tutorial: <https://docs.godotengine.org/en/stable/tutorials/editor/command_line_tutorial.html>

Godot's stable documentation tracks the current release, but APIs and export options change between major versions. Resolve the engine version from `project.godot` and read that version's documentation before relying on an annotation or preset option.

## Related

- `references/application-types/games/game-development.md` — engine-neutral frame loop, physics, content, multiplayer and packaging.
- `references/application-types/games/engine-catalog.md` — Godot, Unity and other engine trade-offs.
- `references/application-types/games/advanced-graphics.md` — renderer, GPU and frame-pacing mechanics.
