# Roadmap: Cryptographic Primitives (`lib/crypto`), Digest/Entropy Extensions, and Public Key Infrastructure (`lib/pki`) for Rune

**Status:** **Complete (`M0`–`M14`, 2026-12-14).** Owner confirmed removing `ArchiveAes` completely, exposing `Runtime.randomBytes`, and including `PkiCt`, `PkiPkcs12`, `PkiCms`, and `PkiTsa`. All three layers (`lib/basis` `Runtime.randomBytes` + 6-host portable `lib/digest` extensions, new 9-module `lib/crypto`, and new 19-module `lib/pki`), all cross-library deduplication refactors (`ArchiveAes` removed; `lib/zip`, `lib/7z`, `lib/opc`, `lib/odf`, and `lib/xmldsig` migrated onto `lib/crypto` + `lib/pki`), 16 MiB fixed-heap bomb proof (`pki/@bomb-bound`), live `bin/rune-external pkiconf` (`112/112` live Mozilla NSS roots parsed & self-signatures verified with 100% OpenSSL `subject_hash` + SHA-256 parity; 100% differential parity across Rune, `OpenSSL 3.0.13`, and `Go 1.22.2 crypto/x509`), 6 standalone `RuneOnly` examples (`examples/{crypto,pki}/*`), deterministic `-O2 --count` benchmarks, and full `runedoc` pages are implemented and verified.

Rune already provides most of the non-cryptographic infrastructure a production PKI and TLS stack needs: strict non-malleable ITU-T X.690 DER/BER/CER and RFC 7468 PEM with lossless byte-span slicing (`Asn1Doc.rawSlice`) in `lib/asn1`, Unicode 18.0.0 UTS #46 / IDNA2008 domain normalization in `lib/idna`, RFC 3986/3987 URI/IRI parsing in `lib/uri`, exact nanosecond UTC instants in `lib/calendar`, streaming digests/HMAC/PBKDF2 in `lib/digest`, GMP-backed arbitrary-precision `IntInf.int`, cross-platform OS entropy (`sys_random`: `/dev/urandom` on POSIX, `RtlGenRandom` on Windows) already wired into `runtime/prims.c`, and POSIX/Win32 TCP sockets in `lib/basis`.

However, an audit of all 74 libraries under `lib/` shows that cryptographic primitives have grown organically inside unrelated format libraries, leaving both duplication and critical gaps for `lib/tls` and `lib/http`:

1. **`lib/crypto` does not exist yet.** Instead, cryptographic code is scattered across five format libraries:
   - `lib/archive/archive_aes.sml` houses FIPS 197 AES-128/192/256 (ECB, CBC, PKCS#7, W3C-pad, LE-CTR, GCM) — forcing `lib/opc` and `lib/odf` (and any future `lib/pki`/`lib/tls`) to depend on an *archive* library just to encrypt bytes!
   - `lib/odf/odf_crypto.sml` privately implements **BLAKE2b** (~110 LOC), **RFC 9106 Argon2id** (~275 LOC), and **Blowfish-CFB-64** (~155 LOC).
   - `lib/xmldsig/xmldsig.sml` privately implements **RSA PKCS#1 v1.5**, **ECDSA P-256/P-384** with RFC 6979, minimal **X.509 DER parsing/generation**, and minimal **PKCS#8 parsing** (~420 LOC).
   - `lib/zip/zip_crypto.sml`, `lib/7z/seven_zip_crypto.sml`, `lib/opc/opc_crypto.sml`, and `lib/odf/odf_crypto.sml` all fall back to non-cryptographic `Random.fromSeed` (SplitMix64/Xoshiro256++) for salts and IVs when `rngSeed = NONE`, because `lib/basis/runtime_sig.sml` does not yet publicly expose the already-implemented `RuneRuntime.randomBytes`!
2. **`lib/digest` lacks algorithms required by TLS 1.3, Ed448, and modern X.509:** `Sha224`, `Sha3` (`SHA3-224/256/384/512`), `Shake128`/`Shake256` (FIPS 202 XOF), `Blake2b`/`Blake2s` (RFC 7693), `HkdfFn`/`HkdfSha256/384/512` (RFC 5869), and constant-time byte/word selection helpers in `ConstantTime`.
3. **Missing primitives required by `lib/pki`, `lib/tls`, and `lib/http`:** ChaCha20-Poly1305 (RFC 8439), AES-CCM / AES-CCM_8 (RFC 3610), AES-KW/KWP (RFC 3394/5649), big-endian AES-CTR, constant-time PKCS#7 unpadding, scrypt (RFC 7914), PKCS#12 KDF (RFC 7292), TLS 1.2 PRF & TLS 1.3 `HKDF-Expand-Label`, quarantined legacy ciphers (3DES, DES, RC2, RC4) for legacy `.p12`/`.pfx` interoperability, RSA key generation + **RSA-PSS** + **RSA-OAEP** + CRT blinding, Jacobian-projective NIST P-256/P-384/**P-521** ECDH/ECDSA with compressed points, **X25519 / X448** (RFC 7748), **Ed25519 / Ed448** (RFC 8032), **FFDHE** (RFC 7919), and a complete **X.509 / PKIX / WebPKI / CRL / OCSP / CT / CSR / PKCS#8 / PKCS#12 / CMS / RFC 3161 TSA / Trust Store** library.

This roadmap delivers a clean, zero-cycle three-layer stack — **`lib/digest` (+ `Runtime.randomBytes`) → `lib/crypto` → `lib/pki`** — retires ~1,000+ LOC of duplicated private cryptography across `lib/archive`, `lib/odf`, `lib/xmldsig`, `lib/zip`, `lib/7z`, and `lib/opc`, and proves conformance against **OpenSSL 3.0.13**, **Go 1.22.2 `crypto/x509`**, the live **Mozilla NSS CA bundle**, **Project Wycheproof**, **C2SP `x509-limbo`**, and **NIST PKITS**.

What this roadmap rests on:

- **The Rune codebase.** Direct inspection of `lib/basis/{runtime_sig.sml,runtime.sml,seal_runtime.sml}`, `runtime/{prims.c,sys/sys_posix.c,sys/sys_win.c,sys/sys_none.c}`, `lib/digest/{library.build,digest_sig.sml,constant_time_sig.sml,hmac_fn.sml,pbkdf2_fn.sml}`, `lib/archive/{archive_aes_sig.sml,archive_aes.sml}`, `lib/asn1/{library.build,asn1_sig.sml,asn1_oid_sig.sml,asn1_time_sig.sml,asn1_doc_sig.sml,asn1_pem.sml}`, `lib/idna/idna_sig.sml`, `lib/uri/uri_sig.sml`, `lib/calendar/date_time_sig.sml`, `lib/xmldsig/{xmldsig_sig.sml,xmldsig.sml}`, `lib/odf/odf_crypto.sml`, `lib/opc/{opc_crypto.sml,opc_dsig.sml}`, `lib/zip/zip_crypto.sml`, `lib/7z/seven_zip_crypto.sml`, and `docs/lib/README.md`.
- **The specifications.**
  - **Symmetric, Hashing & KDF:** FIPS 180-4 (SHA-224/256/384/512), FIPS 197 (AES), FIPS 202 (SHA-3 & SHAKE128/256), NIST SP 800-38A (CBC/CTR), SP 800-38C / RFC 3610 (CCM/CCM_8), SP 800-38D (GCM), RFC 3394 & RFC 5649 (AES-KW/KWP), RFC 8439 (ChaCha20-Poly1305), RFC 7693 (BLAKE2b/s), RFC 5869 (HKDF), RFC 8018 (PKCS#5 / PBKDF2 / PBES2), RFC 9106 (Argon2id), RFC 7914 (scrypt), NIST SP 800-90A (HMAC_DRBG).
  - **Asymmetric:** RFC 8017 (PKCS#1 v2.2: RSA-PKCS1v15, RSA-PSS, RSA-OAEP), FIPS 186-5 & SEC 1 v2 (NIST P-256/P-384/P-521, secp256k1), RFC 6979 (Deterministic ECDSA), NIST SP 800-56A (ECDH), RFC 7748 (X25519, X448), RFC 8032 (Ed25519, Ed448), RFC 7919 (FFDHE).
  - **PKI / X.509 / PKIX / WebPKI:** RFC 5280 (Internet X.509 PKI Certificate and CRL Profile), RFC 6818 (Update to RFC 5280), RFC 9525 & RFC 6125 (Service Identity / Hostname Verification), CA/Browser Forum Baseline Requirements v2.0+, RFC 4514 & RFC 4518 (DN String Representation & Matching), RFC 5958 (PKCS#8 Asymmetric Key Packages), RFC 5915 (SEC 1 EC Private Key), RFC 8410 (Curve25519/448 in PKIX), RFC 2986 (PKCS#10 CSR), RFC 6960 & RFC 5019 (OCSP & Lightweight OCSP), RFC 7633 (TLS Feature / OCSP Must-Staple), RFC 6962 (Certificate Transparency SCTs), RFC 7292 (PKCS#12), RFC 5652 (CMS / PKCS#7), RFC 3161 (Time-Stamp Protocol), RFC 7468 (PEM), RFC 8446 (TLS 1.3 crypto/PKI interface), RFC 5246 (TLS 1.2 crypto/PKI interface), RFC 9001 (QUIC-TLS header protection & AEAD interface).
- **Verified local reference implementations & oracles.**
  - **`OpenSSL 3.0.13`** (`/usr/bin/openssl`) — full X.509v3, CRL, OCSP, PKCS#7/CMS, PKCS#8, PKCS#10, PKCS#12, RSA-PSS/OAEP, ECDSA, Ed25519/Ed448, X25519/X448, AES-GCM/CCM/KW, ChaCha20-Poly1305, `openssl verify`, `openssl ocsp`, `openssl cms`, `openssl pkcs12`.
  - **`Go 1.22.2`** (`/usr/bin/go`) — independent production WebPKI verifier (`crypto/x509`) and modern crypto engine (`crypto/ed25519`, `crypto/ecdh`, `crypto/ecdsa`, `crypto/rsa`).
  - **`Python 3.12.3` + `cryptography 41.0.7`** — independent fixture builder and cross-check harness.
  - **112 real-world Mozilla NSS root CAs** on disk at `/etc/ssl/certs/ca-certificates.crt` (`/usr/share/ca-certificates/mozilla/`).
  - **Authoritative external test suites** supported directly in `bin/rune-external pkiconf`: **Project Wycheproof** (JSON), **C2SP `x509-limbo`** (JSON), and **NIST PKITS** (DER/CRL).

---

## Status & Milestone DAG

| Milestone | What | Depends on | State |
|---|---|---|---|
| M0 | This roadmap (`docs/plans/lib/pki.md`): complete spec audit, `D1`–`D14`, cross-library refactoring matrix, pure SML '97 signatures for `lib/digest`, `lib/crypto`, and `lib/pki`, TLS/HTTP readiness contract, and 6-tier conformance plan | `lib/odf` (`3218336ff2`) | done 2026-12-14 |
| M1 | **Foundational Basis & Tier-A `lib/digest` extensions (6-host portable):** expose `Runtime.randomBytes` in `lib/basis/runtime_sig.sml` (+ `tests/basis/runtime*` + `docs/language.md`); extend `ConstantTime` (`selectByte`/`Word32`/`Word64`, `isZero*`); add `Sha224`, `Sha3` (`Sha3_224/256/384/512`), `Shake128`/`Shake256` (`XOF`), `Blake2b`/`Blake2s`, `HkdfFn` + `HkdfSha256/384/512`, `HmacSha224`/`HmacSha3_*`, `Pbkdf2Sha384`; `make plans` + 6-host `make test-lib-hosts` (`15/15 PASS`) | M0 | done 2026-12-14 |
| M2 | **`lib/crypto` symmetric, AEAD, KDF, CSPRNG & legacy ciphers:** `CryptoRandom` (fail-closed OS CSPRNG + NIST `HMAC_DRBG` + `wipeArray`), `Aes` (word-table FIPS 197 AES-128/192/256, ECB, CBC + constant-time PKCS#7/W3C unpad, CTR-BE/LE, Shoup-table GCM, CCM/CCM_8, AES-KW/KWP), `ChaCha20` (ChaCha20/XChaCha20/Poly1305 AEAD + raw block), `CryptoAead` (5 TLS 1.3 suites), `Kdf` (Argon2id/i/d, scrypt, PKCS#12 KDF, TLS 1.2 PRF, TLS 1.3 `HKDF-Expand-Label`), `LegacyCipher` (quarantined DES, 3DES, RC2, RC4, Blowfish) | M1 | done 2026-12-14 |
| M3 | **`lib/crypto` asymmetric primitives:** `BigIntCrypto` (GMP `IntInf` modular ops, OS2IP/I2OSP, Miller-Rabin + Baillie-PSW prime gen), `Rsa` (2048/3072/4096 keygen, CRT + blinding, PKCS#1 v1.5 strict DigestInfo, PSS/MGF1, OAEP, constant-time RSAES-PKCS1v15), `Ec` (Jacobian P-256/P-384/P-521/secp256k1 compressed+uncompressed, RFC 6979 ECDSA, ECDH, X25519/X448 Montgomery ladder, Ed25519/Ed448 Pure/ctx/ph strict canonical verify, RFC 7919 FFDHE 2048/3072/4096) | M2 | done 2026-12-14 |
| M4 | **Cross-library crypto deduplication refactors:** remove `ArchiveAes` (`lib/archive/archive_aes{,_sig}.sml` and `tests/lib/archive/aes.sml`) completely; migrate `lib/zip`, `lib/7z`, `lib/opc`, and `lib/odf` directly onto `lib/crypto` (`Aes`, `Kdf`, `LegacyCipher`, `CryptoRandom`) and `lib/digest` `Blake2b`; re-verify all archive/OPC/OOXML/ODF suites | M2 | done 2026-12-14 |
| M5 | **`lib/pki` ASN.1/PKIX core (`PkiConfig`, `PkiOid`, `PkiName`, `PkiAlg`):** `StrictDer` vs `WebPkiCompat` parse policies, DoS limits, comprehensive PKIX/PKCS/CMS/TLS OID registry over `Asn1Oid`, RFC 4514/4518 `Name`/RDN parser/formatter/normalizer + OpenSSL subject hash, all 9 `GeneralName` variants with `lib/idna` & `lib/uri`, and `AlgorithmIdentifier` ↔ TLS 1.3 `SignatureScheme` codecs | M3 | done 2026-12-14 |
| M6 | **`lib/pki` keys & CSRs (`PkiKey`, `X509Csr`):** RFC 5280 SPKI, RFC 5958 PKCS#8 v1/v2, PKCS#1, SEC 1 `ECPrivateKey`, RFC 8410 Ed/X keys, PBES2 (PBKDF2/scrypt + AES-CBC/GCM/3DES) & legacy OpenSSL PEM decryption/encryption, JWK-ready parameter export, unified `sign`/`verify`, and RFC 2986 PKCS#10 CSR parse/verify/create | M5 | done 2026-12-14 |
| M7 | **`lib/pki` X.509 v1/v2/v3 certificates & extensions (`X509Ext`, `X509`):** full RFC 5280 + CA/B Forum + RFC 6962 + RFC 7633 extension codecs, lossless DER/PEM parsing via `Asn1Doc.rawSlice` preserving verbatim `tbsDer`/`rawSpkiDer`/`rawSubjectDer`/`rawIssuerDer`, outer-vs-TBS `signatureAlgorithm` check, duplicate-extension rejection, SPKI/cert fingerprints, signature verification, `Pretty.doc` inspector | M6 | done 2026-12-14 |
| M8 | **`lib/pki` hostname matching, trust stores & path validation (`PkiHost`, `PkiTrustStore`, `PkiVerify`):** RFC 9525 / RFC 6125 strict wildcard & `lib/idna` A-label hostname matching, IPv4/IPv6 & CIDR `NameConstraints`, indexed `PkiTrustStore` (system CA bundle auto-discovery + OpenSSL hashed dir + SPKI pin sets), bounded multi-path DAG chain builder, dual **RFC 5280 §6 PKIX** (full policy tree) & **CA/B Forum WebPKI** verifier with explicit `verifyTime` | M7 | done 2026-12-14 |
| M9 | **`lib/pki` revocation, Certificate Transparency & certificate/CA issuance (`X509Crl`, `X509Ocsp`, `PkiCt`, `X509Builder`):** X.509 v2 CRL + delta CRL + IDP, RFC 6960 OCSP request/response/stapling verifier with transport-agnostic callbacks, RFC 6962 SCT list parser & verifier, and declarative `X509Builder` (Root/Intermediate CA, TLS Server, mTLS Client, CSR signer, CRL & OCSP issuer) | M8 | done 2026-12-14 |
| M10 | **`lib/pki` keystores, CMS/PKCS#7, RFC 3161 timestamps & facade (`PkiPkcs12`, `PkiCms`, `PkiTsa`, `Pki`):** RFC 7292 `.p12`/`.pfx` modern & legacy read/write, RFC 5652 `SignedData` / `.p7b` / `EnvelopedData`, RFC 3161 `TimeStampReq`/`TSTInfo`, and unified `Pki` facade with `verifyTlsServer` / `verifyTlsClient` entry points for `lib/tls` | M9 | done 2026-12-14 |
| M11 | **Deduplicate `lib/xmldsig` onto `lib/crypto` + `lib/pki`:** retire ~440 LOC of private RSA/ECDSA/X.509/PKCS#8 in `lib/xmldsig/xmldsig.sml`; re-verify `lib/xmldsig/*`, `lib/opc/*`, `lib/odf/*` (`100% PASS`) | M7, M10 | done 2026-12-14 |
| M12 | **Unit, property (`lib/test/property`), & 16 MiB fixed-heap bomb proof (`tests/runner/pki-bomb-bound.sml`, `pki/@bomb-bound`):** exponential cross-signed DAG/cycle bomb, 16384-bit RSA modulus DoS, quadratic NameConstraints bomb, ASN.1 depth bomb, Argon2/scrypt KDF DoS, Bleichenbacher/malformed-DER/small-order attacks, and 112-root Mozilla CA bundle load inside 16 MiB | M10, M11 | done 2026-12-14 |
| M13 | **Six-tier conformance & differential runner (`bin/rune-external pkiconf`):** offline golden (`--no-oracle`), live **112/112** Mozilla CA bundle (`/etc/ssl/certs/ca-certificates.crt`) parsed & self-signatures verified with 100% OpenSSL `subject_hash` + SHA-256 parity, live dual-engine differential parity against **`OpenSSL 3.0.13`** (6/6 chains + CSR/PBES2/CRL/PKCS#12/CMS bidirectional) & **`Go 1.22.2 crypto/x509`** (6/6), plus Project Wycheproof (`--wycheproof-dir`), C2SP `x509-limbo` (`--limbo-json`), and NIST PKITS (`--pkits-dir`) | M10, M12 | done 2026-12-14 |
| M14 | **Examples, deterministic `-O2 --count` benchmarks, `runedoc` & sign-off:** 2 `examples/crypto/*` + 4 `examples/pki/*` `RuneOnly` projects, `tests/lib/crypto/bench.sml` (`72,803,893 instructions, 31,003,976 bytes, 1,099,854 objects`), `tests/lib/pki/bench.sml` (`13,298,772 instructions, 59,435,744 bytes, 1,616,655 objects`), full `runedoc` pages (`docs/lib/{basis,digest,archive,zip,7z,opc,odf,xmldsig,crypto,pki}` + `docs/lib/README.md`), `make check-docs`, 6-host `make test-lib-hosts`, `bin/rune-test`, and wiring in `Makefile`/`AGENTS.md`/`tests/runner/*` | M12, M13 | done 2026-12-14 |

Parallelism in the DAG:

```mermaid
flowchart TD
  M0["M0: Roadmap & verified architecture"]
  M1["M1: Basis Runtime.randomBytes + lib/digest (SHA-3/BLAKE2/HKDF)"]
  M2["M2: lib/crypto symmetric, AEAD, KDF, CSPRNG, legacy"]
  M3["M3: lib/crypto asymmetric (RSA, NIST EC, X/Ed25519/448, FFDHE)"]
  M4["M4: Refactor archive/zip/7z/opc/odf onto lib/crypto"]
  M5["M5: lib/pki core (Config, Oid, Name, Alg)"]
  M6["M6: lib/pki keys & CSRs (PkiKey, X509Csr)"]
  M7["M7: lib/pki X.509 v3 & extensions (X509Ext, X509)"]
  M8["M8: lib/pki Host, TrustStore & PKIX/WebPKI Verify"]
  M9["M9: lib/pki CRL, OCSP, CT SCTs & X509Builder"]
  M10["M10: lib/pki PKCS#12, CMS/PKCS#7, RFC 3161 TSA & Pki facade"]
  M11["M11: Refactor lib/xmldsig onto lib/crypto + lib/pki"]
  M12["M12: Unit/property tests + 16 MiB pki/@bomb-bound"]
  M13["M13: pkiconf (OpenSSL 3, Go x509, Mozilla CA, Wycheproof, limbo, PKITS)"]
  M14["M14: Examples, --count benches, runedoc & sign-off"]

  M0 --> M1
  M1 --> M2
  M2 --> M3
  M2 --> M4
  M3 --> M5
  M5 --> M6
  M6 --> M7
  M7 --> M8
  M8 --> M9
  M9 --> M10
  M7 --> M11
  M10 --> M11
  M10 --> M12
  M11 --> M12
  M10 --> M13
  M12 --> M13
  M12 --> M14
  M13 --> M14
```

---

## The Request, and Critical Architectural Decisions (`D1`–`D14`)

The owner's request:

> - create `rune/docs/plans/lib/pki.md` - a roadmap to add an pki library to rune
> - complete enough to do full `lib/tls` and `lib/http` roadmaps after this one
> - fits in with the existing rune libraries under `rune/lib` such as `lib/digest`, `lib/asn1` and `lib/crypto` (and refactor them if needed - we have several aes implementations around now)

| ID | Topic | Decision | Rejected Alternative |
|---|---|---|---|
| **D1** | Layer split (`digest` → `crypto` → `pki`) | Create dedicated **`lib/crypto`** (pure byte/math primitives requiring only `binary collections unicode digest random`) beneath **`lib/pki`** (ASN.1/PKIX/X.509/PKCS/CMS/Trust requiring `asn1 crypto idna uri calendar pretty`). Keep zero cycles so `archive`/`zip`/`7z`/`opc`/`odf` use `lib/crypto` without pulling in ASN.1 or X.509, while `lib/tls` & `lib/http` consume both `lib/crypto` and `lib/pki` directly. | Putting AES/RSA/EC/X25519 inside `lib/pki` (forces ZIP/7z/ODF to depend on X.509) or putting X.509 inside `lib/crypto` (bloats primitives with calendar/IDNA/ASN.1). |
| **D2** | OS CSPRNG without VM/C changes | Expose the already-implemented `Runtime.randomBytes : int -> string` (`sys_random`: `/dev/urandom` on POSIX, `RtlGenRandom` on Windows) in `lib/basis/runtime_sig.sml`. `CryptoRandom` wraps it fail-closed (raising `EntropyUnavailable` if `""` is returned) plus a deterministic NIST SP 800-90A `HMAC_DRBG` for reproducible tests/KATs. | Silently falling back to non-cryptographic SplitMix64 (`lib/random`) or adding redundant VM primitives. |
| **D3** | Portability tiers | `lib/digest` extensions (`Sha224`, `Sha3`/`Shake`, `Blake2b/s`, `HkdfFn`, `ConstantTime`) stay **Tier A 6-host portable** (since `rune.build` uses `lib/digest`; update `.plan` files via `make plans`). `lib/crypto`, `lib/pki`, and `examples/{crypto,pki}/` are **`RuneOnly`** (matching `asn1`, `idna`, `zip`, `opc`, `ooxml`, `odf`, `relaxng`). | Making `lib/crypto`/`lib/pki` work around 31-bit SML/NJ `Int` or Poly/ML/MLKit host quirks. |
| **D4** | Verbatim raw-DER preservation for signatures | Every signed PKI object (`X509.certificate`, `X509Crl.crl`, `X509Csr.csr`, `Ocsp.basic_response`, `Cms.signer_info`, `Ct.precertificate`) parses via `Asn1Doc` and captures exact untouched wire bytes via **`Asn1Doc.rawSlice`** (`rawDer`, `tbsDer`, `rawSubjectDer`, `rawIssuerDer`, `rawSpkiDer`). Verification NEVER re-encodes `TBSCertificate`! | Re-encoding parsed ASTs before hashing/verifying (breaks on real-world CA certificates with legacy BER/ordering quirks). |
| **D5** | Strict DER default + WebPKI tolerance | `PkiConfig.parse_policy` defaults to **`StrictDer`** (`Asn1Config.der`: rejects indefinite/non-minimal lengths, non-zero bitstring padding, non-canonical booleans, duplicate extensions, trailing bytes), with an explicit **`WebPkiCompat`** mode tolerating benign historical CA quirks (e.g., negative serials in pre-2016 roots, `PrintableString` with `@`/`*`, optional `NULL` on RSA/ECDSA AlgId) without ever relaxing cryptographic or critical-extension rules. | Always using loose BER (enables CVE-class signature malleability) or refusing real-world Mozilla CA roots with no opt-in mode. |
| **D6** | Dual validation profiles: RFC 5280 PKIX **and** CA/B Forum WebPKI | `PkiVerify` supports both **`PkixProfile`** (full RFC 5280 §6 policy graph: `policyMappings`, `inhibitPolicyMapping`, `requireExplicitPolicy`, `inhibitAnyPolicy`, CRLs/delta CRLs, tested against NIST PKITS) AND **`WebPkiProfile`** (strict RFC 9525 SAN-only hostname/IP matching with `lib/idna` A-labels, strict wildcards, EKU inheritance, SHA-1/MD5 rejection, v1/v2 intermediate rejection, min 2048-bit RSA, multi-path cross-signed DAG builder, tested against C2SP `x509-limbo`, OpenSSL 3, and Go `crypto/x509`). Every verification takes an explicit **`verifyTime : DateTime.instant`** (never hidden wall-clock state!). | Implementing only naive linear chain walking (breaks on cross-signed chains like Let's Encrypt ISRG/DST) or matching `CN` by default (violates RFC 9525). |
| **D7** | Pure transport-agnostic revocation | `lib/pki` NEVER depends on `lib/http` or sockets. `X509Crl` and `X509Ocsp` implement full DER codecs + cryptographic verification + stapled OCSP validation offline, and accept optional `fetchCrl` / `fetchOcsp` callback hooks that future `lib/http` / `lib/tls` can supply. | Coupling `lib/pki` to sockets/HTTP (creates an immediate dependency cycle with `lib/tls` and `lib/http`). |
| **D8** | Certificate Transparency (RFC 6962) & SPKI Pinning | Include `PkiCt` (SCT parsing & signature verification for X.509 embedded precertificate SCTs, TLS extension 18, and OCSP extension SCTs) and SPKI/cert SHA-256 pinning directly in `lib/pki` so `lib/tls` and `lib/http` get modern HTTPS security primitives on day one. | Deferring CT/pinning and forcing breaking API changes to `PkiVerify` later. |
| **D9** | Full key, CSR, keystore, CMS & TSA ecosystem | Provide `PkiKey` (PKCS#8 v1/v2, PKCS#1, SEC 1, RFC 8410, PBES2 + legacy PEM encryption), `X509Csr` (PKCS#10 for ACME/Let's Encrypt), `PkiPkcs12` (modern & legacy `.p12`/`.pfx`), `PkiCms` (RFC 5652 `SignedData`/`.p7b`/`EnvelopedData`), `PkiTsa` (RFC 3161 timestamps), and `X509Builder` (self-contained CA/cert/CRL/OCSP issuance for tests & tooling). | Read-only X.509 parsing (insufficient for TLS servers, mTLS clients, ACME, document signing, or self-contained tests). |
| **D10** | Quarantined legacy algorithms | Place DES, 3DES-EDE, RC2, RC4, and Blowfish in an explicitly named **`LegacyCipher`** module (and gate MD5/SHA-1 signatures in `PkiConfig.verify_policy` off by default in `WebPkiProfile`). Legacy ciphers are available strictly for decrypting existing `.p12`, legacy PKCS#8, and legacy ODF 1.0–1.2 files — never chosen by default for new output. | Mixing 3DES/RC2/MD5 into default cipher enums or dropping legacy `.p12`/ODF compatibility. |
| **D11** | Cryptography hygiene, side-channel honesty & DoS caps | Enforce constant-time MAC/tag/byte equality (`ConstantTime`), constant-time PKCS#7 unpadding, RSA CRT blinding, RFC 6979 deterministic ECDSA, strict canonical Ed25519 ($S < L$, small-order rejection), X25519 all-zero rejection, `wipeArray` for mutable scratch buffers (explicitly documenting GC-heap immutability limits of managed SML), plus strict `PkiConfig.limits` (`maxPathBuilds`, `maxChainDepth`, `maxRsaBits`, `maxNameConstraintChecks`, KDF CPU/RAM caps) proven inside a **16 MiB fixed heap**. | Unbounded path search, unblended RSA, or silent acceptance of degenerate EC/Ed25519 keys. |
| **D12** | Performance tuned for real TLS/HTTPS | Use 32-bit word T-tables for AES, 4-bit Shoup table for GHASH, zero-alloc `Word32Array` ChaCha20, Jacobian projective coordinates for P-256/P-384/P-521 (1 inversion per scalar mult), Montgomery projective ladder for X25519/X448 over Rune's GMP `IntInf`, RSA CRT (~4x speedup), and DN/SKID-indexed `PkiTrustStore` ($O(1)$ issuer lookup). Measure with deterministic `-O2 --count` benchmarks. | Naive byte-loop AES and affine EC point addition (too slow for real TLS 1.3 handshakes and HTTPS streaming). |
| **D13** | Explicit `lib/tls` + `lib/http` contract | Lock down 1-to-1 coverage of every TLS 1.3 (RFC 8446), TLS 1.2 (RFC 5246), QUIC-TLS (RFC 9001), HTTPS, mTLS, and ACME (RFC 8555) requirement in the Readiness Matrix below so neither `lib/tls` nor `lib/http` needs to reach back and redesign `lib/crypto` or `lib/pki`. | Building a minimal PKI and discovering missing PSS/Ed448/CCM/HKDF/SCT/Stapling hooks during `lib/tls`. |
| **D14** | Six-tier authoritative conformance (`pkiconf`) | Verify with offline KATs + golden cases, the live 112-root Mozilla CA bundle, live dual-engine differential parity against **OpenSSL 3.0.13** AND **Go 1.22.2 `crypto/x509`**, **Project Wycheproof**, **C2SP `x509-limbo`**, and **NIST PKITS**. | Hand-written unit tests alone. |

---

## Cross-Library Refactoring & Deduplication Audit

Every existing cryptographic implementation in `lib/` was audited before designing this roadmap:

| Current Location | What Lives There Today | Action in This Roadmap | Net Deduplication / Security Improvement |
|---|---|---|---|
| `lib/basis/runtime_sig.sml` | `RuneRuntime.randomBytes` exists in `runtime.sml` (backed by `/dev/urandom` & `RtlGenRandom`) but is hidden by `RUNTIME` | **M1:** Export `val randomBytes : int -> string` on `RUNTIME` (+ `docs/language.md` & `tests/basis/runtime*`) | Unlocks real OS CSPRNG across all libraries with zero C/VM changes |
| `lib/digest/` | SHA-1/256/384/512, MD5, HMAC, PBKDF2, `ConstantTime.equal{,Bytes}` | **M1:** Add `Sha224`, `Sha3`/`Shake128`/`Shake256`, `Blake2b`/`Blake2s`, `HkdfFn`/`HkdfSha256/384/512`, `ConstantTime.select*`/`isZero*` (all 6-host portable) | Completes Rune's Tier-A hash/MAC/KDF foundation; retires private BLAKE2b in `lib/odf` |
| `lib/archive/archive_aes.sml` (~385 LOC) | FIPS 197 AES-128/192/256 (byte-level MixColumns), ECB, CBC (raw/zero/PKCS#7/W3C), LE-CTR, GCM | **M2 & M4:** Promote & accelerate into **`lib/crypto` `Aes`** (32-bit T-tables, Shoup GHASH, BE-CTR, CCM/CCM_8, KW/KWP, constant-time PKCS#7 unpad) and **remove `ArchiveAes` completely** (`lib/archive/archive_aes{,_sig}.sml`), migrating all callers directly to `lib/crypto` `Aes` | Eliminates misplaced AES in `lib/archive` completely; ~5–10x faster AES/GCM |
| `lib/odf/odf_crypto.sml` (~925 LOC) | Private BLAKE2b (~110 LOC), RFC 9106 Argon2id (~275 LOC), Blowfish-CFB-64 (~155 LOC), SplitMix64 IV/salt fallback | **M4:** Delegate BLAKE2b → `lib/digest`, Argon2id → `lib/crypto` `Kdf`, Blowfish → `lib/crypto` `LegacyCipher`, AES → `lib/crypto` `Aes`, and `rngSeed = NONE` → `CryptoRandom` | Retires **~540 LOC** of private crypto; upgrades ODF encryption IVs/salts to OS CSPRNG |
| `lib/zip/zip_crypto.sml`, `lib/7z/seven_zip_crypto.sml`, `lib/opc/opc_crypto.sml` | Import `ArchiveAes`; use `Random.fromSeed` when `rngSeed = NONE` | **M4:** Import `lib/crypto` `Aes` directly and use `CryptoRandom` for `rngSeed = NONE` | Removes `lib/archive` crypto coupling and upgrades ZIP/7z/OOXML encryption salts/IVs to OS CSPRNG |
| `lib/xmldsig/xmldsig.sml` (~860 LOC) | Private `modPow`, RSA PKCS#1 v1.5, affine ECDSA P-256/P-384 + RFC 6979, minimal X.509 DER parser/builder, minimal PKCS#8 parser (~420 LOC) | **M11:** Delegate RSA/ECDSA to `lib/crypto` and X.509/PKCS#8 to `lib/pki`; expose RSA-PSS & P-521 support | Retires **~420 LOC** of duplicated crypto & X.509 code; gives `lib/opc` and `lib/odf` full X.509 verification |
| `lib/pdf/` (future bonus) | Currently rejects `/Encrypt` and has no PAdES signature support | *(Not modified in this roadmap, but unblocked immediately after M10 via `lib/crypto` `Aes`/`LegacyCipher` + `lib/pki` `PkiCms`/`PkiTsa`)* | Zero new crypto needed for future PDF encryption & PAdES signing |

---

## TLS 1.3 / TLS 1.2 / QUIC / HTTP Readiness Contract (`D13`)

Every cryptographic and PKI requirement for future **`lib/tls`** and **`lib/http`** roadmaps maps directly to a concrete module in this roadmap:

| Future Consumer Requirement | Specification | Provided By |
|---|---|---|
| **TLS 1.3 AEAD cipher suites (all 5):** `TLS_AES_128_GCM_SHA256`, `TLS_AES_256_GCM_SHA384`, `TLS_CHACHA20_POLY1305_SHA256`, `TLS_AES_128_CCM_SHA256`, `TLS_AES_128_CCM_8_SHA256` | RFC 8446 §B.4 | `lib/crypto`: `CryptoAead` (`Aes` + `ChaCha20`) |
| **TLS 1.3 Key Schedule:** `HKDF-Extract`, `HKDF-Expand`, `HKDF-Expand-Label`, `Derive-Secret`, transcript hashes (SHA-256/384) | RFC 8446 §7.1 | `lib/digest`: `HkdfSha256/384`, `Sha256/384`; `lib/crypto`: `Kdf.tls13ExpandLabel`, `Kdf.tls13DeriveSecret` |
| **TLS 1.3 Key Exchange (`NamedGroup`):** `x25519` (`0x001D`), `secp256r1` (`0x0017`), `secp384r1` (`0x0018`), `secp521r1` (`0x0019`), `x448` (`0x001E`), `ffdhe2048/3072/4096` (`0x0100..0x0102`) | RFC 8446 §4.2.7 | `lib/crypto`: `Ec` (`x25519`, `x448`, `ecdh`, `ffdhe`) |
| **TLS 1.3 `SignatureScheme` (all 14):** `rsa_pkcs1_sha256/384/512`, `ecdsa_secp256r1_sha256`, `ecdsa_secp384r1_sha384`, `ecdsa_secp521r1_sha512`, `rsa_pss_rsae_sha256/384/512`, `ed25519`, `ed448`, `rsa_pss_pss_sha256/384/512` | RFC 8446 §4.2.3 | `lib/crypto`: `Rsa`, `Ec`; `lib/pki`: `PkiAlg.tlsSignatureScheme`, `PkiKey.signTlsScheme` / `verifyTlsScheme` |
| **TLS 1.2 Compatibility:** `TLS_ECDHE_{RSA,ECDSA}_WITH_{AES_128_GCM_SHA256,AES_256_GCM_SHA384,CHACHA20_POLY1305_SHA256,AES_128_CBC_SHA256}`, `P_hash` PRF, constant-time CBC unpad | RFC 5246 §5, §6.2.3.2 | `lib/crypto`: `Kdf.tls12Prf`, `Aes.cbcDecryptPkcs7Ct`, `CryptoAead` |
| **QUIC / HTTP/3 Header Protection:** raw single-block AES-ECB mask & raw 64-byte ChaCha20 keystream block at arbitrary 32-bit counter + 96-bit nonce | RFC 9001 §5.4 | `lib/crypto`: `Aes.encryptBlock`, `ChaCha20.block` |
| **TLS Nonces, Ephemeral Keys, Session Ticket Keys** | RFC 8446 §4.1.2, §4.6.1 | `lib/crypto`: `CryptoRandom.bytes` (OS CSPRNG over `Runtime.randomBytes`) |
| **TLS Server Certificate & Hostname/IP Verification (incl. IDN)** | RFC 5280, RFC 9525, RFC 8446 §4.4.2 | `lib/pki`: `Pki.verifyTlsServer` (`PkiVerify` + `PkiHost` + `lib/idna` + `PkiTrustStore`) |
| **mTLS Client Authentication & `certificate_authorities` DN matching** | RFC 8446 §4.2.4, §4.4.2 | `lib/pki`: `Pki.verifyTlsClient`, `PkiName.equal`, `Pki.loadTlsIdentity` (PEM / PKCS#12) |
| **TLS Raw Public Keys (`client_certificate_type` / `server_certificate_type`)** | RFC 7250 | `lib/pki`: `PkiKey.parseSpkiDer`, `PkiKey.spkiSha256` |
| **TLS OCSP Stapling (`status_request`) & OCSP Must-Staple** | RFC 6066 §8, RFC 6960, RFC 7633 | `lib/pki`: `X509Ocsp.verifyStapled`, `X509Ext.TlsFeature` |
| **TLS Certificate Transparency (`signed_certificate_timestamp` ext 18 & X.509 embedded SCTs)** | RFC 6962 | `lib/pki`: `PkiCt.verifyScts` |
| **HTTPS System CA Discovery (`SSL_CERT_FILE`, `SSL_CERT_DIR`, `/etc/ssl/certs/ca-certificates.crt`) & SPKI Pinning** | OpenSSL / Mozilla / HPKP | `lib/pki`: `PkiTrustStore.loadSystem`, `PkiVerify.verifyPins` |
| **HTTP ACME (Let's Encrypt) CSR & JWK Key Export + HTTP Message Signatures** | RFC 8555, RFC 7517, RFC 9421 | `lib/pki`: `X509Csr.create`, `PkiKey.toJwkParams`, `PkiKey.sign` |
| **Future Post-Quantum Readiness (ML-KEM-768 / X25519MLKEM768, ML-DSA)** | FIPS 203, FIPS 204 | `lib/digest`: `Sha3`, `Shake128`, `Shake256` already in place! |

---

## Architecture & Module Layouts

### 1. `lib/digest` Extensions (Tier A, 6-host portable)

Additions to `lib/digest/library.build`:
- `xof_sig.sml` — `signature XOF` (extendable-output function: `empty`, `absorb`, `absorbBytes`, `absorbSlice`, `squeeze : context * int -> Word8Vector.vector`, `hashBytes : Word8Vector.vector * int -> Word8Vector.vector`).
- `sha224.sml` — `structure Sha224 :> DIGEST` (FIPS 180-4, sharing the SHA-256 compression core).
- `sha3.sml` — `structure Sha3_224 :> DIGEST`, `structure Sha3_256 :> DIGEST`, `structure Sha3_384 :> DIGEST`, `structure Sha3_512 :> DIGEST`, `structure Shake128 :> XOF`, `structure Shake256 :> XOF` (FIPS 202 Keccak-$f[1600]$ over `Word64`).
- `blake2_sig.sml`, `blake2.sml` — `signature BLAKE2`, `structure Blake2b :> BLAKE2` (RFC 7693, 1..64 byte output, optional key up to 64 bytes, plus `DIGEST`-compatible `Blake2b512` & `Blake2b256`), `structure Blake2s :> BLAKE2` (1..32 byte output, optional key up to 32 bytes).
- `hkdf_sig.sml`, `hkdf_fn.sml` — `signature HKDF`, `functor Hmac` → `functor HkdfFn (structure Hmac : HMAC) :> HKDF`, `structure HkdfSha256`, `structure HkdfSha384`, `structure HkdfSha512` (RFC 5869 `extract`, `expand`, `derive`).
- Additional instantiations in `hmac_fn.sml` / `pbkdf2_fn.sml`: `HmacSha224`, `HmacSha3_256`, `HmacSha3_512`, `Pbkdf2Sha384`.
- Extended `ConstantTime`: `selectByte`, `selectWord32`, `selectWord64`, `isZeroByte`, `isZeroInt`, `isNonZeroInt`, `lessThanU32`.

### 2. NEW `lib/crypto` (`RuneOnly`, `Area: Cryptography`)

`lib/crypto/library.build`:
```sml
requires binary collections unicode digest random end
exports (signature CRYPTO_RANDOM, structure CryptoRandom,
         signature AES, structure Aes,
         signature CHACHA20, structure ChaCha20,
         signature CRYPTO_AEAD, structure CryptoAead,
         signature KDF, structure Kdf,
         signature LEGACY_CIPHER, structure LegacyCipher,
         signature BIGINT_CRYPTO, structure BigIntCrypto,
         signature RSA, structure Rsa,
         signature EC, structure Ec)
```

9 clean modules:
1. **`CryptoRandom` (`crypto_random_sig.sml`, `crypto_random.sml`)**:
   - `datatype source = OsRandom | Drbg of drbg`
   - `exception EntropyUnavailable of string`
   - `val osBytes : int -> Word8Vector.vector` (calls `Runtime.randomBytes`, fails closed if short/empty!)
   - `val newHmacDrbg : {entropy : Word8Vector.vector, nonce : Word8Vector.vector, personalization : Word8Vector.vector} -> drbg` (NIST SP 800-90A §10.1.2 `HMAC_DRBG(SHA-256)`)
   - `val bytes : source -> int -> Word8Vector.vector`
   - `val intInfBelow : source -> IntInf.int -> IntInf.int` (unbiased rejection sampling in `[0, n)`)
   - `val intInfRange : source -> IntInf.int * IntInf.int -> IntInf.int`
   - `val wipeArray : Word8Array.array -> unit`
2. **`Aes` (`aes_sig.sml`, `aes.sml`)**:
   - Word-table FIPS 197 AES-128/192/256 (`expandKey`, `encryptBlock`, `decryptBlock`, `encryptBlockInto`, `decryptBlockInto`).
   - Modes: `ecbEncrypt`, `ecbEncryptZeroPad`, `ecbDecrypt`; `cbcEncrypt`, `cbcEncryptZeroPad`, `cbcDecrypt`, `cbcEncryptPkcs7`, `cbcDecryptPkcs7` (constant-time unpad!), `cbcEncryptW3cPad`, `cbcDecryptW3cPad`, streaming `cbc_state`; `ctrCryptBE` (NIST SP 800-38A big-endian 128-bit counter) & `ctrCryptLE` (WinZip little-endian 1-based counter).
   - Authenticated modes: `gcmEncrypt`/`gcmDecrypt` (NIST SP 800-38D with 4-bit Shoup GHASH table, 96-bit fast path & general IV GHASH, arbitrary AAD, constant-time tag verify); `ccmEncrypt`/`ccmDecrypt` (RFC 3610 / SP 800-38C, configurable tagLen `4..16` incl. `16` for `AES_128_CCM` and `8` for `AES_128_CCM_8`, nonceLen `7..13`).
   - Key wrap: `keyWrap`/`keyUnwrap` (RFC 3394), `keyWrapPad`/`keyUnwrapPad` (RFC 5649).
3. **`ChaCha20` (`chacha20_sig.sml`, `chacha20.sml`)**:
   - `block : {key : Word8Vector.vector, counter : Word32.word, nonce12 : Word8Vector.vector} -> Word8Vector.vector` (raw 64-byte keystream block — also directly usable for QUIC header protection!)
   - `crypt : {key : Word8Vector.vector, counter : Word32.word, nonce12 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector`
   - `hchacha20`, `xchacha20Crypt` (192-bit nonce)
   - `poly1305 : {key32 : Word8Vector.vector, data : Word8Vector.vector} -> Word8Vector.vector` (16-byte tag)
   - `aeadEncrypt` / `aeadDecrypt` (RFC 8439 §2.8 ChaCha20-Poly1305 with constant-time tag verification).
4. **`CryptoAead` (`crypto_aead_sig.sml`, `crypto_aead.sml`)**:
   - `datatype alg = Aes128Gcm | Aes256Gcm | ChaCha20Poly1305 | Aes128Ccm | Aes128Ccm8`
   - `val keyLen : alg -> int`, `val nonceLen : alg -> int`, `val tagLen : alg -> int`
   - `val seal : {alg : alg, key : Word8Vector.vector, nonce : Word8Vector.vector, aad : Word8Vector.vector, plaintext : Word8Vector.vector} -> {ciphertext : Word8Vector.vector, tag : Word8Vector.vector}`
   - `val openBox : {alg : alg, key : Word8Vector.vector, nonce : Word8Vector.vector, aad : Word8Vector.vector, ciphertext : Word8Vector.vector, tag : Word8Vector.vector} -> Word8Vector.vector option` (returns `NONE` on authentication failure — never releases unverified plaintext!).
5. **`Kdf` (`kdf_sig.sml`, `kdf.sml`)**:
   - `argon2` (`Argon2d | Argon2i | Argon2id`, RFC 9106 over `lib/digest` `Blake2b`, with explicit `limits`)
   - `scrypt` (RFC 7914 over `Pbkdf2Sha256` + Salsa20/8 `ROMix`, with explicit `maxN`/`maxR`/`maxP` DoS cap)
   - `pkcs12Derive` (RFC 7292 Appendix B: `KeyId = 1 | IvId = 2 | MacId = 3`, UTF-16BE BMPString + NUL password, SHA-1/256/384/512)
   - `tls12Prf` (RFC 5246 §5 `P_SHA256` / `P_SHA384`)
   - `tls13ExpandLabel` & `tls13DeriveSecret` (RFC 8446 §7.1 `HkdfLabel` framing over SHA-256/384/512).
6. **`LegacyCipher` (`legacy_cipher_sig.sml`, `legacy_cipher.sml`)**:
   - Explicitly quarantined legacy ciphers for reading existing `.p12`/`.pfx`, PKCS#8, and legacy ODF 1.0–1.2 files:
   - `desCbcEncrypt`/`desCbcDecrypt`, `tripleDesCbcEncrypt`/`tripleDesCbcDecrypt` (3-key EDE PKCS#7), `rc2CbcEncrypt`/`rc2CbcDecrypt` (RFC 2268 effective key bits `40..128`), `rc4Crypt`, `blowfishCfb64Encrypt`/`blowfishCfb64Decrypt`, `blowfishCbcEncrypt`/`blowfishCbcDecrypt`.
7. **`BigIntCrypto` (`bigint_crypto_sig.sml`, `bigint_crypto.sml`)**:
   - `modPow`, `modInv`, `modSqrt` (Tonelli-Shanks), `os2ip`, `i2osp`, `bitLength`, `byteLength`, `gcd`, `isProbablePrime` (deterministic small-prime sieve + strong Miller-Rabin + Lucas test = Baillie-PSW), `generatePrime : CryptoRandom.source -> int -> IntInf.int`.
8. **`Rsa` (`rsa_sig.sml`, `rsa.sml`)**:
   - `type public_key = {n : IntInf.int, e : IntInf.int}`
   - `type private_key = {n : IntInf.int, e : IntInf.int, d : IntInf.int, p : IntInf.int, q : IntInf.int, dP : IntInf.int, dQ : IntInf.int, qInv : IntInf.int}`
   - `datatype hash_alg = Sha1 | Sha224 | Sha256 | Sha384 | Sha512`
   - `validatePublicKey` (rejects `n` even, `e < 3`, `e` even, `bits < minBits` or `bits > maxBits`), `validatePrivateKey`, `generateKey : CryptoRandom.source -> {bits : int, e : IntInf.int} -> private_key`
   - `signPkcs1v15`, `verifyPkcs1v15` (strict exact-length DER `DigestInfo` comparison — immune to Bleichenbacher `e=3` forgery!)
   - `signPss : CryptoRandom.source -> {key : private_key, hash : hash_alg, mgfHash : hash_alg, saltLen : int, message : Word8Vector.vector} -> Word8Vector.vector`
   - `verifyPss : {key : public_key, hash : hash_alg, mgfHash : hash_alg, saltLen : int option, message : Word8Vector.vector, signature : Word8Vector.vector} -> bool` (`saltLen = NONE` accepts auto-detected salt length per RFC 8017 / OpenSSL; `SOME k` requires exact salt length!)
   - `encryptOaep`, `decryptOaep` (RFC 8017 §7.1 with MGF1 + optional label)
   - `encryptPkcs1v15`, `decryptPkcs1v15` (CRT + blinding `r^e * c mod n`, constant-time error handling).
9. **`Ec` (`ec_sig.sml`, `ec.sml`)**:
   - **NIST Prime Curves & secp256k1:** `datatype curve = P256 | P384 | P521 | Secp256k1`, Jacobian `(X, Y, Z)` point arithmetic, `decodePoint` (strict SEC 1 uncompressed `0x04` + compressed `0x02`/`0x03` with on-curve check and infinity rejection), `encodePoint {compressed : bool}`, `generateKey`, `ecdh` (NIST SP 800-56A, returning `x`-coordinate bytes), `ecdsaSign` (RFC 6979 deterministic nonce!), `ecdsaVerify` (raw `{r, s}`), `ecdsaSigToDer` / `ecdsaSigFromDer` (strict canonical DER rejecting negative/zero/padded integers and trailing bytes!).
   - **Montgomery XDH (RFC 7748):** `x25519Base`, `x25519` (clamping + Montgomery ladder + all-zero output returns `NONE`!), `x25519GenerateKey`, `x448Base`, `x448`, `x448GenerateKey`.
   - **Twisted Edwards EdDSA (RFC 8032):** `ed25519PublicFromSeed`, `ed25519Sign`, `ed25519Verify` (strict canonical $R$ decoding & $S < L$ check, plus `ed25519VerifyCofactored` option), `ed25519CtxSign`/`Verify`, `ed25519PhSign`/`Verify`, `ed448PublicFromSeed`, `ed448Sign`, `ed448Verify` (over `Shake256`).
   - **RFC 7919 FFDHE:** `datatype ffdhe_group = Ffdhe2048 | Ffdhe3072 | Ffdhe4096`, `ffdheGenerateKey`, `ffdheAgree` (validating peer public key $2 \le Y \le p - 2$).

---

### 3. NEW `lib/pki` (`RuneOnly`, `Area: Cryptography`)

`lib/pki/library.build`:
```sml
requires binary collections unicode encoding uri idna digest calendar pretty asn1 crypto end
exports (signature PKI_CONFIG, structure PkiConfig,
         signature PKI_OID, structure PkiOid,
         signature PKI_NAME, structure PkiName,
         signature PKI_ALG, structure PkiAlg,
         signature PKI_KEY, structure PkiKey,
         signature X509_EXT, structure X509Ext,
         signature X509, structure X509,
         signature X509_CSR, structure X509Csr,
         signature PKI_HOST, structure PkiHost,
         signature PKI_TRUST_STORE, structure PkiTrustStore,
         signature X509_CRL, structure X509Crl,
         signature X509_OCSP, structure X509Ocsp,
         signature PKI_CT, structure PkiCt,
         signature PKI_VERIFY, structure PkiVerify,
         signature X509_BUILDER, structure X509Builder,
         signature PKI_PKCS12, structure PkiPkcs12,
         signature PKI_CMS, structure PkiCms,
         signature PKI_TSA, structure PkiTsa,
         signature PKI, structure Pki)
```

Let's specify the key signatures and data models of `lib/pki`:

#### Core Infrastructure (`PkiConfig`, `PkiOid`, `PkiName`, `PkiAlg`)
- **`PkiConfig`**:
  - `datatype parse_policy = StrictDer | WebPkiCompat`
  - `type limits = {maxCertBytes : int, maxCrlBytes : int, maxCrlEntries : int, maxExtensions : int, maxChainDepth : int, maxPathBuilds : int, maxRsaBits : int, maxNameConstraintChecks : int, maxPbkdf2Iterations : int, maxScryptN : int, maxArgon2MemoryKiB : int}`
  - `defaultLimits` (`maxCertBytes = 1048576`, `maxChainDepth = 10`, `maxPathBuilds = 256`, `maxRsaBits = 8192`, `maxNameConstraintChecks = 10000`, `maxPbkdf2Iterations = 2000000`, `maxScryptN = 1048576`, `maxArgon2MemoryKiB = 262144`).
  - `datatype error_kind = MalformedDer | MalformedPem | UnsupportedAlgorithm | WeakAlgorithm | KeyMismatch | BadSignature | Expired | NotYetValid | UntrustedRoot | PathTooLong | NameConstraintViolation | HostnameMismatch | InvalidKeyUsage | InvalidExtKeyUsage | CriticalUnknownExtension | Revoked | OcspInvalid | PolicyViolation | SecurityLimitExceeded | WrongPassword | IoError`
  - `exception PkiError of {kind : error_kind, code : string, message : string}`
- **`PkiOid`**:
  - Pre-validated `Asn1Oid.oid` constants covering:
    - Key & signature algorithms: `rsaEncryption`, `sha1/224/256/384/512WithRSAEncryption`, `rsassaPss`, `idMgf1`, `rsaesOaep`, `idEcPublicKey`, `secp256r1`, `secp384r1`, `secp521r1`, `secp256k1`, `ecdsaWithSHA1/224/256/384/512`, `idEd25519`, `idEd448`, `idX25519`, `idX448`, `dhKeyAgreement`, `sha3_256/384/512WithRSA/ECDSA`.
    - Symmetric & PBE: `aes128/192/256Cbc/Gcm/Ccm/Wrap`, `desEde3Cbc`, `idPbes2`, `idPbkdf2`, `idScrypt`, `hmacWithSha1/256/384/512`, `pbeWithSHAAnd3KeyTripleDESCBC`, `pbeWithSHAAnd40BitRC2CBC`, `pbeWithSHAAnd128BitRC4`.
    - DN attributes: `commonName`, `surname`, `serialNumber`, `countryName`, `localityName`, `stateOrProvinceName`, `streetAddress`, `organizationName`, `organizationalUnitName`, `title`, `emailAddress`, `domainComponent`, `userId`, `jurisdictionCountry`, `businessCategory`.
    - X.509 extensions: `subjectKeyIdentifier`, `keyUsage`, `subjectAltName`, `issuerAltName`, `basicConstraints`, `crlNumber`, `crlReason`, `invalidityDate`, `deltaCRLIndicator`, `issuingDistributionPoint`, `certificateIssuer`, `nameConstraints`, `cRLDistributionPoints`, `certificatePolicies`, `policyMappings`, `authorityKeyIdentifier`, `policyConstraints`, `extKeyUsage`, `freshestCRL`, `inhibitAnyPolicy`, `authorityInfoAccess`, `subjectInfoAccess`, `ocspNoCheck`, `tlsFeature`, `ctPrecertScts`, `ctPrecertPoison`, `ctOcspScts`.
    - EKUs: `anyExtendedKeyUsage`, `serverAuth`, `clientAuth`, `codeSigning`, `emailProtection`, `timeStamping`, `ocspSigning`.
    - CMS / PKCS#7 / PKCS#9 / PKCS#12 / TSA: `data`, `signedData`, `envelopedData`, `contentType`, `messageDigest`, `signingTime`, `extensionRequest`, `friendlyName`, `localKeyId`, `keyBag`, `pkcs8ShroudedKeyBag`, `certBag`, `crlBag`, `x509Certificate`, `idCtTstInfo`.
- **`PkiName`**:
  - `datatype string_tag = Utf8 | Printable | Ia5 | Teletex | Bmp | Universal | Numeric`
  - `type atv = {oid : Asn1Oid.oid, tag : string_tag, value : string}`
  - `type rdn = atv list`
  - `type name = {rdns : rdn list, rawDer : Word8Vector.vector option}`
  - `parseDer`, `encodeDer`, `toRfc4514 : name -> string`, `fromRfc4514 : string -> name`, `commonNames : name -> string list`
  - `canonicalKey : name -> string` (RFC 4518 stringprep-like case-folding & whitespace collapsing for RFC 5280 §7.1 DN matching!)
  - `equal : name * name -> bool`, `isPrefixOf : name * name -> bool` (for `directoryName` NameConstraints!)
  - `opensslSubjectHash : name -> string` (8 lowercase hex digits matching `openssl x509 -subject_hash` for hashed CA directories!)
  - `datatype general_name = GnOtherName of {typeId : Asn1Oid.oid, value : Asn1.tlv} | GnRfc822Name of string | GnDnsName of string | GnDirectoryName of name | GnUri of string | GnIpAddress of Word8Vector.vector | GnRegisteredId of Asn1Oid.oid | GnX400Address of Asn1.tlv | GnEdiPartyName of Asn1.tlv`
- **`PkiAlg`**:
  - `datatype hash_alg = Md5 | Sha1 | Sha224 | Sha256 | Sha384 | Sha512 | Sha3_256 | Sha3_384 | Sha3_512`
  - `datatype sig_alg = RsaPkcs1 of hash_alg | RsaPss of {hash : hash_alg, mgfHash : hash_alg, saltLen : int} | Ecdsa of hash_alg | Ed25519 | Ed448`
  - `datatype tls_sig_scheme = TlsRsaPkcs1Sha256 | TlsRsaPkcs1Sha384 | TlsRsaPkcs1Sha512 | TlsEcdsaSecp256r1Sha256 | TlsEcdsaSecp384r1Sha384 | TlsEcdsaSecp521r1Sha512 | TlsRsaPssRsaeSha256 | TlsRsaPssRsaeSha384 | TlsRsaPssRsaeSha512 | TlsEd25519 | TlsEd448 | TlsRsaPssPssSha256 | TlsRsaPssPssSha384 | TlsRsaPssPssSha512`
  - `tlsSchemeCode : tls_sig_scheme -> Word16.word`, `tlsSchemeFromCode : Word16.word -> tls_sig_scheme option`
  - `parseSigAlgId`, `encodeSigAlgId`, `isWeakSigAlg : sig_alg -> bool`

#### Keys, Certificates, Extensions & CSRs (`PkiKey`, `X509Ext`, `X509`, `X509Csr`)
- **`PkiKey`**:
  - `datatype public_key = PubRsa of Rsa.public_key | PubEc of {curve : Ec.curve, point : Word8Vector.vector} | PubEd25519 of Word8Vector.vector | PubEd448 of Word8Vector.vector | PubX25519 of Word8Vector.vector | PubX448 of Word8Vector.vector`
  - `datatype private_key = PrivRsa of Rsa.private_key | PrivEc of {curve : Ec.curve, d : IntInf.int, pubPoint : Word8Vector.vector} | PrivEd25519 of Word8Vector.vector | PrivEd448 of Word8Vector.vector | PrivX25519 of Word8Vector.vector | PrivX448 of Word8Vector.vector`
  - `publicOf : private_key -> public_key`, `keyBits : public_key -> int`
  - `parseSpkiDer`, `encodeSpkiDer`, `parsePublicPem`, `encodePublicPem`, `spkiSha256 : public_key -> Word8Vector.vector`, `subjectKeyIdSha1 : public_key -> Word8Vector.vector` (RFC 5280 §4.2.1.2 method 1)
  - `parsePrivateDer`, `parseEncryptedPrivateDer {password, der, limits}`, `parsePrivatePem {password : string option, pem : string, limits}`, `encodePkcs8Der`, `encodeEncryptedPkcs8Der` (PBES2 + PBKDF2-HMAC-SHA256 + AES-256-CBC), `encodePrivatePem`
  - `sign : CryptoRandom.source -> {key : private_key, alg : PkiAlg.sig_alg, data : Word8Vector.vector} -> Word8Vector.vector`
  - `verify : {key : public_key, alg : PkiAlg.sig_alg, data : Word8Vector.vector, signature : Word8Vector.vector} -> bool`
  - `signTlsScheme` / `verifyTlsScheme` (direct RFC 8446 §4.4.3 `CertificateVerify` bridge for `lib/tls`!)
  - `toJwkParams : public_key -> (string * string) list` (base64url fields for ACME / HTTP Signatures!)
- **`X509Ext`**:
  - Typed algebraic representation for every RFC 5280 + WebPKI + CT + TLS Feature extension (`BasicConstraints`, `KeyUsage`, `ExtKeyUsage`, `SubjectAltName`, `IssuerAltName`, `SubjectKeyId`, `AuthorityKeyId`, `NameConstraints`, `CertificatePolicies`, `PolicyMappings`, `PolicyConstraints`, `InhibitAnyPolicy`, `CrlDistPoints`, `FreshestCrl`, `AuthorityInfoAccess`, `SubjectInfoAccess`, `OcspNoCheck`, `TlsFeature`, `CtPrecertScts`, `CtPrecertPoison`, `UnknownExt of {oid : Asn1Oid.oid, rawValue : Word8Vector.vector}`).
  - Every `extension` record retains `{oid, critical : bool, rawValue : Word8Vector.vector, parsed : ext_value}`.
- **`X509`**:
  - `type certificate` (abstract or record exposing `version`, `serialNumber : IntInf.int`, `signatureAlgorithm`, `issuer : PkiName.name`, `notBefore : DateTime.instant`, `notAfter : DateTime.instant`, `subject : PkiName.name`, `publicKey : PkiKey.public_key`, `extensions : X509Ext.extension list`, `signatureBytes : Word8Vector.vector`, `rawDer : Word8Vector.vector`, `tbsDer : Word8Vector.vector`, `rawSpkiDer : Word8Vector.vector`).
  - `parseDer`, `parseDerWith : PkiConfig.parse_policy * PkiConfig.limits -> Word8Vector.vector -> certificate`
  - `parsePem`, `parsePemBundle : string -> certificate list`
  - `fingerprintSha256`, `spkiSha256`, `isCa`, `isSelfIssued`, `isSelfSigned`, `verifySignature : {cert : certificate, issuerKey : PkiKey.public_key} -> bool`
  - `toPretty : certificate -> unit Pretty.doc`
- **`X509Csr`**:
  - `parseDer`, `parsePem`, `verifyPop : csr -> bool`, `requestedExtensions : csr -> X509Ext.extension list`
  - `create : CryptoRandom.source -> {subject : PkiName.name, key : PkiKey.private_key, sigAlg : PkiAlg.sig_alg, sans : PkiName.general_name list, extensions : X509Ext.extension list} -> csr`

#### Hostname Matching, Trust Store & Dual PKIX / WebPKI Verifier (`PkiHost`, `PkiTrustStore`, `PkiVerify`)
- **`PkiHost`**:
  - `datatype host_id = DnsName of string | IpV4 of Word8Vector.vector | IpV6 of Word8Vector.vector`
  - `parseHostId : string -> host_id` (parses dotted IPv4, bracketed/raw IPv6, or normalizes DNS/IDN via `Idna.toAscii`!)
  - `matchCertificate : {cert : X509.certificate, host : host_id, allowCommonNameFallback : bool} -> bool`
  - `checkNameConstraints : {constraints : X509Ext.name_constraints list, cert : X509.certificate, maxChecks : int} -> bool * string option`
- **`PkiTrustStore`**:
  - Immutable indexed store (`bySubjectDn`, `bySkid`, `allRoots`) with `empty`, `addCert`, `addPemBundle`, `addDirectory` (loads `.pem`/`.crt` files and OpenSSL `<8-hex>.0` hashed certs), `loadSystem : unit -> store` (honors `SSL_CERT_FILE` / `SSL_CERT_DIR` then standard Linux/BSD/macOS paths `/etc/ssl/certs/ca-certificates.crt`, `/etc/pki/tls/certs/ca-bundle.crt`, `/etc/ssl/cert.pem`, `/etc/ssl/certs`).
  - `findIssuers : store * X509.certificate -> X509.certificate list` ($O(1)$ DN + AKID/SKID indexed!).
- **`PkiVerify`**:
  - `datatype profile = WebPkiProfile | PkixProfile`
  - `datatype revocation_mode = NoRevocation | StapledOcspOnly | SoftFail | HardFail`
  - `type verify_options = {profile : profile, verifyTime : DateTime.instant, trustStore : PkiTrustStore.store, intermediates : X509.certificate list, requiredEku : Asn1Oid.oid option, host : PkiHost.host_id option, allowCommonNameFallback : bool, minRsaBits : int, allowSha1 : bool, requireCtScts : int, ctLogs : PkiCt.log_info list, stapledOcsp : Word8Vector.vector option, crls : X509Crl.crl list, revocationMode : revocation_mode, fetchCrl : (string -> Word8Vector.vector option) option, fetchOcsp : ({url : string, requestDer : Word8Vector.vector} -> Word8Vector.vector option) option, spkiPinsSha256 : Word8Vector.vector list, initialPolicySet : Asn1Oid.oid list, requireExplicitPolicy : bool, inhibitPolicyMapping : bool, inhibitAnyPolicy : bool, limits : PkiConfig.limits}`
  - `type verify_result = {valid : bool, verifiedChain : X509.certificate list, validPolicies : Asn1Oid.oid list, ocspStatus : X509Ocsp.cert_status option, validScts : int, errors : {kind : PkiConfig.error_kind, depth : int, message : string} list}`
  - `val verify : verify_options -> X509.certificate -> verify_result`
  - `val verifyPins : {chain : X509.certificate list, spkiPinsSha256 : Word8Vector.vector list} -> bool`

#### Revocation, CT, Issuance, Keystores, CMS, TSA & Facade (`X509Crl`, `X509Ocsp`, `PkiCt`, `X509Builder`, `PkiPkcs12`, `PkiCms`, `PkiTsa`, `Pki`)
- **`X509Crl`**: parse/encode/verify v2 CRLs, delta CRLs, `issuingDistributionPoint`, indirect CRLs, `isRevoked : {crl, cert, checkTime} -> revocation_status`.
- **`X509Ocsp`**: `buildRequest`, `parseResponse`, `verifyResponse` (verifying CertID issuerNameHash + issuerKeyHash + serial, responder certificate authorization, `thisUpdate`/`nextUpdate`, optional nonce, `Good | Revoked {at, reason} | Unknown`), `verifyStapled`.
- **`PkiCt`**: `parseSctList`, `extractEmbeddedScts`, `reconstructPrecertTbs` (excises the SCT extension `1.3.6.1.4.1.11129.2.4.2` cleanly via `Asn1Doc`!), `verifySct`.
- **`X509Builder`**: `issueRootCa`, `issueIntermediateCa`, `issueTlsServer`, `issueTlsClient`, `issueFromCsr`, `issueCrl`, `issueOcspResponse`.
- **`PkiPkcs12`**: `parse : {password : string, der : Word8Vector.vector, limits : PkiConfig.limits} -> bundle`, `encode : CryptoRandom.source -> {password : string, key : PkiKey.private_key option, cert : X509.certificate option, caCerts : X509.certificate list, friendlyName : string option, modernPbes2 : bool} -> Word8Vector.vector`.
- **`PkiCms`**: `signData`, `verifySignedData`, `parseCertsOnly`, `encodeCertsOnly` (`.p7b`), `encryptEnvelopedData`, `decryptEnvelopedData`.
- **`PkiTsa`**: `buildTimeStampReq`, `parseTimeStampResp`, `verifyTimeStampResp`.
- **`Pki`**: `verifyTlsServer`, `verifyTlsClient`, `loadTlsIdentityPem`, `loadTlsIdentityPkcs12`, `inspectPem`, `inspectDer`, `toPretty`.

---

## Testing, Conformance & Benchmarking Strategy

### 1. Unit & QuickCheck Property Suites (`tests/lib/crypto/`, `tests/lib/pki/`)
- **`tests/lib/digest/`** (6-host portable, runs in `make test-lib-hosts`): FIPS 180-4 SHA-224, FIPS 202 SHA-3 & SHAKE128/256, RFC 7693 BLAKE2b/s, RFC 5869 HKDF (Cases 1–7), `ConstantTime` properties.
- **`tests/lib/crypto/`**:
  - `symmetric.sml`: FIPS 197 AES-128/192/256 KATs, NIST SP 800-38D AES-GCM KATs, RFC 3610 AES-CCM/CCM_8 KATs, RFC 3394/5649 AES-KW/KWP KATs, RFC 8439 ChaCha20/Poly1305/AEAD KATs, RFC 9106 §5.3 Argon2id KAT, RFC 7914 scrypt KATs, RFC 7292 PKCS#12 KDF KATs, TLS 1.2 PRF & TLS 1.3 `HKDF-Expand-Label` RFC 8448 KATs, `LegacyCipher` 3DES/RC2/RC4/Blowfish KATs, `CryptoRandom` OS CSPRNG & NIST `HMAC_DRBG` KATs.
  - `asymmetric.sml`: RSA-2048 keygen + PKCS#1 v1.5 + PSS + OAEP round-trips & RFC 8017 KATs + Bleichenbacher `e=3` rejection; NIST P-256/P-384/P-521/secp256k1 compressed/uncompressed + RFC 6979 KATs + ECDH KATs; RFC 7748 X25519/X448 KATs + all-zero rejection; RFC 8032 Ed25519/Ed448 KATs + canonical $S < L$ & small-order rejection; RFC 7919 FFDHE.
  - `props.sml`: QuickCheck round-trip & tamper-rejection properties for AEAD, CBC/CTR/KW, RSA/ECDSA/Ed25519/X25519, HKDF/Argon2/scrypt.
- **`tests/lib/pki/`**:
  - `x509_keys_csr.sml`: PKCS#8 v1/v2, encrypted PBES2 & legacy PEM, PKCS#1, SEC 1, RFC 8410 Ed/X keys, X.509 v3 all extensions, verbatim `tbsDer` preservation, PKCS#10 CSR round-trip.
  - `verify_host_store.sml`: RFC 9525 wildcards & IDN punycode (`xn--`), IPv4/IPv6 CIDR `NameConstraints`, multi-path cross-signed DAG path building, `pathLenConstraint` + self-issued exemption, EKU inheritance, critical unknown extension rejection, RFC 5280 policy mapping/inhibit/explicit policy, SPKI pinning.
  - `crl_ocsp_ct_p12_cms.sml`: CRL v2 + delta CRL, OCSP request/response/delegated responder/stapling, RFC 6962 SCT precertificate reconstruction & verification, PKCS#12 modern & legacy round-trips, CMS `SignedData`/`.p7b`/`EnvelopedData`, RFC 3161 TSA.
  - `props.sml`: QuickCheck properties for RFC 4514 DN round-trip, hostname/wildcard invariants, `X509Builder` → `PkiVerify` soundness & mutation rejection.

### 2. 16 MiB Fixed-Heap Adversarial Bomb Proof (`pki/@bomb-bound`)
`tests/runner/pki-bomb-bound.sml` runs inside `bin/runevm --heap-size 16777216 --heap-limit 16777216`, proving all 10 adversarial guards plus loading/indexing the full 112-root Mozilla CA bundle inside 16 MiB:
1. 20-way exponential cross-signed DAG path-building bomb (`maxPathBuilds`).
2. Self-referential intermediate certificate cycle (A signed by B, B signed by A).
3. Giant 65536-bit RSA modulus DoS (`maxRsaBits = 8192`).
4. 1000 SANs × 1000 `NameConstraints` quadratic blowup (`maxNameConstraintChecks`).
5. Deeply nested ASN.1 DER bomb inside certificate / PKCS#12.
6. PBKDF2 `999,999,999` iterations & scrypt `N = 2^28` & Argon2id `4 GiB` KDF DoS in untrusted PKCS#8 / PKCS#12.
7. Outer `Certificate.signatureAlgorithm` ≠ `TBSCertificate.signature` algorithm-substitution attack.
8. Bleichenbacher `e = 3` unpadded/garbage-trailing RSA PKCS#1 v1.5 signature forgery.
9. Degenerate ECDSA (`r = 0`, `s = 0`, non-canonical DER), non-canonical Ed25519 ($S \ge L$), and low-order X25519 all-zero shared secret.
10. Full 112-root `/etc/ssl/certs/ca-certificates.crt` parse, self-signature verification, and `PkiTrustStore` indexing inside 16 MiB!

### 3. Six-Tier Conformance Runner (`bin/rune-external pkiconf`)
`tests/runner/pkiconf.sml` wired into `tests/runner/external-main.sml` and `Makefile`:

| Tier | Mode / Flag | Oracle / Corpus | What It Proves |
|---|---|---|---|
| **1. Offline Golden** | `--no-oracle` | 60+ embedded NIST/RFC crypto KATs + PKIX/WebPKI/CRL/OCSP/PKCS#12/CMS/CT/TSA golden tests | Zero-external-tool baseline determinism |
| **2. Live Mozilla CA Bundle** | default (`/etc/ssl/certs/ca-certificates.crt`) | 112 real-world root CA certificates + cross-check with `openssl x509` | Real-world WebPKI parser compatibility, self-signature verification, SPKI/subject hash parity |
| **3. Live OpenSSL 3.0.13 & Go 1.22.2 Differential** | default / `--require-oracles` | 40+ generated chains, CRLs, OCSP responses, CSRs, PKCS#12 bundles (modern + legacy), CMS `SignedData`, RFC 3161 TSAs | Bidirectional creation/verification interop and 100% WebPKI verdict agreement across Rune, OpenSSL 3, and Go `crypto/x509` |
| **4. Project Wycheproof** | `--wycheproof-dir DIR` | Google's JSON Wycheproof crypto vectors (AES-GCM, ChaCha20-Poly1305, AES-KW, HKDF, ECDSA, Ed25519/448, X25519/448, RSA PKCS#1/PSS/OAEP) | Cryptographic attack & edge-case resilience |
| **5. C2SP `x509-limbo`** | `--limbo-json PATH` | Modern WebPKI `limbo.json` testcases | CA/B Forum WebPKI edge-case parity with rustls/Go/OpenSSL |
| **6. NIST PKITS** | `--pkits-dir DIR` | Classic 400+ NIST PKITS RFC 5280 DER certs & CRLs | Complete RFC 5280 §6 path validation, policy graph, NameConstraints, and CRL/delta-CRL conformance |

### 4. Standalone Examples & `-O2 --count` Benchmarks
- `examples/crypto/`: `aead_and_kdf_vault`, `key_exchange_and_signatures` (`RuneOnly`).
- `examples/pki/`: `inspect_system_ca_bundle`, `mini_ca_and_tls_chain`, `pkcs12_cms_and_timestamp`, `verify_chain_and_ocsp_staple` (`RuneOnly`).
- `tests/lib/crypto/bench.sml` & `tests/lib/pki/bench.sml`: deterministic `-O2 --count` instruction/allocation baselines for AES-256-GCM (64 KiB), ChaCha20-Poly1305 (64 KiB), X25519, Ed25519, P-256 ECDSA, RSA-2048 PSS, and full 3-cert X.509 WebPKI chain verification.

---

## Integration & Verification Checklist (`M14`)

1. `lib/basis/runtime_sig.sml`, `tests/basis/runtime{,_sig}.sml`, and `docs/language.md` (`basis.runtime` row) updated for `Runtime.randomBytes`.
2. `lib/digest` changes verified across all 6 native SML hosts via `make plans` and `make test-lib-hosts` (`lib-hosts/*/digest.digest`), with updated `.plan` files committed.
3. `lib/crypto` and `lib/pki` wired into `Makefile` (`REPL_LIBS`, `--library-docs`, `--library-page`, `bin/rune-external`), `tests/runner/tools.sml` (`libDeps`, `replLibs`, `pki/@bomb-bound`), `tests/runner/exampleprojects.sml`, `tests/runner/external-main.sml` (`pkiconf`), and `AGENTS.md` (`RuneOnly` list).
4. All refactored callers (`lib/archive`, `lib/zip`, `lib/7z`, `lib/opc`, `lib/ooxml`, `lib/odf`, `lib/xmldsig`) pass their full unit/property/conformance tests with zero regressions.
5. `make docs && make check-docs` passes cleanly (12/12) with zero stale or undocumented signatures across `basis`, `digest`, `archive`, `zip`, `7z`, `opc`, `odf`, `xmldsig`, `crypto`, and `pki`.
6. `bin/rune-external pkiconf --require-oracles` passes all live tiers (Offline Golden, 112-root Mozilla CA bundle, OpenSSL 3.0.13 & Go 1.22.2 differential parity).
