---
title: "Legacy and emerging languages: Object Pascal, COBOL, APL, Forth, Smalltalk and newcomers"
topic: "languages/families/legacy-emerging"
scope: "How to work with long-lived niche languages and judge whether an emerging language is ready"
status: researched
last_verified: 2026-12-04
confidence: medium
sources:
  - https://docwiki.embarcadero.com/RADStudio/en/Main_Page
  - https://www.freepascal.org/docs.html
  - https://gnucobol.sourceforge.io/
  - https://www.ibm.com/docs/en/cobol-zos
  - https://docs.dyalog.com/
  - https://www.jsoftware.com/
  - https://forth-standard.org/
  - https://gforth.org/
  - https://pharo.org/documentation
  - https://docs.modular.com/mojo/
  - https://hylo-lang.org/
  - https://ballerina.io/learn/
related:
  - references/languages/families/systems-niche.md
  - references/languages/families/functional.md
  - references/engineering/method/repository-analysis.md
  - references/engineering/method/architecture-selection.md
---

# Legacy and emerging languages

Most software is not written in the language with the best current tooling. It
is written in the language the organisation had, the vendor supplied, or the
domain required years ago. This page covers languages that are still earning
money in production but are outside the mainstream, plus a small set of
newcomers that appear in architecture discussions before they have a track
record. The engineering skill is the same in both directions: judge by
maintenance cost, interop and exit risk, not by age or novelty.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Keep, extend, migrate or replace](#keep-extend-migrate-or-replace)
- [Delphi and Object Pascal](#delphi-and-object-pascal)
- [Visual Basic 6 and classic Windows desktop](#visual-basic-6-and-classic-windows-desktop)
- [COBOL](#cobol)
- [APL, J and K](#apl-j-and-k)
- [Forth](#forth)
- [Smalltalk](#smalltalk)
- [Emerging languages](#emerging-languages)
- [Status and readiness](#status-and-readiness)
- [Interop and migration](#interop-and-migration)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- You have to change a Delphi, COBOL, APL, Forth or Smalltalk system and need
  the build, test and interop basics before touching it.
- A migration proposal says "rewrite it in a modern language" and you need to
  estimate what that actually costs.
- Someone proposes an emerging language for a production service and you need a
  readiness checklist rather than an opinion.
- You need to choose between preserving a niche system, wrapping it, or
  replacing it.
- For compiled systems languages with active ecosystems, read
  `references/languages/families/systems-niche.md`; for the functional family, read
  `references/languages/families/functional.md`.

## Keep, extend, migrate or replace

| Situation | Default | Why |
| --- | --- | --- |
| System works, change is local, vendor support exists | Extend in place | A rewrite replaces working behaviour with unproven behaviour |
| System works, no one can build it | First restore the build and a test harness | You cannot safely change what you cannot reproduce |
| Business rules are the value, UI/transport are dated | Wrap the core behind an API, replace the edges | Preserves tested logic and limits blast radius |
| Vendor is gone, hardware is disappearing, hiring is impossible | Planned migration with a parallel-run period | Risk is now existential, but a big-bang rewrite still fails often |
| Language is experimental, product is not | Do not adopt for the core | Novelty is not a maintenance plan |

A migration is a product decision with an engineering component, not an
engineering decision with a product excuse. Estimate the data migration, the
behavioural parity tests, the parallel run and the rollback, not just the
rewrite.

## Delphi and Object Pascal

Delphi is a commercial RAD environment built on Object Pascal. Free Pascal
(FPC) and Lazarus provide an open-source compiler and IDE with substantial
compatibility. The language is statically typed, class-based, with properties,
events, generics, interfaces and reference-counted strings.

```pascal
program Hello;

{$mode objfpc}{$H+}

uses
  SysUtils;

type
  TGreeter = class
  private
    FName: string;
  public
    constructor Create(const AName: string);
    function Message: string;
    property Name: string read FName;
  end;

constructor TGreeter.Create(const AName: string);
begin
  inherited Create;
  FName := AName;
end;

function TGreeter.Message: string;
begin
  Result := 'Hello, ' + FName;
end;

var
  Greeter: TGreeter;
begin
  Greeter := TGreeter.Create('world');
  try
    WriteLn(Greeter.Message);
  finally
    Greeter.Free;
  end;
end.
```

```bash
fpc hello.pas              # Free Pascal, produces hello
fpc -Tlinux hello.pas      # explicit target
fpc -Twin64 hello.pas      # cross-compile when the target units are installed
lazbuild project.lpi       # Lazarus project build
```

Delphi itself builds through MSBuild and the IDE:

```bat
msbuild Project1.dproj /p:Config=Release /p:Platform=Win64
```

VCL is the Windows-native widget set; FireMonkey (FMX) targets Windows, macOS,
iOS and Android with a custom-drawn UI. The two are not interchangeable: a VCL
form is not portable to FMX without redesign, and FMX rendering behaves
differently from native controls.

Interop is pragmatic: `external` declarations bind to C-ABI shared libraries,
COM is available on Windows, and `TBytes`/`PChar` cross the boundary. Strings
are not C strings; convert explicitly and define who owns the buffer. Memory is
managed by the runtime for objects (with `Free`/`try..finally` in classic code),
so passing object references to C requires a stable lifetime and usually a
handle or a copied buffer.

Risks specific to Delphi: commercial licensing and renewal costs, component
vendors that disappear, 32-bit to 64-bit and Unicode migrations that change
string and pointer sizes, and a shrinking hiring pool. Free Pascal reduces the
licensing risk but does not guarantee source compatibility with newer Delphi
language features.

## Visual Basic 6 and classic Windows desktop

Visual Basic 6 (VB6) is a Windows-only, 32-bit RAD environment built around
forms, COM/ActiveX components and ADO data access. The IDE and runtime are
unsupported, but large line-of-business applications still run on Windows desktops
and terminal servers.

Maintenance rules:

- Inventory `.vbp` project files, `.frm`/`.bas`/`.cls` sources, `.ocx`/`.dll`
  dependencies and the VB6 runtime installer. These are build inputs, not
  disposable artefacts.
- Pin the runtime and third-party controls; a missing OCX registration produces
  cryptic “class not registered” failures at startup.
- Keep a Windows VM or supported build host with the IDE, because the compiler is
  not reproducible on modern CI. Capture the build output and installer.
- Test on the exact Windows version and DPI setting; VB6 forms do not scale like
  modern UI toolkits.
- Replace ADO connection strings and inline SQL with parameterised queries before
  exposing the app to new data sources.
- Treat ActiveX controls as a security boundary; many are unmaintained and run
  in-process with the user's privileges.

Migration path: extract business rules and data access into a tested service or
library, then rebuild the UI in VB.NET/WinForms, C#/WPF or a web frontend. A
line-by-line VB6-to-VB.NET port often carries the same global state and UI
coupling; use characterisation tests and a strangler sequence instead. There is
no credible cross-platform VB6 runtime, so do not promise Linux or macOS support.

## COBOL

COBOL is still the transaction language of large financial and insurance
systems. The important mental shift is that it is record-oriented and designed
for batch and transaction processing, not general-purpose computing.

```cobol
       IDENTIFICATION DIVISION.
       PROGRAM-ID. HELLO.

       ENVIRONMENT DIVISION.
       CONFIGURATION SECTION.
       SOURCE-COMPUTER. LINUX.
       OBJECT-COMPUTER. LINUX.

       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01 WS-NAME     PIC X(20) VALUE "WORLD".
       01 WS-GREETING PIC X(40).

       PROCEDURE DIVISION.
           STRING "HELLO, " DELIMITED BY SIZE
                  WS-NAME   DELIMITED BY SPACE
                  "!"       DELIMITED BY SIZE
             INTO WS-GREETING
           END-STRING
           DISPLAY FUNCTION TRIM(WS-GREETING)
           STOP RUN.
```

```bash
cobc -x -free hello.cob -o hello    # GnuCOBOL, free-format source
./hello
cobc --version
```

Fixed-format source puts code in columns 8–72 and the indicator in column 7;
`-free` relaxes that. Mixing the two in one file produces confusing syntax
errors, so check the source format before editing. Copybooks (`COPY member.`)
are the shared-data mechanism and should be treated as an interface: changing a
copybook changes every program that includes it.

Numeric fields are declared with `PIC` and optional `USAGE`:
`PIC 9(7)V99 COMP-3` is a packed-decimal value with seven integer and two
decimal digits. Binary (`COMP`) and packed-decimal fields have different
rounding and overflow behaviour; do not change `USAGE` without checking every
consumer.

Interop options, in order of preference:

1. **Files and queues** with a documented record layout. Simple, decoupled, and
   easy to validate.
2. **C ABI calls** (`CALL "name" USING BY REFERENCE`) to a shared library.
   Agree on numeric representations and character encoding first.
3. **Transaction monitors** (CICS/IMS) and message queues, if the system already
   uses them.
4. **Database access** through the site's precompiler or SQL interface.

Modernisation that works: expose the tested COBOL program as a service behind a
thin adapter, keep the copybooks authoritative, and migrate one business
capability at a time with parity tests against recorded transactions. A
big-bang rewrite of a 30-year-old rule engine usually rediscovers the rules
during production incidents.

## APL, J and K

APL-family languages operate on whole arrays with a very compact notation.
They are used in finance, actuarial work and analytics, where the array
transformation is the domain.

```apl
      ⍝ Sum of squares of the first ten integers
      +/ (⍳10) * 2
385
```

APL evaluates right to left, so `2 × 3 + 4` is `2 × (3 + 4)`, not `(2 × 3) + 4`.
Most APL code is written with Unicode symbols; typing and reading it requires an
input method or a specialised editor. Dyalog APL is the main commercial
implementation, with a documented scripting interface; check the installed
launcher and the `⎕IO`/`⎕ML` settings, because they change indexing and
behaviour.

J uses ASCII digraphs instead of APL symbols:

```bash
jconsole
   +/ *: i. 10
285
```

K is the language of kdb+/q, a commercial columnar database used for
high-frequency financial data. q adds SQL-like queries over tables. These
systems are fast and expensive; the lock-in is the vendor, the data format and
the small talent pool, not the syntax.

Use APL-family languages when the core problem is array transformation and the
team already has the skill. Do not choose them for a general web service or a
team that will need to hire replacements next quarter.

## Forth

Forth is a stack language: words operate on a data stack, and definitions extend
the language. It is used in firmware, boot loaders and small control systems
where a full runtime is too large.

```forth
: square ( n -- n^2 ) dup * ;
: sum-squares ( n -- sum ) 0 swap 1+ 1 ?do i square + loop ;

5 sum-squares .   \ prints 55
```

```bash
gforth script.fs
gforth -e ': hello ." hello" cr ; hello bye'
```

The stack comment `( n -- n^2 )` is not decoration; it is the type signature and
the only practical documentation for a non-trivial word. Forth rewards small,
tested words and punishes clever stack manipulation. There is no memory safety
and no standard module system; large Forth systems depend on disciplined
conventions. Use it for constrained firmware or when extending an existing
Forth-based system, not as a general application language.

## Smalltalk

Smalltalk is a live, image-based environment: objects persist in an image, code
is edited in the running system, and the debugger can change a method mid-stack.
Pharo is the actively developed open-source implementation.

```smalltalk
| greeter |
greeter := 'world'.
Transcript showln: 'Hello, ', greeter.
```

```bash
pharo --version
pharo Pharo.image eval "Transcript showln: 'hello'"
```

The image is both the development environment and the deployment artifact, which
is powerful and unfamiliar. Version control tracks `.st` file exports or a
tonel repository, not the image alone. Seaside is a mature web framework;
Glamorous Toolkit is used for exploratory development and data analysis.

Smalltalk is a good fit for domain modelling, rapid feedback and systems that
benefit from live inspection. It is a poor fit when the deployment platform
expects a conventional binary, when the team needs a large pool of hires, or
when the build must be reproducible from source on a standard CI runner.

## Emerging languages

Emerging languages are not a category with shared properties; each has a
different maturity path. Judge them on the checklist in the next section, not on
the quality of the landing page.

**Mojo** is a Python-superset language from Modular aimed at high-performance
AI kernels and systems code, with ownership and strong typing features. It is
evolving quickly; the standard library, licensing and compatibility guarantees
have changed during its life. Check the current licence and status before
depending on it.

**Vale** is a systems language designed around memory safety without a garbage
collector, using generational references. It has an active design but a small
ecosystem; treat it as research-grade for production decisions.

**Hylo** (formerly Val) explores mutable value semantics and ownership without
lifetimes. It has a clear design and a small community; it is not a drop-in
replacement for C++ or Rust today.

**Jai** is a game-development-oriented systems language by Jonathan Blow. It has
been demonstrated extensively but is not publicly released; do not plan a
product around it, and do not cite its features as available.

**Ballerina** is an integration language with network-aware types, sequence
diagrams and built-in support for HTTP, gRPC and messaging. It is a real
product with tooling (`bal new`, `bal run`, `bal build`, `bal test`) and a
narrow but coherent use case: integration services where the contract and the
data flow are the design.

## Status and readiness

| Language | Status | Production use today | Main risk |
| --- | --- | --- | --- |
| Delphi / Object Pascal | Commercial, maintained; FPC/Lazarus open source | Yes, especially Windows desktop and vertical apps | Licensing, hiring, component ecosystem |
| COBOL | Maintained on IBM and GnuCOBOL | Yes, core transaction/batch systems | Skills, tooling age, change cost |
| APL (Dyalog) | Commercial, maintained | Yes, finance and analytics | Licensing, niche talent, notation |
| J | Open source, maintained | Niche | Small community |
| K/q | Commercial | Yes, financial data | Vendor and cost lock-in |
| Forth | Standardised, niche | Firmware and embedded | Safety, tooling, staffing |
| Smalltalk (Pharo) | Open source, active | Niche business systems | Image deployment, hiring |
| Mojo | Evolving | Early adopters | Changing language, licence, compatibility |
| Vale | Experimental | No | No ecosystem |
| Hylo | Experimental | No | No ecosystem |
| Jai | Closed beta | No public availability | Unavailable, unsupported |
| Ballerina | Maintained | Integration projects | Narrow ecosystem |

"Experimental" is not an insult. It means the language has not yet demonstrated
the stability, library coverage and support lifetime that a production system
needs. Using it for a prototype is reasonable; using it for payroll is not.

## Interop and migration

| Boundary | Practical approach | What to verify |
| --- | --- | --- |
| Legacy app to new service | Strangler facade over the old entry points | Same inputs produce the same outputs, including error cases |
| COBOL to JSON/HTTP | Adapter with copybook-derived schema | Numeric precision, encoding, record delimiters |
| Delphi to .NET/Rust | C-ABI DLL or local HTTP service | Calling convention, string ownership, exception mapping |
| APL to a data pipeline | Export to CSV/Parquet or call the vendor API | Index origin, null handling, numeric precision |
| Smalltalk to web | Seaside or a REST adapter | Image persistence, session affinity |
| Emerging language to existing system | Process boundary first, FFI later | Error handling, memory ownership, build reproducibility |

Migration patterns that reduce risk:

1. **Record real traffic** and replay it against the new implementation.
2. **Run both implementations in parallel** and compare outputs, not just
   status codes.
3. **Move data first, then reads, then writes.** A read-only shadow is the
   cheapest way to find semantic differences.
4. **Keep a reversible path** until the new system has survived a full business
   cycle, including month-end and incident conditions.
5. **Delete the old path only when the new one has an owner, a runbook and a
   rollback.**

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Delphi build fails after an IDE upgrade | Component packages or compiler version mismatch | Rebuild packages in the same IDE version; pin the compiler |
| Delphi app crashes at a DLL boundary | String/record layout mismatch or wrong calling convention | Use a C-ABI boundary, explicit types, documented ownership |
| COBOL program reads garbage numbers | `USAGE` mismatch or copybook version skew | Compare copybooks and byte layout; add a record-validation step |
| COBOL changes break another program | Shared copybook edited without impact analysis | Treat copybooks as versioned interfaces; search all `COPY` users |
| APL result off by one | `⎕IO` is 0 in one workspace and 1 in another | Set `⎕IO` explicitly at startup; test both conventions |
| Forth stack underflow in production | No stack-effect checking | Write stack comments, unit-test words, use a checked build |
| Smalltalk image behaves differently after deploy | Code changed in the image but not exported to source control | Export to the repository, build the image from source |
| Mojo code stops compiling after an update | Language/stdlib churn | Pin the toolchain version; isolate behind a service boundary |
| Migration parity tests pass but users see differences | Tests cover the happy path only | Add recorded real traffic and error-path cases |

## Verification

```bash
# Object Pascal
fpc -iV                                   # compiler version
fpc -vw hello.pas                         # warnings visible
lazbuild --version

# COBOL
cobc --version
cobc -x -free hello.cob -o hello && ./hello

# APL / J
# Use the vendor-documented launcher; confirm the interpreter version and ⎕IO.
jconsole                                  # interactive; +/ *: i. 10 -> 285

# Forth
gforth --version

# Smalltalk
pharo --version

# Ballerina
bal version
```

For any of these systems, the decisive verification is a **business transaction
replay**, not a smoke test. Capture a representative input, run it through the
old and new paths, and diff the outputs including rounding, timestamps and error
messages. That is the only evidence that a migration preserved behaviour.

## Sources

- Embarcadero DocWiki and Free Pascal documentation.
- GnuCOBOL documentation and IBM Enterprise COBOL documentation.
- Dyalog documentation and J documentation.
- Forth standard and Gforth documentation.
- Pharo documentation.
- Modular Mojo documentation, Hylo documentation, Ballerina documentation.

The emerging-language entries are marked `confidence: medium` on purpose: their
status changes faster than this page can track, and no claim here should be used
without checking the project's current release and licence.

## Related

- `references/languages/families/systems-niche.md` — Zig, D, Odin, Nim, Ada and other
  compiled alternatives with active toolchains.
- `references/languages/families/functional.md` — the functional family, including
  languages sometimes grouped with the newcomers.
- `references/engineering/method/repository-analysis.md` — how to reconstruct a build and
  understand an unfamiliar legacy codebase.
- `references/engineering/method/architecture-selection.md` — migration strategy and
  architecture decisions under constraint.
