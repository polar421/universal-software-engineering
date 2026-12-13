---
title: "Unity: components, execution order, assets and build engineering"
topic: "frameworks/unity/unity"
scope: "How Unity structures a game through GameObjects, components, scenes and ScriptableObjects, and how to handle lifecycle, Addressables, Jobs/Burst, netcode, testing and player builds"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://docs.unity.com/en-us/engine/6000.3/manual/scripting/managing-update-order/execution-order
  - https://docs.unity.com/en-us/engine/6000.3/script-reference/unityengine/scriptableobject
  - https://docs.unity3d.com/Manual/JobSystem.html
  - https://docs.unity3d.com/Packages/com.unity.burst@latest/
  - https://docs-multiplayer.unity3d.com/netcode/current/about/
  - https://docs.unity3d.com/Packages/com.unity.addressables@5.0/manual/index.html
  - https://docs.unity.com/en-us/engine/6000.3/manual/programming-environment/test-framework-introduction
related:
  - references/application-types/games/game-development.md
  - references/application-types/games/engine-catalog.md
  - references/languages/csharp/advanced-dotnet.md
---

# Unity

Unity is a component-oriented engine: a scene contains GameObjects, each GameObject holds components, and `MonoBehaviour` scripts receive engine callbacks. That model is flexible, but it does not define application architecture. Execution order, scene ownership, asset lifetime, managed allocations and build configuration are the decisions that determine whether a project stays maintainable.

This page covers Unity-specific engineering. General game loop, physics, content pipeline and engine selection guidance belongs in `references/application-types/games/game-development.md`. C# runtime and IL behaviour belongs in `references/languages/csharp/advanced-dotnet.md`.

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

- Structuring a Unity project beyond prototype scenes and singleton managers.
- Debugging initialisation order, missing references or duplicate callbacks.
- Choosing between prefabs, ScriptableObjects and runtime data.
- Adding Addressables, Jobs/Burst or Netcode for GameObjects.
- Preparing EditMode/PlayMode tests and a reproducible player build.
- Tracking GC allocations, frame time, loading or memory growth.
- Read `references/application-types/games/game-development.md` for engine-neutral game architecture.

## The model

Unity's runtime is a scene graph of GameObjects and components:

```text
Scene
├── GameSystems
│   ├── GameManager
│   └── AudioManager
├── Player
│   ├── Transform
│   ├── CharacterController
│   ├── Health
│   └── PlayerInput
└── UI
    ├── Canvas
    └── HUD
```

A GameObject is an identity and a transform. Components add behaviour or data. A `MonoBehaviour` is a component with engine callbacks. Unity invokes lifecycle methods in a defined order within one script, but the order between different scripts is not guaranteed unless you configure it. The engine can also call `Awake`, `OnEnable`, `Start`, `Update`, `FixedUpdate`, `LateUpdate`, `OnDisable` and `OnDestroy` at different times, including when a scene loads or the editor reloads assemblies.

| Callback | Typical use | Important limit |
| --- | --- | --- |
| `Awake` | Cache references, initialise own state | Other objects may not be ready |
| `OnEnable` | Subscribe to events, register with systems | Runs again after disable |
| `Start` | Cross-object setup after all `Awake` calls | Runs once before first `Update` |
| `Update` | Input, visual state, per-frame logic | Frame rate varies |
| `FixedUpdate` | Physics, rigidbody forces | Zero or more times per frame |
| `LateUpdate` | Camera follow, final transforms | Runs after all `Update` calls |
| `OnDisable` | Unsubscribe, release temporary state | Object may be re-enabled |
| `OnDestroy` | Final cleanup | Scene unload order is not your design |

Use `[DefaultExecutionOrder]` or the Script Execution Order settings only for a real dependency. A large negative order on many scripts is a hidden global ordering system. Prefer explicit initialisation through a composition root or a startup scene.

Scenes are containers, prefabs are reusable object templates, and ScriptableObjects are serializable assets that can hold shared data or configuration. None of these is automatically a domain model. A scene with every manager and every UI panel becomes difficult to test and merge; split persistent systems, gameplay scenes and UI scenes deliberately.

## Working knowledge

### Project layout

```text
Assets/
├── Scenes/
│   ├── Boot.unity
│   ├── MainMenu.unity
│   └── World.unity
├── Scripts/
│   ├── Runtime/
│   │   ├── Core/
│   │   ├── Gameplay/
│   │   └── UI/
│   │   └── Game.Runtime.asmdef
│   └── Editor/
│       └── Game.Editor.asmdef
├── Data/
│   ├── Weapons/
│   └── Enemies/
├── Art/
├── Audio/
└── Tests/
    ├── EditMode/
    └── PlayMode/
```

Use assembly definitions to keep runtime, editor and test code separate. The test assembly should reference the runtime assembly, not the default `Assembly-CSharp` assembly. A project that cannot compile without the editor cannot run EditMode tests cleanly or build a player predictably.

### Lifecycle and component ownership

