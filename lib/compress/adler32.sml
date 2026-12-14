(* RFC 1950 Adler-32 checksum with 5552-byte NMAX deferred modulo chunking.

   Implements: ADLER32 *)
structure Adler32 : ADLER32 =
struct
  val modAdler = 65521
  val nmax = 5552
  val init : Word32.word = 0w1

  fun updateRange (adler, v, start, stop) =
    if start >= stop then adler
    else
      let
        val s1Init = Word32.toInt (Word32.andb (adler, 0wxFFFF))
        val s2Init = Word32.toInt (Word32.>> (adler, 0w16))
        fun chunk (i, s1, s2) =
          if i >= stop then
            Word32.orb (Word32.<< (Word32.fromInt s2, 0w16), Word32.fromInt s1)
          else
            let
              val chunkEnd = Int.min (stop, i + nmax)
              fun inner (j, a, b) =
                if j >= chunkEnd then (a mod modAdler, b mod modAdler)
                else
                  let
                    val a' = a + Word8.toInt (Word8Vector.sub (v, j))
                    val b' = b + a'
                  in
                    inner (j + 1, a', b')
                  end
              val (s1', s2') = inner (i, s1, s2)
            in
              chunk (chunkEnd, s1', s2')
            end
      in
        chunk (start, s1Init, s2Init)
      end

  fun updateSlice (adler, sl) =
    let
      val (v, start, len) = Word8VectorSlice.base sl
    in
      updateRange (adler, v, start, start + len)
    end

  fun update (adler, v) =
    updateRange (adler, v, 0, Word8Vector.length v)

  fun compute v = update (init, v)

  fun computeString s = compute (Byte.stringToBytes s)
end
