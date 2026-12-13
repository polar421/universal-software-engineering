---
title: "Migration report: old path to new path"
topic: "migration"
scope: "Complete 205-page migration map, structural decisions, preservation checks and unresolved constraints"
status: verified
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - INDEX.md
  - manifest.yaml
  - DASHBOARD.md
---

# Migration report

## Result

| Check | Result |
| --- | --- |
| Original reference pages | 205 |
| Pages mapped | 205 |
| Unique targets | 205 |
| Lost pages | 0 |
| Duplicate page bodies | 0 |
| Collisions | 0 |
| Catch-all `other-*` directories | 0 |
| Empty technology folders | 0 |
| Corpus pages in the new tree | 205 |
| Navigation pages added | 7 |

The reorganization moved files; it did not rewrite the knowledge corpus. Frontmatter
`topic` values and path links were updated for the new locations. Titles, scope,
status, confidence, verification dates, sources, citations and body content are
preserved.

## New structure

```text
references/
├── languages/          6 dedicated folders + families/ + catalog/
├── libraries/          2 platform collections + catalog
├── platforms/          7 platform folders
├── application-types/   9 application categories
└── engineering/        19 engineering disciplines
```

Counts by target category:

| Category | Pages |
| --- | --- |
| languages | 36 |
| libraries | 2 |
| platforms | 42 |
| application-types | 22 |
| engineering | 103 |
| **Total** | **205** |

## Structural decisions

1. **Technology first.** A page is filed under the technology it explains, not
   under the old phase or shelf name.
2. **One canonical page.** Pages that compare several technologies stay in one
   place. The language catalog links every language to that page; no page was
   copied and no per-language summary was generated.
3. **Folders follow real pages, not names.** A folder exists only when it holds a
   corpus page: six language folders, two library collections and seven platform
   folders. The catalogs still list all 153 languages and 130 framework/library entries.
4. **Grouped pages are explicit.** macOS, the BSDs and ChromeOS share one
   canonical platform page; WSL and containers share one. The platform catalog
   links grouped platforms to that page; there are no one-link folders.
5. **Navigation is separate.** Category pages and catalogs are navigation. They
   add no technical claims and are excluded from the 205 corpus-page count. There
   are 7 navigation pages, not one per technology.

### Multi-language pages moved to `languages/families/`

| Old path | New path | Why |
| --- | --- | --- |
| `references/languages/java-kotlin/java-kotlin.md` | `references/languages/families/java-kotlin.md` | Compares two languages |
| `references/languages/java-kotlin/advanced-java-kotlin.md` | `references/languages/families/advanced-java-kotlin.md` | Compares two languages |
| `references/languages/javascript-typescript/javascript-typescript.md` | `references/languages/families/javascript-typescript.md` | Compares two languages |
| `references/languages/javascript-typescript/advanced-javascript-typescript.md` | `references/languages/families/advanced-javascript-typescript.md` | Compares two languages |
| `references/languages/php-ruby/php-ruby.md` | `references/languages/families/php-ruby.md` | Compares two languages |
| `references/languages/swift-objective-c/swift-objective-c.md` | `references/languages/families/swift-objective-c.md` | Compares two languages |
| `references/languages/jvm/jvm-scala-groovy.md` | `references/languages/families/jvm-scala-groovy.md` | Compares JVM languages |

### Unclassified or uncertain material

No corpus document was deleted. The uncertain cases are preserved at one
canonical location and explained in the page:

- Multi-language comparison pages cannot be assigned to a single language
  folder without splitting or duplicating them. They live in `languages/families/`.
- `macos-bsd-chromeos.md` covers four platforms in one page. It stays canonical;
  the platform catalog links all four to it.
- `wsl-and-containers.md` covers WSL and containers in one page. The platform
  catalog links both to it.
- The old `languages/jvm/` folder was an ecosystem name, not a language. Its only
  page moved to `languages/families/`; the JVM ecosystem now lives under
  `libraries/jvm/`.

