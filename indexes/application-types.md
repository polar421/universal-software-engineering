---
title: "Application type index: choose the shape before the stack"
topic: "indexes/application-types"
scope: "Lookup from application category to its runtime surface, typical stacks, platform APIs, packaging and the deep corpus reference"
status: verified
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - references/application-types/catalog/application-catalog.md
  - indexes/frameworks.md
---

# Application type index

Use this when the request is “build a desktop app”, “write a CLI”, “make a
browser extension” or “build a media player”. The application category decides
the runtime, lifecycle, permissions, packaging and testing strategy; the language
comes after that.

| Application type | Runtime surface | Typical stacks | Packaging / delivery | Deep reference |
| --- | --- | --- | --- | --- |
| Native Linux desktop | GTK/Qt/X11/Wayland | C/C++/Rust/Python/Vala | deb, RPM, Flatpak, Snap, AppImage | `references/platforms/linux/desktop-frameworks.md` |
| Native Windows desktop | Win32/WinUI/WPF | C++/C#/Rust | MSIX, MSI, EXE, Store, winget | `references/platforms/windows/application-frameworks.md` |
| Cross-platform desktop | Native or webview | Qt, Flutter, Tauri, Electron, Avalonia, Slint | per-OS bundles/installers | `references/platforms/cross-platform/strategy-and-abstraction.md` |
| Android | ART/Android SDK | Kotlin, Java, Flutter, RN, KMP | AAB/APK, Play/other stores | `references/application-types/mobile/android.md` |
| iOS and Apple | UIKit/SwiftUI | Swift, Obj-C, Flutter, RN, MAUI, KMP | IPA, App Store/TestFlight | `references/application-types/mobile/apple.md` |
| Web SPA | Browser DOM/WASM | React/Vue/Angular/Svelte/Solid | static/CDN or Node/edge | `references/application-types/web/frontend.md` |
| Server-rendered web | Browser + server | Next/Nuxt/Rails/Django/Laravel/Phoenix | containers, PaaS, VM | `references/application-types/web/frameworks.md` |
| PWA | Browser + service worker | Web stack | HTTPS + manifest | `references/application-types/web/frontend.md` |
| Static site | Browser | Astro/Hugo/Eleventy | CDN/object storage | `references/application-types/web/frameworks.md` |
| WebAssembly app | Wasm runtime | Rust/C++/AssemblyScript | wasm + JS glue | `references/languages/families/html-css-wasm.md` |
| CLI application | Terminal/process | Rust, Go, Python, C/C++, .NET, Java, Node | binary, wheel, jar, npm, package repo | `references/application-types/cli/cli-applications.md` |
| REST/gRPC API | Network service | Axum/Spring/ASP.NET/FastAPI/Go | container, VM, serverless | `references/application-types/backend-services/apis-and-networking.md` |
| GraphQL service | GraphQL endpoint | GraphQL Yoga/Apollo/Hot Chocolate/Axum | container, VM, edge | `references/application-types/graphql/graphql-services.md` |
| Discord bot, app or plugin | Gateway/HTTP/interactions | discord.js/Python/Rust clients | hosted bot, embedded app | `references/application-types/discord/discord-clients-and-plugins.md` |
| Serverless function | Event runtime | JS/TS, Python, Go, Java, .NET | provider package/container | `references/platforms/embedded-cloud/embedded-and-cloud.md` |
| Distributed system | Multiple services | any service stack | containers/orchestration | `references/application-types/backend-services/distributed-systems.md` |
| Game | Real-time loop + GPU | Godot/Unity/Unreal/Bevy/SDL | per-platform store/build | `references/application-types/games/game-development.md` |
| Game mod | Engine runtime + loader | C++/C#/Lua/GDScript | mod package, workshop, installer | `references/application-types/game-mods/game-mods.md` |
| Game engine/tool | Editor + runtime | C++/C#/Rust | installer/portable | `references/application-types/games/engine-catalog.md` |
| Browser extension | Browser extension APIs | JS/TS + manifest | store package/signing | `references/application-types/plugins/browser-extensions-and-plugins.md` |
| IDE/editor plugin | Host plugin API | TS/Java/Kotlin/Rust | marketplace/extension file | `references/application-types/plugins/browser-extensions-and-plugins.md` |
| Database application | DB + client UI/API | SQL + any host language | migrations + app bundle | `references/application-types/database-applications/database-applications.md` |
| Productivity app | Desktop/mobile/web | native or cross-platform | per-platform store | `references/application-types/catalog/application-catalog.md` |
| Media player/editor | Codecs + audio/video pipeline | C/C++/Rust/Python + GStreamer/FFmpeg | native bundle/Flatpak | `references/application-types/media/media-and-system-applications.md` |
| Image/graphics editor | GPU + image pipeline | C++/Rust + OpenGL/Vulkan/WebGPU | native bundle | `references/application-types/games/graphics-apis.md` |
| File manager | OS filesystem APIs | C/C++/Rust/Python | native package | `references/application-types/media/media-and-system-applications.md` |
| System monitor/utility | OS APIs + privileges | C/C++/Rust/Go | native package | `references/application-types/media/media-and-system-applications.md` |
| Developer tool | CLI/LSP/DAP/editor APIs | Rust/Go/TS/Java/C++ | binary, extension, language server | `references/application-types/developer-tools/developer-tools.md` |
| Automation tool | Scheduler/workflow runtime | Python/Go/TS/Java | service, container, systemd unit | `references/application-types/automation/automation-tools.md` |
| Security tool | OS/network APIs | C/C++/Rust/Go/Python | signed native package | `references/engineering/security/quality-security.md` |
| Emulator/virtualization | CPU/device or hypervisor | C/C++/Rust | native package | `references/application-types/media/media-and-system-applications.md` |
| Communication app | Network + local store | WebSocket/WebRTC/SMTP + native or web UI | hosted service, desktop/mobile client | `references/application-types/communication/communication-applications.md` |
| Synchronization tool | Local filesystem + sync service | Rust/Go/C++/Python + object store | native app, service, CLI | `references/application-types/synchronization/synchronization-tools.md` |
| Real-time web app | Browser + persistent connection | WebSocket/SSE + presence/fan-out service | hosted web app | `references/application-types/web/real-time-web-applications.md` |
| Embedded/IoT | MCU/RTOS/Linux | C/C++/Rust/MicroPython | firmware image/OTA | `references/application-types/embedded/embedded-applications.md` |
| AI-powered application | Model runtime + app | Python/TS/Rust/C++ + ONNX/PyTorch | app + model assets | `references/engineering/ai/ml-and-inference.md` |

## How to use it

1. Pick the row that matches the user-visible product, not the implementation
   language.
2. Read the deep reference for runtime/API/packaging constraints.
3. Use `indexes/frameworks.md` to choose a toolkit and `indexes/languages.md`
   for the language/toolchain.
4. Treat platform support as a test matrix; a framework listing a platform is not
   evidence that the feature works there.
