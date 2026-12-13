---
title: "Lua: tables, embedding and sandbox boundaries"
topic: "languages/lua/lua"
scope: "Lua tables and metatables, C API embedding, LuaJIT, sandboxing and game or tool integration"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.lua.org/docs.html
  - https://www.lua.org/manual/5.4/manual.html
  - https://luajit.org/ext_ffi.html
  - https://www.lua.org/pil/
related:
  - references/languages/families/scripting.md
  - references/application-types/games/game-development.md
  - references/engineering/security/quality-security.md
---

# Lua: tables, embedding and sandbox boundaries

Lua is a small, dynamically typed language designed to be embedded in a host
application. Its core data structure is the table; its extension mechanism is
the metatable; its integration mechanism is a C API with an explicit stack.
Those three choices explain both why Lua is used for game scripting, plugins and
configuration, and why a careless embedder ends up with a sandbox escape, a
stack imbalance or a script that silently returns `nil`.

This page covers the language model and the embedding boundary. General shell
and automation comparisons are in
`references/languages/families/scripting.md`; game architecture is in
`references/application-types/games/game-development.md`. Security review
practice is in `references/engineering/security/quality-security.md`.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- You are embedding Lua in a C, C++, Rust, Go or game engine host and need to
  design the API, error boundary and lifetime of the `lua_State`.
- You are writing Lua used as configuration or a modding language and need to
  decide what the script can see and do.
- A script works in the standalone interpreter but fails when embedded, or the
  host crashes after a script error.
- You need to choose between the reference interpreter and LuaJIT, or explain
  why `LuaJIT` is not simply "Lua but faster".
- You are reviewing a sandbox and want to know which controls are real and
  which are cosmetic.

## The model

### Tables are the only composite type

A Lua table maps keys to values. The same type represents an array, a record, a
set, a module and an object. Sequences use integer keys starting at 1. The
length operator `#` is defined for sequences, but a table with holes is not a
sequence and its length is not a reliable count.

```lua
local account = {
  name = "ada",
  balance = 10,
  tags = { "admin", "beta" },
}

account.balance = account.balance + 5
account["owner"] = account.name

for index, tag in ipairs(account.tags) do
  print(index, tag)
end

for key, value in pairs(account) do
  print(key, value)
end
```

`ipairs` iterates integer keys from 1 until the first nil; `pairs` iterates all
keys in an unspecified order. Do not depend on `pairs` order for deterministic
output, serialization or tests. Build a sorted key list when order matters.

Tables are references. Assigning a table copies the reference, not the
contents. Two variables can observe the same mutation. This is efficient, but
it means a function that mutates its argument mutates the caller's data unless
you copy it deliberately.

### Metatables change behaviour, not type

A metatable is an ordinary table associated with another table or userdata. Its
fields define operations: `__index` for missing key reads, `__newindex` for
missing key writes, `__call` for invocation, `__add` and friends for operators,
`__len` for length, `__tostring` for display, and `__gc` for finalization where
the runtime supports it.

```lua
local Vec = {}
Vec.__index = Vec

function Vec.new(x, y)
  return setmetatable({ x = x, y = y }, Vec)
end

function Vec:length()
  return math.sqrt(self.x * self.x + self.y * self.y)
end

local v = Vec.new(3, 4)
print(v:length()) -- 5.0
```

`__index` can be a table or a function. A table chain implements inheritance;
a function implements computed or lazy fields. `rawget` and `rawset` bypass
metamethods. Use them when implementing proxies or serializers, not as a
general escape from the object model.

Metatables are powerful and easy to misuse. A metatable with `__index` pointing
back to the same table creates an infinite lookup. A `__newindex` that writes
through `t[k] = v` instead of `rawset(t, k, v)` recurses. A `__gc` finalizer
must not assume the order in which other objects are collected. Avoid finalizers
for ordinary resource management; close resources explicitly.

### Coroutines are cooperative

Lua coroutines are stackful, cooperative tasks. They yield explicitly and are
resumed by the host. They are not OS threads and do not provide parallelism. A
coroutine that never yields blocks the interpreter; a host that resumes a dead
coroutine gets an error.

```lua
local co = coroutine.create(function()
  for i = 1, 3 do
    coroutine.yield(i)
  end
end)

while true do
  local ok, value = coroutine.resume(co)
  if not ok or coroutine.status(co) == "dead" then break end
  print(value)
end
```

The Lua state is not thread-safe. Do not call into one `lua_State` from two OS
threads without an external lock, and do not assume that coroutines give you
preemption. If the host needs parallel execution, use separate states or a
worker pool outside Lua.

### The C API is a stack machine

