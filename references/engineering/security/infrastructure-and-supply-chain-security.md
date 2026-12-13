---
title: "Infrastructure and supply-chain security: files, processes, secrets, builds and provenance"
topic: "engineering/security/infrastructure-and-supply-chain-security"
scope: "Linux filesystem and process isolation, secret handling, TLS and service identity, containers, build pipelines, dependencies, SBOMs, signing, reproducibility and verified recovery"
status: researched
last_verified: 2026-12-07
confidence: high
sources:
  - https://man7.org/linux/man-pages/
  - https://slsa.dev/
  - https://www.cisa.gov/sbom
  - https://cyclonedx.org/
  - https://csrc.nist.gov/
related:
  - references/platforms/linux/linux-first-linux-filesystem-security.md
  - references/engineering/production/supply-chain-security.md
  - references/engineering/security/application-security.md
  - references/engineering/security/incident-response-and-recovery.md
  - labs/filesystem-and-process-security/README.md
  - labs/software-supply-chain-security/README.md
---

# Infrastructure and supply-chain security

Infrastructure security is about what a process can reach; supply-chain security
is about what code and artifacts entered the process and whether their origin can
be checked. Both are properties of the whole path from source to running
service. Neither is established by a scanner report or a hash written next to a
file by the same untrusted process.

The durable principles below are separated from the local Phase 15 choices. The
local demonstrations run on one Linux host with synthetic packages, keys and
data. They do not claim a hardened production cluster, a trusted certificate
authority, a transparency log or an independently witnessed build.

## 1. Linux filesystem confinement

### The path is not the object

A path string is a lookup recipe, not a stable identity. Between validation and
use, an attacker can replace a component with a symlink, rename a directory,
mount over a path or create a race. String checks for `..` and absolute prefixes
catch only the simplest mistakes.

A robust local pattern on Linux:

1. Open the root directory with `O_RDONLY|O_DIRECTORY`.
2. Split the relative path into components and reject empty, `.` and `..`.
3. Walk each intermediate component with `O_DIRECTORY|O_NOFOLLOW` relative to the
   previous descriptor.
4. Open the final component with `O_NOFOLLOW` and the required access mode.
5. Verify `/proc/self/fd/<fd>` resolves below the canonical root and that the
   object is a regular file.
6. Keep the descriptor; operate on it with `read`, `write`, `fstat` and
   `fchmod`, not by re-opening the string.
7. Create new files with `O_CREAT|O_EXCL` so an existing symlink cannot be
   followed.

This is descriptor-based confinement, not a complete sandbox. It does not stop a
malicious filesystem server, a kernel bug or an attacker who already controls the
process. It does make a path traversal or symlink swap fail closed under the
tested conditions.

### Permissions and ownership

- Private directories: `0700`, owned by the service account.
- Private files: `0600`; executable files only where needed.
- Temporary files: create atomically with `mkstemp`/`O_EXCL`, then set the mode
  explicitly; do not rely on umask for a secret.
- Shared directories: avoid them for secrets; use per-user subdirectories with
  ownership checks.
- Audit mode and owner, not just existence. A `0600` file owned by the wrong
  account is still a problem.
- Cleanup should remove both files and directories and should not follow
  symlinks. Crash cleanup needs a separate startup sweep with the same rules.
- On Linux, ACLs, extended attributes, mount options (`noexec`, `nosuid`,
  `nodev`) and SELinux/AppArmor labels may matter; a mode check does not inspect
  them.

## 2. Process isolation

A subprocess is a new trust boundary. The safe default is:

- Pass an argv array, never a shell command string assembled from input.
- Use an allowlisted environment, not the full parent environment.
- Run in its own process group/session so a timeout can kill descendants.
- Apply CPU, address-space, file-size, file-descriptor and process-count limits
  before `exec`.
- Close or avoid inheriting sensitive descriptors; use close-on-exec.
- Set a bounded timeout and a bounded output size.
- Run with the least privileged user and, where available, a sandbox
  (namespaces, seccomp, Landlock, container) that limits filesystem and network
  reach.
- Treat exit status, stdout and stderr as untrusted data.

`RLIMIT_AS` is a blunt instrument: it limits virtual address space and can break
language runtimes that reserve large regions. Test it against the actual runtime.
`RLIMIT_CPU` limits CPU seconds, not wall time. `SIGKILL` to a process group is
not guaranteed to clean up every daemon that escaped the group.

The Phase 15 runner uses `subprocess` with an argv list, an allowlist environment,
`setsid`, `RLIMIT_CPU`, `RLIMIT_AS`, `RLIMIT_NOFILE`, `RLIMIT_FSIZE`, a wall
timeout and process-group kill. The tests prove a literal argument is not
executed as shell syntax, a parent secret is absent from the child environment, a
2-second sleep is killed under a 0.3-second timeout, and a 256 MiB allocation
fails under a 64 MiB address-space limit.

