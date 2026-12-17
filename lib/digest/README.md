# Digests

<!-- Area: Digests -->

Streaming cryptographic digests (SHA-1, SHA-224, SHA-256, SHA-384, SHA-512 of
FIPS 180-4; SHA3-224, SHA3-256, SHA3-384, SHA3-512, SHAKE128, and SHAKE256 of
FIPS 202; BLAKE2b and BLAKE2s of RFC 7693; and MD5 of RFC 1321), HMAC
(`HmacFn` and instantiations), PBKDF2 (`Pbkdf2Fn` and instantiations), HKDF
(`HkdfFn`, `HkdfSha256`, `HkdfSha384`, `HkdfSha512`), constant-time byte
comparison and selection (`ConstantTime`), portable 32/64-bit FNV-1a
(`Fnv1a`), and MurmurHash2 (`Murmur2`). Hexadecimal encoding lives in
`lib/binary`.
