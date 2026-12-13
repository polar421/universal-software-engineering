---
title: "Web component languages: JSX, SFCs, templates and compile-to-JavaScript"
topic: "application-types/web/component-languages"
scope: "How JSX/TSX, Vue SFC, Svelte, Astro, MDX, AssemblyScript, WGSL and compile-to-JavaScript languages are compiled, typed, tested and integrated into a web build"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://www.typescriptlang.org/docs/handbook/jsx.html
  - https://vuejs.org/guide/scaling-up/sfc.html
  - https://svelte.dev/docs/svelte/overview
  - https://docs.astro.build/en/basics/astro-components/
  - https://mdxjs.com/docs/
  - https://www.assemblyscript.org/
  - https://www.w3.org/TR/WGSL/
related:
  - references/application-types/web/frameworks.md
  - references/application-types/web/frontend.md
  - references/languages/families/javascript-typescript.md
---

# Web component languages

Web development has a language layer above JavaScript: JSX and TSX, Vue single-file
components, Svelte's compiler syntax, Astro components, MDX and WebGPU shaders.
These are often called "frameworks", but the important difference is what the
toolchain does with the file. Some are JavaScript with a syntax transform; some
are separate languages with their own compiler; some are templates embedded in a
host language.

This page explains the compilation model, type checking, build integration and
failure modes. Framework selection, rendering strategy and application
architecture are in `references/application-types/web/frameworks.md` and
`references/application-types/web/frontend.md`.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Four compilation models](#four-compilation-models)
- [JSX and TSX](#jsx-and-tsx)
- [Vue single-file components](#vue-single-file-components)
- [Svelte](#svelte)
- [Astro components](#astro-components)
- [MDX](#mdx)
- [AssemblyScript](#assemblyscript)
- [WGSL](#wgsl)
- [Compile-to-JavaScript languages](#compile-to-javascript-languages)
- [Type checking across boundaries](#type-checking-across-boundaries)
- [Testing and debugging](#testing-and-debugging)
- [Selection matrix](#selection-matrix)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A repository contains `.tsx`, `.vue`, `.svelte`, `.astro`, `.mdx` or `.wgsl`
  files and you need to know what actually runs in the browser.
- Choosing a component authoring format for a new frontend.
- Configuring TypeScript, a bundler or an editor for a non-standard file type.
- Debugging a source map, hydration mismatch or SSR-only failure.
- Evaluating a compile-to-JavaScript language instead of plain TypeScript.

For backend rendering and API design, read `references/application-types/web/backend.md`. For
accessibility and CSS architecture, read `references/application-types/web/frontend.md` and
`references/engineering/design/accessibility-i18n.md`.

## Four compilation models

| Model | Examples | What the compiler emits | Type checking |
| --- | --- | --- | --- |
| Syntax transform | JSX, TSX, MDX | JavaScript/JSX calls or function bodies | TypeScript/Flow, separate from the transform |
| Single-file component | Vue SFC, Svelte | JavaScript module plus render code | `vue-tsc`, `svelte-check` |
| Whole-file framework compiler | Astro, Svelte | Server/client modules, hydrated islands | `astro check`, `svelte-check` |
| Separate language | AssemblyScript, WGSL, Elm, PureScript, ReScript | WASM, SPIR-V/WGSL, or JavaScript | Language-specific compiler |

The browser never receives the original file. If a bug only appears after
compilation, inspect the emitted module and the source map before changing the
source.

## JSX and TSX

JSX is a syntax extension, not a language. A compiler turns `<Button />` into a
function call or an object; TypeScript, Babel, esbuild and SWC all implement it.
TSX is JSX inside TypeScript, with the same type system plus JSX element typing.

```tsx
type GreetingProps = { name: string; onClick?: () => void };

export function Greeting({ name, onClick }: GreetingProps) {
  return (
    <button type="button" onClick={onClick}>
      Hello, {name}
    </button>
  );
}
```

`tsconfig.json` must choose the JSX mode and, for the automatic runtime, the
import source:

```json
{
  "compilerOptions": {
    "target": "ES2022",
    "module": "ESNext",
    "moduleResolution": "Bundler",
    "jsx": "react-jsx",
    "jsxImportSource": "react",
    "strict": true,
    "noUncheckedIndexedAccess": true
  }
}
```

- **React:** `jsxImportSource: "react"`; the runtime comes from React.
- **Preact:** `jsxImportSource: "preact"`; smaller runtime, different compat
  surface.
- **Solid:** JSX compiles to fine-grained reactive code; the transform is not
  React's.
- **Custom JSX:** libraries can define their own `jsx` factory, but TypeScript
  needs matching `JSX` namespace/types.

Rules that prevent real bugs:

- A component is a function that returns an element; do not call it as a plain
  function if it uses hooks or reactive state.
- Keys must be stable identities, not array indices for reorderable lists.
- JSX text whitespace is collapsed; use explicit spacing when it matters.
- `dangerouslySetInnerHTML` is an XSS boundary. Sanitize untrusted HTML.

## Vue single-file components

A `.vue` file contains `<template>`, `<script>` and `<style>` blocks. The Vue
compiler turns the template into a render function and scopes styles. With
`<script setup lang="ts">`, top-level bindings are exposed to the template and
TypeScript checks the script; template type checking requires `vue-tsc`.

```vue
<script setup lang="ts">
import { computed, ref } from 'vue';

const count = ref(0);
const doubled = computed(() => count.value * 2);
</script>

<template>
  <button type="button" @click="count++">
    count: {{ count }} / doubled: {{ doubled }}
  </button>
</template>

<style scoped>
button { font: inherit; }
</style>
```

```bash
npm create vue@latest
npm run dev
npx vue-tsc --noEmit
```

- **Reactivity:** `ref` for primitives, `reactive` for objects, `computed` for
  derived values. Destructuring a reactive object can lose reactivity.
- **Template compilation:** Vue's template syntax is not HTML executed by the
  browser; directives such as `v-if` and `v-for` are compiled.
- **SSR:** components render on the server and hydrate on the client. Code that
  touches `window` at module scope breaks SSR.
- **Styles:** `scoped` adds attributes; deep selectors need `:deep()`.

## Svelte

Svelte is a compiler: components are `.svelte` files, and the compiler emits
JavaScript that updates the DOM directly. There is no virtual DOM runtime in the
React sense. Svelte 5 introduced runes (`$state`, `$derived`, `$effect`); older
code using `let` and `$:` is common and still valid in its compatibility mode.

```svelte
<script lang="ts">
  let count = $state(0);
  const doubled = $derived(count * 2);
</script>

<button onclick={() => count++}>
  count: {count} / doubled: {doubled}
</button>
```

```bash
npm create svelte@latest
npm run dev
npx svelte-check --tsconfig ./tsconfig.json
```

- **Reactivity is compile-time.** Assignments and runes drive updates; mutating
  a nested object without an assignment may not trigger the update you expect.
- **SSR and hydration:** SvelteKit renders on the server; browser-only code
  belongs in `onMount` or a guarded effect.
- **Type checking:** the compiler strips types; `svelte-check` is the type gate,
  not `tsc` alone.

## Astro components

`.astro` files have a JavaScript/TypeScript frontmatter fence and an HTML
template. They render to HTML at build time by default; interactive components
from React, Vue, Svelte or Solid can be hydrated as islands with `client:*`
directives.

```astro
---
interface Props { name: string }
const { name } = Astro.props;
const items = ["one", "two"];
---
<html lang="en">
  <body>
    <h1>Hello, {name}</h1>
    <ul>{items.map((item) => <li>{item}</li>)}</ul>
  </body>
</html>
```

```bash
npm create astro@latest
npm run dev
npx astro check
```

- **No client runtime by default.** A component with no `client:*` directive
  does not ship JavaScript for that component.
- **Frontmatter runs on the server.** It can read files and secrets; never put
  secrets in the template or client script.
- **Islands:** hydration boundaries are explicit. Sharing state across islands
  requires a store or an event, not a parent React context.

## MDX

MDX is Markdown with JSX. It is compiled to a JavaScript module; the Markdown
becomes elements and the JSX becomes component calls. MDX is content, not a
replacement for an application framework.

```mdx
import { Chart } from '../components/Chart';

# Quarterly results

The chart below uses the same data as the table.

<Chart data={[1, 2, 3]} />

| Quarter | Revenue |
| --- | --- |
| Q1 | 10 |
```

- **Compilation:** `@mdx-js/mdx` produces ESM; a bundler or framework integrates
  it. Components must be in scope or provided by the MDX provider.
- **Security:** MDX executes JavaScript. Do not render untrusted user content as
  MDX; use plain Markdown or a sanitized HTML renderer.
- **Type checking:** generated component props are not automatically typed;
  provide types for custom components.

## AssemblyScript

AssemblyScript is a TypeScript-like language that compiles to WebAssembly. It
is statically typed and uses explicit numeric types; it is not TypeScript and
does not run on the JavaScript runtime directly.

```ts
export function add(a: i32, b: i32): i32 {
  return a + b;
}
```

```bash
npm install --save-dev assemblyscript
npx asc add.ts -o add.wasm --optimize
```

Load it with the WebAssembly API:

```js
const { instance } = await WebAssembly.instantiateStreaming(fetch('/add.wasm'));
console.log(instance.exports.add(2, 3));
```

- **Memory:** WASM linear memory is manual. Allocate with the runtime's
  allocator and free explicitly; strings require encoding and pointers.
- **Types:** use `i32`, `i64`, `f32`, `f64`; JavaScript `number` is not a WASM
  type. The compiler is stricter than TypeScript.
- **Use it for:** small compute kernels, parsers and libraries that benefit from
  predictable WASM. Do not use it for DOM access; pass data across the boundary.

## WGSL

WGSL is the shading language for WebGPU. It is not JavaScript and does not run
on the CPU. Shaders are compiled by the browser's WebGPU implementation into the
platform's GPU language.

```wgsl
@group(0) @binding(0) var<storage, read> input: array<f32>;
@group(0) @binding(1) var<storage, read_write> output: array<f32>;

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let i = id.x;
  output[i] = input[i] * 2.0;
}
```

- **Pipeline setup:** create a shader module, a compute pipeline, a bind group
  and a dispatch; the shader alone does nothing.
- **Validation:** WebGPU validation errors are explicit but often asynchronous.
  Use `device.pushErrorScope`/`popErrorScope` and check the console.
- **Portability:** WGSL is standardized, but limits and features vary by adapter.
  Query `device.limits` and `device.features`.

## Compile-to-JavaScript languages

| Language | Output | Type system | Typical use |
| --- | --- | --- | --- |
| Elm | JS | HM, no type classes | UI with strong guarantees |
| PureScript | JS | HM with type classes | Frontend FP, libraries |
| ReScript | JS | Sound-ish OCaml-like | React apps, typed JS interop |
| Reason | JS/native via OCaml | OCaml | Existing OCaml code on web |
| Haxe | JS/C++/C#/JVM/HL | Static, structural | Cross-platform apps/games |
| Scala.js | JS | Scala | Sharing Scala domain code |
| Kotlin/JS | JS | Kotlin | Sharing Kotlin code |
| Dart web | JS/WASM | Sound null safety | Flutter web, Dart apps |

The trade-off is not "typed vs untyped". It is ecosystem and interop: a
compile-to-JS language must call JavaScript libraries, map data across the
boundary, and debug generated output. Check source maps and bundle size before
committing.

## Type checking across boundaries

- Run the framework checker (`vue-tsc`, `svelte-check`, `astro check`) as a
  separate CI step. `tsc --noEmit` does not understand `.vue`, `.svelte` or
  `.astro` files.
- Generate types for API responses and validate at runtime; a TypeScript type is
  erased and proves nothing about network data.
- Keep `strict` on. Add `noUncheckedIndexedAccess` for code that indexes arrays;
  it catches real undefined cases.
- Type the props and events of components; do not rely on `any` at the boundary.
- For WASM, generate bindings (wasm-bindgen, AssemblyScript loader, Emscripten)
  instead of hand-casting pointers.

## Testing and debugging

- **Unit/component:** Vitest or Jest with the framework's transform; Testing
  Library for user-visible behaviour.
- **Type gates:** `tsc`, `vue-tsc`, `svelte-check`, `astro check` in CI.
- **SSR:** test a production build with JavaScript disabled for content pages,
  and hydrate with the real client bundle.
- **Source maps:** enable them in development and verify the debugger maps to
  the original `.tsx`/`.svelte` file.
- **WASM:** instantiate the module in Node and compare against a JS reference.
- **Shaders:** capture a GPU frame; a successful compile does not prove the
  pipeline is bound correctly.

## Selection matrix

| Need | Choose | Avoid |
| --- | --- | --- |
| Largest ecosystem, hiring pool | React + TSX | If bundle size is the hard constraint |
| Progressive enhancement, low ceremony | Vue SFC or Svelte | If the team needs React-specific libraries |
| Content site with small islands | Astro | A highly interactive dashboard |
| Documentation with components | MDX | Untrusted user content |
| Tiny compute module in the browser | AssemblyScript/WASM | DOM-heavy UI |
| GPU compute/render in the browser | WGSL + WebGPU | Browsers without WebGPU support |
| Strongly typed frontend without React | Elm/PureScript/ReScript | A team unwilling to learn the ecosystem |

## Sources

- TypeScript JSX: <https://www.typescriptlang.org/docs/handbook/jsx.html>
- Vue SFC: <https://vuejs.org/guide/scaling-up/sfc.html>
- Svelte overview: <https://svelte.dev/docs/svelte/overview>
- Astro components: <https://docs.astro.build/en/basics/astro-components/>
- MDX: <https://mdxjs.com/docs/>
- AssemblyScript: <https://www.assemblyscript.org/>
- WGSL: <https://www.w3.org/TR/WGSL/>

## Related

- `references/application-types/web/frameworks.md` for framework selection and rendering strategy.
- `references/application-types/web/frontend.md` for browser architecture, accessibility and CSS.
- `references/languages/families/javascript-typescript.md` for the underlying language
  and runtime model.
