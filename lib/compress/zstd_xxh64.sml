(* Internal 64-bit XXH64 streaming checksum (RFC 8878 section 3.1.1.1.2)
   for lib/compress/zstd.sml. Not exported in library.build. *)
structure ZstdXxh64 =
struct
  val prime1 : Word64.word = 0wx9E3779B185EBCA87
  val prime2 : Word64.word = 0wxC2B2AE3D27D4EB4F
  val prime3 : Word64.word = 0wx165667B19E3779F9
  val prime4 : Word64.word = 0wx85EBCA77C2B2AE63
  val prime5 : Word64.word = 0wx27D4EB2F165667C5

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

  fun getU32LEArr (a : Word8Array.array, i : int) : Word64.word =
    let
      fun b k = Word64.fromInt (Word8.toInt (Word8Array.sub (a, i + k)))
    in
      Word64.orb (b 0,
      Word64.orb (Word64.<< (b 1, 0w8),
      Word64.orb (Word64.<< (b 2, 0w16),
                  Word64.<< (b 3, 0w24))))
    end

  type state = {
    totalLen : Word64.word ref,
    v1 : Word64.word ref,
    v2 : Word64.word ref,
    v3 : Word64.word ref,
    v4 : Word64.word ref,
    buf : Word8Array.array,
    bufLen : int ref
  }

  fun new (seed : Word64.word) : state =
    {totalLen = ref 0w0,
     v1 = ref (Word64.+ (Word64.+ (seed, prime1), prime2)),
     v2 = ref (Word64.+ (seed, prime2)),
     v3 = ref seed,
     v4 = ref (Word64.- (seed, prime1)),
     buf = Word8Array.array (32, 0w0),
     bufLen = ref 0}

  fun updateSlice (st : state, sl : Word8VectorSlice.slice) : unit =
    let
      val (vec, baseOff, len) = Word8VectorSlice.base sl
      val stopOff = baseOff + len
      val () = #totalLen st := Word64.+ (!(#totalLen st), Word64.fromInt len)
      val buf = #buf st
      val bufLen = #bufLen st
      val pos = ref baseOff

      (* Complete buffered 32-byte stripe if any *)
      val () =
        if !bufLen > 0 then
          let
            val need = 32 - !bufLen
            val take = Int.min (need, stopOff - !pos)
            fun cp k =
              if k >= take then ()
              else (Word8Array.update (buf, !bufLen + k, Word8Vector.sub (vec, !pos + k)); cp (k + 1))
            val () = cp 0
            val () = bufLen := !bufLen + take
            val () = pos := !pos + take
          in
            if !bufLen = 32 then
              (#v1 st := round (!(#v1 st), getU64LEArr (buf, 0));
               #v2 st := round (!(#v2 st), getU64LEArr (buf, 8));
               #v3 st := round (!(#v3 st), getU64LEArr (buf, 16));
               #v4 st := round (!(#v4 st), getU64LEArr (buf, 24));
               bufLen := 0)
            else ()
          end
        else ()

      fun stripes () =
        if !pos + 32 > stopOff then ()
        else
          let val p = !pos
          in
            #v1 st := round (!(#v1 st), getU64LEVec (vec, p));
            #v2 st := round (!(#v2 st), getU64LEVec (vec, p + 8));
            #v3 st := round (!(#v3 st), getU64LEVec (vec, p + 16));
            #v4 st := round (!(#v4 st), getU64LEVec (vec, p + 24));
            pos := p + 32;
            stripes ()
          end
      val () = stripes ()

      val rem = stopOff - !pos
      fun saveRem k =
        if k >= rem then ()
        else (Word8Array.update (buf, k, Word8Vector.sub (vec, !pos + k)); saveRem (k + 1))
    in
      if rem > 0 then (saveRem 0; bufLen := rem) else ()
    end

  fun finish (st : state) : Word64.word =
    let
      val tl = !(#totalLen st)
      val h0 =
        if Word64.>= (tl, 0w32) then
          let
            val v1 = !(#v1 st)
            val v2 = !(#v2 st)
            val v3 = !(#v3 st)
            val v4 = !(#v4 st)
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
          Word64.+ (!(#v3 st), prime5)
      val h = Word64.+ (h0, tl)
      val buf = #buf st
      val bl = !(#bufLen st)

      fun tail8 (i, acc) =
        if i + 8 > bl then (i, acc)
        else
          let
            val k1 = round (0w0, getU64LEArr (buf, i))
            val acc' = Word64.+ (Word64.* (rotl64 (Word64.xorb (acc, k1), 0w27), prime1), prime4)
          in
            tail8 (i + 8, acc')
          end
      val (i, h) = tail8 (0, h)

      val (i, h) =
        if i + 4 <= bl then
          let
            val w = Word64.* (getU32LEArr (buf, i), prime1)
            val h' = Word64.+ (Word64.* (rotl64 (Word64.xorb (h, w), 0w23), prime2), prime3)
          in
            (i + 4, h')
          end
        else (i, h)

      fun tail1 (j, acc) =
        if j >= bl then acc
        else
          let
            val b = Word64.fromInt (Word8.toInt (Word8Array.sub (buf, j)))
            val acc' = Word64.* (rotl64 (Word64.xorb (acc, Word64.* (b, prime5)), 0w11), prime1)
          in
            tail1 (j + 1, acc')
          end
      val h = tail1 (i, h)

      val h = Word64.* (Word64.xorb (h, Word64.>> (h, 0w33)), prime2)
      val h = Word64.* (Word64.xorb (h, Word64.>> (h, 0w29)), prime3)
      val h = Word64.xorb (h, Word64.>> (h, 0w32))
    in
      h
    end

  fun hash64 (v : Word8Vector.vector) : Word64.word =
    let
      val st = new 0w0
      val () = updateSlice (st, Word8VectorSlice.full v)
    in
      finish st
    end

  fun checksum32 (h : Word64.word) : Word32.word =
    Word32.fromLarge (Word64.toLarge (Word64.andb (h, 0wxFFFFFFFF)))
end
