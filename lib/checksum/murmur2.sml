(* 32-bit MurmurHash2 non-cryptographic hash. *)

(* Implements: SEEDED_HASH where type value = Word32.word *)
structure Murmur2 :> SEEDED_HASH where type value = Word32.word =
struct
  type value = Word32.word

  datatype chunk =
      Slice of Word8VectorSlice.slice
    | Word4 of Word32.word
    | Tail of int * Word32.word

  type state = {
    seed : value,
    totalLen : Word32.word,
    chunks : chunk list,
    tailLen : int,
    tailWord : Word32.word
  }

  val m : Word32.word = 0wx5BD1E995

  fun vecByte (v : Word8Vector.vector, i : int) : Word32.word =
    Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i)))

  fun mixBlock (h : Word32.word, k0 : Word32.word) : Word32.word =
    let
      val k1 = Word32.* (k0, m)
      val k2 = Word32.xorb (k1, Word32.>> (k1, 0w24))
      val k3 = Word32.* (k2, m)
    in
      Word32.xorb (Word32.* (h, m), k3)
    end

  fun avalanche (h0 : Word32.word) : Word32.word =
    let
      val h1 = Word32.xorb (h0, Word32.>> (h0, 0w13))
      val h2 = Word32.* (h1, m)
    in
      Word32.xorb (h2, Word32.>> (h2, 0w15))
    end

  fun hashSlice (seed : value, sl : Word8VectorSlice.slice) : value =
    let
      val (v, start, n) = Word8VectorSlice.base sl
      val stop = start + n
      fun blocks (i, h) =
        if stop - i >= 4 then
          let
            val k =
              Word32.orb (Word32.orb (vecByte (v, i), Word32.<< (vecByte (v, i + 1), 0w8)),
                          Word32.orb (Word32.<< (vecByte (v, i + 2), 0w16),
                                      Word32.<< (vecByte (v, i + 3), 0w24)))
          in
            blocks (i + 4, mixBlock (h, k))
          end
        else (i, h)
      val (remPos, h0) = blocks (start, Word32.xorb (seed, Word32.fromInt n))
      val h1 =
        case stop - remPos of
          0 => h0
        | 1 => Word32.* (Word32.xorb (h0, vecByte (v, remPos)), m)
        | 2 =>
            let
              val k = Word32.orb (vecByte (v, remPos), Word32.<< (vecByte (v, remPos + 1), 0w8))
            in
              Word32.* (Word32.xorb (h0, k), m)
            end
        | _ =>
            let
              val k =
                Word32.orb (Word32.orb (vecByte (v, remPos), Word32.<< (vecByte (v, remPos + 1), 0w8)),
                            Word32.<< (vecByte (v, remPos + 2), 0w16))
            in
              Word32.* (Word32.xorb (h0, k), m)
            end
    in
      avalanche h1
    end

  fun hash (seed : value, data : Word8Vector.vector) : value =
    hashSlice (seed, Word8VectorSlice.full data)

  fun hashString (seed : value, data : string) : value =
    hash (seed, Byte.stringToBytes data)

  fun init (seed : value) : state =
    {seed = seed, totalLen = 0w0, chunks = [], tailLen = 0, tailWord = 0w0}

  fun updateByte ({seed, totalLen, chunks, tailLen, tailWord} : state, b : Word8.word) : state =
    let
      val totalLen' = Word32.+ (totalLen, 0w1)
      val bw = Word32.<< (Word32.fromInt (Word8.toInt b), Word.fromInt (tailLen * 8))
      val tw = Word32.orb (tailWord, bw)
    in
      if tailLen = 3 then
        {seed = seed, totalLen = totalLen', chunks = Word4 tw :: chunks, tailLen = 0, tailWord = 0w0}
      else
        {seed = seed, totalLen = totalLen', chunks = chunks, tailLen = tailLen + 1, tailWord = tw}
    end

  fun updateSlice (st : state, sl : Word8VectorSlice.slice) : state =
    let
      val len = Word8VectorSlice.length sl
    in
      if len = 0 then st
      else
        let
          val {seed, totalLen, chunks, tailLen, tailWord} = st
          val chunks' =
            if tailLen = 0 then Slice sl :: chunks
            else Slice sl :: Tail (tailLen, tailWord) :: chunks
        in
          {seed = seed,
           totalLen = Word32.+ (totalLen, Word32.fromInt len),
           chunks = chunks',
           tailLen = 0,
           tailWord = 0w0}
        end
    end

  fun update (st : state, v : Word8Vector.vector) : state =
    updateSlice (st, Word8VectorSlice.full v)

  fun updateArraySlice (st : state, sl : Word8ArraySlice.slice) : state =
    if Word8ArraySlice.length sl = 0 then st
    else updateSlice (st, Word8VectorSlice.full (Word8ArraySlice.vector sl))

  fun feedByte (h : Word32.word, remLen : int, remWord : Word32.word, b : Word32.word)
      : Word32.word * int * Word32.word =
    let
      val rw = Word32.orb (remWord, Word32.<< (b, Word.fromInt (remLen * 8)))
    in
      if remLen = 3 then (mixBlock (h, rw), 0, 0w0)
      else (h, remLen + 1, rw)
    end

  fun feedWordBytes (h : Word32.word, remLen : int, remWord : Word32.word, w : Word32.word, count : int)
      : Word32.word * int * Word32.word =
    if count <= 0 then (h, remLen, remWord)
    else
      let
        val (h', rl', rw') = feedByte (h, remLen, remWord, Word32.andb (w, 0wxFF))
      in
        feedWordBytes (h', rl', rw', Word32.>> (w, 0w8), count - 1)
      end

  fun feedSlice (h0 : Word32.word, remLen0 : int, remWord0 : Word32.word, sl : Word8VectorSlice.slice)
      : Word32.word * int * Word32.word =
    let
      val (v, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      fun fillRem (p, h, rl, rw) =
        if rl = 0 orelse p >= stop then (p, h, rl, rw)
        else
          let
            val (h', rl', rw') = feedByte (h, rl, rw, vecByte (v, p))
          in
            fillRem (p + 1, h', rl', rw')
          end
      val (p0, h1, rl1, rw1) = fillRem (start, h0, remLen0, remWord0)
      fun blocks (p, h) =
        if stop - p >= 4 then
          let
            val k =
              Word32.orb (Word32.orb (vecByte (v, p), Word32.<< (vecByte (v, p + 1), 0w8)),
                          Word32.orb (Word32.<< (vecByte (v, p + 2), 0w16),
                                      Word32.<< (vecByte (v, p + 3), 0w24)))
          in
            blocks (p + 4, mixBlock (h, k))
          end
        else (p, h)
      fun tail (p, h, rl, rw) =
        if p >= stop then (h, rl, rw)
        else
          let
            val (h', rl', rw') = feedByte (h, rl, rw, vecByte (v, p))
          in
            tail (p + 1, h', rl', rw')
          end
    in
      if rl1 <> 0 then (h1, rl1, rw1)
      else
        let
          val (p1, h2) = blocks (p0, h1)
        in
          tail (p1, h2, 0, 0w0)
        end
    end

  fun finish ({seed, totalLen, chunks, tailLen, tailWord} : state) : value =
    let
      fun step ([], h, rl, rw) = (h, rl, rw)
        | step (Slice sl :: rest, h, rl, rw) =
            let
              val (h', rl', rw') = feedSlice (h, rl, rw, sl)
            in
              step (rest, h', rl', rw')
            end
        | step (Word4 w :: rest, h, rl, rw) =
            if rl = 0 then step (rest, mixBlock (h, w), 0, 0w0)
            else
              let
                val (h', rl', rw') = feedWordBytes (h, rl, rw, w, 4)
              in
                step (rest, h', rl', rw')
              end
        | step (Tail (n, w) :: rest, h, rl, rw) =
            let
              val (h', rl', rw') = feedWordBytes (h, rl, rw, w, n)
            in
              step (rest, h', rl', rw')
            end
      val (h1, rl1, rw1) = step (List.rev chunks, Word32.xorb (seed, totalLen), 0, 0w0)
      val (h2, rl2, rw2) = feedWordBytes (h1, rl1, rw1, tailWord, tailLen)
      val h3 = if rl2 > 0 then Word32.* (Word32.xorb (h2, rw2), m) else h2
    in
      avalanche h3
    end
end
