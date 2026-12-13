---
title: "Tauri: Rust core, webview boundary and signed delivery"
topic: "frameworks/tauri/tauri"
scope: "How Tauri splits a desktop application between a Rust host and a system webview, and how to design IPC, capabilities, builds, updates and security around that boundary"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://v2.tauri.app/
  - https://v2.tauri.app/develop/calling-rust/
  - https://v2.tauri.app/security/capabilities/
  - https://v2.tauri.app/distribute/
  - https://v2.tauri.app/plugin/updater/
  - https://v2.tauri.app/develop/tests/
related:
  - references/languages/rust/rust-gui.md
  - references/application-types/desktop/advanced-desktop.md
  - references/engineering/deployment/packaging-and-updates.md
---

# Tauri

Tauri builds a desktop application as a Rust host process plus a web UI rendered by the operating system's webview. That split gives a small application binary relative to a bundled browser, but it also creates two runtimes with different privilege, lifecycle and failure models. Most security bugs come from treating the webview as trusted; most delivery bugs come from treating one platform's build as evidence for another.

## When to use this page

- Designing a Tauri application with commands, events and shared state.
- Deciding which capabilities, plugins and filesystem paths the UI may reach.
- Packaging, signing or updating a Tauri application.
- Debugging a blank window, a rejected IPC call or a platform-only failure.
- Reviewing whether a webview architecture fits the product at all.
- Read `references/languages/rust/rust-gui.md` for toolkit selection and `references/application-types/desktop/advanced-desktop.md` for desktop lifecycle concerns.

## The model

```text
webview (HTML/CSS/JS)
  -> invoke(command, payload)
  -> IPC serialization
  -> Rust command handler
  -> state / filesystem / network / plugins
  <- serialized result or error
  <- event emit / window update
```

| Boundary | What crosses it | What must be enforced |
| --- | --- | --- |
| Webview to Rust | Command name, JSON payload | Capability, argument validation, authorization |
| Rust to webview | Return value, event payload | No secrets unless the UI needs them |
| App to filesystem | Paths and handles | Scope, canonicalization, symlink handling |
| App to network | URLs, headers, bodies | Allowlist, TLS, timeouts, size limits |
| App to plugins | Permissions and commands | Least privilege, per-window scope |
| Build to release | Binary, resources, signatures | Reproducibility, notarization/signing, update metadata |

Tauri's security model is capability-based. A window or webview gets permissions that allow specific commands and plugin operations. The frontend cannot call an arbitrary Rust function just because it is compiled into the binary. Capabilities should be narrow and attached to the windows that need them. A capability that grants shell execution or broad filesystem access is effectively a remote-code-execution surface if the webview is compromised.

The webview is not a sandbox for untrusted remote content. If the app loads remote pages with IPC access, a cross-site scripting bug in that content becomes a host-level bug. Prefer bundled local assets, a strict content security policy and no remote IPC unless the threat model is explicit.

## Working knowledge

### Project layout

```text
app/
  package.json
  src/                  # frontend
  src-tauri/
    Cargo.toml
    tauri.conf.json
    capabilities/
      default.json
    icons/
    src/
      lib.rs
      main.rs
      commands/
      state.rs
```

Keep `main.rs` thin and put application setup in `lib.rs` so mobile targets and tests can reuse it. Put command handlers in modules with plain Rust functions underneath; the Tauri command is an adapter, not the domain layer.

### Commands and state

```rust
#[tauri::command]
async fn load_profile(state: tauri::State<'_, AppState>) -> Result<Profile, String> {
    state.profiles.load().await.map_err(|_| "profile unavailable".into())
}
```

```ts
import { invoke } from "@tauri-apps/api/core";

const profile = await invoke<Profile>("load_profile");
```

This is illustrative and was not built for this batch. Use a serializable error type rather than a string when the UI must distinguish cases. Never return a raw database error, filesystem path or token to the webview.

Commands run on Tauri's async runtime when declared async. A blocking command can stall the IPC path; move blocking I/O to a worker. Shared state should be `Send + Sync`, cheap to access and bounded. Do not hold a lock across an await while the UI waits for a response.

### Capabilities and permissions

```json
{
  "identifier": "default",
  "windows": ["main"],
  "permissions": [
    "core:default",
    "dialog:allow-open"
  ]
}
```

The exact permission identifiers depend on the Tauri version and installed plugins. Resolve them from the generated schema and the plugin documentation, not from memory. Keep a separate capability for a privileged window. Do not grant a broad default set because it makes the first demo work.

Review every plugin as a new attack surface: shell, filesystem, HTTP, updater, deep links and single-instance all cross a boundary. If the app does not need shell execution, do not compile the plugin into the release.

