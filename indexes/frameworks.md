---
title: "Framework and library index: capability, platform, ecosystem and coverage"
topic: "indexes/frameworks"
scope: "Searchable index from framework or library family to supported languages, platforms, application types, build/dependency model, official docs, corpus page and research status"
status: verified
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - indexes/languages.md
  - references/application-types/web/frameworks.md
  - references/platforms/linux/desktop-frameworks.md
---

# Framework and library index

Framework names are not endorsements. Use the comparison pages for trade-offs,
then verify the current version and licence for the target project. `Status`
records whether the corpus has a dedicated or grouped explanation; the date is
the last review.

Legend: **D** dedicated reference · **G** grouped/family coverage · date is the
last corpus check.

## Native desktop and UI

| Framework | Language | Platforms | App type | Build / dependency | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| GTK 4 | C, Rust, Python, Vala | Linux, Windows, macOS | Native desktop | pkg-config, CMake/Meson | [docs](https://docs.gtk.org/gtk4/) | `references/platforms/linux/desktop-frameworks.md` | D 2026-12-05 |
| libadwaita | C, Rust, Python | Linux/GNOME | Adaptive GNOME app | GTK4, Meson | [docs](https://gnome.pages.gitlab.gnome.org/libadwaita/doc/) | `references/platforms/linux/desktop-frameworks.md` | D 2026-12-05 |
| Qt 6 Widgets | C++, Python, Rust bindings | Linux, Windows, macOS | Native desktop | CMake/qmake, LGPL/commercial | [docs](https://doc.qt.io/qt-6/) | `references/frameworks/qt/qt.md` | D 2026-12-13 |
| Qt Quick / QML | QML, C++ | Linux, Windows, macOS, mobile | Declarative desktop/mobile | CMake, Qt runtime | [docs](https://doc.qt.io/qt-6/qmlapplications.html) | `references/frameworks/qt/qt.md` | D 2026-12-13 |
| KDE Frameworks / Kirigami | C++, QML | Linux, Windows | KDE/adaptive app | CMake, KDE Frameworks | [docs](https://develop.kde.org/products/frameworks/) | `references/platforms/linux/desktop-frameworks.md` | D 2026-12-05 |
| wxWidgets | C++, bindings | Linux, Windows, macOS | Native desktop | CMake, system libs | [docs](https://docs.wxwidgets.org/) | `references/platforms/linux/desktop-frameworks.md` | G 2026-12-05 |
| FLTK | C++ | Linux, Windows, macOS | Lightweight desktop | CMake/Make | [docs](https://www.fltk.org/doc-1.3/) | `references/platforms/linux/desktop-frameworks.md` | G 2026-12-05 |
| Iced | Rust | Linux, Windows, macOS, web | Rust-native GUI | Cargo | [docs](https://iced.rs/) | `references/languages/rust/rust-gui.md` | D 2026-12-05 |
| egui | Rust | Linux, Windows, macOS, web | Immediate-mode GUI/tools | Cargo | [docs](https://docs.rs/egui/) | `references/languages/rust/rust-gui.md` | D 2026-12-05 |
| Slint | Rust, C++, JS | Linux, Windows, macOS, embedded | Declarative GUI | Cargo/CMake | [docs](https://slint.dev/docs) | `references/languages/rust/rust-gui.md` | D 2026-12-05 |
| Tauri 2 | Rust + web UI | Linux, Windows, macOS, mobile | Webview desktop app | Cargo + npm; system webview | [docs](https://v2.tauri.app/) | `references/frameworks/tauri/tauri.md` | D 2026-12-13 |
| Dioxus | Rust | desktop, web, mobile | Rust UI/webview | Cargo | [docs](https://dioxuslabs.com/learn/0.7/) | `references/languages/rust/rust-gui.md` | G 2026-12-05 |
| Electron | JS/TS + web UI | Linux, Windows, macOS | Webview desktop app | npm, Chromium runtime | [docs](https://www.electronjs.org/docs/latest/) | `references/frameworks/electron/electron.md` | D 2026-12-13 |
| Flutter | Dart | Linux, Windows, macOS, mobile, web | Cross-platform UI | Flutter SDK/pub | [docs](https://docs.flutter.dev/) | `references/frameworks/flutter/flutter.md` | D 2026-12-13 |
| Avalonia | C#/XAML | Linux, Windows, macOS, mobile | Cross-platform desktop | dotnet/NuGet | [docs](https://docs.avaloniaui.net/) | `references/platforms/windows/application-frameworks.md` | G 2026-12-05 |
| WPF | C#/XAML | Windows | Windows desktop | dotnet/MSBuild | [docs](https://learn.microsoft.com/dotnet/desktop/wpf/) | `references/platforms/windows/application-frameworks.md` | D 2026-12-05 |
| WinForms | C# | Windows | Windows desktop | dotnet/MSBuild | [docs](https://learn.microsoft.com/dotnet/desktop/winforms/) | `references/platforms/windows/application-frameworks.md` | D 2026-12-05 |
| WinUI 3 / Windows App SDK | C#, C++ | Windows | Modern Windows app | NuGet/MSIX | [docs](https://learn.microsoft.com/windows/apps/winui/winui3/) | `references/platforms/windows/application-frameworks.md` | D 2026-12-05 |
| Win32 | C/C++ | Windows | Native Windows app | MSVC/MinGW | [docs](https://learn.microsoft.com/windows/win32/) | `references/platforms/windows/application-frameworks.md` | D 2026-12-05 |
| JavaFX | Java/Kotlin | Linux, Windows, macOS | JVM desktop | Maven/Gradle | [docs](https://openjfx.io/) | `references/libraries/jvm/jvm.md` | G 2026-12-05 |
| Compose Desktop | Kotlin | Linux, Windows, macOS | JVM desktop | Gradle | [docs](https://www.jetbrains.com/compose-multiplatform/) | `references/languages/families/java-kotlin.md` | G 2026-12-05 |
| SwiftUI / AppKit | Swift | Apple platforms | Native Apple app | Xcode/SwiftPM | [docs](https://developer.apple.com/documentation/swiftui) | `references/application-types/mobile/apple.md` | D 2026-12-05 |

## Web frontend and meta-frameworks

| Framework | Language | Platforms | App type | Build / dependency | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| React | JS/TS/JSX | browser, SSR, native | SPA/SSR UI | Vite/Next, npm | [docs](https://react.dev/) | `references/frameworks/react/react.md` | D 2026-12-13 |
| Preact | JS/TS | browser, SSR | Small UI | Vite, npm | [docs](https://preactjs.com/guide/v10/getting-started/) | `references/application-types/web/frameworks.md` | G 2026-12-05 |
| Vue | JS/TS/SFC | browser, SSR | Progressive UI | Vite, npm | [docs](https://vuejs.org/guide/) | `references/frameworks/vue/vue.md` | D 2026-12-13 |
| Angular | TS | browser, SSR | Enterprise SPA | Angular CLI, npm | [docs](https://angular.dev/) | `references/frameworks/angular/angular.md` | D 2026-12-13 |
| Svelte / SvelteKit | JS/TS | browser, SSR | Compiled UI | Vite, npm | [docs](https://svelte.dev/docs) | `references/frameworks/svelte/svelte.md` | D 2026-12-13 |
| Solid | JS/TS | browser, SSR | Fine-grained UI | Vite, npm | [docs](https://docs.solidjs.com/) | `references/application-types/web/frameworks.md` | G 2026-12-05 |
| Next.js | TS/React | Node/edge, static | Full-stack React | npm, bundler | [docs](https://nextjs.org/docs) | `references/frameworks/nextjs/nextjs.md` | D 2026-12-13 |
| Nuxt | TS/Vue | Node/edge, static | Full-stack Vue | npm | [docs](https://nuxt.com/docs) | `references/application-types/web/frameworks.md` | G 2026-12-05 |
| Remix / React Router | TS/React | Node/edge | Data-driven React | npm | [docs](https://reactrouter.com/) | `references/application-types/web/frameworks.md` | G 2026-12-05 |
| Astro | JS/TS/Astro | static/SSR | Content/islands | npm | [docs](https://docs.astro.build/) | `references/application-types/web/frameworks.md` | D 2026-12-05 |
| Qwik | TS | browser/SSR | Resumable app | Vite, npm | [docs](https://qwik.dev/docs/) | `references/application-types/web/frameworks.md` | G 2026-12-05 |
| HTMX | HTML | server-rendered | Hypermedia app | script include | [docs](https://htmx.org/docs/) | `references/application-types/web/frameworks.md` | G 2026-12-05 |
| Lit | JS/TS | browser | Web components | npm | [docs](https://lit.dev/docs/) | `references/application-types/web/frontend.md` | G 2026-12-05 |

## Web backend and services

| Framework | Language | Platforms | App type | Build / dependency | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Express | Node/JS | Linux, Windows, containers | REST/HTTP | npm | [docs](https://expressjs.com/) | `references/application-types/web/backend.md` | G 2026-12-05 |
| Fastify | Node/TS | Linux, Windows, containers | REST/HTTP | npm | [docs](https://fastify.dev/docs/latest/) | `references/application-types/web/backend.md` | G 2026-12-05 |
| NestJS | Node/TS | Linux, Windows, containers | Structured API | npm | [docs](https://docs.nestjs.com/) | `references/frameworks/nestjs/nestjs.md` | D 2026-12-13 |
| Hono | TS | edge, Node, Bun, Deno | Lightweight API | npm | [docs](https://hono.dev/docs/) | `references/application-types/web/backend.md` | G 2026-12-05 |
| Django | Python | Linux, Windows, containers | Full-stack web | pip/uv | [docs](https://docs.djangoproject.com/) | `references/frameworks/django/django.md` | D 2026-12-13 |
| Flask | Python | Linux, Windows, containers | Small web/API | pip/uv | [docs](https://flask.palletsprojects.com/) | `references/application-types/web/backend.md` | G 2026-12-05 |
| FastAPI | Python | Linux, Windows, containers | Typed API | pip/uv | [docs](https://fastapi.tiangolo.com/) | `references/frameworks/fastapi/fastapi.md` | D 2026-12-13 |
| Laravel | PHP | Linux, Windows, containers | Full-stack web | Composer | [docs](https://laravel.com/docs) | `references/frameworks/laravel/laravel.md` | D 2026-12-13 |
| Symfony | PHP | Linux, Windows, containers | Component/full-stack | Composer | [docs](https://symfony.com/doc/current/) | `references/application-types/web/backend.md` | G 2026-12-05 |
| Rails | Ruby | Linux, Windows, containers | Full-stack web | Bundler | [docs](https://guides.rubyonrails.org/) | `references/application-types/web/backend.md` | D 2026-12-05 |
| Phoenix | Elixir | Linux, containers | Realtime web | mix/Hex | [docs](https://hexdocs.pm/phoenix/) | `references/application-types/web/backend.md` | G 2026-12-05 |
| Spring Boot | Java/Kotlin | JVM, containers | Enterprise API/service | Gradle/Maven | [docs](https://spring.io/projects/spring-boot) | `references/frameworks/spring-boot/spring-boot.md` | D 2026-12-13 |
| Quarkus | Java/Kotlin | JVM, native, containers | Cloud-native service | Maven/Gradle | [docs](https://quarkus.io/guides/) | `references/libraries/jvm/jvm.md` | G 2026-12-05 |
| Micronaut | Java/Kotlin/Groovy | JVM, native, containers | Microservice | Gradle/Maven | [docs](https://docs.micronaut.io/) | `references/libraries/jvm/jvm.md` | G 2026-12-05 |
| Jakarta EE | Java | JVM, app servers | Enterprise service | Maven/Gradle | [docs](https://jakarta.ee/) | `references/libraries/jvm/jvm.md` | G 2026-12-05 |
| ASP.NET Core | C#/F# | Linux, Windows, containers | Web API/app | dotnet/NuGet | [docs](https://learn.microsoft.com/aspnet/core/) | `references/frameworks/aspnet-core/aspnet-core.md` | D 2026-12-13 |
| Blazor | C# | browser, server | Interactive web UI | dotnet/NuGet | [docs](https://learn.microsoft.com/aspnet/core/blazor/) | `references/libraries/dotnet/dotnet.md` | G 2026-12-05 |
| Actix Web | Rust | Linux, Windows, containers | High-throughput API | Cargo | [docs](https://actix.rs/docs/) | `references/application-types/web/backend.md` | G 2026-12-05 |
| Axum | Rust | Linux, Windows, containers | Tower-based API | Cargo | [docs](https://docs.rs/axum/) | `references/frameworks/axum/axum.md` | D 2026-12-13 |
| Rocket | Rust | Linux, Windows, containers | Typed API | Cargo | [docs](https://rocket.rs/guide/) | `references/application-types/web/backend.md` | G 2026-12-05 |
| Gin | Go | Linux, Windows, containers | HTTP API | Go modules | [docs](https://gin-gonic.com/en/docs/) | `references/languages/go/go.md` | G 2026-12-05 |
| Echo / Chi / Fiber | Go | Linux, Windows, containers | HTTP API | Go modules | [docs](https://echo.labstack.com/docs) | `references/languages/go/go.md` | G 2026-12-05 |
| Ktor | Kotlin | JVM, native, containers | Coroutine HTTP service | Gradle | [docs](https://ktor.io/docs/) | `references/libraries/jvm/jvm.md` | G 2026-12-05 |
| Play Framework | Java/Scala | JVM, containers | Full-stack web | sbt/Gradle | [docs](https://www.playframework.com/documentation/) | `references/libraries/jvm/jvm.md` | G 2026-12-05 |
| Vert.x | Java/Kotlin | JVM, containers | Reactive service | Maven/Gradle | [docs](https://vertx.io/docs/) | `references/libraries/jvm/jvm.md` | G 2026-12-05 |
| Dropwizard | Java | JVM, containers | REST service | Maven/Gradle | [docs](https://www.dropwizard.io/en/latest/) | `references/libraries/jvm/jvm.md` | G 2026-12-05 |
| Ember | JS/TS | browser, SSR | Convention-driven SPA | Ember CLI | [docs](https://guides.emberjs.com/) | `references/application-types/web/frameworks.md` | G 2026-12-05 |
| Backbone | JS | browser | Legacy/lightweight SPA | npm | [docs](https://backbonejs.org/) | `references/application-types/web/frameworks.md` | G 2026-12-05 |
| Expo | React Native | Android, iOS, web | Mobile app toolchain | npm, EAS | [docs](https://docs.expo.dev/) | `references/application-types/mobile/mobile.md` | G 2026-12-05 |
| tRPC | TS | Node/edge | End-to-end typed API | npm | [docs](https://trpc.io/docs/) | `references/application-types/web/backend.md` | G 2026-12-05 |

## Mobile and cross-platform app

| Framework | Language | Platforms | App type | Build / dependency | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Jetpack Compose | Kotlin | Android | Declarative Android UI | Gradle/AGP | [docs](https://developer.android.com/compose) | `references/application-types/mobile/android.md` | D 2026-12-05 |
| Android Views | Kotlin/Java | Android | XML-based UI | Gradle/AGP | [docs](https://developer.android.com/develop/ui/views/layout/declaring-layout) | `references/application-types/mobile/android.md` | D 2026-12-05 |
| SwiftUI | Swift | Apple | Declarative Apple UI | Xcode/SwiftPM | [docs](https://developer.apple.com/documentation/swiftui) | `references/application-types/mobile/apple.md` | D 2026-12-05 |
| UIKit | Swift/Obj-C | Apple | Imperative Apple UI | Xcode | [docs](https://developer.apple.com/documentation/uikit) | `references/application-types/mobile/apple.md` | D 2026-12-05 |
| React Native | JS/TS | Android, iOS | Native-component app | npm, Metro | [docs](https://reactnative.dev/docs/getting-started) | `references/application-types/mobile/mobile.md` | D 2026-12-05 |
| .NET MAUI | C#/XAML | Windows, macOS, mobile | Cross-platform app | dotnet workload | [docs](https://learn.microsoft.com/dotnet/maui/) | `references/application-types/mobile/mobile.md` | G 2026-12-05 |
| Kotlin Multiplatform | Kotlin | Android, iOS, desktop, web | Shared logic/UI | Gradle | [docs](https://kotlinlang.org/docs/multiplatform.html) | `references/application-types/mobile/android.md` | G 2026-12-05 |
| Capacitor | web + native shell | Android, iOS | WebView app | npm + native SDK | [docs](https://capacitorjs.com/docs) | `references/application-types/mobile/mobile.md` | G 2026-12-05 |

## Games and realtime

| Framework / engine | Language | Platforms | App type | Build / dependency | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Godot | GDScript/C#/C++ | desktop, mobile, web | 2D/3D game | editor/export templates | [docs](https://docs.godotengine.org/) | `references/frameworks/godot/godot.md` | D 2026-12-13 |
| Unity | C# | desktop, mobile, console, web | 2D/3D game | Unity editor/IL2CPP | [docs](https://docs.unity3d.com/) | `references/frameworks/unity/unity.md` | D 2026-12-13 |
| Unreal Engine | C++/Blueprints | desktop, console, mobile | 3D game | UnrealBuildTool | [docs](https://dev.epicgames.com/documentation/en-us/unreal-engine) | `references/application-types/games/engine-catalog.md` | D 2026-12-05 |
| Bevy | Rust | desktop, web | ECS game/app | Cargo | [docs](https://bevyengine.org/learn/) | `references/application-types/games/engine-catalog.md` | D 2026-12-05 |
| Fyrox | Rust | desktop | 2D/3D game | Cargo/editor | [docs](https://fyrox-book.github.io/) | `references/application-types/games/engine-catalog.md` | G 2026-12-05 |
| Macroquad | Rust | desktop, web | 2D game/prototype | Cargo | [docs](https://macroquad.rs/) | `references/application-types/games/engine-catalog.md` | G 2026-12-05 |
| raylib | C + bindings | desktop, web, mobile | 2D/3D framework | CMake/Make | [docs](https://www.raylib.com/) | `references/application-types/games/engine-catalog.md` | D 2026-12-05 |
| SDL2 / SDL3 | C + bindings | desktop, mobile, web | Platform layer | CMake | [docs](https://wiki.libsdl.org/) | `references/libraries/cpp/sdl2.md` | D 2026-12-13 |
| MonoGame | C# | desktop, mobile, console | 2D/3D framework | dotnet/NuGet | [docs](https://docs.monogame.net/) | `references/application-types/games/engine-catalog.md` | G 2026-12-05 |
| Stride | C# | desktop | 3D engine | dotnet/editor | [docs](https://doc.stride3d.net/) | `references/application-types/games/engine-catalog.md` | G 2026-12-05 |
| Defold | Lua | desktop, mobile, web | 2D engine | editor/bob | [docs](https://defold.com/manuals/) | `references/application-types/games/engine-catalog.md` | G 2026-12-05 |
| GameMaker | GML | desktop, mobile, web, console | 2D engine | IDE/runtime | [docs](https://manual.gamemaker.io/) | `references/application-types/games/engine-catalog.md` | G 2026-12-05 |
| LibGDX | Java/Kotlin | desktop, Android, web | 2D/3D framework | Gradle | [docs](https://libgdx.com/wiki/) | `references/application-types/games/engine-catalog.md` | G 2026-12-05 |
| Cocos2d-x | C++/Lua/JS | mobile, desktop, web | 2D engine | CMake | [docs](https://docs.cocos2d-x.org/) | `references/application-types/games/engine-catalog.md` | G 2026-12-05 |

## Data, ML and testing

| Framework / library | Language | Platforms | App type | Build / dependency | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| PyTorch | Python/C++ | Linux, Windows, macOS | ML training/inference | pip/conda | [docs](https://pytorch.org/docs/) | `references/engineering/ai/ml-and-inference.md` | D 2026-12-05 |
| JAX | Python | Linux, macOS, accelerators | Array/ML compute | pip | [docs](https://docs.jax.dev/) | `references/languages/families/data-scientific.md` | G 2026-12-05 |
| TensorFlow/Keras | Python/C++ | Linux, Windows, macOS | ML training/serving | pip | [docs](https://www.tensorflow.org/) | `references/engineering/ai/ml-and-inference.md` | G 2026-12-05 |
| scikit-learn | Python | all OS | Classical ML | pip | [docs](https://scikit-learn.org/stable/) | `references/engineering/ai/ml-and-inference.md` | G 2026-12-05 |
| ONNX Runtime | C++/Python/C#/Java | all OS | Inference | pip/NuGet | [docs](https://onnxruntime.ai/docs/) | `references/engineering/ai/ml-and-inference.md` | G 2026-12-05 |
| dbt | SQL/Jinja | warehouse | Analytics transformation | pip | [docs](https://docs.getdbt.com/) | `references/engineering/databases/data-engineering.md` | G 2026-12-05 |
| Airflow | Python | Linux/containers | Orchestration | pip | [docs](https://airflow.apache.org/docs/) | `references/engineering/databases/data-engineering.md` | G 2026-12-05 |
| pytest | Python | all OS | Testing | pip | [docs](https://docs.pytest.org/) | `references/engineering/testing/testing.md` | G 2026-12-05 |
| Vitest / Jest | JS/TS | all OS | Testing | npm | [docs](https://vitest.dev/) | `references/engineering/testing/testing.md` | G 2026-12-05 |
| Playwright | JS/TS/Python/Java | all OS | Browser E2E | npm/pip | [docs](https://playwright.dev/docs/intro) | `references/engineering/testing/testing.md` | G 2026-12-05 |
| JUnit 5 | Java/Kotlin | JVM | Testing | Gradle/Maven | [docs](https://junit.org/junit5/docs/current/user-guide/) | `references/engineering/testing/testing.md` | G 2026-12-05 |
| xUnit / NUnit | C#/F# | .NET | Testing | NuGet | [docs](https://xunit.net/) | `references/engineering/testing/testing.md` | G 2026-12-05 |
| GoogleTest / Catch2 | C++ | all OS | Testing | CMake | [docs](https://google.github.io/googletest/) | `references/engineering/testing/testing.md` | G 2026-12-05 |

## Rust ecosystem: async, serialization and database

| Library | Language | Platforms | App type | Build / dependency | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Tokio | Rust | all OS | Async runtime | Cargo | [docs](https://tokio.rs/) | `references/libraries/rust/tokio.md` | D 2026-12-13 |
| Serde | Rust | all OS | Serialization/deserialization | Cargo | [docs](https://serde.rs/) | `references/libraries/rust/serde.md` | D 2026-12-13 |
| SQLx | Rust | all OS | Async database access | Cargo | [docs](https://docs.rs/sqlx/) | `references/libraries/rust/sqlx.md` | D 2026-12-13 |
| reqwest | Rust | all OS | HTTP client | Cargo | [docs](https://docs.rs/reqwest/) | `references/libraries/rust/reqwest.md` | D 2026-12-13 |

## Data access, media and systems libraries

| Library | Language | Platforms | App type | Build / dependency | Docs | Page | Status |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Diesel / SeaORM | Rust | all OS | Database access | Cargo | [docs](https://diesel.rs/) | `references/languages/rust/rust.md` | G 2026-12-05 |
| Prisma / Drizzle / TypeORM | TS | Node/edge | Database access | npm | [docs](https://www.prisma.io/docs) | `references/application-types/web/backend.md` | G 2026-12-05 |
| SQLAlchemy | Python | all OS | Database access | pip | [docs](https://docs.sqlalchemy.org/) | `references/libraries/python/sqlalchemy.md` | D 2026-12-13 |
| Django ORM | Python | all OS | Database access | pip | [docs](https://docs.djangoproject.com/en/stable/topics/db/) | `references/frameworks/django/django.md` | D 2026-12-13 |
| Hibernate / JPA | Java | JVM | Database access | Maven/Gradle | [docs](https://hibernate.org/orm/documentation/) | `references/libraries/jvm/jvm.md` | G 2026-12-05 |
| Pydantic | Python | all OS | Validation/settings | pip | [docs](https://docs.pydantic.dev/) | `references/libraries/python/pydantic.md` | D 2026-12-13 |
| Zod | TypeScript | browser, Node | Runtime schema validation | npm | [docs](https://zod.dev/) | `references/libraries/javascript/zod.md` | D 2026-12-13 |
| TanStack Query / React Query | JS/TS | browser, SSR | Server-state cache | npm | [docs](https://tanstack.com/query/latest/docs/framework/react/overview) | `references/libraries/javascript/react-query.md` | D 2026-12-13 |
| Three.js | JS/TS | browser | 3D rendering | npm | [docs](https://threejs.org/docs/) | `references/libraries/javascript/threejs.md` | D 2026-12-13 |
| HTTPX | Python | all OS | Async/sync HTTP client | pip | [docs](https://www.python-httpx.org/) | `references/libraries/python/httpx.md` | D 2026-12-13 |
| EF Core / Dapper | C# | .NET | Database access | NuGet | [docs](https://learn.microsoft.com/ef/core/) | `references/libraries/dotnet/entity-framework-core.md` | D 2026-12-13 |
| OpenSSL | C + bindings | all OS | TLS and cryptography | CMake/distro | [docs](https://docs.openssl.org/) | `references/libraries/cpp/openssl.md` | D 2026-12-13 |
| GORM / sqlc | Go | all OS | Database access | Go modules | [docs](https://gorm.io/docs/) | `references/languages/go/go.md` | G 2026-12-05 |
| Eloquent / ActiveRecord | PHP/Ruby | web | ORM | Composer/Bundler | [docs](https://laravel.com/docs/eloquent) | `references/languages/families/php-ruby.md` | G 2026-12-05 |
| Ecto | Elixir | BEAM | Database access | mix/Hex | [docs](https://hexdocs.pm/ecto/) | `references/application-types/web/backend.md` | G 2026-12-05 |
| GStreamer | C + bindings | Linux, Windows, macOS | Media pipeline | Meson/pkg-config | [docs](https://gstreamer.freedesktop.org/documentation/) | `references/application-types/media/media-and-system-applications.md` | G 2026-12-05 |
| FFmpeg | C + bindings | all OS | Transcode/media | CMake/configure | [docs](https://ffmpeg.org/documentation.html) | `references/application-types/media/media-and-system-applications.md` | G 2026-12-05 |
| PipeWire | C + bindings | Linux | Audio/video routing | Meson | [docs](https://pipewire.org/) | `references/application-types/media/media-and-system-applications.md` | G 2026-12-05 |
| libvips / ImageMagick | C + bindings | all OS | Image processing | pkg-config/CMake | [docs](https://www.libvips.org/) | `references/application-types/media/media-and-system-applications.md` | G 2026-12-05 |
| OpenCV | C++/Python | all OS | Vision/image | CMake/pip | [docs](https://docs.opencv.org/) | `references/libraries/cpp/opencv.md` | D 2026-12-13 |
| libvirt / QEMU/KVM | C/Python | Linux | Virtualization | distro/libvirt | [docs](https://libvirt.org/docs.html) | `references/application-types/media/media-and-system-applications.md` | G 2026-12-05 |
| NumPy | Python | all OS | N-dimensional arrays | pip | [docs](https://numpy.org/doc/stable/) | `references/libraries/python/numpy.md` | D 2026-12-13 |
| pandas | Python | all OS | Data frames/analysis | pip | [docs](https://pandas.pydata.org/docs/) | `references/libraries/python/pandas.md` | D 2026-12-13 |
| Polars | Python/Rust | all OS | Columnar data frames | pip/Cargo | [docs](https://docs.pola.rs/) | `references/languages/families/data-scientific.md` | G 2026-12-05 |
| Apache Arrow | C++/Python/Rust | all OS | Columnar interchange | pip/Cargo/CMake | [docs](https://arrow.apache.org/docs/) | `references/engineering/databases/data-engineering.md` | G 2026-12-05 |
| Apache Spark | Scala/Python/Java | JVM, cluster | Batch/stream processing | sbt/pip | [docs](https://spark.apache.org/docs/latest/) | `references/engineering/databases/data-engineering.md` | G 2026-12-05 |
| Apache Flink | Java/Scala | JVM, cluster | Stateful stream processing | Maven/Gradle | [docs](https://flink.apache.org/) | `references/engineering/databases/data-engineering.md` | G 2026-12-05 |
| Apache Kafka | Java + clients | cluster | Event streaming | Kafka distribution | [docs](https://kafka.apache.org/documentation/) | `references/application-types/backend-services/distributed-systems.md` | G 2026-12-05 |
| RabbitMQ | Erlang + clients | cluster | Message queues | broker + client libs | [docs](https://www.rabbitmq.com/docs) | `references/application-types/backend-services/distributed-systems.md` | G 2026-12-05 |
| NATS | Go + clients | cluster | Lightweight messaging | server + client libs | [docs](https://docs.nats.io/) | `references/application-types/backend-services/distributed-systems.md` | G 2026-12-05 |
| OpenTelemetry SDK | many | all OS | Traces/metrics/logs | per-language SDK | [docs](https://opentelemetry.io/docs/) | `references/application-types/backend-services/distributed-systems.md` | G 2026-12-05 |
| Sentry SDK | many | all OS | Error/performance monitoring | per-language SDK | [docs](https://docs.sentry.io/) | `references/engineering/debugging/debugging.md` | G 2026-12-05 |
| Prometheus client | many | all OS | Metrics instrumentation | per-language client | [docs](https://prometheus.io/docs/instrumenting/clientlibs/) | `references/application-types/backend-services/distributed-systems.md` | G 2026-12-05 |
| libVLC | C + bindings | all OS | Media playback | libvlc SDK | [docs](https://www.videolan.org/developers/vlc/doc/doxygen/html/) | `references/application-types/media/media-and-system-applications.md` | G 2026-12-05 |
| SDL_mixer | C + bindings | all OS | Game audio | SDL2/CMake | [docs](https://wiki.libsdl.org/SDL2_mixer) | `references/application-types/games/engine-catalog.md` | G 2026-12-05 |
| Dear ImGui | C++ | all OS | Immediate-mode UI/tools | CMake/Cargo bindings | [docs](https://github.com/ocornut/imgui) | `references/application-types/games/game-development.md` | G 2026-12-05 |
| Sciter | C++/JS | Linux, Windows, macOS | HTML UI desktop | Sciter SDK | [docs](https://sciter.com/docs/) | `references/platforms/linux/desktop-frameworks.md` | G 2026-12-05 |
| Neutralino | JS | Linux, Windows, macOS | Lightweight webview app | npm/CLI | [docs](https://neutralino.js.org/docs/) | `references/platforms/linux/desktop-frameworks.md` | G 2026-12-05 |

## How to choose

1. Match the application type and platform first, then the language the team can
   maintain.
2. Check the framework's release/support policy and licence for the distribution
   model.
3. Verify the platform export and packaging path with a small spike, not only the
   marketing matrix.
4. Read the migration/upgrade guide before adopting a fast-moving framework.
5. Prefer a boring framework with a clear failure model over a fashionable one
   whose abstractions you cannot debug.

The page column points to the comparison, implementation guide or deep reference; a status of `G` means the technology is covered inside a grouped page, not that it has its own page. `D` means a dedicated page or a dedicated section in an owning page; the framework pages under `references/frameworks/` are dedicated folders.
