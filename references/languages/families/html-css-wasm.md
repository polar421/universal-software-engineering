---
title: "HTML, CSS, WebAssembly and WGSL"
topic: "languages/families/html-css-wasm"
scope: "The declarative and compiled languages of the web platform, and where each is the right tool"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://html.spec.whatwg.org/
  - https://www.w3.org/TR/css-2024/
  - https://webassembly.github.io/spec/
  - https://www.w3.org/TR/WGSL/
  - https://developer.mozilla.org/en-US/docs/Web/API/WebGPU_API
related:
  - references/application-types/web/frontend.md
  - references/application-types/games/graphics-apis.md
  - references/languages/families/javascript-typescript.md
---

# HTML, CSS, WebAssembly and WGSL

Four languages with four different jobs: HTML describes structure and meaning,
CSS describes presentation, WebAssembly provides a portable compiled target, and
WGSL programs the GPU. Treating them as interchangeable markup is how projects
end up with div soup, unmaintainable stylesheets and a 4 MB wasm bundle that
reimplements a form.

## When to use this page

- Writing or reviewing semantic HTML and modern CSS.
- Deciding whether a workload belongs in JavaScript or WebAssembly.
- Porting an existing C/C++/Rust library to the browser.
- Writing compute or render shaders for WebGPU.
- Debugging layout, cascade or wasm integration problems.

Application architecture is in `web/frontend.md`; native graphics APIs are in
`games/graphics-apis.md`.

## Contents

1. HTML: the document model
2. Forms and input
3. CSS: cascade and modern layout
4. CSS architecture and theming
5. WebAssembly: what it is
6. WebAssembly toolchains
7. WebAssembly boundaries and costs
8. WGSL and WebGPU
9. Failure modes
10. Verification

## 1. HTML: the document model

HTML is a tree of elements with semantics, plus attributes that define
behaviour. The parser is forgiving: it repairs invalid nesting, which means a
mistake may produce a DOM you did not intend.

```html
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Invoice #1042</title>
  <link rel="stylesheet" href="/styles/app.css">
</head>
<body>
  <header>
    <nav aria-label="Main">
      <a href="/">Home</a>
      <a href="/invoices" aria-current="page">Invoices</a>
    </nav>
  </header>
  <main>
    <h1>Invoice #1042</h1>
    <table>
      <caption>Line items</caption>
      <thead><tr><th scope="col">Item</th><th scope="col">Amount</th></tr></thead>
      <tbody><tr><th scope="row">Consulting</th><td>1200.00</td></tr></tbody>
    </table>
  </main>
</body>
</html>
```

Rules that prevent most accessibility defects:

- Use the element that already has the semantics: `button`, `a`, `input`,
  `label`, `table`, `dialog`, `details`, `progress`.
- Keep heading levels ordered; do not choose headings for their size.
- `aria-*` only when no native element expresses the semantics, and never to
  contradict the native role.
- `id` values are unique; labels reference inputs by `for`/`id`.
- Tables for tabular data, not layout. Use `<caption>` and `scope`.
- `lang` and `dir` on the root; mark language changes inline with `lang`.
- The `<template>` element for inert markup; `<slot>` for web components.
- Custom elements need a hyphen in the name and must handle their own
  accessibility if they replace native behaviour.

## 2. Forms and input

Forms are the most important interaction surface and the easiest to break.

```html
<form method="post" action="/orders" novalidate>
  <fieldset>
    <legend>Delivery</legend>

    <label for="street">Street</label>
    <input id="street" name="street" autocomplete="street-address" required>

    <label for="zip">Postal code</label>
    <input id="zip" name="zip" inputmode="numeric" autocomplete="postal-code"
           pattern="[0-9]{5}" required>

    <label for="notes">Notes</label>
    <textarea id="notes" name="notes" maxlength="500"></textarea>
  </fieldset>

  <button type="submit">Place order</button>
</form>
```

- `novalidate` only if you implement accessible validation yourself; native
  validation is otherwise free and consistent.
- `autocomplete` tokens improve completion and password-manager behaviour.
- `inputmode` selects the mobile keyboard without changing the value type.
- Server-side validation is mandatory; client validation is a convenience.
- Preserve entered values on error and associate each error with its field.
- Buttons inside forms default to `type="submit"`; set `type="button"` for
  unrelated actions.

## 3. CSS: cascade and modern layout

The cascade resolves competing declarations by origin, importance, layer,
specificity and order. Understanding the order prevents `!important` chains.

```css
@layer reset, base, components, utilities;

@layer base {
  *, *::before, *::after { box-sizing: border-box; }
  body { margin: 0; font-family: system-ui, sans-serif; line-height: 1.5; }
}

@layer components {
  .stack { display: flex; flex-direction: column; gap: var(--space-3, 1rem); }
}
```

