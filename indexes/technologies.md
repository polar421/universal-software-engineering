---
title: "Technology index: protocols, formats, stores and platforms"
topic: "indexes/technologies"
scope: "Lookup from a technology or concept to the corpus page that explains it"
status: verified
last_verified: 2026-12-13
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
| HTTP/1.1, HTTP/2, HTTP/3 | Application protocol | `references/application-types/backend-services/apis-and-networking.md` |
| TCP / UDP / QUIC | Transport | `references/application-types/backend-services/apis-and-networking.md` |
| TLS 1.2/1.3 | Transport security | `references/application-types/backend-services/apis-and-networking.md` |
| DNS | Name resolution | `references/application-types/backend-services/apis-and-networking.md` |
| WebSocket | Full-duplex web transport | `references/application-types/web/real-time-web-applications.md` |
| Server-Sent Events | Server push over HTTP | `references/application-types/web/real-time-web-applications.md` |
| gRPC / protobuf | Typed RPC | `references/application-types/backend-services/apis-and-networking.md` |
| GraphQL | Query API | `references/languages/families/query-languages.md` |
| REST | Architectural style | `references/application-types/backend-services/apis-and-networking.md` |
| OAuth 2.0 / OIDC | Delegated auth | `references/engineering/security/quality-security.md` |
| WebAuthn / passkeys | Phishing-resistant auth | `references/engineering/security/quality-security.md` |
| SAML | Enterprise SSO | `references/engineering/security/quality-security.md` |
| WebRTC | Realtime media and peer data | `references/application-types/web/real-time-web-applications.md` |
| MQTT | IoT messaging | `references/application-types/embedded/embedded-applications.md` |
| Firmware OTA / rollback | Device update and recovery | `references/application-types/embedded/embedded-applications.md` |
| AMQP | Message queue protocol | `references/application-types/backend-services/distributed-systems.md` |
| SMTP / IMAP | Email | `references/application-types/communication/communication-applications.md` |
| Message delivery / presence | Chat, ordering and multi-device state | `references/application-types/communication/communication-applications.md` |
| File synchronization / CRDT | Local-first replicas and conflict resolution | `references/application-types/synchronization/synchronization-tools.md` |
| SSH / SFTP | Remote shell/file transfer | catalog |

## Databases and storage

| Technology | Model | Page |
| --- | --- | --- |
| PostgreSQL | Relational | `references/engineering/databases/databases.md` |
| SQLite | Embedded relational | `references/engineering/databases/databases.md` |
| MySQL / MariaDB | Relational | `references/engineering/databases/databases.md` |
| SQL Server | Relational | `references/engineering/databases/databases.md` |
| Oracle Database | Relational | `references/engineering/databases/databases.md` |
| MongoDB | Document | `references/engineering/databases/databases.md` |
| Redis / Valkey | Key-value/in-memory | `references/engineering/databases/databases.md` |
| DuckDB | Columnar embedded | `references/engineering/databases/databases.md` |
| ClickHouse | Columnar OLAP | `references/engineering/databases/databases.md` |
| Cassandra / ScyllaDB | Wide-column | `references/engineering/databases/databases.md` |
| Elasticsearch / OpenSearch | Search | `references/engineering/databases/databases.md` |
| RocksDB / LevelDB | Embedded KV | `references/engineering/databases/databases.md` |
| InfluxDB / TimescaleDB | Time series | `references/engineering/databases/databases.md` |
| Neo4j | Graph | `references/languages/families/query-languages.md` |
| Qdrant / Weaviate / pgvector | Vector search | `references/engineering/ai/ml-and-inference.md` |
| S3-compatible object storage | Blob storage | `references/platforms/embedded-cloud/embedded-and-cloud.md` |

## Formats and serialization

| Format | Use | Page |
| --- | --- | --- |
| JSON / JSONL | Data interchange | `references/application-types/backend-services/apis-and-networking.md` |
| YAML | Config | `references/engineering/tooling/build-systems.md` |
| TOML | Config (Rust/Python) | `references/languages/rust/rust.md` |
| XML | Documents/config | catalog |
| Protocol Buffers | Typed binary | `references/application-types/backend-services/apis-and-networking.md` |
| Avro | Row binary + schema | `references/engineering/databases/data-engineering.md` |
| Parquet / ORC | Columnar analytics | `references/engineering/databases/data-engineering.md` |
| Arrow | In-memory columnar | `references/engineering/databases/data-engineering.md` |
| CSV | Tabular text | `references/engineering/databases/data-engineering.md` |
| MessagePack / CBOR | Compact binary | catalog |
| SQLite file format | Embedded DB | `references/engineering/databases/databases.md` |
| Zip / tar / gzip / zstd | Archives/compression | `references/engineering/security/quality-security.md` |
| PDF | Documents | catalog |
| PNG / JPEG / WebP / AVIF | Images | `references/application-types/web/frontend.md` |
| MP4 / WebM / Opus | Media | catalog |
| OpenAPI | HTTP API contract | `references/application-types/backend-services/apis-and-networking.md` |
| JSON Schema | Validation | `references/application-types/web/backend.md` |

## Web platform

