---
title: "Electron: process boundaries, secure IPC and desktop delivery"
topic: "frameworks/electron/electron"
scope: "How Electron splits a desktop application into main, renderer and preload contexts, and how to design IPC, lifecycle, security, testing and packaging around that boundary"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://www.electronjs.org/docs/latest/tutorial/process-model
  - https://www.electronjs.org/docs/latest/tutorial/context-isolation
  - https://www.electronjs.org/docs/latest/tutorial/security
  - https://www.electronjs.org/docs/latest/tutorial/ipc
  - https://www.electronjs.org/docs/latest/tutorial/application-distribution
  - https://www.electronjs.org/docs/latest/tutorial/automated-testing
  - https://www.electronjs.org/docs/latest/tutorial/distribution-overview
related:
  - references/frameworks/tauri/tauri.md
  - references/application-types/desktop/advanced-desktop.md
  - references/engineering/deployment/packaging-and-updates.md
---

# Electron

Electron packages a Chromium renderer and a Node.js main process into one desktop product. The web UI gets modern browser APIs; the main process gets files, windows, menus, notifications, updates and operating-system integration. The boundary between them is the architecture. A working window proves very little about the security, lifecycle or update path.

This page covers the Electron-specific mechanics. Desktop window ownership, settings migration and platform capability fallbacks belong in `references/application-types/desktop/advanced-desktop.md`. Packaging policy belongs in `references/engineering/deployment/packaging-and-updates.md`.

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

- Starting an Electron application with more than one window or any native capability.
- Reviewing a renderer that can reach Node.js, the filesystem or a shell.
- Designing typed IPC between a web frontend and the main process.
- Packaging, signing or updating an Electron application.
- Debugging a blank window, a missing preload API or a platform-only launch failure.
- Deciding whether Electron's bundled Chromium is a better trade-off than Tauri's system webview.
- Read `references/frameworks/tauri/tauri.md` when binary size and native runtime reuse matter more than a consistent Chromium version.

## The model

Electron uses multiple processes:

```text
main process (Node.js)
├── application lifecycle, windows, menus, tray, updates
├── native modules and privileged operating-system calls
└── one or more renderer processes (Chromium)
    ├── HTML, CSS, JavaScript, images and UI state
    ├── optional preload script in an isolated context
    └── no direct Node.js access in the secure configuration
```

| Context | Runtime | Privilege | Correct responsibility |
| --- | --- | --- | --- |
| Main | Node.js | Full application privilege | Windows, files, dialogs, updates, OS integration |
| Renderer | Chromium | Untrusted web content | Presentation and user interaction |
| Preload | Renderer with limited Node access | The narrow bridge | Expose a small, validated API with `contextBridge` |
| Utility process | Node.js child | Bounded background work | Parsing, indexing or crash-isolated services |

The main process is the application entry point. It creates `BrowserWindow` objects, and each window loads a page in a separate renderer. A renderer can be sandboxed, so it cannot read files or spawn processes directly. Privileged work goes through IPC to the main process.

`contextIsolation` separates the preload script's JavaScript world from the page's world. The page cannot reach Electron internals or the preload's Node objects. `contextBridge` exposes a deliberately small API instead. Context isolation and sandboxing are security defaults in modern Electron; keep them explicit in code so a future change cannot silently weaken the boundary.

A preload script is not a general-purpose backend. It runs before page content and has a privileged bridge, so every function it exposes becomes part of the renderer's attack surface. Expose verbs such as `loadProfile()` and `saveDocument(id, bytes)`, not raw `ipcRenderer`, `fs` or `child_process`.

## Working knowledge

### Project layout

```text
app/
├── package.json
├── forge.config.js
├── src/
│   ├── main/
│   │   ├── main.js
│   │   ├── windows.js
│   │   ├── ipc/
│   │   └── services/
│   ├── preload/
│   │   └── preload.js
│   └── renderer/
│       ├── index.html
│       ├── app.js
│       └── styles.css
├── assets/
└── tests/
    ├── unit/
    └── e2e/
```

Keep the main process split into window management, IPC adapters and ordinary services. Services should be testable without Electron. The preload should contain no business logic beyond argument checks and calls. The renderer should not know filesystem paths or native handles.

### A secure window

```js
const { app, BrowserWindow } = require("electron");
const path = require("node:path");

function createWindow() {
  const win = new BrowserWindow({
    width: 1100,
    height: 760,
    show: false,
    webPreferences: {
      preload: path.join(__dirname, "../preload/preload.js"),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true
    }
  });

  win.once("ready-to-show", () => win.show());
  win.loadFile(path.join(__dirname, "../renderer/index.html"));
}

app.whenReady().then(createWindow);
```

