---
title: "Scripting and automation languages"
topic: "languages/families/scripting"
scope: "Bash, Fish, Zsh, PowerShell, Lua, Perl, Tcl, AWK and AutoHotkey for automation that has to survive real machines"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://www.gnu.org/software/bash/manual/bash.html
  - https://fishshell.com/docs/current/
  - https://zsh.sourceforge.io/Doc/
  - https://learn.microsoft.com/en-us/powershell/
  - https://www.lua.org/manual/5.4/
  - https://perldoc.perl.org/
  - https://www.tcl.tk/man/
  - https://www.gnu.org/software/gawk/manual/gawk.html
  - https://www.autohotkey.com/docs/v2/
  - https://www.shellcheck.net/
  - https://bats-core.readthedocs.io/
related:
  - references/platforms/linux/linux.md
  - references/platforms/windows/windows.md
  - references/engineering/testing/testing.md
  - references/engineering/security/quality-security.md
---

# Scripting and automation languages

Automation code outlives the task that created it. A ten-line deploy script
becomes the only documented release procedure, then acquires an argument
parser, a retry loop and a credential path. The languages here are chosen
because they are already on the machine or because they make a specific kind of
automation cheap; the engineering problem is making them safe when paths
contain spaces, commands fail, and the script runs as a different user.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Choosing the tool](#choosing-the-tool)
- [Bash](#bash)
- [Fish](#fish)
- [Zsh](#zsh)
- [PowerShell](#powershell)
- [Nushell, xonsh and Elvish](#nushell-xonsh-and-elvish)
- [Deno scripting](#deno-scripting)
- [Groovy and BeanShell on the JVM](#groovy-and-beanshell-on-the-jvm)
- [AppleScript and JXA](#applescript-and-jxa)
- [Lua](#lua)
- [Perl](#perl)
- [Tcl and Expect](#tcl-and-expect)
- [AWK](#awk)
- [AutoHotkey](#autohotkey)
- [Security rules for every script](#security-rules-for-every-script)
- [Linux and Windows notes](#linux-and-windows-notes)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- You are writing a build, deployment, backup or maintenance script and need it
  to fail loudly instead of corrupting state.
- A script works in your shell but fails under cron, systemd, CI or another
  user.
- You need to choose between Bash, Fish, PowerShell and a real language.
- You are porting automation between Linux and Windows.
- For interactive shell configuration rather than scripting, see
  `references/platforms/linux/desktop.md`; for process control, see
  `references/platforms/linux/linux.md`.

## Choosing the tool

| Need | Default | Use something else when |
| --- | --- | --- |
| Linux service glue, CI steps | POSIX `sh` or Bash | Logic exceeds ~100 lines or needs data structures |
| Interactive shell on Linux | Fish or Zsh | You must run POSIX snippets verbatim |
| Windows administration | PowerShell 7 (`pwsh`) | A Windows-only API requires Windows PowerShell 5.1 |
| Cross-platform automation | Python or Go | The target has no runtime and you cannot ship one |
| Embedding in a C/C++/game app | Lua | You need threads or a large standard library |
| Text transformation on streams | AWK | The transformation needs state across files or types |
| Legacy Unix text processing | Perl | New code, unless the surrounding system is Perl |
| Driving interactive programs | Expect/Tcl | The program has a non-interactive API |
| Windows desktop automation | AutoHotkey v2 | The task can be done by a proper API or scheduled task |

A useful rule: **if the script needs to parse JSON, handle signals, retry with
backoff and keep state, write it in Python or Go.** Shell is excellent at
composing programs and poor at being a programming language.

## Bash

Bash is the default on most Linux systems and available on macOS (old version)
and Windows through Git Bash/WSL. `#!/bin/sh` is not Bash: on Debian/Ubuntu it
is `dash`, which lacks arrays, `local`, `[[ ]]` and `pipefail`.

A defensible script skeleton:

```bash
#!/usr/bin/env bash
set -euo pipefail
IFS=$'\n\t'

readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly LOG_FILE="${TMPDIR:-/tmp}/deploy.$$.log"

cleanup() {
    local status=$?
    rm -rf -- "${WORK_DIR:-}"
    exit "$status"
}
trap cleanup EXIT INT TERM

main() {
    local target="${1:?usage: deploy.sh <target> [--dry-run]}"
    local dry_run=0
    [[ "${2:-}" == "--dry-run" ]] && dry_run=1

    if (( dry_run )); then
        printf 'would deploy %s\n' "$target"
        return 0
    fi
    # ...
}

main "$@"
```

**What `set -e` does not do.** It does not exit when a command is part of a
condition (`if cmd; then`), on the left of `&&`/`||`, negated with `!`, or in
some command-substitution contexts. It also does not catch a failure in the
middle of a pipeline unless `pipefail` is set — and `pipefail` changes which
status the pipeline reports. Do not treat `set -e` as error handling; check the
commands whose failure matters.

```bash
# Wrong: the assignment masks curl's exit status.
local body="$(curl -fsS "$url")"

# Right: declare first, assign second, or use if.
local body
if ! body="$(curl -fsS "$url")"; then
    printf 'request failed: %s\n' "$url" >&2
    exit 1
fi
```

**Arrays and expansion.** Quote everything that can contain spaces. Use `--`
before paths so a filename beginning with `-` is not parsed as an option.

```bash
files=("$HOME/My Documents/a.txt" "/tmp/b.txt")
for file in "${files[@]}"; do
    printf '%s\n' "$file"
done

name="report.tar.gz"
printf '%s\n' "${name%%.*}"        # report
printf '%s\n' "${name##*.}"        # gz
printf '%s\n' "${name/report/summary}"  # summary.tar.gz
printf '%s\n' "${UNSET:-default}"  # default
```

`${arr[@]}` without quotes splits on IFS; `"${arr[*]}"` joins into one word.
`$*` and `$@` behave differently when quoted; use `"$@"` to forward arguments.

**Argument parsing.** `getopts` handles short options portably. Long options
need a manual loop:

```bash
positional=()
while (($#)); do
    case "$1" in
        --target) target="${2:?--target needs a value}"; shift 2 ;;
        --dry-run) dry_run=1; shift ;;
        -h|--help) usage; exit 0 ;;
        --) shift; break ;;
        -*) printf 'unknown option: %s\n' "$1" >&2; exit 2 ;;
        *) positional+=("$1"); shift ;;
    esac
done
```

**Temporary files and permissions.** Create with `mktemp`, not a predictable
name in `/tmp`; a predictable name is a symlink attack. Set `umask 077` before
writing secrets. Clean up with `trap`.

```bash
WORK_DIR="$(mktemp -d)"
umask 077
```

**Portability.** If the script starts with `#!/bin/sh`, use only POSIX
features: no arrays, no `local`, no `[[ ]]`, no `$'...'`, no process
substitution. `shellcheck -s sh script.sh` enforces much of this. If you need
Bash, say so in the shebang and check the version when using newer features.

## Fish

Fish is an interactive shell first. Its syntax is deliberately not POSIX:
variables are lists, `set` replaces assignment/export, command substitution uses
parentheses (recent versions also accept `$()`), and there is no word splitting
after expansion.

```fish
# ~/.config/fish/config.fish
set -gx EDITOR nvim
set -gx PAGER less
fish_add_path --global ~/.local/bin ~/.cargo/bin

abbr --add gs 'git status --short --branch'
abbr --add dc 'docker compose'

function ll --description 'Long listing, including hidden files'
    ls -lah $argv
end

function mkcd --description 'Create a directory and enter it'
    mkdir -p -- $argv[1]; and cd -- $argv[1]
end
```

Fish functions live in `~/.config/fish/functions/<name>.fish` and autoload.
Event handlers replace many prompt hacks:

```fish
function __check_toolchain --on-variable PWD
    status is-interactive; or return
    if test -f Cargo.toml
        set -gx RUST_BACKTRACE 1
    end
end
```

Fish is a poor choice for portable scripts: `/bin/sh` scripts and Bash snippets
from documentation will not run. Keep automation in Bash/POSIX and use Fish for
the interactive layer, or write Fish scripts and accept that they run only where
Fish is installed.

## Zsh

Zsh is Bash-compatible enough for interactive use but has a different startup
sequence. Knowing the order explains most "why is this variable set here"
questions:

| File | Loaded when |
| --- | --- |
| `/etc/zshenv`, `~/.zshenv` | Always, including non-interactive shells |
| `/etc/zprofile`, `~/.zprofile` | Login shells |
| `/etc/zshrc`, `~/.zshrc` | Interactive shells |
| `/etc/zlogin`, `~/.zlogin` | Login shells, after `.zshrc` |
| `~/.zlogout` | Login shell exit |

Keep `.zshenv` small and side-effect free: it runs for every script and every
non-interactive invocation. Put prompt, aliases and completion in `.zshrc`.

```zsh
# ~/.zshrc
autoload -Uz compinit && compinit
setopt autocd extendedglob hist_ignore_dups
bindkey -e
```

Zsh globbing is richer (`**/*.rs`, qualifiers like `*(.mh-1)`). Do not put Zsh
globs in a `#!/bin/sh` script.

## PowerShell

PowerShell passes objects through the pipeline, not text. That is the feature
that makes it worth learning, and the reason ported Bash habits produce
fragile scripts.

```powershell
#Requires -Version 7.0
param(
    [Parameter(Mandatory)][string]$Path,
    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

try {
    Get-ChildItem -LiteralPath $Path -File -Filter *.log |
        Where-Object { $_.Length -gt 1MB } |
        ForEach-Object {
            if ($DryRun) {
                Write-Host "would remove $($_.FullName)"
            } else {
                Remove-Item -LiteralPath $_.FullName -WhatIf:$false
            }
        }
}
catch {
    Write-Error "cleanup failed: $($_.Exception.Message)"
    exit 1
}
```

Error handling: `$ErrorActionPreference = 'Stop'` turns non-terminating errors
from cmdlets into terminating ones; a `try/catch` only catches terminating
errors. For a single call, pass `-ErrorAction Stop`. Native executables do not
throw: check `$LASTEXITCODE` after running one.

```powershell
& git status
if ($LASTEXITCODE -ne 0) { throw "git failed with $LASTEXITCODE" }
```

`pwsh` is PowerShell 7+, cross-platform; `powershell.exe` is Windows PowerShell
5.1, Windows-only and based on .NET Framework. A script that must run on both
should avoid 7-only syntax (`??`, `?.`, ternary `? :`, `ForEach-Object -Parallel`)
or declare `#Requires -Version 7.0`. Profiles are per-host and per-user:
`$PROFILE.CurrentUserAllHosts` is the usual place for aliases, not for logic a
scheduled task depends on.

## Nushell, xonsh and Elvish

A new generation of shells treats structured data as a first-class value rather
than re-parsing text for every pipeline stage. They are useful for interactive
work and automation, but they are not POSIX shells: scripts are not portable to
`sh`, and the startup/config model differs.

### Nushell

Nushell pipelines carry tables and records. Commands such as `ls`, `where`,
`select`, `sort-by` and `to json` operate on structured values.

```nu
ls | where size > 10kb | sort-by size | select name size
open Cargo.toml | get package.name
```

Install from a release or package manager; scripts run with
`nu script.nu`. The language has its own syntax for closures, variables and
external commands. Use `^command` to force an external program when a built-in
has the same name. It runs on Linux, macOS and Windows, which makes it attractive
for cross-platform operator tooling, but the ecosystem is younger than Bash.

### xonsh

xonsh is a Python-powered shell: Python expressions and subprocess syntax coexist
in one file. It is a good bridge for teams that already write Python but want
interactive shell ergonomics.

```python
# xonsh
files = $(ls *.log)
for path in files:
    print(path)
```

Install with `pip install xonsh` (or the distro package); configure
`~/.xonshrc`. A xonsh script is Python with shell extensions, so packaging it as
a normal Python CLI is often clearer than distributing `.xsh` files. Do not
assume Bash syntax works; quoting and subprocess semantics differ.

### Elvish

Elvish is a cross-platform shell with structured values, closures and a typed
expression language. It aims at composable interactive use rather than POSIX
compatibility.

```elvish
var files = (glob *.log)
each {|f| echo $f } $files
```

Install from releases or a package manager; run `elvish script.elv`. Its syntax
and standard library are its own. Choose it when its data model fits; do not
rewrite existing `sh` automation without a portability reason.

## Deno scripting

Deno runs TypeScript/JavaScript with a permission model. A script must be granted
filesystem, network, environment or subprocess access explicitly.

```ts
// greet.ts
const name = Deno.args[0] ?? "world";
console.log(`hello ${name}`);
```

```bash
deno run greet.ts alice
deno run --allow-read --allow-net script.ts
deno compile --allow-read script.ts   # produce a standalone binary
```

Deno's standard library and web APIs differ from Node's; native addons and many
Node globals are not available. Use it for small, permission-scoped automation
and portable scripts, not as a drop-in replacement for an existing Node service
without testing dependencies. `deno.json` pins tasks/imports; lockfile and
permission flags belong in the deployment command.

## Groovy and BeanShell on the JVM

Groovy scripts run on the JVM with optional static compilation and access to Java
libraries. `@Grab` can resolve a dependency at runtime, which is convenient for
tools and dangerous for reproducible production scripts.

```groovy
@Grab('org.apache.commons:commons-lang3:3.18.0')
import org.apache.commons.lang3.StringUtils
println StringUtils.capitalize('hello')
```

Run with `groovy script.groovy`; use the Groovy compiler or Gradle for a packaged
application. Groovy is also Gradle's build language, but build scripts and
application code have different classpaths and lifecycle.

BeanShell is an older JVM scripting interpreter (`bsh.Interpreter`). It is useful
only for maintaining legacy integrations; it has no modern module system and is
not a reason to start a new project. Prefer Groovy, Kotlin scripting or a small
Java CLI.

## AppleScript and JXA

AppleScript automates macOS applications through `osascript`; JXA (JavaScript
for Automation) exposes the same application scripting model with JavaScript
syntax. They are macOS-only and depend on the target app's scripting dictionary.

```applescript
osascript -e 'tell application "Finder" to get name of front window'
```

```bash
osascript -l JavaScript -e 'Application("Finder").windows[0].name()'
```

Automation requires user consent under macOS privacy controls (Automation,
Accessibility, Full Disk Access). Scripts that control the UI are brittle across
OS/app versions; prefer an application's CLI or API when one exists. Sign and
notarise distributed app bundles that embed automation, and test on the oldest
supported macOS version.

## Lua

Lua is designed for embedding. The interpreter is small, the C API is stable,
and the language has one data structure (the table) used for arrays, maps and
objects.

```lua
-- config.lua
local M = {}

function M.read(path)
    local file, err = io.open(path, "r")
    if not file then return nil, err end
    local contents = file:read("a")
    file:close()
    return contents
end

return M
```

```bash
lua -e 'print(_VERSION)'
luac -p script.lua        # syntax check only
lua script.lua
```

Embedding in C:

```c
#include <lua.h>
#include <lauxlib.h>
#include <lualib.h>

lua_State *L = luaL_newstate();
luaL_openlibs(L);
if (luaL_dofile(L, "script.lua") != LUA_OK) {
    fprintf(stderr, "%s\n", lua_tostring(L, -1));
}
lua_close(L);
```

LuaJIT is a separate implementation with a JIT and FFI; it is fast but lags
newer Lua language versions. Check which interpreter your host embeds before
using version-specific syntax. `package.path` controls module lookup; set it
explicitly in embedded applications rather than relying on the working
directory.

## Perl

Perl remains pervasive in legacy Unix tooling and is still effective for text
processing. Modern Perl means `strict`, `warnings`, lexical variables and CPAN
modules — not the pre-2000 style the language is mocked for.

```perl
#!/usr/bin/env perl
use strict;
use warnings;
use Getopt::Long qw(GetOptions);
use File::Temp qw(tempdir);

my $dry_run = 0;
GetOptions('dry-run' => \$dry_run) or die "bad options\n";

my $dir = tempdir(CLEANUP => 1);
print "temp: $dir\n";
```

```bash
perl -c script.pl          # compile check
perl -MJSON::PP -e 'print JSON::PP->new->encode({ok => 1})'
cpanm --installdeps .      # install dependencies from cpanfile
prove -l t/                # run tests
```

`cpanfile` plus `cpanm --installdeps .` is the closest thing to a lockfile-free
workflow; for reproducibility, pin versions with `cpanm --from` or use `carton`.
Perl's testing culture is strong: `Test::More`, `Test::Deep`, `Test::Exception`.

## Tcl and Expect

Tcl is an embeddable scripting language built around strings and commands. It is
still the language of `expect`, which automates interactive programs that have
no API.

```tcl
#!/usr/bin/env tclsh
set name "world"
puts "hello, $name"

proc greet {who} {
    return "hello, $who"
}
puts [greet "tcl"]
```

```tcl
# expect script: wait for a prompt, send a command, capture output
#!/usr/bin/expect -f
set timeout 20
spawn ssh user@example.test
expect "password:"
send "$env(SSH_PASSWORD)\r"
expect "$ "
send "uptime\r"
expect "$ "
send "exit\r"
expect eof
```

Expect scripts are brittle against prompt changes and are a poor way to
automate something that offers an API. Keep credentials out of the script;
read them from the environment or a secret manager, and remember that process
arguments are visible to other users.

## AWK

AWK is a record-and-field processor. It is the right tool for columnar text and
the wrong tool for structured formats such as JSON or CSV with quoted newlines.

```bash
# Sum the third column of a CSV with no quoted commas.
awk -F, 'NR > 1 { sum += $3 } END { printf "%.2f\n", sum }' sales.csv

# Print lines whose second field exceeds a threshold.
awk -F'\t' '$2 > 100 { print $1 }' metrics.tsv
```

`gawk` adds `gensub`, `BEGINFILE`, `FPAT` and CSV-ish handling; `mawk` is
faster but less featured; BusyBox awk is smaller still. If the script must run
everywhere, stay with POSIX awk features. For real CSV, use a language with a
CSV parser.

## AutoHotkey

AutoHotkey v2 automates the Windows desktop: hotkeys, window management, form
automation and small utilities. v2 syntax differs substantially from v1; do not
mix examples from the two.

```autohotkey
#Requires AutoHotkey v2.0
#SingleInstance Force

^!s:: {
    Send "^s"
}

^!t:: {
    MsgBox "Title: " A_ActiveWindow.Title
}
```

AHK is appropriate for personal productivity and internal Windows tooling. It
is not a reliable automation layer for a production service: window titles
change, focus is stolen, and the script depends on an interactive session. Use
the application's API, a scheduled task, or a proper Windows service for
unattended work.

## Security rules for every script

1. **Quote expansions.** `"$var"` and `"${arr[@]}"`; unquoted expansions undergo
   word splitting and globbing. In PowerShell, use `-LiteralPath` when the path
   is data, and `--%` only with care.
2. **Terminate options.** `rm -- "$path"`, `git checkout -- "$file"`. A path
   beginning with `-` is otherwise an option.
3. **Do not build shell commands from data.** Pass arrays to `exec`/`subprocess`
   instead of a string. If a shell is unavoidable, quote for that shell and
   never interpolate secrets.
4. **Validate before acting.** Resolve and check that a path is inside the
   intended directory; reject `..` traversal. Check that a variable is non-empty
   before using it in `rm -rf`.
5. **Use `mktemp` and `umask`.** Never write secrets to a predictable path.
6. **Keep secrets out of arguments and logs.** Arguments are visible in process
   listings; environment variables are visible to the same user. Prefer a file
   descriptor or a secret manager, and redact logs.
7. **Fail closed.** A failed precondition should exit non-zero, not continue
   with an empty variable.
8. **Pin the interpreter.** `#!/usr/bin/env bash` picks up the user's Bash; in
   cron or a container, use an absolute path if the environment is minimal.
9. **Do not run downloaded scripts blindly.** `curl ... | sh` executes whatever
   the server returns; download, verify a checksum or signature, inspect, then
   run.
10. **Respect the execution policy you rely on.** PowerShell's execution policy
    is a safety setting, not a security boundary; signed scripts and constrained
    language mode are the stronger controls.

## Linux and Windows notes

**Linux.** Scripts run under the user's shell; cron uses `/bin/sh` and a minimal
environment (no `PATH` additions from `.bashrc`). systemd units do not run a
login shell, so environment variables must be set in the unit. `systemd` also
kills the whole cgroup on stop, which is usually what you want. Line endings
must be LF; a CRLF shebang produces `bad interpreter: /usr/bin/env bash^M`.
Executables need the execute bit (`chmod +x`), and mounts can be `noexec`.

**Windows.** PowerShell 7 is the cross-platform default; Windows PowerShell 5.1
is still present on Windows 10/11 and Windows Server. Execution policy
(`Get-ExecutionPolicy -List`) blocks unsigned `.ps1` files by default in some
scopes. `.bat`/`.cmd` use `cmd.exe` syntax, not PowerShell; do not put
PowerShell syntax in a `.bat`. Git Bash and MSYS2 translate some paths
automatically, which can corrupt arguments that look like Unix paths; set
`MSYS_NO_PATHCONV=1` for those calls. WSL runs a Linux userland with its own
`/bin/sh`, so a script that works in WSL is not automatically a Windows script.

## Platform, packaging and security notes

This table is the short version of the cross-platform decisions for this
language. The sections above explain the language; this one names what changes
when the same code has to build on Linux and Windows and then ship.

| Concern | What to do |
| --- | --- |
| Linux | Bash/Fish/Zsh; `#!/usr/bin/env`; cron or systemd timers; `shellcheck`. |
| Windows | PowerShell 7; WSL for POSIX scripts; AutoHotkey is Windows-only. |
| Cross-compilation | Scripts are source: ship a POSIX subset or per-platform variants; do not assume GNU tools. |
| Packaging | Install script, PowerShell module, LuaRocks, CPAN, npm for JS CLIs. |
| Security | Quote expansions, use `--`, avoid `eval`, use `mktemp`, keep secrets out of argv and history. |
| Debugging | `bash -x`, careful `set -euo pipefail`, `Set-PSDebug`, `shellcheck`. |

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Works interactively, fails in cron | Different `PATH`, no shell profile, different cwd | Use absolute paths, set `PATH` in the script or unit, `cd` explicitly |
| `bad interpreter: ...^M` | CRLF line endings | Convert to LF, set `.gitattributes` |
| Script continues after a failed command | `set -e` exemption or missing `pipefail` | Check the command explicitly; add `pipefail` and test the pipeline |
| `rm: cannot remove '': No such file` | Unset variable expanded unquoted | `"${var:?message}"`, validate before destructive commands |
| Filename with spaces breaks | Unquoted expansion | Quote and use arrays |
| Bash script fails under `sh` | Used Bash-only features | Change shebang to bash or remove non-POSIX features |
| PowerShell catch never runs | Native command failed without a terminating error | Check `$LASTEXITCODE`; use `-ErrorAction Stop` for cmdlets |
| Fish rejects a copied snippet | POSIX syntax | Rewrite with `set`, `test`, `string`; or run it under `bash` |
| `curl | sh` installs the wrong thing | Remote content changed, no verification | Download, verify checksum/signature, then execute |

## Verification

```bash
# Bash / POSIX sh
bash -n script.sh                 # parse without executing
shellcheck script.sh              # static analysis, including quoting bugs
bash -x script.sh --dry-run       # trace execution while testing

# Fish
fish -n script.fish               # syntax check
fish --no-config script.fish      # run without user config

# Zsh
zsh -n script.zsh

# PowerShell
pwsh -NoProfile -Command '$PSVersionTable'
Invoke-ScriptAnalyzer -Path ./script.ps1   # PSScriptAnalyzer module
pwsh -NoProfile -File ./script.ps1 -DryRun

# Lua / Perl / Tcl
luac -p script.lua
perl -c script.pl
tclsh <<< 'puts [info patchlevel]'

# AWK
awk --version 2>/dev/null || awk -W version
```

Test the failure path deliberately: run the script with read-only directories,
a missing argument, a path containing a space, and a command that returns
non-zero. A script that has only been run on the happy path is untested, and
the damage happens on the unhappy path.

## Sources

- GNU Bash Reference Manual.
- Fish documentation; Zsh documentation.
- Microsoft PowerShell documentation and about_* topics.
- Lua 5.4 Reference Manual; Perl documentation (`perldoc`); Tcl/Tk manual.
- GNU Awk User's Guide; AutoHotkey v2 documentation.
- ShellCheck and Bats documentation.

## Related

- `references/platforms/linux/linux.md` — process, service and permission
  context in which scripts run.
- `references/platforms/windows/windows.md` — PowerShell, cmd and execution
  policy details.
- `references/engineering/testing/testing.md` — testing shell scripts with Bats and
  fixtures.
- `references/engineering/security/quality-security.md` — command injection, secrets and privileged
  automation.
