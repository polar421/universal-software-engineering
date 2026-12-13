---
title: "Libraries"
topic: "libraries"
scope: "Library implementation guides by ecosystem and the shared framework/library index"
status: verified
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - indexes/frameworks.md
---

# Libraries

Libraries are documented inside the language, framework or platform page that
owns them unless a library has enough integration depth to justify its own page.
A library page explains selection, architecture, failure modes and production
operation; it does not repeat the language's installation or syntax guide.

The table lists 18 pages across six ecosystems.

| Ecosystem | Pages | Collections | Entry point |
| --- | ---: | --- | --- |
| Rust | 4 | Tokio, Serde, SQLx, reqwest | [Rust libraries](rust/tokio.md) |
| Python | 5 | Pydantic, SQLAlchemy, NumPy, Pandas, HTTPX | [Python libraries](python/pydantic.md) |
| JavaScript/TypeScript | 3 | TanStack Query, Three.js, Zod | [JavaScript libraries](javascript/react-query.md) |
| C++ | 3 | OpenCV, OpenSSL, SDL2 | [OpenCV](cpp/opencv.md) |
| .NET | 2 | Platform collection and EF Core | [.NET](dotnet/dotnet.md) |
| JVM | 1 | Platform and library collection | [JVM](jvm/jvm.md) |

Every other library is a row in
[the framework and library index](../../indexes/frameworks.md). That index links
to the page that owns the technology; a catalog row is not evidence that the
library was tested.

## Related catalogs

- [Language index](../../indexes/languages.md)
- [Platforms](../platforms/README.md)
- [Framework and library index](../../indexes/frameworks.md)
- [Frameworks](../frameworks/README.md)
