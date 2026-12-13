---
title: "Application lifecycle: startup, suspension, shutdown and recovery"
topic: "engineering/architecture/application-lifecycle"
scope: "How to design one lifecycle model across desktop, mobile, web and service applications: startup, readiness, suspension, shutdown, update and crash recovery"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://developer.android.com/topic/libraries/architecture/lifecycle
  - https://developer.apple.com/documentation/uikit/managing-your-app-s-life-cycle
  - https://learn.microsoft.com/en-us/windows/apps/develop/launch/app-lifecycle
  - https://developer.chrome.com/docs/web-platform/page-lifecycle-api
  - https://www.electronjs.org/docs/latest/api/app
  - https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html
related:
  - references/application-types/desktop/advanced-desktop.md
  - references/application-types/mobile/advanced-mobile.md
  - references/application-types/web/advanced-web.md
  - references/engineering/deployment/packaging-and-updates.md
---

# Application lifecycle

Every application has a lifecycle even when its framework does not name one.
The process starts, acquires resources, becomes ready, handles work, loses focus
or power, shuts down, updates, and sometimes dies without warning. The expensive
failures happen when those transitions are implicit: startup is half complete but
the health check passes, a shutdown loses a queued write, or a restored process
reuses state from a different version.

This page owns the cross-application lifecycle contract. Platform pages own the
toolkit details: desktop window and toolkit mechanics are in
`references/application-types/desktop/advanced-desktop.md`, mobile process death
and background execution are in `references/application-types/mobile/advanced-mobile.md`,
and the web request path is in `references/application-types/web/advanced-web.md`.
Read those pages for platform API names; use this page to decide the states,
ordering, persistence and evidence.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Platform notes](#platform-notes)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Designing startup and shutdown for a new desktop, mobile, web or service app.
- A health check passes before the app can serve valid work.
- A second launch opens a duplicate process or loses the first window.
- Users lose drafts after a crash, update, logout or process death.
- A deployment restarts an app while background work is still running.
- The app has no explicit recovery path after a partial update or migration.

## The model

A lifecycle is a state machine plus a set of durable facts. The states differ by
platform, but the obligations are stable:

```text
created -> initialising -> ready -> active <-> suspended
                                  |          |
                                  +-> draining -> stopped
                                  +-> failed -> recovered or stopped
```

Three things are separate and must not be conflated:

1. **Process state.** Does the operating system have a live process? Android and
   iOS may kill a backgrounded process; a Windows App SDK desktop process keeps
   running until it exits; a web page may be frozen, discarded or terminated.
2. **Visible state.** Is there a window, scene, page or request handler that can
   accept work? A process can be alive with no visible surface.
3. **Application readiness.** Can the app produce correct results? A listening
   socket is not readiness if the database migration is still running.

The lifecycle contract names, for each transition:

| Question | Required answer |
| --- | --- |
| Who may initiate the transition? | User, OS, supervisor, deploy tool or the app itself |
| Is it cancellable? | Yes/no, and what happens to in-flight work |
| What must be durable before it completes? | Files, settings, journal, queue acknowledgement |
| What is the deadline? | Startup budget, drain budget, forced-kill threshold |
| What is the recovery action? | Retry, restore, roll back, fail closed |
| What evidence proves it happened? | Log, metric, exit status, probe result |

### Startup is a sequence, not a constructor

A safe startup order is:

```text
1. establish identity and environment
2. load and validate configuration
3. acquire single-instance or leader lock
4. open storage and run/validate migrations
5. initialise dependencies with bounded timeouts
6. start accepting work
7. report ready
8. start deferrable background work
```

Steps 1–5 can fail. Step 6 must not happen before step 4 if serving a request
could read an old schema. Step 7 must not happen before step 6 if a load balancer
will send traffic. Step 8 can happen after readiness because it is not needed to
answer the first correct request.

For services, a readiness probe is a contract: it must fail while the app cannot
serve correct traffic and pass only after the listener, configuration, storage
and required dependencies are usable. A liveness probe answers a different
question: is the process wedged beyond recovery? Restarting on a failed
dependency is usually wrong because it creates a restart loop.

For desktop and mobile, the equivalent is a **usable first frame**. Show a shell
quickly, but keep destructive actions and data writes disabled until the durable
store and migrations are ready. A loading screen that accepts edits before the
schema is ready creates a second, avoidable failure path.

### Shutdown is a protocol

A clean shutdown has a deadline and an order:

```text
stop accepting new work
-> stop starting new background jobs
-> cancel deferrable work and persist checkpoints
-> drain or requeue in-flight work
-> flush logs, metrics and durable state
-> release locks and close resources
-> exit with a status that describes the outcome
```

The supervisor must send a catchable signal first, allow the drain window, then
force termination. The app must not ignore the signal until the supervisor kills
it. For a desktop app, closing the last window is not always the same as
quitting; decide whether the process stays alive and expose that behaviour in a
setting. For a mobile app, the OS can terminate without a graceful callback, so
every important write must already be durable or recoverable.

Use idempotent shutdown. A second `SIGTERM`, a repeated close request, or a
supervisor restart must not corrupt state or run cleanup twice.

### Suspension, freeze and process death

These are not the same event:

| Event | Example | What survives | Correct response |
| --- | --- | --- | --- |
| Suspend | Laptop sleep, mobile background | Process memory may survive | Pause timers, release devices, persist critical state |
| Freeze | Browser back/forward cache or background tab | Page memory, no task execution | Stop work, release locks, assume `resume` may never come |
| Process death | Mobile kill, crash, OOM | Durable storage and small saved state | Reconstruct route and draft; reopen databases |
| Terminate | Web page unload, app quit | Durable state only | Flush synchronously only where the platform allows it |

Android `ViewModel` survives configuration changes but not process death. The
Android lifecycle documentation describes state holders and lifecycle-aware
collection; it does not promise process survival. Save a small route and draft
identifier, not a large object graph. iOS has a scene-based lifecycle; each
scene can enter the background independently, and the app process can be
terminated without a reliable last-second callback. A Windows App SDK desktop
app has no UWP-style automatic suspended state, so the app controls persistence
and must save periodically; a crash restarts from scratch. A web page can be
frozen with timers stopped, then resumed, or discarded and reloaded. Treat
`pagehide` and `freeze` as chances to release resources, not as guarantees that
a network request will complete.

### Update and migration

An update is a lifecycle transition with two versions alive at once. The safe
sequence depends on the shape:

| Shape | Safe sequence |
| --- | --- |
| Desktop/mobile binary | Download, verify, stage, apply on quit or next launch, keep previous version |
| Web/static assets | Hashed assets first, compatible server, then switch HTML; old assets remain reachable |
| Service | Expand schema, deploy compatible code, backfill, switch reads, contract later |
| Local database | Back up, migrate in a transaction where supported, record schema version, refuse to run on an unknown newer version |
| Plugin/extension | Version the host interface, reject incompatible plugins before loading, keep a built-in fallback |

The old and new versions must agree on the data contract during the overlap. A
rollback path that requires an unavailable previous binary, a dropped column or a
manual repair is not a rollback. Record the schema version and app version
together so recovery can choose the correct path.

### Single instance and handoff

A user double-clicking an icon should not create two independent editors writing
the same file. Acquire an instance lock early, before opening writable storage.
On a second launch, forward the activation (file, URL, command line), focus the
existing window and exit the second process. The operating system may deliver
activation through a different route: Android intents, Apple scenes and URLs,
Windows rich activation, or an Electron `second-instance` event. Keep the
handoff payload validated and bounded; never accept a path or URL that the
first instance would not accept directly.

## Working knowledge

### Startup and readiness contract

Write the contract before the code:

```text
startup_budget: 8s to first usable frame; 30s hard fail for services
required_before_ready:
  - config schema validated
  - database reachable and schema version supported
  - instance lock held
  - required secret references resolved
optional_after_ready:
  - telemetry export
  - update check
  - thumbnail/index workers
```

Then make the contract observable:

```bash
# Service: readiness must flip only after startup completes.
curl -fsS http://127.0.0.1:8080/health/ready
systemctl is-active example.service
systemctl show example.service -p NRestarts --value
```

For a service unit, use `Type=notify` only when the process really sends
`READY=1`; otherwise use `Type=simple` with a readiness probe. `Restart=on-failure`
does not repair a failed dependency, and `TimeoutStopSec` must be longer than
the app's drain window but short enough to bound a stuck shutdown.

```ini
[Unit]
Description=Example API
After=network-online.target

[Service]
Type=notify
ExecStart=/usr/local/bin/example-api
Restart=on-failure
TimeoutStopSec=20
KillSignal=SIGTERM

[Install]
WantedBy=multi-user.target
```

### Durable checkpoints

Persist only what is expensive to reconstruct. A useful checkpoint contains:

- schema version and app version;
- the current route or document id;
- unsaved form text or a journal path;
- a sync cursor, not the full server response;
- the id of an in-flight job and its last acknowledged step;
- a timestamp that is meaningful as a logical clock, not a promise of ordering.

Do not put large images, whole result sets or secrets in saved instance state.
Do not write a durable checkpoint on every keystroke; batch changes and flush on
blur, save, background entry and shutdown. A checkpoint that is written after a
crash is not a checkpoint.

### Single-instance example

The Electron API exposes a process-level lock, and a second launch can forward
its command line to the first process:

```javascript
const gotLock = app.requestSingleInstanceLock();
if (!gotLock) {
  app.quit();
} else {
  app.on("second-instance", (_event, argv) => {
    const request = parseActivation(argv);
    if (request) focusOrOpen(request);
  });
}
```

The logic is not Electron-specific: acquire before creating writable windows,
validate the forwarded request, and make the second process exit cleanly. The
same rule applies to a D-Bus name, a named mutex, or a platform single-instance
mechanism.

### Crash recovery

A crash is normal input to the recovery design. On the next start:

1. Detect an unclean previous exit (journal marker, stale lock with an owner
   record, or incomplete temp file).
2. Move incomplete temporary files aside; never silently overwrite the last
   good file.
3. Replay idempotent operations from the journal or queue.
4. Reconcile the local database with the server before accepting writes.
5. Report a recoverable warning if user action is needed; do not crash again on
   the same record.

If the app cannot prove a write is durable, show the uncertainty. A silent
"Saved" after a failed fsync is worse than a clear retry.

## Platform notes

| Platform | Lifecycle driver | Critical difference |
| --- | --- | --- |
| Linux desktop | Session, systemd user service, signals | Window close, logout and service stop are different events |
| Windows desktop | App SDK activation, power state, process exit | Desktop apps are not automatically suspended, but the device can sleep |
| macOS | App launch, scenes, application termination | Closing the last window may not quit the process |
| Android | Activity/Compose lifecycle, process priority, OS kill | Configuration change is not process death; `ViewModel` is not durable |
| iOS | App and scene lifecycle, background suspension | No reliable callback before termination; state restoration is required |
| Web | Page lifecycle, visibility, bfcache, discard | `beforeunload` is unreliable; frozen pages cannot run timers |
| Containers | Entry process, supervisor, stop signal | PID 1 must forward signals and reap children |

## Testing and debugging

A lifecycle test must force the transition, not simulate only the happy path:

| Test | How to force it | Expected evidence |
| --- | --- | --- |
| Cold start | Clear caches, stop service, relaunch | Ready only after migrations and required dependencies |
| Slow dependency | Delay database or secret store | Startup fails or stays unready; no partial traffic |
| Kill during write | `kill -9` or forced process death | Last good state survives; journal replays once |
| Suspend/resume | Sleep device or background app | Timers pause, devices release, resume does not duplicate work |
| Update N→N+1 | Install staged build over previous | Schema migrates, old version refuses unknown newer schema |
| Rollback | Reinstall previous build with current data | Previous build starts read-only or restores a compatible backup |
| Second launch | Start the same app twice | One process owns state; second forwards activation and exits |
| Shutdown deadline | Send `SIGTERM` while jobs run | Drain completes within budget or is reported, not silently lost |

Useful checks:

```bash
# Linux service
systemctl stop example.service
systemctl show example.service -p ExecMainStatus --value
journalctl -u example.service -n 50 --no-pager

# Android process death (developer device)
adb shell am kill com.example.app
adb shell am force-stop com.example.app

# Web lifecycle in Chromium DevTools
# Application -> Background services -> Back/forward cache; then navigate away and back.
```

For mobile, enable developer options that destroy activities or terminate the
app in the background. For desktop, kill the process rather than using the
window close button. For services, send the same signal the supervisor sends,
not an interactive Ctrl+C in a terminal with a different process group.

## Security

- Do not treat a lifecycle callback as an authorisation event. Re-check the
  session and tenant before restoring a screen or replaying a queued mutation.
- Encrypt local state that contains personal data; a crash dump and a backup are
  copies of the same data.
- Do not log configuration values, tokens, file contents or activation payloads.
- Validate every externally supplied activation: file paths, URLs, command-line
  arguments and notification actions.
- Keep update metadata signed and verified before applying an update. A rollback
  path is part of the security boundary.
- Release locks and file handles on suspend or shutdown. A stale lock can block
  the next launch or prevent another process from recovering.

## Performance

Lifecycle work is often on the critical path:

- Keep the first usable frame independent of network calls that are not needed
  to render it. Load secondary data after the shell is interactive.
- Do not block the UI thread on disk or secret-store access. Move it to a worker
  and show a state that cannot accept conflicting input.
- Bound startup concurrency. Opening every database, cache and network client at
  once can saturate the disk or connection pool.
- Measure cold start, warm start, resume, shutdown and update separately. A
  regression in one is hidden by an average.
- Cap shutdown drain time and background job concurrency; a process that waits
  forever for a stuck job is not graceful.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Health check passes, requests fail | Readiness only checks the listener | Include storage, schema and required dependencies |
| Startup loop after a dependency outage | Liveness probe restarts on dependency failure | Separate liveness from readiness; back off |
| Two windows edit one file | No instance lock or per-document ownership | Acquire a lock; forward activation; one writer per document |
| Draft disappears after OS kill | State kept only in memory | Persist a small checkpoint on meaningful changes |
| "Saved" but file missing | Dirty flag cleared before durable write | Write temp, fsync, rename, then acknowledge |
| Shutdown hangs | Drain waits for an unbounded job | Deadline, cancel, checkpoint and report |
| Update starts then rolls back into corrupt data | Destructive migration before compatibility | Expand/contract; keep old schema readable |
| Session resumes into another tenant | Restored state trusted without re-auth | Revalidate session and tenant on resume |
| Crash loop on one bad record | Recovery replays non-idempotent work | Mark and isolate the poison record; require manual repair |

## Verification

For each lifecycle claim, record what was actually forced and observed:

- Startup: cold start with a deliberately unavailable dependency; readiness must
  remain false and the error must name the dependency.
- Shutdown: send the supervisor's stop signal during a known job; the job must
  finish or be checkpointed within the deadline.
- Process death: kill the process during a write; restart; verify one replay and
  no duplicate side effect.
- Update: install N+1 over N, then attempt rollback to N; verify the schema
  version and user data.
- Suspension: background the app, change system time or network, resume; verify
  no duplicate timer work and no stale write.
- Single instance: launch twice with different activation payloads; verify one
  owner and deterministic focus.

A passing unit test does not prove a lifecycle transition. The evidence must
come from the process, supervisor, device or browser lifecycle, and the page must
say which platform was not tested.

## Sources

- Android Developers, *Lifecycle in Jetpack Compose*: <https://developer.android.com/topic/libraries/architecture/lifecycle>
- Apple Developer, *Managing your app's life cycle*: <https://developer.apple.com/documentation/uikit/managing-your-app-s-life-cycle>
- Microsoft Learn, *App lifecycle for Windows App SDK desktop apps*: <https://learn.microsoft.com/en-us/windows/apps/develop/launch/app-lifecycle>
- Chrome for Developers, *Page Lifecycle API*: <https://developer.chrome.com/docs/web-platform/page-lifecycle-api>
- Electron, *app*: <https://www.electronjs.org/docs/latest/api/app>
- systemd, *systemd.service*: <https://www.freedesktop.org/software/systemd/man/latest/systemd.service.html>

## Related

- `references/application-types/desktop/advanced-desktop.md` — window, settings,
  background-work and shutdown mechanics for desktop toolkits.
- `references/application-types/mobile/advanced-mobile.md` — Android and iOS
  process death, background execution and state restoration.
- `references/application-types/web/advanced-web.md` — request lifecycle,
  hydration, caching and deployment boundaries.
- `references/engineering/deployment/packaging-and-updates.md` — installers,
  update feeds, signing, staged rollout and rollback.
