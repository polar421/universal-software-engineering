---
title: "Software quality and adversarial testing: static, dynamic, fuzz, property, mutation and differential evidence"
topic: "engineering/security/software-quality-and-adversarial-testing"
scope: "Choosing and running static analysis, dynamic analysis, fuzzing, property-based tests, mutation testing, differential testing, boundary tests, regression corpora, contract/reliability checks and reproducible builds"
status: researched
last_verified: 2026-12-07
confidence: high
sources:
  - https://llvm.org/docs/LibFuzzer/
  - https://github.com/google/oss-fuzz
  - https://hypothesis.readthedocs.io/
  - https://pitest.org/
  - https://clang.llvm.org/docs/AddressSanitizer.html
related:
  - references/engineering/testing/testing.md
  - references/engineering/debugging/debugging.md
  - references/engineering/security/application-security.md
  - labs/fuzzing-and-adversarial-quality/README.md
---

# Software quality and adversarial testing

A test suite answers a narrow question: did these checks pass for these inputs in
this environment? Security quality requires asking a harder question: what class
of input, state or failure has *not* been exercised, and what evidence would
change our mind?

No single technique proves a program secure. Static analysis, fuzzing, property
tests, mutation testing, differential testing and code review find different
defects. The useful discipline is to name the technique, the tool and version,
the input corpus, the duration, the oracle and the limitation.

## 1. Evidence ladder

Keep these separate in reports:

| Level | Example | What it can support |
| --- | --- | --- |
| Documentation | a design note saying "authorization is checked" | intent, not behavior |
| Static inspection | a source review or pattern scan | absence of a known pattern in reviewed code |
| Type/compile | `rustc`, `tsc`, `javac` succeeds | type/syntax consistency, not runtime correctness |
| Unit test | one function with mocks | the tested branch's contract |
| Integration test | HTTP + SQLite + auth | the tested path across components |
| Runtime execution | real process, real socket, real file | observed behavior in that environment |
| Security reproduction | vulnerable fixture bypasses, fixed fixture denies | the specific defect class was fixed |
| Independent review | a separate reviewer/agent | a second perspective, not a proof |
| External validation | third-party test or production telemetry | evidence beyond this environment |

Do not upgrade a lower level into a higher one in prose. "Compiled with ASan" is
not "fuzzed"; "fuzzed for three seconds" is not "no memory bugs"; "unit tests
pass" is not "the API is secure".

## 2. Static analysis

Static analysis reads code without executing it. Useful categories:

- compiler warnings and type errors (`-Wall -Wextra`, strict TypeScript, Rust
  warnings, JVM lint);
- data-flow/taint analysis for injection and path traversal;
- secret scanning and dependency manifests;
- infrastructure-as-code policy (public buckets, privileged containers);
- complexity and dead-code checks (quality, not security).

Limits:

- False positives consume reviewer trust; triage and suppress with a documented
  reason, not a blanket ignore.
- False negatives are common for dynamic dispatch, reflection, generated code and
  cross-language boundaries.
- A clean scan does not prove absence of a vulnerability.
- Rules are version-specific; record the tool and ruleset.

Run static checks in CI with a pinned version and a baseline that fails on new
high-confidence findings. Do not let a scanner's "0 critical" become the security
claim.

## 3. Dynamic analysis and sanitizers

Sanitizers instrument a running program:

- **ASan** detects many use-after-free, buffer overflow, double-free and leak
  errors (LeakSanitizer often enabled with ASan).
- **UBSan** detects undefined behavior such as signed overflow, misaligned access
  and invalid shifts.
- **TSan** detects data races; **MSan** detects uninitialized reads.
- **Valgrind** is slower but useful where sanitizers are unavailable.
- **strace/ltrace/perf** observe syscalls, library calls and performance.

Sanitizers change layout and timing. A clean sanitizer run is evidence for the
executed paths, not a proof. Combine with a corpus that reaches the risky code;
otherwise you have instrumented the wrong program.

