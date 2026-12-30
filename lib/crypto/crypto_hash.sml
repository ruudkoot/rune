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
      Sha1   => Sha1.digest data
    | Sha224 => Sha224.digest data
    | Sha256 => Sha256.digest data
    | Sha384 => Sha384.digest data
    | Sha512 => Sha512.digest data

  fun hmac (a : alg, {key : Word8Vector.vector, message : Word8Vector.vector}) : Word8Vector.vector =
    case a of
      Sha1   => HmacSha1.mac {key = key, message = message}
    | Sha224 => HmacSha224.mac {key = key, message = message}
    | Sha256 => HmacSha256.mac {key = key, message = message}
    | Sha384 => HmacSha384.mac {key = key, message = message}
    | Sha512 => HmacSha512.mac {key = key, message = message}

  fun hmacParts (a : alg, {key : Word8Vector.vector, parts : Word8Vector.vector list}) : Word8Vector.vector =
    case a of
      Sha1   => HmacSha1.macParts {key = key, parts = parts}
    | Sha224 => HmacSha224.macParts {key = key, parts = parts}
    | Sha256 => HmacSha256.macParts {key = key, parts = parts}
    | Sha384 => HmacSha384.macParts {key = key, parts = parts}
    | Sha512 => HmacSha512.macParts {key = key, parts = parts}

  val emptyBytes = Word8Vector.fromList []

  fun hkdfExtract {hash : alg, salt : Word8Vector.vector, ikm : Word8Vector.vector} : Word8Vector.vector =
    let
      val key =
        if Word8Vector.length salt = 0 then Word8Vector.tabulate (digestSize hash, fn _ => 0w0)
        else salt
    in
      hmac (hash, {key = key, message = ikm})
    end

  fun hkdfExpand {hash : alg, prk : Word8Vector.vector, info : Word8Vector.vector, length : int} : Word8Vector.vector =
    if length < 0 then raise Size
    else if length = 0 then emptyBytes
    else
      let
        val hLen = digestSize hash
        val () = if length > 255 * hLen then raise Size else ()
        fun loop (counter : int, prev : Word8Vector.vector, acc : Word8Vector.vector list, rem : int) =
          if rem <= 0 then
            let val all = Word8Vector.concat (List.rev acc)
            in Word8VectorSlice.vector (Word8VectorSlice.slice (all, 0, SOME length)) end
          else
            let
              val t = hmacParts (hash, {key = prk, parts = [prev, info, Word8Vector.fromList [Word8.fromInt counter]]})
            in
              loop (counter + 1, t, t :: acc, rem - hLen)
            end
      in
        loop (1, emptyBytes, [], length)
      end

  fun tls13ExpandLabel {hash : alg, secret : Word8Vector.vector, label : string, context : Word8Vector.vector, length : int} : Word8Vector.vector =
    if length < 0 orelse length > 65535 then raise Size
    else
      let
        val fullLabel = Byte.stringToBytes ("tls13 " ^ label)
        val lLen = Word8Vector.length fullLabel
        val cLen = Word8Vector.length context
      in
        if lLen < 7 orelse lLen > 255 orelse cLen > 255 then raise Size
        else
          let
            val info = Word8Vector.concat [
              Word8Vector.fromList [
                Word8.fromInt ((length div 256) mod 256),
                Word8.fromInt (length mod 256),
                Word8.fromInt lLen
              ],
              fullLabel,
              Word8Vector.fromList [Word8.fromInt cLen],
              context
            ]
          in
            hkdfExpand {hash = hash, prk = secret, info = info, length = length}
          end
      end
end
