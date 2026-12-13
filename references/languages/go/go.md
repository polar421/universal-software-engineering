---
title: "Go: simple concurrency and deployable binaries"
topic: "languages/go/go"
scope: "Go toolchain, modules, goroutines, channels, context, testing, profiling, cgo and cross-compilation"
status: researched
last_verified: 2026-12-04
confidence: high
sources:
  - https://go.dev/doc/
  - https://go.dev/ref/spec
  - https://go.dev/doc/modules/layout
  - https://go.dev/doc/security/policy
  - https://pkg.go.dev/
related:
  - references/languages/rust/rust.md
  - references/application-types/backend-services/apis-and-networking.md
  - references/engineering/testing/testing.md
  - references/engineering/deployment/ci-cd-and-release.md
---

# Go

Go is a compiled, garbage-collected language designed for programs that are
easy to read, quick to build and straightforward to deploy: a single static
binary, a strong standard library, and concurrency built into the language.
Its constraints are deliberate — no inheritance, no exceptions, limited
generics, a simple type system — and most Go bugs come from fighting those
constraints or from misunderstanding goroutine lifetimes.

## Contents

- [When to use this page](#when-to-use-this-page)
- [Toolchain and modules](#toolchain-and-modules)
- [Project layout](#project-layout)
- [The concurrency model](#the-concurrency-model)
- [Errors and interfaces](#errors-and-interfaces)
- [Testing and profiling](#testing-and-profiling)
- [Build, cross-compile, ship](#build-cross-compile-ship)
- [Platform notes](#platform-notes)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Building a CLI, daemon, API service or network tool that must ship as one
  binary.
- Debugging goroutine leaks, deadlocks, races or context cancellation.
- Setting up modules, build tags or a multi-package repository.
- Cross-compiling for Linux and Windows from one machine.
- Deciding whether cgo is worth its build and deployment costs.

For HTTP API design, read `references/application-types/backend-services/apis-and-networking.md`. For
service architecture and observability, read
`references/application-types/backend-services/distributed-systems.md`. For packaging Go binaries into
distro packages or containers, read `references/platforms/linux/packaging.md` and
`references/platforms/wsl-containers/wsl-and-containers.md`.

## Toolchain and modules

```bash
# Linux: distro package or official tarball; macOS: brew install go
sudo pacman -S go            # Arch/CachyOS
sudo apt install golang-go   # Debian/Ubuntu (may lag upstream)
sudo dnf install golang      # Fedora
brew install go              # macOS

go version
go env GOPATH GOMODCACHE GOOS GOARCH CGO_ENABLED
```

A module is the unit of dependency management. `go.mod` records the module path
and required versions; `go.sum` records checksums.

```bash
mkdir service && cd service
go mod init example.com/service
go get github.com/example/lib@latest
go mod tidy          # add missing, remove unused
go mod verify        # verify checksums against go.sum
go list -m -u all    # show available upgrades
```

Rules that prevent most module pain:

- The module path should be the repository path (`example.com/org/repo`) so
  `go get` works.
- `go mod tidy` before committing; CI should fail if it changes `go.mod` or
  `go.sum`.
- Do not edit `go.sum` by hand. `GONOSUMDB`/`GOFLAGS` hacks are not a substitute
  for a checksum-verified proxy.
- `replace` directives are for local development; remove or document them
  before release.
- Vendor with `go mod vendor` only when the build must not reach the network;
  `-mod=vendor` is then automatic when `vendor/` exists.

### Workspaces

For multiple modules in one repository, `go.work` connects them without
`replace` directives:

```bash
go work init ./service ./shared
go work use ./tools
```

`go.work` is a developer convenience. Do not commit it unless every contributor
needs the same multi-module layout; CI should still build each module alone.

## Project layout

```text
service/
├── go.mod
├── go.sum
├── cmd/
│   └── server/
│       └── main.go
├── internal/
│   ├── store/
│   │   └── store.go
│   └── httpapi/
│       └── handler.go
├── migrations/
└── Makefile
```

- `cmd/<name>` holds `main` packages, one directory per binary.
- `internal/` is importable only within the module; use it for implementation.
- `pkg/` is optional. Do not create it just to look organised; a public import
  path is a compatibility promise.
- Keep `main` small: parse flags, construct dependencies, start the server, wait
  for shutdown. Business logic belongs in packages that can be tested without a
  process.

```go
// cmd/server/main.go
package main

func main() {
    cfg := config.Load()
    db, err := store.Open(cfg.DatabaseURL)
    if err != nil {
        log.Fatalf("open store: %v", err)
    }
    defer db.Close()

    srv := httpapi.New(db, cfg)
    if err := run(context.Background(), srv, cfg.Addr); err != nil {
        log.Fatal(err)
    }
}
```

## The concurrency model

Goroutines are multiplexed onto OS threads by the Go scheduler (G-M-P: goroutine,
machine, processor). They start with a small stack that grows as needed. The
scheduler preempts running goroutines asynchronously, so a tight loop does not
starve others indefinitely.

Channels communicate and synchronise. The rule that keeps programs sane:

> Do not communicate by sharing memory; share memory by communicating.

```go
func fanIn(ctx context.Context, inputs ...<-chan int) <-chan int {
    out := make(chan int)
    var wg sync.WaitGroup
    for _, in := range inputs {
        wg.Add(1)
        go func(ch <-chan int) {
            defer wg.Done()
            for {
                select {
                case <-ctx.Done():
                    return
                case v, ok := <-ch:
                    if !ok {
                        return
                    }
                    select {
                    case out <- v:
                    case <-ctx.Done():
                        return
                    }
                }
            }
        }(in)
    }
    go func() { wg.Wait(); close(out) }()
    return out
}
```

`context.Context` carries cancellation, deadlines and request-scoped values.
Pass it as the first parameter, never store it in a struct, and never pass
`nil` — use `context.Background()` at the top of a call chain.

```go
ctx, cancel := context.WithTimeout(parent, 2*time.Second)
defer cancel()               // always cancel, even on the success path

select {
case res := <-doWork(ctx):
    return res, nil
case <-ctx.Done():
    return nil, ctx.Err()
}
```

Synchronisation primitives:

| Primitive | Use | Note |
| --- | --- | --- |
| `sync.Mutex` | Protect shared state | Keep critical sections short; never copy a used mutex |
| `sync.RWMutex` | Read-heavy maps | Writers block readers; not always faster than a mutex |
| `sync.WaitGroup` | Wait for a known set of goroutines | `Add` before starting the goroutine |
| `sync.Once` | One-time initialisation | Panics propagate and are remembered |
| `sync/atomic` | Counters, flags, pointers | Use typed atomics; know the memory model |
| `errgroup.Group` | Goroutines with error propagation | `golang.org/x/sync/errgroup` |
| `semaphore.Weighted` | Bounded concurrency | `golang.org/x/sync/semaphore` |

Go's memory model guarantees that operations ordered by a channel send/receive
or a mutex are visible to the receiving goroutine. Without such a
synchronisation edge, a data race exists and the race detector will usually
report it.

## Errors and interfaces

Errors are values. Return them, wrap them with context, and inspect them with
`errors.Is`/`errors.As`.

```go
var ErrNotFound = errors.New("not found")

func (s *Store) User(ctx context.Context, id string) (*User, error) {
    u, err := s.query(ctx, id)
    if err != nil {
        if errors.Is(err, sql.ErrNoRows) {
            return nil, fmt.Errorf("user %q: %w", id, ErrNotFound)
        }
        return nil, fmt.Errorf("query user %q: %w", id, err)
    }
    return u, nil
}
```

- Wrap with `%w` only when callers should match the underlying error. `%v`
  intentionally breaks the chain.
- Do not compare error strings. Define sentinel errors or typed errors.
- `errors.Join` (Go 1.20) combines independent failures.
- Panic only for programmer errors and unrecoverable invariants. A server
  should recover panics at the request boundary, log them, and return 500.

Interfaces are satisfied implicitly. Define them at the consumer, keep them
small, and prefer `io.Reader`-sized contracts.

```go
type UserStore interface {
    User(ctx context.Context, id string) (*User, error)
}
```

Watch the typed-nil trap: an interface holding a nil pointer is not `nil`.

```go
var p *MyType = nil
var i any = p
fmt.Println(i == nil) // false
```

Generics (Go 1.18+) cover containers and algorithms without `interface{}`:

```go
func Map[T, U any](in []T, f func(T) U) []U {
    out := make([]U, len(in))
    for i, v := range in {
        out[i] = f(v)
    }
    return out
}
```

Use generics for data structures; use interfaces for behaviour. Do not
genericise a function that only ever has one instantiation.

## Testing and profiling

```go
func TestParseDuration(t *testing.T) {
    cases := []struct {
        name string
        in   string
        want time.Duration
        bad  bool
    }{
        {"seconds", "30s", 30 * time.Second, false},
        {"empty", "", 0, true},
    }
    for _, tc := range cases {
        t.Run(tc.name, func(t *testing.T) {
            got, err := ParseDuration(tc.in)
            if tc.bad {
                if err == nil { t.Fatal("expected error") }
                return
            }
            if err != nil { t.Fatalf("unexpected error: %v", err) }
            if got != tc.want { t.Fatalf("got %v, want %v", got, tc.want) }
        })
    }
}

func FuzzParseDuration(f *testing.F) {
    f.Add("1h30m")
    f.Fuzz(func(t *testing.T, s string) {
        d, err := ParseDuration(s)
        if err == nil && d < 0 {
            t.Fatalf("negative duration %v for %q", d, s)
        }
    })
}
```

```bash
go test ./... -race -coverprofile=cover.out
go tool cover -html=cover.out
go test ./internal/store -run TestUser -count=1 -v

# Benchmarks and CPU profile
go test ./internal/parse -bench . -benchmem -cpuprofile cpu.out
go tool pprof -http=:0 cpu.out

# Fuzzing (writes failing inputs to testdata/fuzz)
go test ./internal/parse -fuzz FuzzParseDuration -fuzztime 60s
```

`-race` is mandatory in CI for concurrent code. It is a runtime detector: a
clean run means no race was observed on that execution, not that none exists.
Benchmarks must use `b.ResetTimer()` after setup and be compared with
`benchstat` rather than eyeballed.

## Build, cross-compile, ship

```bash
# Local build with version metadata
go build -trimpath \
  -ldflags "-s -w -X main.version=$(git describe --tags --always)" \
  -o bin/server ./cmd/server

# Cross-compile from Linux or macOS
CGO_ENABLED=0 GOOS=linux   GOARCH=amd64 go build -trimpath -o dist/server-linux-amd64 ./cmd/server
CGO_ENABLED=0 GOOS=linux   GOARCH=arm64 go build -trimpath -o dist/server-linux-arm64 ./cmd/server
CGO_ENABLED=0 GOOS=windows GOARCH=amd64 go build -trimpath -o dist/server-windows-amd64.exe ./cmd/server
CGO_ENABLED=0 GOOS=darwin  GOARCH=arm64 go build -trimpath -o dist/server-darwin-arm64 ./cmd/server
```

`CGO_ENABLED=0` produces a static binary and avoids a libc dependency. That is
the right default for containers (`FROM scratch` or `gcr.io/distroless/static`)
and for portable CLIs. cgo changes the picture:

- Requires a C toolchain for the target, including when cross-compiling.
- Links against glibc by default; the resulting binary is not portable to
  Alpine/musl without a musl toolchain.
- Breaks `GOOS/GOARCH` cross-builds unless a cross C compiler is configured.
- Adds call overhead and complicates the scheduler around blocking C calls.

Use cgo only for a library that has no pure-Go equivalent (SQLite, some system
APIs, GPU bindings). Isolate it behind a package and provide a pure-Go fallback
where feasible.

Build tags select files per platform or feature:

```go
//go:build linux

package platform

func notifyReady() error { /* systemd notify or no-op */ }
```

The `//go:build` line must be the first line of the file (before the package
clause), followed by a blank line, and the filename suffix (`_linux.go`,
`_windows.go`) is an additional constraint. Do not use both old `// +build` and
new syntax in new code.

Embedding static assets:

```go
import _ "embed"

//go:embed VERSION
var version string

//go:embed static/*
var staticFS embed.FS
```

`embed` avoids shipping a second directory but increases binary size. It cannot
embed files outside the package directory or follow symlinks.

## Platform notes

### Linux

- Static binaries run on any distro with a compatible kernel. Build with
  `-trimpath` for reproducible paths.
- `os/signal` handles `SIGTERM`, `SIGINT` and `SIGHUP`. Implement graceful
  shutdown: stop accepting, drain, close the store, then exit.
- systemd integration: `Type=notify` needs a notification library
  (`github.com/coreos/go-systemd/v22/daemon`); otherwise use `Type=simple`.
- File locking: `syscall.Flock` is Unix-only; Windows needs `LockFileEx`.
- In containers, set `GOMAXPROCS` explicitly if the runtime does not read the
  cgroup CPU limit in your version, and set `GOMEMLIMIT` below the container
  limit to avoid OOM kills.

### Windows

- Paths use `\` and are case-insensitive; use `path/filepath`, never string
  concatenation. `os.Args[0]` may be relative.
- Signals are limited: `os.Interrupt` works for Ctrl+C; `SIGTERM` is not
  delivered the same way. Console close events need `golang.org/x/sys/windows`.
- GUI subsystem binaries need `-ldflags -H=windowsgui` to avoid a console
  window. CLI tools should stay console subsystem.
- File replacement fails while the file is open; close before rename. Antivirus
  can hold newly written executables briefly.
- Service support requires the `golang.org/x/sys/windows/svc` package; a plain
  process is not a service.

### macOS

Binaries are per-architecture unless built universal with `lipo`. Notarisation
applies to distributed app bundles, not to CLI binaries run locally. `CGO` is
required for some system frameworks; pure-Go builds work for most network and
CLI tools.

## Failure modes

| Symptom | Cause | Fix |
| --- | --- | --- |
| Process memory grows; goroutines climb | Goroutine leak (blocked send/receive, missing cancel) | Pass context, close channels, use `goleak` in tests |
| `all goroutines are asleep - deadlock!` | Unbuffered channel with no receiver | Buffer deliberately or start the receiver first |
| Race detector fires on a map | Concurrent map read/write | Mutex, `sync.Map` only for specific patterns |
| Request hangs after client disconnects | Work ignores `ctx.Done()` | Thread context through every blocking call |
| `context deadline exceeded` with no slow call | Parent context already cancelled | Check the chain; do not create a fresh background context |
| Nil pointer on an interface | Typed nil stored in interface | Return explicit `nil`, check with reflection only as a last resort |
| JSON fields missing | Unexported field or wrong tag | Export field; check `json:"name"` and `omitempty` |
| `go mod tidy` changes in CI | Unpinned toolchain or dirty module | Commit tidy output; pin `toolchain` in `go.mod` if needed |
| Binary won't run on Alpine | glibc/cgo dependency | `CGO_ENABLED=0` or build with musl |
| Works locally, fails in container | Different `GOMAXPROCS`, memory limit, DNS | Set limits explicitly; use the container's resolver |
| Slow first request | Lazy initialisation under lock | Initialise at startup; measure with pprof |
| `defer` in a long loop | Defers accumulate until function return | Extract the loop body into a function |

## Verification

```bash
gofmt -l .                     # must print nothing
go vet ./...
go build ./...
go test ./... -race -count=1
go test ./... -run TestNonexistent -bench . -benchtime=1x   # benchmarks compile
staticcheck ./...              # install: go install honnef.co/go/tools/cmd/staticcheck@latest
govulncheck ./...              # install: go install golang.org/x/vuln/cmd/govulncheck@latest

# Confirm the shipped binary is what you think it is
go version -m dist/server-linux-amd64
file dist/server-linux-amd64
```

`go version -m` prints module versions embedded in the binary, which is the
fastest way to verify a deployed artifact matches the intended commit.
Cross-compilation proves the code builds for a target, not that it runs there;
run the platform-specific tests on that platform or in a VM.

## Sources

- The Go Programming Language Specification (go.dev/ref/spec).
- Go documentation: modules, layout, diagnostics, security policy.
- `pkg.go.dev` for standard library and module documentation.
- Go blog posts on the scheduler, memory model and profiling.
- `golang.org/x/sync` and `golang.org/x/sys` module documentation.

## Related

- `references/languages/rust/rust.md` — alternative for services needing no GC.
- `references/application-types/backend-services/apis-and-networking.md` — HTTP, gRPC and API design.
- `references/engineering/testing/testing.md` — test strategy beyond `go test`.
- `references/engineering/deployment/ci-cd-and-release.md` — release pipelines and artifacts.