The host and Lua exchange values through a virtual stack. The host pushes
arguments, calls a Lua function, and reads results by index. Stack indices can
be positive (from the bottom) or negative (from the top); negative indices are
usually easier in C functions because they are stable while values are pushed.

```c
#include <stdio.h>
#include <lua.h>
#include <lauxlib.h>
#include <lualib.h>

int main(void) {
    lua_State *L = luaL_newstate();
    if (L == NULL) return 1;

    luaL_openlibs(L);

    if (luaL_loadfile(L, "config.lua") != LUA_OK ||
        lua_pcall(L, 0, 1, 0) != LUA_OK) {
        fprintf(stderr, "lua: %s\n", lua_tostring(L, -1));
        lua_close(L);
        return 1;
    }

    if (!lua_istable(L, -1)) {
        fprintf(stderr, "config.lua must return a table\n");
        lua_close(L);
        return 1;
    }

    lua_getfield(L, -1, "port");
    if (!lua_isinteger(L, -1)) {
        fprintf(stderr, "config.port must be an integer\n");
        lua_close(L);
        return 1;
    }
    printf("port=%lld\n", (long long)lua_tointeger(L, -1));

    lua_close(L);
    return 0;
}
```

The example is illustrative and was not compiled in this batch. The important
rules are independent of the API version:

- Balance the stack. Every value pushed must be popped or accounted for before
  the host returns to Lua, or the stack grows until it overflows.
- Check the status of `lua_pcall` (or the equivalent protected call). A failed
  script leaves an error value on the stack.
- Use `luaL_check*` in C functions called from Lua when an argument must have a
  type; it raises a Lua error instead of returning a default.
- Do not keep a pointer to a Lua string across a call that can trigger garbage
  collection unless the value is anchored on the stack or copied.
- Raise errors with `lua_error`/`luaL_error`; do not call `abort` or return a C
  error code that the Lua caller cannot see.
- Set a panic function with `lua_atpanic` for the unprotected-error path, but
  treat it as a last-resort diagnostic, not normal error handling.

`luaL_openlibs` opens the standard libraries, including `io`, `os` and
`package`. That is appropriate for a trusted standalone program and usually
wrong for untrusted scripts.

### LuaJIT is a separate implementation

LuaJIT is a tracing JIT with its own FFI. It can be much faster for long-running
numeric or string workloads, and its FFI can call C libraries without writing a
C wrapper. It is not a drop-in replacement for every Lua release: language
features, standard-library behaviour and C API details differ. Verify the
implementation and version before using an API from a tutorial.

```lua
-- LuaJIT FFI, illustrative only. The C declaration must match the library ABI.
local ffi = require("ffi")
ffi.cdef[[
  int getpid(void);
]]
local libc = ffi.C
print(libc.getpid())
```

The FFI removes the memory safety of the Lua sandbox. A wrong pointer, an
incorrect struct layout or a callback into Lua after the state is closed can
crash the process. Use it for trusted native integration, not for untrusted
mods.

## Working knowledge

### Embedding shape

A host usually has one `lua_State` per isolated scripting context, or one state
per thread with no sharing. The host decides which libraries to open, which
globals to expose and how long the state lives. A typical lifecycle is:

1. Create the state.
2. Open only the libraries the script needs.
3. Register host functions and userdata with explicit argument checks.
4. Load and run the script under a protected call.
5. Call script entry points through the protected API.
6. Close the state after all host objects that reference it are gone.

Keep the host API small. A function that exposes a raw pointer, a file
descriptor or a database handle gives the script more power than the product
intended. Wrap each resource in a userdata with a metatable, a documented
lifetime and a finalizer only if the resource cannot be closed explicitly.

### Module layout

```text
scripts/
  init.lua
  config.lua
  lib/format.lua
  mods/example/init.lua
host/
  src/main.c
  CMakeLists.txt
```

`package.path` controls where `require` searches. In an embedded application,
set it explicitly relative to the application's data directory; do not depend
on the process working directory. Disable or restrict `package.loadlib` if
native modules are not part of the trust model.

```lua
-- scripts/init.lua
local format = require("lib.format")
local config = require("config")

return {
  start = function()
    print(format.port(config.port))
  end,
}
```

Use `require` for code, not for user data. Configuration read from a file should
be parsed and validated, not executed, unless the configuration language is
intentionally Lua and the file is trusted.

## Testing and debugging

### Testing and debugging

`luac -p` parses a file without running it. `lua -e` runs a small expression.
For unit tests, a lightweight framework such as `busted` is common, but a plain
Lua script with assertions is often enough for an embedded runtime.

```bash
lua -v
luac -p scripts/init.lua
lua -e 'assert(loadfile("scripts/init.lua"))'
lua tests/run.lua
```

