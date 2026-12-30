(* HmacFn: HMAC over a hash function; HmacSha256 and HmacMd5 instantiate it.

   Implements: HMAC *)
functor HmacFn (structure Hash : DIGEST) :> HMAC =
struct
  type context = {inner : Hash.context, opadCtx : Hash.context}

  val size = Hash.size

  fun init (key : Word8Vector.vector) : context =
    let
      val key' =
        if Word8Vector.length key > Hash.blockSize then Hash.digest key
        else key
      val kLen = Word8Vector.length key'
      val ipad = Word8Vector.tabulate (Hash.blockSize, fn i =>
        Word8.xorb (if i < kLen then Word8Vector.sub (key', i) else 0w0, 0wx36))
      val opad = Word8Vector.tabulate (Hash.blockSize, fn i =>
        Word8.xorb (if i < kLen then Word8Vector.sub (key', i) else 0w0, 0wx5c))
    in
      {inner = Hash.update (Hash.empty, ipad),
       opadCtx = Hash.update (Hash.empty, opad)}
    end

  fun update ({inner, opadCtx} : context, v : Word8Vector.vector) : context =
    {inner = Hash.update (inner, v), opadCtx = opadCtx}

  fun updateSlice ({inner, opadCtx} : context, sl : Word8VectorSlice.slice) : context =
    {inner = Hash.updateSlice (inner, sl), opadCtx = opadCtx}

  fun updateString ({inner, opadCtx} : context, s : string) : context =
    {inner = Hash.updateString (inner, s), opadCtx = opadCtx}

  fun finish ({inner, opadCtx} : context) : Word8Vector.vector =
    Hash.finish (Hash.update (opadCtx, Hash.finish inner))

  fun finishHex ({inner, opadCtx} : context) : string =
    Hash.finishHex (Hash.update (opadCtx, Hash.finish inner))

  fun mac {key, message} = finish (update (init key, message))

  fun macParts {key, parts} =
    finish (foldl (fn (p, st) => update (st, p)) (init key) parts)

  fun macHex {key, message} = finishHex (update (init key, message))

  fun macString {key, message} =
    mac {key = Byte.stringToBytes key, message = Byte.stringToBytes message}

  fun verify {key, message, tag} =
    ConstantTime.equalBytes (mac {key = key, message = message}, tag)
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