## Cleanup pass

A review after the move removed the generated navigation layer:

| Removed | Count | Reason |
| --- | --- | --- |
| Per-language summary pages | 153 | Repeated the same sections; the catalog and family pages already route to the canonical page |
| Duplicate language catalog | 1 | Repeated the 153 rows in `indexes/languages.md`; the index is now the only language catalog |
| Generated framework catalog pages | 15 | Duplicated the framework index and its counts; the index is now the only framework catalog |
| Generated library ecosystem pages | 16 | Duplicated the library index; the catalog now lists only the two real collections |
| Platform folder summaries | 15 | Repeated links; folder indexes remain only where they index many pages |
| **Total removed** | **200** | No corpus page affected |

The remaining 7 navigation pages are four category catalogs (libraries,
platforms, application types and engineering), the top-level references page and
the Linux and Windows folder indexes.

## Complete old-to-new map

| Old path | New path |
| --- | --- |
| `references/advanced/architecture.md` | `references/engineering/architecture/advanced-architecture.md` |
| `references/advanced/build-release.md` | `references/engineering/deployment/advanced-build-release.md` |
| `references/advanced/c-cpp.md` | `references/languages/cpp/advanced-c-cpp.md` |
| `references/advanced/databases.md` | `references/engineering/databases/advanced-databases.md` |
| `references/advanced/debugging.md` | `references/engineering/debugging/advanced-debugging.md` |
| `references/advanced/desktop.md` | `references/application-types/desktop/advanced-desktop.md` |
| `references/advanced/dotnet.md` | `references/languages/csharp/advanced-dotnet.md` |
| `references/advanced/go.md` | `references/languages/go/advanced-go.md` |
| `references/advanced/graphics.md` | `references/application-types/games/advanced-graphics.md` |
| `references/advanced/index.md` | `references/engineering/advanced/index.md` |
| `references/advanced/java-kotlin.md` | `references/languages/families/advanced-java-kotlin.md` |
| `references/advanced/javascript-typescript.md` | `references/languages/families/advanced-javascript-typescript.md` |
| `references/advanced/linux-integration.md` | `references/platforms/linux/advanced-linux-integration.md` |
| `references/advanced/mobile.md` | `references/application-types/mobile/advanced-mobile.md` |
| `references/advanced/modernization.md` | `references/engineering/architecture/advanced-modernization.md` |
| `references/advanced/multi-language.md` | `references/languages/families/advanced-multi-language.md` |
| `references/advanced/multimedia.md` | `references/application-types/media/advanced-multimedia.md` |
| `references/advanced/networking.md` | `references/engineering/networking/advanced-networking.md` |
| `references/advanced/other-languages.md` | `references/languages/families/advanced-other-languages.md` |
| `references/advanced/performance.md` | `references/engineering/performance/advanced-performance.md` |
| `references/advanced/plugins.md` | `references/application-types/plugins/advanced-plugins.md` |
| `references/advanced/python.md` | `references/languages/python/advanced-python.md` |
| `references/advanced/rust.md` | `references/languages/rust/advanced-rust.md` |
| `references/advanced/security.md` | `references/engineering/security/advanced-security.md` |
| `references/advanced/web.md` | `references/application-types/web/advanced-web.md` |
| `references/advanced/windows-integration.md` | `references/platforms/windows/advanced-windows-integration.md` |
| `references/ai/agentic-ai-systems.md` | `references/engineering/ai/agentic-ai-systems.md` |
| `references/ai/ml-and-inference.md` | `references/engineering/ai/ml-and-inference.md` |
| `references/application-types/application-catalog.md` | `references/application-types/catalog/application-catalog.md` |
| `references/application-types/browser-extensions-and-plugins.md` | `references/application-types/plugins/browser-extensions-and-plugins.md` |
| `references/application-types/cli-applications.md` | `references/application-types/cli/cli-applications.md` |
| `references/application-types/media-and-system-applications.md` | `references/application-types/media/media-and-system-applications.md` |
| `references/autonomy/debugging-and-rca.md` | `references/engineering/autonomy/debugging-and-rca.md` |
| `references/autonomy/delivery-and-release.md` | `references/engineering/autonomy/delivery-and-release.md` |
| `references/autonomy/implementation.md` | `references/engineering/autonomy/implementation.md` |
| `references/autonomy/index.md` | `references/engineering/autonomy/index.md` |
| `references/autonomy/large-repositories.md` | `references/engineering/autonomy/large-repositories.md` |
| `references/autonomy/repository-intelligence.md` | `references/engineering/autonomy/repository-intelligence.md` |
| `references/autonomy/requirements-and-planning.md` | `references/engineering/autonomy/requirements-and-planning.md` |
| `references/autonomy/review-and-self-correction.md` | `references/engineering/autonomy/review-and-self-correction.md` |
| `references/autonomy/testing-engineering.md` | `references/engineering/autonomy/testing-engineering.md` |
| `references/autonomy/validation-and-generalization.md` | `references/engineering/autonomy/validation-and-generalization.md` |
| `references/backend/apis-and-networking.md` | `references/application-types/backend-services/apis-and-networking.md` |
| `references/backend/distributed-systems.md` | `references/application-types/backend-services/distributed-systems.md` |
| `references/cross-platform/build-and-test-matrix.md` | `references/platforms/cross-platform/build-and-test-matrix.md` |
| `references/cross-platform/strategy-and-abstraction.md` | `references/platforms/cross-platform/strategy-and-abstraction.md` |
| `references/data/data-engineering.md` | `references/engineering/databases/data-engineering.md` |
| `references/data/databases.md` | `references/engineering/databases/databases.md` |
| `references/delivery/ci-cd-and-release.md` | `references/engineering/deployment/ci-cd-and-release.md` |
| `references/delivery/documentation-and-project-management.md` | `references/engineering/project-management/documentation-and-project-management.md` |
| `references/delivery/packaging-and-updates.md` | `references/engineering/deployment/packaging-and-updates.md` |
| `references/design/accessibility-i18n.md` | `references/engineering/design/accessibility-i18n.md` |
| `references/design/ui-ux.md` | `references/engineering/design/ui-ux.md` |
| `references/ecosystems/dotnet.md` | `references/libraries/dotnet/dotnet.md` |
| `references/ecosystems/jvm.md` | `references/libraries/jvm/jvm.md` |
| `references/engineering/api-evolution.md` | `references/engineering/repository/api-evolution.md` |
| `references/engineering/change-workflow.md` | `references/engineering/repository/change-workflow.md` |
| `references/engineering/ci-cd-release.md` | `references/engineering/repository/ci-cd-release.md` |
| `references/engineering/concurrency-memory.md` | `references/engineering/repository/concurrency-memory.md` |
| `references/engineering/dependency-engineering.md` | `references/engineering/repository/dependency-engineering.md` |
| `references/engineering/index.md` | `references/engineering/repository/index.md` |
| `references/engineering/legacy-modernization.md` | `references/engineering/repository/legacy-modernization.md` |
| `references/engineering/observability-reliability.md` | `references/engineering/repository/observability-reliability.md` |
| `references/engineering/performance-engineering.md` | `references/engineering/repository/performance-engineering.md` |
| `references/engineering/real-world-repository-and-application-engineering.md` | `references/engineering/repository/real-world-repository-and-application-engineering.md` |
| `references/engineering/repository-analysis.md` | `references/engineering/repository/repository-analysis.md` |
| `references/engineering/schema-migrations.md` | `references/engineering/repository/schema-migrations.md` |
| `references/engineering/service-architecture.md` | `references/engineering/repository/service-architecture.md` |
| `references/engineering/technical-debt.md` | `references/engineering/repository/technical-debt.md` |
| `references/engineering/testing-architecture.md` | `references/engineering/repository/testing-architecture.md` |
| `references/games/engine-catalog.md` | `references/application-types/games/engine-catalog.md` |
| `references/games/game-development.md` | `references/application-types/games/game-development.md` |
| `references/games/graphics-apis.md` | `references/application-types/games/graphics-apis.md` |
| `references/languages/blockchain.md` | `references/languages/families/blockchain.md` |
| `references/languages/c.md` | `references/languages/c/c.md` |
| `references/languages/cpp.md` | `references/languages/cpp/cpp.md` |
| `references/languages/csharp-dotnet.md` | `references/languages/csharp/csharp-dotnet.md` |
| `references/languages/data-scientific.md` | `references/languages/families/data-scientific.md` |
| `references/languages/embedded-hardware.md` | `references/languages/families/embedded-hardware.md` |
| `references/languages/enterprise-maintenance.md` | `references/languages/families/enterprise-maintenance.md` |
| `references/languages/functional.md` | `references/languages/families/functional.md` |
| `references/languages/go.md` | `references/languages/go/go.md` |
| `references/languages/gpu-and-accelerator.md` | `references/languages/families/gpu-and-accelerator.md` |
| `references/languages/html-css-wasm.md` | `references/languages/families/html-css-wasm.md` |
| `references/languages/interoperability.md` | `references/languages/families/interoperability.md` |
| `references/languages/java-kotlin.md` | `references/languages/families/java-kotlin.md` |
| `references/languages/javascript-typescript.md` | `references/languages/families/javascript-typescript.md` |
| `references/languages/jvm-scala-groovy.md` | `references/languages/families/jvm-scala-groovy.md` |
| `references/languages/language-catalog.md` | `references/languages/catalog/language-catalog.md` |
| `references/languages/legacy-emerging.md` | `references/languages/families/legacy-emerging.md` |
| `references/languages/php-ruby.md` | `references/languages/families/php-ruby.md` |
| `references/languages/python.md` | `references/languages/python/python.md` |
| `references/languages/query-languages.md` | `references/languages/families/query-languages.md` |
| `references/languages/rust-async-and-ffi.md` | `references/languages/rust/rust-async-and-ffi.md` |
| `references/languages/rust-gui.md` | `references/languages/rust/rust-gui.md` |
| `references/languages/rust.md` | `references/languages/rust/rust.md` |
| `references/languages/scripting.md` | `references/languages/families/scripting.md` |
| `references/languages/swift-objective-c.md` | `references/languages/families/swift-objective-c.md` |
| `references/languages/systems-frontier.md` | `references/languages/families/systems-frontier.md` |
| `references/languages/systems-niche.md` | `references/languages/families/systems-niche.md` |
| `references/linux-first/index.md` | `references/platforms/linux/linux-first-index.md` |
| `references/linux-first/linux-abi-libraries.md` | `references/platforms/linux/linux-first-linux-abi-libraries.md` |
| `references/linux-first/linux-debugging-profiling.md` | `references/platforms/linux/linux-first-linux-debugging-profiling.md` |
| `references/linux-first/linux-desktop-runtime.md` | `references/platforms/linux/linux-first-linux-desktop-runtime.md` |
| `references/linux-first/linux-filesystem-security.md` | `references/platforms/linux/linux-first-linux-filesystem-security.md` |
| `references/linux-first/linux-hardware-gpu.md` | `references/platforms/linux/linux-first-linux-hardware-gpu.md` |
| `references/linux-first/linux-native-testing.md` | `references/platforms/linux/linux-first-linux-native-testing.md` |
| `references/linux-first/linux-networking-ipc.md` | `references/platforms/linux/linux-first-linux-networking-ipc.md` |
| `references/linux-first/linux-packaging.md` | `references/platforms/linux/linux-first-linux-packaging.md` |
| `references/linux-first/macos-compatibility.md` | `references/platforms/macos/macos-compatibility.md` |
| `references/linux-first/macos-cross-inspection.md` | `references/platforms/macos/macos-cross-inspection.md` |
| `references/linux-first/windows-compatibility.md` | `references/platforms/windows/windows-compatibility.md` |
| `references/linux-first/windows-cross-build.md` | `references/platforms/windows/windows-cross-build.md` |
| `references/linux-infrastructure/booted-vm-testing.md` | `references/engineering/testing/booted-vm-testing.md` |
| `references/linux-infrastructure/ci-provenance.md` | `references/engineering/deployment/ci-provenance.md` |
| `references/linux-infrastructure/container-runtime-parity.md` | `references/engineering/deployment/container-runtime-parity.md` |
| `references/linux-infrastructure/evidence-model.md` | `references/engineering/method/evidence-model.md` |
| `references/linux-infrastructure/gpu-portability.md` | `references/platforms/linux/gpu-portability.md` |
| `references/linux-infrastructure/index.md` | `references/platforms/linux/infrastructure-index.md` |
| `references/linux-infrastructure/messaging-brokers.md` | `references/engineering/networking/messaging-brokers.md` |
| `references/linux-infrastructure/pki-tls-lifecycle.md` | `references/engineering/security/pki-tls-lifecycle.md` |
| `references/linux-infrastructure/secure-updates.md` | `references/engineering/deployment/secure-updates.md` |
| `references/linux-infrastructure/technical-debt.md` | `references/engineering/project-management/infrastructure-technical-debt.md` |
| `references/linux-production/ci-cd-linux.md` | `references/platforms/linux/production-ci-cd-linux.md` |
| `references/linux-production/deployment-infrastructure.md` | `references/platforms/linux/production-deployment-infrastructure.md` |
| `references/linux-production/desktop-integration.md` | `references/platforms/linux/production-desktop-integration.md` |
| `references/linux-production/distro-compatibility.md` | `references/platforms/linux/production-distro-compatibility.md` |
| `references/linux-production/gpu-presentation.md` | `references/platforms/linux/production-gpu-presentation.md` |
| `references/linux-production/index.md` | `references/platforms/linux/production-index.md` |
| `references/linux-production/packaging-lifecycle.md` | `references/platforms/linux/production-packaging-lifecycle.md` |
| `references/linux-production/performance-profiling.md` | `references/platforms/linux/production-performance-profiling.md` |
| `references/linux-production/release-operations.md` | `references/platforms/linux/production-release-operations.md` |
| `references/linux-production/reliability-recovery.md` | `references/platforms/linux/production-reliability-recovery.md` |
| `references/linux/desktop-frameworks.md` | `references/platforms/linux/desktop-frameworks.md` |
| `references/linux/desktop-integration.md` | `references/platforms/linux/desktop-integration.md` |
| `references/linux/packaging.md` | `references/platforms/linux/packaging.md` |
| `references/method/architecture-selection.md` | `references/engineering/method/architecture-selection.md` |
| `references/method/engineering-workflow.md` | `references/engineering/method/engineering-workflow.md` |
| `references/method/evidence-and-reporting.md` | `references/engineering/method/evidence-and-reporting.md` |
| `references/method/new-project-workflow.md` | `references/engineering/method/new-project-workflow.md` |
| `references/method/repository-analysis.md` | `references/engineering/method/repository-analysis.md` |
| `references/mobile/android.md` | `references/application-types/mobile/android.md` |
| `references/mobile/apple.md` | `references/application-types/mobile/apple.md` |
| `references/mobile/mobile.md` | `references/application-types/mobile/mobile.md` |
| `references/operating-systems/embedded-and-cloud.md` | `references/platforms/embedded-cloud/embedded-and-cloud.md` |
| `references/operating-systems/linux-desktop.md` | `references/platforms/linux/desktop.md` |
| `references/operating-systems/linux-distributions.md` | `references/platforms/linux/distributions.md` |
| `references/operating-systems/linux.md` | `references/platforms/linux/linux.md` |
| `references/operating-systems/macos-bsd-chromeos.md` | `references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md` |
| `references/operating-systems/windows.md` | `references/platforms/windows/windows.md` |
| `references/operating-systems/wsl-and-containers.md` | `references/platforms/wsl-containers/wsl-and-containers.md` |
| `references/production/alerting-incident-response.md` | `references/engineering/production/alerting-incident-response.md` |
| `references/production/application-security.md` | `references/engineering/production/application-security.md` |
| `references/production/build-artifacts-provenance.md` | `references/engineering/production/build-artifacts-provenance.md` |
| `references/production/ci-cd-platforms.md` | `references/engineering/production/ci-cd-platforms.md` |
| `references/production/cross-platform-delivery.md` | `references/engineering/production/cross-platform-delivery.md` |
| `references/production/database-production.md` | `references/engineering/production/database-production.md` |
| `references/production/deployment-strategies.md` | `references/engineering/production/deployment-strategies.md` |
| `references/production/distributed-systems.md` | `references/engineering/production/distributed-systems.md` |
| `references/production/enterprise-maintenance.md` | `references/engineering/production/enterprise-maintenance.md` |
| `references/production/index.md` | `references/engineering/production/index.md` |
| `references/production/supply-chain-security.md` | `references/engineering/production/supply-chain-security.md` |
| `references/production/telemetry-stack.md` | `references/engineering/production/telemetry-stack.md` |
| `references/project-lifecycle/ai-project-execution.md` | `references/engineering/project-lifecycle/ai-project-execution.md` |
| `references/project-lifecycle/application-and-security.md` | `references/engineering/project-lifecycle/application-and-security.md` |
| `references/project-lifecycle/autonomous-execution.md` | `references/engineering/project-lifecycle/autonomous-execution.md` |
| `references/project-lifecycle/cicd-engineering.md` | `references/engineering/project-lifecycle/cicd-engineering.md` |
| `references/project-lifecycle/cross-platform-delivery.md` | `references/engineering/project-lifecycle/cross-platform-delivery.md` |
| `references/project-lifecycle/deployment-and-operations.md` | `references/engineering/project-lifecycle/deployment-and-operations.md` |
| `references/project-lifecycle/index.md` | `references/engineering/project-lifecycle/index.md` |
| `references/project-lifecycle/maintenance-and-dependencies.md` | `references/engineering/project-lifecycle/maintenance-and-dependencies.md` |
| `references/project-lifecycle/observability-and-operations.md` | `references/engineering/project-lifecycle/observability-and-operations.md` |
| `references/project-lifecycle/project-planning.md` | `references/engineering/project-lifecycle/project-planning.md` |
| `references/project-lifecycle/release-engineering.md` | `references/engineering/project-lifecycle/release-engineering.md` |
| `references/project-lifecycle/repository-and-issues.md` | `references/engineering/project-lifecycle/repository-and-issues.md` |
| `references/quality/debugging.md` | `references/engineering/debugging/debugging.md` |
| `references/quality/performance.md` | `references/engineering/performance/performance.md` |
| `references/quality/security.md` | `references/engineering/security/quality-security.md` |
| `references/quality/testing.md` | `references/engineering/testing/testing.md` |
| `references/scale/broker-clusters.md` | `references/engineering/networking/broker-clusters.md` |
| `references/scale/distributed-databases.md` | `references/engineering/databases/distributed-databases.md` |
| `references/scale/evidence-at-scale.md` | `references/engineering/method/evidence-at-scale.md` |
| `references/scale/gpu-presentation-and-readback.md` | `references/platforms/linux/gpu-presentation-and-readback.md` |
| `references/scale/hosted-ci-provenance.md` | `references/engineering/deployment/hosted-ci-provenance.md` |
| `references/scale/index.md` | `references/engineering/operations/scale-index.md` |
| `references/scale/network-reliability.md` | `references/engineering/networking/network-reliability.md` |
| `references/scale/observability-and-incidents.md` | `references/engineering/operations/observability-and-incidents.md` |
| `references/scale/reliability-engineering.md` | `references/engineering/operations/reliability-engineering.md` |
| `references/security/ai-agent-security.md` | `references/engineering/security/ai-agent-security.md` |
| `references/security/application-security.md` | `references/engineering/security/application-security.md` |
| `references/security/incident-response-and-recovery.md` | `references/engineering/security/incident-response-and-recovery.md` |
| `references/security/index.md` | `references/engineering/security/index.md` |
| `references/security/infrastructure-and-supply-chain-security.md` | `references/engineering/security/infrastructure-and-supply-chain-security.md` |
| `references/security/privacy-engineering.md` | `references/engineering/security/privacy-engineering.md` |
| `references/security/software-quality-and-adversarial-testing.md` | `references/engineering/security/software-quality-and-adversarial-testing.md` |
| `references/tooling/build-systems.md` | `references/engineering/tooling/build-systems.md` |
| `references/tooling/compilers-and-linking.md` | `references/engineering/tooling/compilers-and-linking.md` |
| `references/tooling/editors-and-toolchains.md` | `references/engineering/tooling/editors-and-toolchains.md` |
| `references/tooling/runtimes-and-compilers.md` | `references/engineering/tooling/runtimes-and-compilers.md` |
| `references/web/backend.md` | `references/application-types/web/backend.md` |
| `references/web/component-languages.md` | `references/application-types/web/component-languages.md` |
| `references/web/frameworks.md` | `references/application-types/web/frameworks.md` |
| `references/web/frontend.md` | `references/application-types/web/frontend.md` |
| `references/windows/application-frameworks.md` | `references/platforms/windows/application-frameworks.md` |
| `references/windows/packaging-distribution.md` | `references/platforms/windows/packaging-distribution.md` |

