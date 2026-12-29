(* RFC 1950 Adler-32 checksum with 31-bit-safe deferred modulo chunking. *)

(* Implements: CHECKSUM where type value = Word32.word *)
structure Adler32 :> CHECKSUM where type value = Word32.word =
struct
  type value = Word32.word

  val modAdler = 65521
  (* Largest multiple of 4 <= 2655: even starting from unreduced 16-bit
     s1 = s2 = 65535 and 2652 bytes of 0xFF, s2 <= 1,070,923,419 < 2^30 - 1,
     guaranteeing zero Int overflow on 31-bit, 32-bit (MLton), and 63-bit hosts. *)
  val nmax = 2652
  val init : value = 0w1

  fun updateByte (adler : value, b : Word8.word) : value =
    let
      val s1 = (Word32.toInt (Word32.andb (adler, 0wxFFFF)) + Word8.toInt b) mod modAdler
      val s2 = (Word32.toInt (Word32.>> (adler, 0w16)) + s1) mod modAdler
    in
      Word32.orb (Word32.<< (Word32.fromInt s2, 0w16), Word32.fromInt s1)
    end

  fun updateRange (adler : value, v : Word8Vector.vector, start : int, stop : int) : value =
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
              val rem = stop - i
              val chunkEnd = i + (if rem > nmax then nmax else rem)
              fun tail (j, a, b) =
                if j >= chunkEnd then (a mod modAdler, b mod modAdler)
                else
                  let
                    val a' = a + Word8.toInt (Word8Vector.sub (v, j))
                    val b' = b + a'
                  in
                    tail (j + 1, a', b')
                  end
              fun inner (j, a, b) =
                if chunkEnd - j >= 4 then
                  let
                    val a1 = a + Word8.toInt (Word8Vector.sub (v, j))
                    val b1 = b + a1
                    val a2 = a1 + Word8.toInt (Word8Vector.sub (v, j + 1))
                    val b2 = b1 + a2
                    val a3 = a2 + Word8.toInt (Word8Vector.sub (v, j + 2))
                    val b3 = b2 + a3
                    val a4 = a3 + Word8.toInt (Word8Vector.sub (v, j + 3))
                    val b4 = b3 + a4
                  in
                    inner (j + 4, a4, b4)
                  end
                else tail (j, a, b)
              val (s1', s2') = inner (i, s1, s2)
            in
              chunk (chunkEnd, s1', s2')
            end
      in
        chunk (start, s1Init, s2Init)
      end

  fun updateSlice (adler : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, len) = Word8VectorSlice.base sl
    in
      updateRange (adler, v, start, start + len)
    end

  fun update (adler : value, v : Word8Vector.vector) : value =
    updateRange (adler, v, 0, Word8Vector.length v)

  fun updateArraySlice (adler : value, sl : Word8ArraySlice.slice) : value =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
      val stop = start + len
    in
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
                val rem = stop - i
                val chunkEnd = i + (if rem > nmax then nmax else rem)
                fun tail (j, a, b) =
                  if j >= chunkEnd then (a mod modAdler, b mod modAdler)
                  else
                    let
                      val a' = a + Word8.toInt (Word8Array.sub (arr, j))
                      val b' = b + a'
                    in
                      tail (j + 1, a', b')
                    end
                fun inner (j, a, b) =
                  if chunkEnd - j >= 4 then
                    let
                      val a1 = a + Word8.toInt (Word8Array.sub (arr, j))
                      val b1 = b + a1
                      val a2 = a1 + Word8.toInt (Word8Array.sub (arr, j + 1))
                      val b2 = b1 + a2
                      val a3 = a2 + Word8.toInt (Word8Array.sub (arr, j + 2))
                      val b3 = b2 + a3
                      val a4 = a3 + Word8.toInt (Word8Array.sub (arr, j + 3))
                      val b4 = b3 + a4
                    in
                      inner (j + 4, a4, b4)
                    end
                  else tail (j, a, b)
                val (s1', s2') = inner (i, s1, s2)
              in
                chunk (chunkEnd, s1', s2')
              end
        in
          chunk (start, s1Init, s2Init)
        end
    end

  fun finish (adler : value) : value = adler

  fun compute (v : Word8Vector.vector) : value = finish (update (init, v))

  fun computeSlice (sl : Word8VectorSlice.slice) : value = finish (updateSlice (init, sl))

  fun computeString (s : string) : value = compute (Byte.stringToBytes s)
end
