---
title: "Reverse engineering: binary inspection and evidence boundaries"
topic: "engineering/reverse-engineering/reverse-engineering"
scope: "How to inspect binaries lawfully and reproducibly for interoperability, maintenance and defensive analysis, while separating observation from inference"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://refspecs.linuxfoundation.org/elf/elf.pdf
  - https://learn.microsoft.com/en-us/windows/win32/debug/pe-format
  - https://llvm.org/docs/CommandGuide/llvm-objdump.html
  - https://sourceware.org/gdb/current/onlinedocs/gdb/
  - https://ghidra.re/
  - https://developer.apple.com/documentation/apple-silicon/building-a-universal-macos-binary
related:
  - references/engineering/debugging/advanced-debugging.md
  - references/engineering/tooling/compilers-and-linking.md
  - references/platforms/linux/linux-first-linux-abi-libraries.md
---

# Reverse engineering

Reverse engineering is the practice of recovering behaviour and structure from a binary when source, symbols or documentation are unavailable or insufficient. It is legitimate for interoperability, security review, incident response, legacy maintenance and education on systems you own or are authorized to examine. It is not a licence to bypass access controls, copy protected code or attack someone else's system.

This page covers lawful binary inspection and the evidence discipline around it. It does not cover exploit development, DRM circumvention, malware creation or techniques for evading authorization.

## When to use this page

- A third-party library crashes and you need to identify the failing component without source.
- You must document a file format or ABI for interoperability with permission.
- You are reviewing a binary you built or ship, checking hardening, symbols or dependencies.
- You are performing defensive malware analysis in an isolated laboratory.
- You need to explain a reverse-engineering finding in a reproducible report.
- Do not use this page for source-level debugging; read `references/engineering/debugging/advanced-debugging.md` first.

## Legal and ethical boundary

Before opening a binary, establish:

1. **Authorization.** Do you own the system, or do you have written permission from the owner? A licence may permit interoperability analysis but prohibit copying or circumvention.
2. **Purpose.** Interoperability, security review, recovery of your own artifact or incident response are different from extracting a competitor's algorithm or removing a licence check.
3. **Applicable law.** Anti-circumvention, copyright, contract, privacy and export rules vary by jurisdiction. Consult qualified counsel when the answer matters; this page is not legal advice.
4. **Scope.** Which files, versions, accounts and networks are in scope? Record the authorization reference.
5. **Handling.** Malware and untrusted binaries belong in an isolated lab, not on a workstation with credentials or production network access.

Stop when the work requires bypassing a technical protection measure, accessing data you are not authorized to see, or using another party's system without permission. A legitimate interoperability goal does not authorize those acts.

## The model

A native binary is a container with layers:

| Layer | What it tells you | Where to look |
| --- | --- | --- |
| Container format | Architecture, entry point, sections, loadable segments | ELF header/program headers; PE optional header/section table; Mach-O load commands |
| Metadata | Symbols, imports, exports, relocations, debug info | Symbol table, dynamic table, import/export directories, DWARF/PDB |
| Code | Instructions, functions, control flow, constants | Disassembler and decompiler |
| Data | Strings, tables, initializers, configuration | Section contents and cross-references |
| Runtime | Loaded modules, memory maps, syscalls, API calls | Debugger, tracing, sandbox telemetry |

Static analysis reads the file without running it. Dynamic analysis observes a running process. Neither is automatically more trustworthy: static analysis can miss code generated at run time, and dynamic analysis can miss branches that the observed execution did not take. A finding is strongest when both agree.

Symbols are a convenience, not a requirement. Stripped binaries still contain imports, strings, exception metadata, relocation information and recognizable library code. Decompiler output is a hypothesis about source-like structure, not the original source. Treat every recovered name and type as inferred until evidence supports it.

## Working knowledge

### Triage without executing

Start with immutable facts. Record the SHA-256 hash and file size before analysis, and keep the original read-only.

