---
title: "Lua VM and GC: bytecode, values, coroutines and the C stack"
topic: "languages/lua/lua-vm-and-gc"
scope: "How the Lua 5.4 register VM, value representation, garbage collector, coroutines and C API behave, and how LuaJIT differs"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.lua.org/manual/5.4/manual.html
  - https://www.lua.org/manual/5.4/manual.html#2.5
  - https://www.lua.org/manual/5.4/manual.html#2.6
  - https://www.lua.org/manual/5.4/manual.html#4
  - https://luajit.org/ext_ffi.html
related:
  - references/languages/lua/lua.md
  - references/application-types/games/game-development.md
  - references/engineering/security/quality-security.md
---

# Lua VM and GC

Lua is small enough to embed and dynamic enough to use as a configuration or
modding language. The implementation that makes this possible is a register-based
bytecode VM with a compact value representation, a garbage collector that owns
almost every allocation, stackful coroutines, and a C API that exchanges values
through an explicit stack. Those mechanisms decide the cost of a script, the
shape of a host binding and the limits of a sandbox.

This page owns the VM, collector, coroutine and C API boundary. Language basics,
tables and metatables, embedding examples and sandbox policy are in
`references/languages/lua/lua.md`. Game integration is in
`references/application-types/games/game-development.md`.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- Embedding Lua and deciding how many `lua_State` objects to create and how long
  each one lives.
- A script causes a GC pause, memory growth or a finalizer that runs at the wrong
  time.
- A C function corrupts the Lua stack, loses an error object or crashes after a
  coroutine yields.
- Choosing between the reference Lua interpreter and LuaJIT.
- Explaining why removing `os.execute` is not enough to make a Lua sandbox.
- Reading bytecode, GC statistics or a C extension crash.

## The model

### A register-based bytecode VM

Lua source is parsed into a function prototype and compiled to bytecode for a
register-based virtual machine. Each function has a fixed maximum register
count, a constant table, nested prototypes and upvalue metadata. The VM executes
instructions that move values between registers, index tables, call functions
and branch.

```bash
luac -l -p script.lua
luac -l -l script.lua
```

The first form lists the instructions; the second adds constant and local
information where the bytecode carries it. Bytecode is an implementation detail,
not a stable file format. Do not ship bytecode as a portable artifact across Lua
versions or implementations. Compile source at install time, or ship source and
accept the parse cost.

Registers are not CPU registers. They are slots in the current call frame. The
compiler allocates them from the number of live locals and temporaries. A
function with many simultaneous locals consumes more frame space; deeply nested
expressions can need more temporaries than the source suggests.

### Values and tables

Lua values are nil, boolean, number, string, function, userdata, table and thread.
Lua 5.4 has distinct integer and float subtypes for numbers. The VM stores small
values directly and heap objects by reference.

A table has an array part and a hash part. Integer keys in a dense sequence can
use the array part; sparse or non-integer keys use the hash part. Inserting a
key can trigger a rehash and reallocation. Building a large table by repeated insertion can rehash repeatedly. The C API
`lua_createtable` accepts size hints; the Lua 5.4 table library has no presize
function, so prefer a known-field constructor or a batched build.

Strings are immutable and interned for equality. Equality comparison of two
strings is therefore cheap, but creating many distinct strings still allocates.
Concatenating in a loop creates intermediate strings. Use `table.concat` for a
known list of pieces.

### The collector

Lua performs automatic memory management for strings, tables, functions,
userdata, threads and internal structures. The collector is incremental by
default and Lua 5.4 also supports a generational mode. The collector has several
tuning controls; the exact defaults are implementation and version dependent.

| Control | Effect | Practical use |
| --- | --- | --- |
| `collectgarbage("collect")` | Runs a full cycle | Tests, teardown, controlled maintenance |
| `collectgarbage("stop")` / `"restart"` | Stops or restarts automatic collection | Short critical sections only |
| `collectgarbage("count")` | Reports memory in KiB | Monitoring and leak reproduction |
| `collectgarbage("step", n)` | Runs an incremental step | Pacing work when the host controls the loop |
| `collectgarbage("generational")` / `"incremental"` | Switches collector mode | Workload-specific experiments, not a universal default |

