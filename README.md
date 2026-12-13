# Universal Software Engineering

A modular engineering corpus for Freebuff: languages, operating systems,
desktop and cross-platform application development, web, mobile, games, data,
APIs, repository analysis, legacy modernization, testing, debugging,
performance, observability, security, packaging and release work.

The skill is designed to be loaded progressively. `SKILL.md` is the only file
that must always be in context; everything else is read on demand.

## Why it exists

Most programming help fails in the same places: it assumes the wrong platform,
invents a version-specific flag, rewrites a project into the assistant's
favourite framework, or reports a build as if it were a working feature. This
corpus is built around the opposite habits — inspect first, choose from
constraints, change narrowly, verify at the level where the defect lives, and
report what was actually run.

It is also deliberately broad. A Freebuff session may be asked to fix a Qt
signal-slot bug on KDE Plasma, cross-compile a Rust service for Windows, package
a Python tool as a Flatpak, debug a .NET service on Windows, or choose between
Flutter and Kotlin Multiplatform. Each of those needs different material, and a
single general prompt cannot carry it.

## Install

The folder is a standard skill: a directory containing `SKILL.md` with YAML
frontmatter (`name`, `description`), plus supporting files.

Freebuff Desktop reads project skills from `.agents/skills`; the CLI and SDK
use the same layout. Each skill is one directory with a `SKILL.md`.

```bash
./scripts/install-skill.sh /path/to/your/project
```

- **Project-local (recommended)**: installs to
  `.agents/skills/universal-software-engineering/`. The whole corpus is
  available and nothing is truncated.
- **User-wide**: copy the directory to
  `~/.agents/skills/universal-software-engineering/`. Freebuff Desktop and the
  CLI also read `.claude/skills/` and `~/.claude/skills/`.
- **Account skill**: Settings → Skills → upload `SKILL.md`. The full corpus
  does not fit the account limits (100 files, 2.5 MB); `QUICKSTART.md` gives the
  exact numbers and explains why the project install is the supported path.
- **Compatible agent tooling**: the frontmatter follows the Agent Skills
  convention: `name` and `description`, with extras under `metadata`.

No build step is required. The Markdown is the product.

The installer copies the references, indexes, templates and research pages. It
does not copy `labs/`, `evaluations/` or `reports/`. Paths to those directories
in the corpus are worked examples from this source repository, not files in an
installed skill.

`QUICKSTART.md` has the first request, the work loop, the context budget and
how to resume after an execution limit. `reports/skill-readiness-report.md`
states what is tested and what is not.

## Validate

```bash
node scripts/build-index.mjs   # regenerate INDEX.md and manifest.yaml from frontmatter
node scripts/build-inventory.mjs   # recompute the knowledge inventory and totals
node scripts/check-inventory.mjs   # reconcile JSON, report, README and DASHBOARD
node scripts/validate.mjs      # structure, links, frontmatter, placeholders, coverage
python3 scripts/validate_frontmatter.py   # independent schema check (PyYAML)
```

`validate.mjs` has no dependencies. The Python check mirrors the official
Skill Creator rules for `SKILL.md` (kebab-case name, description under 1024
characters, only allowed top-level keys).

## Evidence and evaluation

