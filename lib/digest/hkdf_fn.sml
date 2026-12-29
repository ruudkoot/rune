(* HkdfFn: RFC 5869 HMAC-based Extract-and-Expand Key Derivation Function;
   HkdfSha256, HkdfSha384, and HkdfSha512 instantiate it (docs/plans/lib/pki.md, M1).

   Implements: HKDF *)
functor HkdfFn (structure Hmac : HMAC) :> HKDF =
struct
  val hashLen = Hmac.size
  val emptyBytes : Word8Vector.vector = Word8Vector.fromList []
  val zeroSalt : Word8Vector.vector = Word8Vector.tabulate (hashLen, fn _ => 0w0)
  val ctrBytes : Word8Vector.vector vector =
    Vector.tabulate (256, fn i => Word8Vector.fromList [Word8.fromInt i])

  fun extract {salt : Word8Vector.vector, ikm : Word8Vector.vector} : Word8Vector.vector =
    let
      val key =
        if Word8Vector.length salt = 0 then zeroSalt
        else salt
    in
      Hmac.mac {key = key, message = ikm}
    end

  fun expand {prk : Word8Vector.vector, info : Word8Vector.vector, length : int} : Word8Vector.vector =
    if length < 0 orelse length > 255 * hashLen then raise Size
    else if length = 0 then emptyBytes
    else
      let
        val baseSt = Hmac.init prk
        val n = (length - 1) div hashLen + 1
        val out = Word8Array.array (length, 0w0)
        fun copyInto (src : Word8Vector.vector, dstOff : int, count : int) =
          let
            fun cp j =
              if j = count then ()
              else (Word8Array.update (out, dstOff + j, Word8Vector.sub (src, j)); cp (j + 1))
          in
            cp 0
          end
        fun go (i, prevT, outOff) =
          let
            val st1 = Hmac.update (baseSt, prevT)
            val st2 = Hmac.update (st1, info)
            val t = Hmac.finish (Hmac.update (st2, Vector.sub (ctrBytes, i)))
            val take = Int.min (hashLen, length - outOff)
            val () = copyInto (t, outOff, take)
          in
            if i = n then ()
            else go (i + 1, t, outOff + hashLen)
          end
        val () = go (1, emptyBytes, 0)
      in
        Word8Array.vector out
      end

  fun derive {salt, ikm, info, length} =
    expand {prk = extract {salt = salt, ikm = ikm}, info = info, length = length}
end

(* HkdfSha256: RFC 5869 HKDF over HMAC-SHA-256.

   Implements: HKDF *)
structure HkdfSha256 = HkdfFn (structure Hmac = HmacSha256)

(* HkdfSha384: RFC 5869 HKDF over HMAC-SHA-384.

   Implements: HKDF *)
structure HkdfSha384 = HkdfFn (structure Hmac = HmacSha384)

(* HkdfSha512: RFC 5869 HKDF over HMAC-SHA-512.

   Implements: HKDF *)
structure HkdfSha512 = HkdfFn (structure Hmac = HmacSha512)
