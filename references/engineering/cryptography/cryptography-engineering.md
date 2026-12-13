---
title: "Cryptography engineering: primitives, keys and misuse resistance"
topic: "engineering/cryptography/cryptography-engineering"
scope: "How to select vetted cryptographic primitives and manage keys, nonces, protocols and migrations without inventing cryptography"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://www.rfc-editor.org/rfc/rfc5116
  - https://www.rfc-editor.org/rfc/rfc5869
  - https://www.rfc-editor.org/rfc/rfc8446
  - https://csrc.nist.gov/pubs/sp/800/38/d/final
  - https://libsodium.gitbook.io/doc/
  - https://cheatsheetseries.owasp.org/cheatsheets/Cryptographic_Storage_Cheat_Sheet.html
related:
  - references/engineering/security/quality-security.md
  - references/engineering/security/pki-tls-lifecycle.md
  - references/engineering/security/advanced-security.md
---

# Cryptography engineering

Cryptography fails quietly. A wrong cipher mode, a reused nonce, a missing integrity check or a key copied into a log can leave a system that passes every functional test while providing none of the property it claims. The engineering work is therefore mostly selection, composition, key lifecycle and misuse testing, not writing primitives.

This page covers those decisions. It does not provide a custom protocol design and does not replace a cryptographic review for high-value systems. TLS operations, PKI issuance and certificate lifecycle are covered by the linked security pages.

## When to use this page

- You need to store, transmit or verify sensitive data and must choose a primitive or library.
- You are reviewing code that uses encryption, hashing, signatures or random values.
- You need to rotate keys, encrypt data at rest or design envelope encryption.
- You are planning a migration to post-quantum algorithms or new TLS parameters.
- You are deciding whether to build a protocol or adopt an existing one.
- Do not use this page to invent a cipher, hash, mode or key-exchange scheme.

## The model

Cryptography provides properties, not "security" in general:

| Property | Mechanism family | What it does not provide |
| --- | --- | --- |
| Confidentiality | AEAD or stream cipher | Integrity by itself; access control |
| Integrity and authenticity | AEAD, MAC, signature | Confidentiality |
| Password verification | Memory-hard password hash | Encryption of the password |
| Key derivation | KDF (HKDF, PBKDF2, Argon2) | Randomness; key storage |
| Key agreement | ECDH/X25519, TLS handshake | Authentication without a trust anchor |
| Non-repudiation | Digital signature | Truth of the signed statement |
| Randomness | OS CSPRNG | Secrecy of a leaked key |

A safe construction has four parts:

1. **A threat model.** Who can read, modify, replay or delete data? What is the impact? Which attacker capability is out of scope?
2. **A vetted primitive and construction.** Prefer a complete library API such as an AEAD, a password-hash function or a TLS stack over assembling modes and paddings.
3. **Key management.** Generation, storage, access, rotation, revocation, backup and destruction.
4. **Protocol and implementation discipline.** Domain separation, nonce uniqueness, error handling, versioning and constant-time behaviour where required.

If you cannot name the property and the attacker, you are not ready to choose a primitive.

## Working knowledge

### Select by purpose

| Purpose | Reasonable choice | Notes |
| --- | --- | --- |
| Encrypt data with integrity | AES-GCM or ChaCha20-Poly1305 through a vetted library | Never reuse a key/nonce pair; follow the library's nonce limits |
| Password storage | Argon2id, scrypt or PBKDF2 with calibrated cost | Use a unique salt; store the algorithm and parameters; upgrade on login |
| Derive keys from a shared secret | HKDF with a salt and context label | Do not use a raw hash as a KDF |
| Message authentication | HMAC-SHA-256 or an AEAD | Compare tags in constant time |
| Digital signatures | Ed25519 or ECDSA with a vetted library | Protect private keys; include domain separation |
| Key agreement | X25519 or ECDHE inside TLS/Noise | Authenticate the peer; prevent downgrade |
| Transport | TLS 1.3 or a maintained TLS library | Verify certificates and host names |
| Random tokens | OS CSPRNG with enough entropy | Do not use a general-purpose PRNG |
| Post-quantum migration | Hybrid classical + ML-KEM/ML-DSA where supported | Plan crypto-agility; do not deploy unreviewed custom hybrids |

The table is a starting point, not a mandate. A regulated environment, a hardware constraint or an interoperability requirement can change the choice. Record the reason and the review date.

### AEAD and nonces

