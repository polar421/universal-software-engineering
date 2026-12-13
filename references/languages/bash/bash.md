---
title: "Bash: expansion, process control and automation safety"
topic: "languages/bash/bash"
scope: "Bash as a command language: quoting and expansion, arrays, exit status, pipelines, traps, strict-mode limits, portability, testing and security"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.gnu.org/software/bash/manual/bash.html
  - https://pubs.opengroup.org/onlinepubs/9699919799/utilities/V3_chap02.html
  - https://mywiki.wooledge.org/BashFAQ
  - https://www.shellcheck.net/
  - https://bats-core.readthedocs.io/
  - https://www.gnu.org/software/coreutils/manual/coreutils.html
related:
  - references/languages/families/scripting.md
  - references/application-types/cli/cli-applications.md
  - references/platforms/linux/linux.md
  - references/engineering/security/quality-security.md
---

# Bash

Bash is a command language. Its job is to compose programs, files and
processes, not to be a general-purpose application runtime. Most serious shell
bugs come from the same small set of mechanisms: an unquoted expansion splits a
path, a pipeline hides a failure, a subshell loses a variable, or `set -e` does
not stop where the author assumed. This page covers those mechanisms and the
automation contract around them. Comparison with Fish, Zsh, PowerShell, Lua and
other scripting languages is in `references/languages/families/scripting.md`.

## Contents

