# Digests

<!-- Area: Cryptography and digests -->

Streaming cryptographic digests (SHA-1, SHA-224, SHA-256, SHA-384, SHA-512 of
FIPS 180-4; SHA3-224, SHA3-256, SHA3-384, SHA3-512, SHAKE128, and SHAKE256 of
FIPS 202; BLAKE2b and BLAKE2s of RFC 7693; and MD5 of RFC 1321), HMAC
(`HmacFn` and instantiations), PBKDF2 (`Pbkdf2Fn` and instantiations), HKDF
(`HkdfFn`, `HkdfSha256`, `HkdfSha384`, `HkdfSha512`), and constant-time byte
comparison and selection (`ConstantTime`). Non-cryptographic hashes live in
`lib/checksum` and hexadecimal encoding lives in `lib/binary`.
