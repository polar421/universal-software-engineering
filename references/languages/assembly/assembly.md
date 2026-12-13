---
title: "Assembly: ABIs, registers and native debugging"
topic: "languages/assembly/assembly"
scope: "x86-64 and AArch64 assembly work: registers, calling conventions, assembler/linker flow, C interop, SIMD, debugging and security boundaries"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://sourceware.org/binutils/docs/as/
  - https://www.nasm.us/doc/
  - https://gitlab.com/x86-psABIs/x86-64-ABI
  - https://github.com/ARM-software/abi-aa/blob/main/aapcs64/aapcs64.rst
  - https://learn.microsoft.com/en-us/cpp/build/x64-calling-convention
  - https://www.intel.com/content/www/us/en/developer/articles/technical/intel-sdm.html
related:
  - references/languages/families/systems-niche.md
  - references/languages/c/c.md
  - references/languages/cpp/advanced-c-cpp.md
  - references/engineering/reverse-engineering/reverse-engineering.md
---

# Assembly: ABIs, registers and native debugging

Assembly is not one language. It is a family of instruction-set syntaxes and
platform ABIs. The same x86-64 instruction can be written in AT&T syntax for GNU
`as` or Intel syntax for NASM; the same source-level function can use completely
different registers on Linux, Windows and macOS. A working assembly file
therefore names four things explicitly: the instruction set, the assembler
syntax, the object format and the calling convention.

This page covers x86-64 and AArch64 application work: registers, stack rules,
assembler and linker flow, C interop, position independence, SIMD, debugging and
the security boundary. It does not teach every instruction. The C ABI and
compiler boundary are in `references/languages/c/c.md` and
`references/languages/cpp/advanced-c-cpp.md`; binary inspection is in
`references/engineering/reverse-engineering/reverse-engineering.md`.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- You need a small leaf function, syscall stub, context switch, startup code or
  instruction-level optimization that the compiler cannot express.
- A C/C++ function crashes only when called from assembly, or an assembly
  routine crashes only in a release build.
- You are reading compiler output and need to map registers and stack slots back
  to the source.
- You are porting a routine between x86-64 Linux, Windows x64 and AArch64.
- You need to inspect a binary for interoperability, maintenance or defensive
  analysis without claiming more than the evidence shows.

## The model

### Syntax is not the ISA

The processor executes machine code. The assembler is a translator with its own
syntax and directives.

| Assembler | Common syntax | Typical directive | Notes |
| --- | --- | --- | --- |
| GNU `as` | AT&T by default, Intel with `.intel_syntax noprefix` | `.globl`, `.section`, `.type` | Default on Linux toolchains |
| NASM | Intel | `global`, `section`, `default rel` | Common for standalone x86-64 |
| MASM | Intel | `PUBLIC`, `.CODE`, `PROC` | Windows toolchain |
| LLVM `mc`/integrated assembler | Both, depending on target | `.globl`, `.section` | Used by Clang and many cross toolchains |
| GNU `as` for AArch64 | AArch64 syntax | `.global`, `.type`, `.section` | Linux/ELF conventions |

AT&T and Intel syntax reverse the operand order and use different register
prefixes. A snippet copied between them is a bug even when it looks similar.

```asm
# AT&T: source, destination
movq %rsi, %rdi

# Intel/NASM: destination, source
mov rdi, rsi
```

### Registers and the calling convention

On x86-64 System V (Linux, BSD, macOS), the first six integer or pointer
arguments use `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9`; the return value uses
`rax`. `rbx`, `rbp`, `r12`–`r15` are callee-saved. The stack pointer must be
16-byte aligned before a `call`, so at function entry `rsp + 8` is 16-byte
aligned. Floating-point and vector arguments use the SSE/AVX register classes,
with a separate rule for variadic functions.