[When to use](#when-to-use-this-page) · [The model](#the-model) · [Working knowledge](#working-knowledge) · [Testing and debugging](#testing-and-debugging) · [Security](#security) · [Performance](#performance) · [Failure modes](#failure-modes) · [Verification](#verification) · [Sources](#sources) · [Related](#related)

## When to use this page

- Writing a build, deployment, backup or maintenance script that must fail
  safely.
- A script works interactively but fails under cron, systemd, CI or another
  user.
- Debugging word splitting, globbing, array expansion or a pipeline status.
- Deciding whether a task should stay in Bash or move to Python or Go.
- Reviewing a script that uses `eval`, `sudo`, `curl | sh` or untrusted paths.
- Porting a script between Linux, macOS, WSL and a minimal container.

## The model

### The shell expands before it executes

Bash reads a command, performs expansions, then runs the resulting words. The
order matters:

1. Brace expansion.
2. Tilde expansion.
3. Parameter, command and arithmetic expansion.
4. Word splitting.
5. Pathname expansion (globbing).
6. Quote removal.

Word splitting and globbing happen after unquoted parameter expansion. That is
why `$file` can become two arguments or a list of matching paths. `"$file"`
preserves it as one argument. `"$@"` expands to the positional parameters as
separate arguments; `"$*"` joins them into one.

```bash
# Wrong for paths with spaces or glob characters.
for file in $files; do
    printf '%s\n' "$file"
done

# Right when the array is the intended list.
for file in "${files[@]}"; do
    printf '%s\n' "$file"
done
```

Command substitution strips trailing newlines. Do not use it to carry binary
data. Use a file or a pipe. Arithmetic expansion is integer-only; use a real
language for decimal or financial work.

### Exit status and control flow

Every command returns a status: zero for success, non-zero for failure. `if`,
`while`, `until`, `&&` and `||` test that status. A pipeline normally returns the
status of its last command; `set -o pipefail` makes it return the last
(rightmost) command that exited non-zero, or zero if all commands succeeded.

`set -e` exits on an unhandled failing command, but it is not a complete error
system. It does not trigger for a command in an `if` condition, a `while`
condition, a `&&`/`||` list except the final command, or a command whose status
is inverted with `!`. A failure inside command substitution can also be missed.
Do not treat `set -e` as proof that every step was checked. Write explicit
`|| exit` or `if ! command; then ... fi` for steps whose failure matters.

Functions have their own positional parameters and return status. `return`
takes an integer status, not arbitrary text. Put output on stdout and status in
the return value; do not mix them.

### Pipelines, subshells and signals

Each part of a pipeline normally runs in a subshell. A variable assigned inside
a pipeline is not visible after the pipeline unless the shell supports and
enables `lastpipe`, or the pipeline is restructured. The same applies to a
command substitution, `(...)` and most background jobs.

Use `PIPESTATUS` immediately after a pipeline to inspect every stage. Use
`trap` to clean up temporary files and to handle `INT`, `TERM` and `EXIT`.
Signal handling is not a substitute for idempotent operations: a process can be
killed while a file write is in progress.

```bash
tmp=$(mktemp -d) || exit 1
trap 'rm -rf -- "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
```

`mktemp -d` creates a private directory. Do not build a predictable temp name
from `$$`; another process can create it first. Quote and `--`-guard paths so a
name beginning with `-` is not parsed as an option.

### Bash is not POSIX shell

`/bin/sh` may be dash, ash, BusyBox or another implementation. Arrays,
`[[ ... ]]`, `local`, process substitution, `pipefail` and `<<<` are not POSIX.
Use `#!/usr/bin/env bash` when the script needs Bash, and test the target
system. A macOS machine may ship Bash 3.2, so check `bash --version` before using
newer syntax. If the script must run in a minimal container, use `/bin/sh` and
stay inside POSIX, or install a known shell.

## Working knowledge

### A strict template with explicit limits

```bash
#!/usr/bin/env bash
set -Eeuo pipefail
IFS=$'\n\t'

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

need() {
    command -v "$1" >/dev/null 2>&1 || die "missing command: $1"
}

need git
need jq
```

`set -u` catches unset variables. `${var:-default}` supplies a default;
`${var:?message}` stops with a message. `set -E` makes the `ERR` trap inherit
into functions and subshells. `set -o pipefail` is Bash-specific.

This template is a starting point, not a proof. Test the failure paths. A
script that prints a clear error and exits non-zero is safer than one that
continues after a failed copy.

### Arguments, arrays and files

```bash
usage() {
    printf 'usage: %s [--dry-run] <source> <destination>\n' "${0##*/}" >&2
}

dry_run=0
while (($#)); do
    case "$1" in
        --dry-run) dry_run=1; shift ;;
        -h|--help) usage; exit 0 ;;
        --) shift; break ;;
        -*) die "unknown option: $1" ;;
        *) break ;;
    esac
done

(($# == 2)) || { usage; exit 2; }
source_dir=$1
destination_dir=$2

[[ -d "$source_dir" ]] || die "not a directory: $source_dir"
mkdir -p -- "$destination_dir"
```

Use `--` before operands that may begin with `-`. Store lists in arrays, not in
space-separated strings. For a set of paths, null-delimit them:

```bash
find "$source_dir" -type f -print0 |
while IFS= read -r -d '' file; do
    printf 'copy %s\n' "$file"
done
```

This loop still runs in a subshell in some shells. Use process substitution or
a temporary list when the loop must update outer state.

### Polyglot scripts and data

Do not parse JSON, YAML or HTML with `grep`, `sed` or `awk`. Use a real parser:
`jq` for JSON, a language library for YAML, and an XML parser for XML. Shell
quoting cannot repair a grammar it does not understand.

Keep secrets out of command lines and logs. A command-line argument is visible
to other local users through the process table on many systems. Prefer a
permission-restricted file, a file descriptor, or the tool's supported secret
input. Do not commit `.env` files.

### Cleanup and failure paths

Make cleanup idempotent and safe:

```bash
cleanup() {
    local status=$?
    if [[ -n ${workdir:-} && -d $workdir ]]; then
        rm -rf -- "$workdir"
    fi
    exit "$status"
}
trap cleanup EXIT
```

Do not put `rm -rf "$dir"` in a trap without checking that `dir` is set and is
the intended directory. An unset variable under `set -u` helps, but a wrong
value does not. Resolve the path, verify it is below the intended root, and
refuse unexpected values.

## Testing and debugging

- `bash -n script.sh` checks syntax without running it.
- `shellcheck script.sh` finds quoting, portability and common logic errors.
  Fix findings or write a justified suppression next to the line.
- `bash -x script.sh` prints expanded commands. Set `PS4` to include the source
  line, for example `PS4='+ ${BASH_SOURCE[0]}:${LINENO}: '`.
- `trap 'printf ...' DEBUG` gives targeted tracing without rewriting the
  script.
- Test with `dash`, `busybox ash` or the target container shell when the script
  claims POSIX compatibility.
- Use Bats or a small test harness with temporary directories. Assert exit
  status, stdout, stderr and side effects separately.
- Test paths containing spaces, newlines, leading `-`, glob characters and
  non-ASCII bytes. Test a missing command, a failed pipeline and a read-only
  destination.

A successful `bash -n` only proves that Bash can parse the file. It does not
prove that the commands exist, that the paths are correct, or that the script
is safe to run as root.

## Security

- Quote expansions unless splitting or globbing is explicitly intended.
- Never pass untrusted data to `eval`, `bash -c`, `ssh` remote commands or a
  shell string. Use argument arrays.
- Use `--` for commands that accept it, and validate paths against an allowed
  root.
- Set a restrictive `umask` for files that contain secrets or private data.
- Do not use `curl ... | sh`. Download, verify a signature or checksum, inspect,
  then run a known file.
- Control `PATH` in privileged scripts. Use absolute paths for security-critical
  commands, or a fixed trusted PATH.
- Avoid `sudo` inside a script unless the script is designed for it. A script
  that silently escalates is hard to audit.
- Treat archive extraction as hostile input: check for absolute paths, `..`,
  symlinks and device files before extracting.
- Do not log secrets, tokens or full environment dumps. Redact before logging.

## Performance

Shell is fast at starting processes and slow at doing per-item work in a loop.
A loop that starts `sed`, `awk`, `grep` or `curl` once per row can be orders of
magnitude slower than one bulk command. Measure with `time` and compare the same
workload:

- Prefer one `find ... -exec cmd {} +` or `xargs -0` batch over a per-file
  process.
- Use shell builtins for string and arithmetic work in small loops.
- Avoid command substitution inside a hot loop when a single command can
  produce the list.
- Use `xargs -P` for independent work, but bound concurrency and preserve
  output ordering when it matters.
- Do not optimise a script that spends its time waiting for a network service.
  Measure the service and the script separately.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Script works by hand, fails in cron | Different PATH, shell, HOME or working directory | Set an explicit PATH and absolute paths; test in the target environment |
| A path with spaces becomes two arguments | Unquoted expansion | Quote `"$var"` and use arrays |
| Pipeline succeeds although a stage failed | Only the last status is checked | Enable `pipefail` and inspect `PIPESTATUS` |
| Variable is empty after a `while read` loop | The pipeline ran in a subshell | Restructure, use process substitution, or write results to a file |
| `set -e` did not stop the script | The failing command was in a condition or a tested list | Check the status explicitly |
| `rm -rf` removed the wrong path | Unset or untrusted variable | Validate the path, use a fixed root, quote and `--` |
| Script behaves differently on macOS or Alpine | Bash version or non-POSIX syntax | Check `bash --version` or use POSIX `sh` and test there |

## Verification

This page is documentation-only and none of its examples were executed in this
batch. To verify a script in a real project:

```bash
bash --version
bash -n script.sh
shellcheck script.sh
bash -x script.sh --dry-run
```

Then run the script with the same user, working directory, environment and
privileges it will use in production. Check the exit status, stdout, stderr and
the files it creates. For a destructive script, run it against a disposable
directory first and inspect the resulting tree. A clean syntax check is not a
successful run.

## Sources

- GNU Bash Reference Manual: expansion, arrays, conditional expressions,
  redirection and traps.
- POSIX Shell Command Language specification.
- BashFAQ and the Wooledge wiki for quoting and common shell traps.
- ShellCheck documentation and the public checker.
- Bats-core documentation for shell test suites.
- GNU Coreutils manual for the commands the examples compose.

## Related

- `references/languages/families/scripting.md` — comparison with Fish, Zsh,
  PowerShell, Lua, Perl, Tcl and AWK.
- `references/application-types/cli/cli-applications.md` — argument parsing,
  exit codes, completion and distribution for a real CLI product.
- `references/platforms/linux/linux.md` — process, service and permission
  model.
- `references/engineering/security/quality-security.md` — threat modelling and
  secure defaults.
