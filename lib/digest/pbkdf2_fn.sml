(* Pbkdf2Fn: RFC 2898 / RFC 8018 PBKDF2 over any HMAC implementation;
   Pbkdf2Sha1, Pbkdf2Sha256, and Pbkdf2Sha512 instantiate it
   (docs/plans/lib/odf.md, M1).

   Implements: PBKDF2 *)
functor Pbkdf2Fn (structure Hmac : HMAC) :> PBKDF2 =
struct
  val hLen = Hmac.size
  val emptyBytes : Word8Vector.vector = Word8Vector.fromList []
  val maxDkLenInf : IntInf.int =
    IntInf.* (IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w32), IntInf.fromInt 1), IntInf.fromInt hLen)

  fun int32BEBytes (n : int) : Word8Vector.vector =
    let
      val w = Word32.fromInt n
      fun b shift = Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, shift), 0wxFF)))
    in
      Word8Vector.fromList [b 0w24, b 0w16, b 0w8, b 0w0]
    end

  fun derive {password, salt, iterations, dkLen} : Word8Vector.vector =
    if iterations <= 0 then
      raise Domain
    else if dkLen < 0 orelse dkLen > Word8Vector.maxLen orelse dkLen > Word8Array.maxLen
            orelse IntInf.> (IntInf.fromInt dkLen, maxDkLenInf) then
      raise Size
    else if dkLen = 0 then
      emptyBytes
    else
      let
        val baseSt = Hmac.init password
        val saltSt = Hmac.update (baseSt, salt)
        val numBlocks = (dkLen - 1) div hLen + 1
        val acc = Word8Array.array (hLen, 0w0)
        val out = Word8Array.array (dkLen, 0w0)

        fun xorInto (u : Word8Vector.vector) =
          let
            fun loop i =
              if i = hLen then ()
              else
                let val b = Word8Vector.sub (u, i)
                in
                  Word8Array.update (acc, i, Word8.xorb (Word8Array.sub (acc, i), b));
                  loop (i + 1)
                end
          in
            loop 0
          end

        fun computeBlockInto (blkIdx : int, outOff : int, take : int) =
          let
            val u1 = Hmac.finish (Hmac.update (saltSt, int32BEBytes blkIdx))
            fun init i =
              if i = hLen then ()
              else
                (Word8Array.update (acc, i, Word8Vector.sub (u1, i));
                 init (i + 1))
            val () = init 0
            fun iter (k, prevU) =
              if k = iterations then ()
              else
                let val nextU = Hmac.finish (Hmac.update (baseSt, prevU))
                in xorInto nextU; iter (k + 1, nextU) end
            val () = iter (1, u1)
            fun cp i =
              if i = take then ()
              else (Word8Array.update (out, outOff + i, Word8Array.sub (acc, i)); cp (i + 1))
          in
            cp 0
          end

        fun collect (blkIdx, outOff) =
          let
            val take = Int.min (hLen, dkLen - outOff)
            val () = computeBlockInto (blkIdx, outOff, take)
          in
            if blkIdx = numBlocks then ()
            else collect (blkIdx + 1, outOff + hLen)
          end
        val () = collect (1, 0)
      in
        Word8Array.vector out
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