This is illustrative and was not executed for this batch. `show: false` plus `ready-to-show` avoids a white flash. Do not disable `contextIsolation` to make a library work; replace the library or move the operation behind IPC.

### Preload and typed IPC

```js
// preload.js
const { contextBridge, ipcRenderer } = require("electron");

contextBridge.exposeInMainWorld("desktop", {
  loadProfile: () => ipcRenderer.invoke("profile:load"),
  saveDocument: (id, text) => ipcRenderer.invoke("document:save", { id, text })
});
```

```js
// main process
const { ipcMain } = require("electron");

ipcMain.handle("profile:load", async (event) => {
  assertTrustedSender(event);
  return profileService.load();
});

ipcMain.handle("document:save", async (event, payload) => {
  assertTrustedSender(event);
  const document = validateDocument(payload);
  return documentService.save(document);
});
```

`invoke` and `handle` form a request/response pair and propagate a rejected promise. `send` and `on` are one-way messages. Events suit notifications and progress; they are not a substitute for a response when the UI must know whether an operation succeeded.

Validate every field from the renderer. TypeScript types disappear at runtime. Check string lengths, identifiers, path boundaries, numeric ranges and enum values in the main process. Return a stable error shape; do not leak stack traces, filesystem paths, tokens or raw database errors.

### Window lifecycle and single instance

```js
const gotLock = app.requestSingleInstanceLock();
if (!gotLock) {
  app.quit();
} else {
  app.on("second-instance", () => {
    const win = BrowserWindow.getAllWindows()[0];
    if (win) {
      if (win.isMinimized()) win.restore();
      win.focus();
    }
  });
}

app.on("window-all-closed", () => {
  if (process.platform !== "darwin") app.quit();
});

app.on("activate", () => {
  if (BrowserWindow.getAllWindows().length === 0) createWindow();
});
```

A second launch should focus the existing window or open the requested document, not start a second copy of the app. The single-instance lock should be acquired before creating windows. On macOS, the app commonly stays alive after the last window closes; on Windows and Linux, the default differs. Make the policy explicit.

Flush durable state before exit. A renderer unload event is not a reliable save point. Keep the document write in the main process and wait for the write or journal it before the window is destroyed.

### Menus, tray and native capabilities

Menus, tray icons, notifications, file dialogs, global shortcuts and protocol handlers live in the main process. Treat each as an optional capability with a fallback. A tray icon may be unavailable on a GNOME session; a notification may be suppressed by the desktop; a file association may be unset.

Use a platform adapter rather than scattering `process.platform` checks through the UI. The renderer asks for a capability; the main process reports availability and performs the operation. Do not expose a generic `invokeNative(command, args)` bridge. Each capability gets its own validated handler.

### Packaging, signing and updates

Electron core does not package an application. Use maintained tooling such as Electron Forge, which wraps the application and creates platform-specific distributables, or package manually from the Electron binaries. Build on each target operating system or on a supported CI runner.

```bash
npm install
npm run package
npm run make
```

The exact scripts come from the project's Forge configuration. A successful package command does not prove the installed artifact launches, signs correctly or updates. Sign the application on each platform, notarize where required, and test the installer and uninstaller on a clean user profile.

The built-in `autoUpdater` module is tied to a Squirrel-style update model and is not a complete cross-platform update strategy on its own. Choose the update mechanism the packager supports, verify the update signature and feed, and test the previous release updating to the current one. Keep a rollback path. Never install an unsigned update because it arrived over HTTPS.

## Testing and debugging

- Unit-test main-process services without Electron.
- Test preload and IPC handlers with plain Node tests and a fake `event` only for shallow checks.
- Test argument validation, path traversal, oversize payloads, missing handlers and rejected permissions.
- Use Electron's documented WebDriver or Playwright routes for end-to-end tests of the packaged application. Playwright's Electron support is marked experimental; pin the test tool version and keep a small smoke suite.
- Launch the built app, not only the dev server. A dev-only preload path or CSP difference is a common false pass.
- Test one window opening, a second window, a second launch, quit, reopen and an interrupted save.
- Test update metadata and signatures with a staging feed before production.
- For a blank window, inspect the renderer console, preload path, CSP, `loadFile` path and whether the window was shown before `ready-to-show`.

A smoke test should prove: the app starts, the preload object exists, one IPC call returns data, a denied call fails, the window closes, and the process exits. A screenshot of a blank window is not evidence.

## Security

