---
title: "OpenSSL: TLS contexts, certificate verification and libcrypto boundaries"
topic: "libraries/cpp/openssl"
scope: "How to use OpenSSL 3.x libssl and libcrypto safely: context ownership, certificate and hostname verification, error handling, providers, testing and performance"
status: researched
last_verified: 2026-12-13
confidence: high
sources:
  - https://docs.openssl.org/3.0/man7/ssl/
  - https://docs.openssl.org/3.0/man3/SSL_CTX_new/
  - https://docs.openssl.org/3.0/man3/SSL_CTX_set_verify/
  - https://docs.openssl.org/3.0/man3/SSL_set1_host/
  - https://docs.openssl.org/3.0/man3/SSL_read/
  - https://docs.openssl.org/3.0/man3/ERR_get_error/
  - https://docs.openssl.org/3.0/man7/provider/
related:
  - references/languages/cpp/cpp.md
  - references/languages/cpp/advanced-c-cpp.md
  - references/engineering/cryptography/cryptography-engineering.md
  - references/engineering/security/quality-security.md
---

# OpenSSL

OpenSSL provides two libraries that are often discussed as one: `libcrypto` for
cryptographic primitives, X.509 certificates and key handling, and `libssl` for
TLS. A TLS client can look correct while accepting the wrong server if hostname
verification is missing; a server can look correct while presenting an
incomplete chain. Most failures are not cipher failures. They are ownership,
verification, error-queue and lifecycle mistakes around the TLS state machine.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Writing a C or C++ TLS client or server against OpenSSL 3.x.
- A handshake fails and the error queue only shows a generic message.
- A certificate verifies with `openssl verify` but the client still rejects it.
- Configuring a private CA, client certificate, ALPN or SNI.
- Selecting providers, legacy algorithms or a FIPS-oriented deployment.
- Read `references/engineering/cryptography/cryptography-engineering.md` for
  primitive and key-lifecycle decisions. This page owns the OpenSSL API and TLS
  connection boundary, not custom cryptography.

## The model

```text
libcrypto
  ├─ providers       default, legacy, FIPS; algorithm implementations
  ├─ X509_STORE      trust anchors and verification parameters
  ├─ EVP_PKEY        keys and signatures
  └─ RAND, BIO, ERR  randomness, I/O abstraction, error queue

libssl
  ├─ SSL_CTX         method, versions, ciphers, verification policy, certs
  ├─ SSL             one connection; owns references to context and BIO
  └─ SSL_SESSION     resumable session state
```

`SSL_CTX` is the configuration template. Create it once per role and reuse it
for many connections; do not create one per request without a measured reason.
`SSL` is per connection. Both are reference-counted, and freeing the context
before its connections is a use-after-free. In OpenSSL 1.1.0 and later, library
initialisation is automatic; do not call the removed `SSL_library_init` pattern
from older examples.

### Verification is two checks

A TLS handshake can prove that a peer possesses a private key for a certificate.
It does not, by itself, prove that the certificate is trusted for the name you
intended to reach. You need both:

1. **Chain verification:** the certificate chains to a trust anchor in the
   configured store, with valid signatures, dates and constraints.
2. **Identity verification:** the certificate is valid for the requested DNS
   name or IP address.

`SSL_CTX_set_verify(ctx, SSL_VERIFY_PEER, ...)` enables chain verification.
`SSL_set1_host(ssl, hostname)` configures the expected hostname, including
wildcard rules. A client that only sets `SSL_VERIFY_PEER` can still connect to a
valid certificate for the wrong host.

### TLS 1.3 and providers

OpenSSL 3.x moved algorithm implementations into providers. The default provider
is normally loaded automatically; the legacy provider is not. A FIPS provider
exists, but loading it does not by itself make an application FIPS validated.
The module, build, configuration and operational controls all matter. Do not
lower the security level or load the legacy provider just to make an old
protocol work; fix the peer or the certificate instead.

