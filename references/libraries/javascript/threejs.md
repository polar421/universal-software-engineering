---
title: "Three.js: scene graph, renderer and resource lifecycle"
topic: "libraries/javascript/threejs"
scope: "How to structure a Three.js application: scene graph, renderer, materials, assets, animation, performance, testing and explicit GPU resource disposal"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://threejs.org/docs/
  - https://threejs.org/manual/
  - https://threejs.org/manual/#en/optimize-lots-of-objects
  - https://threejs.org/docs/#manual/en/introduction/How-to-dispose-of-objects
  - https://github.com/mrdoob/three.js
related:
  - references/application-types/games/graphics-apis.md
  - references/application-types/games/advanced-graphics.md
  - references/application-types/web/frontend.md
---

# Three.js

Three.js is a JavaScript/WebGL and WebGPU scene library. It gives you a scene
graph, cameras, geometries, materials, textures, loaders and a renderer. It is
not a game engine: physics, networking, asset cooking, input mapping and a
production editor are yours to choose or build.

The failure that matters most in long-lived Three.js apps is not a bad shader.
It is a resource that was created on the GPU and never disposed, a renderer
that keeps resizing to a huge device pixel ratio, or a frame loop that runs when
the tab is hidden.

## When to use this page

- Building a 3D viewer, product configurator, data visualisation, browser game
  or visual tool with Three.js.
- The canvas is black, blurry, stretched or expensive on a high-DPI display.
- A single-page app leaks GPU memory as routes mount and unmount.
- You need to load glTF or another asset format and control its lifecycle.
- You are deciding between Three.js, a game engine and a lower-level graphics
  API.

For pipeline and GPU concepts, read
`references/application-types/games/graphics-apis.md`. For the browser runtime
around the canvas, read `references/application-types/web/frontend.md`.

## The model

A Three.js frame is a traversal:

```text
Scene
├── Camera
├── Lights
└── Object3D
    ├── Mesh(Geometry, Material)
    ├── InstancedMesh(Geometry, Material, count)
    └── Group
          └── ...
```

`Object3D` stores a local transform. The renderer updates world matrices, culls
what the camera cannot see, sorts objects, binds programs and resources, and
issues draw calls. A `Mesh` pairs a `BufferGeometry` (vertex attributes and
indices) with a `Material` (shader configuration and uniforms). A `Texture` is
usually an image uploaded to the GPU.

The renderer owns GPU objects. JavaScript garbage collection does not free GPU
buffers, textures, render targets or programs. You must call `dispose()` on
resources that will not be reused, and you must stop referencing them so the
JavaScript side can also be collected.

Three.js uses a right-handed coordinate system by default: +X right, +Y up,
+Z toward the viewer. `WebGLRenderer` draws into a canvas; the camera's
projection and the canvas aspect ratio must be updated together on resize.

## A minimal, disposable scene

```ts
import * as THREE from "three";

const canvas = document.querySelector<HTMLCanvasElement>("#view")!;
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true });
renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
renderer.outputColorSpace = THREE.SRGBColorSpace;

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(50, 1, 0.1, 200);
camera.position.set(0, 2, 6);

const geometry = new THREE.BoxGeometry(1, 1, 1);
const material = new THREE.MeshStandardMaterial({ color: 0x3388ff });
const mesh = new THREE.Mesh(geometry, material);
scene.add(mesh);
scene.add(new THREE.HemisphereLight(0xffffff, 0x223344, 1));

function resize() {
  const width = canvas.clientWidth;
  const height = canvas.clientHeight;
  if (width === 0 || height === 0) return;
  renderer.setSize(width, height, false);
  camera.aspect = width / height;
  camera.updateProjectionMatrix();
}

const observer = new ResizeObserver(resize);
observer.observe(canvas);
resize();

renderer.setAnimationLoop(() => {
  mesh.rotation.y += 0.01;
  renderer.render(scene, camera);
});

// Teardown for a route or component unmount:
function dispose() {
  renderer.setAnimationLoop(null);
  observer.disconnect();
  scene.remove(mesh);
  geometry.dispose();
  material.dispose();
  renderer.dispose();
}
```

This is illustrative, not a tested component. The important parts are the
explicit pixel-ratio cap, the resize path that updates the camera, the
`setAnimationLoop` hook that can be stopped, and the teardown that releases
geometry, material and renderer resources.

`setPixelRatio(Math.min(devicePixelRatio, 2))` is a quality/performance choice,
not a rule. A 3× ratio on a large canvas can quadruple fragment work for little
visible gain. Expose a quality setting if the product needs it.

### Loading assets

Use a loader appropriate to the format. glTF is common because it carries
meshes, materials, textures, animations and a scene hierarchy. Load once, clone
carefully, and keep the original for disposal.

```ts
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";

const loader = new GLTFLoader();
const gltf = await loader.loadAsync("/models/robot.glb");
const robot = gltf.scene;
robot.position.set(0, 0, 0);
scene.add(robot);

function unloadRobot() {
  scene.remove(robot);
  robot.traverse((object) => {
    const mesh = object as THREE.Mesh;
    mesh.geometry?.dispose();
    const materials = Array.isArray(mesh.material)
      ? mesh.material
      : [mesh.material];
    for (const material of materials) {
      for (const value of Object.values(material)) {
        if (value instanceof THREE.Texture) value.dispose();
      }
      material.dispose();
    }
  });
}
```

Cloning a loaded scene with `scene.clone(true)` shares geometries, materials and
textures by default. If each instance needs independent edits, clone the
materials and textures deliberately; otherwise one disposal can break another
instance.