```csharp
using UnityEngine;

[DefaultExecutionOrder(-50)]
public sealed class Health : MonoBehaviour
{
    [SerializeField] private int maxHealth = 100;
    public int Current { get; private set; }

    private void Awake()
    {
        Current = maxHealth;
    }

    public void TakeDamage(int amount)
    {
        if (amount <= 0) return;
        Current = Mathf.Max(0, Current - amount);
    }
}
```

This is illustrative and was not compiled for this batch. `SerializeField` keeps the field private while exposing it to the Inspector. Validate Inspector values in `OnValidate` or at startup; a negative `maxHealth` is a configuration bug, not a gameplay rule.

Avoid finding dependencies with `GameObject.Find`, `FindObjectOfType` or deep transform paths in `Update`. Cache them during initialisation, inject them through a serialized reference, or pass them through a composition root. A scene lookup that works in one scene fails when the object is pooled, renamed or moved to an additive scene.

### ScriptableObjects

```csharp
using UnityEngine;

[CreateAssetMenu(menuName = "Game/Weapon")]
public sealed class WeaponData : ScriptableObject
{
    public int damage = 10;
    public float cooldown = 0.5f;
    public GameObject projectilePrefab;
}
```

ScriptableObjects are assets. They are useful for shared configuration, tables and editor-authored data. At runtime, a direct reference points to the shared asset. If gameplay mutates `damage`, every user of that asset sees the change, and in the editor the change can persist. Clone the object for per-instance mutable state:

```csharp
var runtimeWeapon = Instantiate(weaponData);
```

Do not use a ScriptableObject as a global mutable singleton. It survives play-mode changes differently from a scene object, and its state can leak between sessions. Keep runtime state in a component or a plain C# object owned by the scene.

### Addressables and content lifetime

Addressables load assets by address or label, resolve dependencies and reference-count the result. They are appropriate for large optional content, remote content and content updates. The `Resources` folder is simpler but loads everything into the build and has less control over grouping and delivery.

```csharp
using UnityEngine;
using UnityEngine.AddressableAssets;
using UnityEngine.ResourceManagement.AsyncOperations;

public sealed class EnemyLoader : MonoBehaviour
{
    private AsyncOperationHandle<GameObject> handle;

    public async void Load()
    {
        handle = Addressables.LoadAssetAsync<GameObject>("enemy-basic");
        GameObject prefab = await handle.Task;
        Instantiate(prefab);
    }

    private void OnDestroy()
    {
        if (handle.IsValid()) Addressables.Release(handle);
    }
}
```

This is illustrative and was not executed. The handle must be released when the owner no longer needs the asset. Loading the same address repeatedly without releasing handles keeps references and memory alive. A content update needs a new catalog; an old client must not receive an asset or schema it cannot understand.

### Jobs, Burst and the main thread

The job system runs structs on worker threads. It uses native containers and a safety system. Burst compiles a supported subset of C# to optimized native code. Jobs are for CPU-bound data work, not for calling Unity APIs that require the main thread.

```csharp
using Unity.Burst;
using Unity.Collections;
using Unity.Jobs;
using UnityEngine;

[BurstCompile]
struct MoveJob : IJobParallelFor
{
    public NativeArray<Vector3> positions;
    public float delta;

    public void Execute(int index)
    {
        positions[index] += Vector3.forward * delta;
    }
}
```

Scheduling returns a `JobHandle`. Complete it before reading results or disposing a native container. Do not capture managed objects, `GameObject` or `Transform` in a Burst job. Check the job safety errors first; a race in native memory can corrupt state long before it crashes.

### Netcode for GameObjects

Netcode for GameObjects (NGO) adds `NetworkObject`, `NetworkBehaviour`, `NetworkVariable` and RPCs. Use `NetworkVariable` for persistent state that a late joiner must receive; use RPCs for one-off events. The server should validate and own authoritative state.

```csharp
using Unity.Netcode;
using UnityEngine;

public sealed class NetworkHealth : NetworkBehaviour
{
    public NetworkVariable<int> current = new(100);

    [Rpc(SendTo.Server)]
    public void RequestDamageRpc(int amount)
    {
        if (!IsServer || amount <= 0 || amount > 100) return;
        current.Value = Mathf.Max(0, current.Value - amount);
    }
}
```

This is illustrative and was not executed. RPC attribute names and overloads depend on the Netcode package version. A client can call a server RPC, but the server must still check ownership, range and rate. Do not trust a client's claimed team, score or item count.

### Builds and content

```text
Player build
├── managed assemblies (Mono or IL2CPP)
├── engine runtime and native plugins
├── serialized scenes and Resources
├── Addressables catalog
└── platform package and signing
```

IL2CPP converts C# to C++ and then native code. It changes runtime performance and the cost of reverse engineering, but it is not a secret store. Managed stripping removes unreferenced code; reflection, serialization or dynamically loaded types may need `link.xml` or explicit preservation. Test the player build, not only the editor.

Build Addressables content before or with the player build, and keep catalog and asset versions compatible. A player that loads a remote catalog from a different build can fail at runtime even though the editor Play mode works.

## Testing and debugging

