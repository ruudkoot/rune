(* 32-bit MurmurHash2 non-cryptographic hash. *)

(* Implements: SEEDED_HASH where type value = Word32.word *)
structure Murmur2 :> SEEDED_HASH where type value = Word32.word =
struct
  type value = Word32.word
  type state = {seed : value, chunks : Word8Vector.vector list}

  val m : Word32.word = 0wx5BD1E995

  fun vecByte (v : Word8Vector.vector, i : int) : Word32.word =
    Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))

  fun hashSlice (seed : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, n) = Word8VectorSlice.base sl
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

  fun hash (seed : value, data : Word8Vector.vector) : value =
    hashSlice (seed, Word8VectorSlice.full data)

  fun strByte (s : string, i : int) : Word32.word =
    Word32.fromInt (Char.ord (String.sub (s, i)))

  fun hashString (seed : value, data : string) : value =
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

  val byteVecs : Word8Vector.vector vector =
    Vector.tabulate (256, fn i => Word8Vector.fromList [Word8.fromInt i])

  fun init (seed : value) : state =
    {seed = seed, chunks = []}

  fun updateByte ({seed, chunks} : state, b : Word8.word) : state =
    {seed = seed, chunks = Vector.sub (byteVecs, Word8.toInt b) :: chunks}

  fun updateSlice ({seed, chunks} : state, sl : Word8VectorSlice.slice) : state =
    if Word8VectorSlice.length sl = 0 then {seed = seed, chunks = chunks}
    else {seed = seed, chunks = Word8VectorSlice.vector sl :: chunks}

  fun update (st : state, v : Word8Vector.vector) : state =
    updateSlice (st, Word8VectorSlice.full v)

  fun updateArraySlice ({seed, chunks} : state, sl : Word8ArraySlice.slice) : state =
    if Word8ArraySlice.length sl = 0 then {seed = seed, chunks = chunks}
    else {seed = seed, chunks = Word8ArraySlice.vector sl :: chunks}

  fun finish ({seed, chunks} : state) : value =
    hash (seed, Word8Vector.concat (List.rev chunks))
end