Modern capabilities worth using:

- **Custom properties** for tokens and runtime theming; they inherit and can be
  changed per subtree.
- **Cascade layers** to make precedence explicit across resets, libraries and
  app code.
- **Nesting** to keep component styles local without a preprocessor.
- **`:is()`, `:where()`, `:has()`** for expressive selectors; `:where()` has
  zero specificity, useful for resets.
- **Container queries** for components that respond to their container.
- **Subgrid** to align children to a parent grid.
- **Logical properties** (`margin-inline`, `padding-block`) for RTL support.
- **`clamp()`** for fluid type and spacing with bounds.
- **`color-scheme`** and `light-dark()` for native form controls and themes.
- **View transitions** where supported, with a reduced-motion fallback.

```css
.invoice-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(min(16rem, 100%), 1fr));
  gap: clamp(0.75rem, 2vw, 1.5rem);
}

@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after { animation-duration: 0.01ms !important; transition-duration: 0.01ms !important; }
}
```

## 4. CSS architecture and theming

- One source of truth for tokens; components consume semantic names.
- Keep global CSS for reset, tokens, typography and layout primitives.
- Scope component styles by class or CSS modules; avoid deeply nested selectors.
- Prefer intrinsic layout (flex/grid/`minmax`) over breakpoint-per-component.
- Test at 320 px width, 200% text zoom, long German words and RTL.
- Dark mode is a token mapping, not a second stylesheet with duplicated rules.
- Print styles are still a requirement for invoices, tickets and reports.

```css
:root {
  color-scheme: light dark;
  --surface: light-dark(#ffffff, #121212);
  --text: light-dark(#1a1a1a, #f2f2f2);
  --accent: light-dark(#0b5fff, #7aa7ff);
}

@media (prefers-contrast: more) {
  :root { --text: light-dark(#000000, #ffffff); }
}
```

## 5. WebAssembly: what it is

WebAssembly is a compact, typed bytecode with a stack machine, linear memory
and explicit imports/exports. It is not a replacement for JavaScript; it is a
compilation target for code that benefits from predictable performance or
already exists in another language.

Good fits:

- Codecs, image/video processing, compression, cryptography.
- Porting mature C/C++/Rust libraries.
- Language runtimes and interpreters.
- Compute-heavy simulations, parsing large files, PDF/office rendering.
- Plugins whose source language is not JavaScript.

Poor fits:

- DOM manipulation (wasm cannot touch the DOM directly).
- Small string utilities where the JS boundary costs more than the work.
- Anything that needs frequent fine-grained calls between JS and wasm.
- Reimplementing forms, routing or UI that the platform already does well.

## 6. WebAssembly toolchains

| Source | Toolchain | Typical output | Notes |
| --- | --- | --- | --- |
| Rust | `wasm-bindgen`, `wasm-pack` | wasm + JS glue | Best JS interop ergonomics |
| C/C++ | Emscripten | wasm + JS runtime | Broad POSIX-ish surface, larger output |
| C/C++ | clang `--target=wasm32` | bare wasm | No libc; you provide imports |
| Go | `GOOS=js GOARCH=wasm` | wasm + wasm_exec.js | GC and runtime overhead |
| TinyGo | `tinygo build -target=wasm` | small wasm | Subset of Go |
| AssemblyScript | `asc` | wasm | TypeScript-like, not TypeScript |
| Zig | `zig build-lib -target wasm32-freestanding` | wasm | Explicit allocators |
| C# | Blazor WASM / NativeAOT-LLVM | wasm + runtime | Larger payload, .NET model |

Rust example:

```rust
#[no_mangle]
pub extern "C" fn add(a: i32, b: i32) -> i32 {
    a.wrapping_add(b)
}
```

```bash
rustup target add wasm32-unknown-unknown
cargo build --release --target wasm32-unknown-unknown
```

```js
const { instance } = await WebAssembly.instantiateStreaming(
  fetch("/pkg/math.wasm"),
  {},
);
console.log(instance.exports.add(2, 3));
```

For anything beyond numbers, use a binding generator rather than hand-writing
memory views. Strings cross the boundary as pointer + length into linear
memory; you must agree on encoding, allocation and ownership.

## 7. WebAssembly boundaries and costs

- Every JS↔wasm call has overhead; batch work into coarse-grained functions.
- Linear memory can grow but never shrinks reliably; long-lived apps must reuse
  buffers or recreate the instance.
- wasm modules are sandboxed: they can only call imported functions and access
  their own memory. That is a security benefit and an integration constraint.
- Debugging is weaker than JavaScript: keep source maps, build with debug
  symbols in development, and log at the boundary.