For native code, compile with `-O1 -g -fno-omit-frame-pointer` and the relevant
sanitizer flags. Keep the exact command. A crashing input is valuable; minimize
it and add it to the regression corpus.

## 4. Fuzzing

Fuzzing feeds generated inputs and watches for crashes, hangs, sanitizer reports
or invariant violations.

### Coverage-guided fuzzing

libFuzzer/AFL++ use coverage feedback to evolve inputs. A practical local run:

```bash
clang -O1 -g -fsanitize=fuzzer,address,undefined \
  fuzz_target.c parser.c -o fuzz_target
mkdir -p corpus artifacts
./fuzz_target corpus -max_total_time=60 -rss_limit_mb=512 \
  -artifact_prefix=artifacts/
```

Record:

- compiler and sanitizer versions;
- target source hash and compile command;
- seed corpus and dictionary;
- duration, `-runs`, RSS limit;
- executed units, coverage edges, corpus size;
- any crash artifact and its minimized hash;
- the invariant/oracle (a crash is not the only bug class).

A three-second run with a tiny corpus is a smoke test, not a fuzzing campaign.
Longer runs, structured dictionaries, multiple seeds and a corpus from real
grammar improve reach. Fuzzing is stochastic; absence of a crash in a short run
is weak evidence.

### Fuzz targets

- Parse one input format per target.
- Keep the target deterministic and free of network/filesystem dependencies.
- Use a memory-safe length-delimited input API.
- Add assertions for semantic invariants (no path escape, no oversized
  allocation, no secret in output).
- Handle allocation failure and huge inputs without aborting the harness itself.
- Avoid treating a timeout as a security bug unless the contract says so.

### Corpus management

Keep a versioned seed corpus. Add every minimized crash and every interesting
boundary case. Deduplicate, cap size and record hashes. A corpus is test data,
not a secret store; remove personal data and credentials before committing.

## 5. Property-based testing

Property tests generate many inputs and assert an invariant. They are good for:

- encoders/decoders round-tripping;
- parsers never accepting an unsafe path;
- redactors never leaving a registered secret;
- sort/filter/idempotence properties;
- state machines (no transition from `deleted` to `paid`).

Write properties that are true by design, not a reimplementation of the code
under test. Use a fixed seed for reproducibility and report it. Shrink failures
to a minimal example. Bound the number of rounds so CI remains fast, and run a
longer campaign separately.

The Phase 15 properties generate 200 path cases and 100 redaction cases with a
fixed seed. They assert structural invariants, not that every possible Unicode
string is handled correctly.

## 6. Mutation testing

Mutation testing changes the code in small ways (negate a condition, remove a
guard, replace a constant) and checks whether the tests fail. A surviving
mutant means the test suite did not distinguish the mutant from the original.

Use it to evaluate test strength, not to "prove" correctness:

- Use a pinned mutation tool and a defined operator set.
- Run only against a focused module initially; whole-repo mutation is slow.
- A killed mutant is evidence that a test covers that behavior.
- An equivalent mutant (semantically identical) should be documented, not
  counted as a failure.
- High mutation score does not mean security; tests can assert the wrong
  behavior.

The local fixture applies three hand-written mutations to a path predicate and
checks that the path corpus kills at least two. This is a demonstration of the
method, not a mutation score for the whole workbench.

## 7. Differential testing

Differential testing runs the same inputs through independent implementations
and compares outputs. It is useful for:

- path/URL/encoding policies across languages;
- protocol parsers and serializers;
- compatibility layers and migrations;
- reference implementation vs optimized version.

Requirements:

- Define the expected output independently of the implementations under test.
- Use a shared corpus with edge cases and malformed inputs.
- Record versions and compile commands.
- Treat a disagreement as a finding to investigate, not automatically a bug in
  one side.
- Do not let one implementation's output become the oracle without review.

The Phase 15 corpus runs Python, JavaScript, Rust, C and Java over 14 non-empty
path cases. All five must agree with the fixture's `safe` field. This proves
agreement on that corpus, not that any implementation is complete or that a
different Unicode/encoding policy is wrong.

