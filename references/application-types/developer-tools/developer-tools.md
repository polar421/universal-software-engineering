---
title: "Developer tools: language servers, debug adapters and extensions"
topic: "application-types/developer-tools/developer-tools"
scope: "How to build developer tools around LSP, DAP, editor extensions, indexing, sandboxing, packaging and testing"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://microsoft.github.io/language-server-protocol/
  - https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/
  - https://microsoft.github.io/debug-adapter-protocol/
  - https://code.visualstudio.com/api
  - https://code.visualstudio.com/api/language-extensions/language-server-extension-guide
  - https://tree-sitter.github.io/tree-sitter/
related:
  - references/application-types/cli/cli-applications.md
  - references/engineering/tooling/editors-and-toolchains.md
  - references/application-types/plugins/advanced-plugins.md
---

# Developer tools

A developer tool is a product with a protocol contract. A language server, a
debug adapter, an editor extension and a CLI all run inside someone else's
workflow, against someone else's repository, often with a clock running. The
difference between a useful tool and an abandoned one is usually startup time,
failure recovery and whether it tells the user what went wrong.

The two protocols worth designing around are the Language Server Protocol (LSP)
for code intelligence and the Debug Adapter Protocol (DAP) for debugging. An
editor extension can be a thin client for both, or a self-contained tool with
its own UI.

## When to use this page

- Building a language server, formatter, linter or code-action provider.
- Adding a debugger integration through DAP.
- Writing a VS Code, JetBrains, Neovim or Zed extension.
- Indexing a large repository and need incremental, cancellable work.
- A tool works on a small project but hangs or runs out of memory on a monorepo.

For CLI process contracts and exit codes, read
`references/application-types/cli/cli-applications.md`. For editor configuration
rather than tool authoring, read
`references/engineering/tooling/editors-and-toolchains.md`.

## The model

LSP is JSON-RPC over a transport, usually stdio. The client and server exchange
an `initialize` request and capabilities, then notifications and requests:

```text
editor (client)                         language server
     | ---- initialize ----------------> |
     | <--- capabilities --------------- |
     | ---- textDocument/didOpen -------> |
     | <--- publishDiagnostics --------- |
     | ---- textDocument/completion ----> |
     | <--- completion items ------------ |
     | ---- shutdown --------------------> |
```

Key properties:

- The server does not own the document. The client sends versions and changes.
- Capabilities are negotiated. Do not assume a client supports a feature.
- Requests can be cancelled; long work must observe cancellation.
- Diagnostics are pushed, not polled.
- A server can crash; the editor should recover or report it, not freeze.

DAP has a similar shape for debugging: `initialize`, `launch` or `attach`,
breakpoints, threads, stack frames, scopes, variables, continue/step and events.
The adapter translates a debugger's native protocol into DAP; the editor is the
client.

An editor extension is a host plugin. It has a manifest, activation events,
commands, UI contributions and a lifecycle. It should not reimplement LSP; it
should start and configure the server, then render the results.

## Working with the protocols

### A minimal language server

Use an existing LSP library for the JSON-RPC framing and typed messages. The
framing is `Content-Length` headers followed by a JSON body; implementing it by
hand is a source of deadlocks.

```ts
connection.onInitialize((params) => ({
  capabilities: {
    textDocumentSync: 2, // incremental
    completionProvider: { triggerCharacters: [".", ":"] },
    hoverProvider: true,
    definitionProvider: true,
  },
  serverInfo: { name: "example-lsp" },
}));

connection.onDidChangeTextDocument(({ contentChanges }) => {
  for (const change of contentChanges) {
    documents.apply(change);
  }
  scheduleAnalysis();
});
```

The `textDocumentSync` value and capability fields must match the installed LSP
version. Do not copy them without checking the specification. Incremental sync
requires applying ranged edits in order; a full-sync server can use the whole
text but pays more bandwidth.

`initialize` should return quickly. Start indexing asynchronously and publish
diagnostics as results arrive. A client that waits for a full index before
showing anything feels broken.

### Workspace indexing

Separate three scopes:

1. **Open documents** — highest priority, edited in memory, never stale.
2. **Workspace symbols** — parsed from disk, updated incrementally.
3. **Dependencies** — read-only, often prebuilt indexes or caches.