- Bundle size: a Rust module with `wasm-bindgen` can be hundreds of kilobytes;
  an Emscripten build with a runtime can exceed a megabyte. Measure compressed
  transfer size.
- Threads require SharedArrayBuffer and cross-origin isolation headers
  (`Cross-Origin-Opener-Policy`, `Cross-Origin-Embedder-Policy`).
- SIMD is available but not universal; feature-detect and provide a scalar path.

A practical rule: prototype in JavaScript, port only the measured hotspot, and
keep the boundary narrow enough to test both sides independently.

## 8. WGSL and WebGPU

WebGPU exposes modern GPU compute and rendering to the browser. WGSL is its
shading language: statically typed, explicit about bindings, no implicit
conversions.

A minimal compute shader:

```wgsl
@group(0) @binding(0) var<storage, read> input: array<f32>;
@group(0) @binding(1) var<storage, read_write> output: array<f32>;

@compute @workgroup_size(64)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let i = id.x;
  if (i < arrayLength(&input)) {
    output[i] = input[i] * 2.0;
  }
}
```

```js
const adapter = await navigator.gpu.requestAdapter();
const device = await adapter.requestDevice();
const module = device.createShaderModule({ code: wgslSource });
const pipeline = device.createComputePipeline({
  layout: "auto",
  compute: { module, entryPoint: "main" },
});
```

Concepts that matter:

- Workgroups execute invocations in parallel; `workgroup_size` and dispatch
  dimensions determine coverage. Guard against out-of-range indices.
- Bind groups map buffers/textures/samplers to shader bindings. Layouts must
  match the shader exactly.
- Storage buffers are read/write; uniform buffers are small and read-only.
- GPU work is asynchronous; use `await buffer.mapAsync()` or copy to a staging
  buffer before reading results.
- Validation errors are reported via `device.pushErrorScope`/`uncapturederror`;
  handle them in development.
- WebGPU availability is not universal; provide a fallback (Canvas2D, WebGL or
  server-side processing) when the feature is essential.

## 9. Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Layout differs from the design at some widths | Fixed widths, missing minmax, text overflow | Intrinsic sizing, test 320 px and long translations |
| CSS rule "doesn't apply" | Layer order, specificity, typo, shadow DOM | Inspect computed styles; check layer and selector |
| Form submits but nothing happens | Missing `name`, wrong method, JS prevented default | Inspect the request in the network panel |
| wasm module fails to instantiate | Wrong imports, MIME type, CORS, memory limits | Read the console error; serve `application/wasm` |
| wasm result corrupted | Pointer/length or ownership mismatch | Define an ABI, copy explicitly, test with known inputs |
| WebGPU validation error | Bind group layout mismatch, missing usage flag | Check the error scope message against the pipeline layout |
| Text unreadable in dark mode | Hard-coded colours | Semantic tokens and `light-dark()` |

## 10. Verification

- Validate HTML (validator.nu or equivalent) and check the accessibility tree,
  not only the visual result.
- Test CSS at 320 px, 200% zoom, RTL and with reduced motion.
- Submit forms with invalid values and confirm server-side rejection.
- Run `wasm-objdump -x`/`wasm2wat` to inspect exports and imports; test the
  module in isolation with known vectors.
- Measure wasm size (compressed) and boundary call counts before shipping.
- For WebGPU, test on at least one integrated GPU and one discrete GPU, and
  confirm the fallback path when `navigator.gpu` is absent.
- Check the console for validation warnings; they are errors in waiting.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | Browsers plus Emscripten or `wasm-bindgen`; wasm32 target; Node for tooling. |
| Windows | Same browsers; MSVC or clang for native toolchains; WSL optional. |
| Cross-compilation | Compile to wasm32; browser APIs are the portability layer; WASI is not the browser. |
| Packaging | Static assets on a CDN, npm package, bundler output; cache-busting and CSP. |
| Security | XSS and CSP, third-party scripts; WASM is sandboxed but imported host functions are not. |
| Debugging | Browser DevTools, DWARF in Wasm, `wasm-objdump`. |

## Sources

- WHATWG HTML Standard, https://html.spec.whatwg.org/
- W3C CSS snapshot, https://www.w3.org/TR/css-2024/
- WebAssembly specification, https://webassembly.github.io/spec/
- W3C WGSL specification, https://www.w3.org/TR/WGSL/
- MDN WebGPU API, https://developer.mozilla.org/en-US/docs/Web/API/WebGPU_API

## Related

- `references/application-types/web/frontend.md` for the application around these languages.
- `references/application-types/games/graphics-apis.md` for native GPU APIs and shader models.
- `references/languages/families/javascript-typescript.md` for the JS side of the boundary.