TLS 1.3 separates cipher suites from key-exchange groups and signatures.
`SSL_CTX_set_ciphersuites` configures TLS 1.3 suites; `SSL_CTX_set_cipher_list`
configures earlier protocol suites. Setting only one leaves the other at its
default. Prefer the library defaults unless a compatibility matrix requires a
change, and record why.

## Working knowledge

### A client context with verification

```c
#include <openssl/ssl.h>
#include <openssl/err.h>
#include <openssl/x509v3.h>

SSL_CTX *make_client_ctx(void)
{
    SSL_CTX *ctx = SSL_CTX_new(TLS_client_method());
    if (ctx == NULL)
        return NULL;

    if (SSL_CTX_set_min_proto_version(ctx, TLS1_2_VERSION) != 1)
        goto fail;

    SSL_CTX_set_verify(ctx, SSL_VERIFY_PEER, NULL);
    SSL_CTX_set_verify_depth(ctx, 8);

    if (SSL_CTX_set_default_verify_paths(ctx) != 1)
        goto fail;

    return ctx;

fail:
    SSL_CTX_free(ctx);
    return NULL;
}
```

This example is illustrative and was not executed in this batch. `TLS1_2_VERSION`
is a floor, not a requirement to use TLS 1.2; TLS 1.3 is negotiated when both
sides support it. `SSL_CTX_set_default_verify_paths` uses the system trust store
as configured by the OpenSSL build. A bundled application may need an explicit
CA file instead; do not assume the target machine's store matches yours.

### Hostname, SNI and connection setup

```c
int connect_tls(SSL_CTX *ctx, int fd, const char *host)
{
    SSL *ssl = SSL_new(ctx);
    if (ssl == NULL)
        return -1;

    if (SSL_set_tlsext_host_name(ssl, host) != 1)
        goto fail;

    if (SSL_set1_host(ssl, host) != 1)
        goto fail;

    if (SSL_set_fd(ssl, fd) != 1)
        goto fail;

    if (SSL_connect(ssl) != 1)
        goto fail;

    if (SSL_get_verify_result(ssl) != X509_V_OK)
        goto fail;

    /* Use ssl here. */
    SSL_free(ssl);
    return 0;

fail:
    print_ssl_errors("tls connect");
    SSL_free(ssl);
    return -1;
}
```

SNI (`SSL_set_tlsext_host_name`) tells a virtual host which certificate to
present. Hostname verification (`SSL_set1_host`) tells the client which name must
appear in that certificate. They are related but not interchangeable. When a
connection uses an IP address, use the IP-aware verification API or a certificate
with the correct IP subject alternative name; do not pass an IP as a DNS name
and assume the library normalises it.

`SSL_set_fd` associates a socket descriptor; the `SSL` object does not take
ownership of the descriptor. Close the socket exactly once after freeing the SSL
object. For non-blocking sockets, handle `SSL_ERROR_WANT_READ` and
`SSL_ERROR_WANT_WRITE` and wait on the corresponding readiness condition. Do not
busy-loop on a `WANT_*` result.

### Read, write and shutdown

```c
int tls_write_all(SSL *ssl, const unsigned char *buf, size_t len)
{
    size_t off = 0;
    while (off < len) {
        int n = SSL_write(ssl, buf + off, (int)(len - off));
        if (n <= 0) {
            int err = SSL_get_error(ssl, n);
            if (err == SSL_ERROR_WANT_WRITE || err == SSL_ERROR_WANT_READ)
                continue; /* Wait for readiness in a real event loop. */
            return -1;
        }
        off += (size_t)n;
    }
    return 0;
}
```

`SSL_write` and `SSL_read` return a positive byte count, zero for a clean
shutdown or EOF (depending on direction), or a negative value whose meaning comes
from `SSL_get_error`, not from `errno` alone. A short write is normal; loop until
the buffer is drained. `SSL_pending` reports bytes already decrypted and buffered;
it is not a substitute for reading until `WANT_READ`.

Shutdown is bidirectional. Call `SSL_shutdown`; a return of 0 means the
close-notify was sent but the peer's close-notify has not arrived, so call again
after reading. A return of 1 means complete. Do not call `close` on the socket
before the TLS close-notify if the protocol requires a clean shutdown, and do not
wait forever for a peer that disappeared.