Asset URLs are a trust boundary. Load models and textures from your origin or a
trusted CDN with CORS configured, validate file size and format, and do not
execute scripts embedded in an asset. A loader parsing an untrusted file is
still a parser exposed to hostile input.

### Renderer and colour

Set colour management intentionally. Textures that contain colour data need the
correct colour space (usually sRGB); data textures such as normal or roughness
maps must not be converted as colour. `renderer.outputColorSpace` controls the
output conversion. A washed-out or too-dark scene is often a colour-space
mistake, not a lighting mistake.

Use `renderer.info` during development to inspect draw calls, triangles,
geometries, textures and programs. The numbers are diagnostic, not a benchmark.
Profile with browser GPU tools and the frame timeline before changing the scene.

### Animation and frame pacing

`setAnimationLoop` is the browser-friendly loop and works with XR sessions. Keep
simulation time separate from render time if the scene animates physics or
gameplay. Use `THREE.Clock` or the timestamp passed to the loop; do not assume a
fixed delta.

Pause rendering when the tab is hidden (`document.visibilityState`) and when the
canvas is offscreen. A hidden tab that keeps rendering burns battery and can
trip browser throttling in confusing ways. If the scene is static, render on
demand rather than every frame.

## Performance

The cheapest draw call is the one you do not issue.

| Cost | Lever |
| --- | --- |
| Draw calls | Merge static meshes, use `InstancedMesh`, reduce material variants |
| Triangles | LOD, decimation, frustum culling, avoid sub-pixel detail |
| Fill rate | Lower pixel ratio, smaller canvas, fewer overlapping transparent layers |
| Textures | Compressed formats, mipmaps, atlas, correct max size, release unused |
| Shaders | Simpler materials, fewer lights, compile variants up front |
| CPU | Avoid per-frame allocations, reuse vectors and matrices, throttle updates |
| Memory | Dispose on unmount, cache shared assets, cap loaded models |

Transparent objects, shadows, post-processing and high-resolution render targets
are common hidden costs. Measure with the target device; a desktop GPU result
does not predict a phone.

Use `InstancedMesh` for many copies of one geometry/material. Use instanced
attributes or a texture for per-instance variation. Do not create a new
geometry, material or vector inside the animation loop unless the allocation is
genuinely bounded.

### Context loss

Browsers can lose a WebGL context after a GPU reset, driver update or resource
pressure. Listen for `webglcontextlost`, prevent the default only if you can
restore, and rebuild GPU resources on `webglcontextrestored`. Do not assume the
context survives forever.

## Testing and debugging

- Unit-test scene math, camera framing, key handling and state transitions
  without a GPU.
- Render a deterministic scene in a real browser and compare screenshots with a
  tolerance; GPU drivers and anti-aliasing make exact pixel equality fragile.
- Test resize at several aspect ratios and device pixel ratios.
- Mount and unmount the viewer repeatedly; check `renderer.info.memory` and
  browser GPU memory for growth.
- Test context loss if the browser automation stack supports it.
- Check the canvas has an accessible name and a non-canvas alternative for users
  who cannot use WebGL.

Headless browsers may use software rendering or fail to create a WebGL context.
That is a limitation of the test environment, not proof that the scene works on
a user's GPU. Record what renderer and browser were used.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Black canvas | No camera, no light, zero-size canvas or renderer not called | Check camera position, scene contents, canvas size and the render loop |
| Stretched image | Camera aspect not updated with canvas | Set `camera.aspect`, call `updateProjectionMatrix()` |
| Blurry canvas | CSS size differs from drawing buffer or pixel ratio is wrong | Use `setSize(width, height, false)` and a deliberate pixel ratio |
| Memory grows on navigation | GPU resources not disposed | Dispose geometries, materials, textures and render targets on unmount |
| Scene slows after adding models | Too many draw calls or oversized textures | Instance, merge, compress and profile |
| Textures look wrong | Wrong colour space or flipped UVs | Set texture colour space and check the asset's UV convention |
| Animation continues in background | Loop not paused | Stop the loop on visibility change or unmount |
| Context lost after GPU reset | No recovery path | Handle context lost/restored and rebuild resources |

## Verification

This page is documentation-only. No example was executed or benchmarked in
this batch, and no frame rate is claimed.

Verify a real viewer by loading it in the target browsers and devices, then:

1. Resize from narrow to wide and confirm the aspect ratio and pixel ratio.
2. Navigate away and back ten times; confirm GPU memory does not climb.
3. Hide the tab and confirm rendering stops.
4. Force a context loss if the browser exposes a test path; confirm recovery or
   a clean error state.
5. Inspect `renderer.info` before and after unloading an asset.
6. Test with a low-end device and with reduced motion enabled.

Resolve the installed Three.js version and check its migration guide before
using addon paths or renderer options that may have changed.

## Sources

- Three.js documentation: <https://threejs.org/docs/>
- Three.js manual: <https://threejs.org/manual/>
- Optimising lots of objects: <https://threejs.org/manual/#en/optimize-lots-of-objects>
- Disposing of objects: <https://threejs.org/docs/#manual/en/introduction/How-to-dispose-of-objects>
- Three.js source and release notes: <https://github.com/mrdoob/three.js>

## Related

- `references/application-types/games/graphics-apis.md` for the GPU pipeline and
  API-level rendering model beneath Three.js.
- `references/application-types/games/advanced-graphics.md` for synchronisation,
  render targets and GPU debugging.
- `references/application-types/web/frontend.md` for canvas accessibility,
  browser lifecycle and frontend performance.
