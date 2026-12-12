(* Internal 32-bit XXH32 streaming checksum (LZ4 Frame Format v1.6.4)
   for lib/compress/lz4.sml. Not exported in library.build. *)
structure Lz4Xxh32 =
struct
  val prime1 : Word32.word = 0wx9E3779B1
  val prime2 : Word32.word = 0wx85EBCA77
  val prime3 : Word32.word = 0wxC2B2AE3D
  val prime4 : Word32.word = 0wx27D4EB2F
  val prime5 : Word32.word = 0wx165667B1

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
    totalLen : Word32.word ref,
    largeLen : bool ref,
    v1 : Word32.word ref,
    v2 : Word32.word ref,
    v3 : Word32.word ref,
    v4 : Word32.word ref,
    mem : Word8Array.array,
    memLen : int ref
  }

  fun new (seed : Word32.word) : state =
    {seed = seed,
     totalLen = ref 0w0,
     largeLen = ref false,
     v1 = ref (Word32.+ (Word32.+ (seed, prime1), prime2)),
     v2 = ref (Word32.+ (seed, prime2)),
     v3 = ref seed,
     v4 = ref (Word32.- (seed, prime1)),
     mem = Word8Array.array (16, 0w0),
     memLen = ref 0}

  fun updateSlice (st : state, sl : Word8VectorSlice.slice) : unit =
    let
      val (vec, start, len) = Word8VectorSlice.base sl
    in
      if len = 0 then ()
      else
        let
          val () = #totalLen st := Word32.+ (!(#totalLen st), Word32.fromInt len)
          val () = if len >= 16 orelse !(#memLen st) + len >= 16 then #largeLen st := true else ()
          val stop = start + len
          val cur = ref start
          val ml = !(#memLen st)
          val () =
            if ml > 0 then
              let
                val need = Int.min (16 - ml, len)
                fun cp i =
                  if i >= need then ()
                  else (Word8Array.update (#mem st, ml + i, Word8Vector.sub (vec, start + i)); cp (i + 1))
                val () = cp 0
                val () = cur := start + need
                val () = #memLen st := ml + need
              in
                if ml + need = 16 then
                  (#v1 st := round (!(#v1 st), getU32LEArr (#mem st, 0));
                   #v2 st := round (!(#v2 st), getU32LEArr (#mem st, 4));
                   #v3 st := round (!(#v3 st), getU32LEArr (#mem st, 8));
                   #v4 st := round (!(#v4 st), getU32LEArr (#mem st, 12));
                   #memLen st := 0)
                else ()
              end
            else ()

          fun stripes p =
            if p + 16 <= stop then
              (#v1 st := round (!(#v1 st), getU32LEVec (vec, p));
               #v2 st := round (!(#v2 st), getU32LEVec (vec, p + 4));
               #v3 st := round (!(#v3 st), getU32LEVec (vec, p + 8));
               #v4 st := round (!(#v4 st), getU32LEVec (vec, p + 12));
               stripes (p + 16))
            else p

          val remPos = stripes (!cur)
          val rem = stop - remPos
          fun saveRem i =
            if i >= rem then ()
            else (Word8Array.update (#mem st, i, Word8Vector.sub (vec, remPos + i)); saveRem (i + 1))
        in
          if rem > 0 then (saveRem 0; #memLen st := rem) else ()
        end
    end

  fun finish (st : state) : Word32.word =
    let
      val h0 =
        if !(#largeLen st) then
          Word32.+ (Word32.+ (rotl32 (!(#v1 st), 0w1), rotl32 (!(#v2 st), 0w7)),
                    Word32.+ (rotl32 (!(#v3 st), 0w12), rotl32 (!(#v4 st), 0w18)))
        else
          Word32.+ (#seed st, prime5)
      val h1 = Word32.+ (h0, !(#totalLen st))
      val ml = !(#memLen st)
      fun lanes (i, h) =
        if i + 4 <= ml then
          let
            val w = getU32LEArr (#mem st, i)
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
            val b = Word32.fromInt (Word8.toInt (Word8Array.sub (#mem st, i)))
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

  fun computeSlice (seed : Word32.word, sl : Word8VectorSlice.slice) : Word32.word =
    let
      val st = new seed
      val () = updateSlice (st, sl)
    in
      finish st
    end

  fun compute (seed : Word32.word, v : Word8Vector.vector) : Word32.word =
    computeSlice (seed, Word8VectorSlice.full v)
end
