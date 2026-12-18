(* HmacFn: HMAC over a hash function; HmacSha256 and HmacMd5 instantiate it.

   Implements: HMAC *)
functor HmacFn (structure Hash : DIGEST) :> HMAC =
struct
  type state = {inner : Hash.context, opadCtx : Hash.context}

  val size = Hash.size

  fun init (key : Word8Vector.vector) : state =
    let
      val key' =
        if Word8Vector.length key > Hash.blockSize then Hash.digestBytes key
        else key
      val kLen = Word8Vector.length key'
      val ipad = Word8Vector.tabulate (Hash.blockSize, fn i =>
        Word8.xorb (if i < kLen then Word8Vector.sub (key', i) else 0w0, 0wx36))
      val opad = Word8Vector.tabulate (Hash.blockSize, fn i =>
        Word8.xorb (if i < kLen then Word8Vector.sub (key', i) else 0w0, 0wx5c))
    in
      {inner = Hash.updateBytes (Hash.empty, ipad),
       opadCtx = Hash.updateBytes (Hash.empty, opad)}
    end

  fun updateSlice ({inner, opadCtx} : state, sl : Word8VectorSlice.slice) : state =
    {inner = Hash.updateSlice (inner, sl), opadCtx = opadCtx}

  fun update ({inner, opadCtx} : state, v : Word8Vector.vector) : state =
    {inner = Hash.updateBytes (inner, v), opadCtx = opadCtx}

  fun finish ({inner, opadCtx} : state) : Word8Vector.vector =
    Hash.finishBytes (Hash.updateBytes (opadCtx, Hash.finishBytes inner))

  fun mac {key, message} = finish (update (init key, message))

  fun macParts {key, parts} =
    finish (foldl (fn (p, st) => update (st, p)) (init key) parts)

  fun macString {key, message} =
    Byte.bytesToString (mac {key = Byte.stringToBytes key, message = Byte.stringToBytes message})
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
