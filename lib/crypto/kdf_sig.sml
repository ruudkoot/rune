(* Key Derivation Functions: RFC 9106 Argon2 (Argon2id/Argon2i/Argon2d),
   RFC 7914 scrypt, RFC 7292 PKCS#12 KDF, RFC 5246 TLS 1.2 PRF, and RFC 8446
   TLS 1.3 `HKDF-Expand-Label` / `Derive-Secret`.

   Area: Cryptography *)
signature KDF =
sig
  (* Raised on invalid parameters or exceeded DoS limits. *)
  exception KdfError of {code : string, message : string}

  (* RFC 9106 Argon2 variant. *)
  datatype argon2_variant = Argon2d | Argon2i | Argon2id

  (* Hash algorithms supported by PKCS#12 KDF, TLS 1.2 PRF, and TLS 1.3 HKDF. *)
  datatype kdf_hash = KdfSha1 | KdfSha256 | KdfSha384 | KdfSha512

  (* RFC 7292 Appendix B PKCS#12 derivation purpose byte. *)
  datatype pkcs12_id = Pkcs12Key | Pkcs12Iv | Pkcs12Mac

  (* Resource caps protecting against KDF CPU and RAM denial-of-service attacks. *)
  type kdf_limits = {
    maxArgon2MemoryKiB : int,
    maxArgon2Iterations : int,
    maxArgon2Lanes : int,
    maxScryptN : int,
    maxScryptR : int,
    maxScryptP : int
  }

  (* Default safe KDF limits (`256 MiB` Argon2, `N <= 1048576` scrypt).

     Example: `#maxArgon2MemoryKiB Kdf.defaultLimits = 262144` *)
  val defaultLimits : kdf_limits

  (* `argon2 limits spec` derives `dkLen` bytes under RFC 9106 Argon2d/i/id over `lib/digest` `Blake2b`.

     Raises: `KdfError` (`"KDF-LIMIT"` or `"KDF-PARAM"`) if limits are exceeded or parameters are invalid. *)
  val argon2 : kdf_limits -> {
    variant : argon2_variant,
    password : Word8Vector.vector,
    salt : Word8Vector.vector,
    secret : Word8Vector.vector,
    associatedData : Word8Vector.vector,
    iterations : int,
    memoryKiB : int,
    lanes : int,
    dkLen : int
  } -> Word8Vector.vector

  (* `argon2id limits spec` derives `dkLen` bytes under RFC 9106 Argon2id with empty secret and associated data.

     Example: `Word8Vector.length (Kdf.argon2id Kdf.defaultLimits {password = Byte.stringToBytes "pw", salt = Byte.stringToBytes "12345678", iterations = 1, memoryKiB = 32, lanes = 1, dkLen = 32}) = 32` *)
  val argon2id : kdf_limits -> {
    password : Word8Vector.vector,
    salt : Word8Vector.vector,
    iterations : int,
    memoryKiB : int,
    lanes : int,
    dkLen : int
  } -> Word8Vector.vector

  (* `scrypt limits {password, salt, n, r, p, dkLen}` derives `dkLen` bytes under RFC 7914 scrypt (`n` a power of two `>= 2`).

     Raises: `KdfError` (`"KDF-LIMIT"` or `"KDF-PARAM"`) if `n`, `r`, `p` are invalid or exceed `limits`. *)
  val scrypt : kdf_limits -> {
    password : Word8Vector.vector,
    salt : Word8Vector.vector,
    n : int,
    r : int,
    p : int,
    dkLen : int
  } -> Word8Vector.vector

  (* `pkcs12Derive {hash, password, salt, iterations, id, dkLen}` derives key/IV/MAC material per RFC 7292 Appendix B. *)
  val pkcs12Derive : {
    hash : kdf_hash,
    password : string,
    salt : Word8Vector.vector,
    iterations : int,
    id : pkcs12_id,
    dkLen : int
  } -> Word8Vector.vector

  (* `tls12Prf {hash, secret, label, seed, length}` computes the RFC 5246 section 5 TLS 1.2 PRF (`P_SHA256`/`P_SHA384`/`P_SHA512`). *)
  val tls12Prf : {
    hash : kdf_hash,
    secret : Word8Vector.vector,
    label : string,
    seed : Word8Vector.vector,
    length : int
  } -> Word8Vector.vector

  (* `tls13Extract {hash, salt, ikm}` computes RFC 8446 section 7.1 `HKDF-Extract(salt, ikm)` under `hash`. *)
  val tls13Extract : {
    hash : kdf_hash,
    salt : Word8Vector.vector,
    ikm : Word8Vector.vector
  } -> Word8Vector.vector

  (* `tls13ExpandLabel {hash, secret, label, context, length}` computes RFC 8446 section 7.1 `HKDF-Expand-Label` (automatically prepending `"tls13 "`). *)
  val tls13ExpandLabel : {
    hash : kdf_hash,
    secret : Word8Vector.vector,
    label : string,
    context : Word8Vector.vector,
    length : int
  } -> Word8Vector.vector

  (* `tls13DeriveSecret {hash, secret, label, transcriptHash}` computes RFC 8446 section 7.1 `Derive-Secret(Secret, Label, Messages)`. *)
  val tls13DeriveSecret : {
    hash : kdf_hash,
    secret : Word8Vector.vector,
    label : string,
    transcriptHash : Word8Vector.vector
  } -> Word8Vector.vector
end
