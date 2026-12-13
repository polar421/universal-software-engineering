---
title: "Technology coverage dashboard"
topic: "dashboard"
scope: "Actual counts and coverage states after removing generated navigation pages"
status: verified
last_verified: 2026-12-13
confidence: high
sources: []
related:
  - INDEX.md
  - manifest.yaml
---

# Technology coverage dashboard

Counts come from the reorganized tree and the existing indexes. **Documented**
means a dedicated corpus page; **partially documented** means a substantial
section inside a multi-language or grouped page; **referenced** means a catalog
entry only, with no independent validation. None of these labels means the
technology was tested for your project.

| Area | Count | Entry point |
| --- | --- | --- |
| Corpus pages | 205 | [Complete index](INDEX.md) |
| Navigation pages | 7 | [References](references/README.md) |
| Language folders | 8 | [Language index](indexes/languages.md) |
| Languages catalogued | 153 | [Language index](indexes/languages.md) |
| Framework/library entries | 130 | [Framework and library index](indexes/frameworks.md) |
| Library folders | 2 | [Libraries](references/libraries/README.md) |
| Platform folders | 7 | [Platforms](references/platforms/README.md) |
| Application-type folders | 9 | [Application types](references/application-types/README.md) |
| Engineering folders | 19 | [Engineering](references/engineering/README.md) |
| Development tool entries | 94 | [Tool index](indexes/tools.md) |
| Remote edition paths | 184 | [`pin.json`](remote-edition/pin.json) |

## Languages by coverage

| State | Count | Meaning |
| --- | --- | --- |
| Documented | 11 | Dedicated reference page |
| Partially documented | 131 | Family page with a substantial section |
| Referenced | 11 | Catalog summary only |
| Missing from the catalog | 0 | Every indexed language has one canonical page |

Six languages have a dedicated folder: C, C++, C#, Go, Python and Rust. The
other 147 languages are reached from the catalog or a family page; they do not
have a generated summary page.

## Frameworks and libraries

| Collection | Count | Detail |
| --- | --- | --- |
| Framework and library entries | 130 | One row per entry in [the index](indexes/frameworks.md) |
| Library folders | 2 | [.NET](references/libraries/dotnet/dotnet.md) and [JVM](references/libraries/jvm/jvm.md) |

Framework and library guidance is owned by the canonical language or application
page. There is no page per technology in this category.

## Platforms

| Platform | Canonical page | Coverage state |
| --- | --- | --- |
| Linux | [Linux](references/platforms/linux/linux.md) | Documented |
| Windows | [Windows](references/platforms/windows/windows.md) | Documented |
| macOS | [macOS compatibility](references/platforms/macos/macos-compatibility.md) | Partial (no system-model page) |
| Android | [Android](references/application-types/mobile/android.md) | Documented (application page) |
| iOS / iPadOS | [Apple platforms](references/application-types/mobile/apple.md) | Partial (Apple page) |
| FreeBSD / OpenBSD / NetBSD | [macOS, BSD and ChromeOS](references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md) | Partial (grouped page) |
| ChromeOS | [macOS, BSD and ChromeOS](references/platforms/macos-bsd-chromeos/macos-bsd-chromeos.md) | Partial (grouped page) |
| Embedded Linux / Raspberry Pi | [Embedded and cloud](references/platforms/embedded-cloud/embedded-and-cloud.md) | Partial (embedded/cloud page) |
| WSL / containers | [WSL and containers](references/platforms/wsl-containers/wsl-and-containers.md) | Documented (grouped page) |
| Cross-platform UI | [Cross-platform strategy](references/platforms/cross-platform/strategy-and-abstraction.md) | Documented |

## Tools

The corpus indexes the following development-tool categories:

| Tool category | Entries |
| --- | --- |
| Build and dependency | 20 |
| Compilers and linkers | 8 |
| Debugging | 18 |
| Testing | 12 |
| Packaging and release | 15 |
| CI and infrastructure | 8 |
| Editors and developer tools | 13 |
| **Total indexed tool entries** | **94** |

Full table: [Tool index](indexes/tools.md). Counts are catalog entries, not tested
combinations.

## Missing or incomplete documentation

| Area | Gap | Status |
| --- | --- | --- |
| macOS | No macOS-only system-model page; compatibility pages plus the grouped macOS/BSD/ChromeOS page | Partial |
| BSD and ChromeOS | One grouped page covers FreeBSD, OpenBSD, NetBSD and ChromeOS | Partial |
| Raspberry Pi | Mentioned in the embedded/cloud page; no Raspberry Pi-specific page | Partial |
| Languages marked `C` | Catalog summary only; no dedicated page | Referenced |
| Frameworks marked `G` | Grouped in a comparison page; no standalone page | Partial |
| Apple, Dart and WebAssembly libraries | No separately catalogued library entries; language and platform pages cover them | Partial |
| Remote retrieval | Active pin and layout in [`pin.json`](remote-edition/pin.json); all 184 paths checked by `--verify` | Checked |
| Tested support | No technology is claimed tested merely because it is documented | Not claimed |

## Navigation cleanup

The cleanup removed 200 generated navigation pages: all 153 per-language
summaries, the 153-row duplicate language catalog, 15 framework catalog pages,
all 16 library ecosystem pages and 15 platform folder summaries. It kept six
language folders, two library folders and seven platform folders because they
hold real pages. Seven navigation pages remain: four category catalogs, the
top-level references page and the Linux and Windows folder indexes. No corpus
page was deleted or rewritten.