Do not call a full collection after every allocation. That converts a managed
heap into a slow manual heap. If the host has a frame budget, run bounded steps
at a safe point and measure the pause distribution.

Finalizers (`__gc`) run when the collector decides an object is dead; they are not deterministic destructors. A finalizer can run after the
host has closed a related resource, and it must not assume the order of other
finalizers. Use explicit close functions for files, sockets, database handles
and native memory; keep a finalizer only as a safety net.

Weak tables let the collector remove entries whose keys or values have no other
references. They are useful for caches and side tables. They are not a general
memory limit: a weak table can still grow while its strong keys remain alive.

### Coroutines and the C stack

A Lua coroutine is a stackful, cooperative thread. It yields only when it calls
a yield function. The VM saves the coroutine stack and resumes it later. Lua
threads are not OS threads, and coroutines do not run in parallel.

The C API uses `longjmp` internally for yields. If a C function calls a Lua API
function that yields, Lua cannot return to the C function because the C stack
frame is gone. The manual describes this boundary explicitly: a C function that
may yield must be designed for it, or it must not call a yielding operation
across its own frame. In practice:

- Keep C functions that call back into Lua short and yield-aware.
- Do not hold a C pointer to a Lua stack slot across a call that can yield or
  collect.
- Use `lua_pcall`/`lua_call` according to whether errors must be caught.
- Keep a clear ownership rule for every userdata and native resource.

A `lua_State` is not thread-safe. Do not run two OS threads through one state
without an external lock. Separate states are the simplest way to isolate
concurrent scripts, at the cost of duplicated globals and memory.

### The C API is a stack contract

The host and Lua exchange values through a virtual stack. Positive indices count
from the bottom; negative indices count from the top. The top is the next free
slot. Every push must be balanced by a pop, a call, or an explicit `lua_settop`
adjustment.

```c
#include <lua.h>
#include <lauxlib.h>
#include <lualib.h>

static int host_add(lua_State *L) {
    lua_Integer left = luaL_checkinteger(L, 1);
    lua_Integer right = luaL_checkinteger(L, 2);
    lua_pushinteger(L, left + right);
    return 1; /* number of results */
}

int main(void) {
    lua_State *L = luaL_newstate();
    if (L == NULL) return 1;
    luaL_openlibs(L);

    lua_pushcfunction(L, host_add);
    lua_pushinteger(L, 2);
    lua_pushinteger(L, 3);
    if (lua_pcall(L, 2, 1, 0) != LUA_OK) {
        lua_close(L);
        return 1;
    }
    lua_pop(L, 1);
    lua_close(L);
    return 0;
}
```

This example is illustrative and was not compiled. `luaL_checkinteger` raises a
Lua error on a missing or wrong-typed argument; it does not return a sentinel.
A C function called from Lua must return the number of results it pushed, or
raise an error. A host that ignores the return count leaves values on the stack.

`luaL_openlibs` opens `io`, `os`, `package` and `debug`. That is appropriate for
a trusted standalone program and usually wrong for untrusted scripts. Opening
fewer libraries is safer than opening everything and trying to patch individual
functions later.

### LuaJIT is another implementation

LuaJIT is a tracing JIT with a different VM, a different C API surface and an FFI
that parses C declarations. It can be much faster for long-running numeric or
string workloads, and its FFI can call C without a handwritten binding. It is
not a drop-in replacement for every Lua 5.4 feature or library.

The FFI changes the safety model. `ffi.cdef` declarations must match the real C
ABI; a wrong struct layout, pointer type or calling convention corrupts memory.
`ffi.new` memory is garbage-collected cdata, but a pointer passed to C may
outlive the Lua reference if the C side retains it. Do not use the FFI for
untrusted mods.

```lua
-- LuaJIT FFI, illustrative only. The declaration must match the C ABI.
local ffi = require("ffi")
ffi.cdef[[
  int getpid(void);
]]
print(ffi.C.getpid())
```

