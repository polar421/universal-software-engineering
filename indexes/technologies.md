---
title: "Technology index: protocols, formats, stores and platforms"
topic: "indexes/technologies"
scope: "Lookup from a technology or concept to the corpus page that explains it"
status: verified
last_verified: 2026-12-04
confidence: high
sources: []
related:
  - indexes/languages.md
  - indexes/frameworks.md
---

# Technology index

## Protocols and networking

| Technology | What it is | Page |
| --- | --- | --- |
| HTTP/1.1, HTTP/2, HTTP/3 | Application protocol | `references/backend/apis-and-networking.md` |
| TCP / UDP / QUIC | Transport | `references/backend/apis-and-networking.md` |
| TLS 1.2/1.3 | Transport security | `references/backend/apis-and-networking.md` |
| DNS | Name resolution | `references/backend/apis-and-networking.md` |
| WebSocket | Full-duplex web transport | `references/backend/apis-and-networking.md` |
| Server-Sent Events | Server push over HTTP | `references/backend/apis-and-networking.md` |
| gRPC / protobuf | Typed RPC | `references/backend/apis-and-networking.md` |
| GraphQL | Query API | `references/languages/query-languages.md` |
| REST | Architectural style | `references/backend/apis-and-networking.md` |
| OAuth 2.0 / OIDC | Delegated auth | `references/quality/security.md` |
| WebAuthn / passkeys | Phishing-resistant auth | `references/quality/security.md` |
| SAML | Enterprise SSO | `references/quality/security.md` |
| WebRTC | Realtime media | `references/backend/apis-and-networking.md` |
| MQTT | IoT messaging | `references/operating-systems/embedded-and-cloud.md` |
| AMQP | Message queue protocol | `references/backend/distributed-systems.md` |
| SMTP / IMAP | Email | catalog |
| SSH / SFTP | Remote shell/file transfer | catalog |

## Databases and storage

| Technology | Model | Page |
| --- | --- | --- |
| PostgreSQL | Relational | `references/data/databases.md` |
| SQLite | Embedded relational | `references/data/databases.md` |
| MySQL / MariaDB | Relational | `references/data/databases.md` |
| SQL Server | Relational | `references/data/databases.md` |
| Oracle Database | Relational | `references/data/databases.md` |
| MongoDB | Document | `references/data/databases.md` |
| Redis / Valkey | Key-value/in-memory | `references/data/databases.md` |
| DuckDB | Columnar embedded | `references/data/databases.md` |
| ClickHouse | Columnar OLAP | `references/data/databases.md` |
| Cassandra / ScyllaDB | Wide-column | `references/data/databases.md` |
| Elasticsearch / OpenSearch | Search | `references/data/databases.md` |
| RocksDB / LevelDB | Embedded KV | `references/data/databases.md` |
| InfluxDB / TimescaleDB | Time series | `references/data/databases.md` |
| Neo4j | Graph | `references/languages/query-languages.md` |
| Qdrant / Weaviate / pgvector | Vector search | `references/ai/ml-and-inference.md` |
| S3-compatible object storage | Blob storage | `references/operating-systems/embedded-and-cloud.md` |

## Formats and serialization

| Format | Use | Page |
| --- | --- | --- |
| JSON / JSONL | Data interchange | `references/backend/apis-and-networking.md` |
| YAML | Config | `references/tooling/build-systems.md` |
| TOML | Config (Rust/Python) | `references/languages/rust.md` |
| XML | Documents/config | catalog |
| Protocol Buffers | Typed binary | `references/backend/apis-and-networking.md` |
| Avro | Row binary + schema | `references/data/data-engineering.md` |
| Parquet / ORC | Columnar analytics | `references/data/data-engineering.md` |
| Arrow | In-memory columnar | `references/data/data-engineering.md` |
| CSV | Tabular text | `references/data/data-engineering.md` |
| MessagePack / CBOR | Compact binary | catalog |
| SQLite file format | Embedded DB | `references/data/databases.md` |
| Zip / tar / gzip / zstd | Archives/compression | `references/quality/security.md` |
| PDF | Documents | catalog |
| PNG / JPEG / WebP / AVIF | Images | `references/web/frontend.md` |
| MP4 / WebM / Opus | Media | catalog |
| OpenAPI | HTTP API contract | `references/backend/apis-and-networking.md` |
| JSON Schema | Validation | `references/web/backend.md` |

## Web platform

| Technology | Use | Page |
| --- | --- | --- |
| DOM / CSSOM | Rendering model | `references/web/frontend.md` |
| Fetch / CORS | Browser networking | `references/web/frontend.md` |
| Service Workers / PWA | Offline, install | `references/web/frontend.md` |
| Web Storage / IndexedDB | Client storage | `references/web/frontend.md` |
| Web Components | Reusable elements | `references/web/frontend.md` |
| WebAssembly | Compiled target | `references/languages/html-css-wasm.md` |
| WebGPU / WGSL | GPU compute/render | `references/languages/html-css-wasm.md` |
| Web Workers | Background JS | `references/web/frontend.md` |
| Content Security Policy | XSS mitigation | `references/quality/security.md` |
| HTTP caching / CDN | Delivery | `references/backend/apis-and-networking.md` |
| Core Web Vitals | Performance metrics | `references/web/frontend.md` |
| WCAG 2.2 | Accessibility | `references/design/accessibility-i18n.md` |
| ICU MessageFormat | Localisation | `references/design/accessibility-i18n.md` |