## 8. Boundary and malformed-input testing

Test around every declared limit:

- length 0, 1, max, max+1;
- integer min/max and overflow boundaries;
- empty, whitespace, control characters, NUL, invalid UTF-8;
- deeply nested JSON/XML, huge arrays, duplicate keys;
- missing, extra and wrongly typed fields;
- path components `.`, `..`, empty, alternate separators, percent-encoded;
- timeouts, partial reads, truncated files, interrupted writes.

Boundary tests often find off-by-one and parser disagreement bugs. Pair them
with a resource limit; a giant input that causes an OOM is a denial-of-service
finding even if the parser "handles" it.

## 9. Regression and corpus tests

Every fixed vulnerability needs a regression test that:

- reproduces the vulnerable behavior on the old code/fixture;
- fails against the fixed code if the fix is reverted;
- asserts the security property, not just a status code;
- includes the malicious input or a minimized version;
- is fast enough for the normal suite;
- names the finding/audit id and the evidence path.

A regression test that only checks "returns 200" does not prevent a re-break.
Keep the vulnerable fixture isolated from production; never ship the exploit
endpoint.

## 10. API contract and reliability tests

Security depends on predictable behavior under stress:

- contract tests for status codes, error envelope, content type and schema;
- idempotency and retry behavior;
- concurrency and race tests;
- timeout, cancellation and partial-failure tests;
- rate-limit and quota tests;
- restart/recovery tests;
- resource-limit tests (memory, file descriptors, disk);
- fuzzing of the API boundary, not only internal functions.

A service that returns a stack trace under load or loses a write on timeout is a
security and reliability problem even if the happy-path tests pass.

## 11. Reproducible builds as quality evidence

A reproducible build makes it possible to compare what a reviewer built with
what was shipped. Control timestamps, ordering, paths, locale, toolchain,
dependency resolution and embedded metadata. Compare hashes from two independent
builders; a same-directory double build is only a determinism smoke test.

Reproducibility does not prove the source is safe. It makes tampering easier to
detect when the expected hash/provenance is distributed through a trusted
channel.

## 12. Code and design review

Automated tests cannot review intent. A security review should ask:

- What is the trust boundary and who owns the policy?
- Is authorization on the server and per object?
- Are inputs parsed once and encoded for the right destination?
- Are secrets absent from logs, errors, artifacts and context?
- Are resource limits and failure modes defined?
- Does the test fail for the right reason, and does the negative test exercise
  the real path?
- What evidence level supports each claim?
- What is the residual risk and who accepted it?

Review the test code too. A test that mocks the authorization layer, asserts the
mock was called, and never exercises the real query proves little. A negative
test that expects `403` but would also pass on a `500` is too weak.

## 13. Recording a fuzzing/quality run

Use a record like:

```json
{
  "technique": "coverage-guided fuzzing",
  "tool": "clang libFuzzer 23.1.5 + ASan + UBSan",
  "target": "evaluations/phase-15/lang/c/fuzz_path.c",
  "command": "...",
  "duration_seconds": 2,
  "executed_units": 12345,
  "coverage_edges": 42,
  "corpus_files": 8,
  "crash": false,
  "limitation": "short local run; not exhaustive"
}
```

Do not write "fuzzed" without the duration and corpus. Do not write "no
vulnerabilities" after a clean run. Write "no crash in this run; residual risk
remains".

## 14. What Phase 15 executes

```bash
python3 evaluations/phase-15/verify/run_suite.py --group=fuzzing-and-adversarial-quality
```

Eight checks run a real Clang libFuzzer+ASan/UBSan target for two seconds, merge a
regression corpus, exercise 200 path properties and 100 redaction properties,
kill at least two hand-written mutants, execute Python/JavaScript/Rust/C/Java
differential path kernels, test boundary values and execute the JavaScript
encoder. The run is local and bounded. It does not prove the absence of crashes
or vulnerabilities, and it is not a substitute for a sustained fuzzing campaign,
independent implementations or external review.