Test the host boundary separately from the Lua logic. A pure Lua test cannot
prove that a C function balances the stack, handles a missing argument or
survives a script error. Build a small host harness that calls each exposed
function with valid, missing and wrong-typed arguments, and run it under a
memory checker if the host supports one.

## Security

Lua does not provide a security sandbox by default. A script with access to
`os.execute`, `io.open`, `package.loadlib` or `debug` can reach the host
process, the filesystem or native code. Removing those names from a global
table is a useful first step, but it is not sufficient: the script may reach
them through another exposed table, a userdata metatable, a host callback or a
native module.

A defensible sandbox has layers:

- A fresh state with a minimal environment: no `io`, `os`, `package`, `debug`
  or `load` unless the product requires them.
- An instruction or time budget enforced by a debug hook, so an infinite loop
  cannot pin a server thread.
- A memory budget enforced by a custom allocator, not by trusting the script.
- No native modules and no FFI in the untrusted context.
- OS-level isolation for hostile code: a separate process, container or
  sandbox with restricted filesystem and network access.
- A clear policy for what the script may return and how the host validates it.

```lua
-- Host-side sketch, not a complete sandbox.
local allowed = { math = true, string = true, table = true, utf8 = true }
local env = {}
for name, module in pairs(allowed) do
  env[name] = _G[name]
end
setmetatable(env, { __index = function() error("global access denied", 2) end })

local chunk, err = loadfile("untrusted.lua", "t", env)
if not chunk then return nil, err end
return pcall(chunk)
```

This sketch still needs an instruction hook and a memory limit. It also assumes
the host has not exposed dangerous functions through `env` or userdata. Do not
describe a Lua sandbox as a security boundary unless the process boundary is
part of the design.

## Performance

Lua performance is usually dominated by table access, string allocation,
garbage collection and the host boundary. Common improvements:

- Avoid creating a new table for every iteration in a hot loop; reuse a table
  when ownership is clear.
- Use array-like tables for sequences and avoid holes.
- Prefer locals to repeated global lookups in hot code.
- Avoid concatenating large strings in a loop; collect parts and concatenate
  once when the result size is known.
- Keep the number of host calls low, but do not batch so much that an error
  loses the context needed to diagnose it.
- Measure the interpreter you actually ship. A LuaJIT benchmark is not a
  measurement of the reference interpreter, and a microbenchmark is not a
  workload.

Use `os.clock` only for CPU time in a single process; it is not a wall-clock
timer and its resolution varies by platform. For production measurements, use
the host's profiler and record the script version, workload and interpreter.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Script returns `nil` where the host expected a table | The chunk returned nothing or returned a different type | Check the result type and return an explicit table or error |
| Host crashes after a script error | The error was not called through a protected call, or the panic handler aborted | Use `lua_pcall`, report the error, and close the state cleanly |
| Stack overflow or memory growth in the host | Pushed values were not popped, or a reference was kept after collection | Track the stack top, scope pushes, anchor strings or copy them |
| Infinite loop hangs the application | No instruction budget or timeout | Add a debug hook or run untrusted scripts in a separate process |
| Sandbox escape through a library | `os`, `io`, `package` or a native module remained reachable | Remove the library, audit exposed userdata and use OS isolation |
| Nondeterministic output between runs | `pairs` iteration order or hash randomization | Sort keys before output and avoid relying on table order |
| LuaJIT-only syntax fails in the reference interpreter | FFI or implementation-specific extension | Detect the implementation and keep portable code separate |
| Mod works locally but not in the shipped build | `package.path` or working directory differs | Resolve module paths from the application data directory, not the cwd |

## Verification

This batch is documentation-only. No Lua code or C host on this page was
compiled or executed, and no benchmark was run. Verify the following against
the interpreter and host you actually ship:

```bash
lua -v
luac -p scripts/init.lua
lua -e 'print(_VERSION)'
lua tests/run.lua
```

For an embedded host, build the host, run the valid configuration, then run a
missing file, a syntax error, a wrong result type and a script that calls an
unexposed global. Confirm that each failure is reported without a crash, that
the stack is balanced, and that the state closes cleanly. For a sandbox, test
the escape paths you claim to block, including `os`, `io`, `package`, `debug`
and native modules; a test that only checks a denied global is not enough.

## Sources

- Lua documentation: <https://www.lua.org/docs.html>
- Lua reference manual: <https://www.lua.org/manual/5.4/manual.html>
- LuaJIT FFI: <https://luajit.org/ext_ffi.html>
- Programming in Lua: <https://www.lua.org/pil/>

## Related

- `references/languages/families/scripting.md` — Lua in the wider automation
  and shell landscape.
- `references/application-types/games/game-development.md` — scripting,
  content pipelines and engine integration.
- `references/engineering/security/quality-security.md` — threat modelling,
  sandboxing and input-boundary review.