### Error queue

```c
void print_ssl_errors(const char *where)
{
    unsigned long e;
    char text[256];

    fprintf(stderr, "%s\n", where);
    while ((e = ERR_get_error()) != 0) {
        ERR_error_string_n(e, text, sizeof(text));
        fprintf(stderr, "  %s\n", text);
    }
}
```

The OpenSSL error queue is thread-local. Clear it before an operation when you
need to attribute a failure, and drain it after a failure. A generic "certificate
verify error" is not enough; use `SSL_get_verify_result` and
`X509_verify_cert_error_string` for the verification code. The error queue can
contain several errors; print all of them before discarding them.

### Certificates and private keys

For a server, load the certificate chain and private key into the context:

```c
if (SSL_CTX_use_certificate_chain_file(ctx, "server-chain.pem") != 1)
    fail();
if (SSL_CTX_use_PrivateKey_file(ctx, "server-key.pem", SSL_FILETYPE_PEM) != 1)
    fail();
if (SSL_CTX_check_private_key(ctx) != 1)
    fail();
```

The chain file should contain the leaf certificate first, followed by
intermediates that help the client build a path. Do not include the root unless
the protocol requires it. The private key must be permission-protected and loaded
from a secure location; a key in the repository or command line is compromised.

For a client certificate, load the certificate and key into the context and set
the verification mode on the server side to request or require it. Client
authentication is not authorization: map the verified identity to permissions
after the handshake.

### ALPN and protocol selection

`SSL_CTX_set_alpn_protos` advertises protocol names; the server selects one and
the client reads it with `SSL_get0_alpn_selected`. A successful TLS handshake
does not prove that the application protocol was agreed. If the application
requires HTTP/2 or a specific protocol, check the selected value and fail
explicitly when it is absent.

## Testing and debugging

- Use `openssl s_client` to inspect the chain, negotiated protocol, cipher and
  verification result. Do not treat a completed handshake as proof of hostname
  verification; pass the verification options.
- Use `openssl verify -CAfile <ca.pem> <leaf.pem>` to test chain building
  separately from the TLS client.
- Test an expired certificate, a wrong hostname, a missing intermediate, an
  untrusted root and a revoked certificate where revocation checking is part of
  the design.
- Test with the system trust store and with an explicit test CA. A client that
  only works with the developer's store is not portable.
- Run under AddressSanitizer/UndefinedBehaviorSanitizer where possible. OpenSSL
  objects have non-trivial lifetimes, and double-free/use-after-free is a common
  integration bug.
- Capture the error queue and `SSL_get_verify_result`, not only the process exit
  status.
- Test a clean shutdown, an abrupt socket close, a non-blocking `WANT_READ`, and
  a large write that requires multiple calls.

```bash
openssl version -a
openssl s_client -connect example.com:443 -servername example.com \
  -verify_hostname example.com -verify_return_error </dev/null
openssl verify -CAfile test-ca.pem leaf.pem
```

The commands above were not executed for this page. Output differs with the
OpenSSL build, trust store and peer. A handshake that prints `Verify return
code: 0 (ok)` still needs a hostname check appropriate to the API you use.

## Security

- **Never disable verification** to make a connection work. `SSL_VERIFY_NONE` on
  a client turns TLS into encryption without authentication.
- **Always verify the hostname** with `SSL_set1_host` or the verification
  parameter API. Chain validity is not identity.
- **Set a minimum protocol version.** TLS 1.0/1.1 are obsolete; prefer TLS 1.2 as
  a floor and TLS 1.3 where supported.
- **Do not lower the security level** or load the legacy provider without a
  documented compatibility requirement. Weak algorithms become an attack path.
- **Protect private keys.** Use file permissions, an OS keystore or an HSM.
  Never log key material, session tickets or plaintext application data.
- **Check return values.** A failed `SSL_CTX_use_certificate_chain_file` or
  `SSL_CTX_set_default_verify_paths` must stop startup, not fall back silently.
- **Validate application data after TLS.** TLS protects the channel; it does not
  validate the HTTP request, the JSON schema or the peer's authorization.