```bash
sha256sum sample.bin
file sample.bin
readelf -h sample.bin          # ELF header, architecture, entry point
readelf -l sample.bin          # segments and load addresses
readelf -S sample.bin          # sections
readelf -d sample.bin          # dynamic dependencies and tags
readelf -sW sample.bin         # symbols, if present
readelf -rW sample.bin         # relocations
```

For a PE file, use the documented headers and import/export tables:

```powershell
dumpbin /headers sample.exe
dumpbin /imports sample.exe
dumpbin /exports sample.dll
```

`llvm-objdump` and GNU `objdump` can inspect several formats without running the file. Use the tool that matches the target format and record its version.

Do not run `ldd` on an untrusted binary as a safety check; on some systems it can execute code from the binary. Use static dependency inspection first. If you must run the sample, do it in a disposable, network-isolated environment.

### ELF, PE and Mach-O differences

- **ELF** (Linux, BSD, embedded) uses program headers for loading and section headers for linking/debugging. `PT_LOAD`, `PT_DYNAMIC`, `PT_INTERP` and the dynamic symbol table explain how the process starts and resolves libraries.
- **PE/COFF** (Windows) uses sections such as `.text`, `.rdata`, `.data` and `.pdata`, plus an import directory and an export directory. The optional header records the image base, entry point, subsystem and DLL characteristics.
- **Mach-O** (Apple platforms) uses load commands for segments, dynamic linking and code signing. Universal ("fat") files contain several architectures; inspect each slice separately and do not assume one binary means one architecture.

The same source can produce very different binaries because of compiler flags, optimization level, static versus dynamic linking, exception model, stack protector, control-flow integrity and LTO. Record the build configuration when you have it; without it, do not over-interpret small code differences.

### Disassembly and function recovery

A disassembler converts bytes to instructions. It does not know the original function boundaries. Start from known entry points, exported functions, imports, exception tables and call references, then expand.

- Distinguish direct calls from indirect calls, tail calls and jump tables.
- Use cross-references to find string and constant usage.
- Treat alignment padding and embedded data as data, not instructions.
- Check calling conventions and argument registers for the target ABI.
- In optimized code, variables may be split, reordered or optimized away.
- In C++, name mangling and virtual tables reveal class relationships; use the platform's demangler rather than guessing.
- A decompiler's variable names, types and control-flow reconstruction are suggestions. Verify against the assembly and runtime behavior.

### Dynamic analysis

Dynamic analysis answers what a process actually did on a given input. It is not proof of all possible behavior.

- Use a disposable VM or sandbox with no production credentials and no bridged network. Take a snapshot before execution.
- Observe process creation, file writes, registry changes, network connections and loaded modules.
- Use a debugger for breakpoints, memory inspection and call tracing. Use system call tracing for coarse behaviour.
- Compare runs with different inputs. A branch that never executes is not evidence that it cannot execute.
- Malware may detect analysis environments. Absence of observed behaviour is not proof of safety.
- Do not upload a sensitive sample to a public analysis service without authorization and a data-handling review.

### Symbol recovery and library identification

Debug symbols, build IDs, exported names and exception metadata can recover useful structure. Source-level names may survive in C++ RTTI, Rust panic strings, Go metadata or managed runtimes. Library fingerprints can identify statically linked code, but a fingerprint match is probabilistic.

When symbols are missing, name functions by observed role only after evidence: `parse_header`, `decrypt_record` and `send_request` are hypotheses unless the call sites and data flow support them. Keep a naming log with the evidence.

### Reproducible reporting

A useful report contains:

- sample hash, size, format and architecture;
- acquisition source and authorization reference;
- tool names and versions;
- exact commands and offsets;
- observed facts, separated from inferences;
- the input or trigger used for each dynamic observation;
- limitations: packed code, anti-analysis, missing symbols, environment;
- whether the sample was executed and where;
- a conclusion that does not exceed the evidence.

Use offsets relative to the file and, where relevant, the loaded image base. State which one you mean. A screenshot without a command and a hash is not reproducible evidence.

