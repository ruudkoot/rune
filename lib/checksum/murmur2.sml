(* 32-bit MurmurHash2 non-cryptographic hash. *)

(* Implements: MURMUR2 *)
structure Murmur2 :> MURMUR2 =
struct
  val m : Word32.word = 0wx5BD1E995

  fun vecByte (v : Word8Vector.vector, i : int) : Word32.word =
    Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))

  fun hashSlice {seed : Word32.word, slice : Word8VectorSlice.slice} : Word32.word =
    let
      val (v, start, n) = Word8VectorSlice.base slice
      val whole = start + (n - n mod 4)
      fun blocks (i, h) =
        if i >= whole then h
        else
          let
            val k =
              Word32.orb (Word32.orb (vecByte (v, i), Word32.<< (vecByte (v, i + 1), 0w8)),
                          Word32.orb (Word32.<< (vecByte (v, i + 2), 0w16),
                                      Word32.<< (vecByte (v, i + 3), 0w24)))
            val k = Word32.* (k, m)
            val k = Word32.xorb (k, Word32.>> (k, 0w24))
            val k = Word32.* (k, m)
          in
            blocks (i + 4, Word32.xorb (Word32.* (h, m), k))
          end
      val h = blocks (start, Word32.xorb (seed, Word32.fromInt n))
      val h =
        case n mod 4 of
          0 => h
        | r =>
            let
              val k = if r = 3 then Word32.<< (vecByte (v, whole + 2), 0w16) else 0w0
              val k = if r >= 2 then Word32.orb (k, Word32.<< (vecByte (v, whole + 1), 0w8)) else k
              val k = Word32.orb (k, vecByte (v, whole))
            in
              Word32.* (Word32.xorb (h, k), m)
            end
      val h = Word32.xorb (h, Word32.>> (h, 0w13))
      val h = Word32.* (h, m)
    in
      Word32.xorb (h, Word32.>> (h, 0w15))
    end

  fun hash {seed : Word32.word, data : Word8Vector.vector} : Word32.word =
    hashSlice {seed = seed, slice = Word8VectorSlice.full data}

  fun strByte (s : string, i : int) : Word32.word =
    Word32.fromInt (Char.ord (String.sub (s, i)))

  fun hashString {seed : Word32.word, data : string} : Word32.word =
    let
      val n = String.size data
      val whole = n - n mod 4
      fun blocks (i, h) =
        if i >= whole then h
        else
          let
            val k =
              Word32.orb (Word32.orb (strByte (data, i), Word32.<< (strByte (data, i + 1), 0w8)),
                          Word32.orb (Word32.<< (strByte (data, i + 2), 0w16),
                                      Word32.<< (strByte (data, i + 3), 0w24)))
            val k = Word32.* (k, m)
            val k = Word32.xorb (k, Word32.>> (k, 0w24))
            val k = Word32.* (k, m)
          in
            blocks (i + 4, Word32.xorb (Word32.* (h, m), k))
          end
      val h = blocks (0, Word32.xorb (seed, Word32.fromInt n))
      val h =
        case n mod 4 of
          0 => h
        | r =>
            let
              val k = if r = 3 then Word32.<< (strByte (data, whole + 2), 0w16) else 0w0
              val k = if r >= 2 then Word32.orb (k, Word32.<< (strByte (data, whole + 1), 0w8)) else k
              val k = Word32.orb (k, strByte (data, whole))
            in
              Word32.* (Word32.xorb (h, k), m)
            end
      val h = Word32.xorb (h, Word32.>> (h, 0w13))
      val h = Word32.* (h, m)
    in
      Word32.xorb (h, Word32.>> (h, 0w15))
    end
end
