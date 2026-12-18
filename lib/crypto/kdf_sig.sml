(* Key Derivation Functions: RFC 9106 Argon2 (Argon2id/Argon2i/Argon2d) and
   RFC 7914 scrypt.

   Area: Cryptography and digests *)
signature KDF =
sig
  (* RFC 9106 Argon2 variant. *)
  datatype argon2_variant = Argon2d | Argon2i | Argon2id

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

     Raises: `CryptoError.CryptoError` (`"KDF-LIMIT"` or `"KDF-PARAM"`) if limits are exceeded or parameters are invalid. *)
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

     Raises: `CryptoError.CryptoError` (`"KDF-LIMIT"` or `"KDF-PARAM"`) if `n`, `r`, `p` are invalid or exceed `limits`. *)
  val scrypt : kdf_limits -> {
    password : Word8Vector.vector,
    salt : Word8Vector.vector,
    n : int,
    r : int,
    p : int,
    dkLen : int
  } -> Word8Vector.vector
end
