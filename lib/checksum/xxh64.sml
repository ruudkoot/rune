(* Persistent streaming and one-shot 64-bit xxHash (XXH64). *)

(* Implements: XXHASH where type digest = Word64.word *)
structure Xxh64 :> XXHASH where type digest = Word64.word =
struct
  type digest = Word64.word

  (* Parse 64-bit constants at runtime so SML/NJ 110.99.9 32-bit does not
     corrupt bits 30 and 31 of the low half via compile-time literal folding. *)
  fun fromHex64 (s : string) : Word64.word =
    case StringCvt.scanString (Word64.scan StringCvt.HEX) s of
      SOME w => w
    | NONE => 0w0

  val prime1 : Word64.word = fromHex64 "9E3779B185EBCA87"
  val prime2 : Word64.word = fromHex64 "C2B2AE3D27D4EB4F"
  val prime3 : Word64.word = fromHex64 "165667B19E3779F9"
  val prime4 : Word64.word = fromHex64 "85EBCA77C2B2AE63"
  val prime5 : Word64.word = fromHex64 "27D4EB2F165667C5"

  val emptyVec : Word8Vector.vector = Word8Vector.fromList []

  fun rotl64 (x : Word64.word, r : word) : Word64.word =
    Word64.orb (Word64.<< (x, r), Word64.>> (x, Word.- (0w64, r)))

  fun round (acc : Word64.word, input : Word64.word) : Word64.word =
    Word64.* (rotl64 (Word64.+ (acc, Word64.* (input, prime2)), 0w31), prime1)

  fun mergeRound (acc : Word64.word, v : Word64.word) : Word64.word =
    Word64.+ (Word64.* (Word64.xorb (acc, round (0w0, v)), prime1), prime4)

  fun getU64LEVec (v : Word8Vector.vector, i : int) : Word64.word =
    let
      fun b k = Word64.fromInt (Word8.toInt (Word8Vector.sub (v, i + k)))
    in
      Word64.orb (b 0,
      Word64.orb (Word64.<< (b 1, 0w8),
      Word64.orb (Word64.<< (b 2, 0w16),
      Word64.orb (Word64.<< (b 3, 0w24),
      Word64.orb (Word64.<< (b 4, 0w32),
      Word64.orb (Word64.<< (b 5, 0w40),
      Word64.orb (Word64.<< (b 6, 0w48),
                  Word64.<< (b 7, 0w56))))))))
    end

  fun getU32LEVec (v : Word8Vector.vector, i : int) : Word64.word =
    let
      fun b k = Word64.fromInt (Word8.toInt (Word8Vector.sub (v, i + k)))
    in
      Word64.orb (b 0,
      Word64.orb (Word64.<< (b 1, 0w8),
      Word64.orb (Word64.<< (b 2, 0w16),
                  Word64.<< (b 3, 0w24))))
    end

  fun getU64LEArr (a : Word8Array.array, i : int) : Word64.word =
    let
      fun b k = Word64.fromInt (Word8.toInt (Word8Array.sub (a, i + k)))
    in
      Word64.orb (b 0,
      Word64.orb (Word64.<< (b 1, 0w8),
      Word64.orb (Word64.<< (b 2, 0w16),
      Word64.orb (Word64.<< (b 3, 0w24),
      Word64.orb (Word64.<< (b 4, 0w32),
      Word64.orb (Word64.<< (b 5, 0w40),
      Word64.orb (Word64.<< (b 6, 0w48),
                  Word64.<< (b 7, 0w56))))))))
    end

  type state = {
    seed : Word64.word,
    totalLen : Word64.word,
    largeLen : bool,
    v1 : Word64.word,
    v2 : Word64.word,
    v3 : Word64.word,
    v4 : Word64.word,
    mem : Word8Vector.vector
  }

  fun init (seed : digest) : state =
    {seed = seed,
     totalLen = 0w0,
     largeLen = false,
     v1 = Word64.+ (Word64.+ (seed, prime1), prime2),
     v2 = Word64.+ (seed, prime2),
     v3 = seed,
     v4 = Word64.- (seed, prime1),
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
          val totalLen' = Word64.+ (#totalLen st, Word64.fromInt len)
          val largeLen' = #largeLen st orelse len >= 32 orelse ml + len >= 32
          val stop = start + len
        in
          if ml + len < 32 then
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
                    val need = 32 - ml
                    fun laneByte k =
                      if k < ml then Word8Vector.sub (mem, k)
                      else Word8Vector.sub (vec, start + (k - ml))
                    fun laneAt off =
                      let
                        fun b k = Word64.fromInt (Word8.toInt (laneByte (off + k)))
                      in
                        Word64.orb (b 0,
                        Word64.orb (Word64.<< (b 1, 0w8),
                        Word64.orb (Word64.<< (b 2, 0w16),
                        Word64.orb (Word64.<< (b 3, 0w24),
                        Word64.orb (Word64.<< (b 4, 0w32),
                        Word64.orb (Word64.<< (b 5, 0w40),
                        Word64.orb (Word64.<< (b 6, 0w48),
                                    Word64.<< (b 7, 0w56))))))))
                      end
                  in
                    (start + need,
                     round (#v1 st, laneAt 0),
                     round (#v2 st, laneAt 8),
                     round (#v3 st, laneAt 16),
                     round (#v4 st, laneAt 24))
                  end
                else
                  (start, #v1 st, #v2 st, #v3 st, #v4 st)

              fun stripes (p, s1, s2, s3, s4) =
                if p + 32 <= stop then
                  stripes (p + 32,
                           round (s1, getU64LEVec (vec, p)),
                           round (s2, getU64LEVec (vec, p + 8)),
                           round (s3, getU64LEVec (vec, p + 16)),
                           round (s4, getU64LEVec (vec, p + 24)))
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

  fun updateArraySlice (st : state, sl : Word8ArraySlice.slice) : state =
    let
      val (arr, start, len) = Word8ArraySlice.base sl
    in
      if len = 0 then st
      else
        let
          val mem = #mem st
          val ml = Word8Vector.length mem
          val totalLen' = Word64.+ (#totalLen st, Word64.fromInt len)
          val largeLen' = #largeLen st orelse len >= 32 orelse ml + len >= 32
          val stop = start + len
        in
          if ml + len < 32 then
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
                    val need = 32 - ml
                    fun laneByte k =
                      if k < ml then Word8Vector.sub (mem, k)
                      else Word8Array.sub (arr, start + (k - ml))
                    fun laneAt off =
                      let
                        fun b k = Word64.fromInt (Word8.toInt (laneByte (off + k)))
                      in
                        Word64.orb (b 0,
                        Word64.orb (Word64.<< (b 1, 0w8),
                        Word64.orb (Word64.<< (b 2, 0w16),
                        Word64.orb (Word64.<< (b 3, 0w24),
                        Word64.orb (Word64.<< (b 4, 0w32),
                        Word64.orb (Word64.<< (b 5, 0w40),
                        Word64.orb (Word64.<< (b 6, 0w48),
                                    Word64.<< (b 7, 0w56))))))))
                      end
                  in
                    (start + need,
                     round (#v1 st, laneAt 0),
                     round (#v2 st, laneAt 8),
                     round (#v3 st, laneAt 16),
                     round (#v4 st, laneAt 24))
                  end
                else
                  (start, #v1 st, #v2 st, #v3 st, #v4 st)

              fun stripes (p, s1, s2, s3, s4) =
                if p + 32 <= stop then
                  stripes (p + 32,
                           round (s1, getU64LEArr (arr, p)),
                           round (s2, getU64LEArr (arr, p + 8)),
                           round (s3, getU64LEArr (arr, p + 16)),
                           round (s4, getU64LEArr (arr, p + 24)))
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

  fun finish (st : state) : digest =
    let
      val tl = #totalLen st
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
      val h = Word64.+ (h0, tl)
      val mem = #mem st
      val ml = Word8Vector.length mem

      fun tail8 (i, acc) =
        if i + 8 > ml then (i, acc)
        else
          let
            val k1 = round (0w0, getU64LEVec (mem, i))
            val acc' = Word64.+ (Word64.* (rotl64 (Word64.xorb (acc, k1), 0w27), prime1), prime4)
          in
            tail8 (i + 8, acc')
          end
      val (i, h) = tail8 (0, h)

      val (i, h) =
        if i + 4 <= ml then
          let
            val w = Word64.* (getU32LEVec (mem, i), prime1)
            val h' = Word64.+ (Word64.* (rotl64 (Word64.xorb (h, w), 0w23), prime2), prime3)
          in
            (i + 4, h')
          end
        else (i, h)

      fun tail1 (j, acc) =
        if j >= ml then acc
        else
          let
            val b = Word64.fromInt (Word8.toInt (Word8Vector.sub (mem, j)))
            val acc' = Word64.* (rotl64 (Word64.xorb (acc, Word64.* (b, prime5)), 0w11), prime1)
          in
            tail1 (j + 1, acc')
          end
      val h = tail1 (i, h)

      val h = Word64.* (Word64.xorb (h, Word64.>> (h, 0w33)), prime2)
      val h = Word64.* (Word64.xorb (h, Word64.>> (h, 0w29)), prime3)
    in
      Word64.xorb (h, Word64.>> (h, 0w32))
    end

  fun hashSlice (seed : digest, sl : Word8VectorSlice.slice) : digest =
    finish (updateSlice (init seed, sl))

  fun hash (seed : digest, v : Word8Vector.vector) : digest =
    hashSlice (seed, Word8VectorSlice.full v)

  fun hashString (seed : digest, s : string) : digest =
    hash (seed, Byte.stringToBytes s)
end