## Testing and debugging

Reverse-engineering findings should be testable. For an interoperability finding, write a small harness that calls the documented or inferred interface and checks the result. For a crash, reproduce it with the same input and record the stack, registers and module versions. For a format, build a parser and test it against known-good and malformed samples.

Keep a differential test when replacing a proprietary component: run the old and new implementations on the same corpus and compare outputs. Do not assume byte-for-byte equality where the format permits variation; define the semantic equivalence you require.

Debug the analysis process too: a wrong base address, a mismatched architecture or a stale symbol file produces confident nonsense. Verify the mapping between file offsets, virtual addresses and runtime addresses before interpreting a stack trace. Confirm that the debugger loaded the same binary hash you analyzed.

## Security

- Analyze untrusted code only in an isolated environment with snapshots and restricted networking.
- Do not open documents or run installers on a host with credentials.
- Treat extracted strings and embedded documents as untrusted input.
- Do not publish indicators that include personal data or victim information.
- Preserve evidence integrity: hash before and after, keep a chain of custody, and work from copies.
- Do not develop or distribute exploit code, bypass licence checks or defeat access controls. Defensive explanation of a vulnerability class is different from a weaponized exploit.
- If you find a vulnerability, follow coordinated disclosure and the owner's policy. Do not test beyond the authorized scope.

## Performance

Analysis time is dominated by symbol recovery, large binaries and repeated dynamic runs. Use targeted static queries before a full decompilation. Cache function and cross-reference indexes. For large firmware or game binaries, separate the container, compression and actual code; unpacking is a distinct step with its own legal and safety constraints.

Do not optimize an analysis by skipping the hash, authorization or environment isolation. Those are part of the evidence, not overhead.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Disassembly looks nonsensical | Wrong architecture, offset or code/data boundary | Recheck header, base address and entry point; mark data explicitly |
| Symbols do not match the crash | Stale or mismatched symbol file | Compare build IDs and hashes; load the exact symbols |
| Dynamic run shows nothing | Packing, anti-analysis or wrong input | Confirm the environment and trigger; do not conclude the code is safe |
| Decompiler output conflicts with assembly | Optimized or obfuscated code | Trust the instruction-level evidence; record uncertainty |
| Analysis host is compromised | Sample executed outside isolation | Isolate, snapshot, rebuild the host, rotate exposed credentials |
| Report cannot be reproduced | Missing hash, tool version or command | Record the full environment and offsets |
| Legal scope is unclear | No written authorization | Stop and obtain permission before continuing |

## Verification

This page is documentation-only. No binary was opened, executed, disassembled or debugged for this batch. To verify an analysis:

1. Record the sample hash and the exact tool versions used.
2. Reproduce each static finding from the documented offset and command.
3. Reproduce dynamic findings in an isolated environment with the same input.
4. Separate observed behaviour from inferred intent.
5. Have a second analyst review the evidence for the conclusion.
6. Confirm that the work stayed within the written authorization and handling rules.

## Sources

- ELF specification: <https://refspecs.linuxfoundation.org/elf/elf.pdf>
- PE format: <https://learn.microsoft.com/en-us/windows/win32/debug/pe-format>
- LLVM objdump: <https://llvm.org/docs/CommandGuide/llvm-objdump.html>
- GDB documentation: <https://sourceware.org/gdb/current/onlinedocs/gdb/>
- Ghidra: <https://ghidra.re/>
- Apple universal binaries: <https://developer.apple.com/documentation/apple-silicon/building-a-universal-macos-binary>

## Related

- [Advanced debugging](../debugging/advanced-debugging.md): source-level diagnosis, races, corruption and root-cause proof.
- [Compilers and linking](../tooling/compilers-and-linking.md): object formats, symbols, relocations and link behaviour.
- [Linux ABI and libraries](../../platforms/linux/linux-first-linux-abi-libraries.md): ELF, sonames, symbol versions and runtime loading.