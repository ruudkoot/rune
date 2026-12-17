(* Full RFC 8017 (PKCS#1 v2.2) RSA cryptography: key generation with CRT
   parameters, CRT-accelerated private operations with blinding, strict
   RSASSA-PKCS1-v1_5, RSASSA-PSS (MGF1), RSAES-OAEP, and RSAES-PKCS1-v1_5.

   Area: Cryptography *)
signature RSA =
sig
  (* Raised on invalid RSA keys, unsupported parameters, or encryption/decryption failure. *)
  exception RsaError of {code : string, message : string}

  (* Hash algorithms supported by RSA PKCS#1 v1.5, PSS/MGF1, and OAEP. *)
  datatype hash_alg = Sha1 | Sha224 | Sha256 | Sha384 | Sha512

  (* RSA public key `(n, e)`. *)
  type public_key = {
    n : IntInf.int,
    e : IntInf.int
  }

  (* RSA private key with optional precomputed CRT parameters (`p, q, dP, dQ, qInv`). *)
  type private_key = {
    n : IntInf.int,
    e : IntInf.int,
    d : IntInf.int,
    p : IntInf.int option,
    q : IntInf.int option,
    dP : IntInf.int option,
    dQ : IntInf.int option,
    qInv : IntInf.int option
  }

  (* `publicOf priv` projects the public key `(n, e)` from `priv`. *)
  val publicOf : private_key -> public_key

  (* `keyBits pub` returns the bit length of modulus `n`. *)
  val keyBits : public_key -> int

  (* `validatePublicKey {minBits, maxBits} pub` validates modulus parity, exponent `e >= 3` odd, and bit bounds. *)
  val validatePublicKey : {minBits : int, maxBits : int} -> public_key -> bool

  (* `validatePrivateKey priv` checks algebraic consistency of `priv` (and CRT components if present). *)
  val validatePrivateKey : private_key -> bool

  (* `fromCrt {n, e, d, p, q}` builds a `private_key` automatically computing `dP`, `dQ`, and `qInv`. *)
  val fromCrt : {n : IntInf.int, e : IntInf.int, d : IntInf.int, p : IntInf.int, q : IntInf.int} -> private_key

  (* `generateKey rng {bits, e}` generates a random RSA keypair (`bits >= 512`, `e >= 3` odd, typically `65537`) with full CRT parameters. *)
  val generateKey : CryptoRandom.source -> {bits : int, e : IntInf.int} -> private_key

  (* ---- RSASSA-PKCS1-v1_5 (RFC 8017 section 8.2) ---- *)

  (* `signPkcs1v15 rng {key, hash, message}` produces an RSASSA-PKCS1-v1_5 signature using CRT blinding. *)
  val signPkcs1v15 : CryptoRandom.source -> {key : private_key, hash : hash_alg, message : Word8Vector.vector} -> Word8Vector.vector

  (* `verifyPkcs1v15 spec` strictly verifies an RSASSA-PKCS1-v1_5 signature (exact DER `DigestInfo`, immune to Bleichenbacher forgery). *)
  val verifyPkcs1v15 : {key : public_key, hash : hash_alg, message : Word8Vector.vector, sigBytes : Word8Vector.vector} -> bool

  (* ---- RSASSA-PSS (RFC 8017 section 8.1, mandatory for TLS 1.3) ---- *)

  (* `signPss rng {key, hash, mgfHash, saltLen, message}` produces an RSASSA-PSS signature. *)
  val signPss : CryptoRandom.source -> {
    key : private_key,
    hash : hash_alg,
    mgfHash : hash_alg,
    saltLen : int,
    message : Word8Vector.vector
  } -> Word8Vector.vector

  (* `verifyPss spec` verifies an RSASSA-PSS signature (`saltLen = NONE` auto-detects per RFC 8017; `SOME k` requires exact salt length `k`). *)
  val verifyPss : {
    key : public_key,
    hash : hash_alg,
    mgfHash : hash_alg,
    saltLen : int option,
    message : Word8Vector.vector,
    sigBytes : Word8Vector.vector
  } -> bool

  (* ---- RSAES-OAEP & RSAES-PKCS1-v1_5 (RFC 8017 section 7) ---- *)

  (* `encryptOaep rng {key, hash, mgfHash, label, plaintext}` encrypts under RFC 8017 section 7.1 RSAES-OAEP. *)
  val encryptOaep : CryptoRandom.source -> {
    key : public_key,
    hash : hash_alg,
    mgfHash : hash_alg,
    label : Word8Vector.vector,
    plaintext : Word8Vector.vector
  } -> Word8Vector.vector

  (* `decryptOaep rng {key, hash, mgfHash, label, ciphertext}` decrypts RSAES-OAEP ciphertext, returning `NONE` on invalid padding. *)
  val decryptOaep : CryptoRandom.source -> {
    key : private_key,
    hash : hash_alg,
    mgfHash : hash_alg,
    label : Word8Vector.vector,
    ciphertext : Word8Vector.vector
  } -> Word8Vector.vector option

  (* `encryptPkcs1v15 rng {key, plaintext}` encrypts under RFC 8017 section 7.2 RSAES-PKCS1-v1_5. *)
  val encryptPkcs1v15 : CryptoRandom.source -> {key : public_key, plaintext : Word8Vector.vector} -> Word8Vector.vector

  (* `decryptPkcs1v15 rng {key, ciphertext}` decrypts RSAES-PKCS1-v1_5 ciphertext with CRT blinding and constant-time padding validation. *)
  val decryptPkcs1v15 : CryptoRandom.source -> {key : private_key, ciphertext : Word8Vector.vector} -> Word8Vector.vector option
end