## Preservation checks

- All 205 original paths resolved before moving; every target was absent.
- Every moved file retains its frontmatter fields; only `topic` changed.
- Relative links were rewritten through the old-to-new map, including index
  pages that used sibling links.
- Full-path references in `SKILL.md`, indexes, templates, research and category
  pages were rewritten.
- No duplicate body hashes were found in the new tree.
- No empty technology folders and no `other-*` folders remain.
- External source URLs and verification dates were not changed.

## Remote edition

The active pin, layout and file size are recorded in
`remote-edition/pin.json`. At the time of this migration the remote skill uses
the published legacy layout; all 184 paths were verified against that commit's
GitHub tree. It does not point at a 404 path today.

The new technology-first layout is not on the published commit. The switch must
happen only after the reorganization is pushed. The exact commands, the
post-upload HTTP 200 checks and the rollback are in
[`remote-edition/README.md`](remote-edition/README.md). The builder checks all
184 paths at the new commit and refuses to write on a missing path.

This is the only pending external step for the public payload. It is blocked by
the instruction not to commit or push, not by a path defect.

## Git state

No commit, push or publish was performed.

| Git state | Count |
| --- | --- |
| Tracked reference pages deleted | 205 |
| Tracked files modified outside `references/` | 47 |
| Untracked reference files (205 corpus + 7 navigation) | 212 |
| Untracked root files (`INDEX.md`, `DASHBOARD.md`, `MIGRATION.md`, `manifest.yaml`) | 4 |
| Untracked remote tooling (`remote-edition/rebuild.mjs`, `remote-edition/pin.json`) | 2 |
| Total working-tree entries | 470 |
| HEAD | `53ac4c3` (unchanged) |
