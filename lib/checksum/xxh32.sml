(* Persistent streaming and one-shot 32-bit xxHash (XXH32). *)

(* Implements: SEEDED_HASH where type value = Word32.word *)
structure Xxh32 :> SEEDED_HASH where type value = Word32.word =
struct
  type value = Word32.word

  val prime1 : Word32.word = 0wx9E3779B1
  val prime2 : Word32.word = 0wx85EBCA77
  val prime3 : Word32.word = 0wxC2B2AE3D
  val prime4 : Word32.word = 0wx27D4EB2F
  val prime5 : Word32.word = 0wx165667B1

  fun rotl32 (x : Word32.word, r : word) : Word32.word =
    Word32.orb (Word32.<< (x, r), Word32.>> (x, Word.- (0w32, r)))

  fun round (acc : Word32.word, lane : Word32.word) : Word32.word =
    Word32.* (rotl32 (Word32.+ (acc, Word32.* (lane, prime2)), 0w13), prime1)

  fun stepLane (h : Word32.word, w : Word32.word) : Word32.word =
    Word32.* (rotl32 (Word32.+ (h, Word32.* (w, prime3)), 0w17), prime4)

  fun avalanche (h0 : Word32.word) : Word32.word =
    let
      val h1 = Word32.* (Word32.xorb (h0, Word32.>> (h0, 0w15)), prime2)
      val h2 = Word32.* (Word32.xorb (h1, Word32.>> (h1, 0w13)), prime3)
    in
      Word32.xorb (h2, Word32.>> (h2, 0w16))
    end

  fun getU32LEVec (v : Word8Vector.vector, i : int) : Word32.word =
    let
      fun b k = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + k)))
    in
      Word32.orb (Word32.orb (b 0, Word32.<< (b 1, 0w8)),
                  Word32.orb (Word32.<< (b 2, 0w16), Word32.<< (b 3, 0w24)))
    end

  fun getU32LEArr (a : Word8Array.array, i : int) : Word32.word =
    let
      fun b k = Word32.fromInt (Word8.toInt (Word8Array.sub (a, i + k)))
    in
      Word32.orb (Word32.orb (b 0, Word32.<< (b 1, 0w8)),
                  Word32.orb (Word32.<< (b 2, 0w16), Word32.<< (b 3, 0w24)))
    end

  type state = {
    seed : Word32.word,
    totalLen : Word32.word,
    largeLen : bool,
    v1 : Word32.word,
    v2 : Word32.word,
    v3 : Word32.word,
    v4 : Word32.word,
    memLen : int,
    m0 : Word32.word,
    m1 : Word32.word,
    m2 : Word32.word,
    m3 : Word32.word
  }

  fun init (seed : value) : state =
    {seed = seed,
     totalLen = 0w0,
     largeLen = false,
     v1 = Word32.+ (Word32.+ (seed, prime1), prime2),
     v2 = Word32.+ (seed, prime2),
     v3 = seed,
     v4 = Word32.- (seed, prime1),
     memLen = 0,
     m0 = 0w0,
     m1 = 0w0,
     m2 = 0w0,
     m3 = 0w0}

  fun putByte (ml : int, m0 : Word32.word, m1 : Word32.word, m2 : Word32.word, m3 : Word32.word, b : Word8.word)
      : int * Word32.word * Word32.word * Word32.word * Word32.word =
    let
      val shift = Word.fromInt ((ml mod 4) * 8)
      val bw = Word32.<< (Word32.fromInt (Word8.toInt b), shift)
    in
      case ml div 4 of
        0 => (ml + 1, Word32.orb (m0, bw), m1, m2, m3)
      | 1 => (ml + 1, m0, Word32.orb (m1, bw), m2, m3)
      | 2 => (ml + 1, m0, m1, Word32.orb (m2, bw), m3)
      | _ => (ml + 1, m0, m1, m2, Word32.orb (m3, bw))
    end

  fun updateByte (st : state, b : Word8.word) : state =
    let
      val totalLen' = Word32.+ (#totalLen st, 0w1)
      val (ml', m0', m1', m2', m3') = putByte (#memLen st, #m0 st, #m1 st, #m2 st, #m3 st, b)
    in
      if ml' = 16 then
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
          val need = 16 - ml
          val totalLen' = Word32.+ (#totalLen st, Word32.fromInt len)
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
                if stop - p >= 16 then
                  stripes (p + 16,
                           round (s1, getU32LEVec (vec, p)),
                           round (s2, getU32LEVec (vec, p + 4)),
                           round (s3, getU32LEVec (vec, p + 8)),
                           round (s4, getU32LEVec (vec, p + 12)))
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
          val need = 16 - ml
          val totalLen' = Word32.+ (#totalLen st, Word32.fromInt len)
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
                if stop - p >= 16 then
                  stripes (p + 16,
                           round (s1, getU32LEArr (arr, p)),
                           round (s2, getU32LEArr (arr, p + 4)),
                           round (s3, getU32LEArr (arr, p + 8)),
                           round (s4, getU32LEArr (arr, p + 12)))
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

  fun stepBytes (h : Word32.word, w : Word32.word, rem : int) : Word32.word =
    if rem <= 0 then h
    else
      let
        val b = Word32.andb (w, 0wxFF)
        val h' = Word32.* (rotl32 (Word32.+ (h, Word32.* (b, prime5)), 0w11), prime1)
      in
        stepBytes (h', Word32.>> (w, 0w8), rem - 1)
      end

  fun finish (st : state) : value =
    let
      val h0 =
        if #largeLen st then
          Word32.+ (Word32.+ (rotl32 (#v1 st, 0w1), rotl32 (#v2 st, 0w7)),
                    Word32.+ (rotl32 (#v3 st, 0w12), rotl32 (#v4 st, 0w18)))
        else
          Word32.+ (#seed st, prime5)
      val h1 = Word32.+ (h0, #totalLen st)
      val ml = #memLen st
      val h2 =
        if ml < 4 then
          stepBytes (h1, #m0 st, ml)
        else if ml < 8 then
          stepBytes (stepLane (h1, #m0 st), #m1 st, ml - 4)
        else if ml < 12 then
          stepBytes (stepLane (stepLane (h1, #m0 st), #m1 st), #m2 st, ml - 8)
        else
          stepBytes (stepLane (stepLane (stepLane (h1, #m0 st), #m1 st), #m2 st), #m3 st, ml - 12)
    in
      avalanche h2
    end

  fun hashSlice (seed : value, sl : Word8VectorSlice.slice) : value =
    let
      val (vec, start, len) = Word8VectorSlice.base sl
      val stop = start + len
      val (remPos, h0) =
        if len >= 16 then
          let
            fun stripes (p, s1, s2, s3, s4) =
              if stop - p >= 16 then
                stripes (p + 16,
                         round (s1, getU32LEVec (vec, p)),
                         round (s2, getU32LEVec (vec, p + 4)),
                         round (s3, getU32LEVec (vec, p + 8)),
                         round (s4, getU32LEVec (vec, p + 12)))
              else
                (p,
                 Word32.+ (Word32.+ (rotl32 (s1, 0w1), rotl32 (s2, 0w7)),
                           Word32.+ (rotl32 (s3, 0w12), rotl32 (s4, 0w18))))
          in
            stripes (start,
                     Word32.+ (Word32.+ (seed, prime1), prime2),
                     Word32.+ (seed, prime2),
                     seed,
                     Word32.- (seed, prime1))
          end
        else
          (start, Word32.+ (seed, prime5))
      val h1 = Word32.+ (h0, Word32.fromInt len)
      fun lanes (i, h) =
        if stop - i >= 4 then
          lanes (i + 4, stepLane (h, getU32LEVec (vec, i)))
        else (i, h)
      val (i4, h2) = lanes (remPos, h1)
      fun tail (i, h) =
        if i >= stop then h
        else
          let
            val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (vec, i)))
          in
            tail (i + 1, Word32.* (rotl32 (Word32.+ (h, Word32.* (b, prime5)), 0w11), prime1))
          end
    in
      avalanche (tail (i4, h2))
    end

  fun hash (seed : value, v : Word8Vector.vector) : value =
    hashSlice (seed, Word8VectorSlice.full v)

  fun hashString (seed : value, s : string) : value =
    hash (seed, Byte.stringToBytes s)
end
