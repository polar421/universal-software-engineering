---
title: "Version ledger: what was verified, when, and how"
topic: "research/version-ledger"
scope: "Dated record of version-specific facts checked for this corpus, with re-check commands"
status: verified
last_verified: 2026-12-05
confidence: high
sources:
  - https://doc.rust-lang.org/stable/releases.html
  - https://tauri.app/release/core
  - https://dotnet.microsoft.com/en-us/platform/support/policy/dotnet-core
  - https://doc.qt.io/qt-6/qt-releases.html
  - https://nodejs.org/en/about/previous-releases
  - https://www.python.org/downloads/
  - https://go.dev/doc/devel/release
related:
  - research/research-queue.md
  - research/source-policy.md
---

# Version ledger

This is the only page in the corpus that pins version numbers. Every row was
read from an official page on **2026-12-04**. None of the toolchains were
installed or executed on the build host for this corpus, so the grade is
**documented**, not **observed**. A row without a verified source is marked in
the "unverified" table instead of being guessed.

## Verified on 2026-12-04

| Component | Verified value | Source | Notes |
| --- | --- | --- | --- |
| Rust stable | 1.100.1, released 2026-11-27 | `doc.rust-lang.org/stable/releases.html`; Rust blog | 1.100.0 released 2026-11-12; patch fixes an `Iterator` inference regression |
| Rust edition | 2024, stable since 1.85.0 (2025-02-20) | Rust release notes; edition guide | Tauri 2.12 moved its crates to edition 2024 |
| Tauri | 2.13.0, released 2026-11-28 | `tauri.app/release/core` | 2.12.7 released 2026-11-18 |
| .NET LTS | .NET 10, released 2025-11-11; latest patch 10.0.15 (2026-11-10); support ends 2028-11-14 | `dotnet.microsoft.com/.../support/policy/dotnet-core` | Even-numbered majors are LTS, odd-numbered majors are STS |
| .NET STS | .NET 11, 11.0.0 released 2026-11-10; support ends 2028-11-14 | same support policy | Current STS at the verification date |
| Qt | 6.12 LTS, released 2026-09-30; 6.12.1 on 2026-11-23; support to 2031-09-30 | `doc.qt.io/qt-6/qt-releases.html`; Qt blog | Qt 6.8 LTS commercial support to 2029-10-08; open-source users do not receive LTS benefits |
| Node.js | 26.14.0 LTS "Lithium", released 2026-11-30; EOL 2029-04-30 | `nodejs.org/en/about/previous-releases` | Node 24.23.0 is maintenance LTS; Node 20 is EOL |
| Python | 3.15.2, released 2026-10-25 | `python.org/downloads/` | 3.14.10 also released 2026-10-25; 3.10 reached EOL in October 2026 |
| Go | 1.27.0, released 2026-08-19; 1.27.1 on 2026-09-01 | `go.dev/doc/devel/release` | Go supports each major until two newer majors exist |

## Reported by secondary sources, not used for pinned claims

| Component | Reported value | Why it is not pinned |
| --- | --- | --- |
| React | 19.3.1 (reported 2026-10-14) | Only a secondary release tracker was read; verify on `react.dev`/npm before relying on a specific patch |
| Next.js | 16.5.0 (reported 2026-12-02) | Secondary source; framework docs are the authority |
| Godot | not checked | Engine version affects GDScript/C# APIs; verify before writing code |
| GTK / libadwaita | not checked | API availability is version-gated; verify with `pkg-config --modversion gtk4` |
| Flutter / Dart | not checked | Channel and plugin support vary by release |
| JDK / Kotlin | not checked | LTS lines and language features must be checked against the project toolchain |
| Windows SDK / WinUI | not checked | Windows App SDK and OS support matrices change |
| Electron | not checked | Chromium/Node versions bundled by each major differ |

When a page needs one of these, it describes the mechanism and tells the reader
to check the resolved version. That is deliberate: a wrong pinned version is
worse than no pin.

## Re-verified 2026-12-05 during executable evaluation

The executable suite (see `research/verification-ledger.md`) built and ran real
projects on CachyOS. This section records what the machine reported. It is a
snapshot of the test host, not a claim that these are the newest releases.

