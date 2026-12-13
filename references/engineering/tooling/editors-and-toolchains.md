---
title: "Editors, IDEs and language tooling"
topic: "engineering/tooling/editors-and-toolchains"
scope: "Configuring VS Code, Visual Studio, JetBrains, Neovim and Qt Creator with working LSP, DAP and build integration"
status: researched
last_verified: 2026-12-04
confidence: medium
sources:
  - https://code.visualstudio.com/docs
  - https://learn.microsoft.com/en-us/visualstudio/
  - https://www.jetbrains.com/help/
  - https://neovim.io/doc/
  - https://microsoft.github.io/language-server-protocol/
  - https://microsoft.github.io/debug-adapter-protocol/
  - https://clangd.llvm.org/
related:
  - references/engineering/tooling/build-systems.md
  - references/engineering/tooling/compilers-and-linking.md
  - references/engineering/debugging/debugging.md
---

# Editors and toolchains

An editor is a thin client over four services: a language server for
understanding code, a debug adapter for running it, a formatter/linter for
style, and a task runner for building it. Once those are configured against the
project's *actual* toolchain, most "the IDE is broken" problems disappear.
Configuration is editor-specific; the underlying services are not.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model: LSP and DAP](#the-model-lsp-and-dap)
- [Visual Studio Code](#visual-studio-code)
- [Visual Studio](#visual-studio)
- [JetBrains IDEs](#jetbrains-ides)
- [Neovim and Vim](#neovim-and-vim)
- [Zed, Kate and Qt Creator](#zed-kate-and-qt-creator)
- [Formatting, linting and saving](#formatting-linting-and-saving)
- [Large repositories](#large-repositories)
- [Remote and container development](#remote-and-container-development)
- [Troubleshooting](#troubleshooting)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Setting up a project so completion, navigation, diagnostics and debugging work.
- A language server cannot find headers, modules or the right compiler.
- Breakpoints are unbound, the debugger attaches to the wrong process, or
  sources do not match the binary.
- Choosing an editor for a language or platform.
- Making formatter/linter behaviour match CI.

The build itself belongs in `references/engineering/tooling/build-systems.md`; compiler and
symbol problems in `references/engineering/tooling/compilers-and-linking.md`.

## The model: LSP and DAP

**Language Server Protocol (LSP)** standardises diagnostics, completion, hover,
definition, references, rename, formatting and code actions. The editor is the
client; a per-language server does the analysis.

```text
editor  <--JSON-RPC-->  language server  -->  compiler/index/sdk
```

Key consequences:

- The server needs to know the **project root** and the **compilation flags**.
  Without them it guesses, and guesses produce phantom errors.
- For C/C++, `compile_commands.json` is the contract. Generate it from CMake
  (`-DCMAKE_EXPORT_COMPILE_COMMANDS=ON`), Meson, Bazel (`bazel-compile-commands`)
  or `bear -- make`.
- For Rust, `rust-analyzer` reads `Cargo.toml` and the workspace; open the
  workspace root, not a single file.
- For TypeScript, the server uses `tsconfig.json`; a file outside the project's
  `include` gets an inferred project with different settings.
- For Python, the server must be pointed at the project's virtual environment,
  not the system interpreter.

**Debug Adapter Protocol (DAP)** standardises breakpoints, stepping, variables,
threads and evaluation. The adapter wraps GDB, LLDB, WinDbg, the JVM debugger,
`debugpy`, Node's inspector or a runtime-specific debugger.

```text
editor  <--DAP-->  debug adapter  -->  gdb/lldb/debugpy/node/...
```

A debugger that "does not stop at breakpoints" usually has a source/binary
mismatch, missing symbols, an optimised build, or a path mapping problem between
the machine that built the code and the machine running it.

## Visual Studio Code

VS Code is a client; install the language extension and point it at the right
toolchain. Commit `.vscode/` files when the settings are project requirements,
and keep personal preferences in user settings.

```json
// .vscode/settings.json
{
  "editor.formatOnSave": true,
  "editor.codeActionsOnSave": { "source.fixAll": "explicit" },
  "files.exclude": { "**/target": true, "**/node_modules": true },
  "search.exclude": { "**/dist": true, "**/build": true },
  "rust-analyzer.cargo.features": "all",
  "clangd.arguments": [
    "--compile-commands-dir=${workspaceFolder}/build",
    "--background-index",
    "--clang-tidy"
  ],
  "python.defaultInterpreterPath": "${workspaceFolder}/.venv/bin/python",
  "[typescript]": { "editor.defaultFormatter": "esbenp.prettier-vscode" }
}
```

```json
// .vscode/tasks.json: use the project's real build command
{
  "version": "2.0.0",
  "tasks": [
    {
      "label": "build",
      "type": "shell",
      "command": "cmake --build build --parallel",
      "group": { "kind": "build", "isDefault": true },
      "problemMatcher": ["$gcc"]
    },
    {
      "label": "test",
      "type": "shell",
      "command": "ctest --test-dir build --output-on-failure",
      "group": { "kind": "test", "isDefault": true }
    }
  ]
}
```

```json
// .vscode/launch.json: native debugging with CodeLLDB or cppdbg
{
  "version": "0.2.0",
  "configurations": [
    {
      "name": "Debug (LLDB)",
      "type": "lldb",
      "request": "launch",
      "program": "${workspaceFolder}/build/myapp",
      "args": ["--config", "test.toml"],
      "cwd": "${workspaceFolder}",
      "preLaunchTask": "build"
    },
    {
      "name": "Debug (GDB)",
      "type": "cppdbg",
      "request": "launch",
      "program": "${workspaceFolder}/build/myapp",
      "MIMode": "gdb",
      "miDebuggerPath": "/usr/bin/gdb",
      "setupCommands": [
        { "text": "-enable-pretty-printing", "ignoreFailures": true }
      ]
    },
    {
      "name": "Python: current file",
      "type": "debugpy",
      "request": "launch",
      "program": "${file}",
      "console": "integratedTerminal"
    }
  ]
}
```

For Node/TypeScript, use `"type": "node"` with `"runtimeArgs": ["--enable-source-maps"]`
or attach to `node --inspect`. For Go, use Delve (`"type": "go"`). For .NET, use
the C# extension (`"type": "coreclr"`).

Remote development:

- **WSL**: `code .` from inside the WSL filesystem; extensions run on the remote
  side. Keep sources in the Linux filesystem for performance, not `/mnt/c`.
- **SSH**: Remote-SSH runs the server on the target; toolchains and debuggers
  must exist there.
- **Dev container**: `.devcontainer/devcontainer.json` pins the image and
  features; the editor installs extensions inside the container.

## Visual Studio

Visual Studio is the strongest option for Windows-native C++, .NET desktop and
mixed-mode debugging. Install workloads rather than individual components:
"Desktop development with C++", ".NET desktop development", "Universal Windows
Platform development" or "ASP.NET and web development" as needed.

- **Toolset**: Project → Properties → General → Platform Toolset selects MSVC
  version. `vcpkg` integrates via the "vcpkg" property page or a manifest
  (`vcpkg.json`).
- **Debugging**: mixed-mode (managed + native) needs "Enable native code
  debugging"; symbol servers are configured under Debugging → Symbols.
- **CMake**: open the folder directly; Visual Studio reads `CMakePresets.json`
  and provides target selection without a `.sln`.
- **Diagnostics**: Diagnostic Tools shows CPU and memory while debugging;
  Performance Profiler offers CPU usage, memory, and instrumentation.
- **Build output**: use the Error List filters; `Ctrl+Alt+O` for output, and
  `MSBuild project build output verbosity` for the actual command line.

For reproducible CI, build with `msbuild`/`dotnet build` and the same
configuration; the IDE's incremental state (`bin/`, `obj/`, `.vs/`) is not part
of the build definition.

## JetBrains IDEs

| IDE | Primary use |
| --- | --- |
| IntelliJ IDEA | Java, Kotlin, JVM services |
| CLion | C and C++ (CMake, Meson, Makefile, compilation database) |
| RustRover | Rust and Cargo |
| Rider | .NET, Unity, Unreal |
| PyCharm | Python |
| WebStorm | JavaScript/TypeScript |
| GoLand | Go |
| Android Studio | Android, Kotlin/Java |

Configuration that prevents most problems:

- Set the **project SDK/toolchain** explicitly (JDK, Python interpreter,
  Rust toolchain, MSVC/MinGW). The IDE will otherwise use a bundled runtime.
- Import the build as the project model (Gradle/Maven/CMake/Cargo) rather than
  opening a folder and letting the IDE index it as plain files.
- CLion: set the CMake profile (build type, toolchain, environment) and enable
  "Compilation Database" if another tool needs it.
- Rider: set the MSBuild version and the target framework; Unity/Unreal need
  the game-specific plugin and generated project files.
- Disable "build project automatically" on large repositories if it fights the
  command-line build.

Debug configurations are per run configuration; use the same environment
variables, working directory and arguments as the real application.

## Neovim and Vim

Neovim has built-in LSP and diagnostic support; plugins add completion, DAP and
navigation. A minimal configuration that works without a plugin manager:

```lua
-- ~/.config/nvim/init.lua (excerpt)
vim.o.number = true
vim.o.signcolumn = "yes"
vim.o.updatetime = 250
vim.diagnostic.config({ virtual_text = true })

-- Rust: start rust-analyzer for Rust buffers in the project root
vim.api.nvim_create_autocmd("FileType", {
  pattern = "rust",
  callback = function()
    vim.lsp.start({
      name = "rust-analyzer",
      cmd = { "rust-analyzer" },
      root_dir = vim.fs.dirname(vim.fs.find({ "Cargo.toml" }, { upward = true })[1]),
    })
  end,
})

-- C/C++: clangd reads compile_commands.json from the build directory
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "c", "cpp" },
  callback = function()
    vim.lsp.start({
      name = "clangd",
      cmd = { "clangd", "--background-index", "--compile-commands-dir=build" },
      root_dir = vim.fs.dirname(vim.fs.find({ "compile_commands.json", ".git" },
                                           { upward = true })[1]),
    })
  end,
})

vim.keymap.set("n", "gd", vim.lsp.buf.definition)
vim.keymap.set("n", "gr", vim.lsp.buf.references)
vim.keymap.set("n", "K", vim.lsp.buf.hover)
vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename)
vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action)
```

Debugging with `nvim-dap` requires an adapter definition and a configuration:

```lua
local dap = require("dap")
dap.adapters.codelldb = {
  type = "server",
  port = "${port}",
  executable = { command = "codelldb", args = { "--port", "${port}" } },
}
dap.configurations.rust = {
  {
    name = "Launch",
    type = "codelldb",
    request = "launch",
    program = function() return vim.fn.getcwd() .. "/target/debug/myapp" end,
    cwd = "${workspaceFolder}",
    stopOnEntry = false,
  },
}
```

Vim (not Neovim) can use LSP through `vim-lsp` or `coc.nvim`, but the built-in
path is Neovim's. For either, `:make` with `makeprg` set to the real build
command and `errorformat` set to the compiler's output is still a reliable
fallback.

Useful commands: `:checkhealth` (Neovim), `:LspInfo`, `:lua vim.lsp.buf.format()`,
`:copen` after `:make`, and `:terminal` for a shell in the project.

## Zed, Kate and Qt Creator

- **Zed** uses LSP and tree-sitter; configure language servers in
  `settings.json` under `lsp`, and use its built-in task runner for build/test.
  It is fast on large repositories and strong on collaborative editing.
- **Kate** has LSP client support, an integrated terminal and session handling;
  it fits KDE Plasma and Wayland well and reads `compile_commands.json` through
  the C/C++ LSP configuration.
- **Qt Creator** is the reference IDE for Qt: it understands `.pro`/CMake
  projects, Qt Designer `.ui` files, QML, and the Qt debugger helpers
  (`QObject` introspection, pretty printers). Select the Qt kit explicitly; a
  wrong kit produces "unknown module" errors even when the build works.

## Formatting, linting and saving

| Language | Formatter | Linter |
| --- | --- | --- |
| Rust | `rustfmt` | `clippy` |
| C/C++ | `clang-format` | `clang-tidy`, compiler warnings |
| Go | `gofmt`/`goimports` | `go vet`, `staticcheck` |
| Python | `ruff format` or `black` | `ruff check`, `mypy`/`pyright` |
| TypeScript | Prettier/Biome | ESLint/Biome, `tsc --noEmit` |
| Java/Kotlin | `google-java-format`, `ktlint` | SpotBugs, detekt |
| C# | `dotnet format` | Roslyn analyzers |
| PHP | `php-cs-fixer` | PHPStan/Psalm |
| Ruby | `rubocop -a` | RuboCop |

Rules:

- **One formatter per repository**, configured by a committed file
  (`.rustfmt.toml`, `.clang-format`, `ruff.toml`, `.prettierrc`, `.editorconfig`).
- **Format on save is a convenience, not the gate.** CI should run the formatter
  in check mode, and the editor should use the same version.
- **Do not reformat unrelated files** in a functional change; it destroys the
  diff and the review.
- Fix lint findings rather than disabling rules. If a suppression is justified,
  scope it narrowly and say why.
- `--fix`/`-a` can change semantics in rare cases; review the diff.

## Large repositories

- Exclude build outputs and dependencies from indexing and search
  (`target/`, `node_modules/`, `build/`, `dist/`, `.venv/`, `vendor/`).
- Open the workspace root, not the parent directory containing many projects.
- For C/C++, generate one `compile_commands.json` per build directory and point
  the server at the matching one.
- For monorepos, use the build system's project model (Cargo workspace, Gradle
  composite, Bazel query, Nx/Turborepo) instead of indexing every file.
- Increase watcher limits on Linux
  (`fs.inotify.max_user_watches`) only when the editor genuinely needs it.
- Remote development moves indexing CPU and memory off the laptop.

## Remote and container development

| Setup | Editor | What runs where |
| --- | --- | --- |
| WSL | VS Code Remote-WSL, JetBrains Gateway | Server and toolchain in WSL; UI on Windows |
| SSH | VS Code Remote-SSH, JetBrains Gateway, Neovim over SSH | Toolchain on the remote host |
| Dev container | VS Code Dev Containers, JetBrains Gateway | Everything in the container |
| Nix shell | Any editor launched inside `nix develop` | Toolchain from the Nix store |

The debugger must run where the binary runs. A local VS Code attaching to a
remote process needs a debug adapter on the remote side and correct source path
mapping. For containers, mount the source at the same path as the build, or set
`sourceFileMap`/`pathMappings`.

## Troubleshooting

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Completion works, includes are red | Language server not using the project flags | Generate and point at `compile_commands.json`; set the CMake preset |
| "No such file or directory" on a system header | Wrong sysroot/compiler | Select the correct toolchain/kit; check `CMAKE_CXX_COMPILER` |
| Breakpoints unbound | No debug symbols, optimised code, wrong binary | Build `-O0 -g`; verify the program path; reload symbols |
| Debugger attaches but cannot stop | Permissions (`ptrace_scope`), hardened runtime, session 0 | Adjust `kernel.yama.ptrace_scope`; sign with debug entitlement; run interactively |
| Go to definition jumps to the wrong file | Duplicate symbols or stale index | Clear the index/cache; check the server root |
| Python imports unresolved | Wrong interpreter/venv | Point the server at `.venv`; run from the project root |
| TypeScript errors differ from `tsc` | Editor TS version or tsconfig mismatch | Select the workspace TypeScript version; open the project root |
| Build task uses the wrong SDK | PATH/IDE environment differs from the shell | Print `which`/`where` and the version in the task; set absolute paths |
| Editor slow or out of memory | Indexing build outputs and dependencies | Add exclusions; open a narrower root |
| Formatting differs from CI | Different formatter version/config | Pin the version; commit the config; run in CI check mode |

## Verification

```bash
# Language servers are installed and resolvable
rust-analyzer --version
clangd --version
pyright --version
node --version

# C/C++ server sees the project's flags
clangd --check=src/main.cpp --compile-commands-dir=build

# The build the editor uses is the build CI uses
cmake --build build --parallel
ctest --test-dir build --output-on-failure

# Neovim health (headless)
nvim --headless "+checkhealth" +qa
```

For an editor setup change, verify navigation, one diagnostic, one rename across
files, and one debug session that stops at a breakpoint in the real binary.
Configuration that merely opens the project is not verified tooling.

## Sources

- VS Code documentation (tasks, launch configurations, remote development,
  dev containers).
- Visual Studio documentation (workloads, CMake presets, debugger, profiling).
- JetBrains IDE documentation (toolchains, run configurations, remote
  development).
- Neovim documentation (`vim.lsp`, diagnostics, `:checkhealth`).
- Language Server Protocol specification.
- Debug Adapter Protocol specification.
- clangd documentation (`compile_commands.json`, `--check`, background index).

## Related

- `references/engineering/tooling/build-systems.md` — producing the build files editors consume.
- `references/engineering/tooling/compilers-and-linking.md` — symbols and debug info.
- `references/engineering/debugging/debugging.md` — what to do once the debugger attaches.
- `references/platforms/wsl-containers/wsl-and-containers.md` — remote development hosts.
