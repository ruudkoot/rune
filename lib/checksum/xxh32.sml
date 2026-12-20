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

  val emptyVec : Word8Vector.vector = Word8Vector.fromList []

  fun rotl32 (x : Word32.word, r : word) : Word32.word =
    Word32.orb (Word32.<< (x, r), Word32.>> (x, Word.- (0w32, r)))

  fun round (acc : Word32.word, lane : Word32.word) : Word32.word =
    Word32.* (rotl32 (Word32.+ (acc, Word32.* (lane, prime2)), 0w13), prime1)

  fun getU32LEVec (v : Word8Vector.vector, i : int) : Word32.word =
    let
      fun b k = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, i + k)))
    in
      Word32.orb (b 0,
      Word32.orb (Word32.<< (b 1, 0w8),
      Word32.orb (Word32.<< (b 2, 0w16),
                  Word32.<< (b 3, 0w24))))
    end

  fun getU32LEArr (a : Word8Array.array, i : int) : Word32.word =
    let
      fun b k = Word32.fromInt (Word8.toInt (Word8Array.sub (a, i + k)))
    in
      Word32.orb (b 0,
      Word32.orb (Word32.<< (b 1, 0w8),
      Word32.orb (Word32.<< (b 2, 0w16),
                  Word32.<< (b 3, 0w24))))
    end

  type state = {
    seed : Word32.word,
    totalLen : Word32.word,
    largeLen : bool,
    v1 : Word32.word,
    v2 : Word32.word,
    v3 : Word32.word,
    v4 : Word32.word,
    mem : Word8Vector.vector
  }

  fun init (seed : value) : state =
    {seed = seed,
     totalLen = 0w0,
     largeLen = false,
     v1 = Word32.+ (Word32.+ (seed, prime1), prime2),
     v2 = Word32.+ (seed, prime2),
     v3 = seed,
     v4 = Word32.- (seed, prime1),
     mem = emptyVec}

  fun updateSlice (st : state, sl : Word8VectorSlice.slice) : state =
    let
      val (vec, start, len) = Word8VectorSlice.base sl
    in
      if len = 0 then st
      else
        let
          val mem = #mem st
          val ml = Word8Vector.length mem
          val totalLen' = Word32.+ (#totalLen st, Word32.fromInt len)
          val largeLen' = #largeLen st orelse len >= 16 orelse ml + len >= 16
          val stop = start + len
        in
          if ml + len < 16 then
            let
              val mem' =
                Word8Vector.tabulate (ml + len, fn i =>
                  if i < ml then Word8Vector.sub (mem, i)
                  else Word8Vector.sub (vec, start + (i - ml)))
            in
              {seed = #seed st,
               totalLen = totalLen',
               largeLen = largeLen',
               v1 = #v1 st,
               v2 = #v2 st,
               v3 = #v3 st,
               v4 = #v4 st,
               mem = mem'}
            end
          else
            let
              val (cur, a1, a2, a3, a4) =
                if ml > 0 then
                  let
                    val need = 16 - ml
                    fun laneByte k =
                      if k < ml then Word8Vector.sub (mem, k)
                      else Word8Vector.sub (vec, start + (k - ml))
                    fun laneAt off =
                      let
                        fun b k = Word32.fromInt (Word8.toInt (laneByte (off + k)))
                      in
                        Word32.orb (b 0,
                        Word32.orb (Word32.<< (b 1, 0w8),
                        Word32.orb (Word32.<< (b 2, 0w16),
                                    Word32.<< (b 3, 0w24))))
                      end
                  in
                    (start + need,
                     round (#v1 st, laneAt 0),
                     round (#v2 st, laneAt 4),
                     round (#v3 st, laneAt 8),
                     round (#v4 st, laneAt 12))
                  end
                else
                  (start, #v1 st, #v2 st, #v3 st, #v4 st)

              fun stripes (p, s1, s2, s3, s4) =
                if p + 16 <= stop then
                  stripes (p + 16,
                           round (s1, getU32LEVec (vec, p)),
                           round (s2, getU32LEVec (vec, p + 4)),
                           round (s3, getU32LEVec (vec, p + 8)),
                           round (s4, getU32LEVec (vec, p + 12)))
                else
                  (p, s1, s2, s3, s4)

              val (remPos, v1', v2', v3', v4') = stripes (cur, a1, a2, a3, a4)
              val rem = stop - remPos
              val mem' =
                if rem = 0 then emptyVec
                else Word8Vector.tabulate (rem, fn i => Word8Vector.sub (vec, remPos + i))
            in
              {seed = #seed st,
               totalLen = totalLen',
               largeLen = largeLen',
               v1 = v1',
               v2 = v2',
               v3 = v3',
               v4 = v4',
               mem = mem'}
            end
        end
    end

  fun update (st : state, v : Word8Vector.vector) : state =
    updateSlice (st, Word8VectorSlice.full v)

  val byteVecs : Word8Vector.vector vector =
    Vector.tabulate (256, fn i => Word8Vector.fromList [Word8.fromInt i])

  fun updateByte (st : state, b : Word8.word) : state =
    update (st, Vector.sub (byteVecs, Word8.toInt b))

  fun updateArraySlice (st : state, sl : Word8ArraySlice.slice) : state =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
    in
      if len = 0 then st
      else
        let
          val mem = #mem st
          val ml = Word8Vector.length mem
          val totalLen' = Word32.+ (#totalLen st, Word32.fromInt len)
          val largeLen' = #largeLen st orelse len >= 16 orelse ml + len >= 16
          val stop = start + len
        in
          if ml + len < 16 then
            let
              val mem' =
                Word8Vector.tabulate (ml + len, fn i =>
                  if i < ml then Word8Vector.sub (mem, i)
                  else Word8Array.sub (arr, start + (i - ml)))
            in
              {seed = #seed st,
               totalLen = totalLen',
               largeLen = largeLen',
               v1 = #v1 st,
               v2 = #v2 st,
               v3 = #v3 st,
               v4 = #v4 st,
               mem = mem'}
            end
          else
            let
              val (cur, a1, a2, a3, a4) =
                if ml > 0 then
                  let
                    val need = 16 - ml
                    fun laneByte k =
                      if k < ml then Word8Vector.sub (mem, k)
                      else Word8Array.sub (arr, start + (k - ml))
                    fun laneAt off =
                      let
                        fun b k = Word32.fromInt (Word8.toInt (laneByte (off + k)))
                      in
                        Word32.orb (b 0,
                        Word32.orb (Word32.<< (b 1, 0w8),
                        Word32.orb (Word32.<< (b 2, 0w16),
                                    Word32.<< (b 3, 0w24))))
                      end
                  in
                    (start + need,
                     round (#v1 st, laneAt 0),
                     round (#v2 st, laneAt 4),
                     round (#v3 st, laneAt 8),
                     round (#v4 st, laneAt 12))
                  end
                else
                  (start, #v1 st, #v2 st, #v3 st, #v4 st)

              fun stripes (p, s1, s2, s3, s4) =
                if p + 16 <= stop then
                  stripes (p + 16,
                           round (s1, getU32LEArr (arr, p)),
                           round (s2, getU32LEArr (arr, p + 4)),
                           round (s3, getU32LEArr (arr, p + 8)),
                           round (s4, getU32LEArr (arr, p + 12)))
                else
                  (p, s1, s2, s3, s4)

              val (remPos, v1', v2', v3', v4') = stripes (cur, a1, a2, a3, a4)
              val rem = stop - remPos
              val mem' =
                if rem = 0 then emptyVec
                else Word8Vector.tabulate (rem, fn i => Word8Array.sub (arr, remPos + i))
            in
              {seed = #seed st,
               totalLen = totalLen',
               largeLen = largeLen',
               v1 = v1',
               v2 = v2',
               v3 = v3',
               v4 = v4',
               mem = mem'}
            end
        end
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
      val mem = #mem st
      val ml = Word8Vector.length mem

      fun lanes (i, h) =
        if i + 4 <= ml then
          let
            val w = getU32LEVec (mem, i)
            val h' = Word32.* (rotl32 (Word32.+ (h, Word32.* (w, prime3)), 0w17), prime4)
          in
            lanes (i + 4, h')
          end
        else (i, h)
      val (i4, h2) = lanes (0, h1)

      fun tail (i, h) =
        if i >= ml then h
        else
          let
            val b = Word32.fromInt (Word8.toInt (Word8Vector.sub (mem, i)))
            val h' = Word32.* (rotl32 (Word32.+ (h, Word32.* (b, prime5)), 0w11), prime1)
          in
            tail (i + 1, h')
          end
      val h3 = tail (i4, h2)
      val h4 = Word32.* (Word32.xorb (h3, Word32.>> (h3, 0w15)), prime2)
      val h5 = Word32.* (Word32.xorb (h4, Word32.>> (h4, 0w13)), prime3)
    in
      Word32.xorb (h5, Word32.>> (h5, 0w16))
    end

  fun hashSlice (seed : value, sl : Word8VectorSlice.slice) : value =
    finish (updateSlice (init seed, sl))

  fun hash (seed : value, v : Word8Vector.vector) : value =
    hashSlice (seed, Word8VectorSlice.full v)

  fun hashString (seed : value, s : string) : value =
    hash (seed, Byte.stringToBytes s)
end
