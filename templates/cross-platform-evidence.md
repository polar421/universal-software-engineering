---
title: "Template: cross-platform evidence record"
topic: "templates/cross-platform-evidence"
scope: "A fill-in record that separates documented, statically validated, cross-compiled, hosted-tested and natively executed claims"
status: verified
last_verified: 2026-12-05
confidence: high
sources: []
related:
  - references/platforms/linux/linux-first-index.md
  - references/engineering/method/evidence-and-reporting.md
  - evaluations/phase-7/suite.md
---

# Cross-platform evidence record

Copy this template into a release or port review. Delete rows that do not
apply; never delete the evidence-class column.

## Target matrix

| Target | OS/version | Arch | Toolchain | Artifact | Evidence class | Command/run ID | Result | Not tested |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Linux host |  | x86_64 |  |  | natively executed |  |  |  |
| Linux distro container |  | x86_64 |  |  | containerised distro |  |  |  |
| Linux installed distro |  | x86_64 |  |  | natively executed |  |  |  |
| Windows |  | x86_64 | MSVC/MinGW/Go | PE | cross-compiled |  |  |  |
| Windows under Wine |  | x86_64 | Wine version | PE | compatibility layer |  |  |  |
| Windows runner |  | x86_64 |  | PE | hosted-tested |  |  |  |
| macOS Apple Silicon |  | arm64 |  | Mach-O/.app | cross-compiled/static |  |  |  |
| macOS Intel |  | x86_64 |  | Mach-O/.app | cross-compiled/static |  |  |  |
| macOS runner |  | arm64 |  | .app | hosted-tested |  |  |  |

Evidence classes:

- **documented** — API/behaviour described; no artifact.
- **statically validated** — manifest/header/config parsed; no process.
- **cross-compiled** — foreign binary emitted; not loaded.
- **compatibility layer** — Wine executed a PE; not Windows.
- **hosted-tested** — a CI runner ran the job; include URL.
- **natively executed** — process ran on the target OS/kernel.
- **containerised distro** — another distro's userspace on the host kernel.

## Claim table

| Claim | Class | Evidence | Proves | Does not prove |
| --- | --- | --- | --- | --- |
| Linux ELF runs | natively executed |  |  | other distros, GPU, install |
| Debian payload runs | containerised distro |  |  | Debian systemd/package install |
| Windows PE shape | cross-compiled |  |  | Windows loader/SCM/ACL |
| Windows selftest | compatibility layer |  |  | native Windows |
| macOS Mach-O | cross-compiled/static |  |  | dyld/framework/Gatekeeper |
| macOS signed app | natively executed |  |  | other Macs/versions |
| CI passes | hosted-tested |  |  | local package install |

## Commands and observations

```text
# Linux
file ...
readelf ...
systemd-analyze verify ...
busctl ...
wayland-info ...
bwrap ...

# Windows
x86_64-w64-mingw32-gcc ... / GOOS=windows ...
file ...exe
llvm-objdump -p ...exe
wine ...exe -selftest

# macOS
GOOS=darwin GOARCH=arm64 ...
file ...
llvm-objdump --macho --private-headers ...
codesign --verify ...        # only on macOS
notarytool ...                # only on macOS
```

## Unsupported dimensions

| Dimension | Value | Reason |
| --- | ---: | --- |
| native Windows | 0 | no Windows host/runner |
| native macOS | 0 | no Mac/runner |
| hosted-tested | 0 | workflow not executed |
| real GPU | 0 | no presentation path |
| installed package | 0 | extraction only |
| signed/notarized | 0 | no credentials |

## Sign-off

- Reviewer:
- Commit:
- Host images/toolchains:
- Date:
- Remaining risk:
