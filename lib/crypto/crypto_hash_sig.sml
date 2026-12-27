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

  (* `hkdfExtract {hash, salt, ikm}` computes the RFC 5869 HKDF-Extract pseudorandom key from `salt` and `ikm` under `hash`.

     Example: `Word8Vector.length (CryptoHash.hkdfExtract {hash = CryptoHash.Sha256, salt = Word8Vector.fromList [], ikm = Byte.stringToBytes "ikm"}) = 32` *)
  val hkdfExtract : {hash : alg, salt : Word8Vector.vector, ikm : Word8Vector.vector} -> Word8Vector.vector

  (* `hkdfExpand {hash, prk, info, length}` expands `prk` to `length` bytes per RFC 5869 HKDF-Expand.

     Raises: `Size` if `length < 0` or `length > 255 * digestSize hash`. *)
  val hkdfExpand : {hash : alg, prk : Word8Vector.vector, info : Word8Vector.vector, length : int} -> Word8Vector.vector

  (* `tls13ExpandLabel {hash, secret, label, context, length}` computes RFC 8446 section 7.1 HKDF-Expand-Label.

     Raises: `Size` if `length < 0`, `length > 65535`, `length > 255 * digestSize hash`, `label` is empty, `"tls13 " ^ label` exceeds 255 bytes, or `context` exceeds 255 bytes. *)
  val tls13ExpandLabel : {hash : alg, secret : Word8Vector.vector, label : string, context : Word8Vector.vector, length : int} -> Word8Vector.vector
end
