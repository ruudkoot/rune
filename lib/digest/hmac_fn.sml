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

(* HmacSha256: HMAC-SHA-256, the code RFC 4231's vectors check.

   Implements: HMAC *)
structure HmacSha256 = HmacFn (structure Hash = Sha256)

(* HmacMd5: HMAC-MD5, the code RFC 2104 and RFC 2202's vectors check.

   Implements: HMAC *)
structure HmacMd5 = HmacFn (structure Hash = Md5)