AEAD combines encryption and integrity. It needs a key, a nonce and associated data. The associated data is authenticated but not encrypted; use it for protocol version, tenant ID, record ID or other context that must not be separated from the ciphertext.

The hard invariant is **unique nonce per key**. Reusing a nonce with the same key can destroy confidentiality and integrity. Choose one of these designs:

- a random nonce only within the library's documented safe limit;
- a counter persisted atomically with the key;
- a key per message or per session, derived with a unique context.

Do not generate a nonce from a timestamp, a user ID or a counter that resets after a crash. Store the nonce with the ciphertext and include the algorithm and key version in the envelope.

```text
envelope = version || algorithm || key_id || nonce || ciphertext || tag
associated_data = version || algorithm || key_id || tenant || record_id
```

The exact serialization is your protocol. Version it, parse it strictly, and reject unknown algorithms rather than guessing.

### Key derivation and domain separation

HKDF extracts a uniform key from input keying material and expands it with an info string. Use distinct info labels for distinct purposes:

```text
encryption_key = HKDF(secret, salt, info="app/v1/record-encryption")
index_key      = HKDF(secret, salt, info="app/v1/blind-index")
```

Without domain separation, the same key material can be reused in two constructions that were not designed to share it. A raw hash of a password or shared secret is not a substitute for a KDF.

### Key lifecycle

Plan the whole lifecycle before writing data:

- **Generation.** Use the platform CSPRNG or a key-management service. Record the algorithm, size and creation time.
- **Storage.** Prefer an OS keychain, HSM or cloud KMS. If keys are files, restrict permissions and separate them from the data they protect.
- **Access.** Give each workload its own identity and the minimum key operations. Audit decrypt and sign calls.
- **Rotation.** Use key IDs and envelope encryption so old data remains decryptable while new writes use a new key. Re-encrypt lazily or in a background job; do not invalidate all old ciphertext at once.
- **Revocation.** Know how to stop a compromised key from being used. Rotation is not revocation if the old key remains valid.
- **Backup and recovery.** A key backup is a high-value secret. Test restore without exposing the key to logs or tickets.
- **Destruction.** Deleting a key makes ciphertext unrecoverable; confirm the retention policy and legal holds.

Envelope encryption separates a long-lived key-encryption key from per-record data keys. The data key is encrypted by the KEK and stored with the record. This limits the amount of data under one key and makes rotation practical.

### Randomness

Use the operating system's cryptographic random source through the language or library API. Do not use `Math.random`, a seeded PRNG, time, process ID or a UUID as a secret. Check fork safety: a process that forks after seeding a userspace PRNG can produce duplicate streams. Modern library APIs usually handle this; verify the contract.

Randomness is also needed for salts, nonces, IVs and tokens. A predictable salt weakens password attacks; a predictable nonce can break AEAD.

### Protocols

Do not invent a handshake, a key-exchange framing or an authenticated encryption scheme from primitives. Use TLS, Noise, SSH, Signal-style protocols or a library-provided sealed-box API with a clear threat model.

A sealed box without sender authentication is not a signature. A MAC without a key exchange is not a secure channel. A signature proves possession of a private key, not that the signer understood or authorized the content. Name the property precisely in the API and the documentation.

TLS 1.3 is the default for new transport work where available. Configure certificate verification, host-name verification, a minimum protocol version and a trust store deliberately. Do not disable verification to make a development environment work; fix the trust configuration instead.

### Post-quantum migration

Post-quantum algorithms change key sizes, ciphertext sizes and performance. Plan for crypto-agility:

- keep algorithm identifiers and key IDs in the envelope;
- support hybrid key establishment during migration;
- inventory where keys and ciphertext are stored and how long they must remain confidential;
- prioritize long-lived confidentiality data first;
- test interoperability with peers before switching;
- do not claim quantum resistance for a system that still relies on a classical-only signature or key exchange.

Follow standards bodies and library documentation for approved algorithms and parameters. Do not implement a new post-quantum primitive yourself.

## Testing and debugging

Test the construction, not just the round trip.

- Use published test vectors for the library and mode.
- Test tampered ciphertext, truncated tags, wrong associated data, wrong key ID and unknown algorithm versions.
- Test nonce reuse detection or prevention in the envelope layer.
- Test key rotation: old records decrypt, new records use the new key, and a revoked key is rejected.
- Test password-hash upgrades on successful login.
- Test the random source in the deployed environment, including after fork or container start.
- Fuzz the envelope parser and any protocol decoder.
- Run secret scanning and dependency review in CI.

