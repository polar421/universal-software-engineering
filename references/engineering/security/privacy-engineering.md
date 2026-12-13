---
title: "Privacy engineering: minimization, retention, redaction, export and deletion"
topic: "engineering/security/privacy-engineering"
scope: "Data minimization and classification, PII detection, logging without secrets, retention, export/deletion, encrypted backups, diagnostics and secure temporary storage"
status: researched
last_verified: 2026-12-07
confidence: high
sources:
  - https://www.nist.gov/privacy-framework
  - https://gdpr-info.eu/
  - https://csrc.nist.gov/pubs/sp/800/53/r5/final
  - https://owasp.org/www-project-top-ten/
related:
  - references/engineering/security/application-security.md
  - references/engineering/security/incident-response-and-recovery.md
  - labs/secrets-and-privacy-engineering/README.md
  - reports/phase-15-final-report.md
---

# Privacy engineering

Privacy engineering is the practice of making data handling a property of the
system rather than a promise in a policy document. It asks four questions at
every boundary:

1. **Do we need this data at all?**
2. **Who and what can see it, and for how long?**
3. **Can we prove where it went and remove it when required?**
4. **Can we operate the system without turning logs, metrics, backups and test
   fixtures into a second copy of the personal data?**

Legal obligations vary by jurisdiction and context. This page is technical
guidance, not legal advice. The local Phase 15 fixtures use synthetic personal
data and credentials only.

## 1. Data minimization and purpose limitation

Collect the minimum needed for a stated purpose:

- Prefer a stable pseudonymous identifier over a name, email and phone when the
  product only needs to recognize a returning user.
- Do not collect a field "for later" without a purpose and a retention decision.
- Derive rather than store: compute an age band instead of a birth date, a
  country instead of a full address, a boolean eligibility instead of a document
  image.
- Separate optional analytics from core functionality; default optional
  collection off.
- Avoid silent secondary use. A support email address collected for account
  recovery should not become a marketing list without a separate basis and
  choice.
- Minimize at the API boundary: reject fields the service does not need instead
  of storing them because the client sent them.

Data minimization reduces breach impact, storage cost, deletion complexity and
the number of places that must be audited. It is not merely a policy preference.

## 2. Classification and handling

A practical classification:

| Class | Examples | Typical handling |
| --- | --- | --- |
| Public | product docs, public keys | integrity and availability |
| Internal | architecture notes, non-sensitive metrics | access control, no public export |
| Confidential | business records, contracts | encryption, least privilege, audit |
| Restricted | credentials, payment data, health data, precise location | strong encryption, narrow access, no logs, retention limit |

Classify by the harm of disclosure and the harm of alteration, not by the name of
the team that owns the data. A support ticket can contain restricted data in a
free-text field even if the schema calls it "internal".

For each class, define:

- allowed storage locations and regions;
- who may read/write/export;
- encryption and key management;
- logging restrictions;
- retention and deletion;
- backup handling;
- incident severity and notification path.

The classification must be visible to developers. A label in a governance
spreadsheet that no code path consults does not protect anything.

## 3. PII and secret detection

Detection is a safety net, not a substitute for schema-level controls.

Useful detectors:

- email addresses, phone numbers, government identifiers, payment-card numbers
  (with a Luhn check to reduce false positives);
- cloud access keys, GitHub/Slack tokens, bearer tokens, private-key blocks;
- names and addresses are context-dependent and generally require a data
  inventory or a trained model, not a regular expression;
- high-entropy strings can indicate secrets but also hashes, IDs and compressed
  data.

Design rules:

- Detect in structured fields and free text; apply field-name rules and
  value-pattern rules.
- Redact before writing to logs, traces, error trackers, analytics, crash
  reports and test snapshots.
- Do not log the original value alongside the redacted value.
- Keep a count/type of redactions for diagnostics, not the secret itself.
- Test with synthetic values that look realistic but are not real people's data.
- Record false positives and false negatives; a detector that redacts every long
  number may destroy legitimate data, and one that misses a new token format
  gives false confidence.

The local `privacy.Redactor` combines a registered-secret list, email/phone/SSN/
bearer/cloud-token/private-key patterns and a Luhn-validated card detector. It
preserves a non-Luhn card-like number. The suite tests positive and negative
cases and 100 generated redaction rounds. It does not detect names, addresses or
novel token formats.

## 4. Logging without leaking

Logs are a common uncontrolled copy of personal data. A structured logger should
enforce:

- an allowlist of fields for high-risk events, or a sensitive-key denylist plus
  value-pattern redaction;
- no request bodies, cookies, authorization headers, passwords, tokens or full
  query strings by default;
- no full email/phone in info-level logs unless operationally necessary; use a
  stable pseudonymous id;
- correlation ids that are random and not derived from personal data;
- bounded message sizes so a malicious payload cannot fill the disk;
- access control and retention for the log store itself;
- a documented process for deleting a data subject's logs when required.

Be careful with "debug" and "trace" levels. They are often enabled temporarily
during an incident, exactly when sensitive data is most likely to be present.
Redaction must apply at every level, and production should not be able to enable
a raw-body dump through a runtime flag.

