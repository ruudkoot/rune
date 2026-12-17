(* Pbkdf2Fn: RFC 2898 / RFC 8018 PBKDF2 over any HMAC implementation;
   Pbkdf2Sha1, Pbkdf2Sha256, and Pbkdf2Sha512 instantiate it
   (docs/plans/lib/odf.md, M1).

   Implements: PBKDF2 *)
functor Pbkdf2Fn (structure Hmac : HMAC) :> PBKDF2 =
struct
  fun int32BEStr (n : int) : string =
    let
      val w = Word32.fromInt n
      fun b shift = Char.chr (Word32.toInt (Word32.andb (Word32.>> (w, shift), 0wxFF)))
    in
      String.implode [b 0w24, b 0w16, b 0w8, b 0w0]
    end

  fun derive {password, salt, iterations, dkLen} : Word8Vector.vector =
    if iterations <= 0 then
      raise Fail "PBKDF2 iterations must be positive"
    else if dkLen < 0 then
      raise Fail "PBKDF2 dkLen must be non-negative"
    else if dkLen = 0 then
      Word8Vector.fromList []
    else
      let
        val hLen = Hmac.size
        val pwStr = Byte.bytesToString password
        val saltStr = Byte.bytesToString salt
        val numBlocks = (dkLen + hLen - 1) div hLen
        val acc = Word8Array.array (hLen, 0w0)

        fun xorInto (u : string) =
          let
            fun loop i =
              if i >= hLen then ()
              else
                let val b = Word8.fromInt (Char.ord (String.sub (u, i)))
                in
                  Word8Array.update (acc, i, Word8.xorb (Word8Array.sub (acc, i), b));
                  loop (i + 1)
                end
          in
            loop 0
          end

        fun computeBlock (blkIdx : int) : Word8Vector.vector =
          let
            val u1 = Hmac.macParts {key = pwStr, parts = [saltStr, int32BEStr blkIdx]}
            fun init i =
              if i >= hLen then ()
              else
                (Word8Array.update (acc, i, Word8.fromInt (Char.ord (String.sub (u1, i))));
                 init (i + 1))
            val () = init 0
            fun iter (k, prevU) =
              if k >= iterations then ()
              else
                let val nextU = Hmac.mac {key = pwStr, message = prevU}
                in xorInto nextU; iter (k + 1, nextU) end
            val () = iter (1, u1)
          in
            Word8Array.vector acc
          end

        fun collect (i, revBlocks) =
          if i > numBlocks then Word8Vector.concat (List.rev revBlocks)
          else collect (i + 1, computeBlock i :: revBlocks)

        val full = collect (1, [])
      in
        if Word8Vector.length full = dkLen then full
        else Word8VectorSlice.vector (Word8VectorSlice.slice (full, 0, SOME dkLen))
      end
end

(* Pbkdf2Sha1: PBKDF2-HMAC-SHA-1 (RFC 6070).

   Implements: PBKDF2 *)
structure Pbkdf2Sha1 = Pbkdf2Fn (structure Hmac = HmacSha1)

(* Pbkdf2Sha256: PBKDF2-HMAC-SHA-256 (RFC 8018).

   Implements: PBKDF2 *)
structure Pbkdf2Sha256 = Pbkdf2Fn (structure Hmac = HmacSha256)

(* Pbkdf2Sha384: PBKDF2-HMAC-SHA-384 (RFC 8018).

   Implements: PBKDF2 *)
structure Pbkdf2Sha384 = Pbkdf2Fn (structure Hmac = HmacSha384)

(* Pbkdf2Sha512: PBKDF2-HMAC-SHA-512 (RFC 8018).

   Implements: PBKDF2 *)
structure Pbkdf2Sha512 = Pbkdf2Fn (structure Hmac = HmacSha512)
