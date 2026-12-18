(* Cryptographic hash algorithm identifiers shared across RSA, ECDSA, and KDFs.

   Area: Cryptography and digests *)
signature CRYPTO_HASH =
sig
  (* Supported cryptographic hash algorithms. *)
  datatype alg =
      Sha1   (* SHA-1 (160-bit, legacy). *)
    | Sha224 (* SHA-224 (224-bit). *)
    | Sha256 (* SHA-256 (256-bit). *)
    | Sha384 (* SHA-384 (384-bit). *)
    | Sha512 (* SHA-512 (512-bit). *)

  (* `digestSize a` returns the digest output size in bytes (`20`, `28`, `32`, `48`, or `64`).

     Example: `CryptoHash.digestSize CryptoHash.Sha256 = 32` *)
  val digestSize : alg -> int

  (* `blockSize a` returns the compression block size in bytes (`64` or `128`). *)
  val blockSize : alg -> int

  (* `digest (a, data)` computes the one-shot digest of `data` under `a`. *)
  val digest : alg * Word8Vector.vector -> Word8Vector.vector

  (* `hmac (a, {key, message})` computes the HMAC of `message` under `key` using `a`. *)
  val hmac : alg * {key : Word8Vector.vector, message : Word8Vector.vector} -> Word8Vector.vector
end