The local JSONL logger redacts by key (`password`, `token`, `email`,
`authorization`, and others), redacts registered secrets and patterns, writes
mode `0600`, and the test asserts the plaintext values are absent. It does not
provide tamper-evident storage or centralized access control.

## 5. Retention and deletion

Retention is a design decision with a clock:

- Define a retention period per data class and per purpose.
- Prefer automatic expiry over manual cleanup.
- Delete derived copies (caches, search indexes, analytics, exports, backups)
  according to their own lifecycle.
- Make deletion idempotent and auditable: record that a deletion occurred
  without retaining the deleted content.
- Handle legal holds and fraud/security retention explicitly; do not silently
  override a deletion request with an undocumented exception.
- Verify cascades. A person row deleted while event rows remain is a privacy
  incident, not a successful deletion.
- Backups need a deletion strategy: expire them on a schedule or support
  selective re-application of deletion records; "we never delete backups" is a
  policy decision that must be stated.

The local `PrivacyStore` uses SQLite foreign keys with `ON DELETE CASCADE` and
asserts that deleting a person removes all events. The test does not cover
backup retention, legal holds or a distributed search index.

## 6. Export and access requests

A user-data export should be:

- authenticated and authorized to the data subject (or a verified delegate);
- complete for the defined scope, but not a backdoor into other users' data;
- machine-readable and documented;
- generated without leaking secrets or other people's data;
- delivered over a secure channel, not a predictable public URL;
- logged without embedding the exported content in the log.

The test creates two synthetic people, exports one, and asserts the other
person's email and amount are absent. It does not test identity verification,
large-export streaming, rate limits or a real download endpoint.

## 7. Encryption, keys and backups

Encryption at rest protects against media theft and some unauthorized reads; it
does not protect against a compromised application with the key. In transit,
TLS protects against network observers and tampering, but only when certificate
validation is correct.

For backups:

- Encrypt with a key stored separately from the ciphertext.
- Authenticate ciphertext before decrypting; encrypt-then-MAC or an AEAD mode.
- Use a KDF with an explicit cost for a passphrase; a random key is preferable
  when key management permits.
- Set `0600` on the key, ciphertext and restored plaintext; use a `0700`
  directory.
- Verify the plaintext hash after restore and verify business-level invariants.
- Remove temporary plaintext and SQLite WAL/SHM sidecars after restore.
- Test tamper detection: one flipped byte must fail before producing plaintext.
- Record the algorithm, parameters, key fingerprint and creation time, but not
  the key.
- Rehearse restoration, not just backup creation.

The local backup uses OpenSSL AES-256-CBC with PBKDF2 and a separate HMAC-SHA256
over the ciphertext. HMAC is checked before decryption. Tests cover encryption,
restoration, tamper rejection and key/ciphertext modes. CBC+HMAC is a local
teaching choice; a modern deployment would normally prefer an AEAD such as
AES-GCM or ChaCha20-Poly1305 with a well-reviewed key-management design.

## 8. Temporary files and diagnostics

Temporary files are a frequent leak:

- Create with `mkstemp`/`O_EXCL`, not a predictable name.
- Set the directory `0700` and file `0600` explicitly.
- Do not put secrets in a filename, command line or environment variable visible
  to other users.
- Delete in a `finally` block; also sweep stale files at startup.
- Avoid `/tmp` for sensitive data when a private runtime directory is available.
- Do not include raw personal data in crash dumps, core dumps or telemetry
  labels.
- Make diagnostic bundles opt-in, reviewable and redacted; a "download all logs"
  button is an exfiltration path.
- Keep test fixtures synthetic and exclude them from production data stores.

A privacy-preserving diagnostic should answer "what failed, where, with which
correlation id and version?" without answering "what did the user type?".

## 9. Threat model for privacy

Include insiders, support staff, backups, analytics, third-party processors,
logs, test environments and AI context windows. A useful table:

| Risk | Example | Control | Evidence |
| --- | --- | --- | --- |
| Overcollection | signup form asks for birth date | remove field, derive age band | schema review |
| Log leakage | token in error message | structured logger + redactor | test asserts token absent |
| Orphaned data | person deleted, events remain | FK cascade + deletion test | row counts |
| Backup exposure | world-readable ciphertext/key | modes + encryption + HMAC | stat and decrypt tests |
| Export overreach | export includes another user | owner-scoped query | two-user test |
| Model leakage | retrieved doc echoes secret | context redaction | agent test |
| Retention drift | old events never expire | purge job + metrics | purge test |

Privacy controls need the same fail-closed treatment as authentication: if the
redactor crashes, do not fall back to logging the raw record; if the deletion
cascade fails, report failure rather than claiming success.

## 10. What the Phase 15 implementation proves

Run:

```bash
python3 evaluations/phase-15/verify/run_suite.py --group=secrets-and-privacy-engineering
```

The group executes 11 checks and 40+ assertions covering secret/PII/card
redaction, structured field filtering, detection, retention, export, cascade
deletion, encrypted backup/restore, HMAC tamper rejection, checkpoint integrity
and key/ciphertext permissions. It does not prove regulatory compliance,
identity verification for export, a production key-management service, complete
PII detection, backup retention or absence of leaks in code paths not exercised
by the suite.