| Risk | Control |
| --- | --- |
| Renderer has Node.js access | `nodeIntegration: false`, `contextIsolation: true`, `sandbox: true` |
| Page can call arbitrary main functions | Small allowlisted IPC API, one handler per operation |
| Remote content gains host privilege | Bundle local UI; never enable Node for remote pages |
| XSS becomes native compromise | Strict CSP, escaping, sanitised HTML, no `eval` |
| Path traversal | Canonicalise paths, enforce a root, reject symlinks outside it |
| Shell injection | Do not pass user text to a shell; use argument arrays and allowlists |
| Navigation to hostile origin | Deny unexpected `will-navigate` and `setWindowOpenHandler` requests |
| Secrets in renderer bundle | Keep secrets in main or the OS keychain; never ship them in assets |
| Unsigned update | Verify signature and feed metadata before install |
| Leaky logs | Redact tokens, cookies, file paths and IPC payloads |

Use a content security policy that permits only the resources the app needs. A typical local app starts with `default-src 'self'`, a script policy without inline script, and an explicit `connect-src` for its API. If the app must render remote content, put it in a separate view with no preload bridge and no IPC access.

Handle navigation and new windows explicitly:

```js
win.webContents.setWindowOpenHandler(() => ({ action: "deny" }));
win.webContents.on("will-navigate", (event, url) => {
  if (!isAllowedAppUrl(url)) event.preventDefault();
});
```

Do not expose the IPC `event` object to renderer callbacks. It contains sender information that a compromised page must not receive. Wrap listeners and pass only the validated data.

## Performance

Measure startup to first meaningful paint, window-ready time, renderer memory per window, main-process CPU and installer size. Chromium dominates memory. Loading a large frontend framework for a small utility costs more than the native code around it.

Keep the main process free of synchronous file reads, large JSON parsing and blocking crypto. Use worker threads or a utility process for CPU-heavy work. Do not send large files through IPC as base64; use a scoped file handle, a stream protocol or a native dialog result.

Limit the number of live renderers. A hidden window still holds memory, timers and listeners. Destroy windows that are no longer needed, and remove IPC listeners when their owner closes. Use `ready-to-show`, avoid loading remote fonts before first paint, and split the renderer bundle by route or panel.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Blank window in production | Wrong `loadFile` path, CSP block or preload path | Inspect renderer console; verify packaged paths |
| `window.desktop` is undefined | Preload failed or context isolation changed | Check preload path, syntax and `contextBridge` call |
| `No handler registered` | Channel name mismatch or handler registered after load | Register handlers before creating windows; share channel constants |
| Second launch starts another app | Single-instance lock missing or too late | Request the lock before window creation; forward arguments |
| App hangs on quit | Blocking work or an unfinished save | Journal work; cancel workers; flush with a timeout |
| Works in dev, fails in installer | Unpacked assets or missing native dependency | Test the packaged artifact on a clean profile |
| Update downloads but cannot install | Signature, feed metadata or platform permission | Verify signature chain and installer logs |
| High memory after closing windows | Renderers or listeners retained | Destroy windows; remove listeners; measure heap |

## Verification

This page is documentation-only. No Electron app, installer or update was built for this batch. When implementing it, verify:

```bash
npm run package
npm run make
```

Install the artifact on each claimed platform, launch it, confirm the preload API, exercise one allowed IPC call and one denied call, close and reopen, then update from the previous signed release. Record the Electron version, Chromium version, OS and installer type. A dev-mode launch is not delivery evidence.

## Sources

- Electron process model: <https://www.electronjs.org/docs/latest/tutorial/process-model>
- Context isolation: <https://www.electronjs.org/docs/latest/tutorial/context-isolation>
- Security checklist: <https://www.electronjs.org/docs/latest/tutorial/security>
- Inter-process communication: <https://www.electronjs.org/docs/latest/tutorial/ipc>
- Application packaging: <https://www.electronjs.org/docs/latest/tutorial/application-distribution>
- Automated testing: <https://www.electronjs.org/docs/latest/tutorial/automated-testing>
- Distribution overview: <https://www.electronjs.org/docs/latest/tutorial/distribution-overview>

Electron and Chromium APIs are version-sensitive. Resolve the installed Electron version from the lockfile and check its documentation before relying on a security default or updater behaviour.

## Related

- `references/frameworks/tauri/tauri.md` — a smaller system-webview alternative and its Rust capability boundary.
- `references/application-types/desktop/advanced-desktop.md` — windows, state, background work, settings and platform integration.
- `references/engineering/deployment/packaging-and-updates.md` — channels, signing, staged rollout and rollback.