## Working knowledge

### Read bytecode and memory before guessing

```bash
lua -v
luac -p script.lua
luac -l -p script.lua
lua -e 'print(collectgarbage("count"))'
lua -e 'collectgarbage("collect"); print(collectgarbage("count"))'
```

`luac -p` parses without running. `luac -l -p` prints the instruction listing.
The memory count is in KiB. A value that rises after a workload and does not
fall after a full collection is retained, not merely uncollected garbage.

```lua
local before = collectgarbage("count")
local values = {}
for i = 1, 100000 do
  values[i] = { id = i, name = "item-" .. i }
end
local after = collectgarbage("count")
print(string.format("allocated %.1f KiB", after - before))
values = nil
collectgarbage("collect")
print(string.format("retained %.1f KiB", collectgarbage("count") - before))
```

This example is illustrative and was not run. The first number measures live
allocation plus collector state; the second after clearing the root and running
a full cycle measures what the program still retains. A negative or unstable
difference means the measurement includes other allocations in the same state.

### Bound memory in an embedder

A host can stop automatic collection during a short critical section and run a
step later. It cannot make Lua's memory use deterministic by calling `collect`
in a loop. A real memory limit needs an allocator hook or an OS/process limit.

```c
static void *limited_alloc(void *ud, void *ptr, size_t osize, size_t nsize) {
    (void)ud;
    (void)osize;
    if (nsize == 0) {
        free(ptr);
        return NULL;
    }
    return realloc(ptr, nsize);
}

lua_State *L = lua_newstate(limited_alloc, NULL);
```

The example is illustrative and does not enforce a limit. To enforce one, track
the current allocation total in the user data, reject an allocation that would
exceed the budget, and handle `NULL` as a Lua memory error. A custom allocator
changes the failure mode: the script may receive a memory error instead of the
process being killed, but the host must still have a recovery path.

### Coroutine protocol

```lua
local worker = coroutine.create(function()
  for i = 1, 3 do
    coroutine.yield(i)
  end
  return "done"
end)

while coroutine.status(worker) ~= "dead" do
  local ok, value = coroutine.resume(worker)
  if not ok then
    error(value)
  end
  print(value)
end
```

`resume` returns success plus yielded or returned values. On error it returns
false plus the error object; the coroutine is dead and its stack is not unwound
for the caller in the same way as a normal function. Do not assume that a failed
coroutine can be resumed again. A host that exposes coroutines to scripts needs a
policy for abandoned or failed coroutines.

## Testing and debugging

`luac -p` catches syntax errors. Unit tests should call the script through the
same host API the product uses, not only through the standalone interpreter.
Test wrong argument counts, wrong types, `nil` values, errors raised inside a
callback, a coroutine that yields across a C boundary, and a script that exhausts
memory.

```bash
lua -e 'assert(loadfile("script.lua"))'
lua tests/run.lua
luac -l -p script.lua
```

For C extensions, run the host under a memory checker where available and test
stack balance separately. A script-level test cannot detect a C function that
leaves one extra value on the stack until the stack eventually overflows. Build a
small harness that calls every exposed C function with valid, missing and
wrong-typed arguments, and inspect `lua_gettop` before and after the call.

The Lua `debug` library can inspect stacks and locals, but it also gives a script
powerful access to the host. Do not expose it to untrusted code. For a crash in
native code, use the platform debugger and keep a minimal reproducer; Lua error
messages do not explain C memory corruption.

## Security

Lua has no sandbox by default. A script with `os.execute`, `io.open`,
`package.loadlib`, `debug`, `load` or a host function that exposes a raw file
descriptor can reach outside the intended data. Removing one global does not
make the environment safe.

A real sandbox needs all of these:

- A restricted global environment with an explicit allowlist.
- No `io`, `os`, `package.loadlib`, `debug` or unrestricted `load` unless the
  trust model allows them.
- A memory limit and a CPU/instruction budget.
- A timeout that can interrupt a non-yielding loop; a coroutine alone cannot
  preempt native or tight Lua code.
- Host functions that validate types, lengths and ownership.
- A separate OS process or platform sandbox for untrusted native code.