Use a real parser (tree-sitter or the compiler's parser) for syntax, and the
compiler or a semantic index for name resolution. Regex parsing is acceptable
for a formatter's first pass, not for correct go-to-definition.

Persist the index with a schema version and a workspace fingerprint. Invalidate
it when the compiler version, build configuration, branch or dependency lock
changes. A stale index that confidently returns wrong locations is worse than no
index.

### Cancellation and debouncing

The editor sends changes faster than a full analysis can run. Debounce typing,
cancel superseded requests, and keep a bounded queue. The `$/cancelRequest`
notification is advisory; check a cancellation token at safe points and return
the protocol's cancellation error.

Never block the JSON-RPC read loop on a long computation. Read messages
continuously, dispatch work to a pool, and serialize writes. One slow request
must not prevent `shutdown` or cancellation from being processed.

### DAP

A debug adapter needs a launch configuration, a transport and a debugger
backend. The adapter must map breakpoints from source paths to the backend's
format, translate thread/stack/variable requests, and emit stopped, continued and
terminated events.

```json
{
  "type": "example",
  "request": "launch",
  "name": "Debug example",
  "program": "${workspaceFolder}/build/app",
  "args": [],
  "stopOnEntry": true
}
```

Path mapping is the most common failure: the debugger reports a path inside a
container, remote host or build sandbox, and the editor shows an unbound
breakpoint. Define source maps explicitly and test them in the same environment
the user runs.

### Editor extension packaging

A VS Code extension is an npm package with a manifest, activation events and a
`main` entry. Keep activation narrow: activating on startup for a command the
user rarely invokes slows every window.

```json
{
  "name": "example-tools",
  "publisher": "example",
  "version": "0.0.0",
  "engines": { "vscode": "REPLACE_WITH_TESTED_RANGE" },
  "activationEvents": ["onCommand:example.index"],
  "main": "./out/extension.js",
  "contributes": {
    "commands": [{ "command": "example.index", "title": "Example: Index" }]
  }
}
```

The version and editor range above are placeholders. Replace them with the
release version and the range you actually test; activation events are also
version-sensitive. Push disposables into the extension
context, cancel background work on deactivate, and do not ship a webview that
loads remote code.

## Security

Developer tools often run with more access than the code they inspect.

- **Workspace trust.** Do not execute build scripts, package managers or
  repository-provided binaries just because a folder was opened. Ask for trust
  and explain what will run.
- **Path handling.** Resolve symlinks and reject paths outside the workspace when
  the tool promises containment. A language server reading arbitrary files is a
  data exfiltration path.
- **Command injection.** Pass arguments as arrays, never interpolate a file name
  into a shell string.
- **Extension supply chain.** Pin dependencies, review install scripts, sign
  releases and publish from a controlled account.
- **Telemetry.** Off by default or clearly disclosed; never include source code,
  file contents, environment variables or secrets.
- **Secrets.** Do not read `.env` files, cloud credentials or SSH keys unless the
  feature requires them and the user has consented.

A language server is not a sandbox. If it parses untrusted projects, isolate it
in a process, bound memory and CPU, and do not let it execute project code.

## Performance

- Start with an empty index and stream diagnostics; do not block initialization.
- Parse incrementally and cache syntax trees.
- Debounce analysis, cancel stale work and bound concurrency.
- Keep memory proportional to open files plus a configurable index budget.
- Use a binary or compact on-disk index for large workspaces; JSON for every
  symbol does not scale.
- Measure cold start, first diagnostic, completion latency and memory on a large
  repository.
- Test on a network filesystem and a container; file watching behaves
  differently there.

## Testing and debugging

- Unit-test protocol handlers with recorded request/response fixtures.
- Run a conformance suite for the LSP features you claim.
- Test incremental edits, undo, rename, multi-root workspaces and missing files.
- Test cancellation and server shutdown under load.
- For DAP, test launch, attach, breakpoints, stepping, exceptions and disconnect.
- Load the packaged extension in a clean editor profile and test the marketplace
  artifact, not the source tree.
- Capture logs with a request ID; never log full file contents by default.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Editor hangs on open | Server blocks the read loop during indexing | Dispatch work; read messages continuously |
| Completion is always empty | Capability not advertised or wrong trigger | Check `initialize` result and client support |
| Diagnostics never clear | Server only publishes on change, not on close | Publish empty diagnostics on close/delete |
| Go-to-definition points to stale code | Index not invalidated after branch/dependency change | Fingerprint and rebuild the index |
| Breakpoints are unbound | Source path mismatch | Add source maps and test in the same runtime |
| Extension slows startup | Broad activation events | Activate on command or language event |
| Tool executes repo code on open | No workspace trust gate | Require explicit trust before running builds |
| Memory grows with large repos | Unbounded symbol cache | Set a budget, evict and persist compactly |

## Verification

This page is documentation-only. No server, adapter or extension was built or
run in this batch.

For a real tool, verify:

1. Start the server against an empty workspace and a large workspace; record
   initialization time and first diagnostic.
2. Open, edit, undo and close a document; confirm diagnostics and symbols update.
3. Cancel a long completion and confirm the server stays responsive.
4. Kill the server and confirm the client reports and can restart it.
5. Launch and attach a debug session; confirm breakpoints bind and stepping
   works.
6. Install the packaged extension in a clean profile with workspace trust
   denied; confirm no project code runs.
7. Check the protocol version and editor compatibility before release.

## Sources

- Language Server Protocol: <https://microsoft.github.io/language-server-protocol/>
- LSP specification: <https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/>
- Debug Adapter Protocol: <https://microsoft.github.io/debug-adapter-protocol/>
- VS Code extension API: <https://code.visualstudio.com/api>
- VS Code language server guide: <https://code.visualstudio.com/api/language-extensions/language-server-extension-guide>
- Tree-sitter: <https://tree-sitter.github.io/tree-sitter/>

## Related

- `references/application-types/cli/cli-applications.md` for process contracts,
  exit codes and distribution.
- `references/engineering/tooling/editors-and-toolchains.md` for editor
  configuration and language tooling.
- `references/application-types/plugins/advanced-plugins.md` for extension
  manifests, isolation and lifecycle.
