(* HkdfFn: RFC 5869 HMAC-based Extract-and-Expand Key Derivation Function;
   HkdfSha256, HkdfSha384, and HkdfSha512 instantiate it (docs/plans/lib/pki.md, M1).

   Implements: HKDF *)
functor HkdfFn (structure Hmac : HMAC) :> HKDF =
struct
  val hashLen = Hmac.size

  fun extract {salt : Word8Vector.vector, ikm : Word8Vector.vector} : Word8Vector.vector =
    let
      val keyStr =
        if Word8Vector.length salt = 0 then CharVector.tabulate (hashLen, fn _ => #"\000")
        else Byte.bytesToString salt
    in
      Byte.stringToBytes (Hmac.mac {key = keyStr, message = Byte.bytesToString ikm})
    end

  fun expand {prk : Word8Vector.vector, info : Word8Vector.vector, length : int} : Word8Vector.vector =
    if length < 0 orelse length > 255 * hashLen then raise Size
    else if length = 0 then Word8Vector.fromList []
    else
      let
        val prkStr = Byte.bytesToString prk
        val infoStr = Byte.bytesToString info
        val n = (length + hashLen - 1) div hashLen
        fun go (i, prevT, accRev) =
          if i > n then
            let val full = Word8Vector.concat (List.rev accRev)
            in
              if Word8Vector.length full = length then full
              else Word8VectorSlice.vector (Word8VectorSlice.slice (full, 0, SOME length))
            end
          else
            let
              val t = Hmac.macParts {key = prkStr, parts = [prevT, infoStr, String.str (Char.chr i)]}
            in
              go (i + 1, t, Byte.stringToBytes t :: accRev)
            end
      in
        go (1, "", [])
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
