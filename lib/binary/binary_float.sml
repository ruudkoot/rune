(* BinaryFloat: pure-SML IEEE-754 binary32 and binary64 byte packing with
   exact round-to-nearest-even, subnormals, signed zero, infinity, and NaN
   across all six native SML hosts and Rune.

   Implements: BINARY_FLOAT *)
structure BinaryFloat :> BINARY_FLOAT =
struct
  (* Exact binary64 powers of two built by repeated squaring (immune to decimal
     literal parsing bugs, SML/NJ Real.fromManExp subnormal bugs, and Poly/ML
     wide-exponent bugs). *)
  val p2_1 = 2.0
  val p2_2 = p2_1 * p2_1
  val p2_4 = p2_2 * p2_2
  val p2_8 = p2_4 * p2_4
  val p2_16 = p2_8 * p2_8
  val p2_32 = p2_16 * p2_16
  val p2_64 = p2_32 * p2_32
  val p2_128 = p2_64 * p2_64
  val p2_256 = p2_128 * p2_128
  val p2_512 = p2_256 * p2_256

  val m2_1 = 0.5
  val m2_2 = m2_1 * m2_1
  val m2_4 = m2_2 * m2_2
  val m2_8 = m2_4 * m2_4
  val m2_16 = m2_8 * m2_8
  val m2_32 = m2_16 * m2_16
  val m2_64 = m2_32 * m2_32
  val m2_128 = m2_64 * m2_64
  val m2_256 = m2_128 * m2_128
  val m2_512 = m2_256 * m2_256

  val p2_26 = p2_16 * p2_8 * p2_2
  val m2_26 = m2_16 * m2_8 * m2_2
  val p2_53 = p2_32 * p2_16 * p2_4 * p2_1

  val negZero : real = Real.copySign (0.0, ~1.0)
  val posNan : real = Real.copySign (Real.posInf - Real.posInf, 1.0)
  val negNan : real = Real.copySign (posNan, ~1.0)
  val signMask32 : Word32.word = 0wx80000000

  fun mkNan (neg : bool) : real =
    if neg then negNan else posNan

  fun scalePos (x : real, k : int) : real =
    let
      fun peel512 (v, r) =
        if r >= 512 then peel512 (v * p2_512, r - 512) else (v, r)
      val (v0, r) = peel512 (x, k)
      val w = Word.fromInt r
      val v1 = if Word.andb (w, 0w1) <> 0w0 then v0 * p2_1 else v0
      val v2 = if Word.andb (w, 0w2) <> 0w0 then v1 * p2_2 else v1
      val v3 = if Word.andb (w, 0w4) <> 0w0 then v2 * p2_4 else v2
      val v4 = if Word.andb (w, 0w8) <> 0w0 then v3 * p2_8 else v3
      val v5 = if Word.andb (w, 0w16) <> 0w0 then v4 * p2_16 else v4
      val v6 = if Word.andb (w, 0w32) <> 0w0 then v5 * p2_32 else v5
      val v7 = if Word.andb (w, 0w64) <> 0w0 then v6 * p2_64 else v6
      val v8 = if Word.andb (w, 0w128) <> 0w0 then v7 * p2_128 else v7
      val v9 = if Word.andb (w, 0w256) <> 0w0 then v8 * p2_256 else v8
    in
      v9
    end

  fun scaleNeg (x : real, k : int) : real =
    let
      fun peel512 (v, r) =
        if r >= 512 then peel512 (v * m2_512, r - 512) else (v, r)
      val (v0, r) = peel512 (x, k)
      val w = Word.fromInt r
      val v1 = if Word.andb (w, 0w256) <> 0w0 then v0 * m2_256 else v0
      val v2 = if Word.andb (w, 0w128) <> 0w0 then v1 * m2_128 else v1
      val v3 = if Word.andb (w, 0w64) <> 0w0 then v2 * m2_64 else v2
      val v4 = if Word.andb (w, 0w32) <> 0w0 then v3 * m2_32 else v3
      val v5 = if Word.andb (w, 0w16) <> 0w0 then v4 * m2_16 else v4
      val v6 = if Word.andb (w, 0w8) <> 0w0 then v5 * m2_8 else v5
      val v7 = if Word.andb (w, 0w4) <> 0w0 then v6 * m2_4 else v6
      val v8 = if Word.andb (w, 0w2) <> 0w0 then v7 * m2_2 else v7
      val v9 = if Word.andb (w, 0w1) <> 0w0 then v8 * m2_1 else v8
    in
      v9
    end

  fun scalePow2 (x : real, e : int) : real =
    if e = 0 then x
    else if e > 0 then scalePos (x, e)
    else scaleNeg (x, ~e)

  (* Extract exact 53-bit significand (sHi : bits 52..32, sLo : bits 31..0) and
     unbiased exponent e (ax = (sHi*2^32 + sLo) * 2^(e - 52)) for finite ax > 0. *)
  fun decomposePos (ax : real) : Word32.word * Word32.word * int =
    let
      val {man, exp} = Real.toManExp ax
      val scaled = man * p2_53
      val hi = Real.trunc (scaled * m2_26)
      val lo = Real.trunc (scaled - Real.fromInt hi * p2_26)
      val sHi = Word32.fromInt (hi div 64)
      val sLo = Word32.orb (Word32.<< (Word32.fromInt (hi mod 64), 0w26),
                            Word32.fromInt lo)
    in
      (sHi, sLo, exp - 1)
    end

  (* ---- IEEE-754 binary32 <-> real ---- *)

  fun bits32ToReal (w : Word32.word) : real =
    let
      val neg = Word32.andb (w, signMask32) <> 0w0
      val exp = Word32.toInt (Word32.andb (Word32.>> (w, 0w23), 0wxFF))
      val frac = Word32.toInt (Word32.andb (w, 0wx7FFFFF))
    in
      if exp = 255 then
        if frac = 0 then (if neg then Real.negInf else Real.posInf)
        else mkNan neg
      else if exp = 0 then
        if frac = 0 then (if neg then negZero else 0.0)
        else
          let val mag = scalePow2 (Real.fromInt frac, ~149)
          in if neg then ~mag else mag end
      else
        let val mag = scalePow2 (Real.fromInt (8388608 + frac), exp - 150)
        in if neg then ~mag else mag end
    end

  fun realToBits32 (x : real) : Word32.word =
    let
      val signBit : Word32.word = if Real.signBit x then signMask32 else 0w0
    in
      if Real.isNan x then Word32.orb (signBit, 0wx7FC00000)
      else if not (Real.isFinite x) then Word32.orb (signBit, 0wx7F800000)
      else if Real.== (x, 0.0) then signBit
      else
        let
          val (sHi, sLo, e) = decomposePos (Real.abs x)
        in
          if e > 127 then Word32.orb (signBit, 0wx7F800000)
          else if e < ~150 then signBit
          else if e >= ~126 then
            let
              (* Normal binary32: round 53-bit significand right by 29 bits (ties-to-even). *)
              val q = Word32.orb (Word32.<< (sHi, 0w3), Word32.>> (sLo, 0w29))
              val rem = Word32.andb (sLo, 0wx1FFFFFFF)
              val half : Word32.word = 0wx10000000
              val roundUp =
                Word32.> (rem, half)
                orelse (rem = half andalso Word32.andb (q, 0w1) <> 0w0)
              val m = if roundUp then Word32.+ (q, 0w1) else q
            in
              if m = 0wx01000000 then
                let val eNext = e + 1
                in
                  if eNext > 127 then Word32.orb (signBit, 0wx7F800000)
                  else Word32.orb (signBit, Word32.<< (Word32.fromInt (eNext + 127), 0w23))
                end
              else
                Word32.orb (signBit,
                  Word32.orb (Word32.<< (Word32.fromInt (e + 127), 0w23),
                              Word32.andb (m, 0wx7FFFFF)))
            end
          else
            let
              (* Subnormal binary32: shift = 29 + (~126 - e) = ~97 - e, in 30..53. *)
              val shift = ~97 - e
            in
              if shift < 32 then
                let
                  val sh = Word.fromInt shift
                  val q = Word32.orb (Word32.<< (sHi, Word.fromInt (32 - shift)),
                                      Word32.>> (sLo, sh))
                  val half = Word32.<< (0w1 : Word32.word, Word.fromInt (shift - 1))
                  val mask = Word32.- (Word32.<< (0w1 : Word32.word, sh), 0w1)
                  val rem = Word32.andb (sLo, mask)
                  val roundUp =
                    Word32.> (rem, half)
                    orelse (rem = half andalso Word32.andb (q, 0w1) <> 0w0)
                  val m = if roundUp then Word32.+ (q, 0w1) else q
                in
                  (* If m carries from 0x007FFFFF to 0x00800000, that bit pattern is
                     automatically the smallest normal (exp=1, frac=0). *)
                  Word32.orb (signBit, m)
                end
              else if shift = 32 then
                let
                  val q = sHi
                  val half : Word32.word = 0wx80000000
                  val roundUp =
                    Word32.> (sLo, half)
                    orelse (sLo = half andalso Word32.andb (q, 0w1) <> 0w0)
                  val m = if roundUp then Word32.+ (q, 0w1) else q
                in
                  Word32.orb (signBit, m)
                end
              else if shift <= 52 then
                let
                  val k = shift - 32
                  val kw = Word.fromInt k
                  val q = Word32.>> (sHi, kw)
                  val halfHi = Word32.<< (0w1 : Word32.word, Word.fromInt (k - 1))
                  val maskHi = Word32.- (Word32.<< (0w1 : Word32.word, kw), 0w1)
                  val remHi = Word32.andb (sHi, maskHi)
                  val roundUp =
                    Word32.> (remHi, halfHi)
                    orelse (remHi = halfHi andalso (sLo <> 0w0 orelse Word32.andb (q, 0w1) <> 0w0))
                  val m = if roundUp then Word32.+ (q, 0w1) else q
                in
                  Word32.orb (signBit, m)
                end
              else
                (* shift = 53 (e = ~150): exact tie 2^-150 rounds to 0; strictly above rounds to 1. *)
                if sHi <> 0wx00100000 orelse sLo <> 0w0 then
                  Word32.orb (signBit, 0w1)
                else
                  signBit
            end
        end
    end

  (* ---- IEEE-754 binary64 <-> real ---- *)

  fun bits64ToReal (hi : Word32.word, lo : Word32.word) : real =
    let
      val neg = Word32.andb (hi, signMask32) <> 0w0
      val exp = Word32.toInt (Word32.andb (Word32.>> (hi, 0w20), 0wx7FF))
      val fracHi20 = Word32.toInt (Word32.andb (hi, 0wxFFFFF))
      val loHi16 = Word32.toInt (Word32.>> (lo, 0w16))
      val loLo16 = Word32.toInt (Word32.andb (lo, 0wxFFFF))
    in
      if exp = 2047 then
        if fracHi20 = 0 andalso lo = 0w0 then (if neg then Real.negInf else Real.posInf)
        else mkNan neg
      else if exp = 0 then
        if fracHi20 = 0 andalso lo = 0w0 then (if neg then negZero else 0.0)
        else
          let
            val m = (Real.fromInt fracHi20 * 65536.0 + Real.fromInt loHi16) * 65536.0
                    + Real.fromInt loLo16
            val mag = scalePow2 (m, ~1074)
          in
            if neg then ~mag else mag
          end
      else
        let
          val m = (Real.fromInt (1048576 + fracHi20) * 65536.0 + Real.fromInt loHi16) * 65536.0
                  + Real.fromInt loLo16
          val mag = scalePow2 (m, exp - 1075)
        in
          if neg then ~mag else mag
        end
    end

  fun realToBits64 (x : real) : Word32.word * Word32.word =
    let
      val signBit : Word32.word = if Real.signBit x then signMask32 else 0w0
    in
      if Real.isNan x then (Word32.orb (signBit, 0wx7FF80000), 0w0)
      else if not (Real.isFinite x) then (Word32.orb (signBit, 0wx7FF00000), 0w0)
      else if Real.== (x, 0.0) then (signBit, 0w0)
      else
        let
          val (sHi, sLo, e) = decomposePos (Real.abs x)
        in
          if e >= ~1022 then
            let
              val fracHi20 = Word32.andb (sHi, 0wxFFFFF)
              val be = Word32.<< (Word32.fromInt (e + 1023), 0w20)
            in
              (Word32.orb (signBit, Word32.orb (be, fracHi20)), sLo)
            end
          else
            let
              val shift = ~1022 - e
            in
              if shift < 32 then
                let
                  val sh = Word.fromInt shift
                  val rsh = Word.fromInt (32 - shift)
                  val fHi = Word32.>> (sHi, sh)
                  val fLo = Word32.orb (Word32.>> (sLo, sh), Word32.<< (sHi, rsh))
                in
                  (Word32.orb (signBit, fHi), fLo)
                end
              else
                (signBit, Word32.>> (sHi, Word.fromInt (shift - 32)))
            end
        end
    end

  (* ---- Public vector/array readers and writers ---- *)

  fun checkVec8 (v : Word8Vector.vector, i : int) : unit =
    if i < 0 orelse i > Word8Vector.length v - 8 then raise Subscript else ()

  fun checkArr8 (a : Word8Array.array, i : int) : unit =
    if i < 0 orelse i > Word8Array.length a - 8 then raise Subscript else ()

  fun getF32BE (v, i) = bits32ToReal (Binary.getU32BE (v, i))

  fun getF32LE (v, i) = bits32ToReal (Binary.getU32LE (v, i))

  fun getF64BE (v, i) =
    (checkVec8 (v, i);
     bits64ToReal (Binary.getU32BE (v, i), Binary.getU32BE (v, i + 4)))

  fun getF64LE (v, i) =
    (checkVec8 (v, i);
     bits64ToReal (Binary.getU32LE (v, i + 4), Binary.getU32LE (v, i)))

  fun getF32 Binary.BigEndian = getF32BE
    | getF32 Binary.LittleEndian = getF32LE

  fun getF64 Binary.BigEndian = getF64BE
    | getF64 Binary.LittleEndian = getF64LE

  fun getF32BEArr (a, i) = bits32ToReal (Binary.getU32BEArr (a, i))

  fun getF32LEArr (a, i) = bits32ToReal (Binary.getU32LEArr (a, i))

  fun getF64BEArr (a, i) =
    (checkArr8 (a, i);
     bits64ToReal (Binary.getU32BEArr (a, i), Binary.getU32BEArr (a, i + 4)))

  fun getF64LEArr (a, i) =
    (checkArr8 (a, i);
     bits64ToReal (Binary.getU32LEArr (a, i + 4), Binary.getU32LEArr (a, i)))

  fun getF32Arr Binary.BigEndian = getF32BEArr
    | getF32Arr Binary.LittleEndian = getF32LEArr

  fun getF64Arr Binary.BigEndian = getF64BEArr
    | getF64Arr Binary.LittleEndian = getF64LEArr

  fun setF32BE (a, i, x) = Binary.setU32BE (a, i, realToBits32 x)

  fun setF32LE (a, i, x) = Binary.setU32LE (a, i, realToBits32 x)

  fun setF64BE (a, i, x) =
    let
      val () = checkArr8 (a, i)
      val (hi, lo) = realToBits64 x
    in
      Binary.setU32BE (a, i, hi);
      Binary.setU32BE (a, i + 4, lo)
    end

  fun setF64LE (a, i, x) =
    let
      val () = checkArr8 (a, i)
      val (hi, lo) = realToBits64 x
    in
      Binary.setU32LE (a, i, lo);
      Binary.setU32LE (a, i + 4, hi)
    end

  fun setF32 Binary.BigEndian = setF32BE
    | setF32 Binary.LittleEndian = setF32LE

  fun setF64 Binary.BigEndian = setF64BE
    | setF64 Binary.LittleEndian = setF64LE

  fun encodeF32 (ord, x) =
    let
      val a = Word8Array.array (4, 0w0)
      val () =
        case ord of
          Binary.BigEndian => setF32BE (a, 0, x)
        | Binary.LittleEndian => setF32LE (a, 0, x)
    in
      Word8Array.vector a
    end

  fun encodeF64 (ord, x) =
    let
      val a = Word8Array.array (8, 0w0)
      val () =
        case ord of
          Binary.BigEndian => setF64BE (a, 0, x)
        | Binary.LittleEndian => setF64LE (a, 0, x)
    in
      Word8Array.vector a
    end
end
