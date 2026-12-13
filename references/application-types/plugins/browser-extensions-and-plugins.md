---
title: "Browser extensions and plugins: privileges, packaging and boundaries"
topic: "application-types/plugins/browser-extensions-and-plugins"
scope: "How to design, secure, test and distribute browser extensions, editor extensions, native messaging hosts and in-application plugin systems"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions
  - https://developer.chrome.com/docs/extensions/develop/migrate/what-is-mv3
  - https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/manifest.json
  - https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging
  - https://code.visualstudio.com/api
  - https://plugins.jetbrains.com/docs/intellij/welcome.html
related:
  - references/application-types/web/frontend.md
  - references/languages/families/javascript-typescript.md
  - references/engineering/method/architecture-selection.md
---

# Browser extensions and plugins

An extension is privileged code running inside a host the user already trusts.
The permission model, message boundary and update channel are part of the
product, not implementation details. Editor extensions and application plugins
follow the same rule: a stable host contract, least privilege and a way to
disable a bad plugin matter more than API breadth.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Which kind of plugin are you building?](#which-kind-of-plugin-are-you-building)
- [The WebExtensions model](#the-webextensions-model)
- [Permissions, privacy and CSP](#permissions-privacy-and-csp)
- [Firefox and Chromium differences](#firefox-and-chromium-differences)
- [Native messaging](#native-messaging)
- [Packaging, signing and publishing](#packaging-signing-and-publishing)
- [IDE and editor extensions](#ide-and-editor-extensions)
- [Application plugin systems](#application-plugin-systems)
- [Discord: bots, not client mods](#discord-bots-not-client-mods)
- [Testing](#testing)
- [Failure modes](#failure-modes)

## When to use this page

- Building a Chrome, Chromium or Firefox extension with WebExtensions.
- Adding a native helper the browser cannot implement alone.
- Packaging, signing or publishing an extension, or diagnosing store review.
- Writing a VS Code or JetBrains extension, or designing a plugin system.
- Read `references/application-types/web/frontend.md` for page architecture and
  `references/engineering/security/quality-security.md` for threat modelling.

## Which kind of plugin are you building?

| Kind | Runs inside | Contract | Trust boundary |
| --- | --- | --- | --- |
| Browser extension | Extension process, content scripts, worker | `manifest.json` + WebExtensions APIs | User permissions; store review |
| Native messaging host | Separate process launched by the browser | Length-prefixed JSON over stdio | Extension identity; OS user |
| IDE extension | Editor process or extension host | Editor API and manifest | Marketplace signing; workspace trust |
| Application plugin | Process or sandbox | Host ABI/API and manifest | Host validates and isolates |
| Chat bot | Remote service | Platform API, OAuth scopes | Platform review and rate limits |

## The WebExtensions model

A WebExtensions add-on has five parts:

1. **Manifest** — identity, version, permissions, entry points and
   content-script matches.
2. **Background context** — in Manifest V3, usually a service worker that can be
   terminated when idle. Keep durable state in storage, not globals.
3. **Content scripts** — injected JavaScript in an isolated world: DOM access,
   but not the page's JavaScript variables.
4. **UI surfaces** — popup, options, side panel, menus, commands, devtools and
   new-tab overrides.
5. **Storage and messaging** — `storage.local`, `storage.session`,
   `storage.sync` and messages between contexts.

Manifest V3 forbids remotely hosted executable code. Every JavaScript file must
be packaged; `eval`, `new Function` and CDN script tags are not compliant.
WebAssembly may require an explicit CSP allowance depending on browser and
context; verify current policy instead of assuming it works.

```json
{
  "manifest_version": 3,
  "name": "Page Notes",
  "version": "1.0.0",
  "permissions": ["storage", "activeTab"],
  "action": {"default_popup": "popup.html", "default_title": "Page Notes"},
  "background": {"service_worker": "background.js", "type": "module"},
  "content_scripts": [
    {"matches": ["https://*/*"], "js": ["content.js"], "run_at": "document_idle"}
  ]
}
```

`activeTab` grants temporary access to the active tab after a user gesture,
usually enough for a note action. Prefer it to broad `host_permissions`; add
host permissions only for sites the feature genuinely needs, and explain why in
the listing. Firefox signing also needs a stable ID:

```json
"browser_specific_settings": {
  "gecko": {"id": "page-notes@example.org", "strict_min_version": "128.0"}
}
```

Keep vendor-specific keys in a Firefox build overlay rather than assuming every
store accepts the same manifest unchanged.

### Message passing

Content script:

```js
const note = await chrome.runtime.sendMessage({
  type: "note:get",
  url: location.href,
});
renderNote(note);
```

Service worker:

```js
chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (message?.type !== "note:get") return;
  chrome.storage.local
    .get(`note:${message.url}`)
    .then((value) => sendResponse({ text: value[`note:${message.url}`] ?? "" }))
    .catch((error) => sendResponse({ error: String(error) }));
  return true; // keep the channel open for the async response
});
```

Returning `true` is required when responding asynchronously in Chrome's callback
model. Validate every message field; content scripts and extension pages are
different contexts. Never evaluate message content as code or inject it with
`innerHTML` without sanitisation.

`storage.local` persists until removal, `storage.session` survives worker
restarts but not browser restarts, and `storage.sync` has quotas and is not a
database. Do not keep authoritative state only in worker memory.

## Permissions, privacy and CSP

- Request the narrowest permission that implements the feature. Prefer
  `activeTab` and optional permissions to `<all_urls>`.
- Treat host permissions as data access; a script that reads every page can read
  banking, health and internal business pages. Request optional permissions at
  the point of use, and explain why.
- Never send page content, credentials, cookies or history to a server without
  explicit user action and a privacy policy. Keep secrets out of the bundle:
  anything shipped to the browser is readable.
- Sanitise DOM insertion; page content is untrusted. Prefer `textContent`,
  `createElement` and a vetted sanitiser over raw HTML.
- Respect the extension CSP. A blocked inline or remote script is a security
  control, not a bug to bypass.

## Firefox and Chromium differences

| Area | Chromium / Chrome | Firefox |
| --- | --- | --- |
| API style | `chrome.*`, callbacks; promises for many APIs | `browser.*` promises; `chrome.*` compatibility |
| Identity | Store item and optional `key` | `browser_specific_settings.gecko.id` |
| Signing | Chrome Web Store distributes signed items | AMO signs XPI packages |

Use a small compatibility wrapper or `webextension-polyfill`, and test both
browsers. A Chrome extension is not automatically a Firefox extension just
because its manifest parses.

## Native messaging

Native messaging lets an extension talk to a local executable when the browser
sandbox cannot do the job. The browser starts the host as a separate process and
communicates with length-prefixed JSON over stdin/stdout:

```text
4-byte little-endian length | UTF-8 JSON payload
```

Host manifest (Chrome on Linux, simplified):

```json
{
  "name": "org.example.page_notes",
  "path": "/usr/local/lib/page-notes/page-notes-host",
  "type": "stdio", "allowed_origins": ["chrome-extension://abcdefghijklmnop/"]
}
```

On Linux, Chrome reads `~/.config/google-chrome/NativeMessagingHosts/` and
Firefox reads `~/.mozilla/native-messaging-hosts/`; macOS uses Application
Support. On Windows, register under `HKCU\Software\Google\Chrome\NativeMessagingHosts\<name>`
(or Firefox equivalent) with the manifest path as the default value.

Host rules: accept only expected shapes and bound lengths; never pass message
data to a shell; treat the extension ID as authorization, not proof of benign
input; write protocol data to stdout and logs to stderr; exit when stdin closes.
Install with user-level permissions where possible.

## Packaging, signing and publishing

A package is a ZIP/XPI whose **root** contains `manifest.json`; a top-level
folder is a common store rejection. Exclude source maps, tests, secrets and
development certificates unless the store requires source for review.

- **Chrome Web Store:** upload the ZIP, complete privacy practices, justify each
  permission, expect review, and let the store sign and distribute the item.
  Enterprise policies can force-install by ID.
- **Firefox AMO:** `web-ext lint`, `web-ext build`, then submit for signing. AMO
  returns a signed XPI; self-distribution still needs signing unless the build is
  developer-only.
- **Edge and other Chromium stores:** usually accept a Chromium package but have
  separate review and identity requirements.

Stores handle hosted updates. Self-hosted Chromium extensions need an update
manifest and signed CRX, a path restricted on managed browsers; do not design
around store policy. Version every release and migrate stored data. A permission
increase can disable the extension until the user re-approves it.

## IDE and editor extensions

A VS Code extension is an npm package with a contribution model and an extension
host entry point:

```json
{
  "name": "page-notes",
  "publisher": "example",
  "version": "1.0.0",
  "engines": {"vscode": "^1.90.0"},
  "activationEvents": ["onCommand:pageNotes.open"],
  "main": "./out/extension.js",
  "contributes": {"commands": [
    {"command": "pageNotes.open", "title": "Page Notes: Open"}
  ]}
}
```

Register commands in `activate(context)`, push every disposable into
`context.subscriptions`, and use the `vscode` API rather than editing files
behind the editor. Webviews need a restrictive CSP and must not load remote
code. Respect workspace trust. Package with `vsce` and test the VSIX in a clean
profile.

JetBrains plugins use `plugin.xml` to declare actions, services and dependencies,
plus a Gradle IntelliJ Platform build. Compatibility uses
`since-build`/`until-build`, checked by the plugin verifier. UI work belongs on
the EDT, background work needs progress/cancellation, and index access has
threading rules. Prefer stable extension points and test the oldest and newest
supported IDE builds.

## Application plugin systems

A plugin system is an API plus a lifecycle: **discovery** (directories,
manifests), **identity/version** (plugin ID, host API range), **capabilities**,
**isolation** (process, WASM or container), **lifecycle** (load, enable,
disable, unload, crash) and **failure policy** (a broken plugin must not take
down the host).

A stable C ABI with versioned structs works for native plugins when both sides
share a compiler ABI. For untrusted plugins, prefer a process or WASM boundary
with a narrow message protocol. Never `dlopen` code from a world-writable
directory, and never promise compatibility you do not test across host versions.

## Discord: bots, not client mods

Build Discord integrations as **official bots** using the Discord Application
API: create an application, grant OAuth2 scopes, connect to the Gateway with the
intents you need, and use slash commands or HTTP endpoints. Validate interaction
signatures, respect rate limits, store tokens server-side, and request only the
permissions required. Client modifications and third-party plugins injected into
the Discord desktop client violate the Terms of Service and can terminate
accounts; they also execute untrusted code inside a logged-in client. This corpus
does not provide instructions for them.

## Testing

- Integration-test in a real browser profile. Chromium loads an unpacked
  extension through launch flags; Playwright can use a persistent context.
  Headless support is limited, so use a display when required.
- Firefox: `web-ext lint` for manifest/API problems and `web-ext run` for a
  temporary profile. Check the service worker/event page console and content
  script console separately.
- Test permission denial, not only the granted path. Test native messaging with
  a fake host that echoes framed messages and one that sends malformed lengths;
  the extension must fail closed. Load the packaged artifact from a clean
  checkout and confirm `manifest.json` is at the root.

This page describes documented behaviour and was not exercised against a browser
in this build. Browser APIs, Manifest V3 support and store policies change;
verify against current MDN, Chrome and AMO documentation before release.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Extension stops after idle | Worker terminated; state was in memory | Persist state in `storage.local`; rehydrate on wake |
| Message response is undefined | Async handler did not return `true` | Return `true` and always call `sendResponse` |
| Store rejects package | Manifest inside a folder or remote code present | Zip contents at root; bundle code |
| Content script cannot see page variables | Isolated world by design | DOM/`postMessage` with validation |
| Firefox fails to load | Chrome-only manifest/API | Firefox build with `browser_specific_settings` |
| Update loses settings | Schema changed without migration | Version stored data and migrate |
| Plugin crashes host | In-process untrusted native code | Process/WASM boundary with restart policy |

## Verification

```bash
web-ext lint --source-dir dist/
web-ext build --source-dir dist/
unzip -l page-notes.zip | head
unzip -p page-notes.zip manifest.json
```

Load the unpacked directory in each browser, exercise the popup/content-script
round trip, deny a permission and confirm the failure is handled. For a native
host, send a valid and a malformed frame; the host must reject the latter.
Store review and cross-browser behaviour remain manual.

## Sources

- MDN WebExtensions: <https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions>
- Chrome Manifest V3: <https://developer.chrome.com/docs/extensions/develop/migrate/what-is-mv3>
- WebExtensions manifest: <https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/manifest.json>
- Chrome native messaging: <https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging>

## Related

- `references/application-types/web/frontend.md` for DOM, CSP and accessibility rules.
- `references/languages/families/javascript-typescript.md` for bundling and runtime
  targets.
- `references/engineering/method/architecture-selection.md` for plugin boundaries and
  versioned contracts.
