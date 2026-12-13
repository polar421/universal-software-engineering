---
title: "Command-line applications: contracts, terminals and distribution"
topic: "application-types/cli/cli-applications"
scope: "How to design, implement, test, package and distribute command-line tools that behave correctly in scripts, terminals and CI"
status: researched
last_verified: 2026-12-05
confidence: high
sources:
  - https://docs.rs/clap/latest/clap/
  - https://docs.python.org/3/library/argparse.html
  - https://cobra.dev/
  - https://learn.microsoft.com/dotnet/standard/commandline/
  - https://github.com/tj/commander.js
  - https://picocli.info/
related:
  - references/languages/rust/rust.md
  - references/languages/python/python.md
  - references/engineering/tooling/build-systems.md
---

# Command-line applications

A CLI is an API with a terminal attached. Its arguments, exit status, stdout and
stderr are consumed by shell scripts, CI jobs and other programs, so accidental
changes break automation even when interactive output looks fine. A good CLI
makes the happy path obvious, separates machine-readable data from diagnostics,
and fails with a status and message another program can act on.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The execution model](#the-execution-model)
- [Configuration and secrets](#configuration-and-secrets)
- [Argument parsing across languages](#argument-parsing-across-languages)
- [A complete Rust example](#a-complete-rust-example)
- [A complete Python example](#a-complete-python-example)
- [Interactive terminal interfaces](#interactive-terminal-interfaces)
- [Shell completion](#shell-completion)
- [Packaging and distribution](#packaging-and-distribution)
- [Cross-platform behaviour](#cross-platform-behaviour)
- [Testing a CLI](#testing-a-cli)
- [Failure modes](#failure-modes)

## When to use this page

- Building a new command-line tool, installer, migration script or developer
  utility.
- Adding flags, subcommands or shell completion to an existing CLI.
- A tool works by hand but fails in a pipeline, under `sudo`, on Windows, or
  when stdout is redirected.
- Choosing an argument parser or packaging strategy for Rust, Python, Go, .NET,
  Java, Node or C.
- Read `references/engineering/testing/testing.md` for broader test strategy and
  `references/engineering/deployment/packaging-and-updates.md` for release channels.

## The execution model

Treat every invocation as four stages with explicit boundaries:

```text
argv + env + files
  -> parse/normalize    usage errors: exit 2, stderr, no side effects
  -> validate/resolve   configuration errors: nonzero, stderr
  -> execute            domain errors: nonzero, stderr
  -> render             data on stdout, diagnostics on stderr
```

Parsing must not have side effects. A command that deletes files, starts a
server or writes a lock file before validating all arguments is difficult to
test and dangerous to retry. Resolve configuration completely, then execute,
then render.

### Process contract

| Channel | Use for | Never use for |
| --- | --- | --- |
| stdout | Requested data, machine-readable output, file contents | Progress, warnings, prompts |
| stderr | Errors, warnings, progress, interactive prompts | Data a caller may pipe |
| exit 0 | Success, including a documented "nothing to do" result | Partial failure |
| exit 1 | General runtime or domain failure | Usage syntax errors, by convention |
| exit 2 | Command-line usage error (common convention) | Successful operations |

Exit codes are a small public API. Document the codes you promise, keep them
stable, and do not encode a dozen undocumented meanings. `--help` and
`--version` should exit 0. If "no matches" differs from "the tool crashed", make
that distinction explicit and consistent across subcommands.

### TTY, pipes and terminals

Check `isatty()` before emitting colour, spinners or prompts, and respect
`NO_COLOR` and `TERM=dumb`; never make colour the only carrier of meaning. When
stdout is a pipe, write only requested data and send progress to stderr. Handle
a closed pipe (`EPIPE`, Rust `BrokenPipe`, Python `BrokenPipeError`) as a
normal early exit: this is what makes `tool | head` usable. Read stdin only when
it is piped or requested with `-`, and restore cursor, alternate-screen and
raw-mode state on every exit path. On Windows, ANSI support depends on the
console host; enable virtual terminal processing or use a terminal library.

## Configuration and secrets

Use one documented precedence order, highest first: explicit flags,
environment variables with a stable prefix, project-local configuration,
per-user configuration, built-in defaults. Print the effective configuration
with `--show-config` or `--dry-run` rather than making users guess which layer
won.

Use platform config directories (`$XDG_CONFIG_HOME`, `%APPDATA%`,
`~/Library/Application Support`) through `directories`, `platformdirs` or
`os.UserConfigDir`, not hand-built `$HOME` paths.

Never accept passwords, tokens or private keys as arguments: they are visible
in process listings and shell history. Use an environment variable, protected
file, stdin or the OS keyring, redact secrets from logs, and parse config as
data rather than sourcing it as shell code.

## Argument parsing across languages

| Language | Common choices | Strengths | Watch for |
| --- | --- | --- | --- |
| Rust | `clap` (derive/builder), `lexopt` | Typed parsing, help, completion | Derive macros add compile time |
| Python | `argparse`, `click`, `typer` | Standard library or rich command trees | `argparse` raises `SystemExit`; test `main()` |
| Go | `flag`, `cobra`, `urfave/cli` | Single binary, subcommands | `flag` stops at first positional by default |
| .NET | `System.CommandLine`, `Spectre.Console.Cli` | Typed handlers, help, DI | APIs changed across previews; pin versions |
| Java | `picocli` | Annotations, completion, native-image support | Reflection needs native-image configuration |
| Node.js | `commander`, `yargs` | Fast iteration, familiar ecosystem | Startup cost and executable packaging |
| C | `getopt_long`, `argp` | No runtime, precise control | Manual validation, help and completion |

Pick one parser per program. Mixing a framework with hand-rolled `argv`
scanning creates two sources of truth for help and errors.

## A complete Rust example

`Cargo.toml`:

```toml
[package]
name = "greet"
version = "0.1.0"
edition = "2024"

[dependencies]
clap = { version = "4", features = ["derive"] }
```

`src/main.rs`:

```rust
use clap::Parser;
use std::io::{self, Write};
use std::process::ExitCode;

#[derive(Parser)]
#[command(name = "greet", version, about)]
struct Cli {
    #[arg(short, long, default_value = "world")]
    name: String,
    #[arg(short, long, default_value_t = 1, value_parser = clap::value_parser!(u8).range(1..=10))]
    count: u8,
}

fn run(cli: &Cli) -> io::Result<()> {
    let message = format!("Hello, {}!", cli.name);
    let stdout = io::stdout();
    let mut out = stdout.lock();
    for _ in 0..cli.count {
        if let Err(error) = writeln!(out, "{message}") {
            if error.kind() == io::ErrorKind::BrokenPipe {
                return Ok(());
            }
            return Err(error);
        }
    }
    Ok(())
}

fn main() -> ExitCode {
    let cli = Cli::parse();
    match run(&cli) {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("greet: {error}");
            ExitCode::FAILURE
        }
    }
}
```

`clap` prints usage errors to stderr, exits 2, and exits 0 for help/version.
Keeping `run` separate from parsing makes domain behaviour testable without
spawning a process. Validate cross-field constraints after parsing, before any
side effect.

## A complete Python example

```python
#!/usr/bin/env python3
import argparse, json, sys


def positive(value: str) -> int:
    number = int(value)
    if number < 1:
        raise argparse.ArgumentTypeError("must be at least 1")
    return number


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="greet", description="Print a greeting.")
    parser.add_argument("name", nargs="?", default="world")
    parser.add_argument("-c", "--count", type=positive, default=1)
    parser.add_argument("--json", action="store_true", help="emit JSON")
    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    message = f"Hello, {args.name}!"
    try:
        for _ in range(args.count):
            print(json.dumps({"message": message}) if args.json else message)
    except BrokenPipeError:
        return 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
```

`argparse` exits 2 for usage errors. Calling `main(argv)` from tests avoids
capturing process exits; assert the returned status and captured streams. Emit
one JSON document per line or one document total, never a mixture of human text
and JSON.

## Interactive terminal interfaces

Full-screen tools need a terminal model rather than a sequence of `print`
calls: alternate screen, cursor addressing, resize events, key decoding and a
clean shutdown path. Use a library: Rust `ratatui` + `crossterm`; Python
`textual`, `prompt_toolkit` or `rich`; Go `bubbletea`; .NET `Spectre.Console`
or `Terminal.Gui`; Java `Lanterna` or `JLine`; Node `ink`.

Do not enter raw mode when stdin is not a TTY. Restore the terminal on every
exit path, handle `Ctrl-C` and SIGTERM, redraw on resize, keep a non-interactive
mode for CI, and never require a TUI for automation.

## Shell completion

Generate completion from the same command definition, not a second handwritten
list. `clap_complete` emits Bash, Zsh, Fish, PowerShell and Elvish scripts;
Cobra has completion subcommands; picocli generates completion; Python projects
commonly use `shtab` or framework support. Install files where the shell expects
them or document a dynamic eval. Test completion after renaming a flag: stale
completion is a common source of confusion.

## Packaging and distribution

| Ecosystem | Artifact | Installation | Main risk |
| --- | --- | --- | --- |
| Rust | Static or mostly static binary | Cargo install, archive, distro package | glibc version if dynamically linked |
| Go | Single binary | Archive, `go install`, distro package | CGO changes portability |
| Python | Wheel with console script | `pipx`, `uv tool`, pip | Interpreter and dependency resolution |
| .NET | Framework-dependent or self-contained app | `dotnet tool`, archive, installer, AOT binary | Runtime requirement or AOT compatibility |
| Java | Fat/shadow JAR or `jpackage` image | `java -jar`, native package | JRE provisioning and startup time |
| Node.js | npm package with `bin` entry | `npm i -g`, `npx` | Node version and install permissions |
| C/C++ | Binary plus libraries | Package manager or archive | ABI, library paths, licence obligations |

A single binary is easiest when it has no runtime dependency. Otherwise state
the minimum runtime version, test on a clean machine, and provide an uninstall
path. Installers that pipe a network script into a shell should verify a
checksum or signature and never require silent root.

## Cross-platform behaviour

- Use platform path APIs; do not concatenate `/` or assume case sensitivity.
- Open text files with an explicit encoding, normally UTF-8.
- Use `\n` in portable formats; do not rewrite binary files in text mode.
- Handle `SIGINT`/`SIGTERM` on Unix and console control events on Windows.
- Spawn processes with an argument vector and test paths with spaces and
  non-ASCII characters.

## Testing a CLI

Test at three levels: parser tests with explicit argument arrays; behaviour
tests with captured streams and a temporary directory; and process tests that
build and run the binary (`assert_cmd` in Rust, `subprocess.run` in Python,
`os/exec` in Go). Include `--help`, an unknown flag, a missing file, an invalid
combination, a success pipe and a broken pipe. Snapshot help text after
normalising names, paths, timings and width; use PTY tests only for interactive
behaviour. Run the Windows build on Windows when claiming Windows support.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| `tool \| head` prints a panic | Unhandled broken pipe | Treat `EPIPE`/`BrokenPipe` as success and stop writing |
| JSON output is unparsable | Warnings or progress on stdout | Send diagnostics to stderr; emit one JSON document |
| Works in terminal, hangs in CI | Prompt waits for input | Detect non-TTY, require `--yes`, or fail clearly |
| Secret appears in `ps` | Token passed as an argument | Use env/file/stdin/keyring and redact logs |
| Windows output is garbled | Assumed UTF-8 console and ANSI | Set console mode, use a terminal library, test Windows |
| Exit 0 after partial failure | Errors logged but not propagated | Return nonzero from the command boundary |

## Verification

Build the release artifact and check the observable contract:

```bash
cargo build --release
./target/release/greet --help
./target/release/greet --count 2 | cat
./target/release/greet --count 0; echo "status=$?"
./target/release/greet --unknown; echo "status=$?"
```

The last two commands should report a usage error on stderr with a nonzero
status, and the piped command should not panic. For Python, install the wheel
into a fresh environment and invoke the console script. Repeat on every
platform you claim.

The Rust and Python examples are complete starting points but were not compiled
or executed in this build. Verify them in the target project before shipping.

## Sources

- clap documentation: <https://docs.rs/clap/latest/clap/>
- Python `argparse`: <https://docs.python.org/3/library/argparse.html>
- Cobra user guide: <https://cobra.dev/>
- .NET command-line APIs: <https://learn.microsoft.com/dotnet/standard/commandline/>
- picocli: <https://picocli.info/>

## Related

- `references/languages/rust/rust.md` for Cargo, error handling and release builds.
- `references/languages/python/python.md` for packaging, entry points and virtual
  environments.
