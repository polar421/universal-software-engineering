---
title: "Software modernisation: change the implementation, preserve the behaviour"
topic: "engineering/architecture/advanced-modernization"
scope: "How to upgrade frameworks, migrate languages and replace UI or data layers in existing applications without losing behaviour, with parity evidence and rollback"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://martinfowler.com/bliki/StranglerFigApplication.html
  - https://refactoring.com/catalog/
  - https://doc.qt.io/qt-6/portingguide.html
  - https://docs.gtk.org/gtk4/migrating-3to4.html
  - https://learn.microsoft.com/dotnet/core/porting/
  - https://www.typescriptlang.org/docs/handbook/migrating-from-javascript.html
related:
  - references/engineering/architecture/advanced-architecture.md
  - references/engineering/deployment/advanced-build-release.md
  - references/languages/families/enterprise-maintenance.md
  - references/engineering/method/repository-analysis.md
---

# Software modernisation

Modernisation is not a rewrite with a nicer stack. It is a controlled change of
implementation inside a system whose observable behaviour must stay the same
until the owner decides otherwise. The hard part is proving that the old
behaviour survived and keeping a way back when it did not.

This page covers the decision to modernise, the seams that make it possible, the
parity evidence that makes it safe, and the migrations that repeatedly go wrong:
Qt and GTK upgrades, framework version jumps, C++/Python to Rust, JavaScript to
TypeScript, .NET Framework to modern .NET, database and API changes, and
Windows-to-Linux porting.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The preservation contract](#the-preservation-contract)
- [Decide: retain, remediate, replace or rewrite](#decide-retain-remediate-replace-or-rewrite)
- [Find the seams](#find-the-seams)
- [Characterisation tests and the parity harness](#characterisation-tests-and-the-parity-harness)
- [Safe refactoring mechanics](#safe-refactoring-mechanics)
- [Framework upgrades](#framework-upgrades)
- [Language migrations](#language-migrations)
- [UI framework replacement](#ui-framework-replacement)
- [Database and data migration](#database-and-data-migration)
- [API and backward compatibility](#api-and-backward-compatibility)
- [Configuration migration](#configuration-migration)
- [Performance and security modernisation](#performance-and-security-modernisation)
- [Coverage improvement](#coverage-improvement)
- [Windows-to-Linux porting](#windows-to-linux-porting)
- [Strangler-fig sequence and milestones](#strangler-fig-sequence-and-milestones)
- [Worked example: a legacy desktop application](#worked-example-a-legacy-desktop-application)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- A framework is unsupported, a runtime is end-of-life, or a dependency has an
  unpatched security advisory.
- A language migration is proposed for performance or safety and someone must
  decide whether it is worth it.
- A UI toolkit replacement is on the table (Qt 5 to Qt 6, GTK 3 to GTK 4, WPF to
  WinUI or Avalonia).
- An application must move from Windows to Linux, or a schema, API or config
  format must change without breaking existing clients.

Read `references/engineering/method/repository-analysis.md` first if the codebase is
unfamiliar, `references/engineering/architecture/advanced-architecture.md` when the target structure is
undecided, and `references/engineering/deployment/advanced-build-release.md` for the pipeline that will
ship both implementations during the transition.

## The preservation contract

Write the behaviour contract before touching code. It is a short document:

| Contract item | Example | Evidence |
| --- | --- | --- |
| Inputs that must keep working | Existing project files, CLI flags, config keys, API v1 clients | Recorded fixtures and captured requests |
| Outputs that must not change | File formats, exit codes, calculations, layout tolerances | Golden files, approval tests, screenshot thresholds |
| Side effects that must keep working | File locations, registry keys, autostart entries, notifications | Integration checks on a disposable profile |
| Performance envelope | Startup under 2 s; 50k-row import under 10 s on the reference machine | Baseline measurement, same workload |
| Compatibility window | Two minor releases of dual support; one year of security fixes | Release policy |
| Explicitly allowed changes | New visual theme, changed default window size | Written exceptions |

Two rules follow. **No behaviour change without the owner's decision:** a refactor
that fixes a bug is a behaviour change; record and test it instead of hiding it
inside a migration commit. **Parity is measured:** "it looks the same" is not
evidence; a golden output, differential test or shadow run is.

## Decide: retain, remediate, replace or rewrite

| Option | Choose when | Cost / risk | Do not choose when |
| --- | --- | --- | --- |
| Retain | Stack is supported, defect is local, exposure manageable | Lowest; may accumulate debt | Runtime unsupported or vulnerability unpatched |
| Remediate in place | Architecture sound; specific modules, dependencies or UI layers are the problem | Medium; incremental, reversible | The framework itself is the constraint |
| Replace a layer | One boundary is wrong: UI toolkit, ORM, transport, auth, packaging | Medium-high; needs a seam and dual running | No seam, or the layer owns untested business rules |
| Rewrite | System is small, behaviour well specified, old code cannot be safely changed | Highest; long freeze, parity risk | Large, undocumented, business-critical with no characterisation tests |

A rewrite is a product decision, not an engineering shortcut. Keep the old system
runnable until the new one passes parity on real workloads; a big-bang cutover
without rollback is not a plan.

### Migrations that are usually not worth doing

- Rewriting a working CRUD service in a new language with no measured problem.
- Replacing a supported, accessible desktop toolkit for visual fashion.
- Moving a small internal tool to microservices.
- Changing language, architecture, UI and data model at the same time.
- Migrating a database engine without a proven limit in the current one.
- Rewriting generated or vendored code instead of regenerating it.

## Find the seams

A seam lets behaviour change without editing the caller. Modernisation without
seams becomes a rewrite.

| Seam | Mechanism | Use for |
| --- | --- | --- |
| Port/adapter | Interface at the domain boundary; old and new adapters | Storage, transport, notifications, platform services |
| Branch by abstraction | Interface routes both implementations; switch by flag | Replacing a library or algorithm incrementally |
| Facade | Narrow entry point in front of legacy code | Containing a subsystem before extraction |
| Process boundary | Run the old component as a subprocess or service | Whole-component language migration |
| Event boundary | Publish domain events from the legacy core | New consumers without editing the core |
| Data boundary | Repository or migration view in front of storage | Schema and engine changes |
| Build boundary | Separate target/module with its own tests | Compiler, toolkit or runtime migration |

The caller talks only to the port; the old and new adapters sit behind it and are selected by flag, configuration or build target. If the only way to exercise a seam is through the whole application, it is not a
seam yet.

## Characterisation tests and the parity harness

Characterisation tests pin what the system does now, including behaviour that
looks wrong. They are the safety net, not an endorsement.

Build the harness in four layers: **golden outputs** from recorded inputs
(normalised, exact where the format is stable); **differential tests** that run
old and new on the same input in one test and compare; **shadow runs** that send
replayed traffic to the new implementation without using its result and never
write to the primary datastore; and **approval tests** for rendered UI or exported
documents, with structural or perceptual tolerances.

Normalise timestamps, absolute paths, hostnames, UUIDs, locale formatting,
unordered collections, floating-point noise and generated identifiers before
comparing. A test that fails on every run because of a timestamp teaches the team
to ignore it.

```python
def test_parity_import(legacy, modern, fixture):
    old = normalise(legacy.import_rows(fixture))
    new = normalise(modern.import_rows(fixture))
    assert old == new, first_difference(old, new)
```

| Output | Comparison | Tolerance |
| --- | --- | --- |
| JSON/CSV with stable order | Exact after normalisation | None |
| Money/decimal | Exact or fixed decimals | Document the rounding rule |
| Floating-point simulation | Relative/absolute epsilon | State the epsilon and why |
| Rendered UI | Tree + screenshot diff | Pixel threshold for anti-aliasing only |
| Performance | Percentile on same workload | Regression budget, not one run |

The harness must run in CI before the migration starts. A parity suite written
after the new implementation tends to encode the new behaviour, not the old one.

## Safe refactoring mechanics

Refactoring changes structure without changing behaviour; keep that distinction
visible in history and review.

- One mechanical change per commit: rename, extract, move, introduce interface.
  Never mix a rename with a bug fix.
- Use tooling: IDE rename/move, `cargo fix`, `clang-tidy`, Roslyn analyzers,
  codemods, `gofmt`, Prettier. Review generated diffs; do not hand-edit mass
  changes.
- Run the narrowest covering test after each step and the full suite before merge.
- Keep the old path until the new path is proven, then delete it in a separate,
  clearly labelled change.
- Do not reformat a file while changing its logic.
- Record debt found on the way, but do not fix it unless the migration needs it.

For legacy code without tests, characterise the exact entry points the migration
touches. Full coverage is unnecessary; contract coverage is not.

## Framework upgrades

Upgrades fail on version skew, removed APIs and changed defaults, not on the
headline feature list. Treat one as small shippable steps:

1. Read the official upgrade guide for every major version in between; list
   removed APIs, changed defaults and new requirements.
2. Pin the toolchain and dependencies, and upgrade test/build infrastructure
   before the application so failures are about the app.
3. Upgrade dependencies in dependency order, using the ecosystem's audit tool to
   find incompatible pairs; run vendor codemods and review every change.
4. Keep a compatibility shim only for the duration of the migration; a permanent
   shim is a second API to maintain.
5. Ship a canary or beta channel first and keep the previous release installable.

**Deprecation windows.** Track the version that deprecates an API, the version
that removes it, and the vendor's end of support. Schedule against removal, not
the announcement. A CI deprecation warning is cheap; a removed API in a security
update is an emergency.

**Version skew.** Desktop and server systems often run mixed versions. Define and
test the compatibility matrix, not only the newest pair. For file formats, read
old and write new; keep downgrade only if the product requires it.

## Language migrations

Migrate because of a measured constraint — memory safety in a parser or codec,
latency in a hot loop, deployment size, or a platform the old runtime cannot
reach — not because of preference.

### C++ to Rust

**Preconditions.** A C ABI or narrow C++ interface, documented ownership, tests
through the public API, and a build that links both languages.

**Sequencing.** Start with a leaf component with no C++ object ownership across
the boundary: parser, codec, validator, algorithm. Export a C ABI from Rust
(`#[no_mangle] extern "C"`, `repr(C)`, explicit init/free) or use `cxx`. Keep the
C++ caller behind its existing interface and move one component per release.

**Parity.** Run both on the same corpus and compare outputs and error codes. Fuzz
malformed input; Rust must not unwind across FFI.

**Rollback.** A build flag selecting the C++ implementation, kept at least one
release after Rust becomes default.

**Usual blocker.** Ownership at the boundary. C++ callers pass pointers with
implicit lifetimes; Rust needs an explicit owner. Teams that skip this end up with
`Box::leak`, double frees or a global arena.

### Python to Rust for hot paths

**Preconditions.** A profile proving the hot path, a stable Python API, and a
representative test corpus.

**Sequencing.** Extract the function behind the Python interface; implement it in
Rust with PyO3 or a C ABI loaded by `ctypes`; keep a pure-Python fallback. Ship an
optional wheel first, then make it the default when the wheel matrix is green.

**Parity.** Compare results, exception types, edge cases (empty input, Unicode,
NaN, overflow) and memory behaviour. Measure boundary cost: a fast Rust function
called once per row can lose to the Python loop it replaced. Batch the interface.

**Rollback.** An environment variable or extra selecting the pure-Python path,
tested until the extension has shipped a full release cycle.

**Usual blocker.** Packaging. An extension must be built for every Python version,
ABI and OS in support. Without wheels, the migration creates an installation
problem worse than the performance problem it solved.

### JavaScript to TypeScript

**Preconditions.** A build that can emit or strip types, a test suite, and one
agreed TypeScript version.

**Sequencing.** Enable `allowJs`/`checkJs`, rename in dependency order, type module
boundaries before internals. Use `// @ts-expect-error` only with a linked issue.
Enable strictness flags one at a time and fix errors before adding the next.

**Parity.** Types are erased; runtime behaviour must not change. Run the same
tests before and after, and watch class-field semantics, enum emit, decorators and
module interop.

**Rollback.** Per-file and reversible; keep the build consuming both `.js` and
`.ts` until conversion completes.

**Usual blocker.** `any` at the boundaries. Typing internals while payloads stay
`any` produces the illusion of safety. Type the boundary first.

### Legacy .NET to modern .NET

**Preconditions.** Inventory of projects, target frameworks, NuGet dependencies,
Windows-only APIs and libraries without modern equivalents; tests or a plan for
them.

**Sequencing.** Use the .NET Upgrade Assistant or try-convert for project mechanics,
then fix API changes. Libraries before applications; Windows-specific code behind
interfaces; configuration moved to the modern system. For ASP.NET, hosting and
middleware before controllers. For desktop, decide early whether WPF/WinForms
stays or moves to WinUI/Avalonia.

**Parity.** Golden API responses, database integration tests and UI smoke tests.
Watch `System.Text.Json` versus `Newtonsoft.Json` defaults, culture handling,
`DateTime` kind and exception behaviour.

**Rollback.** Side-by-side deployment; keep the old runtime installable until the
new build passes the compatibility matrix.

**Usual blocker.** Binary dependencies. A .NET Framework-only assembly needs a
shim, a replacement or an out-of-process boundary. Find these before estimating.

## UI framework replacement

A UI replacement is a behaviour migration disguised as a visual one: lifecycle,
focus, keyboard navigation, DPI, theming, dialogs, tray and accessibility change.

### Qt 5 to Qt 6

| Area | Change to plan for |
| --- | --- |
| Build | CMake is primary; Qt 6 requires C++17. |
| Text/containers | `QString`/`QByteArray` changes; `QRegExp` gives way to `QRegularExpression`. |
| Widgets | `QDesktopWidget` is replaced by `QScreen`/`QGuiApplication`; some desktop-widget APIs moved. |
| High DPI | Scaling is always enabled; remove old `AA_EnableHighDpiScaling` assumptions and test fractional scaling. |
| Modules | Multimedia, positioning and graphics modules were reorganised; check each module's Qt 6 status. |
| Deployment | Plugin sets and `windeployqt` behaviour changed; verify on a clean machine. |

Sequence: build against Qt 6 in a branch, fix modules one by one, run the UI tests,
then compare screenshots at 100%, 125% and 200% scaling. Keep Qt 5 builds until
packaging and platform integration are verified. Usual blocker: a commercial or
third-party Qt 5-only module with no Qt 6 build.

### GTK 3 to GTK 4

| Area | Change to plan for |
| --- | --- |
| Application | `GtkApplication` is the entry point; window lifetime follows the application. |
| Widgets | `GtkWidget` is no longer a window; use `GtkWindow`/`GtkApplicationWindow`; size-request and event APIs changed. |
| Menus | `GMenuModel`/`GAction` replace `GtkMenu`; contextual menus use `GtkPopoverMenu`. |
| Dialogs | `GtkFileDialog` (4.10+) and portals replace `GtkFileChooserNative` patterns. |
| Drawing/input | Snapshot drawing APIs replace draw handlers; `GtkEventController` replaces event signals. |
| Theming/packaging | GTK 3 theme engines are gone; the target runtime's GTK 4 version constrains features. |

Sequence: shell (`GtkApplication`, actions, menus), then windows, then custom
widgets and drawing, then dialogs and integration. Run under a headless compositor
in CI and capture window trees, not only screenshots. Usual blocker: a custom
widget depending on GTK 3 internals rather than public API.

### WPF to WinUI 3 or Avalonia

WPF and WinForms remain supported on modern .NET for Windows; replacing them is a
product decision. WinUI 3 is Windows-native with Windows App SDK; Avalonia is
cross-platform XAML with a different control set and renderer.

Plan for XAML namespaces and controls, binding differences (`{Binding}` versus
`{x:Bind}`), dispatcher/threading, multi-window support, pickers, tray, packaging
(MSIX for WinUI; framework-dependent or self-contained for Avalonia) and
accessibility. Move view models and domain logic first; keep the old UI runnable
until the new shell passes parity on core workflows.

## Database and data migration

Schema changes are the least reversible part of most modernisations. Use
expand/contract and never combine a schema change with a code migration.

1. **Expand.** Add nullable columns, tables and indexes (concurrently where the
   engine supports it). Deploy code writing both shapes.
2. **Backfill.** Batch by key range, throttle, make idempotent, record progress,
   verify counts and checksums.
3. **Dual read.** Compare old and new reads in shadow mode and log differences.
4. **Switch reads.** Move reads behind a flag; keep dual writes until stable.
5. **Contract.** Remove old columns and dual writes only after the compatibility
   window and a verified backup.

Every migration needs a forward path and a tested restore; some engines cannot roll
back DDL transactionally. Backfills must be resumable and must not hold a long
transaction that blocks writes. Changes of meaning (currency, timezone, units)
need a versioned conversion and audit trail, not a silent `UPDATE`. Test on a
production-shaped copy and keep the old application able to read the expanded
schema during rollout.

## API and backward compatibility

An API is a contract with clients you cannot deploy. Change it additively:

| Change | Compatibility | Action |
| --- | --- | --- |
| Add an optional field | Compatible | Document the default; clients ignore unknown fields |
| Add a required field | Breaking | New version or negotiated capability |
| Rename a field | Breaking | Add new, dual-write, deprecate old, remove after window |
| Change a type | Breaking unless widened | Version the endpoint |
| Change an error code | Breaking for branching clients | Keep the code, add a detail field |
| Remove an endpoint | Breaking | Deprecation header, usage telemetry, then removal |

Use consumer-driven contract tests where clients are known; a published schema and
generated clients where they are not. Log client versions per endpoint so
deprecation rests on evidence.

## Configuration migration

Configuration is data with a schema, even in a text file.

- Version it (`schema_version`) from the first release that changes it.
- Migrate on read atomically: convert in memory, write a temp file, fsync, rename.
  Never leave a half-written config.
- Preserve unknown keys and user formatting; silently dropping them is data loss.
- Keep secrets in the OS keyring, not the migrated file.
- Test upgrade from every supported old version, not only the previous one.

## Performance and security modernisation

Measure the old and new implementations on the same workload, machine and
percentile. A stack that wins a microbenchmark but starts slower or ships larger
has not improved the product.

Security modernisation is a sequence of independent changes: dependencies, then
crypto/TLS, then authentication and authorization, then sandboxing and signing.
Each needs its own verification and rollback. Never combine a TLS change with a UI
migration; when something breaks you will not know which change caused it.

## Coverage improvement

Raise coverage where the migration touches code, not across the repository
average: identify the boundary modules, characterise their public interfaces, add
integration tests for paths that cross the boundary, and use mutation testing on
critical modules to prove the tests assert behaviour. A module with 95% coverage
and no assertions is less protected than one with 60% coverage of its contract.

## Windows-to-Linux porting

Porting is not recompiling; the platform assumptions are the work.

| Area | Windows assumption | Linux reality |
| --- | --- | --- |
| Paths | Backslashes, drive letters, case-insensitive | `/`, case-sensitive, no drives; use XDG directories |
| Config/state | Registry, `%APPDATA%`, `%LOCALAPPDATA%` | `$XDG_CONFIG_HOME`, `$XDG_DATA_HOME`, `$XDG_STATE_HOME`, `$XDG_CACHE_HOME` |
| Services | Service Control Manager | systemd system or user units; no session 0 equivalent |
| IPC | Named pipes, COM, `WM_COPYDATA` | Unix sockets, D-Bus, shared memory |
| Shell | Registry associations, jump lists | `.desktop`, MIME XML, AppStream, portals |
| Packaging | MSI/MSIX/EXE | deb/RPM/Arch, Flatpak/AppImage/Snap, tarball |
| Fonts/DPI | Segoe UI, per-monitor DPI | Fontconfig, HiDPI/fractional scaling, theme fonts |
| Privilege | UAC elevation | polkit; never run the GUI as root |

Sequence: isolate platform services behind interfaces, port core and tests first,
then UI toolkit integration, then packaging and desktop integration. Test on the
oldest supported distribution and a clean user account. Usual blocker: a
Windows-only library or driver with no Linux equivalent; find it before estimating.

## Strangler-fig sequence and milestones

| Milestone | Deliverable | Exit criterion |
| --- | --- | --- |
| M0 Contract | Behaviour contract, compatibility matrix, rollback owner | Owner signs off on what must not change |
| M1 Harness | Characterisation tests, golden outputs, CI job | Harness fails when legacy behaviour is deliberately changed |
| M2 Seam | Port/adapter or facade in front of the legacy component | Both implementations selectable |
| M3 First slice | One leaf component migrated end to end | Differential tests green; canary release |
| M4 Expansion | Components migrated in dependency order | Every slice independently revertible |
| M5 Default switch | New path default for most users | Error rate and performance within budget |
| M6 Cleanup | Legacy path removed, docs and build updated | Rollback window closed by decision, not accident |

Keep the facade until M6. A facade that leaks implementation types is a rename,
not a seam.

## Worked example: a legacy desktop application

A Qt 5 Widgets application stores projects in a custom binary format, uses
`QDesktopWidget` for multi-monitor placement, and ships as an EXE.

1. **Contract.** Existing files must open; exports unchanged; placement may improve
   but must not regress to one screen; startup budget 2 s.
2. **Harness.** Golden project files, export snapshots, and a UI smoke test that
   opens a project and asserts the window tree under offscreen or Xvfb.
3. **Seam.** A `ProjectStore` interface around the binary format, with a JSON
   implementation for new files; old files convert in memory through the legacy
   reader.
4. **Qt 6 first, UI second.** Port build and modules, replace `QDesktopWidget` with
   `QScreen`, compare DPI screenshots, then replace deprecated widgets.
5. **Data and release.** Write versioned JSON, keep reading binary for two releases,
   provide an export command, ship a beta channel and keep the Qt 5 build for one
   release.
6. **Cleanup.** Remove the binary writer and Qt 5 build after the window; keep the
   reader until telemetry shows no old files.

The migration is reversible at every step: build flag, old-format reader, beta
channel.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Parity passes, users report differences | Harness uses synthetic inputs only | Add recorded real inputs and shadow runs |
| Migration never finishes | Architecture, UI and data in one scope | Cut to one boundary; sequence the rest |
| New UI is "done" but unusable | Focus, keyboard, DPI, accessibility untested | Add interaction and accessibility tests before cutover |
| Rollback fails | Old path deleted early or schema incompatible | Keep old build and expand/contract until M6 |
| Performance regresses | No baseline; per-item boundary calls | Measure old vs new; batch the boundary |
| Upgrade breaks unrelated features | Transitive major version or changed default | Upgrade in dependency order; read changelogs; pin |
| Data corrupts in migration | Lossy conversion or timezone assumption | Versioned conversion, audit trail, checksums |
| Change cannot be reviewed | Mass reformat mixed with logic | Separate mechanical commits; review codemod diffs |

## Verification

- The parity harness fails when legacy behaviour is intentionally changed.
- Both implementations run in CI for the whole transition.
- A clean install of the previous version can be restored after the new version
  has written data, or the incompatibility is documented and accepted.
- Screenshot or window-tree comparisons pass at 100%, 125% and 200% scaling.
- The pipeline produces both old and new artifacts until cleanup.
- Performance is compared on the same machine, workload and percentile.
- Security changes have their own tests and rollback, separate from the migration.

## Sources

- Martin Fowler, Strangler Fig Application: https://martinfowler.com/bliki/StranglerFigApplication.html
- Refactoring catalog: https://refactoring.com/catalog/
- Qt 6 porting guide: https://doc.qt.io/qt-6/portingguide.html
- GTK 3 to 4 migration guide: https://docs.gtk.org/gtk4/migrating-3to4.html
- .NET porting documentation: https://learn.microsoft.com/dotnet/core/porting/
- TypeScript migration guide: https://www.typescriptlang.org/docs/handbook/migrating-from-javascript.html
- PostgreSQL explicit locking: https://www.postgresql.org/docs/current/explicit-locking.html

## Related

- `references/engineering/architecture/advanced-architecture.md` — choosing the target structure and seams.
- `references/engineering/deployment/advanced-build-release.md` — dual artifacts, flags and release gates.
- `references/languages/families/enterprise-maintenance.md` — the platforms being modernised.
- `references/engineering/method/repository-analysis.md` — reading the system before changing it.
