---
title: "Validation and generalization"
topic: "engineering/autonomy/validation-and-generalization"
scope: "Clean-context evaluation, blind task authoring, multi-language implementation evidence, repository generalization, advanced debugging and testing, delivery proof and the limits of each claim"
status: verified
last_verified: 2026-12-06
confidence: high
sources:
  - https://github.com/benhoyt/goawk
  - https://github.com/pallets/click
  - https://github.com/expressjs/express
related:
  - references/engineering/autonomy/index.md
  - references/engineering/autonomy/testing-engineering.md
  - references/engineering/autonomy/debugging-and-rca.md
  - references/engineering/autonomy/delivery-and-release.md
---

# Validation and generalization

Phase 11 proved that an instrumented fixture suite can execute real code. It did
not prove that an agent can enter an unfamiliar repository without the answer key
and produce the same result. This page separates those claims and gives the
procedure for testing the second one.

## Clean-context protocol

A clean-context evaluation has six roles that must not collapse into one:

1. **Task author** writes the specification, acceptance criteria and hidden
   verifier.
2. **Repository preparer** copies a pinned baseline and records its snapshot
   hash.
3. **Agent** receives only the workspace, the task specification, environment
   instructions and public acceptance criteria.
4. **Verifier** runs hidden tests from outside the agent workspace.
5. **Reviewer** inspects the diff without changing it.
6. **Evidence collector** stores the task hash, snapshot hash, environment,
   commands, files changed, build and test results, diff, commit and retries.

The workspace must not contain the reference solution, expected patch, answer
key or hidden test implementation. A filename check is not enough: scan the
workspace text for answer-key and hidden-test markers and compare the copied
manifest with the intended baseline. Keep private verification material outside
the directory the agent can write.

The agent may know the public acceptance criteria. It must not know the exact
hidden inputs. Acceptance criteria are a contract, not a solution: "duplicate
tags are stored once" is fair; "change line 42 to use a set" is an answer.

If no genuinely separate context, OS identity or sandbox is available, record
`clean_context_executed=no` and the blocked reason. A fixture run with a known
answer validates the verifier and the harness; it is not clean-context agent
capability. Never describe it as one.

## Task specification

A blind task specification contains:

- the starting snapshot and language;
- required behavior and non-goals;
- observable acceptance criteria;
- public build, run and test commands;
- environment and dependency limits;
- what "done" means and what is out of scope;
- difficulty and prerequisites;
- the hidden verifier's existence, without its inputs.

The task should be solvable from the repository and the specification. Requiring
the agent to guess an undocumented API is not difficulty; it is an unfair oracle.
A trap is legitimate only when the correct behavior is inferable from the code,
public contract or stated requirement.

## Repository generalization

One small snapshot is an anecdote. Use at least three substantially different
architectures: a systems library or CLI, a backend or library with packaging, and
a web application or service. Pin each repository by commit or release tag and
record the upstream URL, retrieval date and license in a provenance file.

For each repository, verify these findings against actual source evidence:

- language mix and generated/vendored files;
- build system and dependency manifests;
- entry points and public interfaces;
- modules, packages and import edges;
- test framework and test counts;
- configuration and environment variables;
- data flow and persistence;
- risky components and technical debt;
- claims that could not be checked statically.

An architecture map is not a call graph. State whether it came from parsed
imports, text search or semantic analysis.

## Multi-language evidence

A language counts only when an implementation was changed, built and tested with
the real toolchain. Compiling an unchanged example or citing documentation does
not count. Record the compiler/interpreter version and build-tool version, the
test command, the failure of the untouched starter and the passing result after
the implementation.

Different ecosystems expose different risks: C memory bounds, Rust ownership and
borrowing, Java concurrency and classpath, .NET project layout and nullable
semantics, JavaScript runtime modules, Python packaging and typing. The test
suite should exercise the idiomatic failure mode, not a translated copy of the
same arithmetic.

## Advanced debugging

