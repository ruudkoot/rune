(* HmacFn: HMAC over a hash function; HmacSha256 and HmacMd5 instantiate it.

   Implements: HMAC *)
functor HmacFn (structure Hash : DIGEST) :> HMAC =
struct
  val size = Hash.size

  fun pad (key, byte) =
    let
      val key = if String.size key > Hash.blockSize then Hash.digest key else key
      val key = key ^ CharVector.tabulate (Hash.blockSize - String.size key, fn _ => #"\000")
    in
      String.map (fn c => Char.chr (Word.toInt (Word.xorb (Word.fromInt (Char.ord c), byte)))) key
    end

  fun macParts {key, parts} =
    let
      val inner = Hash.finish (foldl (fn (p, c) => Hash.update (c, p)) (Hash.update (Hash.empty, pad (key, 0wx36))) parts)
    in
      Hash.finish (Hash.update (Hash.update (Hash.empty, pad (key, 0wx5c)), inner))
    end

  fun mac {key, message} = macParts {key = key, parts = [message]}

  val equal = ConstantTime.equal
end

(* HmacSha1: HMAC-SHA-1, the code RFC 2202's vectors check.

   Implements: HMAC *)
structure HmacSha1 = HmacFn (structure Hash = Sha1)

(* HmacSha224: HMAC-SHA-224.

   Implements: HMAC *)
structure HmacSha224 = HmacFn (structure Hash = Sha224)

(* HmacSha256: HMAC-SHA-256, the code RFC 4231's vectors check.

   Implements: HMAC *)
structure HmacSha256 = HmacFn (structure Hash = Sha256)

(* HmacSha384: HMAC-SHA-384, the code RFC 4231's vectors check.

   Implements: HMAC *)
structure HmacSha384 = HmacFn (structure Hash = Sha384)

(* HmacSha512: HMAC-SHA-512, the code RFC 4231's vectors check.

   Implements: HMAC *)
structure HmacSha512 = HmacFn (structure Hash = Sha512)

(* HmacSha3_256: HMAC-SHA3-256.

   Implements: HMAC *)
structure HmacSha3_256 = HmacFn (structure Hash = Sha3_256)

(* HmacSha3_512: HMAC-SHA3-512.

   Implements: HMAC *)
structure HmacSha3_512 = HmacFn (structure Hash = Sha3_512)

(* HmacMd5: HMAC-MD5, the code RFC 2104 and RFC 2202's vectors check.

   Implements: HMAC *)
structure HmacMd5 = HmacFn (structure Hash = Md5)