Windows x64 uses `rcx`, `rdx`, `r8`, `r9` for the first four integer arguments,
`rax` for the return value, and a 32-byte shadow space that the caller reserves
before the call. `rbx`, `rbp`, `rdi`, `rsi`, `r12`–`r15` are callee-saved. The
same assembly source is not ABI-compatible with Linux x86-64.

AArch64 (AAPCS64) uses `x0`–`x7` for the first eight integer/pointer arguments
and `x0` for the return value. `x19`–`x29` are callee-saved; `x30` is the link
register. The stack pointer must remain 16-byte aligned at a public interface.
Apple platforms add pointer authentication and platform-specific details; do not
assume a Linux AArch64 object runs unchanged on macOS.

| Platform | Integer args | Return | Callee-saved | Stack rule |
| --- | --- | --- | --- | --- |
| Linux x86-64 (SysV) | `rdi`, `rsi`, `rdx`, `rcx`, `r8`, `r9` | `rax` | `rbx`, `rbp`, `r12`–`r15` | 16-byte aligned before `call` |
| Windows x64 | `rcx`, `rdx`, `r8`, `r9` | `rax` | `rbx`, `rbp`, `rdi`, `rsi`, `r12`–`r15` | 32-byte shadow space; 16-byte aligned |
| AArch64 AAPCS64 | `x0`–`x7` | `x0` | `x19`–`x29` | 16-byte aligned |

### Object files, sections and symbols

An assembly source is assembled to an object file, then linked with other
objects and libraries. The object format decides the section names, relocation
types and symbol naming.

```text
source.s / source.asm
  -> assembler (as, nasm, clang -c)
  -> object.o / object.obj
  -> linker (ld, lld, link.exe)
  -> executable / shared library
```

`.text` holds executable code, `.rodata` read-only data, `.data` initialised
writable data, and `.bss` zero-initialised writable data. ELF, Mach-O and PE use
different section names and relocation syntax. `global`/`.globl` makes a symbol
visible to the linker; a local label is not an exported API.

### Position independence and relocations

A modern Linux executable is usually position-independent. Absolute addresses
can require a relocation that is invalid in a PIE or shared library. Prefer
RIP-relative addressing on x86-64 and ADRP/ADD-style address formation on
AArch64. In NASM, `default rel` makes `[symbol]` RIP-relative; use `lea rsi,
[rel symbol]` when the address is needed.

On x86-64, a direct `call` to a local symbol is normally PC-relative. An indirect
call through a pointer or a GOT entry has different cost and semantics. A
shared library must be linked with the correct visibility and relocation model;
`-fPIC` applies to compiler-generated code, not automatically to hand-written
assembly.

## Working knowledge

### Project layout

```text
native/
  src/start.asm
  src/add.asm
  include/add.h
  tests/test_add.c
  build/                 # generated
  Makefile
```

Keep the C header and the assembly symbol together. A header that declares
`long add(long, long)` while the assembly returns a 32-bit value is an ABI bug,
even if the test passes for small inputs.

### Minimal Linux x86-64 program

This NASM example writes one line and exits through Linux syscalls. It does not
use libc, so it is linked with `ld`, not `cc`.

```asm
default rel

section .rodata
message: db "hello", 10
message_len: equ $ - message

section .text
global _start

_start:
    mov rax, 1          ; sys_write
    mov rdi, 1          ; stdout
    lea rsi, [rel message]
    mov rdx, message_len
    syscall

    mov rax, 60         ; sys_exit
    xor rdi, rdi
    syscall
```

```bash
nasm -f elf64 src/start.asm -o build/start.o
ld build/start.o -o build/start
./build/start
```

The example was not assembled here. `_start` is the ELF entry point, not a C
`main`. A C program linked with libc starts through `_start` in the C runtime,
which eventually calls `main`; replacing `_start` changes the startup contract.

### A C-callable leaf function

```asm
default rel

section .text
global add
add:
    lea rax, [rdi + rsi]
    ret
```

```c
/* include/add.h */
#ifndef ADD_H
#define ADD_H
long add(long a, long b);
#endif
```