- Put runtime code in an assembly definition so EditMode and PlayMode tests can reference it.
- Use EditMode tests for pure C#, editor tools and asset validation. Use PlayMode tests for scene loading, physics, coroutines, input and lifecycle.
- Test `Awake`/`OnEnable`/`Start` order, pooled objects, scene reloads and disabled components.
- Test Addressables load, release and missing-address paths. Assert that memory does not grow after repeated load/release cycles.
- Test netcode with a host and a client, not a single editor instance. Check spawn, ownership, late join and disconnect.
- Run tests from the Test Runner and command line. A local green Editor run is not a player-build test.
- Use the Profiler, Frame Debugger and Memory Profiler. Separate CPU, GC, rendering and loading costs before optimizing.
- For a missing reference, inspect the scene and prefab serialization, not only the script. For an order bug, log the actual callback sequence.

## Security

| Risk | Control |
| --- | --- |
| Client-authoritative score, health or currency | Server validates every state change |
| Secrets in a player build | Keep server secrets server-side; client data is public |
| Untrusted mods or asset bundles | Sign, sandbox or reject; validate serialized data |
| RPC flooding | Rate-limit and validate payload size and sender |
| Path or URL injection | Allowlist addresses and remote hosts |
| Deserialization of untrusted data | Use safe serializers and schema validation |
| Code stripping relied on as protection | Treat IL2CPP as obfuscation, not encryption |
| Leaky logs | Redact tokens, player identifiers and personal data |

A Unity client is under the player's control. Anti-cheat can raise cost, but it cannot make a client authoritative. Keep economy, inventory and competitive state on a server you control. Test authorization for every RPC and every loaded asset address.

## Performance

Measure frame time, GC allocations, draw calls, batches, physics time, loading time and memory on target hardware. Common Unity costs are per-frame `GetComponent`, repeated object or tag lookups, LINQ in `Update`, string concatenation, instantiate/destroy churn, oversized textures and unbounded Addressables handles.

- Cache component and camera references.
- Pool frequently spawned objects instead of instantiate/destroy.
- Avoid managed allocations in hot paths; use structs, reusable lists and non-allocating physics queries where appropriate.
- Use the SRP Batcher, GPU instancing and static batching only after checking material and mesh compatibility.
- Move CPU-heavy loops to Jobs/Burst when the data is native-friendly.
- Release Addressables handles and unload unused assets deliberately.
- Profile the player build with the target graphics API; editor numbers are not delivery evidence.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `NullReferenceException` on start | Reference set in `Awake` before another object is ready | Move cross-object setup to `Start` or a composition root |
| Callback runs twice | Subscribed in `OnEnable` and never unsubscribed | Unsubscribe in `OnDisable`; guard registration |
| Data changes persist unexpectedly | Shared ScriptableObject mutated at runtime | Clone for runtime state |
| Addressables memory grows | Handles loaded and never released | Track and release every handle |
| Works in Editor, fails in player | Stripping, platform API or content catalog mismatch | Test IL2CPP player; preserve types; rebuild content |
| Players spawn twice | Server and client both spawn | Spawn only on the server; let ownership replicate |
| Frame time spikes | GC allocations or instantiate churn | Profile allocations; pool objects |
| Build has pink materials | Shader variant or render pipeline mismatch | Check shader stripping and target pipeline |

## Verification

This page is documentation-only. No Unity project, test or player build was executed for this batch. When implementing it, verify in the Unity version the project resolves:

- EditMode and PlayMode tests pass in the Test Runner and from the command line.
- The player build launches on each claimed platform.
- Addressables load and release without growing memory.
- A host and client can join, spawn, change state and disconnect.
- The player build contains the required shaders, scenes and content catalogs.

Record the Unity version, scripting backend, target platform and graphics API. An Editor Play session is not a player-build test.

## Sources

- Event function execution order: <https://docs.unity.com/en-us/engine/6000.3/manual/scripting/managing-update-order/execution-order>
- ScriptableObject reference: <https://docs.unity.com/en-us/engine/6000.3/script-reference/unityengine/scriptableobject>
- Job system overview: <https://docs.unity3d.com/Manual/JobSystem.html>
- Burst compiler package: <https://docs.unity3d.com/Packages/com.unity.burst@latest/>
- Netcode for GameObjects: <https://docs-multiplayer.unity3d.com/netcode/current/about/>
- Addressables package: <https://docs.unity3d.com/Packages/com.unity.addressables@5.0/manual/index.html>
- Unity Test Framework: <https://docs.unity.com/en-us/engine/6000.3/manual/programming-environment/test-framework-introduction>

Unity documentation is versioned by editor release. The URLs above point to a current manual generation; resolve the exact editor version from `ProjectVersion.txt` and check the matching page before relying on an attribute, package API or build option.

## Related

- `references/application-types/games/game-development.md` — engine-neutral game architecture, physics, content and packaging.
- `references/application-types/games/engine-catalog.md` — Unity, Godot and other engine trade-offs.
- `references/languages/csharp/advanced-dotnet.md` — CLR, GC, async, interop and .NET deployment.