- **Revocation is a design decision.** OCSP and CRL checking have privacy,
  availability and latency costs. Do not claim revocation safety if it is not
  configured and tested.
- **Provider configuration is not a FIPS certificate.** A FIPS provider can be
  part of a validated deployment, but the application, module and operating
  environment must satisfy the relevant validation scope.

## Performance

TLS cost is dominated by handshakes, certificate-chain validation and public-key
operations, not by symmetric encryption of a large stream. Reuse connections and
sessions where the protocol permits. TLS 1.3 reduces handshake round trips, but
session resumption, 0-RTT replay properties and ticket key rotation are
application decisions.

- Create one `SSL_CTX` per role and reuse it.
- Avoid creating a new trust store or reloading the system store per connection.
- Use non-blocking I/O and an event loop; do not block a thread per connection
  without a measured reason.
- Read and write in reasonably sized buffers; tiny writes add record and system
  call overhead, while unbounded buffers increase memory.
- Check whether the bottleneck is handshake CPU, certificate verification,
  network RTT or application processing. Profiling the whole process is more
  useful than timing a cipher in isolation.
- Do not claim a throughput number without recording the OpenSSL version, CPU,
  TLS version, cipher, certificate type and message size.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| Handshake fails with no useful message | Error queue was not drained | Call `SSL_get_error` and print `ERR_get_error` entries |
| Certificate verifies in `openssl verify` but not in the client | Client has a different trust store or no hostname | Configure the CA explicitly and call `SSL_set1_host` |
| Client connects to the wrong virtual host | SNI not set | Set `SSL_set_tlsext_host_name` before handshake |
| Server sends an incomplete chain | Chain file lacks intermediates | Build leaf-first chain and test with a clean client |
| `SSL_read` returns 0 unexpectedly | Peer closed, or close-notify arrived | Treat as EOF; inspect shutdown state |
| Event loop spins at 100% CPU | `WANT_READ`/`WANT_WRITE` handled by retrying immediately | Wait for socket readiness |
| Crash on shutdown | Context freed before connections or double free | Establish clear ownership; free `SSL` before `SSL_CTX` |
| Works with TLS 1.2, fails with 1.3 | Cipher-suite configuration only covers one version | Configure both or use defaults |
| Legacy peer cannot connect | Security level or provider excludes its algorithm | Fix the peer; do not silently weaken the client |

## Verification

```bash
openssl version -a
openssl s_client -connect 127.0.0.1:8443 -servername localhost \
  -CAfile test-ca.pem -verify_hostname localhost -verify_return_error </dev/null
openssl verify -CAfile test-ca.pem -untrusted intermediate.pem leaf.pem
```

Run the project's TLS integration tests against a test CA, then repeat with an
expired certificate, a wrong hostname and a missing intermediate. Record the
OpenSSL version and the verification result. A successful handshake without a
hostname check is not a passing security test.

## Sources

- OpenSSL, *SSL/TLS*: <https://docs.openssl.org/3.0/man7/ssl/>
- OpenSSL, `SSL_CTX_new`: <https://docs.openssl.org/3.0/man3/SSL_CTX_new/>
- OpenSSL, `SSL_CTX_set_verify`: <https://docs.openssl.org/3.0/man3/SSL_CTX_set_verify/>
- OpenSSL, `SSL_set1_host`: <https://docs.openssl.org/3.0/man3/SSL_set1_host/>
- OpenSSL, `SSL_read`: <https://docs.openssl.org/3.0/man3/SSL_read/>
- OpenSSL, error handling: <https://docs.openssl.org/3.0/man3/ERR_get_error/>
- OpenSSL, providers: <https://docs.openssl.org/3.0/man7/provider/>

## Related

- `references/languages/cpp/cpp.md` — C++ ownership, builds and native boundaries.
- `references/languages/cpp/advanced-c-cpp.md` — ABI, linking and production C/C++.
- `references/engineering/cryptography/cryptography-engineering.md` — primitive and key-lifecycle decisions.
- `references/engineering/security/quality-security.md` — application security review.