| Technology | Use | Page |
| --- | --- | --- |
| DOM / CSSOM | Rendering model | `references/application-types/web/frontend.md` |
| Fetch / CORS | Browser networking | `references/application-types/web/frontend.md` |
| Service Workers / PWA | Offline, install | `references/application-types/web/frontend.md` |
| Web Storage / IndexedDB | Client storage | `references/application-types/web/frontend.md` |
| Web Components | Reusable elements | `references/application-types/web/frontend.md` |
| WebAssembly | Compiled target | `references/languages/families/html-css-wasm.md` |
| WebGPU / WGSL | GPU compute/render | `references/languages/families/html-css-wasm.md` |
| Web Workers | Background JS | `references/application-types/web/frontend.md` |
| Content Security Policy | XSS mitigation | `references/engineering/security/quality-security.md` |
| HTTP caching / CDN | Delivery | `references/engineering/performance/application-caching.md` |
| Core Web Vitals | Performance metrics | `references/application-types/web/frontend.md` |
| WCAG 2.2 | Accessibility | `references/engineering/design/accessibility-i18n.md` |
| ICU MessageFormat | Localisation | `references/engineering/design/accessibility-i18n.md` |

## Platforms and integration

| Technology | Use | Page |
| --- | --- | --- |
| systemd | Linux init/services | `references/platforms/linux/linux.md` |
| D-Bus | Linux IPC | `references/platforms/linux/linux.md` |
| XDG portals | Sandboxed desktop integration | `references/platforms/linux/desktop-integration.md` |
| Wayland / X11 | Linux display | `references/platforms/linux/desktop.md` |
| PipeWire / PulseAudio / ALSA | Linux audio | `references/platforms/linux/linux.md` |
| Win32 / COM | Windows API | `references/platforms/windows/windows.md` |
| Registry | Windows config | `references/platforms/windows/windows.md` |
| MSIX / MSI | Windows packaging | `references/platforms/windows/packaging-distribution.md` |
| Flatpak / Snap / AppImage | Linux packaging | `references/platforms/linux/packaging.md` |
| WSL | Linux on Windows | `references/platforms/wsl-containers/wsl-and-containers.md` |
| Docker / Podman | Containers | `references/platforms/wsl-containers/wsl-and-containers.md` |
| Kubernetes | Orchestration | `references/platforms/embedded-cloud/embedded-and-cloud.md` |
| Terraform / OpenTofu | IaC | `references/platforms/embedded-cloud/embedded-and-cloud.md` |

## Quality, security and operations

| Technology | Use | Page |
| --- | --- | --- |
| Git | Version control | `references/engineering/deployment/ci-cd-and-release.md` |
| GitHub Actions / GitLab CI | Automation | `references/engineering/deployment/ci-cd-and-release.md` |
| SemVer | Versioning | `references/engineering/deployment/packaging-and-updates.md` |
| Conventional Commits | Commit convention | `references/engineering/project-management/documentation-and-project-management.md` |
| ADR | Decision records | `references/engineering/method/architecture-selection.md` |
| SBOM (SPDX/CycloneDX) | Dependency inventory | `references/engineering/security/quality-security.md` |
| SLSA / Sigstore | Supply-chain provenance | `references/engineering/security/quality-security.md` |
| OpenTelemetry | Traces/metrics/logs | `references/application-types/backend-services/distributed-systems.md` |
| Prometheus / Grafana | Metrics/dashboards | `references/application-types/backend-services/distributed-systems.md` |
| Sentry | Error tracking | catalog |
| OWASP ASVS / Top Ten | Security baseline | `references/engineering/security/quality-security.md` |
| CWE / CVE / CVSS | Vulnerability taxonomy | `references/engineering/security/quality-security.md` |
| Fuzzing (AFL, libFuzzer) | Input robustness | `references/engineering/testing/testing.md` |
| Sanitizers | Memory/thread errors | `references/engineering/debugging/debugging.md` |
| Property-based testing | Invariant checks | `references/engineering/testing/testing.md` |
| Mutation testing | Test quality | `references/engineering/testing/testing.md` |

## AI and data

| Technology | Use | Page |
| --- | --- | --- |
| PyTorch / JAX / TensorFlow | Training | `references/engineering/ai/ml-and-inference.md` |
| CUDA / ROCm / OpenCL | GPU compute | `references/engineering/ai/ml-and-inference.md` |
| ONNX / TensorRT / OpenVINO | Inference | `references/engineering/ai/ml-and-inference.md` |
| RAG / embeddings | Retrieval-augmented apps | `references/engineering/ai/ml-and-inference.md` |
| Vector databases | Similarity search | `references/engineering/ai/ml-and-inference.md` |
| Apache Airflow / dbt | Pipelines/transforms | `references/engineering/databases/data-engineering.md` |
| Iceberg / Delta Lake / Hudi | Table formats | `references/engineering/databases/data-engineering.md` |
| CDC (Debezium) | Change capture | `references/engineering/databases/data-engineering.md` |
| Kafka / RabbitMQ / NATS | Messaging | `references/application-types/backend-services/distributed-systems.md` |

## Graphics and games

| Technology | Use | Page |
| --- | --- | --- |
| OpenGL | Cross-platform graphics | `references/application-types/games/graphics-apis.md` |
| Vulkan | Explicit GPU API | `references/application-types/games/graphics-apis.md` |
| Direct3D 11/12 | Windows graphics | `references/application-types/games/graphics-apis.md` |
| Metal | Apple graphics | `references/application-types/games/graphics-apis.md` |
| WebGPU | Browser GPU | `references/application-types/games/graphics-apis.md` |
| GLSL / HLSL / MSL / WGSL | Shading languages | `references/application-types/games/graphics-apis.md` |
| SDL / raylib | Media/game abstraction | `references/application-types/games/game-development.md` |
| Godot / Unity / Unreal | Game engines | `references/application-types/games/game-development.md` |
| Bevy / Fyrox | Rust engines | `references/application-types/games/game-development.md` |
| ECS | Game architecture | `references/application-types/games/game-development.md` |
| RenderDoc / Tracy | Graphics/frame debugging | `references/engineering/performance/performance.md` |

If a technology is not listed, search `SKILL.md` for the nearest concern and use
`references/languages/catalog/language-catalog.md` for language coverage.
