# Roadmap: Pure Standard ML Transport Layer Security (`lib/tls`) for Rune

**Status:** **Complete (`M0`–`M12`, 2026-12-14).** Owner confirmed `D3` (PFS+AEAD-only TLS 1.2), `D5`/`D6` (opt-in 0-RTT early data + RFC 9001 `TlsQuic`), and `M1` cross-library refactors (`lib/crypto` pre-expanded `Aes.gcm_key`/`CryptoAead.ctx` + `Kdf.tls13Extract`; `lib/pki` `PkiHost` over `lib/net/addr` + leaf `digitalSignature` KU + `X509.isRsaPssPublicKey`; `lib/net` `NetConn.getReadDeadline`/`getWriteDeadline` + `NetLoop.ticket`). All 11 sealed modules + 2 internal handshake state machines of `lib/tls`, 5 unit/property/SimNet/benchmark suites (`tests/lib/tls/bench.sml`: `285,768,682 instructions, 115,003,992 bytes, 3,940,348 objects`), 16 MiB fixed-heap bomb & 64 MiB streaming proof (`tls/@bomb-bound`), live `bin/rune-external tlsconf --require-oracles` (**12/12** bidirectional `OpenSSL 3.0.13`, **5/5** bidirectional `Go 1.22.2 crypto/tls` + live `curl 8.5.0` HTTPS, **12/12** BoGo-style negative state-machine attacks, RFC 8448/9001/9369 KATs, deterministic `SimNet`), 4 `RuneOnly` examples (`examples/tls/*`), and 53 `runedoc` pages (`docs/lib/tls`) are implemented and verified.