```c
/* tests/test_add.c */
#include <stdio.h>
#include "add.h"

int main(void) {
    long result = add(20, 22);
    printf("%ld\n", result);
    return result == 42 ? 0 : 1;
}
```

```bash
nasm -f elf64 src/add.asm -o build/add.o
cc -I include -c tests/test_add.c -o build/test_add.o
cc build/test_add.o build/add.o -o build/test_add
./build/test_add
```

This is Linux System V x86-64. The function does not allocate a stack frame and
does not call another function, so it does not need to adjust `rsp`. It must
still preserve `rbx`, `rbp`, `r12`–`r15` if it uses them; it does not.

### AArch64 equivalent

```asm
    .text
    .global add
    .type add, %function
add:
    add x0, x0, x1
    ret
    .size add, .-add
```

```bash
aarch64-linux-gnu-as src/add.s -o build/add.o
aarch64-linux-gnu-gcc -I include -c tests/test_add.c -o build/test_add.o
aarch64-linux-gnu-gcc build/test_add.o build/add.o -o build/test_add
```

The commands require a cross toolchain and a target libc/sysroot. The last step
is a link, not a run. Run the binary on AArch64 hardware or under an emulator
with the correct sysroot before claiming platform support.

### SIMD is an ABI and feature-detection decision

SSE, AVX, AVX-512 and AArch64 NEON use vector registers and have alignment,
state-saving and feature-detection requirements. AVX code must check CPU
support or be limited to a baseline the deployment target guarantees. Mixing
AVX and legacy SSE without the required transition can cause a performance
penalty; the exact rule depends on the microarchitecture and operating-system
context-switch support.

Do not use a vector instruction because it exists on the build host. Record the
minimum CPU feature, detect it at runtime when the binary may run on older
hardware, and test the scalar fallback. Hand-written SIMD is justified only
after the scalar version is correct and the profile shows the loop dominates.

## Testing and debugging

Assembler output is tested at three levels:

1. **Assemble and link.** This proves syntax and symbol resolution, not runtime
   behaviour.
2. **Call from a C harness.** This proves the ABI for the values tested.
3. **Run the real program on the target.** This proves the OS, loader and CPU
   features match.

```bash
objdump -d -Mintel build/add.o
readelf -h build/start
readelf -s build/add.o
nm -C build/add.o
gdb ./build/test_add
```

In GDB, use `set disassembly-flavor intel`, `layout asm`, `stepi`, `info
registers`, `x/8gx $rsp` and `disassemble /r add`. Check the actual instruction
bytes and relocations, not only the source. `strace` shows syscall arguments and
return values; `perf stat` gives cycle and instruction counts for a measured
workload.

For an ABI mismatch, compare the compiler-generated assembly of a C caller with
your routine. `cc -S -O2 test_add.c` shows the expected argument registers and
stack alignment. For a crash, check the faulting address, stack pointer, return
address and whether a callee-saved register changed across the call.

## Security

- Assembly bypasses the compiler's type, bounds and stack-protector checks.
  Validate every length, index and pointer before using it.
- Do not create writable and executable memory. Keep code in executable
  read-only mappings and data in non-executable mappings; a JIT needs an explicit
  W^X transition and a clear lifetime.
- Do not copy untrusted input into a fixed stack buffer. A stack overflow in
  assembly will not produce a friendly exception.
- Clear secrets from registers and stack only with a method that the compiler or
  CPU will not optimize away. Register spills and core dumps can still expose
  them.
- Mark stack alignment and clobbers correctly when assembly is embedded in C.
  A missing `"memory"` clobber or a wrong output constraint is a miscompile, not
  a style issue.
- Do not use assembly to bypass licence checks, code signing, anti-cheat or
  access controls. Binary inspection for interoperability still has legal and
  contractual limits.
