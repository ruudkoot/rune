# Public Key Infrastructure

Pure Standard ML '97 Public Key Infrastructure (PKI) library built over
`lib/asn1`, `lib/crypto`, `lib/digest`, `lib/idna`, `lib/uri`, `lib/calendar`,
and `lib/pretty`: X.509 v1/v2/v3 certificates and all standard extensions
preserving verbatim wire `TBSCertificate` DER via `Asn1Doc.rawSlice`, PKCS\#8 /
PKCS\#1 / SEC 1 / RFC 8410 keys (encrypted &amp; unencrypted), PKCS\#10 CSRs, RFC 9525
hostname/wildcard/IDN/IP verification and RFC 5280 `NameConstraints`, indexed
[`PkiTrustStore`](str/PkiTrustStore.md) with system CA discovery, dual \*\*RFC 5280 PKIX\*\* and \*\*CA/B
Forum WebPKI\*\* multi-path DAG chain verification, X.509 v2 CRLs &amp; delta CRLs,
RFC 6960 OCSP &amp; TLS stapling, RFC 6962 Certificate Transparency SCTs,
declarative [`X509Builder`](str/X509Builder.md), RFC 7292 PKCS\#12 keystores, RFC 5652 CMS / PKCS\#7,
RFC 3161 timestamps, and TLS 1.3/1.2 verification entry points.

[How to read these pages](../conventions.md) &middot; [the structures](structures.md) &middot; [exceptions](exceptions.md) &middot; [what depends on what](depends.md) &middot; [what is documented](coverage.md) &middot; index: [a](index/a.md) [b](index/b.md) [c](index/c.md) [d](index/d.md) [e](index/e.md) [f](index/f.md) [g](index/g.md) [h](index/h.md) [i](index/i.md) [k](index/k.md) [l](index/l.md) [m](index/m.md) [n](index/n.md) [o](index/o.md) [p](index/p.md) [r](index/r.md) [s](index/s.md) [t](index/t.md) [u](index/u.md) [v](index/v.md) [w](index/w.md)

## Cryptography

| Signature |  |
| --- | --- |
| [`PKI`](sig/PKI.md) | Unified Public Key Infrastructure (`lib/pki`) facade providing one-shot TLS server/client verification entry points (for `lib/tls` and `lib/http`), identity bundle loading (PEM and PKCS\#12), and `Pretty.doc` inspection. |
| [`PKI_ALG`](sig/PKI_ALG.md) | PKIX `AlgorithmIdentifier` codecs for digest, signature, and PBE algorithms, plus exact 1-to-1 RFC 8446 TLS 1.3 `SignatureScheme` mappings. |
| [`PKI_CMS`](sig/PKI_CMS.md) | RFC 5652 Cryptographic Message Syntax (CMS / PKCS\#7): attached and detached `SignedData` signing and verification (with canonical DER `signedAttrs`), certs-only `.p7b` bundles, and `EnvelopedData` (RSA-OAEP/PKCS1v15 + AES). |
| [`PKI_CONFIG`](sig/PKI_CONFIG.md) | PKI parsing policies, resource and DoS limits, and structured error reporting. |
| [`PKI_CT`](sig/PKI_CT.md) | RFC 6962 Certificate Transparency (CT) Signed Certificate Timestamp (SCT) binary list parser, precertificate TBS reconstruction, and signature verification for X.509 embedded SCTs, TLS extension 18, and OCSP SCTs. |
| [`PKI_HOST`](sig/PKI_HOST.md) | RFC 9525 / RFC 6125 hostname, IDN (`lib/idna`), IPv4/IPv6 SAN matching and RFC 5280 section 4.2.1.10 `NameConstraints` enforcement. |
| [`PKI_KEY`](sig/PKI_KEY.md) | PKI asymmetric key codecs (SPKI, PKCS\#8 v1/v2, PKCS\#1, SEC 1, RFC 8410, PBES2 encrypted PKCS\#8, legacy OpenSSL encrypted PEM), JWK export, and unified signing/verification including TLS 1.3 `SignatureScheme` dispatch. |
| [`PKI_NAME`](sig/PKI_NAME.md) | RFC 5280 Distinguished Names (`Name` / `RDNSequence`), RFC 4514 string representation, RFC 4518 canonical matching, OpenSSL `X509_NAME_hash`, and all nine RFC 5280 `GeneralName` variants. |
| [`PKI_OID`](sig/PKI_OID.md) | Comprehensive PKIX / X.509 / PKCS / CMS / OCSP / CT / TSA Object Identifier registry built over `lib/asn1` `Asn1Oid`. |
| [`PKI_PKCS12`](sig/PKI_PKCS12.md) | RFC 7292 PKCS\#12 (`.p12` / `.pfx`) Personal Information Exchange keystore reader and writer supporting both modern OpenSSL 3 PBES2 + AES-256-CBC + HMAC-SHA256 and legacy 3DES-CBC / RC2-40-CBC + HMAC-SHA1. |
| [`PKI_TRUST_STORE`](sig/PKI_TRUST_STORE.md) | Indexed X.509 trust anchor store supporting multi-PEM bundles, OpenSSL hashed CA directories (`<8-hex-hash>.0`), and cross-platform system CA discovery (`SSL_CERT_FILE`, `SSL_CERT_DIR`, `/etc/ssl/certs/ca-certificates.crt`). |
| [`PKI_TSA`](sig/PKI_TSA.md) | RFC 3161 Time-Stamp Protocol (TSP / TSA): `TimeStampReq` builder, `TimeStampResp` and `TSTInfo` parser, and cryptographic timestamp token verification over [`PkiCms`](str/PkiCms.md). |
| [`PKI_VERIFY`](sig/PKI_VERIFY.md) | Dual X.509 certificate path builder and verifier supporting both strict CA/B Forum WebPKI (RFC 9525) and full RFC 5280 section 6 PKIX policy graph validation, with bounded multi-path DAG search, explicit `verifyTime`, `NameConstraints`, CRL/OCSP stapling, CT SCTs, and SPKI pinning. |
| [`X509`](sig/X509.md) | RFC 5280 X.509 v1/v2/v3 certificate parser, inspector, and signature verifier preserving exact verbatim `TBSCertificate` wire bytes via `Asn1Doc.rawSlice`. |
| [`X509_BUILDER`](sig/X509_BUILDER.md) | Declarative RFC 5280 / CA/B Forum WebPKI X.509 v3 certificate builder and mini-CA supporting Root CAs, Intermediate CAs, TLS Server &amp; mTLS Client certificates, OCSP Responders, and PKCS\#10 CSR signing. |
| [`X509_CRL`](sig/X509_CRL.md) | RFC 5280 section 5 X.509 v2 Certificate Revocation Lists (CRLs), delta CRL merging, reason codes, signature verification, and CRL issuance. |
| [`X509_CSR`](sig/X509_CSR.md) | RFC 2986 PKCS\#10 Certificate Signing Requests (CSRs) for TLS / ACME automation: DER/PEM parsing, Proof-of-Possession self-signature verification, `extensionRequest` extraction, and CSR creation. |
| [`X509_EXT`](sig/X509_EXT.md) | RFC 5280, CA/B Forum WebPKI, RFC 6962 (CT), and RFC 7633 (TLS Feature) X.509 v3 extension codecs. |
| [`X509_OCSP`](sig/X509_OCSP.md) | RFC 6960 / RFC 5019 Online Certificate Status Protocol (OCSP) request builder, response parser, responder verification, and TLS OCSP Stapling validator (transport-agnostic; zero socket/HTTP dependency). |

---

<sub>Generated by runedoc; do not edit.</sub>
