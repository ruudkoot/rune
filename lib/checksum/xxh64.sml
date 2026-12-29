(* Persistent streaming and one-shot 64-bit xxHash (XXH64). *)

(* Implements: SEEDED_HASH where type value = Word64.word *)
structure Xxh64 :> SEEDED_HASH where type value = Word64.word =
struct
  type value = Word64.word

  val prime1 : Word64.word = ChecksumUtil.fromHex64 "9E3779B185EBCA87"
  val prime2 : Word64.word = ChecksumUtil.fromHex64 "C2B2AE3D27D4EB4F"
  val prime3 : Word64.word = ChecksumUtil.fromHex64 "165667B19E3779F9"
  val prime4 : Word64.word = ChecksumUtil.fromHex64 "85EBCA77C2B2AE63"
  val prime5 : Word64.word = ChecksumUtil.fromHex64 "27D4EB2F165667C5"
  val mask32 : Word64.word = ChecksumUtil.fromHex64 "00000000FFFFFFFF"

  fun rotl64 (x : Word64.word, r : word) : Word64.word =
    Word64.orb (Word64.<< (x, r), Word64.>> (x, Word.- (0w64, r)))

  fun round (acc : Word64.word, input : Word64.word) : Word64.word =
    Word64.* (rotl64 (Word64.+ (acc, Word64.* (input, prime2)), 0w31), prime1)

  fun mergeRound (acc : Word64.word, v : Word64.word) : Word64.word =
    Word64.+ (Word64.* (Word64.xorb (acc, round (0w0, v)), prime1), prime4)

  fun step8 (acc : Word64.word, w : Word64.word) : Word64.word =
    Word64.+ (Word64.* (rotl64 (Word64.xorb (acc, round (0w0, w)), 0w27), prime1), prime4)

  fun step4 (acc : Word64.word, lo : Word64.word) : Word64.word =
    Word64.+ (Word64.* (rotl64 (Word64.xorb (acc, Word64.* (lo, prime1)), 0w23), prime2), prime3)

  fun avalanche (h0 : Word64.word) : Word64.word =
    let
      val h1 = Word64.* (Word64.xorb (h0, Word64.>> (h0, 0w33)), prime2)
      val h2 = Word64.* (Word64.xorb (h1, Word64.>> (h1, 0w29)), prime3)
    in
      Word64.xorb (h2, Word64.>> (h2, 0w32))
    end

  fun getU64LEVec (v : Word8Vector.vector, i : int) : Word64.word =
    let
      fun b k = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + k)))
      val lo =
        Word32.orb (Word32.orb (b 0, Word32.<< (b 1, 0w8)),
                    Word32.orb (Word32.<< (b 2, 0w16), Word32.<< (b 3, 0w24)))
      val hi =
        Word32.orb (Word32.orb (b 4, Word32.<< (b 5, 0w8)),
                    Word32.orb (Word32.<< (b 6, 0w16), Word32.<< (b 7, 0w24)))
    in
      Word64.orb (Word64.fromLarge (Word32.toLarge lo),
                  Word64.<< (Word64.fromLarge (Word32.toLarge hi), 0w32))
    end

  fun getU32LEVec (v : Word8Vector.vector, i : int) : Word64.word =
    let
      fun b k = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + k)))
      val lo =
        Word32.orb (Word32.orb (b 0, Word32.<< (b 1, 0w8)),
                    Word32.orb (Word32.<< (b 2, 0w16), Word32.<< (b 3, 0w24)))
    in
      Word64.fromLarge (Word32.toLarge lo)
    end

  fun getU64LEArr (a : Word8Array.array, i : int) : Word64.word =
    let
      fun b k = Word32.fromInt (Word8.toInt (Word8Array.sub (a, i + k)))
      val lo =
        Word32.orb (Word32.orb (b 0, Word32.<< (b 1, 0w8)),
                    Word32.orb (Word32.<< (b 2, 0w16), Word32.<< (b 3, 0w24)))
      val hi =
        Word32.orb (Word32.orb (b 4, Word32.<< (b 5, 0w8)),
                    Word32.orb (Word32.<< (b 6, 0w16), Word32.<< (b 7, 0w24)))
    in
      Word64.orb (Word64.fromLarge (Word32.toLarge lo),
                  Word64.<< (Word64.fromLarge (Word32.toLarge hi), 0w32))
    end

  type state = {
    seed : Word64.word,
    totalLen : Word64.word,
    largeLen : bool,
    v1 : Word64.word,
    v2 : Word64.word,
    v3 : Word64.word,
    v4 : Word64.word,
    memLen : int,
    m0 : Word64.word,
    m1 : Word64.word,
    m2 : Word64.word,
    m3 : Word64.word
  }

  fun init (seed : value) : state =
    {seed = seed,
     totalLen = 0w0,
     largeLen = false,
     v1 = Word64.+ (Word64.+ (seed, prime1), prime2),
     v2 = Word64.+ (seed, prime2),
     v3 = seed,
     v4 = Word64.- (seed, prime1),
     memLen = 0,
     m0 = 0w0,
     m1 = 0w0,
     m2 = 0w0,
     m3 = 0w0}

  fun putByte (ml : int, m0 : Word64.word, m1 : Word64.word, m2 : Word64.word, m3 : Word64.word, b : Word8.word)
      : int * Word64.word * Word64.word * Word64.word * Word64.word =
    let
      val shift = Word.fromInt ((ml mod 8) * 8)
      val bw = Word64.<< (Word64.fromInt (Word8.toInt b), shift)
    in
      case ml div 8 of
        0 => (ml + 1, Word64.orb (m0, bw), m1, m2, m3)
      | 1 => (ml + 1, m0, Word64.orb (m1, bw), m2, m3)
      | 2 => (ml + 1, m0, m1, Word64.orb (m2, bw), m3)
      | _ => (ml + 1, m0, m1, m2, Word64.orb (m3, bw))
    end

  fun updateByte (st : state, b : Word8.word) : state =
    let
      val totalLen' = Word64.+ (#totalLen st, 0w1)
      val (ml', m0', m1', m2', m3') = putByte (#memLen st, #m0 st, #m1 st, #m2 st, #m3 st, b)
    in
      if ml' = 32 then
        {seed = #seed st,
         totalLen = totalLen',
         largeLen = true,
         v1 = round (#v1 st, m0'),
         v2 = round (#v2 st, m1'),
         v3 = round (#v3 st, m2'),
         v4 = round (#v4 st, m3'),
         memLen = 0,
         m0 = 0w0,
         m1 = 0w0,
         m2 = 0w0,
         m3 = 0w0}
      else
        {seed = #seed st,
         totalLen = totalLen',
         largeLen = #largeLen st,
         v1 = #v1 st,
         v2 = #v2 st,
         v3 = #v3 st,
         v4 = #v4 st,
         memLen = ml',
         m0 = m0',
         m1 = m1',
         m2 = m2',
         m3 = m3'}
    end

  fun updateSlice (st : state, sl : Word8VectorSlice.slice) : state =
    let
      val (vec, start, len) = Word8VectorSlice.base sl
    in
      if len = 0 then st
      else
        let
          val ml = #memLen st
          val need = 32 - ml
          val totalLen' = Word64.+ (#totalLen st, Word64.fromInt len)
          val stop = start + len
          fun fillVec (p, limit, k, a0, a1, a2, a3) =
            if p >= limit then (k, a0, a1, a2, a3)
            else
              let
                val (k', b0, b1, b2, b3) = putByte (k, a0, a1, a2, a3, Word8Vector.sub (vec, p))
              in
                fillVec (p + 1, limit, k', b0, b1, b2, b3)
              end
        in
          if len < need then
            let
              val (ml', m0', m1', m2', m3') = fillVec (start, stop, ml, #m0 st, #m1 st, #m2 st, #m3 st)
            in
              {seed = #seed st,
               totalLen = totalLen',
               largeLen = #largeLen st,
               v1 = #v1 st,
               v2 = #v2 st,
               v3 = #v3 st,
               v4 = #v4 st,
               memLen = ml',
               m0 = m0',
               m1 = m1',
               m2 = m2',
               m3 = m3'}
            end
          else
            let
              val (cur, a1, a2, a3, a4) =
                if ml > 0 then
                  let
                    val (_, f0, f1, f2, f3) = fillVec (start, start + need, ml, #m0 st, #m1 st, #m2 st, #m3 st)
                  in
                    (start + need,
                     round (#v1 st, f0),
                     round (#v2 st, f1),
                     round (#v3 st, f2),
                     round (#v4 st, f3))
                  end
                else
                  (start, #v1 st, #v2 st, #v3 st, #v4 st)

              fun stripes (p, s1, s2, s3, s4) =
                if stop - p >= 32 then
                  stripes (p + 32,
                           round (s1, getU64LEVec (vec, p)),
                           round (s2, getU64LEVec (vec, p + 8)),
                           round (s3, getU64LEVec (vec, p + 16)),
                           round (s4, getU64LEVec (vec, p + 24)))
                else
                  (p, s1, s2, s3, s4)

              val (remPos, v1', v2', v3', v4') = stripes (cur, a1, a2, a3, a4)
              val (ml', m0', m1', m2', m3') = fillVec (remPos, stop, 0, 0w0, 0w0, 0w0, 0w0)
            in
              {seed = #seed st,
               totalLen = totalLen',
               largeLen = true,
               v1 = v1',
               v2 = v2',
               v3 = v3',
               v4 = v4',
               memLen = ml',
               m0 = m0',
               m1 = m1',
               m2 = m2',
               m3 = m3'}
            end
        end
    end

  fun update (st : state, v : Word8Vector.vector) : state =
    updateSlice (st, Word8VectorSlice.full v)

  fun updateArraySlice (st : state, sl : Word8ArraySlice.slice) : state =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
    in
      if len = 0 then st
      else
        let
          val ml = #memLen st
          val need = 32 - ml
          val totalLen' = Word64.+ (#totalLen st, Word64.fromInt len)
          val stop = start + len
          fun fillArr (p, limit, k, a0, a1, a2, a3) =
            if p >= limit then (k, a0, a1, a2, a3)
            else
              let
                val (k', b0, b1, b2, b3) = putByte (k, a0, a1, a2, a3, Word8Array.sub (arr, p))
              in
                fillArr (p + 1, limit, k', b0, b1, b2, b3)
              end
        in
          if len < need then
            let
              val (ml', m0', m1', m2', m3') = fillArr (start, stop, ml, #m0 st, #m1 st, #m2 st, #m3 st)
            in
              {seed = #seed st,
               totalLen = totalLen',
               largeLen = #largeLen st,
               v1 = #v1 st,
               v2 = #v2 st,
               v3 = #v3 st,
               v4 = #v4 st,
               memLen = ml',
               m0 = m0',
               m1 = m1',
               m2 = m2',
               m3 = m3'}
            end
          else
            let
              val (cur, a1, a2, a3, a4) =
                if ml > 0 then
                  let
                    val (_, f0, f1, f2, f3) = fillArr (start, start + need, ml, #m0 st, #m1 st, #m2 st, #m3 st)
                  in
                    (start + need,
                     round (#v1 st, f0),
                     round (#v2 st, f1),
                     round (#v3 st, f2),
                     round (#v4 st, f3))
                  end
                else
                  (start, #v1 st, #v2 st, #v3 st, #v4 st)

              fun stripes (p, s1, s2, s3, s4) =
                if stop - p >= 32 then
                  stripes (p + 32,
                           round (s1, getU64LEArr (arr, p)),
                           round (s2, getU64LEArr (arr, p + 8)),
                           round (s3, getU64LEArr (arr, p + 16)),
                           round (s4, getU64LEArr (arr, p + 24)))
                else
                  (p, s1, s2, s3, s4)

              val (remPos, v1', v2', v3', v4') = stripes (cur, a1, a2, a3, a4)
              val (ml', m0', m1', m2', m3') = fillArr (remPos, stop, 0, 0w0, 0w0, 0w0, 0w0)
            in
              {seed = #seed st,
               totalLen = totalLen',
               largeLen = true,
               v1 = v1',
               v2 = v2',
               v3 = v3',
               v4 = v4',
               memLen = ml',
               m0 = m0',
               m1 = m1',
               m2 = m2',
               m3 = m3'}
            end
        end
    end

  fun stepBytes (h : Word64.word, w : Word64.word, rem : int) : Word64.word =
    if rem <= 0 then h
    else
      let
        val b = Word64.andb (w, 0wxFF)
        val h' = Word64.* (rotl64 (Word64.xorb (h, Word64.* (b, prime5)), 0w11), prime1)
      in
        stepBytes (h', Word64.>> (w, 0w8), rem - 1)
      end

  fun stepRem (h : Word64.word, w : Word64.word, rem : int) : Word64.word =
    if rem >= 4 then
      stepBytes (step4 (h, Word64.andb (w, mask32)), Word64.>> (w, 0w32), rem - 4)
    else
      stepBytes (h, w, rem)

  fun finish (st : state) : value =
    let
      val h0 =
        if #largeLen st then
          let
            val v1 = #v1 st
            val v2 = #v2 st
            val v3 = #v3 st
            val v4 = #v4 st
            val h =
              Word64.+ (Word64.+ (rotl64 (v1, 0w1), rotl64 (v2, 0w7)),
                        Word64.+ (rotl64 (v3, 0w12), rotl64 (v4, 0w18)))
            val h = mergeRound (h, v1)
            val h = mergeRound (h, v2)
            val h = mergeRound (h, v3)
          in
            mergeRound (h, v4)
          end
        else
          Word64.+ (#seed st, prime5)
      val h1 = Word64.+ (h0, #totalLen st)
      val ml = #memLen st
      val h2 =
        if ml < 8 then
          stepRem (h1, #m0 st, ml)
        else if ml < 16 then
          stepRem (step8 (h1, #m0 st), #m1 st, ml - 8)
        else if ml < 24 then
          stepRem (step8 (step8 (h1, #m0 st), #m1 st), #m2 st, ml - 16)
        else
          stepRem (step8 (step8 (step8 (h1, #m0 st), #m1 st), #m2 st), #m3 st, ml - 24)
    in
      avalanche h2
    end

  fun hashSlice (seed : value, sl : Word8VectorSlice.slice) : value =
    let
      val (vec, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      val (remPos, h0) =
        if len >= 32 then
          let
            fun stripes (p, s1, s2, s3, s4) =
              if stop - p >= 32 then
                stripes (p + 32,
                         round (s1, getU64LEVec (vec, p)),
                         round (s2, getU64LEVec (vec, p + 8)),
                         round (s3, getU64LEVec (vec, p + 16)),
                         round (s4, getU64LEVec (vec, p + 24)))
              else
                let
                  val h =
                    Word64.+ (Word64.+ (rotl64 (s1, 0w1), rotl64 (s2, 0w7)),
                              Word64.+ (rotl64 (s3, 0w12), rotl64 (s4, 0w18)))
                  val h = mergeRound (h, s1)
                  val h = mergeRound (h, s2)
                  val h = mergeRound (h, s3)
                in
                  (p, mergeRound (h, s4))
                end
          in
            stripes (start,
                     Word64.+ (Word64.+ (seed, prime1), prime2),
                     Word64.+ (seed, prime2),
                     seed,
                     Word64.- (seed, prime1))
          end
        else
          (start, Word64.+ (seed, prime5))
      val h1 = Word64.+ (h0, Word64.fromInt len)
      fun tail8 (i, acc) =
        if stop - i >= 8 then
          tail8 (i + 8, step8 (acc, getU64LEVec (vec, i)))
        else (i, acc)
      val (i8, h2) = tail8 (remPos, h1)
      val (i4, h3) =
        if stop - i8 >= 4 then
          (i8 + 4, step4 (h2, getU32LEVec (vec, i8)))
        else (i8, h2)
      fun tail1 (j, acc) =
        if j >= stop then acc
        else
          let
            val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (vec, j)))
            val acc' = Word64.* (rotl64 (Word64.xorb (acc, Word64.* (b, prime5)), 0w11), prime1)
          in
            tail1 (j + 1, acc')
          end
    in
      avalanche (tail1 (i4, h3))
    end

  fun hash (seed : value, v : Word8Vector.vector) : value =
    hashSlice (seed, Word8VectorSlice.full v)

  fun hashString (seed : value, s : string) : value =
    hash (seed, Byte.stringToBytes s)
end