## 3. Secrets management

A secret is any value that grants capability: passwords, API tokens, private
keys, session signing keys, database URLs with credentials, webhook secrets,
recovery codes. The goal is to reduce exposure, not to hide a secret in a
slightly less obvious file.

Established practices:

- Generate secrets with a cryptographic RNG; do not derive them from a password
  with a fast hash.
- Keep them out of source control, client bundles, container image layers,
  build logs, crash dumps and analytics.
- Inject at runtime through a secret manager, an environment file with `0600`
  permissions, or a platform secret store. Environment variables are visible to
  the same user and child processes on many systems; they are a convenience, not
  a strong boundary.
- Scope and rotate: separate secrets per service/environment, short lifetimes,
  documented rotation, immediate revocation after exposure.
- Encrypt secrets at rest when the storage medium is not trusted, and protect the
  key separately from the ciphertext.
- Redact by field name and by value. A password in an unexpected field, a bearer
  token in a URL, or a private key in a pasted stack trace will not be caught by
  field-name filtering alone.
- Do not log a secret just because the log is "internal". Logs are copied,
  indexed and shipped.

HMAC or AEAD protects integrity/confidentiality only when the key is protected.
A local signature proves that the possessor of the local key signed the bytes; it
does not prove the identity of a remote publisher.

## 4. TLS, certificates and service identity

TLS configuration is deployment code:

- Use a maintained library and a modern protocol minimum; disable obsolete
  ciphers and compression.
- Validate the server certificate chain and hostname. Do not disable verification
  to make a local test pass; install the test CA explicitly in the test trust
  store.
- Pin only with a rotation plan; certificate pinning can turn an outage into a
  lockout.
- Protect private keys with restrictive permissions and, ideally, a hardware or
  OS keystore. A key in a world-readable file is compromised regardless of the
  cipher suite.
- Use mutual TLS or workload identity when service-to-service authentication
  matters; a network location is not an identity.
- Automate expiry monitoring and renewal. An expired certificate is an
  availability incident and often triggers unsafe bypasses.
- HSTS is appropriate only after HTTPS is correct for every relevant host; a
  premature long max-age can lock users out.

The Phase 15 application is plain HTTP on loopback. It deliberately does not
claim TLS, certificate validation, secure cookies over the network or service
identity. That limitation is recorded in its README and final report.

## 5. Container and host isolation

Containers share the host kernel. A container is a packaging and isolation
convenience, not a security boundary equivalent to a separate machine.

- Run as a non-root user, with a read-only root filesystem where possible.
- Drop Linux capabilities; add only the specific capability required.
- Use a seccomp profile, no-new-privileges, and user namespaces where supported.
- Mount only required paths; avoid the Docker socket and host root.
- Set CPU/memory/PID limits and a restart policy.
- Pin image digests, not mutable tags; verify signatures/provenance if the
  registry supports it.
- Keep the base image patched and rebuild rather than patching a running
  container.
- Separate build-time secrets from runtime secrets; multi-stage builds can still
  leak secrets in layers if copied carelessly.
- Treat the container network as hostile; do not expose a database merely because
  it is "internal".

Kernel and container-runtime vulnerabilities can break isolation. High-assurance
workloads need stronger boundaries (VMs, gVisor, Kata) and a threat model that
names the residual risk.

## 6. Secure build pipelines

A build pipeline is a supply-chain actor with access to source, secrets and
publishing credentials. Protect it:

- Pin CI actions/images/tools by digest or immutable version; a floating tag is
  an invitation to a compromised update.
- Use short-lived, scoped credentials; do not put long-lived cloud keys in CI
  variables.
- Require review for workflow changes, because a workflow can exfiltrate every
  secret available to it.
- Separate untrusted pull-request builds from privileged release jobs.
- Produce artifacts once and promote the same bytes through environments; do not
  rebuild per environment and assume equivalence.
- Record the source revision, builder identity, parameters, dependency lock,
  tool versions and output hashes.
- Sign provenance with a key/identity that consumers can verify independently.
- Make the build fail closed on policy violations (unknown license, missing hash,
  critical advisory) instead of emitting a warning that nobody reads.
- Retain logs and artifacts long enough for incident response, with access
  control and integrity protection.

A green pipeline proves that the configured checks passed on the runner that ran
them. It does not prove the absence of a compromised dependency, a malicious
compiler, a poisoned cache or a dishonest builder.

## 7. Dependency inventory, pinning and SBOMs

### Inventory

You cannot respond to an advisory for a component you cannot name. Maintain an
inventory with:

- package name, version, source/registry, license;
- direct vs transitive relationship;
- content hash or lockfile integrity value;
- the artifact that contains it and the environments where it runs.

Generate the inventory from the actual resolved dependency graph, not from a
hand-maintained list. Reconcile it against the lockfile; a mismatch is a finding.