| Component | Observed value | How observed |
| --- | --- | --- |
| Rust host toolchain | 1.100.0 (distro package), edition 2024 | `rustc --version`; all Rust cases built |
| Rust stable release | 1.100.1 exists | `channel-rust-1.100.1.toml` returned HTTP 200 |
| Go patch level | 1.27.4, released 2026-11-10 | `go.dev/doc/devel/release`; downloaded and used by the Go case |
| Go releases since the 12-04 entry | 1.27.2 (2026-10-08), 1.27.3 (2026-10-19), 1.27.4 (2026-11-10) | release history page |
| GTK | 4.24.2 | `pkg-config --modversion gtk4`; GTK4 C and Rust windows ran |
| libadwaita | 1.10.0 | `pkg-config --modversion libadwaita-1` |
| gtk4-rs | 0.11.5, declares Rust 1.92 | resolved by Cargo; compiled and ran |
| Qt | 6.12.1 | `qmake6 -query QT_VERSION` |
| .NET SDK | 10.0.114 | `dotnet --list-sdks`; app and xUnit tests built |
| JDK | 21.0.13.1 | `javac -version`; jar built and ran |
| Node.js | 24.21.0 | `node --version`; TypeScript and web cases ran |
| TypeScript | 7.0.2 | resolved from npm; strict build and `node:test` passed |
| Python | 3.14.10 | `python3 --version`; package installed and pytest passed |
| Nim | 2.4.2 | `nim --version`; CLI compiled, unit-tested and ran |
| Lua | 5.5.1 | `lua -v`; CLI script and `luac -p` ran |
| Bash | 5.3.20 | `bash --version`; CLI, config/completion tests ran |
| SQLite | 3.54.1 | `sqlite3 --version`; WAL and query-plan checks passed |
| GCC / G++ | 16.2.1 | C and C++ cases built with sanitizers and CMake |
| Clang | 23.1.5 | available; not used by a case |
| CMake / Ninja | 4.5.1 / 1.13.2 | C++ configure and build |
| Flatpak | 1.18.6 | runtime listing; no builder or SDK installed |
| Wine | 11.23 | console and GUI Win32 binaries executed |
| MinGW-w64 GCC | 16.2.0 | Windows binaries cross-compiled |
| SDL2 | 2.32.74 | game loop and dummy-driver rendering |
| WebKitGTK | 2.54.3 | present; Tauri was not built |
| Flathub GNOME runtimes | 49, 50, 51 available | `flatpak remote-ls`; the page's `'49'` pin is valid but not newest |

Correct the Go row above when a newer patch is released; the 12-04 table is
kept as written to preserve the history of what was checked that day.

## Observed on the build host (Phase 4 labs, 2026-12-05)

Unlike the documented rows above, these versions were printed by the tools that
actually built and ran the labs. `labs/results.json` records the full probe set
and the host.

| Tool | Observed | Command |
| --- | --- | --- |
| Rust / Cargo | 1.100.0 (edition 2024) | `rustc --version`, `cargo --version` |
| GCC / G++ | 16.2.1 | `gcc --version` |
| Clang | 23.1.5 | `clang --version` |
| CMake / Ninja | 4.5.1 / 1.13.2 | `cmake --version`, `ninja --version` |
| .NET SDK | 10.0.114 | `dotnet --version` |
| JDK | 21.0.13.1 | `java -version` |
| Node | 24.21.0 | `node --version` |
| Python | 3.14.10 | `python3 --version` |
| Qt | 6.12.1 | `qmake6 -query QT_VERSION` |
| GTK / libadwaita | 4.24.2 / 1.10.0 | `pkg-config --modversion gtk4 libadwaita-1` |
| SDL2 | 2.32.74 | `sdl2-config --version` |
| FFmpeg / GStreamer | n9.1 / 1.28.9 | `ffmpeg -version`, `gst-launch-1.0 --version` |
| EGL | 1.5 | `pkg-config --modversion egl` |
| MinGW / Wine | GCC 16.2.0 / 11.23 | `x86_64-w64-mingw32-gcc --version`, `wine --version` |
| Weston | 15.0.1 | `weston --version` |
| Go (evaluation copy) | 1.27.4 | `/tmp/use-eval-go/bin/go version` |

The Go binary was not on `PATH`; the Phase 3 Go evaluation used the copy above.
Android SDK, Gradle, Xcode, MSVC, a browser automation driver and a PostgreSQL
server were absent. Those absences are recorded per lab, not inferred.

## Re-check commands

```bash
rustc --version && cargo --version && rustup show
cargo tauri --version
dotnet --info
qmake6 -v 2>/dev/null || qtpaths6 --qt-version
node -v && npm -v
python3 -VV
go version
```

For framework versions, read the project's lockfile or run the package manager's
`list`/`show` command; do not infer from the docs site's "latest".

## Review schedule

| Trigger | Action |
| --- | --- |
| Rust major/minor release | Re-check edition guidance and MSRV statements in `languages/rust*.md` |
| Qt LTS or minor release | Re-check `linux/desktop-frameworks.md` and packaging assumptions |
| .NET November release | Re-check `languages/csharp-dotnet.md`, support windows |
| Node LTS transition | Re-check `web/*` and `languages/javascript-typescript.md` |
| Python October release | Re-check `languages/python.md` and packaging guidance |
| Go February/August release | Re-check `languages/go.md` |
| Any page marked `needs-review` | Fix or record the blocker |
| Quarterly | Re-verify every row above; update dates only for pages re-read |

## How to add a row

1. Open the official release notes or support policy.
2. Record the exact version, date and URL.
3. State whether it was observed (`--version`) or documented only.
4. Add a review trigger.
5. Do not add a row for a version you only saw in a blog or search snippet.
