---
title: "Frameworks"
topic: "frameworks"
scope: "Framework implementation guides, ecosystem folders and the split between selection and production engineering"
status: verified
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - indexes/frameworks.md
  - references/application-types/web/frameworks.md
  - references/platforms/linux/desktop-frameworks.md
---

# Frameworks

This category holds implementation guides for frameworks that need more than a
comparison row. Selection remains in the application or platform page named in
[the framework index](../../indexes/frameworks.md); these pages answer how to
structure, test, secure, package and operate a project in the framework. The
table lists 18 canonical framework pages.

| Framework | Language | Application shape | Canonical page | Selection page |
| --- | --- | --- | --- | --- |
| React | JavaScript/TypeScript | Browser and server-rendered UI | [React](react/react.md) | [Web frameworks](../application-types/web/frameworks.md) |
| Vue | JavaScript/TypeScript | Progressive UI and SSR | [Vue](vue/vue.md) | [Web frameworks](../application-types/web/frameworks.md) |
| Svelte / SvelteKit | JavaScript/TypeScript | Compiled UI and SSR | [Svelte](svelte/svelte.md) | [Web frameworks](../application-types/web/frameworks.md) |
| Next.js | TypeScript/React | Full-stack React | [Next.js](nextjs/nextjs.md) | [Web frameworks](../application-types/web/frameworks.md) |
| FastAPI | Python | Typed ASGI API | [FastAPI](fastapi/fastapi.md) | [Web backend](../application-types/web/backend.md) |
| Django | Python | Full-stack web | [Django](django/django.md) | [Web backend](../application-types/web/backend.md) |
| Axum | Rust | Tower-based service | [Axum](axum/axum.md) | [Web backend](../application-types/web/backend.md) |
| Spring Boot | Java/Kotlin | Enterprise JVM service | [Spring Boot](spring-boot/spring-boot.md) | [JVM ecosystem](../libraries/jvm/jvm.md) |
| Tauri | Rust + web UI | Desktop with a system webview | [Tauri](tauri/tauri.md) | [Rust GUI](../languages/rust/rust-gui.md) |
| Flutter | Dart | Cross-platform UI | [Flutter](flutter/flutter.md) | [Mobile](../application-types/mobile/mobile.md) |
| Angular | TypeScript | Structured browser application | [Angular](angular/angular.md) | [Web frameworks](../application-types/web/frameworks.md) |
| NestJS | TypeScript | Modular Node service | [NestJS](nestjs/nestjs.md) | [Web backend](../application-types/web/backend.md) |
| ASP.NET Core | C# | .NET web API or app | [ASP.NET Core](aspnet-core/aspnet-core.md) | [Web backend](../application-types/web/backend.md) |
| Laravel | PHP | Full-stack PHP application | [Laravel](laravel/laravel.md) | [Web backend](../application-types/web/backend.md) |
| Electron | JavaScript/TypeScript | Desktop with Chromium and Node | [Electron](electron/electron.md) | [Cross-platform desktop](../platforms/cross-platform/strategy-and-abstraction.md) |
| Qt | C++/Python | Native desktop and embedded UI | [Qt](qt/qt.md) | [Linux desktop](../platforms/linux/desktop-frameworks.md) |
| Godot | GDScript/C#/C++ | Game and interactive application | [Godot](godot/godot.md) | [Game engines](../application-types/games/engine-catalog.md) |
| Unity | C# | Game and real-time application | [Unity](unity/unity.md) | [Game engines](../application-types/games/engine-catalog.md) |

## What a framework page owns

- Project and module layout, request or render lifecycle, and state boundaries.
- The framework's failure modes: lifecycle misuse, stale state, hidden I/O,
  migration hazards and test blind spots.
- Security boundaries that the framework does not enforce for you.
- Packaging, deployment and upgrade constraints.
- Verification steps that distinguish a build from a working application.

## What a framework page does not own

- The language model: use the language page.
- Framework selection across ecosystems: use the comparison page linked above.
- General testing, security, database or deployment practice: use the
  engineering page that owns that discipline.
- A claim that the framework was tested here. These pages are researched, not
  executed; the project in front of you is the authority.

The [framework and library index](../../indexes/frameworks.md) lists the wider
catalog. Solid, Astro, Nuxt, Hono, Actix Web, GTK, Unreal and Bevy remain covered
by their existing comparison or platform pages.