### Pinning and hashes

- Pin exact versions and content hashes in a lockfile.
- Verify the hash before installing or executing.
- Do not let an installer silently fall back to a mutable tag or a latest version.
- Treat a missing hash as a policy failure when the policy requires hashes.
- A hash proves byte identity with the pinned value. It does not prove that the
  pinned value is benign, vulnerability-free or correctly licensed.

### SBOM

An SBOM is a structured inventory (CycloneDX, SPDX or an internal schema). It is
useful for answering "where is this component?" and "what changed between
builds?". It is not:

- a vulnerability scan;
- a proof of provenance;
- a license opinion;
- a guarantee that the listed components are the only code in the artifact
  (statically linked or vendored code can be missed).

Record the SBOM's generation command, tool version, source graph and timestamp.
Diff SBOMs across releases and investigate unexplained components.

## 8. Advisories, licenses and policy

A vulnerability report is input to a decision, not an automatic verdict. Parse
the advisory, match the affected version range, consider exploitability and
exposure, and record the decision. Unknown severity must fail closed rather than
silently become "low".

License policy is organizational, not universal. An allowlist can block a
component whose license is incompatible with distribution; a denylist is easier
to bypass. Record the license from the package metadata or a reviewed file, not
from an assumed package name.

The Phase 15 policy fails on unpinned versions, missing hashes, disallowed
licenses, critical advisories and hash mismatches. The negative fixtures prove
each failure; a clean fixture proves the policy is capable of passing. The
advisory data is synthetic; no live vulnerability database was queried.

## 9. Signing, provenance and reproducibility

### Signatures

A digital signature binds bytes to a key. To make a trust decision you need:

- a public key or identity you trust;
- a statement about what was signed (artifact, manifest, provenance);
- a verification procedure that checks the exact bytes and the signer;
- key custody and rotation;
- a revocation/expiry policy.

A key generated on the same host during the test is **local test provenance**. It
demonstrates the mechanics and catches accidental modification, but it is not an
independent trust root. A self-signed certificate, a local `cosign` key and an
unsigned manifest with a hash all have different trust properties; do not label
them "verified publisher" without an external identity.

### Provenance

Provenance describes how an artifact was produced: source revision, builder,
command, inputs, environment and output digest. It is useful only when it is
signed by an identity the consumer trusts and when the consumer checks it. A
provenance file written by the same unauthenticated script that built the
artifact can be forged.

### Reproducible builds

Reproducibility means independent builders can produce byte-identical outputs
from the same inputs. It requires controlling:

- timestamps and archive metadata;
- file ordering and locale;
- absolute paths and build directories;
- compiler/linker versions and flags;
- dependency resolution and network access;
- embedded hostnames, usernames, random seeds and build IDs.

A same-process double build is a useful first test, not proof of independent
reproducibility. A second clean builder, ideally a different host, is stronger. If
only one host is available, say so.

The Phase 15 reproducible ZIP sets a fixed timestamp, sorted paths, fixed mode
and fixed compression, and asserts two builds match. It also asserts an input
change changes the digest. That is local deterministic packaging, not an
independent rebuild.

## 10. Backup protection and restoration verification

Backups are copies of the confidentiality and integrity problem. Protect them:

- Encrypt at rest with a key stored separately from the backup.
- Authenticate ciphertext (AEAD or encrypt-then-HMAC) before decrypting.
- Restrict permissions on keys, ciphertext and temporary plaintext.
- Keep immutable/offline copies for ransomware resistance.
- Record hashes, creation time, source and retention.
- Test restoration regularly into an isolated environment.
- Verify the restored business data, not just file existence.
- Delete temporary plaintext and sidecar files after restore.
- Document RTO/RPO and the authority to restore.

SQLite requires care: copying only the main database while a WAL contains
uncheckpointed changes yields a stale backup. Checkpoint or use the backup API,
and remove stale `-wal`/`-shm` files before restoring. The Phase 15 incident
exercise hit exactly this bug and fixed it by checkpointing before backup and
removing sidecars before restore.

## 11. Review and evidence

For infrastructure/supply-chain work, record:

- the exact tool and version;
- the command and environment;
- the input lock/hash and output hash;
- what was actually verified (bytes, signature, policy, restore);
- what was not (independent trust, hosted CI, clean host, production network);
- the threat model's residual risk.

Run the local groups:

```bash
python3 evaluations/phase-15/verify/run_suite.py --group=filesystem-and-process-security
python3 evaluations/phase-15/verify/run_suite.py --group=software-supply-chain-security
```

These execute path traversal/symlink checks, descriptor confinement, private
temp files, argv/env isolation, timeout/rlimit behavior, pin/hash/SBOM/signature
checks, reproducible ZIP comparison, advisory/license policy and tamper
detection. They do not prove kernel sandbox strength, external registry trust,
independent build reproducibility or that any package is vulnerability-free.