Debugging cryptography by printing keys or plaintext is usually the wrong move. Log key IDs, algorithm names, nonce lengths, envelope versions and error codes. Never log the key, the plaintext, the password or the full token. If you must reproduce a failure, use a disposable test key and synthetic data.

Constant-time behaviour matters for comparisons of secrets and for some implementations. Use the library's constant-time comparison; do not assume a normal string comparison is safe. Do not claim side-channel resistance without a dedicated review.

## Security

- Use vetted libraries and complete constructions; do not write primitives.
- Authenticate ciphertext before decrypting or acting on plaintext.
- Keep keys out of source, images, logs, crash dumps and tickets.
- Give each tenant or purpose a separate key where the threat model requires it.
- Rotate and revoke; test the recovery path.
- Verify TLS certificates and host names; do not ship a disable-verification flag.
- Treat decryption failures as a single generic error to avoid padding or oracle leaks.
- Protect against replay with nonces, timestamps or protocol state, not just encryption.
- Review dependencies for maintenance and known vulnerabilities; cryptographic libraries are high-value supply-chain targets.
- Plan for key compromise: what data is exposed, how to rotate, how to notify.

## Performance

Cryptography is usually not the bottleneck, but the choice matters on constrained devices and high-throughput services.

- AES-GCM is fast with hardware acceleration; ChaCha20-Poly1305 is often faster in software or on devices without AES acceleration.
- Measure with the actual message sizes; per-message overhead dominates small records.
- Password hashing is intentionally expensive. Calibrate cost to the login budget and the server's capacity, and re-evaluate as hardware improves.
- Key rotation and re-encryption can be I/O-bound; rate-limit background work.
- TLS handshakes and certificate validation have a cost; session resumption can help, but do not weaken forward secrecy without understanding the trade.
- Benchmark the complete operation, including encoding and storage, not only the cipher call.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Ciphertext can be altered undetected | Encryption without authentication or tag not verified | Use an AEAD and verify the tag before use |
| Same plaintext produces repeated ciphertext pattern | Nonce or IV reuse | Use a unique nonce per key; rotate the key if reuse is suspected |
| Password database cracks quickly | Fast hash, missing salt or weak parameters | Migrate to a memory-hard password hash; upgrade on login |
| Old data cannot be read after rotation | Key ID missing or old key deleted too early | Keep versioned keys; rotate with overlap; test decryption |
| "Random" tokens repeat | Non-cryptographic PRNG or fork issue | Use the OS CSPRNG through the library API |
| TLS works only with verification disabled | Trust store or host-name mismatch | Fix the certificate chain and configuration; never ship the bypass |
| Decryption error reveals whether padding was valid | Distinct error paths or timing | Return one generic failure; use a vetted construction |
| Post-quantum migration breaks clients | Algorithm or key-size assumptions | Negotiate hybrid suites; version the envelope; test peers |

## Verification

This page is documentation-only. No cryptographic library, protocol or key lifecycle was executed for this batch. To verify an implementation:

1. Resolve the library and protocol versions from the project; do not trust a version-independent claim for a version-specific API.
2. Run published test vectors and the negative tests above.
3. Confirm nonce uniqueness under concurrency, retries and crash recovery.
4. Test rotation, revocation and restore with disposable keys.
5. Verify TLS verification and host-name checking in the packaged application.
6. Obtain an independent cryptographic review for a new protocol, a custom envelope or a high-value key-management design.
7. Record what was tested and what remains a design assumption.

## Sources

- RFC 5116, AEAD interface: <https://www.rfc-editor.org/rfc/rfc5116>
- RFC 5869, HKDF: <https://www.rfc-editor.org/rfc/rfc5869>
- RFC 8446, TLS 1.3: <https://www.rfc-editor.org/rfc/rfc8446>
- NIST SP 800-38D, GCM: <https://csrc.nist.gov/pubs/sp/800/38/d/final>
- libsodium documentation: <https://libsodium.gitbook.io/doc/>
- OWASP cryptographic storage cheat sheet: <https://cheatsheetseries.owasp.org/cheatsheets/Cryptographic_Storage_Cheat_Sheet.html>

## Related

- [Quality and security](../security/quality-security.md): threat modelling, secure defaults and review.
- [PKI and TLS lifecycle](../security/pki-tls-lifecycle.md): certificate issuance, revocation, rotation and trust failures.
- [Advanced security](../security/advanced-security.md): authentication, authorization, secrets and supply-chain controls.