## Platforms and integration

| Technology | Use | Page |
| --- | --- | --- |
| systemd | Linux init/services | `references/operating-systems/linux.md` |
| D-Bus | Linux IPC | `references/operating-systems/linux.md` |
| XDG portals | Sandboxed desktop integration | `references/linux/desktop-integration.md` |
| Wayland / X11 | Linux display | `references/operating-systems/linux-desktop.md` |
| PipeWire / PulseAudio / ALSA | Linux audio | `references/operating-systems/linux.md` |
| Win32 / COM | Windows API | `references/operating-systems/windows.md` |
| Registry | Windows config | `references/operating-systems/windows.md` |
| MSIX / MSI | Windows packaging | `references/windows/packaging-distribution.md` |
| Flatpak / Snap / AppImage | Linux packaging | `references/linux/packaging.md` |
| WSL | Linux on Windows | `references/operating-systems/wsl-and-containers.md` |
| Docker / Podman | Containers | `references/operating-systems/wsl-and-containers.md` |
| Kubernetes | Orchestration | `references/operating-systems/embedded-and-cloud.md` |
| Terraform / OpenTofu | IaC | `references/operating-systems/embedded-and-cloud.md` |

## Quality, security and operations

| Technology | Use | Page |
| --- | --- | --- |
| Git | Version control | `references/delivery/ci-cd-and-release.md` |
| GitHub Actions / GitLab CI | Automation | `references/delivery/ci-cd-and-release.md` |
| SemVer | Versioning | `references/delivery/packaging-and-updates.md` |
| Conventional Commits | Commit convention | `references/delivery/documentation-and-project-management.md` |
| ADR | Decision records | `references/method/architecture-selection.md` |
| SBOM (SPDX/CycloneDX) | Dependency inventory | `references/quality/security.md` |
| SLSA / Sigstore | Supply-chain provenance | `references/quality/security.md` |
| OpenTelemetry | Traces/metrics/logs | `references/backend/distributed-systems.md` |
| Prometheus / Grafana | Metrics/dashboards | `references/backend/distributed-systems.md` |
| Sentry | Error tracking | catalog |
| OWASP ASVS / Top Ten | Security baseline | `references/quality/security.md` |
| CWE / CVE / CVSS | Vulnerability taxonomy | `references/quality/security.md` |
| Fuzzing (AFL, libFuzzer) | Input robustness | `references/quality/testing.md` |
| Sanitizers | Memory/thread errors | `references/quality/debugging.md` |
| Property-based testing | Invariant checks | `references/quality/testing.md` |
| Mutation testing | Test quality | `references/quality/testing.md` |

## AI and data

| Technology | Use | Page |
| --- | --- | --- |
| PyTorch / JAX / TensorFlow | Training | `references/ai/ml-and-inference.md` |
| CUDA / ROCm / OpenCL | GPU compute | `references/ai/ml-and-inference.md` |
| ONNX / TensorRT / OpenVINO | Inference | `references/ai/ml-and-inference.md` |
| RAG / embeddings | Retrieval-augmented apps | `references/ai/ml-and-inference.md` |
| Vector databases | Similarity search | `references/ai/ml-and-inference.md` |
| Apache Airflow / dbt | Pipelines/transforms | `references/data/data-engineering.md` |
| Iceberg / Delta Lake / Hudi | Table formats | `references/data/data-engineering.md` |
| CDC (Debezium) | Change capture | `references/data/data-engineering.md` |
| Kafka / RabbitMQ / NATS | Messaging | `references/backend/distributed-systems.md` |

## Graphics and games

| Technology | Use | Page |
| --- | --- | --- |
| OpenGL | Cross-platform graphics | `references/games/graphics-apis.md` |
| Vulkan | Explicit GPU API | `references/games/graphics-apis.md` |
| Direct3D 11/12 | Windows graphics | `references/games/graphics-apis.md` |
| Metal | Apple graphics | `references/games/graphics-apis.md` |
| WebGPU | Browser GPU | `references/games/graphics-apis.md` |
| GLSL / HLSL / MSL / WGSL | Shading languages | `references/games/graphics-apis.md` |
| SDL / raylib | Media/game abstraction | `references/games/game-development.md` |
| Godot / Unity / Unreal | Game engines | `references/games/game-development.md` |
| Bevy / Fyrox | Rust engines | `references/games/game-development.md` |
| ECS | Game architecture | `references/games/game-development.md` |
| RenderDoc / Tracy | Graphics/frame debugging | `references/quality/performance.md` |

If a technology is not listed, search `SKILL.md` for the nearest concern and use
`references/languages/language-catalog.md` for language coverage.
