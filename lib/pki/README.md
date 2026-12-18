# Public Key Infrastructure

<!-- Area: Cryptography and digests -->

Pure Standard ML '97 Public Key Infrastructure (PKI) library built over
`lib/asn1`, `lib/crypto`, `lib/digest`, `lib/idna`, `lib/uri`, `lib/calendar`,
and `lib/pretty`: X.509 v1/v2/v3 certificates and all standard extensions
preserving verbatim wire `TBSCertificate` DER via `Asn1Doc.rawSlice`, PKCS#8 /
PKCS#1 / SEC 1 / RFC 8410 keys (encrypted & unencrypted), PKCS#10 CSRs, RFC 9525
hostname/wildcard/IDN/IP verification and RFC 5280 `NameConstraints`, indexed
`PkiTrustStore` with system CA discovery, dual **RFC 5280 PKIX** and **CA/B
Forum WebPKI** multi-path DAG chain verification, X.509 v2 CRLs & delta CRLs,
RFC 6960 OCSP & TLS stapling, RFC 6962 Certificate Transparency SCTs,
declarative `X509Builder`, RFC 7292 PKCS#12 keystores, RFC 5652 CMS / PKCS#7,
RFC 3161 timestamps, and TLS 1.3/1.2 verification entry points.