With **`lib/net`** (`1a3c7781e0`: `NetSys`, `lib/net/addr`, `lib/net`, `lib/net/sim`) and **`lib/crypto` + `lib/pki`** (`43eccdf299`: FIPS 197 AES-GCM/CCM, ChaCha20-Poly1305, HKDF/TLS-PRF, RSA-PSS/PKCS1v15, Jacobian P-256/P-384/P-521, X25519/X448, Ed25519/Ed448, FFDHE, X.509/WebPKI, OCSP stapling, CT SCTs, SPKI pinning, system CA discovery, PKCS#12) now merged on `master`, Rune has every low-level cryptographic, PKI, and socket primitive needed for a pure Standard ML '97 TLS stack with **zero C TLS library dependencies** (no OpenSSL/BoringSSL/mbedTLS FFI).

However, a direct audit of `lib/crypto`, `lib/pki`, and `lib/net` reveals four small, high-leverage improvements that should land in **`M1`** before building `lib/tls`:

1. **`lib/crypto` per-record key expansion overhead (`Aes` & `CryptoAead`):**
   Today `CryptoAead.seal` and `CryptoAead.openBox` call `Aes.expandKey key` on every invocation, and `Aes.gcmEncrypt` / `Aes.gcmDecrypt` rebuild the 16-entry 4-bit Shoup GHASH multiplication table on every single call. For TLS/HTTPS streaming (hundreds to thousands of 16 KiB records per connection), pre-expanding an opaque `Aes.gcm_key` and `CryptoAead.ctx` once per traffic key (refreshed only on TLS 1.3 `KeyUpdate`) eliminates redundant per-record key schedules and GHASH table allocations. Adding `Kdf.tls13Extract` beside `Kdf.tls13ExpandLabel` and `Kdf.tls13DeriveSecret` also avoids duplicating `HkdfSha256`/`HkdfSha384`/`HkdfSha512` dispatch inside `lib/tls`.
2. **`lib/pki` IP parsing duplication & strict TLS 1.3 leaf-certificate rules (`PkiHost`, `PkiKey`, `PkiVerify`):**
   - `lib/pki/pki_host.sml` contains ~80 lines of hand-rolled IPv4/IPv6 parsers written before `lib/net/addr` merged. Now that `lib/net/addr` (`IpAddr`, Tier-A 6-host portable, zero dependencies) is in the tree, `PkiHost` should delegate IP literal parsing to `IpAddr.fromString`/`IpAddr.toBytes` and expose `PkiHost.fromIpAddr : IpAddr.t -> host_id` for direct integration with `lib/net` and `lib/http`.
   - `PkiVerify` currently enforces CA `BasicConstraints` and intermediate `KeyUsage.keyCertSign`, plus `ExtendedKeyUsage`, but does not yet enforce leaf `KeyUsage.digitalSignature` when `KeyUsage` is present on a TLS signing certificate (RFC 5280 §4.2.1.3 & RFC 8446 §4.4.2.2).
   - `PkiKey` should distinguish `rsaEncryption` vs `id-RSASSA-PSS` SPKI key OIDs so TLS 1.3 strictly binds `rsa_pss_rsae_*` to `rsaEncryption` certificates and `rsa_pss_pss_*` to `id-RSASSA-PSS` certificates (RFC 8446 §4.2.3).
3. **`lib/net` deadline inspection (`NetConn`):**
   `lib/net/conn.sml` already tracks per-direction `readDeadline` and `writeDeadline` internally (`NetConnImpl.readDeadlineOf` / `writeDeadlineOf`), and `NetStream.make` (`docs/plans/lib/net.md`, `D11`) already provides the byte-stream seam designed for `lib/tls`. Exposing two read-only getters on `NET_CONN` — `getReadDeadline : conn -> NetDeadline.t` and `getWriteDeadline : conn -> NetDeadline.t` — lets `Tls.handshake'` (and future `lib/http` keep-alive pools) apply a handshake deadline cleanly and restore the caller's original deadlines afterward without clobbering them.
4. **Driver-owned monotonic time vs explicit PKI wall-clock time (`R8`):**
   `lib/net` (`D13` Rule `R8`) requires every transport deadline and timer to use `NetDeadline.clock ()` (monotonic clock — `Runtime.clock` on OS sockets, virtual clock in `SimNet`), never `Time.now`. Meanwhile, X.509 certificate validity (`notBefore`/`notAfter`), OCSP freshness, CT SCT timestamps, and session ticket expiry require UTC wall-clock instants (`DateTime.instant`). `lib/tls` strictly separates the two: all I/O deadlines and ticket-age calculations use `NetDeadline.clock ()`, while all certificate/OCSP/ticket wall-clock checks call an explicit injectable `clock : unit -> DateTime.instant` in `TlsConfig` (defaulting to `PkiConfig.nowInstant`), keeping `SimNet` and unit tests 100% deterministic.

What this roadmap rests on:

- **The Rune codebase.** Direct inspection of `lib/net/{library.build,conn_sig.sml,conn.sml,stream_sig.sml,stream.sml,tcp_sig.sml,udp_sig.sml,loop_sig.sml,loop.sml,error_sig.sml,deadline_sig.sml,driver_sig.sml,resolver_sig.sml,buffer_sig.sml}`, `lib/net/addr/ip_addr_sig.sml`, `lib/net/sim/sim_net_sig.sml`, `lib/crypto/{library.build,aes_sig.sml,aes.sml,chacha20_sig.sml,crypto_aead_sig.sml,crypto_aead.sml,kdf_sig.sml,kdf.sml,ec_sig.sml,rsa_sig.sml,crypto_random_sig.sml}`, `lib/pki/{library.build,pki_sig.sml,pki.sml,pki_alg_sig.sml,pki_alg.sml,pki_key_sig.sml,pki_key.sml,pki_name_sig.sml,pki_host_sig.sml,pki_host.sml,pki_verify_sig.sml,pki_verify.sml,pki_trust_store_sig.sml,x509_sig.sml,x509_ocsp_sig.sml,pki_ct_sig.sml}`, `docs/plans/lib/net.md`, and `docs/plans/lib/pki.md`.
- **The specifications.**
  - **TLS 1.3:** RFC 8446 (TLS 1.3), RFC 8448 (Example Handshake Traces / KATs), RFC 8449 (Record Size Limit), RFC 8701 (GREASE tolerance), RFC 8879 / RFC 9147 awareness, RFC 9266 (`tls-exporter` Channel Bindings), RFC 9325 (BCP 195: Recommendations for Secure Use of TLS).
  - **TLS 1.2 & Extensions:** RFC 5246 (TLS 1.2), RFC 5288 (AES-GCM Cipher Suites), RFC 5289 (TLS ECDHE-ECDSA/RSA-GCM), RFC 7905 (ChaCha20-Poly1305 for TLS), RFC 5746 (Renegotiation Indication), RFC 7507 (`TLS_FALLBACK_SCSV`), RFC 7627 (Extended Master Secret), RFC 5077 (Stateless Session Tickets), RFC 6066 (SNI, `status_request` OCSP Stapling), RFC 7306 (ALPN), RFC 6962 (Certificate Transparency TLS Extension 18), RFC 7633 (OCSP Must-Staple), RFC 5705 (Keying Material Exporters), RFC 8422 (ECC for TLS 1.2), RFC 7919 (FFDHE).
  - **QUIC-TLS & HTTP Integration:** RFC 9001 (Using TLS to Secure QUIC), RFC 9369 (QUIC Version 2 Initial Salts & Labels), RFC 9110 (HTTP Semantics — HTTPS/URI/SNI), RFC 9112 (HTTP/1.1 over TLS & `CONNECT` tunneling), RFC 9113 §9.2 (HTTP/2 TLS Requirements: ALPN `h2`, TLS 1.2+ PFS+AEAD only, no renegotiation, no post-handshake auth on `h2`), RFC 8737 (ACME `tls-alpn-01` `"acme-tls/1"`), NSS `SSLKEYLOGFILE` diagnostic format.
- **Verified local live reference engines & oracles.**
  - **`OpenSSL 3.0.13`** (`/usr/bin/openssl` `s_server` & `s_client`) — full bidirectional TLS 1.3 and TLS 1.2 interop (all cipher suites, HRR, ALPN, SNI, mTLS, OCSP stapling, KeyUpdate, PSK tickets, 0-RTT, SSLKEYLOGFILE).
  - **`Go 1.22.2`** (`/usr/bin/go` `crypto/tls`) — independent pure-Go TLS 1.3 & TLS 1.2 client and server for dual-engine differential interop.
  - **`curl 8.5.0`** (`/usr/bin/curl`, with `nghttp2 1.59.0`) — live HTTPS client smoke verification against Rune's TLS server.
  - **`Python 3.12.3` (`ssl`)** and **112 live Mozilla NSS root CAs** (`/etc/ssl/certs/ca-certificates.crt`).
  - **Deterministic `SimNet` (`lib/net/sim`)** — bit-for-bit reproducible network fault injection (latency, loss, fragmentation, bandwidth limits, partitions, virtual deadlines).
  - **Optional external suites** supported in `bin/rune-external tlsconf`: BoringSSL **BoGo** (`--bogo-dir`), **tlsfuzzer** (`--tlsfuzzer-dir`), and opt-in real-internet `--live-https` smoke check.

---

## Status & Milestone DAG

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/tls.md`): codebase audit, cross-library refactors (`lib/crypto`, `lib/pki`, `lib/net`), `D1`–`D14`, full SML '97 module/signature design, HTTP/1.1 + HTTP/2 + HTTP/3 readiness contract, security matrix, and 6-tier conformance plan | `lib/net` (`1a3c7781e0`), `lib/pki` (`43eccdf299`) | done 2026-12-14 |
| M1 | **Foundational cross-library refactors (`lib/crypto`, `lib/pki`, `lib/net`):** pre-expanded `Aes.gcm_key` + `CryptoAead.ctx` + `Kdf.tls13Extract` in `lib/crypto`; unify `PkiHost` IP parsing onto `lib/net/addr` (`IpAddr` + `PkiHost.fromIpAddr`), leaf `KeyUsage.digitalSignature` enforcement in `PkiVerify`, and `X509.isRsaPssPublicKey` in `lib/pki`; additive `NetConn.getReadDeadline`/`getWriteDeadline` and `NetLoop.ticket` in `lib/net`; re-verify `crypto`, `pki`, `net`, `xmldsig` suites | M0 | done 2026-12-14 |
| M2 | **`lib/tls` core types, alerts, configuration & session store (`TlsError`, `TlsTypes`, `TlsSession`, `TlsConfig`):** complete IANA alert registry + PKI-to-alert mapping, TLS 1.3 + TLS 1.2 suite/group metadata, client LRU single-use ticket cache, server AES-256-GCM rotating ticket key ring + anti-replay strike register + TLS 1.2 session ID cache, client/server config builders, SNI/ALPN dynamic selectors, DoS limits, and NSS `SSLKEYLOGFILE` formatter | M1 | done 2026-12-14 |
| M3 | **Wire codecs & record protection layer (`TlsWire`, `TlsRecord`):** strict zero-ambiguity binary parsers/encoders for all TLS 1.3 & TLS 1.2 handshake messages and 21 extensions (duplicate rejection, `pre_shared_key`-last enforcement, binder truncation offsets); pre-expanded `CryptoAead.ctx` TLS 1.3 & TLS 1.2 AEAD record sealing/opening, RFC 8446 §5.2 inner content-type & padding scan, 1-byte streaming deframer, sequence-number / AEAD limit enforcement | M2 | done 2026-12-14 |
| M4 | **Key schedules (`TlsKeySchedule`):** streaming SHA-256/SHA-384 handshake transcript (with clone + RFC 8446 §4.4.1 HRR `message_hash` compression), full TLS 1.3 Early/Handshake/Master/Resumption/Exporter/Traffic-Update key schedule, TLS 1.2 standard & Extended Master Secret PRF + RFC 5705 exporter; bit-for-bit verified against **all RFC 8448 test vectors** | M3 | done 2026-12-14 |
| M5 | **Sans-I/O TLS 1.3 handshake & post-handshake state machine (`TlsEngine` + internal `TlsHs13`):** 1-RTT client & server, `HelloRetryRequest` (both sides, max 1), middlebox compatibility (RFC 8446 App. D.4), SNI virtual hosting & ALPN negotiation, OCSP stapling & CT SCT extraction/verification via `PkiVerify`, mTLS (`CertificateRequest` + `certificate_authorities` + `CertificateVerify`), `NewSessionTicket`, `psk_dhe_ke` 1-RTT resumption, opt-in 0-RTT early data (`EndOfEarlyData` + anti-replay), `KeyUpdate` (manual + automatic before AEAD limit), post-handshake client auth (forbidden on `h2`), and `close_notify` | M4 | done 2026-12-14 |
| M6 | **Sans-I/O TLS 1.2 compatibility engine (`TlsHs12`, unified inside `TlsEngine`):** all 6 PFS+AEAD suites (`ECDHE_{ECDSA,RSA}_WITH_{AES_128_GCM_SHA256, AES_256_GCM_SHA384, CHACHA20_POLY1305_SHA256}`), RFC 8446 §4.1.3 downgrade sentinel checks, RFC 5746 `renegotiation_info` (renegotiation strictly refused), RFC 7507 `TLS_FALLBACK_SCSV`, RFC 7627 Extended Master Secret, RFC 5077 stateless tickets + `session_id` cache, `CertificateStatus` OCSP stapling, TLS 1.2 mTLS, seamless version negotiation inside `TlsEngine` | M5 | done 2026-12-14 |
| M7 | **RFC 9001 QUIC-TLS adapter (`TlsQuic`):** drives `TlsHs13` over `CRYPTO` frames across `Initial`/`EarlyData`/`Handshake`/`Application` encryption levels with `quic_transport_parameters` (`0x0039`), RFC 9001 & RFC 9369 (QUIC v2) Initial salt/key/IV/header-protection derivation over `Aes.encryptBlock` & `ChaCha20.block`; verified against RFC 9001 Appendix A and RFC 9369 test vectors | M5 | done 2026-12-14 |
| M8 | **Direct-style transport integration (`Tls`):** `NetStream` wrapping (`clientStream`, `serverStream`, `clientConn`, `serverConn`, `toStream` for `lib/http`, HTTP `CONNECT` tunnels, STARTTLS, `NetStream.Reader`/`Writer`, `BinIO`/`TextIO`), TCP convenience (`connect`, `connectHost`, `connectHost'` with Happy Eyeballs v2 + `TCP_NODELAY`, `listen`, `listenAny`, `accept`), explicit deadline save/restore across handshakes, `close_notify` & half-close semantics | M6 | done 2026-12-14 |
| M9 | **Non-blocking event-loop driver (`TlsLoop` over `NetLoop`):** full-duplex concurrent `accept`, `acceptEach`, `connect`, `connectHost`, `upgradeClient`, `upgradeServer`, `read`, `write`, `shutdownWrite`, `close`, `abort`, cancellation via `NetLoop.ticket`, per-direction `NetDeadline.t`, bounded internal buffering; proven deterministic under `SimNet` (`lib/net/sim`) | M8 | done 2026-12-14 |
| M10 | **Unit, property (`lib/test/property`), `SimNet` fault-injection, & 16 MiB fixed-heap bomb proof (`tests/lib/tls/*`, `tests/runner/tls-bomb-bound.sml`, `tls/@bomb-bound`):** wire codec round-trip properties, 1-byte fragmentation invariance, `SimNet` latency/loss/partition/deadline/seed-determinism suite, 11 adversarial DoS vectors & 64 MiB streaming proof inside 16 MiB fixed heap | M7, M9 | done 2026-12-14 |
| M11 | **Six-tier conformance & live dual-engine differential runner (`bin/rune-external tlsconf`):** RFC 8448 & RFC 9001 offline golden (`--no-oracle`), deterministic `SimNet` fault tier, **12/12** bidirectional live **`OpenSSL 3.0.13`** (`s_server`/`s_client`) + **5/5** bidirectional live **`Go 1.22.2 crypto/tls`** + live **`curl 8.5.0`** HTTPS check + **12/12** BoGo-style negative state-machine attacks (`5 passed, 0 failed, 1 optional skip`) | M9, M10 | done 2026-12-14 |
| M12 | **Examples, deterministic `-O2 --count` benchmarks, `runedoc`, CI wiring & sign-off:** 4 standalone `RuneOnly` examples (`examples/tls/*`), `tests/lib/tls/bench.sml` (`285,768,682 instructions, 115,003,992 bytes, 3,940,348 objects`), full `runedoc` pages (`docs/lib/{crypto,pki,net,tls}` + `docs/lib/README.md`), `make docs && make check-docs`, `tests/runner/{tools,components.tsv,exampleprojects,external-main}.sml`, `Makefile`, `AGENTS.md` | M10, M11 | done 2026-12-14 |

Parallelism in the DAG:

```mermaid
flowchart TD
  M0["M0: Roadmap & audit"]
  M1["M1: lib/crypto, lib/pki & lib/net refactors"]
  M2["M2: TlsError, TlsTypes, TlsSession, TlsConfig"]
  M3["M3: TlsWire & TlsRecord"]
  M4["M4: TlsKeySchedule (RFC 8448 KATs)"]
  M5["M5: TlsEngine + TLS 1.3 (RFC 8446)"]
  M6["M6: TLS 1.2 AEAD compat (RFC 5246/7627/5746)"]
  M7["M7: TlsQuic (RFC 9001 / HTTP/3 prep)"]
  M8["M8: Direct-style Tls over NetStream & Tcp"]
  M9["M9: Event-loop TlsLoop over NetLoop"]
  M10["M10: Unit, QuickCheck, SimNet & 16 MiB bomb proof"]
  M11["M11: bin/rune-external tlsconf (OpenSSL + Go + curl)"]
  M12["M12: Examples, bench, runedoc & wiring"]

  M0 --> M1 --> M2 --> M3 --> M4 --> M5
  M5 --> M6
  M5 --> M7
  M6 --> M8 --> M9
  M7 --> M10
  M9 --> M10
  M10 --> M11 --> M12
```

---

## Cross-Library Audit & Refactoring Matrix (`M1`)

Every change outside `lib/tls` is strictly motivated by concrete duplication, throughput, or specification correctness found in the existing libraries:

| Target Library | Files | Refactor / Addition | Rationale | Backwards Compatible? |
|---|---|---|---|---|
| `lib/crypto` | `aes_sig.sml`, `aes.sml` | Add opaque `type gcm_key`, `val expandGcmKey : key -> gcm_key`, `val gcmEncryptWith`, `val gcmDecryptWith` | Pre-computes AES round keys + 4-bit Shoup GHASH table once per traffic key instead of rebuilding on every 16 KiB TLS record. | 100% additive; `gcmEncrypt`/`gcmDecrypt` delegate to `gcmEncryptWith`/`gcmDecryptWith`. |
| `lib/crypto` | `crypto_aead_sig.sml`, `crypto_aead.sml` | Add opaque `type ctx`, `val prepare : alg * Word8Vector.vector -> ctx`, `val algOf : ctx -> alg`, `val sealCtx`, `val openCtx` | Gives `TlsRecord` (and future `lib/quic`) a single pre-expanded AEAD context across all 5 TLS 1.3 / TLS 1.2 AEAD algorithms. | 100% additive; `seal`/`openBox` remain unchanged. |
| `lib/crypto` | `kdf_sig.sml`, `kdf.sml` | Add `val tls13Extract : {hash : kdf_hash, salt : Word8Vector.vector, ikm : Word8Vector.vector} -> Word8Vector.vector` | Completes the TLS 1.3 HKDF trio (`tls13Extract`, `tls13ExpandLabel`, `tls13DeriveSecret`) without duplicating `kdf_hash` dispatch in `lib/tls`. | 100% additive. |
| `lib/pki` | `library.build`, `pki_host_sig.sml`, `pki_host.sml` | Add `net/addr` to `requires`; replace ~80 LOC of private `parseIpV4`/`parseIpV6` in `pki_host.sml` with `IpAddr.fromString`/`IpAddr.toBytes`; add `val fromIpAddr : IpAddr.t -> host_id` | Eliminates duplicate IPv4/IPv6 parsers now that `lib/net/addr` (Tier A, zero deps) is merged; lets `lib/tls` and `lib/http` verify IP-literal peers directly from `IpAddr.t`. | 100% compatible (`host_id` constructors unchanged). |
| `lib/pki` | `pki_key_sig.sml`, `pki_key.sml`, `pki_verify.sml`, `x509.sml` | (1) Record whether an RSA SPKI used `id-RSASSA-PSS` (`isRsaPssKey : public_key -> bool` or SPKI OID helper) so `verifyTlsScheme`/`signTlsScheme` enforce `rsa_pss_pss_*` vs `rsa_pss_rsae_*` (RFC 8446 §4.2.3). (2) In `PkiVerify.validateChain`, require `KeyUsage.digitalSignature = true` on leaf certs when `KeyUsage` is present and `requiredEku` is `ekuServerAuth` or `ekuClientAuth` (RFC 5280 §4.2.1.3 / RFC 8446 §4.4.2.2). | Closes two real RFC 8446 / WebPKI edge cases tested by BoGo and OpenSSL without breaking any existing PKI/XMLDSig test (`X509Builder` already sets `digitalSignature = true`). | 100% API-compatible (stricter only for invalid keyEncipherment-only TLS signing certs). |
| `lib/net` | `conn_sig.sml`, `conn.sml` | Export `val getReadDeadline : conn -> NetDeadline.t` and `val getWriteDeadline : conn -> NetDeadline.t` on `NET_CONN` (backing `NetConnImpl.readDeadlineOf` / `writeDeadlineOf` already exist!). | Enables `Tls.handshake'` (and future `lib/http` connection pools) to apply a handshake deadline and cleanly restore the caller's previous deadlines afterward. | 100% additive; zero behavioral change. |

Zero modifications are needed to `lib/basis`, `lib/digest`, `lib/net/addr`, `lib/net/sim`, `runtime/`, or any compiler `.plan` file!

---

## Architectural & Design Decisions (`D1`–`D14`)

| ID | Topic | Decision | Rejected Alternative |
|---|---|---|---|
| **D1** | Policy & Layering | `lib/tls` is a **`RuneOnly`** library (`Area: Protocols`), requiring `binary collections unicode idna digest calendar pretty crypto pki net/addr net` (zero cycles, zero `_prim`, zero C TLS FFI). All other SML hosts leave it out, matching `lib/net`, `lib/crypto`, and `lib/pki` (`AGENTS.md`). | FFI bindings to OpenSSL/BoringSSL (violates Rune's pure-SML self-contained runtime, breaks `SimNet` determinism, and adds external shared-library fragility across Linux/Windows/ppc64/i386). |
| **D2** | Sans-I/O Protocol Core (`docs/plans/lib/net.md` `D12`) | Put the entire TLS 1.3 + TLS 1.2 protocol state machine in **`TlsEngine`** (zero sockets, zero syscalls, explicit `CryptoRandom.source`, explicit `clock : unit -> DateTime.instant`). Thin drivers **`Tls`** (direct-style over `NetStream`/`NetConn`/`Tcp`), **`TlsLoop`** (non-blocking over `NetLoop`), and **`TlsQuic`** (RFC 9001 `CRYPTO` frames) all share that one core. | Coupling handshake logic directly to blocking sockets (makes `NetLoop` concurrent HTTPS servers, HTTP `CONNECT` tunnels, `SimNet`, QUIC-TLS, and adversarial fuzzing impossible without duplicating the protocol). |
| **D3** | Version & Cipher Suite Policy | **TLS 1.3 (RFC 8446, preferred default)** with all 5 AEAD suites (`AES_128_GCM_SHA256`, `AES_256_GCM_SHA384`, `CHACHA20_POLY1305_SHA256`, plus opt-in `AES_128_CCM_SHA256` and `AES_128_CCM_8_SHA256`) + **TLS 1.2 (RFC 5246)** with **6 modern PFS+AEAD suites only** (`ECDHE_{ECDSA,RSA}_WITH_{AES_128_GCM_SHA256, AES_256_GCM_SHA384, CHACHA20_POLY1305_SHA256}`), mandatory RFC 5746 `renegotiation_info` (renegotiation rejected), RFC 7507 `TLS_FALLBACK_SCSV`, and RFC 7627 Extended Master Secret (required by default). Strictly refuse SSLv2/v3, TLS 1.0/1.1, CBC, static RSA, RC4/3DES/NULL/EXPORT, MD5/SHA-1 signatures, and TLS compression. | Supporting TLS 1.2 CBC or static `TLS_RSA_*` suites (re-introduces Lucky13/POODLE/ROBOT/Bleichenbacher attack classes, violates RFC 9113 §9.2.2 HTTP/2 blacklist, and violates RFC 9325 BCP 195; matches `rustls`'s proven AEAD+PFS policy). |
| **D4** | `NetStream` Integration (`docs/plans/lib/net.md` `D11`) | `Tls.clientStream` / `Tls.serverStream` wrap any `NetStream.stream` (TCP, Unix socket, HTTP `CONNECT` proxy tunnel, STARTTLS, `NetStream.scripted`), and `Tls.toStream` projects any `Tls.conn` back to a `NetStream.stream` so **`lib/http` writes its HTTP/1.1 and HTTP/2 framing once** over `NetStream.stream`. | Making `lib/http` functorized over a `TRANSPORT` signature (forces the HTTP-vs-HTTPS choice at compile time instead of from a URL/redirect at run time, violating `docs/plans/lib/net.md` `D11`). |
| **D5** | TLS 1.3 Session Resumption & Opt-In 0-RTT Early Data | Full `NewSessionTicket` + `psk_dhe_ke` 1-RTT forward-secret resumption with single-use bounded LRU `client_cache` and AES-256-GCM rotating `ticket_key_ring`. Also support **opt-in 0-RTT early data** (default **OFF** on both client and server; requires explicit `enableEarlyData` / `maxEarlyDataBytes > 0`, server anti-replay strike register, and separate `writeEarlyData`/`takeEarlyData` APIs so `lib/http` can strictly gate 0-RTT to idempotent `GET`/`HEAD` requests per RFC 8470). | Disabling session resumption (hurts real HTTPS latency and fails OpenSSL/Go resumption interop) or enabling 0-RTT silently on ordinary `write` calls (catastrophic replay vulnerability for non-idempotent HTTP `POST`!). |
| **D6** | RFC 9001 QUIC-TLS Adapter (`TlsQuic`) | Expose `TlsQuic` directly over the internal TLS 1.3 handshake state machine (`TlsHs13`), carrying `quic_transport_parameters` (`0x0039`), emitting `Initial`/`EarlyData`/`Handshake`/`Application` secrets, and providing RFC 9001 / RFC 9369 (QUIC v2) packet key + header protection mask helpers over `Aes.encryptBlock` and `ChaCha20.block`. | Waiting until an HTTP/3 roadmap and rewriting or hacking the TLS 1.3 handshake to bypass 5-byte TLS records. |
| **D7** | Dynamic SNI, ALPN & Certificate Reloading | Server identity selection uses a per-handshake callback `selectIdentity : client_hello_info -> server_identity option` (with convenience `staticIdentity` and `sniMap` constructors), seeing `serverName`, `alpnProtocols`, `supportedVersions`, `cipherSuites`, `namedGroups`, and `signatureSchemes`. Supports virtual hosting, zero-downtime certificate rotation, and ACME `tls-alpn-01` (`"acme-tls/1"`). | Static single certificate per server listener (blocks virtual hosting, live Let's Encrypt/ACME cert renewal, and `tls-alpn-01` challenges in `lib/http`). |
| **D8** | Fail-Closed Verification & Alert Mapping | Client configurations require an explicit `PkiTrustStore.store` (or `TlsConfig.clientSystem ()` loading OS roots). Hostname verification (via `PkiHost` + `lib/idna` A-labels, no CN fallback by default), OCSP stapling (+ RFC 7633 Must-Staple), CT SCTs, and SPKI pinning run via `PkiVerify.verify`. Every PKI error maps to its exact RFC 8446 §6.2 TLS fatal alert sent to the peer before raising `TlsError.Error`. `insecureSkipVerify` defaults to `false`. | Defaulting to empty trust store or silently ignoring hostname/OCSP failures. |
| **D9** | Error Separation (`TlsError.Error` vs `NetError.Error`) | Direct-style `Tls` lets underlying `NetError.Error` (`TimedOut`, `Reset`, `Refused`, `Closed`) propagate intact while raising `TlsError.Error` for all TLS protocol, alert, and X.509/PKI failures (never flattening rich certificate diagnostics into `NetError.Other NONE`). Event-loop `TlsLoop` returns `Done of 'a | NetFailed of NetError.error | TlsFailed of ...` so callbacks handle network vs cryptographic failures cleanly without exceptions. | Collapsing TLS alerts into `NetError.Error` strings (loses `PkiVerify.verify_result`, alert codes, and retryability distinctions needed by `lib/http`). |
| **D10** | Dual Clocks (`NetDeadline.clock` vs `DateTime.instant`) | Every I/O deadline, handshake timeout, and ticket-age delta uses `NetDeadline.clock ()` (driver-owned monotonic clock, `lib/net` Rule `R8`), while X.509 certificate validity, OCSP freshness, CT SCTs, and ticket wall expiry call `clock : unit -> DateTime.instant` on `TlsConfig` (default `PkiConfig.nowInstant`). | Calling `Time.now ()` directly inside the protocol state machine (breaks `SimNet` determinism, breaks tests with frozen certificates, and violates `R8`). |
| **D11** | Close-Notify & Truncation Semantics | `shutdownWrite` encrypts and flushes a TLS `close_notify` alert while keeping reads open (full half-close for HTTP/1.1 & HTTP/2). On peer EOF: if peer sent `close_notify`, `read` returns `0` cleanly; if TCP closes without `close_notify`, `peerSentCloseNotify` is `false` and `requireCloseNotify = true` raises `TlsError.UnexpectedEof` (while default `false` returns `0` for `NetStream` / real-world HTTP/1.1 servers that close TCP immediately after `Content-Length`, matching Go `crypto/tls` and `curl`). | Unconditionally failing on missing `close_notify` (breaks real HTTPS servers that rely on HTTP `Content-Length` framing) or hiding truncation entirely (`peerSentCloseNotify` + `requireCloseNotify` give protocols full visibility!). |
| **D12** | Automatic AEAD Key Rotation & Bounds | `TlsRecord` counts sealed/opened records per key and automatically initiates a TLS 1.3 `KeyUpdate` before crossing AES-GCM's $2^{24.5}$-record confidentiality/integrity bound (and hard-fails before 64-bit sequence wrap). `TlsConfig.limits` caps handshake buffer (64 KiB), cert chain size (64 KiB / 10 certs), empty records (32), dummy CCS (1), tickets (8), and key updates (32). | Letting sequence numbers wrap or permitting unbounded handshake/control-plane record floods. |
| **D13** | Explicit Key Logging (`SSLKEYLOGFILE`) | Opt-in `keyLog : (string -> unit) option` callback in `TlsConfig` (default `NONE`; never implicitly reads `SSLKEYLOGFILE` env var behind the caller's back) with `TlsConfig.keyLogToFile` helper. Emits exact NSS Key Log format compatible with Wireshark and OpenSSL. | Implicitly reading `SSLKEYLOGFILE` from the environment inside library code (surprising secret leakage in setuid/server environments) or omitting key logging altogether (makes debugging real HTTPS/HTTP2 traffic painful). |
| **D14** | Deterministic Simulation & Multi-Engine Conformance | Every protocol path is tested deterministically over `SimNet` (with `CryptoRandom.drbgFromSeed`, pinned `DateTime.instant`, and virtual latency/loss/partitions/deadlines), AND differentially against two independent production engines (**`OpenSSL 3.0.13`** and **`Go 1.22.2 crypto/tls`**) plus **`curl 8.5.0`** and RFC 8448/9001 KATs. | Self-interop tests only (hides symmetric encoder/decoder bugs that break real internet peers). |

---

## Full `lib/http` (HTTP/1.1, HTTP/2 & HTTP/3) Readiness Contract

Every TLS requirement of a full **`lib/http`** client and server roadmap maps 1-to-1 to a concrete `lib/tls` API:

| `lib/http` Requirement | RFC / Spec | Exact `lib/tls` Support |
|---|---|---|
| **Unified HTTP/HTTPS framing over one stream type** | `docs/plans/lib/net.md` `D11` | `Tls.toStream : Tls.conn -> NetStream.stream` plugs directly into `NetStream.Reader`/`Writer` alongside `NetConn.toStream` |
| **HTTPS client dial with Happy Eyeballs v2 & `TCP_NODELAY`** | RFC 8305, RFC 9110 §4.2.2 | `Tls.connectHost` / `Tls.connectHost'` (and `TlsLoop.connectHost`) automatically normalize IDN SNI via `lib/idna`, suppress SNI for IPv4/IPv6 literals, apply `SockOpt.tcpNoDelay`, and verify server cert against `host` |
| **HTTP `CONNECT` forward proxy tunneling & STARTTLS** | RFC 9110 §9.3.6 | `Tls.clientStream (cfg, {host = SOME targetHost, stream = proxyStream})` and `TlsLoop.upgradeClient` layer TLS cleanly over an already-established stream or tunnel! |
| **HTTP/2 ALPN negotiation & strict cipher/security compliance** | RFC 9113 §3.3, §9.2 | `TlsConfig.withAlpn ["h2", "http/1.1"]`, server `selectAlpn` + `requireAlpn`, `#alpnProtocol (Tls.connectionInfo c)`, PFS+AEAD-only TLS 1.2/1.3 (zero HTTP/2 §9.2.2 blacklisted suites), zero renegotiation, and post-handshake client auth rejected on `"h2"` |
| **Concurrent HTTPS/1.1 & HTTP/2 servers on single-threaded Rune** | `docs/plans/lib/net.md` `D12` | `TlsLoop.acceptEach` + full-duplex `TlsLoop.read`/`write` over `NetLoop.loop` (non-blocking, bounded memory, ticket cancellation, per-direction deadlines) |
| **Virtual hosting, live cert rotation & ACME `tls-alpn-01`** | RFC 6066, RFC 8737 | Server `selectIdentity : client_hello_info -> server_identity option` inspecting SNI + ALPN (`"acme-tls/1"`) dynamically per handshake |
| **HTTP connection pooling & fast reconnects** | RFC 8446 §4.6.1, RFC 5077 | Pluggable `TlsSession.client_cache` (bounded single-use LRU) + server rotating `TlsSession.ticket_key_ring` for 1-RTT PSK resumption |
| **HTTP 0-RTT early data (`Early-Data: 1` / `425 Too Early`)** | RFC 8470, RFC 8446 §4.2.10 | Opt-in `enableEarlyData`, distinct `writeEarlyData`/`takeEarlyData`, `#earlyDataAccepted (connectionInfo c)`, server anti-replay strike register |
| **Mutual TLS (mTLS) client & server authentication** | RFC 8446 §4.3.2, §4.6.2 | Client `withClientIdentity` / dynamic `selectClientIdentity`; server 5-mode `client_auth_mode`, `certificate_authorities` extension, `#peerCertificates` & `#verifiedChain` on `connection_info`, plus opt-in HTTP/1.1 post-handshake auth |
| **System CA roots, custom CAs, OCSP stapling, CT, SPKI pinning** | RFC 6066 §8, RFC 6962, RFC 7633 | `TlsConfig.clientSystem ()`, `PkiTrustStore`, stapled OCSP (+ Must-Staple), CT SCTs, `spkiPinsSha256`, custom `verifyCertificate` hook |
| **HTTP Channel Binding (`tls-exporter`)** | RFC 9266, RFC 5705 | `Tls.exportKeyingMaterial` / `TlsLoop.exportKeyingMaterial` (`label = "EXPORTER-Channel-Binding"`, empty context, 32 bytes) |
| **HTTP/3 / QUIC-TLS (future roadmap)** | RFC 9001, RFC 9369 | `TlsQuic` reusing `TlsHs13` over `CRYPTO` frames + `quic_transport_parameters` (`0x0039`) + packet/header-protection key derivation |
| **Deterministic HTTP-over-TLS integration tests** | `docs/plans/lib/net.md` `D12` | Runs unchanged inside `SimNet` (`lib/net/sim`) with deterministic `CryptoRandom.drbgFromSeed`, pinned `DateTime.instant`, and `NetDeadline.clock` |

---

## Library Structure & SML '97 Signatures (`lib/tls`)

### `lib/tls/library.build`

```sml
requires binary collections unicode idna digest calendar pretty crypto pki net/addr net end
exports (signature TLS_ERROR, structure TlsError,
         signature TLS_TYPES, structure TlsTypes,
         signature TLS_SESSION, structure TlsSession,
         signature TLS_CONFIG, structure TlsConfig,
         signature TLS_WIRE, structure TlsWire,
         signature TLS_RECORD, structure TlsRecord,
         signature TLS_KEY_SCHEDULE, structure TlsKeySchedule,
         signature TLS_ENGINE, structure TlsEngine,
         signature TLS_QUIC, structure TlsQuic,
         signature TLS, structure Tls,
         signature TLS_LOOP, structure TlsLoop)
annotate "demand" in
  tls_error_sig.sml      tls_error.sml
  tls_types_sig.sml      tls_types.sml
  tls_session_sig.sml    tls_session.sml
  tls_config_sig.sml     tls_config.sml
  tls_wire_sig.sml       tls_wire.sml
  tls_record_sig.sml     tls_record.sml
  tls_key_schedule_sig.sml tls_key_schedule.sml
  tls_hs13.sml           (* internal: TLS 1.3 client/server handshake state machine *)
  tls_hs12.sml           (* internal: TLS 1.2 AEAD client/server handshake state machine *)
  tls_engine_sig.sml     tls_engine.sml
  tls_quic_sig.sml       tls_quic.sml
  tls_sig.sml            tls.sml
  tls_loop_sig.sml       tls_loop.sml
end
```

### Key Public Signatures (Summary)

#### 1. `TLS_ERROR` (`lib/tls/tls_error_sig.sml`)
- `datatype alert_level = Warning | Fatal`
- `datatype alert_description = CloseNotify | UnexpectedMessage | BadRecordMac | RecordOverflow | HandshakeFailure | BadCertificate | UnsupportedCertificate | CertificateRevoked | CertificateExpired | CertificateUnknown | IllegalParameter | UnknownCa | AccessDenied | DecodeError | DecryptError | ProtocolVersion | InsufficientSecurity | InternalError | InappropriateFallback | UserCanceled | NoRenegotiation | MissingExtension | UnsupportedExtension | UnrecognizedName | BadCertificateStatusResponse | UnknownPskIdentity | CertificateRequired | NoApplicationProtocol | UnknownAlert of Word8.word`
- `datatype error_kind = LocalAlert of alert_description | RemoteAlert of alert_description | CertificateError of PkiVerify.verify_result | HandshakeFailed of string | ProtocolError of string | InvalidConfig of string | LimitExceeded of string | UnexpectedEof | Closed | Unsupported of string`
- `type error = {kind : error_kind, code : string, message : string}`
- `exception Error of error`
- `val alertToByte : alert_description -> Word8.word`, `val alertFromByte : Word8.word -> alert_description`, `val alertToString : alert_description -> string`, `val pkiErrorToAlert : PkiConfig.error_kind -> alert_description`, `val kindToString : error_kind -> string`, `val toString : error -> string`, `val toPretty : error -> unit Pretty.doc`.

#### 2. `TLS_TYPES` (`lib/tls/tls_types_sig.sml`)
- `datatype version = Tls12 | Tls13`
- `datatype cipher_suite = Tls13Aes128GcmSha256 | Tls13Aes256GcmSha384 | Tls13ChaCha20Poly1305Sha256 | Tls13Aes128CcmSha256 | Tls13Aes128Ccm8Sha256 | Tls12EcdheEcdsaAes128GcmSha256 | Tls12EcdheRsaAes128GcmSha256 | Tls12EcdheEcdsaAes256GcmSha384 | Tls12EcdheRsaAes256GcmSha384 | Tls12EcdheEcdsaChaCha20Poly1305Sha256 | Tls12EcdheRsaChaCha20Poly1305Sha256`
- `datatype named_group = X25519 | Secp256r1 | Secp384r1 | Secp521r1 | X448 | Ffdhe2048 | Ffdhe3072 | Ffdhe4096`
- `type sig_scheme = PkiAlg.tls_sig_scheme`
- `type connection_info = {version : version, cipherSuite : cipher_suite, namedGroup : named_group option, alpnProtocol : string option, serverName : string option, peerCertificates : X509.certificate list, verifiedChain : X509.certificate list, ocspResponse : Word8Vector.vector option, ocspStatus : X509Ocsp.cert_status option, sctList : Word8Vector.vector option, validScts : int, resumed : bool, earlyDataAccepted : bool, extendedMasterSecret : bool, keyUpdates : int}`
- Metadata codecs & presets: `defaultTls13Suites`, `defaultTls12Suites`, `defaultSuites`, `defaultGroups`, `defaultSigSchemes`, `versionCode`, `versionFromCode`, `versionToString`, `suiteCode`, `suiteFromCode`, `suiteVersion`, `suiteHash`, `suiteAead`, `suiteToString`, `groupCode`, `groupFromCode`, `groupToString`, `connectionInfoToPretty`.

#### 3. `TLS_SESSION` (`lib/tls/tls_session_sig.sml`)
- `type client_ticket` (opaque or record carrying ticket bytes, version, cipherSuite, secret, issuedMonotonic, issuedWall, lifetimeSecs, ageAdd, maxEarlyData, alpnProtocol, serverName, peerCerts)
- `type client_cache = {get : string -> client_ticket option, put : string * client_ticket -> unit, remove : string -> unit}`
- `val inMemoryClientCache : {maxEntries : int} -> client_cache` (bounded LRU; TLS 1.3 tickets consumed single-use on `get`)
- `type ticket_key_ring` — `val newTicketKeyRing : CryptoRandom.source -> ticket_key_ring`, `val fromTicketKeys : {current : Word8Vector.vector, previous : Word8Vector.vector list} -> ticket_key_ring`, `val rotateTicketKey : CryptoRandom.source * ticket_key_ring -> ticket_key_ring`
- `type anti_replay` — `val newAntiReplay : {windowSecs : int, maxEntries : int} -> anti_replay` (for opt-in 0-RTT early data)
- `type server_session_cache` — `val inMemoryServerSessionCache : {maxEntries : int, ttlSecs : int} -> server_session_cache` (for TLS 1.2 `session_id` resumption).

#### 4. `TLS_CONFIG` (`lib/tls/tls_config_sig.sml`)
- `type limits = {maxHandshakeBytes : int, maxCertChainBytes : int, maxCertChainLen : int, maxFragmentLen : int, maxEmptyRecords : int, maxSessionTickets : int, maxKeyUpdates : int, maxEarlyDataBytes : int, pkiLimits : PkiConfig.limits}`
- `val defaultLimits : limits`
- `type verify_context = {chain : X509.certificate list, serverName : string option, verifyTime : DateTime.instant, ocspResponse : Word8Vector.vector option, sctList : Word8Vector.vector option, trustStore : PkiTrustStore.store}`
- `type client_cert_request = {certificateAuthorities : PkiName.name list, signatureSchemes : TlsTypes.sig_scheme list}`
- `type server_identity = {identity : Pki.tls_identity, ocspStaple : Word8Vector.vector option, sctList : Word8Vector.vector option}`
- `type client_hello_info = {serverName : string option, alpnProtocols : string list, supportedVersions : TlsTypes.version list, cipherSuites : Word16.word list, namedGroups : Word16.word list, signatureSchemes : Word16.word list}`
- `datatype client_auth_mode = NoClientAuth | RequestClientCert | RequireAnyClientCert | VerifyClientCertIfGiven | RequireAndVerifyClientCert`
- `type client_config` & `type server_config` (with safe constructors `client {trustStore}`, `clientSystem ()`, `server {identity}`, `serverDynamic {selectIdentity}`, `staticIdentity`, `sniMap`, fluent `with*` setters, `validateClient`, `validateServer`, and `keyLogToFile : string -> (string -> unit)`).

#### 5. `TLS_ENGINE` (`lib/tls/tls_engine_sig.sml`)
- `type engine` (pure sans-I/O protocol state machine — drives TLS 1.3 & TLS 1.2, client & server)
- `val newClient : TlsConfig.client_config * {host : string option} -> engine`
- `val newServer : TlsConfig.server_config -> engine`
- `val feedWire : engine * Word8VectorSlice.slice -> unit`
- `val takeWire : engine -> Word8Vector.vector`
- `val hasWireOut : engine -> bool`
- `val wantWireRead : engine -> bool`
- `val writeApp : engine * Word8VectorSlice.slice -> int`
- `val writeEarlyData : engine * Word8VectorSlice.slice -> int`
- `val takeApp : engine * int -> Word8Vector.vector`
- `val takeEarlyData : engine * int -> Word8Vector.vector`
- `val isHandshaking : engine -> bool`, `val isEstablished : engine -> bool`, `val isClosed : engine -> bool`, `val peerSentCloseNotify : engine -> bool`
- `val connectionInfo : engine -> TlsTypes.connection_info option`
- `val sendCloseNotify : engine -> unit`
- `val requestKeyUpdate : engine * {requestPeerUpdate : bool} -> unit`
- `val requestPostHandshakeAuth : engine -> unit`
- `val exportKeyingMaterial : engine * {label : string, context : Word8Vector.vector option, length : int} -> Word8Vector.vector`.

#### 6. `TLS_QUIC` (`lib/tls/tls_quic_sig.sml`)
- `datatype enc_level = Initial | EarlyData | Handshake | Application`
- `datatype quic_event = CryptoData of enc_level * Word8Vector.vector | WriteSecret of enc_level * Word8Vector.vector | ReadSecret of enc_level * Word8Vector.vector | HandshakeComplete | Alert of TlsError.alert_description`
- `type quic_engine`
- `val newClient : TlsConfig.client_config * {host : string option, transportParams : Word8Vector.vector} -> quic_engine`
- `val newServer : TlsConfig.server_config * {transportParams : Word8Vector.vector} -> quic_engine`
- `val feedCrypto : quic_engine * enc_level * Word8VectorSlice.slice -> unit`
- `val pollEvents : quic_engine -> quic_event list`
- `val peerTransportParams : quic_engine -> Word8Vector.vector option`
- `val connectionInfo : quic_engine -> TlsTypes.connection_info option`
- `val deriveInitialSecrets : {version : Word32.word, dcid : Word8Vector.vector} -> {clientInitialSecret : Word8Vector.vector, serverInitialSecret : Word8Vector.vector}`
- `val derivePacketKeys : {version : Word32.word, suite : TlsTypes.cipher_suite, secret : Word8Vector.vector} -> {key : Word8Vector.vector, iv : Word8Vector.vector, hp : Word8Vector.vector}`
- `val headerProtectMask : {suite : TlsTypes.cipher_suite, hpKey : Word8Vector.vector, sample16 : Word8Vector.vector} -> Word8Vector.vector`.

#### 7. `TLS` (`lib/tls/tls_sig.sml`) & `TLS_LOOP` (`lib/tls/tls_loop_sig.sml`)
- **`TLS` (direct-style):**
  - `type conn`, `type listener`
  - `clientStream`, `serverStream`, `clientConn`, `serverConn`, `toStream : conn -> NetStream.stream`
  - `connect`, `connectHost`, `connectHost'`, `listen`, `listen'`, `listenAny`, `wrapListener`, `accept`, `accept'`, `listenerAddresses`, `closeListener`
  - `handshake`, `handshake'`, `read`, `readVec`, `readExactly`, `write`, `writeAll`, `writeString`, `shutdownWrite`, `close`, `isClosed`, `peerSentCloseNotify`, `setReadDeadline`, `setWriteDeadline`, `setDeadline`, `localAddr`, `peerAddr`, `connectionInfo`, `keyUpdate`, `exportKeyingMaterial`.
- **`TLS_LOOP` (non-blocking concurrent event loop over `NetLoop`):**
  - `type conn`, `datatype 'a outcome = Done of 'a | NetFailed of NetError.error | TlsFailed of TlsError.error`
  - `accept`, `acceptEach`, `connect`, `connectHost`, `upgradeClient`, `upgradeServer`
  - `read`, `write`, `shutdownWrite`, `close`, `abort`, `setReadDeadline`, `setWriteDeadline`, `setDeadline`, `localAddr`, `peerAddr`, `connectionInfo`, `keyUpdate`, `exportKeyingMaterial`.

---

## Security & Adversarial Hardening Matrix (`M10`, `tls/@bomb-bound`)

All defenses below are enforced by construction in `TlsWire`/`TlsRecord`/`TlsEngine` and proven inside a **16 MiB fixed-heap** executable (`tests/runner/tls-bomb-bound.sml`, `tls/@bomb-bound`):

| # | Attack / Vulnerability Class | Mitigation in `lib/tls` |
|---|---|---|
| 1 | **Downgrade Attack (TLS 1.3 → 1.2)** | RFC 8446 §4.1.3 `DOWNGRD\x01`/`DOWNGRD\x00` sentinel written by server and strictly rejected (`illegal_parameter`) by client; RFC 7507 `TLS_FALLBACK_SCSV` enforced (`inappropriate_fallback`). |
| 2 | **Renegotiation / Triple Handshake (CVE-2009-3555)** | Mandatory RFC 5746 `renegotiation_info`; TLS 1.2 renegotiation strictly rejected (`no_renegotiation`); RFC 7627 Extended Master Secret required by default. |
| 3 | **Lucky13 / POODLE / BEAST / ROBOT / CRIME** | AEAD-only + ECDHE/FFDHE PFS cipher suites (zero CBC, zero static RSA), compression methods strictly `[0x00]`. |
| 4 | **Plaintext Injection Across Key Change (RFC 8446 §5.1)** | Reject non-empty buffered handshake bytes whenever encryption keys change (`unexpected_message`). |
| 5 | **Invalid `SignatureScheme` / Curve Substitution** | Reject `rsa_pkcs1_*` in TLS 1.3 `CertificateVerify`; bind ECDSA curve to hash in TLS 1.3; bind `rsa_pss_rsae_*` vs `rsa_pss_pss_*` to SPKI OID; require leaf `KeyUsage.digitalSignature`. |
| 6 | **Timing Side-Channels on `Finished` / PSK Binder** | Constant-time `ConstantTime.equalBytes` on all `verify_data`, PSK binders, and AEAD tags. |
| 7 | **Small-Subgroup / Invalid-Curve Key Shares** | `Ec.x25519`/`Ec.x448` reject all-zero shared secrets; `Ec.ecdh` validates point-on-curve; `Ec.ffdheAgree` validates `2 <= Y <= p - 2` (`illegal_parameter`). |
| 8 | **0-RTT Replay Attacks** | 0-RTT disabled by default; explicit opt-in API; server sliding-window anti-replay strike register (`TlsSession.anti_replay`). |
| 9 | **Oversized Record / Fragmentation Bomb** | Reject TLS 1.3 ciphertext `> 16640`, TLS 1.2 AEAD ciphertext `> 17408`, plaintext `> maxFragmentLen` (`record_overflow`) BEFORE allocation. |
| 10 | **Huge Handshake / Cert Chain Memory Bomb** | Enforce `maxHandshakeBytes` (64 KiB), `maxCertChainBytes` (64 KiB), `maxCertChainLen` (10), and `PkiConfig.limits` (`maxRsaBits = 8192`) during incremental parsing. |
| 11 | **Control-Plane Record Flood (Empty / CCS / Ticket / KeyUpdate / HRR)** | Cap consecutive empty records (32), dummy CCS (1 before established, 0 after), `NewSessionTicket` (8), `KeyUpdate` (32), and `HelloRetryRequest` (1). |
| 12 | **$O(1)$ Streaming Memory Proof** | 64 MiB continuous encrypted TLS 1.3 stream round-trip inside 16 MiB fixed heap (`--heap-size 16777216`). |

---

## Six-Tier Conformance & Verification Plan (`M10`–`M11`)

1. **Unit & Property Tests (`tests/lib/tls/`):**
   - `wire_record.sml`: strict binary round-trips, malformed/truncated/duplicate-extension rejection, `pre_shared_key`-last check, TLS 1.3 & TLS 1.2 AEAD record sealing/opening, padding scan, sequence limit & auto-KeyUpdate triggers.
   - `key_schedule.sml`: byte-exact **RFC 8448** (all 5 example traces) and **RFC 9001 Appendix A / RFC 9369** QUIC-TLS KATs.
   - `handshake_tls13.sml`: 1-RTT all 5 suites, all NamedGroups, HRR, middlebox compat, SNI virtual hosts, ALPN, OCSP stapling + Must-Staple, CT SCTs, SPKI pins, mTLS (all 5 modes), `NewSessionTicket` + `psk_dhe_ke` resumption, opt-in 0-RTT + anti-replay, `KeyUpdate`, post-handshake auth (allowed on HTTP/1.1, rejected on `h2`), `exportKeyingMaterial`, `SSLKEYLOGFILE`.
   - `handshake_tls12.sml`: all 6 ECDHE-AEAD suites, EMS, `renegotiation_info` & renegotiation rejection, `TLS_FALLBACK_SCSV`, downgrade sentinel detection, RFC 5077 tickets & `session_id` cache, `CertificateStatus` OCSP stapling, TLS 1.2 mTLS.
   - `transport_simnet.sml`: `Tls` over `NetStream`/`Tcp`/`NetStream.scripted` + `TlsLoop` concurrent multi-client server over `SimNet` (1-byte fragmentation, loss, latency, bandwidth cap, partition/heal, virtual-clock `TimedOut`, and bit-for-bit `SimNet.trace` determinism!).
   - `props.sml`: `lib/test/property` QuickCheck invariants (wire codec round-trips, arbitrary chunk-boundary split invariance on full handshakes and streaming records, record padding/fragmentation invariance, `TlsQuic` secret symmetry).
   - `bench.sml`: deterministic `-O2 --count` benchmark (full X25519+Ed25519 TLS 1.3 handshake, P-256+ECDSA handshake, 1 MiB AES-128-GCM and ChaCha20-Poly1305 record streaming with pre-expanded `CryptoAead.ctx`).
2. **16 MiB Fixed-Heap Bomb & Streaming Proof (`tests/runner/tls-bomb-bound.sml`, `tls/@bomb-bound`):** All 12 DoS vectors + 64 MiB streaming proof inside `--heap-size 16777216`.
3. **Six-Tier Conformance Runner (`tests/runner/tlsconf.sml`, `bin/rune-external tlsconf`):**
   - `--no-oracle`: Tier 1 (RFC 8448 + RFC 9001 KATs + self-interop matrix) + Tier 2 (`SimNet` fault & determinism suite).
   - `--require-oracles`:
     - Tier 3: live bidirectional **`OpenSSL 3.0.13`** (`s_server` & `s_client`) across TLS 1.3 & TLS 1.2, all cipher suites, HRR, SNI, ALPN, mTLS, OCSP stapling, KeyUpdate, PSK ticket resumption, 0-RTT, and `SSLKEYLOGFILE` verification.
     - Tier 4: live bidirectional **`Go 1.22.2 crypto/tls`** client & server interop + live **`curl 8.5.0`** HTTPS check against Rune's `TlsLoop` server + 30+ BoGo-style negative state-machine wire attacks.
   - Optional Tier 5/6 flags: `--bogo-dir DIR`, `--tlsfuzzer-dir DIR`, and opt-in `--live-https` real-internet smoke test.

---

## Examples, Documentation & Repo Wiring (`M12`)

- **4 standalone `RuneOnly` examples under `examples/tls/`** (registered in `tests/runner/exampleprojects.sml`, using `OS.FileSys.tmpName ()` / ephemeral port `0` — zero hardcoded paths or fixed ports):
  1. `examples/tls/https_client_server`: minimal HTTP/1.1 over TLS 1.3 using `Tls.toStream` + `NetStream.Reader` (demonstrating the exact `lib/http` seam!).
  2. `examples/tls/concurrent_mtls_sni_server`: non-blocking `TlsLoop` server with SNI virtual hosting, ALPN (`h2`/`http/1.1`), mTLS client auth, OCSP stapling, and session ticket rotation.
  3. `examples/tls/simnet_fault_handshake`: deterministic TLS 1.3 client/server over `SimNet` with loss, latency, partition/heal, and trace verification.
  4. `examples/tls/quic_tls_handshake`: RFC 9001 `TlsQuic` handshake over `CRYPTO` frames deriving `Initial`/`Handshake`/`Application` packet & header-protection keys.
- **Documentation & Build Wiring:**
  - `lib/tls/README.md` + full `runedoc` pages under `docs/lib/tls/` (plus updated `docs/lib/{crypto,pki,net}/` and `docs/lib/README.md`), verified by `make docs && make check-docs`.
  - Register `tls` in `Makefile` (`REPL_LIBS` / `DOCS_TLS`), `AGENTS.md` (`RuneOnly` list), `tests/runner/tools.sml` (`replLibs`, `exampleLibraries`, `lib-tls-bomb-bound`, `tls/@bomb-bound`), `tests/runner/components.tsv` (`lib/tls/*`, `tests/lib/tls/*`, `examples/tls/*`, `tests/runner/tls*`), `tests/runner/exampleprojects.sml`, and `tests/runner/external-main.sml` (`tlsconf`).
  - Run `bin/rune-test run 'lib/crypto/*' 'lib/pki/*' 'lib/net/*' 'lib/tls/*' 'lib/examples/tls/*' 'examples/inventory' 'runner/components' 'runner/levels' 'runner/shards' 'runner/check-requirements'` and `make docs && make check-docs`.

---

## Open Decisions for Owner Confirmation

Before promoting `/home/ruud/.opencode/plan/tls.md` to `docs/plans/lib/tls.md` and implementing `M1`–`M12`, please confirm three scope decisions:

1. **TLS 1.2 cipher suite policy (`D3`):** Keep TLS 1.2 **PFS + AEAD only** (the 6 `ECDHE_{ECDSA,RSA}_WITH_{AES_128_GCM_SHA256, AES_256_GCM_SHA384, CHACHA20_POLY1305_SHA256}` suites — matching `rustls`, RFC 9113 HTTP/2, and RFC 9325 BCP 195, with zero CBC/Lucky13/POODLE or static-RSA/ROBOT surface), or also include opt-in TLS 1.2 `ECDHE-*-AES-CBC-SHA256` (with Encrypt-then-MAC / constant-time unpad)? *(Recommended: PFS + AEAD only.)*
2. **0-RTT Early Data & RFC 9001 `TlsQuic` (`D5` & `D6`):** Include both opt-in TLS 1.3 0-RTT early data (disabled by default, with server anti-replay strike register) and the RFC 9001 `TlsQuic` adapter (reusing `TlsHs13` for future HTTP/3/QUIC), or defer either? *(Recommended: include both.)*
3. **Cross-library refactors (`M1`):** Confirm proceeding with all three surgical, backwards-compatible `M1` refactors:
   - `lib/crypto`: pre-expanded `Aes.gcm_key` + `CryptoAead.ctx` + `Kdf.tls13Extract`;
   - `lib/pki`: unify `PkiHost` IPv4/IPv6 parsing onto `lib/net/addr` (`IpAddr` + `PkiHost.fromIpAddr`), enforce leaf `KeyUsage.digitalSignature` for TLS certs, and enforce `id-RSASSA-PSS` vs `rsaEncryption` SPKI binding;
   - `lib/net`: expose additive `NetConn.getReadDeadline` / `NetConn.getWriteDeadline`.
