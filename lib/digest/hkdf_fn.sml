(* HkdfFn: RFC 5869 HMAC-based Extract-and-Expand Key Derivation Function;
   HkdfSha256, HkdfSha384, and HkdfSha512 instantiate it (docs/plans/lib/pki.md, M1).

   Implements: HKDF *)
functor HkdfFn (structure Hmac : HMAC) :> HKDF =
struct
  val hashLen = Hmac.size

  fun extract {salt : Word8Vector.vector, ikm : Word8Vector.vector} : Word8Vector.vector =
    let
      val key =
        if Word8Vector.length salt = 0 then Word8Vector.tabulate (hashLen, fn _ => 0w0)
        else salt
    in
      Hmac.mac {key = key, message = ikm}
    end

  fun expand {prk : Word8Vector.vector, info : Word8Vector.vector, length : int} : Word8Vector.vector =
    if length < 0 orelse length > 255 * hashLen then raise Size
    else if length = 0 then Word8Vector.fromList []
    else
      let
        val baseSt = Hmac.init prk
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
              val st1 = Hmac.update (baseSt, prevT)
              val st2 = Hmac.update (st1, info)
              val t = Hmac.finish (Hmac.update (st2, Word8Vector.fromList [Word8.fromInt i]))
            in
              go (i + 1, t, t :: accRev)
            end
      in
        go (1, Word8Vector.fromList [], [])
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