The `debug` library can bypass assumptions about globals and upvalues. Removing
it is not enough if another function can load bytecode or call a host primitive.
Treat every exposed C function as part of the attack surface.

LuaJIT FFI is trusted native code from the Lua side. Do not expose it to mods or
plugins. The FFI has no bounds checking for arbitrary pointers and can call any
symbol the process can resolve.

Secrets do not belong in Lua globals, serialized tables or log messages. A
script environment can be dumped by a debugger or a host bug; a secret in the
environment is still a secret exposed to the process.

## Performance

The first-order costs are table layout, allocation rate, string creation, GC
pauses, C boundary crossings and the interpreter/JIT choice.

- Prefer dense integer sequences for array-like data. Sparse tables use the hash
  part and can rehash as they grow.
- Use `table.concat` for repeated string assembly. Avoid `..` in a hot loop.
- Reuse tables where ownership is clear; do not build a new table per item in a
  tight parser loop if the data can be streamed.
- Keep C calls coarse enough to amortize the boundary, but not so coarse that a
  single call blocks the host event loop.
- In LuaJIT, a trace can be lost by an unpredictable branch or a NYI operation.
  Measure the trace behaviour instead of assuming JIT always wins.
- A generational collector can help short-lived allocation, but it is not a
  universal default. Test both modes with the real workload.

Measure with the same interpreter or JIT, the same script and the same data. A
standalone `lua` benchmark does not prove the embedded host's frame time, and a
LuaJIT result does not transfer to the reference interpreter.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| C host crashes after a script error | A failing `lua_pcall` left an error object and the host kept using the stack | Check status, read and pop the error, restore the stack top |
| Memory grows but `collectgarbage("count")` is flat | Native memory or mapped resources are outside Lua's heap | Track native allocations and close handles explicitly |
| Finalizer runs after a file is closed | `__gc` is not a deterministic destructor | Close the resource explicitly; keep the finalizer as a fallback |
| Coroutine cannot resume after an error | The coroutine is dead and its stack state is not recoverable | Check `resume` status; create a new coroutine for a new task |
| Crash after a yield across C | A C frame called a Lua API that yielded via `longjmp` | Do not yield across that C frame; restructure the callback or use a protected boundary |
| Script can read files in a sandbox | `io`, `os`, `package` or a host function exposes the resource | Remove the capability from the allowlist, not just one global name |
| LuaJIT FFI crash | Wrong C declaration, pointer lifetime or ABI | Match the header, keep the referent alive and test on the target ABI |
| Bytecode fails on another machine | Bytecode is not portable across versions or implementations | Ship source or rebuild for the exact runtime |

## Verification

This page is documentation only. No Lua program, C host or benchmark on this
page was compiled or executed. Verify on the interpreter and host you ship:

```bash
lua -v
luac -p script.lua
luac -l -p script.lua
lua tests/run.lua
lua -e 'print(collectgarbage("count"))'
```

For an embedded host, also build the C harness, run it with a sanitizer or
memory checker where supported, and test the exact library version. For LuaJIT,
verify `jit.version`, the FFI declarations and the target ABI separately; a
successful run on one architecture does not prove another. Record the runtime,
host architecture, bytecode version and all native libraries.

## Sources

- Lua 5.4 Reference Manual: <https://www.lua.org/manual/5.4/manual.html>
- Lua 5.4, Garbage Collection: <https://www.lua.org/manual/5.4/manual.html#2.5>
- Lua 5.4, Coroutines: <https://www.lua.org/manual/5.4/manual.html#2.6>
- Lua 5.4, C API: <https://www.lua.org/manual/5.4/manual.html#4>
- LuaJIT FFI: <https://luajit.org/ext_ffi.html>

## Related

- `references/languages/lua/lua.md` — tables, metatables, embedding shape and
  sandbox policy.
- `references/application-types/games/game-development.md` — game scripting,
  content pipelines and modding boundaries.
- `references/engineering/security/quality-security.md` — threat modelling and
  secure review for native bindings and untrusted input.