The corpus is not only described; parts of it are executed. `evaluations/harness/`
contains 25 evaluation projects: 20 fully verified, 5 partial. The Android
manifest and browser-extension cases are static policy checks, not compiled or
installed applications. The project set includes Rust CLI and GTK4
GUI, C under sanitizers, C++23/CMake, Python packaging, a CPython C extension,
.NET (C#, F# and VB), Java 21, Go with the race detector and a Windows
cross-build, Nim, Bash, Lua, strict TypeScript 7, a live web app, SQLite, GTK4
desktop integration, Arch and Debian packages, Win32 under Wine, a Slint
cross-platform GUI, an Axum API, a C/Rust plugin ABI and an SDL2 game loop. The Android manifest and Manifest V3 extension policy checks are static fixtures,
not runnable projects.

Phase 4 adds a separate advanced layer rather than rewriting Phase 3:
`references/advanced/` contains 25 production-depth pages (runtime internals,
ABI, concurrency, data, graphics, security, performance and release), and
`labs/` contains 19 application projects driven by a `lab.json` contract
(17 built or executed here, 2 source-complete static analyses). The last
recorded run has 12 verified and 7 partial labs with 74
passing steps; every partial names the platform it could not execute (Android,
Chromium, real Windows, a GPU presentation path). The Phase 4 suite in
`evaluations/phase-4/suite.md` has 37 tasks, and
`reports/phase-4-capability-matrix.md` records L1-L4 coverage per language and
engineering area. Advanced material is knowledge; only the labs are execution
evidence.

Phase 5 adds the repository-engineering layer: `references/engineering/` has 13
procedural pages for reconnaissance, change workflow, legacy modernization,
technical debt, dependencies, API evolution, schema migration, service
architecture, concurrency/memory, performance, observability, testing and
CI/CD; three new templates (migration plan, dependency audit, incident review)
support them. Twelve further labs exercise those workflows: repository
archaeology, multi-module bisection/tracing, legacy parity and framework
cutover, mutation testing, expand/contract migration, durable jobs, API
evolution, dependency audit, memory/performance diagnosis, deadlock diagnosis,
local CI/release and observability. At the Phase 5 freeze the full lab suite had
31 labs: 22 verified, 9 partial, 104 passing steps. Phase 5 distinguishes seven
evidence dimensions per lab — documented, static validated, compiled, unit
tested, integration tested, runtime tested and independently audited — in
`reports/phase-5-capability-matrix.md`; `evaluations/phase-5/suite.md` has 31
tasks with no gaps. The Phase 4 19-lab report remains frozen and unchanged.

Phase 6 adds the production-engineering layer: `references/production/` has 11
pages plus an index covering CI/CD providers, reproducible artifacts and
provenance, deployment strategies, OpenTelemetry/Prometheus/Grafana/Loki/Jaeger,
SLI/SLO alerting and incident response, application and supply-chain security,
distributed messaging, PostgreSQL operations, enterprise maintenance and
cross-platform delivery. Five further labs exercise real local services; a sixth,
`maintenance-program`, runs a deterministic programme fixture without an external
service. The five real-service labs are: a PostgreSQL 17 server with
backup/restore and migration recovery; NATS JetStream with gRPC and
duplicate/retry/restart handling; a Go build published to a local registry and
deployed blue/green through Nginx with canary, health rejection, rollback and
signed provenance; a live telemetry stack that triggers and diagnoses an
incident; and a deliberately vulnerable app with authorization and supply-chain
tests. The sixth lab runs a five-stage maintenance programme fixture. The merged suite is
37 labs at the Phase 6 freeze: **23 verified, 14 partial, 121 passing steps**. Phase 6 separates
**real service tested** from configuration and **cross-platform tested** from
cross-compilation in `reports/phase-6-capability-matrix.md`;
`evaluations/phase-6/suite.md` scores 30 tasks with no gaps. Cross-platform
remains an explicit zero: Windows and macOS binaries were cross-compiled but
never run, and no platform support is claimed beyond Linux x86-64. The
[Phase 6 final report](reports/phase-6-final-report.md) records the exact lab
results, audit dispositions, remaining gaps and Phase 7 recommendations.

Phase 7 adds the Linux-first cross-platform layer: `references/linux-first/`
has 12 pages plus an index covering distribution testing, systemd/Wayland/X11,
KDE/GNOME integration, filesystems and sandboxes, ABI and packaging, GPU
hardware, networking/IPC, debugging/profiling, Windows compatibility and
cross-builds, and macOS architecture/signing/CI. Three labs add real evidence:
`linux-platform-contract` runs native filesystem, Unix-socket, D-Bus, systemd,
Wayland/XWayland, bubblewrap, GDB/perf, NVIDIA DRM/Vulkan inventory and four
distro userspaces;
`linux-native-packaging` builds and extracts DEB, RPM and Arch payloads and
validates AppImage/Flatpak recipes; `cross-platform-compat` runs Linux
natively, cross-builds PE32+ and two Mach-O slices, runs the PE under Wine and
inspects macOS statically. The full suite is **40 labs: 24 verified, 16 partial,
144 passing steps**. Phase 7 defines 13 evidence dimensions; **hosted-tested is
0**, native Windows/macOS execution is 0, and no package was installed or
signed. Thirty evaluation tasks have 15/15 documented support, 8 verified and 7
partial executed tasks, no gaps, and a mean score of 3.53. See the
[Phase 7 final report](reports/phase-7-final-report.md).

Phase 8 adds the Linux production layer: `references/linux-production/` has nine
content pages plus an index covering package lifecycle and signing, distribution and ABI
compatibility, desktop portals and tray integration, GPU detection through frame
presentation, Docker/Podman/Nginx deployment, PostgreSQL/Redis/NATS recovery,
performance profiling, Linux-first CI/CD, and release operations. Seven new labs
build real AppImage, Flatpak, DEB, RPM and Arch artifacts; run a GTK4 desktop app;
render headlessly and present through a real compositor; deploy a canary with TLS,
health gates and rollback; profile a benchmark under GDB and sanitizers; recover
PostgreSQL, Redis and NATS; and execute a local CI pipeline with a rejected gate.
The full suite is **47 labs: 24 verified, 23 partial, 179 passing steps**. Phase 8
uses the same thirteen evidence dimensions, scores 45 tasks (24 documented, 21
executed) with no gaps, and keeps all seven labs partial because each names a real
unexecuted surface. Hosted runners, booted target distributions, AMD/Intel GPUs,
RabbitMQ/Kafka and front-buffer readback remain explicit zeroes in the
[Phase 8 capability matrix](reports/phase-8-capability-matrix.md).

Phase 9 adds the infrastructure layer: `references/linux-infrastructure/` has
nine content pages plus an index covering booted-VM testing, GPU vendor portability,
container runtime parity, four message brokers, executed CI provenance, the
PKI/TLS lifecycle, secure updates, the fifteen-dimension evidence model and
technical debt. Seven labs boot Debian, Ubuntu, Fedora and Arch under QEMU/KVM;
render on NVIDIA and Mesa llvmpipe while classifying AMD/Intel fixtures; compare
Docker with Podman; run RabbitMQ, Kafka, Redis Streams and NATS JetStream; run a
real GitHub Actions workflow under act with signed provenance; exercise a local
CA, mTLS and CRL; and prove packaging-debt parity against frozen Phase 8 lines.
The full suite is **54 labs: 25 verified, 29 partial, 233 passing steps**. Phase 9
scores 46 tasks (18 documented, 28 executed) against 15 dimensions with no gaps.
Hosted runners, AMD/Intel hardware, software Vulkan, frame presentation and
multi-node brokers remain explicit zeroes in the
[Phase 9 capability matrix](reports/phase-9-capability-matrix.md).

Phase 10 adds the production-scale layer: `references/scale/` has eight content
pages plus an index covering PostgreSQL replication and failover, broker
clusters, network reliability, observability and incident response, reliability
engineering, GPU presentation and readback, hosted CI provenance, and the
eighteen-dimension evidence model. Six labs run three PostgreSQL nodes with a
synchronous-quorum gate, PITR and a measured failover; Kafka, RabbitMQ, NATS and
Redis clusters through leader loss and partitions; eleven-container network
faults including a real link disconnect, toxiproxy latency and negotiated
HTTP/2 and HTTP/3; a real NVIDIA Vulkan render with a deterministic digest and
96 weston headless frame callbacks; a real GitHub-hosted `ubuntu-24.04` run
whose downloaded artifact matches two local builds byte for byte; and a
fourteen-container incident with a payment outage, a PostgreSQL primary kill, a
backup restore, a canary rollback, a 60-second soak and a generated RCA. The
full suite is **60 labs: 25 verified, 35 partial, 254 passing steps**. Phase 10
scores 40 tasks (16 documented, 24 executed) against 18 dimensions with no gaps;
every Phase 10 lab stays partial because every one names a real surface it did
not execute. Multi-machine clusters, AMD/Intel GPUs, physical scanout, signed
provenance and non-Ubuntu hosted runners remain explicit zeroes in the
[Phase 10 capability matrix](reports/phase-10-capability-matrix.md).

Phase 13 adds real-world repository and application engineering: ten tasks in
nine pinned repositories across seven language ecosystems, four complete
applications, six debugging scenarios and eight performance dimensions. The
suite grows to 82 labs and 346 passing steps; Phase 13 scores 72 tasks (46
executed, 26 documented) with three audits. Two limits are explicit: no
clean-context agent and no Android runtime. See the
[Phase 13 capability matrix](reports/phase-13-capability-matrix.md).

Phase 14 adds advanced AI engineering: a real local llama.cpp chat and BGE
embedding runtime, eight executed labs, two stdio MCP servers, a complete hybrid
RAG system, a bounded checkpointed agent, a three-worker coordinator, security
probes and an integrated research concierge. The suite is now **90 labs: 25
verified, 65 partial, 354 passing steps**. Phase 14 has **71 named checks, 83
tasks (71 executed, 12 documented)** and three audits. The 0.5B CPU model and
the six-query authored retrieval set are reported as limits, not production
claims. See the [Phase 14 capability matrix](reports/phase-14-capability-matrix.md)
and [final report](reports/phase-14-final-report.md).

Phase 15 adds advanced security, privacy and software-quality engineering: eight
verified labs, real vulnerable fixtures with demonstrated fixes, a five-language
security kernel, a real libFuzzer sanitizer target, three audits and an integrated
secure operations console. The suite is now **98 labs: 33 verified, 65 partial,
362 passing steps**. Phase 15 has **81 named checks, 338 assertions, 113 tasks
(81 executed, 32 documented)** and three audits; all seven high findings were
fixed. Every claim is local and synthetic: no external penetration test,
production certification, independent signature trust or clean-context execution
is claimed. See the [Phase 15 capability matrix](reports/phase-15-capability-matrix.md)
and [final report](reports/phase-15-final-report.md).

Phase 16 adds project-lifecycle engineering: requirements and planning, local Git
and issue management, durable autonomous execution with real `SIGKILL` recovery,
two local CI/CD pipelines, a complete signed release lifecycle, Linux blue/green
and canary deployment with migration restore, observability with a demonstrated
failure, and dependency maintenance with evidence-gated claims. The suite is now
**106 labs: 41 verified, 65 partial, 370 passing steps**. Phase 16 has **84 named
checks, 366 assertions, 114 tasks (84 executed, 30 documented)**, three audits
(one high finding fixed) and an integrated `project-operations-center` with 44
HTTP/API checks. Hosted CI, production deployment, native Windows/macOS/Android
and independently trusted signing are explicitly unavailable. See the
[Phase 16 capability matrix](reports/phase-16-capability-matrix.md) and
[final report](reports/phase-16-final-report.md).

Phase 18 tests Allplus instead of expanding it. An independent `opencode`
2.4.2 agent ran all six clean-context packs inside `bubblewrap`; **3 passed, 3
failed, 0 were simulated**, and every failure is preserved. A ten-check
adversarial isolation suite covers hidden verifiers, reference solutions, forged
evidence and task-PIN tampering. The integrated `allplus-engineering-center`
passed **20/20 real-browser UI checks** and **25/25 live HTTP security checks**,
with six application defects fixed and regression-tested. The release candidate
is byte-identical across two local builds (historical Phase 18 SHA-256
`0cd9d108d59a85f4e58462356c3b1cda513471d3cafe7b152ed6da9175b2194c`), has a
CycloneDX SBOM and local provenance, and installs/removes cleanly, but has no
trusted publisher signature or hosted CI. A pinned `rust-lang/log` task passed
3/3 hidden checks. The Phase 18 suite has **176 execution-backed checks and 20
documented checks**; the lab suite remains **114 labs: 49 verified, 65 partial,
378 passing steps**. **Allplus certification is conditional.** See the
[Phase 18 capability matrix](reports/phase-18-capability-matrix.md),
[independent-agent results](reports/phase-18-independent-agent-results.md),
[isolation results](reports/phase-18-isolation-results.md) and
[final report](reports/phase-18-final-report.md).

Phase 19 freezes that record and remediates its benchmark defects. The three
failed tasks were revised and rerun in fresh sandboxes: **3/3 revisions passed**
(11/11, 17/17 and 27/27), while the original six-task rerun still reproduces
the original **3 passed / 3 failed** outcomes. An independent
`opencode/deepseek-v4.1-flash-free` run also passed all three revisions. The
application suite is **21/21**, the release harness **14/14**, reliability is
five short cycles with no failure and three identical package builds at
SHA-256
`79273231613137de0913faa78604b9d7c033b97d89b3b091c674171e7e4e7212`.
The 20/20 browser accessibility, 12/12 browser flow and 25/25 HTTP security
checks were rerun against the updated application. Allplus gains completion
preflight, CWE-backed security validation, serialized SQLite access and
value-based audit redaction. External human review, a publisher signature,
hosted CI and native/production execution remain unavailable. Certification
stays **conditional**. See the
[Phase 19 final report](reports/phase-19-final-report.md) and
[capability matrix](reports/phase-19-capability-matrix.md).

Phase 20 moves Allplus into operational use. Security review is now mandatory in
the existing completion path: a missing or malformed report returns 422, while
valid findings or a no-findings rationale are recorded. A failed task execution
is retained as `failed-attempt` evidence and can be retried instead of raising
HTTP 500. The application suite is **42/42**, the release harness **14/14**, and
the Phase 20 suite has **85 checks**. A pinned `pallets/itsdangerous` pilot
passed 6/6 tasks, 14/14 hidden checks and a separate review; the coding-agent
context was unavailable (HTTP 429), so no independent-agent claim is made. The
final package hash is
`de5addd10368414fde2fd05155aa79f1027c6a68c7c60e1d2c0b0ef3218fc0ec`.
Reliability ran 10 suite cycles, 10 verifier cycles, 5 lifecycles and 40/40
concurrent creates. Final Chromium evidence is **15/15** executable flows and
**20/20** accessibility checks. External human review, hosted CI, a publisher
signature, production deployment, native Windows/macOS/Android and screen-reader
testing remain unavailable or not executed. Certification stays **conditional**.
See the [Phase 20 final report](reports/phase-20-final-report.md).

```bash
node scripts/run-evals.mjs          # build, test and run every Phase 3 case
node scripts/check-routing.mjs      # do multi-reference tasks route to real pages?
node scripts/check-links.mjs        # external source audit
node scripts/build-dashboard.mjs    # regenerate DASHBOARD.md
node scripts/run-labs.mjs           # build, test and run every executable lab (Phase 4-17)
node scripts/build-phase4.mjs       # regenerate the frozen Phase 4 matrix/reports
node scripts/check-phase4.mjs       # fail on stale Phase 4 coverage or lab evidence
node scripts/build-phase5.mjs       # derive Phase 5 results, matrix and reports
node scripts/check-phase5.mjs       # fail on stale evidence, tasks, routes or audits
node scripts/build-phase6.mjs       # derive Phase 6 production results, matrix and reports
node scripts/build-phase15.mjs      # derive Phase 15 security results, matrix and reports
node scripts/check-phase6.mjs       # fail on stale real-service, platform, task or audit claims
node scripts/build-phase7.mjs       # derive Linux-first results, matrix and reports
node scripts/check-phase7.mjs       # fail on stale native, cross-build, hosted or packaging claims
node scripts/build-phase9.mjs       # derive infrastructure results, matrix and reports
node scripts/check-phase9.mjs       # fail on stale VM, GPU, broker, CI, PKI or audit claims
node scripts/build-phase8.mjs       # derive Linux production results, matrix and reports
node scripts/check-phase8.mjs       # fail on stale packaging, GPU, deployment, recovery or CI claims
node scripts/build-phase10.mjs      # derive production-scale results, matrix and reports
node scripts/check-phase10.mjs      # fail on stale scale evidence, contracts, tasks or audits
node scripts/build-phase13.mjs      # derive repository, application, debugging and performance evidence
node scripts/check-phase13.mjs      # fail on missing pins, apps, runtime evidence or audit claims
node scripts/build-phase14.mjs      # derive local inference, agent, MCP, RAG, multi-agent and security evidence
node scripts/check-phase14.mjs      # fail on missing local inference, labs, tasks, audits or capability separation
node scripts/build-phase16.mjs      # derive Phase 16 lifecycle results, matrix and reports
node scripts/check-phase16.mjs      # fail on missing lifecycle evidence, audits, app checks or preserved history
node scripts/build-phase17.mjs      # derive Phase 17 integration, benchmark, evidence, matrix and report set
node scripts/check-phase17.mjs      # fail on missing tasks, labs, audits, app tests, package or clean-context honesty
node scripts/build-phase18.mjs      # derive the Phase 18 task ledger and capability matrix
node scripts/check-phase18.mjs      # fail on missing agent, isolation, audit, browser, release or report evidence
node scripts/check-phase19.mjs      # fail on missing remediation, comparison, regression, reliability or report evidence
```

Results are graded `verified`, `partial`, `blocked` or `researched`; a partial
case names the component that was not executed. `DASHBOARD.md` is the current
snapshot, and `research/verification-ledger.md` records the host, the evidence
and the documentation corrections that came out of it.

<!-- BEGIN KNOWLEDGE INVENTORY (generated) -->
## Knowledge inventory

Generated by `node scripts/build-inventory.mjs` from the final language,
framework, application-type, tool and operating-system indexes plus the latest
evaluation results. Full report:
[reports/phase-3-knowledge-inventory.md](reports/phase-3-knowledge-inventory.md).

| Measure | Actual total |
| --- | ---: |
| Language catalog entries | 212 |
| Canonical catalog languages | 202 |
| Canonical documented language/format entries (catalog + index union) | 246 |
| Canonical language subtotal (six types) | 227 |
| Specialized GPU/shader + component formats | 19 |
| Languages with a dedicated primary reference (D) | 11 |
| Dedicated language reference files | 26 |
| Frameworks | 103 |
| Libraries | 43 |
| Frameworks + libraries | 146 |
| Application categories | 28 |
| Programming languages with practical examples | 14 |
| Practical project examples | 23 |
| Static policy fixtures | 2 |
| Verified examples | 20 |
| Development tools | 94 |
| Compilers and interpreters | 155 language toolchain rows; 8 compiler/linker tool-index entries |
| Selected named compiler/interpreter implementations | 42 |
| Operating systems and platforms | 40 |
| Build systems | 26 |
| Packaging and distribution systems | 17 |

The 227 non-shader/non-component languages plus the
19 GPU/component languages account for all
246. The 155 compiler rows are language-toolchain entries, not a
unique compiler-binary census; the 42 named implementations
are a selected supplement, not a total.

The detailed report explains the difference between a catalog entry, a
canonical language, a dedicated reference and an executed example. Partial
evaluation cases are not counted as verified.
<!-- END KNOWLEDGE INVENTORY -->

## Organisation

| Directory | Contents |
| --- | --- |
| `references/method/` | How to work: workflow, repository analysis, architecture choice, evidence |
| `references/operating-systems/` | Linux and distributions, Linux desktop, Windows, macOS/BSD/ChromeOS, WSL/containers, embedded/cloud |
| `references/linux/` | GUI frameworks, desktop integration, packaging |
| `references/windows/` | Application frameworks, packaging and distribution |
| `references/cross-platform/` | Sharing code safely, build matrices, platform testing |
| `references/languages/` | Per-language, family, interoperability and frontier references plus the catalog |
| `references/ecosystems/` | JVM and .NET platform references: runtime, languages, frameworks and deployment |
| `references/application-types/` | Application catalog, CLI, browser extensions/plugins, media and system apps |
| `references/web/`, `mobile/`, `games/` | Application domains, including component languages and the engine catalog |
| `references/backend/`, `data/`, `ai/` | Services, storage, data and ML |
| `references/quality/` | Testing, debugging, performance, security |
| `references/tooling/` | Build systems, compilers and linkers, editors |
| `references/delivery/` | CI/CD, packaging and updates, documentation |
| `references/design/` | UI/UX, accessibility and internationalisation |
| `indexes/` | Named-technology lookup tables |
| `templates/` | Output formats for plans, reviews, reports and audits |
| `research/` | Authoring rules, source policy, version ledger, research queue, verification ledger |
| `evaluations/` | Routing rubric plus executable harness, results and logs |
| `DASHBOARD.md` | Generated quality snapshot: coverage, evidence, gaps, link health |
| `reports/` | Generated Phase 3 knowledge inventory (Markdown and machine-readable JSON) |

The suggested structure in the original brief used one directory per language
(`references/rust/`, `references/c/`, ...). This corpus groups languages by
family instead. With more than sixty pages, flat per-language directories make
discovery worse, not better: a reader looking for "a language for this job"
needs the comparison tables, while a reader looking for Rust needs the three
Rust pages together. `SKILL.md`, `INDEX.md` and `indexes/languages.md` provide
the per-language routes either way.

## Page contract

Every reference page carries frontmatter:

```yaml
---
title: "Human-readable title"
topic: "languages/rust"
scope: "What question this page answers"
status: researched        # verified | researched | needs-review | draft
last_verified: 2026-12-04
confidence: high          # high | medium | low
sources:
  - https://doc.rust-lang.org/book/
related:
  - references/languages/rust-async-and-ffi.md
---
```

- `verified` — structure, links and any executable example were checked in this
  build.
- `researched` — written against the linked documentation and stable documented
  behaviour; examples were not executed end to end on every target, and not
  every source was re-read during this build.
- `needs-review` — version-sensitive, contested or known-incomplete; confirm
  before relying on it.
- `draft` — skeleton with named gaps.

Pages are written to be read in isolation: each states when to use it, the
mechanism, concrete commands and configuration, platform differences, failure
modes, how to verify behaviour, and where to read further.

## Design principles

1. **Routing over recall.** `SKILL.md` spends its space on "which page for this
   task", because the expensive mistake is reading the wrong twenty pages.
2. **Mechanism over trivia.** Pages explain why a thing behaves as it does, so
   the reader can handle the case the page did not enumerate.
3. **Commands that exist.** Examples name real tools, flags and files. Where a
   command is distribution-specific, the page says which distributions.
4. **Honest coverage.** The catalog marks summary entries as summaries. No page
   claims to be complete, and the version ledger records only what was checked.
5. **No duplication by link.** Shared material lives in one page; others point
   at it. Repetition across forty pages is how corpora rot.

## Coverage at a glance

- **Operating systems**: Linux (Arch, CachyOS, EndeavourOS, Manjaro, Debian,
  Ubuntu, Mint, Fedora, openSUSE, NixOS, Alpine, Gentoo), Windows 10/11/Server,
  macOS, iOS, Android, ChromeOS, BSD, WSL, containers, embedded, cloud.
- **Languages**: dedicated pages for Rust, C, C++, C#, Java, Kotlin, Scala,
  Swift, Objective-C, Go, Python, JavaScript/TypeScript, PHP, Ruby, HTML/CSS,
  WebAssembly, SQL and query languages, Bash/Fish/Zsh/PowerShell/Lua/Perl,
  Haskell/OCaml/functional family, Zig/D/Odin/Nim/V/Crystal/Ada/Fortran,
  R/Julia/MATLAB, Verilog/VHDL, Solidity/Vyper/Move/Cairo, plus a catalog of
  212 language catalog rows and 246 documented language/format entries after
  adding the index-only entries and merging context variants. That is 202
  catalog-canonical languages plus 44 index-only entries; after moving Classic
  ASP to component/template, 227 are languages (six types) and 19 are
  GPU/shader or component formats.
- **Frameworks**: GTK4/libadwaita, Qt 6, Kirigami, Iced, egui, Slint, Tauri,
  Electron, Flutter, Avalonia, WinUI 3, WPF, WinForms, .NET MAUI, React, Vue,
  Angular, Svelte, Solid, Next.js, Nuxt, Remix, Astro, Express, Fastify,
  NestJS, Django, Flask, FastAPI, Laravel, Symfony, Rails, Phoenix, Actix Web,
  Axum, Rocket, Godot, Unity, Unreal, Bevy, SDL, raylib.
- **Delivery**: AppImage, Flatpak, Snap, deb, RPM, PKGBUILD/AUR, Nix, MSI, MSIX,
  MSIX bundles, Store, winget, Chocolatey, Scoop, Inno Setup, NSIS, WiX,
  codesigning, update channels, CI matrices.

## Maintenance

`INDEX.md` and `manifest.yaml` are generated; do not hand-edit them. Add or edit
a reference, then run `node scripts/build-index.mjs && node scripts/validate.mjs`.
Record meaningful corpus changes in `CHANGELOG.md`, and add a dated entry to
`research/version-ledger.md` whenever a version-specific claim is verified.

## Licence and scope

Written for use with Freebuff. Quoted or referenced third-party documentation
remains under its own licence. The security material is defensive guidance for
systems you are authorised to build and test.

## Remote edition

`remote-edition/SKILL.md` is a one-file edition for Freebuff account skills.
Upload that file in Settings -> Skills. It keeps the full method and fetches
reference pages from this repository at a fixed commit. No reference file is
installed with it, so it needs network access.

The canonical skill is this repository. The remote edition is a filtered copy of
`SKILL.md`; update it when this file changes.
