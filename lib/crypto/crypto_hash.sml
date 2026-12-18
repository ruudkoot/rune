(* CryptoHash: cryptographic hash algorithm identifiers and digest/HMAC dispatch.

   Implements: CRYPTO_HASH *)
structure CryptoHash :> CRYPTO_HASH =
struct
  datatype alg = Sha1 | Sha224 | Sha256 | Sha384 | Sha512

  fun digestSize Sha1 = 20
    | digestSize Sha224 = 28
    | digestSize Sha256 = 32
    | digestSize Sha384 = 48
    | digestSize Sha512 = 64

  fun blockSize Sha1 = 64
    | blockSize Sha224 = 64
    | blockSize Sha256 = 64
    | blockSize Sha384 = 128
    | blockSize Sha512 = 128

  fun digest (a : alg, data : Word8Vector.vector) : Word8Vector.vector =
    case a of
      Sha1   => Sha1.digestBytes data
    | Sha224 => Sha224.digestBytes data
    | Sha256 => Sha256.digestBytes data
    | Sha384 => Sha384.digestBytes data
    | Sha512 => Sha512.digestBytes data

  fun hmac (a : alg, {key : Word8Vector.vector, message : Word8Vector.vector}) : Word8Vector.vector =
    case a of
      Sha1   => HmacSha1.mac {key = key, message = message}
    | Sha224 => HmacSha224.mac {key = key, message = message}
    | Sha256 => HmacSha256.mac {key = key, message = message}
    | Sha384 => HmacSha384.mac {key = key, message = message}
    | Sha512 => HmacSha512.mac {key = key, message = message}
end