### IPC and events

Keep payloads small and typed. Large JSON blobs cross a serialization boundary and allocate on both sides. For streams, use events or a channel with backpressure rather than one giant response. Validate every field that came from the webview; TypeScript types are erased at runtime.

Events are broadcasts, not request/response. A listener must tolerate duplicate or out-of-order delivery and must be removed when its window closes. Do not use an event to carry a secret that the UI should not hold.

### Build, signing and updates

```bash
npm run tauri dev
npm run tauri build
```

The build produces platform-specific bundles and installers. Build on each target OS or in a supported CI runner; a cross-compiled binary is not a native run. Sign the application with the platform's code-signing identity, notarize where the platform requires it, and verify the installed artifact.

The updater needs a signed update manifest and a trusted public key in the app. Serve updates over TLS, bind the artifact digest to the manifest, and keep a rollback path. Test an update from the previous release, a failed download, a bad signature and a restart during installation. A successful update check is not an installed update.

## Testing and debugging

- Unit-test command handlers as ordinary Rust functions with a fake state.
- Test the frontend against a mock IPC layer, then run the real app for integration.
- Add a smoke test that launches the built app, waits for the main window and exercises one command.
- Test capability denial: a command that should be blocked must fail even when called directly.
- Test path traversal, oversized IPC payloads, malformed JSON and cancellation.
- Run the app on each target OS with the system webview version you support. WebKitGTK, WebView2 and WKWebView are different engines.
- For a blank window, check the frontend dev server URL, CSP, console errors and the webview runtime. For a rejected command, check capability, command name, argument shape and serialization.

## Security

| Risk | Control |
| --- | --- |
| Remote content has IPC access | Bundle local assets; no remote IPC without a threat model |
| Overbroad capability | Per-window least privilege; remove unused plugins |
| XSS becomes host compromise | Strict CSP; sanitize rendered HTML; no `eval` |
| Path traversal | Canonicalize; enforce scope; reject symlinks outside root |
| Command argument injection | Validate types and ranges; never pass raw input to a shell |
| Secrets in frontend bundle | Keep secrets in Rust or the OS keychain |
| Unsigned update | Verify signature and digest before install |
| Logs leak tokens | Redact IPC payloads and headers |

Tauri's allowlist reduces the API surface; it does not validate your business logic. Authorization still belongs in Rust, close to the resource being protected.

## Performance

Measure startup, window-ready time, IPC latency, memory and bundle size on each platform. The webview dominates memory in many apps; loading a large framework bundle costs more than a small command layer. Avoid serializing large images or files through JSON; pass a scoped file handle or a streaming protocol instead. Profile the frontend and the Rust host separately before changing either.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Blank window in production | Wrong asset path or CSP blocking the bundle | Build frontend first; inspect console and CSP |
| `command not found` | Command not registered or wrong name | Add to `generate_handler!`; match the exact invoke name |
| Permission denied | Capability missing for that window/plugin | Add the narrow permission; verify schema |
| App works on one OS only | Native dependency or webview difference | Build and test on each target |
| Update downloads but does not install | Signature, manifest or install permission failure | Verify signature chain and platform installer logs |
| High memory | Large frontend bundle or retained webview state | Split routes, release resources, measure |
| Data corruption on close | Async write not awaited | Flush before exit; handle shutdown |

## Verification

This page is documentation-only. No Tauri app, installer, updater or signature was produced for this batch. When implementing it, verify on each target platform:

```bash
npm run tauri build
```

Then install the artifact, launch it, exercise one command, deny one capability, close and reopen it, and perform an update from the previous signed release. Record the OS, webview version and installer type. Do not call the build cross-platform verified because it compiled on one host.

## Sources

- Tauri documentation: <https://v2.tauri.app/>
- Calling Rust from the frontend: <https://v2.tauri.app/develop/calling-rust/>
- Capabilities and permissions: <https://v2.tauri.app/security/capabilities/>
- Distribution and signing: <https://v2.tauri.app/distribute/>
- Updater plugin: <https://v2.tauri.app/plugin/updater/>
- Testing Tauri applications: <https://v2.tauri.app/develop/tests/>

All source URLs returned HTTP 200 when checked on 2026-12-13. Tauri's configuration schema and plugin permissions change by major release; resolve them from the project's installed CLI and generated schema.

## Related

- `references/languages/rust/rust-gui.md` — Rust desktop toolkit selection and Tauri's place among native options.
- `references/application-types/desktop/advanced-desktop.md` — windows, state, lifecycle, settings and update architecture.
- `references/engineering/deployment/packaging-and-updates.md` — channels, signing, update policy and rollback.