- Constant-time code is hard in assembly: caches, branch prediction and
  speculative execution still leak. Do not claim side-channel resistance from
  instruction choice alone.

## Performance

Hand-written assembly is usually slower than compiler output until measured.
Start with the compiler's optimized assembly, a profile and a stable benchmark.

- Compare against `-O2`/`-O3` compiler output on the same inputs and hardware.
- Check alignment of hot loops and branch targets; excessive alignment can also
  waste instruction cache.
- Keep the hot loop small enough for the instruction cache and the data working
  set small enough for the intended cache level.
- Use SIMD only when the operation is vectorizable, the data is aligned as
  required, and the scalar fallback is tested.
- Avoid function calls in the hot path unless the ABI overhead is measured; a
  leaf function can be inlined only by the compiler, not by the assembler.
- Measure with `perf stat`, `perf record` and a repeatable workload. Report CPU,
  microarchitecture, compiler, flags and input size.
- An instruction-count reduction can still lose to a cache or branch-predictor
  effect. Do not claim a speedup without end-to-end timing.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Immediate segfault at `ret` | Stack unbalanced or return address overwritten | Check `push`/`pop`, `sub rsp`, and stack alignment |
| Crash only when calling another function | `rsp` misaligned before `call` | Align `rsp` to 16 bytes and account for the return address |
| Callee sees corrupted local variable | Callee-saved register clobbered | Preserve `rbx`, `rbp`, `r12`–`r15` (and platform equivalents) |
| Works on Linux, crashes on Windows | Wrong argument registers, shadow space or object format | Use the Windows x64 ABI and COFF/PE toolchain |
| Linker reports relocation error | Absolute address in PIE/shared object | Use RIP-relative/ADRP addressing and the correct visibility |
| Illegal instruction on an older CPU | AVX/AVX-512 or newer ISA used without detection | Set a baseline, detect features, provide a scalar fallback |
| C compiler miscompiles inline assembly | Missing clobber or wrong constraint | Declare memory/clobbers and test the generated assembly |
| Debugger shows wrong source line | Optimized/inlined code or missing debug info | Build with symbols and debug info; debug the release-equivalent binary |

## Verification

No assembly on this page was assembled, linked or run in this batch. Verify with
the exact target toolchain:

```bash
nasm -v
as --version
ld --version
nasm -f elf64 src/start.asm -o build/start.o
ld build/start.o -o build/start
./build/start
nasm -f elf64 src/add.asm -o build/add.o
cc -I include -c tests/test_add.c -o build/test_add.o
cc build/test_add.o build/add.o -o build/test_add
./build/test_add
```

For AArch64, run `aarch64-linux-gnu-as`, link with the target sysroot, and run
on the target or an emulator. Inspect the object with `readelf`/`objdump`, and
check the disassembly of a C caller compiled with the same ABI. A successful
assembly is not a successful program; a correct result for one input is not a
correct ABI.

## Sources

- GNU assembler manual: <https://sourceware.org/binutils/docs/as/>
- NASM manual: <https://www.nasm.us/doc/>
- x86-64 System V psABI: <https://gitlab.com/x86-psABIs/x86-64-ABI>
- Arm AAPCS64: <https://github.com/ARM-software/abi-aa/blob/main/aapcs64/aapcs64.rst>
- Microsoft x64 calling convention: <https://learn.microsoft.com/en-us/cpp/build/x64-calling-convention>
- Intel Software Developer's Manual: <https://www.intel.com/content/www/us/en/developer/articles/technical/intel-sdm.html>

## Related

- `references/languages/families/systems-niche.md` — assembly, C, Rust and other
  systems-language boundaries.
- `references/languages/c/c.md` — C object model, ABI and the compiler boundary
  that assembly must match.
- `references/languages/cpp/advanced-c-cpp.md` — C++ ABI, sanitizers and
  production binary constraints.
- `references/engineering/reverse-engineering/reverse-engineering.md` — lawful
  binary inspection and evidence boundaries.
