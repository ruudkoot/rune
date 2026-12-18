# Cryptographic Primitives

<!-- Area: Cryptography and digests -->

Pure Standard ML '97 cryptographic primitives built over `lib/digest`,
`lib/binary`, and `Runtime.randomBytes`: fail-closed OS CSPRNG and NIST SP
800-90A `HMAC_DRBG` (`CryptoRandom`), accelerated FIPS 197 AES-128/192/256 with
ECB/CBC/CTR/GCM/CCM/KW (`Aes`), RFC 8439 ChaCha20-Poly1305 and XChaCha20
(`ChaCha20`), the unified 5-suite TLS 1.3 AEAD facade (`CryptoAead`), key
derivation functions for Argon2id/i/d, scrypt, PKCS#12, TLS 1.2 PRF, and
TLS 1.3 `HKDF-Expand-Label` (`Kdf`), quarantined legacy ciphers for historical
PKCS#12/ODF interop (`LegacyCipher`), arbitrary-precision modular arithmetic
and primality (`BigIntCrypto`), RFC 8017 RSA keygen/PKCS#1v1.5/PSS/OAEP
(`Rsa`), and elliptic curves & Diffie-Hellman (`Ec`: Jacobian P-256/P-384/
P-521/secp256k1 ECDSA & ECDH, X25519/X448, Ed25519/Ed448, and RFC 7919 FFDHE).