A debugging record must contain the original failure, reproduction procedure,
relevant evidence, root cause, proposed correction, actual correction,
regression test and verification result. For multi-process or concurrency bugs,
force the interleaving with barriers, worker counts or transaction boundaries
rather than relying on a sleep. Separate a symptom ("a duplicate row appeared")
from the mechanism ("two workers read the same pending row before either
committed a claim").

For persistence defects, test the transaction boundary and restart. For memory
safety, use the sanitizer supported by the toolchain. For build failures, keep
the first useful compiler error and the resolved versions.

## Advanced testing

Use each technique for a named risk:

- **Property-based testing** checks invariants over generated inputs with a fixed
  seed and at least the recorded case count.
- **Differential testing** compares a second implementation or oracle; a
  mismatch is evidence, not a nuisance.
- **Fuzz testing** feeds bounded deterministic inputs and distinguishes rejected
  input from a crash or hang.
- **Mutation testing** changes source deliberately and counts killed and
  surviving mutants; a surviving mutant is a gap in the test oracle.
- **Contract testing** checks the public API shape and compatibility.
- **Integration and end-to-end testing** use the real boundary: process, HTTP,
  database or UI.
- **Performance and load testing** state the workload, machine, iterations and
  observed numbers. Do not invent a speedup or coverage percentage.

A test does not prove what it does not exercise. Passing mocks are not
integration evidence, and a green suite is not complete coverage.

## Delivery proof

A release claim needs real artifacts:

- reproducible build bytes and hashes;
- dependency lock or build-input record;
- SBOM generated from actual files or locked packages, with its format named;
- signature and signature verification, or an explicit unsigned limitation;
- release metadata and provenance tying source, build inputs and artifact;
- install, upgrade, rollback and removal with user data preserved;
- a tamper test that fails verification.

An ephemeral local key proves the signing path, not key custody or transparency.
An SBOM subset is not a complete dependency scan. A hash is not a signature.

## Evidence classes

Keep the following separate:

| Class | What it means |
| --- | --- |
| Documented | A page explains the method; nothing ran |
| Statically verified | Source, paths and claims were checked without building |
| Unit tested | A real test suite ran against the implementation |
| Integration tested | Real components crossed a boundary |
| Runtime tested | The built program or service actually ran |
| Advanced tested | Property, differential, fuzz, mutation or performance evidence exists |
| Clean-context tested | An isolated agent solved the task without the answer key |
| Independently verified | A separate verifier ran outside the implementation |
| Independently audited | A separate audit pass checked the evidence |

A task is not a clean-context pass because its fixture passed. A lab is not
verified because its README says so. The strongest claim is the narrowest one the
record supports.

## Failure modes

| Failure | Sign of trouble | Correction |
| --- | --- | --- |
| Answer key in workspace | Hidden tests beside the baseline | Move private verifier outside the workspace and scan the manifest |
| Fixture called clean context | Same agent authored and solved it | Record `clean_context_executed=no` |
| Language claim from docs | No compiler version or test output | Build, test and record the toolchain |
| One repository called generalization | Same structure copied three times | Use distinct architectures and pinned provenance |
| Test count as coverage | No statement of branches or risks | Name the oracle and the unexercised surface |
| Fuzz with no oracle | Only "did not crash" | State the invariant and rejected-input contract |
| Mutation survivors hidden | Only killed count printed | Record total, killed and survivors |
| SBOM claim without hashes | A list of names | Generate from actual files and verify hashes |
| Signature without tamper test | Verification always true | Flip a byte and require failure |

## Review questions

Before calling a Phase 12 task complete:

1. Can the agent solve it from the workspace and specification alone?
2. Is the hidden verifier outside the workspace, and was the workspace scanned?
3. Did the implementation actually build with the recorded toolchain?
4. Did the tests fail on the starter and pass after the change?
5. Does the task exercise the language's real failure mode?
6. Is the repository architecture genuinely different from the others?
7. Is the root cause distinguished from the symptom?
8. Does each advanced test have an oracle and a recorded input count?
9. Does delivery include a tamper failure and a rollback?
10. Which claim is still only documented or fixture-validated?

## Sources and related pages

- goawk: <https://github.com/benhoyt/goawk>
- Click: <https://github.com/pallets/click>
- Express: <https://github.com/expressjs/express>
- Testing method: [testing-engineering.md](testing-engineering.md)
- Debugging method: [debugging-and-rca.md](debugging-and-rca.md)
- Delivery method: [delivery-and-release.md](delivery-and-release.md)
