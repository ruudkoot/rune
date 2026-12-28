(* Bit-exact GGML, K-Quant, IQ, and TQ block quantization, dequantization, and
   fused integer-activation quantized matrix multiplication kernels.

   Implements: GGUF_QUANT *)
structure GgufQuant :> GGUF_QUANT =
struct
  structure D = TensorDtype
  structure F16 = D.Float16
  structure BF16 = D.BFloat16

  datatype ggml_type =
      F32
    | F16
    | Q4_0
    | Q4_1
    | Q5_0
    | Q5_1
    | Q8_0
    | Q8_1
    | Q2_K
    | Q3_K
    | Q4_K
    | Q5_K
    | Q6_K
    | Q8_K
    | IQ4_NL
    | IQ4_XS
    | TQ1_0
    | TQ2_0
    | I8
    | I16
    | I32
    | I64
    | F64
    | BF16

  type qtensor = {
    qtype : ggml_type,
    shape : int list,
    bytes : Word8Vector.vector
  }

  (* ---- Lookup Tables ---- *)

  val iq4nlTable : int vector =
    Vector.fromList [~127, ~104, ~83, ~65, ~49, ~35, ~22, ~10, 1, 13, 25, 38, 53, 69, 89, 113]

  val pow3Table : int vector =
    Vector.fromList [1, 3, 9, 27, 81]

  (* ---- Type Metadata & Layout Queries ---- *)

  fun typeToId (qt : ggml_type) : int =
    case qt of
      F32 => 0
    | F16 => 1
    | Q4_0 => 2
    | Q4_1 => 3
    | Q5_0 => 6
    | Q5_1 => 7
    | Q8_0 => 8
    | Q8_1 => 9
    | Q2_K => 10
    | Q3_K => 11
    | Q4_K => 12
    | Q5_K => 13
    | Q6_K => 14
    | Q8_K => 15
    | IQ4_NL => 20
    | IQ4_XS => 23
    | I8 => 24
    | I16 => 25
    | I32 => 26
    | I64 => 27
    | F64 => 28
    | BF16 => 30
    | TQ1_0 => 34
    | TQ2_0 => 35

  fun idToType (id : int) : ggml_type =
    case id of
      0 => F32
    | 1 => F16
    | 2 => Q4_0
    | 3 => Q4_1
    | 6 => Q5_0
    | 7 => Q5_1
    | 8 => Q8_0
    | 9 => Q8_1
    | 10 => Q2_K
    | 11 => Q3_K
    | 12 => Q4_K
    | 13 => Q5_K
    | 14 => Q6_K
    | 15 => Q8_K
    | 20 => IQ4_NL
    | 23 => IQ4_XS
    | 24 => I8
    | 25 => I16
    | 26 => I32
    | 27 => I64
    | 28 => F64
    | 30 => BF16
    | 34 => TQ1_0
    | 35 => TQ2_0
    | _ => NnError.unsupportedError ("GgufQuant.idToType",
             "unsupported GGML type ID " ^ Int.toString id)

  fun typeName (qt : ggml_type) : string =
    case qt of
      F32 => "F32"
    | F16 => "F16"
    | Q4_0 => "Q4_0"
    | Q4_1 => "Q4_1"
    | Q5_0 => "Q5_0"
    | Q5_1 => "Q5_1"
    | Q8_0 => "Q8_0"
    | Q8_1 => "Q8_1"
    | Q2_K => "Q2_K"
    | Q3_K => "Q3_K"
    | Q4_K => "Q4_K"
    | Q5_K => "Q5_K"
    | Q6_K => "Q6_K"
    | Q8_K => "Q8_K"
    | IQ4_NL => "IQ4_NL"
    | IQ4_XS => "IQ4_XS"
    | TQ1_0 => "TQ1_0"
    | TQ2_0 => "TQ2_0"
    | I8 => "I8"
    | I16 => "I16"
    | I32 => "I32"
    | I64 => "I64"
    | F64 => "F64"
    | BF16 => "BF16"

  fun parseTypeName (s : string) : ggml_type option =
    case String.map Char.toUpper s of
      "F32" => SOME F32
    | "F16" => SOME F16
    | "Q4_0" => SOME Q4_0
    | "Q4_1" => SOME Q4_1
    | "Q5_0" => SOME Q5_0
    | "Q5_1" => SOME Q5_1
    | "Q8_0" => SOME Q8_0
    | "Q8_1" => SOME Q8_1
    | "Q2_K" => SOME Q2_K
    | "Q3_K" => SOME Q3_K
    | "Q4_K" => SOME Q4_K
    | "Q5_K" => SOME Q5_K
    | "Q6_K" => SOME Q6_K
    | "Q8_K" => SOME Q8_K
    | "IQ4_NL" => SOME IQ4_NL
    | "IQ4_XS" => SOME IQ4_XS
    | "TQ1_0" => SOME TQ1_0
    | "TQ2_0" => SOME TQ2_0
    | "I8" => SOME I8
    | "I16" => SOME I16
    | "I32" => SOME I32
    | "I64" => SOME I64
    | "F64" => SOME F64
    | "BF16" => SOME BF16
    | _ => NONE

  fun blockSize (qt : ggml_type) : int =
    case qt of
      F32 => 1
    | F16 => 1
    | BF16 => 1
    | F64 => 1
    | I8 => 1
    | I16 => 1
    | I32 => 1
    | I64 => 1
    | Q4_0 => 32
    | Q4_1 => 32
    | Q5_0 => 32
    | Q5_1 => 32
    | Q8_0 => 32
    | Q8_1 => 32
    | IQ4_NL => 32
    | Q2_K => 256
    | Q3_K => 256
    | Q4_K => 256
    | Q5_K => 256
    | Q6_K => 256
    | Q8_K => 256
    | IQ4_XS => 256
    | TQ1_0 => 256
    | TQ2_0 => 256

  fun blockBytes (qt : ggml_type) : int =
    case qt of
      F32 => 4
    | F16 => 2
    | BF16 => 2
    | F64 => 8
    | I8 => 1
    | I16 => 2
    | I32 => 4
    | I64 => 8
    | Q4_0 => 18
    | Q4_1 => 20
    | Q5_0 => 22
    | Q5_1 => 24
    | Q8_0 => 34
    | Q8_1 => 36
    | Q2_K => 84
    | Q3_K => 110
    | Q4_K => 144
    | Q5_K => 176
    | Q6_K => 210
    | Q8_K => 292
    | IQ4_NL => 18
    | IQ4_XS => 136
    | TQ1_0 => 54
    | TQ2_0 => 66

  fun isQuantized (qt : ggml_type) : bool = blockSize qt > 1

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  fun rowBytes (qt : ggml_type) (cols : int) : int =
    let
      val opName = "GgufQuant.rowBytes"
      val bs = blockSize qt
      val bb = blockBytes qt
    in
      if cols < 0 then
        NnError.argError (opName, "negative column count " ^ Int.toString cols)
      else if cols mod bs <> 0 then
        NnError.shapeError (opName,
          "column count " ^ Int.toString cols ^ " is not a multiple of block size "
          ^ Int.toString bs ^ " for " ^ typeName qt)
      else
        let
          val rbInf = IntInf.* (IntInf.fromInt (cols div bs), IntInf.fromInt bb)
        in
          if IntInf.> (rbInf, maxIntInf) then
            NnError.limitError (opName,
              "row byte size " ^ IntInf.toString rbInf ^ " exceeds addressable int range")
          else
            IntInf.toInt rbInf
        end
    end

  fun prodShape (opName : string, shp : int list) : IntInf.int =
    List.foldl (fn (d, acc) =>
      if d < 0 then
        NnError.shapeError (opName, "negative tensor dimension " ^ Int.toString d)
      else
        IntInf.* (acc, IntInf.fromInt d)) (IntInf.fromInt 1) shp

  fun tensorBytes (qt : ggml_type) (shp : int list) : IntInf.int =
    let
      val opName = "GgufQuant.tensorBytes"
      val bs = blockSize qt
      val bb = blockBytes qt
      val elems = prodShape (opName, shp)
    in
      if elems = IntInf.fromInt 0 then IntInf.fromInt 0
      else if IntInf.mod (elems, IntInf.fromInt bs) <> IntInf.fromInt 0 then
        NnError.shapeError (opName,
          "element count " ^ IntInf.toString elems
          ^ " is not a multiple of block size " ^ Int.toString bs
          ^ " for " ^ typeName qt)
      else
        IntInf.* (IntInf.div (elems, IntInf.fromInt bs), IntInf.fromInt bb)
    end

  (* ---- Low-Level Scalar & Half-Precision Helpers ---- *)

  fun getU8 (v : Word8Vector.vector, i : int) : int =
    Word8.toInt (Word8Vector.sub (v, i))

  fun getI8 (v : Word8Vector.vector, i : int) : int =
    let val b = Word8.toInt (Word8Vector.sub (v, i))
    in if b >= 128 then b - 256 else b end

  fun setU8 (a : Word8Array.array, i : int, x : int) : unit =
    Word8Array.update (a, i, Word8.fromInt x)

  fun getF16 (v : Word8Vector.vector, i : int) : real =
    F16.toReal (F16.fromBits (Word16.fromInt (Binary.getU16LE (v, i))))

  fun setF16 (a : Word8Array.array, i : int, r : real) : unit =
    Binary.setU16LE (a, i, Word16.toInt (F16.toBits (F16.fromReal r)))

  fun getBF16 (v : Word8Vector.vector, i : int) : real =
    BF16.toReal (BF16.fromBits (Word16.fromInt (Binary.getU16LE (v, i))))

  fun setBF16 (a : Word8Array.array, i : int, r : real) : unit =
    Binary.setU16LE (a, i, Word16.toInt (BF16.toBits (BF16.fromReal r)))

  fun r32 (x : real) : Real32.real =
    Real32.fromLarge IEEEReal.TO_NEAREST x

  val f16MaxReal : real = 65504.0
  val f32MaxReal : real = 3.4028234663852886e38

  fun clampF16Scale (x : real) : real =
    if Real.isNan x then 0.0
    else if x > f16MaxReal then f16MaxReal
    else if x < ~f16MaxReal then ~f16MaxReal
    else F16.toReal (F16.fromReal x)

  fun clampF32Scale (x : real) : real =
    if Real.isNan x then 0.0
    else if x > f32MaxReal then Real32.toLarge (r32 f32MaxReal)
    else if x < ~f32MaxReal then Real32.toLarge (r32 (~f32MaxReal))
    else Real32.toLarge (r32 x)

  fun safeInvScale (d : real) : real =
    if not (Real.isFinite d) orelse Real.== (d, 0.0) then 0.0 else 1.0 / d

  fun safeRound (x : real, lo : int, hi : int) : int =
    if not (Real.isFinite x) then
      if Real.isNan x then 0
      else if x > 0.0 then hi else lo
    else if x <= Real.fromInt lo then lo
    else if x >= Real.fromInt hi then hi
    else Real.round x

  fun safeRoundInf (x : real, lo : IntInf.int, hi : IntInf.int) : IntInf.int =
    if not (Real.isFinite x) then
      if Real.isNan x then IntInf.fromInt 0
      else if x > 0.0 then hi else lo
    else if x <= Real.fromLargeInt lo then lo
    else if x >= Real.fromLargeInt hi then hi
    else
      let
        val r = Real.realRound x
        val v = Real.toLargeInt IEEEReal.TO_NEAREST r
      in
        if IntInf.< (v, lo) then lo
        else if IntInf.> (v, hi) then hi
        else v
      end

  fun andb (a : int, b : int) : int =
    Word.toInt (Word.andb (Word.fromInt a, Word.fromInt b))

  fun orb (a : int, b : int) : int =
    Word.toInt (Word.orb (Word.fromInt a, Word.fromInt b))

  fun rsh (a : int, s : int) : int =
    Word.toInt (Word.>> (Word.fromInt a, Word.fromInt s))

  fun lsh (a : int, s : int) : int =
    Word.toInt (Word.<< (Word.fromInt a, Word.fromInt s))

  (* Unpack K4 6-bit scale & min for sub-block j in 0..7 *)
  fun getScaleMinK4 (j : int, v : Word8Vector.vector, off : int) : int * int =
    if j < 4 then
      (andb (getU8 (v, off + j), 63),
       andb (getU8 (v, off + j + 4), 63))
    else
      (orb (andb (getU8 (v, off + j + 4), 15), lsh (rsh (getU8 (v, off + j - 4), 6), 4)),
       orb (rsh (getU8 (v, off + j + 4), 4), lsh (rsh (getU8 (v, off + j), 6), 4)))

  (* ---- Block Dequantizers (src byte vector at bOff -> RealArray at outOff) ---- *)

  fun deqQ4_0 (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val d = getF16 (src, bOff)
      fun loop j =
        if j >= 16 then ()
        else
          let
            val b = getU8 (src, bOff + 2 + j)
            val q0 = andb (b, 15) - 8
            val q1 = rsh (b, 4) - 8
            val () = RealArray.update (out, outOff + j, Real.fromInt q0 * d)
            val () = RealArray.update (out, outOff + j + 16, Real.fromInt q1 * d)
          in
            loop (j + 1)
          end
    in
      loop 0
    end

  fun deqQ4_1 (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val d = getF16 (src, bOff)
      val m = getF16 (src, bOff + 2)
      fun loop j =
        if j >= 16 then ()
        else
          let
            val b = getU8 (src, bOff + 4 + j)
            val q0 = andb (b, 15)
            val q1 = rsh (b, 4)
            val () = RealArray.update (out, outOff + j, Real.fromInt q0 * d + m)
            val () = RealArray.update (out, outOff + j + 16, Real.fromInt q1 * d + m)
          in
            loop (j + 1)
          end
    in
      loop 0
    end

  fun deqQ5_0 (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val d = getF16 (src, bOff)
      val qh = Binary.getU32LE (src, bOff + 2)
      fun loop j =
        if j >= 16 then ()
        else
          let
            val b = getU8 (src, bOff + 6 + j)
            val bit0 =
              if Word32.andb (qh, Word32.<< (0w1, Word.fromInt j)) <> 0w0 then 16 else 0
            val bit1 =
              if Word32.andb (qh, Word32.<< (0w1, Word.fromInt (j + 16))) <> 0w0 then 16 else 0
            val q0 = orb (andb (b, 15), bit0) - 16
            val q1 = orb (rsh (b, 4), bit1) - 16
            val () = RealArray.update (out, outOff + j, Real.fromInt q0 * d)
            val () = RealArray.update (out, outOff + j + 16, Real.fromInt q1 * d)
          in
            loop (j + 1)
          end
    in
      loop 0
    end

  fun deqQ5_1 (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val d = getF16 (src, bOff)
      val m = getF16 (src, bOff + 2)
      val qh = Binary.getU32LE (src, bOff + 4)
      fun loop j =
        if j >= 16 then ()
        else
          let
            val b = getU8 (src, bOff + 8 + j)
            val bit0 =
              if Word32.andb (qh, Word32.<< (0w1, Word.fromInt j)) <> 0w0 then 16 else 0
            val bit1 =
              if Word32.andb (qh, Word32.<< (0w1, Word.fromInt (j + 16))) <> 0w0 then 16 else 0
            val q0 = orb (andb (b, 15), bit0)
            val q1 = orb (rsh (b, 4), bit1)
            val () = RealArray.update (out, outOff + j, Real.fromInt q0 * d + m)
            val () = RealArray.update (out, outOff + j + 16, Real.fromInt q1 * d + m)
          in
            loop (j + 1)
          end
    in
      loop 0
    end

  fun deqQ8_0 (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val d = getF16 (src, bOff)
      fun loop j =
        if j >= 32 then ()
        else
          let val q = getI8 (src, bOff + 2 + j)
          in RealArray.update (out, outOff + j, Real.fromInt q * d); loop (j + 1) end
    in
      loop 0
    end

  fun deqQ8_1 (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val d = getF16 (src, bOff)
      fun loop j =
        if j >= 32 then ()
        else
          let val q = getI8 (src, bOff + 4 + j)
          in RealArray.update (out, outOff + j, Real.fromInt q * d); loop (j + 1) end
    in
      loop 0
    end

  fun deqIQ4_NL (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val d = getF16 (src, bOff)
      fun loop j =
        if j >= 16 then ()
        else
          let
            val b = getU8 (src, bOff + 2 + j)
            val v0 = Vector.sub (iq4nlTable, andb (b, 15))
            val v1 = Vector.sub (iq4nlTable, rsh (b, 4))
            val () = RealArray.update (out, outOff + j, Real.fromInt v0 * d)
            val () = RealArray.update (out, outOff + j + 16, Real.fromInt v1 * d)
          in
            loop (j + 1)
          end
    in
      loop 0
    end

  fun deqQ2_K (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val scOff = bOff
      val qsOff = bOff + 16
      val d = getF16 (src, bOff + 80)
      val dmin = getF16 (src, bOff + 82)
      fun doSub16 (is : int, qBase : int, shift : int, yBase : int) : unit =
        let
          val sc = getU8 (src, scOff + is)
          val dl = d * Real.fromInt (andb (sc, 15))
          val ml = dmin * Real.fromInt (rsh (sc, 4))
          fun loopL l =
            if l >= 16 then ()
            else
              let
                val q = andb (rsh (getU8 (src, qBase + l), shift), 3)
              in
                RealArray.update (out, yBase + l, dl * Real.fromInt q - ml);
                loopL (l + 1)
              end
        in
          loopL 0
        end
      fun loopChunk c =
        if c >= 2 then ()
        else
          let
            val qBase = qsOff + 32 * c
            val isBase = 8 * c
            val yChunk = outOff + 128 * c
            fun loopPass p =
              if p >= 4 then ()
              else
                let
                  val shift = 2 * p
                  val is = isBase + 2 * p
                  val yPass = yChunk + 32 * p
                  val () = doSub16 (is, qBase, shift, yPass)
                  val () = doSub16 (is + 1, qBase + 16, shift, yPass + 16)
                in
                  loopPass (p + 1)
                end
          in
            loopPass 0;
            loopChunk (c + 1)
          end
    in
      loopChunk 0
    end

  fun unpackQ3Scales (src : Word8Vector.vector, scOff : int) : int vector =
    let
      val s0 = getU8 (src, scOff)
      val s1 = getU8 (src, scOff + 1)
      val s2 = getU8 (src, scOff + 2)
      val s3 = getU8 (src, scOff + 3)
      val s4 = getU8 (src, scOff + 4)
      val s5 = getU8 (src, scOff + 5)
      val s6 = getU8 (src, scOff + 6)
      val s7 = getU8 (src, scOff + 7)
      val s8 = getU8 (src, scOff + 8)
      val s9 = getU8 (src, scOff + 9)
      val s10 = getU8 (src, scOff + 10)
      val s11 = getU8 (src, scOff + 11)
      fun u (lo, hiByte, hiShift) =
        orb (lo, lsh (andb (rsh (hiByte, hiShift), 3), 4)) - 32
    in
      Vector.fromList [
        u (andb (s0, 15), s8, 0),
        u (andb (s1, 15), s9, 0),
        u (andb (s2, 15), s10, 0),
        u (andb (s3, 15), s11, 0),
        u (andb (s4, 15), s8, 2),
        u (andb (s5, 15), s9, 2),
        u (andb (s6, 15), s10, 2),
        u (andb (s7, 15), s11, 2),
        u (rsh (s0, 4), s8, 4),
        u (rsh (s1, 4), s9, 4),
        u (rsh (s2, 4), s10, 4),
        u (rsh (s3, 4), s11, 4),
        u (rsh (s4, 4), s8, 6),
        u (rsh (s5, 4), s9, 6),
        u (rsh (s6, 4), s10, 6),
        u (rsh (s7, 4), s11, 6)
      ]
    end

  fun deqQ3_K (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val hmOff = bOff
      val qsOff = bOff + 32
      val scOff = bOff + 96
      val dAll = getF16 (src, bOff + 108)
      val scales = unpackQ3Scales (src, scOff)
      fun doSub16 (is : int, qBase : int, hmBase : int, shift : int, mBit : int, yBase : int) : unit =
        let
          val dl = dAll * Real.fromInt (Vector.sub (scales, is))
          fun loopL l =
            if l >= 16 then ()
            else
              let
                val qLow = andb (rsh (getU8 (src, qBase + l), shift), 3)
                val qHigh = if andb (getU8 (src, hmBase + l), mBit) <> 0 then 0 else 4
                val q = qLow - qHigh
              in
                RealArray.update (out, yBase + l, dl * Real.fromInt q);
                loopL (l + 1)
              end
        in
          loopL 0
        end
      fun loopChunk c =
        if c >= 2 then ()
        else
          let
            val qBase = qsOff + 32 * c
            val isBase = 8 * c
            val yChunk = outOff + 128 * c
            fun loopPass p =
              if p >= 4 then ()
              else
                let
                  val shift = 2 * p
                  val mBit = lsh (1, 4 * c + p)
                  val is = isBase + 2 * p
                  val yPass = yChunk + 32 * p
                  val () = doSub16 (is, qBase, hmOff, shift, mBit, yPass)
                  val () = doSub16 (is + 1, qBase + 16, hmOff + 16, shift, mBit, yPass + 16)
                in
                  loopPass (p + 1)
                end
          in
            loopPass 0;
            loopChunk (c + 1)
          end
    in
      loopChunk 0
    end

  fun deqQ4_K (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val d = getF16 (src, bOff)
      val dmin = getF16 (src, bOff + 2)
      val scOff = bOff + 4
      val qsOff = bOff + 16
      fun loopChunk j =
        if j >= 4 then ()
        else
          let
            val is = 2 * j
            val (sc1, m1) = getScaleMinK4 (is, src, scOff)
            val (sc2, m2) = getScaleMinK4 (is + 1, src, scOff)
            val d1 = d * Real.fromInt sc1
            val min1 = dmin * Real.fromInt m1
            val d2 = d * Real.fromInt sc2
            val min2 = dmin * Real.fromInt m2
            val qBase = qsOff + 32 * j
            val yBase = outOff + 64 * j
            fun loopL l =
              if l >= 32 then ()
              else
                let
                  val b = getU8 (src, qBase + l)
                  val () = RealArray.update (out, yBase + l, d1 * Real.fromInt (andb (b, 15)) - min1)
                  val () = RealArray.update (out, yBase + 32 + l, d2 * Real.fromInt (rsh (b, 4)) - min2)
                in
                  loopL (l + 1)
                end
          in
            loopL 0;
            loopChunk (j + 1)
          end
    in
      loopChunk 0
    end

  fun deqQ5_K (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val d = getF16 (src, bOff)
      val dmin = getF16 (src, bOff + 2)
      val scOff = bOff + 4
      val qhOff = bOff + 16
      val qsOff = bOff + 48
      fun loopChunk j =
        if j >= 4 then ()
        else
          let
            val is = 2 * j
            val (sc1, m1) = getScaleMinK4 (is, src, scOff)
            val (sc2, m2) = getScaleMinK4 (is + 1, src, scOff)
            val d1 = d * Real.fromInt sc1
            val min1 = dmin * Real.fromInt m1
            val d2 = d * Real.fromInt sc2
            val min2 = dmin * Real.fromInt m2
            val u1 = lsh (1, 2 * j)
            val u2 = lsh (2, 2 * j)
            val qBase = qsOff + 32 * j
            val yBase = outOff + 64 * j
            fun loopL l =
              if l >= 32 then ()
              else
                let
                  val b = getU8 (src, qBase + l)
                  val hb = getU8 (src, qhOff + l)
                  val q0 = andb (b, 15) + (if andb (hb, u1) <> 0 then 16 else 0)
                  val q1 = rsh (b, 4) + (if andb (hb, u2) <> 0 then 16 else 0)
                  val () = RealArray.update (out, yBase + l, d1 * Real.fromInt q0 - min1)
                  val () = RealArray.update (out, yBase + 32 + l, d2 * Real.fromInt q1 - min2)
                in
                  loopL (l + 1)
                end
          in
            loopL 0;
            loopChunk (j + 1)
          end
    in
      loopChunk 0
    end

  fun deqQ6_K (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val qlOff = bOff
      val qhOff = bOff + 128
      val scOff = bOff + 192
      val d = getF16 (src, bOff + 208)
      fun loopChunk c =
        if c >= 2 then ()
        else
          let
            val ql = qlOff + 64 * c
            val qh = qhOff + 32 * c
            val sc = scOff + 8 * c
            val y = outOff + 128 * c
            fun loopL l =
              if l >= 32 then ()
              else
                let
                  val is = l div 16
                  val b0 = getU8 (src, ql + l)
                  val b1 = getU8 (src, ql + l + 32)
                  val hb = getU8 (src, qh + l)
                  val q1 = orb (andb (b0, 15), lsh (andb (hb, 3), 4)) - 32
                  val q2 = orb (andb (b1, 15), lsh (andb (rsh (hb, 2), 3), 4)) - 32
                  val q3 = orb (rsh (b0, 4), lsh (andb (rsh (hb, 4), 3), 4)) - 32
                  val q4 = orb (rsh (b1, 4), lsh (andb (rsh (hb, 6), 3), 4)) - 32
                  val s0 = d * Real.fromInt (getI8 (src, sc + is))
                  val s2 = d * Real.fromInt (getI8 (src, sc + is + 2))
                  val s4 = d * Real.fromInt (getI8 (src, sc + is + 4))
                  val s6 = d * Real.fromInt (getI8 (src, sc + is + 6))
                  val () = RealArray.update (out, y + l, s0 * Real.fromInt q1)
                  val () = RealArray.update (out, y + l + 32, s2 * Real.fromInt q2)
                  val () = RealArray.update (out, y + l + 64, s4 * Real.fromInt q3)
                  val () = RealArray.update (out, y + l + 96, s6 * Real.fromInt q4)
                in
                  loopL (l + 1)
                end
          in
            loopL 0;
            loopChunk (c + 1)
          end
    in
      loopChunk 0
    end

  fun deqQ8_K (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val d = BinaryFloat.getF32LE (src, bOff)
      fun loop j =
        if j >= 256 then ()
        else
          let val q = getI8 (src, bOff + 4 + j)
          in RealArray.update (out, outOff + j, Real.fromInt q * d); loop (j + 1) end
    in
      loop 0
    end

  fun deqIQ4_XS (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val d = getF16 (src, bOff)
      val scalesH = Binary.getU16LE (src, bOff + 2)
      val scLOff = bOff + 4
      val qsOff = bOff + 8
      fun loopSub ib =
        if ib >= 8 then ()
        else
          let
            val lo = andb (rsh (getU8 (src, scLOff + ib div 2), 4 * (ib mod 2)), 15)
            val hi = lsh (andb (rsh (scalesH, 2 * ib), 3), 4)
            val ls = orb (lo, hi) - 32
            val dl = d * Real.fromInt ls
            val qBase = qsOff + 16 * ib
            val yBase = outOff + 32 * ib
            fun loopJ j =
              if j >= 16 then ()
              else
                let
                  val b = getU8 (src, qBase + j)
                  val v0 = Vector.sub (iq4nlTable, andb (b, 15))
                  val v1 = Vector.sub (iq4nlTable, rsh (b, 4))
                  val () = RealArray.update (out, yBase + j, Real.fromInt v0 * dl)
                  val () = RealArray.update (out, yBase + j + 16, Real.fromInt v1 * dl)
                in
                  loopJ (j + 1)
                end
          in
            loopJ 0;
            loopSub (ib + 1)
          end
    in
      loopSub 0
    end

  fun deqTQ1_0 (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val qsOff = bOff
      val qhOff = bOff + 48
      val d = getF16 (src, bOff + 52)
      fun decodeTrit (qByte : int, p3 : int) : int =
        let
          val q = andb (qByte * p3, 255)
        in
          rsh (q * 3, 8) - 1
        end
      (* First 32 bytes: 5 passes of 32 -> 160 elements *)
      fun loop1 n =
        if n >= 5 then ()
        else
          let
            val p3 = Vector.sub (pow3Table, n)
            val yBase = outOff + 32 * n
            fun loopM m =
              if m >= 32 then ()
              else
                let val t = decodeTrit (getU8 (src, qsOff + m), p3)
                in RealArray.update (out, yBase + m, Real.fromInt t * d); loopM (m + 1) end
          in
            loopM 0; loop1 (n + 1)
          end
      (* Next 16 bytes: 5 passes of 16 -> 80 elements *)
      fun loop2 n =
        if n >= 5 then ()
        else
          let
            val p3 = Vector.sub (pow3Table, n)
            val yBase = outOff + 160 + 16 * n
            fun loopM m =
              if m >= 16 then ()
              else
                let val t = decodeTrit (getU8 (src, qsOff + 32 + m), p3)
                in RealArray.update (out, yBase + m, Real.fromInt t * d); loopM (m + 1) end
          in
            loopM 0; loop2 (n + 1)
          end
      (* Last 4 bytes (qh): 4 passes of 4 -> 16 elements *)
      fun loop3 n =
        if n >= 4 then ()
        else
          let
            val p3 = Vector.sub (pow3Table, n)
            val yBase = outOff + 240 + 4 * n
            fun loopM m =
              if m >= 4 then ()
              else
                let val t = decodeTrit (getU8 (src, qhOff + m), p3)
                in RealArray.update (out, yBase + m, Real.fromInt t * d); loopM (m + 1) end
          in
            loopM 0; loop3 (n + 1)
          end
    in
      loop1 0; loop2 0; loop3 0
    end

  fun deqTQ2_0 (src : Word8Vector.vector, bOff : int, out : RealArray.array, outOff : int) : unit =
    let
      val qsOff = bOff
      val d = getF16 (src, bOff + 64)
      fun loopChunk c =
        if c >= 2 then ()
        else
          let
            val qBase = qsOff + 32 * c
            val yChunk = outOff + 128 * c
            fun loopL l =
              if l >= 4 then ()
              else
                let
                  val shift = 2 * l
                  val yPass = yChunk + 32 * l
                  fun loopM m =
                    if m >= 32 then ()
                    else
                      let
                        val q = andb (rsh (getU8 (src, qBase + m), shift), 3) - 1
                      in
                        RealArray.update (out, yPass + m, Real.fromInt q * d);
                        loopM (m + 1)
                      end
                in
                  loopM 0;
                  loopL (l + 1)
                end
          in
            loopL 0;
            loopChunk (c + 1)
          end
    in
      loopChunk 0
    end

  fun dequantizeBlock (qt : ggml_type, src : Word8Vector.vector, bOff : int,
                       out : RealArray.array, outOff : int) : unit =
    case qt of
      F32 => RealArray.update (out, outOff, BinaryFloat.getF32LE (src, bOff))
    | F16 => RealArray.update (out, outOff, getF16 (src, bOff))
    | BF16 => RealArray.update (out, outOff, getBF16 (src, bOff))
    | F64 => RealArray.update (out, outOff, BinaryFloat.getF64LE (src, bOff))
    | I8 => RealArray.update (out, outOff, Real.fromInt (getI8 (src, bOff)))
    | I16 => RealArray.update (out, outOff, Real.fromInt (Binary.getI16LE (src, bOff)))
    | I32 => RealArray.update (out, outOff, Real.fromInt (Int32.toInt (Binary.getI32LE (src, bOff))))
    | I64 => RealArray.update (out, outOff, Real.fromLargeInt (Binary.getI64LE (src, bOff)))
    | Q4_0 => deqQ4_0 (src, bOff, out, outOff)
    | Q4_1 => deqQ4_1 (src, bOff, out, outOff)
    | Q5_0 => deqQ5_0 (src, bOff, out, outOff)
    | Q5_1 => deqQ5_1 (src, bOff, out, outOff)
    | Q8_0 => deqQ8_0 (src, bOff, out, outOff)
    | Q8_1 => deqQ8_1 (src, bOff, out, outOff)
    | Q2_K => deqQ2_K (src, bOff, out, outOff)
    | Q3_K => deqQ3_K (src, bOff, out, outOff)
    | Q4_K => deqQ4_K (src, bOff, out, outOff)
    | Q5_K => deqQ5_K (src, bOff, out, outOff)
    | Q6_K => deqQ6_K (src, bOff, out, outOff)
    | Q8_K => deqQ8_K (src, bOff, out, outOff)
    | IQ4_NL => deqIQ4_NL (src, bOff, out, outOff)
    | IQ4_XS => deqIQ4_XS (src, bOff, out, outOff)
    | TQ1_0 => deqTQ1_0 (src, bOff, out, outOff)
    | TQ2_0 => deqTQ2_0 (src, bOff, out, outOff)

  fun dequantizeSpanToRealArray (qt : ggml_type, src : Word8Vector.vector, byteOffset : int, n : int)
    : RealArray.array =
    let
      val bs = blockSize qt
      val bb = blockBytes qt
      val nBlocks = n div bs
      val out = RealArray.array (n, 0.0)
      fun loop b =
        if b >= nBlocks then ()
        else (dequantizeBlock (qt, src, byteOffset + b * bb, out, b * bs); loop (b + 1))
      val () = loop 0
    in
      out
    end

  fun realArrayToF32Tensor (opName : string, shp : int list, arr : RealArray.array) : Tensor.f32 =
    let
      val n = RealArray.length arr
      val bytesInf = IntInf.* (IntInf.fromInt n, IntInf.fromInt 4)
      val () =
        if IntInf.> (bytesInf, maxIntInf) then
          NnError.limitError (opName, "dequantized F32 byte size exceeds addressable int range")
        else ()
      val bytes = Word8Array.array (n * 4, 0w0)
      fun loop i =
        if i >= n then ()
        else (BinaryFloat.setF32LE (bytes, i * 4, RealArray.sub (arr, i)); loop (i + 1))
      val () = loop 0
    in
      Tensor.fromBytes D.f32 {shape = shp, order = Tensor.COrder, bytes = Word8Array.vector bytes}
    end

  fun dequantizeRowF32 (qt : ggml_type) (bytes : Word8Vector.vector, byteOffset : int, cols : int) : Tensor.f32 =
    let
      val opName = "GgufQuant.dequantizeRowF32"
      val rb = rowBytes qt cols
      val totalLen = Word8Vector.length bytes
      val () =
        if byteOffset < 0 orelse rb > totalLen orelse byteOffset > totalLen - rb then
          NnError.formatError (opName, "byteOffset/rowBytes out of bounds")
        else ()
    in
      if cols = 0 then Tensor.zeros D.f32 [0]
      else if qt = F32 andalso byteOffset = 0 andalso rb = totalLen then
        Tensor.fromBytes D.f32 {shape = [cols], order = Tensor.COrder, bytes = bytes}
      else if qt = F32 then
        let
          val sl = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, byteOffset, SOME rb))
        in
          Tensor.fromBytes D.f32 {shape = [cols], order = Tensor.COrder, bytes = sl}
        end
      else
        realArrayToF32Tensor (opName, [cols], dequantizeSpanToRealArray (qt, bytes, byteOffset, cols))
    end

  fun dequantizeRowF64 (qt : ggml_type) (bytes : Word8Vector.vector, byteOffset : int, cols : int) : Tensor.f64 =
    let
      val opName = "GgufQuant.dequantizeRowF64"
      val rb = rowBytes qt cols
      val totalLen = Word8Vector.length bytes
      val () =
        if byteOffset < 0 orelse rb > totalLen orelse byteOffset > totalLen - rb then
          NnError.formatError (opName, "byteOffset/rowBytes out of bounds")
        else ()
    in
      if cols = 0 then Tensor.zeros D.f64 [0]
      else
        let
          val arr = dequantizeSpanToRealArray (qt, bytes, byteOffset, cols)
        in
          Tensor.fromRealVector ([cols], RealArray.vector arr)
        end
    end

  fun validateQTensor (opName : string, qt : qtensor) : int =
    let
      val expected = tensorBytes (#qtype qt) (#shape qt)
      val actual = IntInf.fromInt (Word8Vector.length (#bytes qt))
      val () =
        if expected <> actual then
          NnError.formatError (opName,
            "byte length mismatch: expected " ^ IntInf.toString expected ^ " bytes, got "
            ^ IntInf.toString actual)
        else ()
      val elems = prodShape (opName, #shape qt)
      val () =
        if IntInf.> (elems, maxIntInf) then
          NnError.limitError (opName,
            "tensor element count " ^ IntInf.toString elems ^ " exceeds addressable int range")
        else ()
    in
      IntInf.toInt elems
    end

  fun dequantizeF32 (qt : qtensor) : Tensor.f32 =
    let
      val opName = "GgufQuant.dequantizeF32"
      val n = validateQTensor (opName, qt)
    in
      if n = 0 then Tensor.zeros D.f32 (#shape qt)
      else if #qtype qt = F32 then
        Tensor.fromBytes D.f32 {shape = #shape qt, order = Tensor.COrder, bytes = #bytes qt}
      else
        realArrayToF32Tensor (opName, #shape qt, dequantizeSpanToRealArray (#qtype qt, #bytes qt, 0, n))
    end

  fun dequantizeF64 (qt : qtensor) : Tensor.f64 =
    let
      val n = validateQTensor ("GgufQuant.dequantizeF64", qt)
    in
      if n = 0 then Tensor.zeros D.f64 (#shape qt)
      else
        Tensor.fromRealVector (#shape qt,
          RealArray.vector (dequantizeSpanToRealArray (#qtype qt, #bytes qt, 0, n)))
    end

  (* ---- Block Quantizers (RealVector at xOff -> Word8Array at bOff) ---- *)

  fun quantQ4_0 (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      fun findMax (i, amax, maxS) =
        if i >= 32 then (amax, maxS)
        else
          let
            val v = RealVector.sub (x, xOff + i)
            val av = Real.abs v
          in
            if av > amax then findMax (i + 1, av, v)
            else findMax (i + 1, amax, maxS)
          end
      val (_, maxS) = findMax (0, 0.0, 0.0)
      val d = clampF16Scale (maxS / ~8.0)
      val id = safeInvScale d
      val () = setF16 (dst, bOff, d)
      fun loop j =
        if j >= 16 then ()
        else
          let
            val q0 = safeRound (RealVector.sub (x, xOff + j) * id, ~8, 7) + 8
            val q1 = safeRound (RealVector.sub (x, xOff + j + 16) * id, ~8, 7) + 8
          in
            setU8 (dst, bOff + 2 + j, orb (q0, lsh (q1, 4)));
            loop (j + 1)
          end
    in
      loop 0
    end

  fun quantQ4_1 (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      fun findMinMax (i, hasV, mn, mx) =
        if i >= 32 then (if hasV then (mn, mx) else (0.0, 0.0))
        else
          let val v = RealVector.sub (x, xOff + i)
          in
            if Real.isNan v then findMinMax (i + 1, hasV, mn, mx)
            else if not hasV then findMinMax (i + 1, true, v, v)
            else findMinMax (i + 1, true, Real.min (mn, v), Real.max (mx, v))
          end
      val (vmin, vmax) = findMinMax (0, false, 0.0, 0.0)
      val df = clampF16Scale ((vmax - vmin) / 15.0)
      val mf = clampF16Scale vmin
      val id = safeInvScale df
      val () = setF16 (dst, bOff, df)
      val () = setF16 (dst, bOff + 2, mf)
      fun loop j =
        if j >= 16 then ()
        else
          let
            val q0 = safeRound ((RealVector.sub (x, xOff + j) - mf) * id, 0, 15)
            val q1 = safeRound ((RealVector.sub (x, xOff + j + 16) - mf) * id, 0, 15)
          in
            setU8 (dst, bOff + 4 + j, orb (q0, lsh (q1, 4)));
            loop (j + 1)
          end
    in
      loop 0
    end

  fun quantQ5_0 (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      fun findMax (i, amax, maxS) =
        if i >= 32 then (amax, maxS)
        else
          let
            val v = RealVector.sub (x, xOff + i)
            val av = Real.abs v
          in
            if av > amax then findMax (i + 1, av, v)
            else findMax (i + 1, amax, maxS)
          end
      val (_, maxS) = findMax (0, 0.0, 0.0)
      val df = clampF16Scale (maxS / ~16.0)
      val id = safeInvScale df
      val () = setF16 (dst, bOff, df)
      fun loop (j, qhAcc : Word32.word) =
        if j >= 16 then Binary.setU32LE (dst, bOff + 2, qhAcc)
        else
          let
            val q0 = safeRound (RealVector.sub (x, xOff + j) * id, ~16, 15) + 16
            val q1 = safeRound (RealVector.sub (x, xOff + j + 16) * id, ~16, 15) + 16
            val () = setU8 (dst, bOff + 6 + j, orb (andb (q0, 15), lsh (andb (q1, 15), 4)))
            val b0 = if q0 >= 16 then Word32.<< (0w1, Word.fromInt j) else 0w0
            val b1 = if q1 >= 16 then Word32.<< (0w1, Word.fromInt (j + 16)) else 0w0
          in
            loop (j + 1, Word32.orb (qhAcc, Word32.orb (b0, b1)))
          end
    in
      loop (0, 0w0)
    end

  fun quantQ5_1 (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      fun findMinMax (i, hasV, mn, mx) =
        if i >= 32 then (if hasV then (mn, mx) else (0.0, 0.0))
        else
          let val v = RealVector.sub (x, xOff + i)
          in
            if Real.isNan v then findMinMax (i + 1, hasV, mn, mx)
            else if not hasV then findMinMax (i + 1, true, v, v)
            else findMinMax (i + 1, true, Real.min (mn, v), Real.max (mx, v))
          end
      val (vmin, vmax) = findMinMax (0, false, 0.0, 0.0)
      val df = clampF16Scale ((vmax - vmin) / 31.0)
      val mf = clampF16Scale vmin
      val id = safeInvScale df
      val () = setF16 (dst, bOff, df)
      val () = setF16 (dst, bOff + 2, mf)
      fun loop (j, qhAcc : Word32.word) =
        if j >= 16 then Binary.setU32LE (dst, bOff + 4, qhAcc)
        else
          let
            val q0 = safeRound ((RealVector.sub (x, xOff + j) - mf) * id, 0, 31)
            val q1 = safeRound ((RealVector.sub (x, xOff + j + 16) - mf) * id, 0, 31)
            val () = setU8 (dst, bOff + 8 + j, orb (andb (q0, 15), lsh (andb (q1, 15), 4)))
            val b0 = if q0 >= 16 then Word32.<< (0w1, Word.fromInt j) else 0w0
            val b1 = if q1 >= 16 then Word32.<< (0w1, Word.fromInt (j + 16)) else 0w0
          in
            loop (j + 1, Word32.orb (qhAcc, Word32.orb (b0, b1)))
          end
    in
      loop (0, 0w0)
    end

  fun quantQ8_0 (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      fun findAmax (i, amax) =
        if i >= 32 then amax
        else findAmax (i + 1, Real.max (amax, Real.abs (RealVector.sub (x, xOff + i))))
      val amax = findAmax (0, 0.0)
      val df = clampF16Scale (amax / 127.0)
      val id = safeInvScale df
      val () = setF16 (dst, bOff, df)
      fun loop i =
        if i >= 32 then ()
        else
          let val q = safeRound (RealVector.sub (x, xOff + i) * id, ~127, 127)
          in Binary.setI8 (dst, bOff + 2 + i, q); loop (i + 1) end
    in
      loop 0
    end

  fun quantQ8_1 (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      fun findAmax (i, amax) =
        if i >= 32 then amax
        else findAmax (i + 1, Real.max (amax, Real.abs (RealVector.sub (x, xOff + i))))
      val amax = findAmax (0, 0.0)
      val df = clampF16Scale (amax / 127.0)
      val id = safeInvScale df
      val () = setF16 (dst, bOff, df)
      fun loop (i, sumQ) =
        if i >= 32 then setF16 (dst, bOff + 2, clampF16Scale (df * Real.fromInt sumQ))
        else
          let val q = safeRound (RealVector.sub (x, xOff + i) * id, ~127, 127)
          in Binary.setI8 (dst, bOff + 4 + i, q); loop (i + 1, sumQ + q) end
    in
      loop (0, 0)
    end

  fun nearestIQ4Index (v : real) : int =
    if not (Real.isFinite v) then
      if Real.isNan v then 7 else if v > 0.0 then 15 else 0
    else
      let
        fun loop (i, bestI, bestErr) =
          if i >= 16 then bestI
          else
            let
              val err = Real.abs (v - Real.fromInt (Vector.sub (iq4nlTable, i)))
            in
              if err < bestErr then loop (i + 1, i, err)
              else loop (i + 1, bestI, bestErr)
            end
      in
        loop (1, 0, Real.abs (v - Real.fromInt (Vector.sub (iq4nlTable, 0))))
      end

  fun quantIQ4_NL (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      fun findMax (i, amax, maxS) =
        if i >= 32 then (amax, maxS)
        else
          let
            val v = RealVector.sub (x, xOff + i)
            val av = Real.abs v
          in
            if av > amax then findMax (i + 1, av, v)
            else findMax (i + 1, amax, maxS)
          end
      val (amax, maxS) = findMax (0, 0.0, 0.0)
      val d0 =
        if not (Real.isFinite amax) orelse Real.== (amax, 0.0) then
          if Real.isFinite amax then 0.0 else f16MaxReal
        else if maxS < 0.0 then amax / 127.0
        else amax / 113.0
      (* One least-squares refinement step for minimum MSE *)
      val dRefined =
        if not (Real.isFinite d0) orelse Real.== (d0, 0.0) then d0
        else
          let
            val id0 = 1.0 / d0
            fun accum (i, num, den) =
              if i >= 32 then (num, den)
              else
                let
                  val v = RealVector.sub (x, xOff + i)
                  val idx = nearestIQ4Index (v * id0)
                  val kv = Real.fromInt (Vector.sub (iq4nlTable, idx))
                in
                  if Real.isFinite v then accum (i + 1, num + v * kv, den + kv * kv)
                  else accum (i + 1, num, den)
                end
            val (num, den) = accum (0, 0.0, 0.0)
          in
            if Real.isFinite num andalso den > 0.0 then num / den else d0
          end
      val df = clampF16Scale dRefined
      val id = safeInvScale df
      val () = setF16 (dst, bOff, df)
      fun loop j =
        if j >= 16 then ()
        else
          let
            val q0 = if Real.== (df, 0.0) then 7 else nearestIQ4Index (RealVector.sub (x, xOff + j) * id)
            val q1 = if Real.== (df, 0.0) then 7 else nearestIQ4Index (RealVector.sub (x, xOff + j + 16) * id)
          in
            setU8 (dst, bOff + 2 + j, orb (q0, lsh (q1, 4)));
            loop (j + 1)
          end
    in
      loop 0
    end

  fun quantK2_4_5Helper (x : RealVector.vector, xOff : int, nSub : int, subLen : int,
                         qMax : int, scMax : int)
    : real * real * int array * int array * int array =
    let
      val scalesF = Array.array (nSub, 0.0)
      val minsF = Array.array (nSub, 0.0)
      fun scanSub s =
        if s >= nSub then ()
        else
          let
            val base = xOff + s * subLen
            fun mm (l, hasV, mn, mx) =
              if l >= subLen then (if hasV then (mn, mx) else (0.0, 0.0))
              else
                let val v = RealVector.sub (x, base + l)
                in
                  if Real.isNan v then mm (l + 1, hasV, mn, mx)
                  else if not hasV then mm (l + 1, true, Real.min (0.0, v), v)
                  else mm (l + 1, true, Real.min (mn, v), Real.max (mx, v))
                end
            val (vmin0, vmax) = mm (0, false, 0.0, 0.0)
            val vmin = Real.min (0.0, vmin0)
            val mVal = ~vmin
            val scVal = if vmax > vmin then (vmax - vmin) / Real.fromInt qMax else 0.0
          in
            Array.update (scalesF, s, scVal);
            Array.update (minsF, s, mVal);
            scanSub (s + 1)
          end
      val () = scanSub 0
      fun maxArr (arr, i, mx) =
        if i >= nSub then mx
        else maxArr (arr, i + 1, Real.max (mx, Array.sub (arr, i)))
      val maxSc = maxArr (scalesF, 0, 0.0)
      val maxMn = maxArr (minsF, 0, 0.0)
      val df = clampF16Scale (maxSc / Real.fromInt scMax)
      val dminf = clampF16Scale (maxMn / Real.fromInt scMax)
      val scQ = Array.array (nSub, 0)
      val mnQ = Array.array (nSub, 0)
      val quants = Array.array (256, 0)
      fun quantSub s =
        if s >= nSub then ()
        else
          let
            val sc = if Real.== (df, 0.0) then 0 else safeRound (Array.sub (scalesF, s) / df, 0, scMax)
            val mn = if Real.== (dminf, 0.0) then 0 else safeRound (Array.sub (minsF, s) / dminf, 0, scMax)
            val () = Array.update (scQ, s, sc)
            val () = Array.update (mnQ, s, mn)
            val dl = df * Real.fromInt sc
            val ml = dminf * Real.fromInt mn
            val base = s * subLen
            fun loopL l =
              if l >= subLen then ()
              else
                let
                  val v = RealVector.sub (x, xOff + base + l)
                  val q = if not (Real.isFinite dl) orelse Real.== (dl, 0.0) then 0
                          else safeRound ((v + ml) / dl, 0, qMax)
                in
                  Array.update (quants, base + l, q);
                  loopL (l + 1)
                end
          in
            loopL 0;
            quantSub (s + 1)
          end
      val () = quantSub 0
    in
      (df, dminf, scQ, mnQ, quants)
    end

  fun quantQ2_K (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      val (df, dminf, scQ, mnQ, quants) = quantK2_4_5Helper (x, xOff, 16, 16, 3, 15)
      fun writeScales s =
        if s >= 16 then ()
        else (setU8 (dst, bOff + s, orb (Array.sub (scQ, s), lsh (Array.sub (mnQ, s), 4)));
              writeScales (s + 1))
      val () = writeScales 0
      val qsOff = bOff + 16
      fun loopChunk c =
        if c >= 2 then ()
        else
          let
            val qBase = qsOff + 32 * c
            val xBase = 128 * c
            fun loopL l =
              if l >= 32 then ()
              else
                let
                  val b =
                    orb (Array.sub (quants, xBase + l),
                      orb (lsh (Array.sub (quants, xBase + 32 + l), 2),
                        orb (lsh (Array.sub (quants, xBase + 64 + l), 4),
                             lsh (Array.sub (quants, xBase + 96 + l), 6))))
                in
                  setU8 (dst, qBase + l, b);
                  loopL (l + 1)
                end
          in
            loopL 0;
            loopChunk (c + 1)
          end
      val () = loopChunk 0
      val () = setF16 (dst, bOff + 80, df)
      val () = setF16 (dst, bOff + 82, dminf)
    in
      ()
    end

  fun quantQ3_K (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      val scalesF = Array.array (16, 0.0)
      fun scanSub s =
        if s >= 16 then ()
        else
          let
            val base = xOff + s * 16
            fun findMax (l, amax, maxS) =
              if l >= 16 then (amax, maxS)
              else
                let val v = RealVector.sub (x, base + l)
                    val av = Real.abs v
                in if av > amax then findMax (l + 1, av, v) else findMax (l + 1, amax, maxS) end
            val (amax, maxS) = findMax (0, 0.0, 0.0)
            val sc0 =
              if not (Real.isFinite amax) orelse Real.== (amax, 0.0) then
                if Real.isFinite amax then 0.0 else if maxS > 0.0 then ~f16MaxReal else f16MaxReal
              else maxS / ~4.0
            val scRef =
              if not (Real.isFinite sc0) orelse Real.== (sc0, 0.0) then sc0
              else
                let
                  fun acc (l, num, den) =
                    if l >= 16 then (num, den)
                    else
                      let
                        val v = RealVector.sub (x, base + l)
                      in
                        if Real.isFinite v then
                          let val q = safeRound (v / sc0, ~4, 3)
                          in acc (l + 1, num + v * Real.fromInt q, den + Real.fromInt (q * q)) end
                        else acc (l + 1, num, den)
                      end
                  val (num, den) = acc (0, 0.0, 0.0)
                in
                  if Real.isFinite num andalso den > 0.0 then num / den else sc0
                end
          in
            Array.update (scalesF, s, scRef);
            scanSub (s + 1)
          end
      val () = scanSub 0
      fun findMaxAbs (s, mx) =
        if s >= 16 then mx
        else findMaxAbs (s + 1, Real.max (mx, Real.abs (Array.sub (scalesF, s))))
      val maxAbsSc = findMaxAbs (0, 0.0)
      val df = clampF16Scale (maxAbsSc / 31.0)
      val scU = Array.array (16, 32)
      val quants = Array.array (256, 0)
      fun quantSub s =
        if s >= 16 then ()
        else
          let
            val sc = if Real.== (df, 0.0) then 0 else safeRound (Array.sub (scalesF, s) / df, ~31, 31)
            val () = Array.update (scU, s, sc + 32)
            val dl = df * Real.fromInt sc
            val base = s * 16
            fun loopL l =
              if l >= 16 then ()
              else
                let
                  val q = if not (Real.isFinite dl) orelse Real.== (dl, 0.0) then 0
                          else safeRound (RealVector.sub (x, xOff + base + l) / dl, ~4, 3)
                in
                  Array.update (quants, base + l, q);
                  loopL (l + 1)
                end
          in
            loopL 0;
            quantSub (s + 1)
          end
      val () = quantSub 0
      (* Pack hmask[32] and qs[64] *)
      val hmOff = bOff
      val qsOff = bOff + 32
      val hmArr = Array.array (32, 0)
      fun packChunk c =
        if c >= 2 then ()
        else
          let
            val qBase = qsOff + 32 * c
            val xBase = 128 * c
            fun loopL l =
              if l >= 32 then ()
              else
                let
                  fun encodePass (p, qAcc, hmAcc) =
                    if p >= 4 then (qAcc, hmAcc)
                    else
                      let
                        val q = Array.sub (quants, xBase + 32 * p + l)
                        val low2 = if q < 0 then q + 4 else q
                        val hbit = if q >= 0 then lsh (1, 4 * c + p) else 0
                      in
                        encodePass (p + 1, orb (qAcc, lsh (low2, 2 * p)), orb (hmAcc, hbit))
                      end
                  val (qByte, hmBits) = encodePass (0, 0, Array.sub (hmArr, l))
                in
                  Array.update (hmArr, l, hmBits);
                  setU8 (dst, qBase + l, qByte);
                  loopL (l + 1)
                end
          in
            loopL 0;
            packChunk (c + 1)
          end
      val () = packChunk 0
      fun writeHm l =
        if l >= 32 then ()
        else (setU8 (dst, hmOff + l, Array.sub (hmArr, l)); writeHm (l + 1))
      val () = writeHm 0
      (* Pack scales[12] *)
      val scOff = bOff + 96
      fun packSc k =
        if k >= 4 then ()
        else
          let
            val u0 = Array.sub (scU, k)
            val u4 = Array.sub (scU, 4 + k)
            val u8 = Array.sub (scU, 8 + k)
            val u12 = Array.sub (scU, 12 + k)
            val b0 = orb (andb (u0, 15), lsh (andb (u8, 15), 4))
            val b4 = orb (andb (u4, 15), lsh (andb (u12, 15), 4))
            val b8 = orb (andb (rsh (u0, 4), 3),
                       orb (lsh (andb (rsh (u4, 4), 3), 2),
                         orb (lsh (andb (rsh (u8, 4), 3), 4),
                              lsh (andb (rsh (u12, 4), 3), 6))))
          in
            setU8 (dst, scOff + k, b0);
            setU8 (dst, scOff + 4 + k, b4);
            setU8 (dst, scOff + 8 + k, b8);
            packSc (k + 1)
          end
      val () = packSc 0
      val () = setF16 (dst, bOff + 108, df)
    in
      ()
    end

  fun packScalesK4 (scQ : int array, mnQ : int array, dst : Word8Array.array, scOff : int) : unit =
    let
      fun loopJ j =
        if j >= 4 then ()
        else
          let
            val scLo = Array.sub (scQ, j)
            val scHi = rsh (Array.sub (scQ, j + 4), 4)
            val mnLo = Array.sub (mnQ, j)
            val mnHi = rsh (Array.sub (mnQ, j + 4), 4)
            val b8 = orb (andb (Array.sub (scQ, j + 4), 15),
                          lsh (andb (Array.sub (mnQ, j + 4), 15), 4))
          in
            setU8 (dst, scOff + j, orb (scLo, lsh (scHi, 6)));
            setU8 (dst, scOff + j + 4, orb (mnLo, lsh (mnHi, 6)));
            setU8 (dst, scOff + j + 8, b8);
            loopJ (j + 1)
          end
    in
      loopJ 0
    end

  fun quantQ4_K (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      val (df, dminf, scQ, mnQ, quants) = quantK2_4_5Helper (x, xOff, 8, 32, 15, 63)
      val () = setF16 (dst, bOff, df)
      val () = setF16 (dst, bOff + 2, dminf)
      val () = packScalesK4 (scQ, mnQ, dst, bOff + 4)
      val qsOff = bOff + 16
      fun loopJ j =
        if j >= 4 then ()
        else
          let
            val qBase = qsOff + 32 * j
            val xBase = 64 * j
            fun loopL l =
              if l >= 32 then ()
              else
                let
                  val q0 = Array.sub (quants, xBase + l)
                  val q1 = Array.sub (quants, xBase + 32 + l)
                in
                  setU8 (dst, qBase + l, orb (q0, lsh (q1, 4)));
                  loopL (l + 1)
                end
          in
            loopL 0;
            loopJ (j + 1)
          end
    in
      loopJ 0
    end

  fun quantQ5_K (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      val (df, dminf, scQ, mnQ, quants) = quantK2_4_5Helper (x, xOff, 8, 32, 31, 63)
      val () = setF16 (dst, bOff, df)
      val () = setF16 (dst, bOff + 2, dminf)
      val () = packScalesK4 (scQ, mnQ, dst, bOff + 4)
      val qhOff = bOff + 16
      val qsOff = bOff + 48
      val qhArr = Array.array (32, 0)
      fun loopJ j =
        if j >= 4 then ()
        else
          let
            val qBase = qsOff + 32 * j
            val xBase = 64 * j
            val u1 = lsh (1, 2 * j)
            val u2 = lsh (2, 2 * j)
            fun loopL l =
              if l >= 32 then ()
              else
                let
                  val q0 = Array.sub (quants, xBase + l)
                  val q1 = Array.sub (quants, xBase + 32 + l)
                  val () = setU8 (dst, qBase + l, orb (andb (q0, 15), lsh (andb (q1, 15), 4)))
                  val h0 = if q0 >= 16 then u1 else 0
                  val h1 = if q1 >= 16 then u2 else 0
                in
                  Array.update (qhArr, l, orb (Array.sub (qhArr, l), orb (h0, h1)));
                  loopL (l + 1)
                end
          in
            loopL 0;
            loopJ (j + 1)
          end
      val () = loopJ 0
      fun writeQh l =
        if l >= 32 then ()
        else (setU8 (dst, qhOff + l, Array.sub (qhArr, l)); writeQh (l + 1))
    in
      writeQh 0
    end

  fun quantQ6_K (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      val scalesF = Array.array (16, 0.0)
      fun scanSub s =
        if s >= 16 then ()
        else
          let
            val base = xOff + s * 16
            fun findMax (l, amax, maxS) =
              if l >= 16 then (amax, maxS)
              else
                let val v = RealVector.sub (x, base + l)
                    val av = Real.abs v
                in if av > amax then findMax (l + 1, av, v) else findMax (l + 1, amax, maxS) end
            val (amax, maxS) = findMax (0, 0.0, 0.0)
            val sc0 =
              if not (Real.isFinite amax) orelse Real.== (amax, 0.0) then
                if Real.isFinite amax then 0.0 else if maxS > 0.0 then ~f16MaxReal else f16MaxReal
              else maxS / ~32.0
            val scRef =
              if not (Real.isFinite sc0) orelse Real.== (sc0, 0.0) then sc0
              else
                let
                  fun acc (l, num, den) =
                    if l >= 16 then (num, den)
                    else
                      let
                        val v = RealVector.sub (x, base + l)
                      in
                        if Real.isFinite v then
                          let val q = safeRound (v / sc0, ~32, 31)
                          in acc (l + 1, num + v * Real.fromInt q, den + Real.fromInt (q * q)) end
                        else acc (l + 1, num, den)
                      end
                  val (num, den) = acc (0, 0.0, 0.0)
                in
                  if Real.isFinite num andalso den > 0.0 then num / den else sc0
                end
          in
            Array.update (scalesF, s, scRef);
            scanSub (s + 1)
          end
      val () = scanSub 0
      fun findMaxAbs (s, mx) =
        if s >= 16 then mx
        else findMaxAbs (s + 1, Real.max (mx, Real.abs (Array.sub (scalesF, s))))
      val maxAbsSc = findMaxAbs (0, 0.0)
      val df = clampF16Scale (maxAbsSc / 127.0)
      val scQ = Array.array (16, 0)
      val quants = Array.array (256, 32)
      fun quantSub s =
        if s >= 16 then ()
        else
          let
            val sc = if Real.== (df, 0.0) then 0 else safeRound (Array.sub (scalesF, s) / df, ~127, 127)
            val () = Array.update (scQ, s, sc)
            val dl = df * Real.fromInt sc
            val base = s * 16
            fun loopL l =
              if l >= 16 then ()
              else
                let
                  val q = if not (Real.isFinite dl) orelse Real.== (dl, 0.0) then 0
                          else safeRound (RealVector.sub (x, xOff + base + l) / dl, ~32, 31)
                in
                  Array.update (quants, base + l, q + 32);
                  loopL (l + 1)
                end
          in
            loopL 0;
            quantSub (s + 1)
          end
      val () = quantSub 0
      val qlOff = bOff
      val qhOff = bOff + 128
      val scOff = bOff + 192
      fun packChunk c =
        if c >= 2 then ()
        else
          let
            val ql = qlOff + 64 * c
            val qh = qhOff + 32 * c
            val y = 128 * c
            fun loopL l =
              if l >= 32 then ()
              else
                let
                  val q1 = Array.sub (quants, y + l)
                  val q2 = Array.sub (quants, y + l + 32)
                  val q3 = Array.sub (quants, y + l + 64)
                  val q4 = Array.sub (quants, y + l + 96)
                  val () = setU8 (dst, ql + l, orb (andb (q1, 15), lsh (andb (q3, 15), 4)))
                  val () = setU8 (dst, ql + l + 32, orb (andb (q2, 15), lsh (andb (q4, 15), 4)))
                  val hb =
                    orb (rsh (q1, 4),
                      orb (lsh (rsh (q2, 4), 2),
                        orb (lsh (rsh (q3, 4), 4),
                             lsh (rsh (q4, 4), 6))))
                in
                  setU8 (dst, qh + l, hb);
                  loopL (l + 1)
                end
          in
            loopL 0;
            packChunk (c + 1)
          end
      val () = packChunk 0
      fun writeSc s =
        if s >= 16 then ()
        else (Binary.setI8 (dst, scOff + s, Array.sub (scQ, s)); writeSc (s + 1))
      val () = writeSc 0
      val () = setF16 (dst, bOff + 208, df)
    in
      ()
    end

  fun quantQ8_K (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      fun findAmax (i, amax) =
        if i >= 256 then amax
        else findAmax (i + 1, Real.max (amax, Real.abs (RealVector.sub (x, xOff + i))))
      val amax = findAmax (0, 0.0)
      val df = clampF32Scale (amax / 127.0)
      val id = safeInvScale df
      val () = BinaryFloat.setF32LE (dst, bOff, df)
      fun loopGroup g =
        if g >= 16 then ()
        else
          let
            val gBase = g * 16
            fun loopL (l, sumG) =
              if l >= 16 then Binary.setI16LE (dst, bOff + 260 + 2 * g, sumG)
              else
                let
                  val idx = gBase + l
                  val q = safeRound (RealVector.sub (x, xOff + idx) * id, ~127, 127)
                in
                  Binary.setI8 (dst, bOff + 4 + idx, q);
                  loopL (l + 1, sumG + q)
                end
          in
            loopL (0, 0);
            loopGroup (g + 1)
          end
    in
      loopGroup 0
    end

  fun quantIQ4_XS (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      val scalesF = Array.array (8, 0.0)
      fun scanSub ib =
        if ib >= 8 then ()
        else
          let
            val base = xOff + 32 * ib
            fun findMax (l, amax, maxS) =
              if l >= 32 then (amax, maxS)
              else
                let val v = RealVector.sub (x, base + l)
                    val av = Real.abs v
                in if av > amax then findMax (l + 1, av, v) else findMax (l + 1, amax, maxS) end
            val (amax, maxS) = findMax (0, 0.0, 0.0)
            val sc0 =
              if not (Real.isFinite amax) orelse Real.== (amax, 0.0) then
                if Real.isFinite amax then 0.0 else f16MaxReal
              else if maxS < 0.0 then amax / 127.0
              else amax / 113.0
            val scRef =
              if not (Real.isFinite sc0) orelse Real.== (sc0, 0.0) then sc0
              else
                let
                  val id0 = 1.0 / sc0
                  fun acc (l, num, den) =
                    if l >= 32 then (num, den)
                    else
                      let
                        val v = RealVector.sub (x, base + l)
                        val idx = nearestIQ4Index (v * id0)
                        val kv = Real.fromInt (Vector.sub (iq4nlTable, idx))
                      in
                        if Real.isFinite v then acc (l + 1, num + v * kv, den + kv * kv)
                        else acc (l + 1, num, den)
                      end
                  val (num, den) = acc (0, 0.0, 0.0)
                in
                  if Real.isFinite num andalso den > 0.0 then num / den else sc0
                end
          in
            Array.update (scalesF, ib, scRef);
            scanSub (ib + 1)
          end
      val () = scanSub 0
      fun findMaxAbs (ib, mx) =
        if ib >= 8 then mx
        else findMaxAbs (ib + 1, Real.max (mx, Real.abs (Array.sub (scalesF, ib))))
      val maxAbsSc = findMaxAbs (0, 0.0)
      val df = clampF16Scale (maxAbsSc / 31.0)
      val () = setF16 (dst, bOff, df)
      val scLOff = bOff + 4
      val qsOff = bOff + 8
      fun loopSub (ib, scHAcc, scLPair) =
        if ib >= 8 then Binary.setU16LE (dst, bOff + 2, scHAcc)
        else
          let
            val sc = if Real.== (df, 0.0) then 0 else safeRound (Array.sub (scalesF, ib) / df, ~31, 31)
            val ls = sc + 32
            val scLByte =
              if ib mod 2 = 0 then andb (ls, 15)
              else (setU8 (dst, scLOff + ib div 2, orb (scLPair, lsh (andb (ls, 15), 4))); 0)
            val scHNext = orb (scHAcc, lsh (rsh (ls, 4), 2 * ib))
            val dl = df * Real.fromInt sc
            val idl = safeInvScale dl
            val qBase = qsOff + 16 * ib
            val xBase = xOff + 32 * ib
            fun loopJ j =
              if j >= 16 then ()
              else
                let
                  val q0 = if Real.== (idl, 0.0) then 7 else nearestIQ4Index (RealVector.sub (x, xBase + j) * idl)
                  val q1 = if Real.== (idl, 0.0) then 7 else nearestIQ4Index (RealVector.sub (x, xBase + j + 16) * idl)
                in
                  setU8 (dst, qBase + j, orb (q0, lsh (q1, 4)));
                  loopJ (j + 1)
                end
          in
            loopJ 0;
            loopSub (ib + 1, scHNext, scLByte)
          end
    in
      loopSub (0, 0, 0)
    end

  fun quantTQ1_0 (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      fun findAmax (i, amax) =
        if i >= 256 then amax
        else findAmax (i + 1, Real.max (amax, Real.abs (RealVector.sub (x, xOff + i))))
      val amax = findAmax (0, 0.0)
      val df = clampF16Scale amax
      val id = safeInvScale df
      fun trit idx =
        if Real.== (df, 0.0) then 1
        else safeRound (RealVector.sub (x, xOff + idx) * id, ~1, 1) + 1
      fun pack5 (t0, t1, t2, t3, t4) =
        let val v = t0 * 81 + t1 * 27 + t2 * 9 + t3 * 3 + t4
        in (v * 256 + 242) div 243 end
      fun loop1 m =
        if m >= 32 then ()
        else
          let
            val b = pack5 (trit m, trit (m + 32), trit (m + 64), trit (m + 96), trit (m + 128))
          in
            setU8 (dst, bOff + m, b);
            loop1 (m + 1)
          end
      fun loop2 m =
        if m >= 16 then ()
        else
          let
            val b = pack5 (trit (160 + m), trit (176 + m), trit (192 + m), trit (208 + m), trit (224 + m))
          in
            setU8 (dst, bOff + 32 + m, b);
            loop2 (m + 1)
          end
      fun loop3 m =
        if m >= 4 then ()
        else
          let
            val b = pack5 (trit (240 + m), trit (244 + m), trit (248 + m), trit (252 + m), 0)
          in
            setU8 (dst, bOff + 48 + m, b);
            loop3 (m + 1)
          end
    in
      loop1 0;
      loop2 0;
      loop3 0;
      setF16 (dst, bOff + 52, df)
    end

  fun quantTQ2_0 (x : RealVector.vector, xOff : int, dst : Word8Array.array, bOff : int) : unit =
    let
      fun findAmax (i, amax) =
        if i >= 256 then amax
        else findAmax (i + 1, Real.max (amax, Real.abs (RealVector.sub (x, xOff + i))))
      val amax = findAmax (0, 0.0)
      val df = clampF16Scale amax
      val id = safeInvScale df
      fun trit idx =
        if Real.== (df, 0.0) then 1
        else safeRound (RealVector.sub (x, xOff + idx) * id, ~1, 1) + 1
      fun loopChunk c =
        if c >= 2 then ()
        else
          let
            val qBase = bOff + 32 * c
            val xBase = 128 * c
            fun loopM m =
              if m >= 32 then ()
              else
                let
                  val t0 = trit (xBase + m)
                  val t1 = trit (xBase + 32 + m)
                  val t2 = trit (xBase + 64 + m)
                  val t3 = trit (xBase + 96 + m)
                  val b = orb (t0, orb (lsh (t1, 2), orb (lsh (t2, 4), lsh (t3, 6))))
                in
                  setU8 (dst, qBase + m, b);
                  loopM (m + 1)
                end
          in
            loopM 0;
            loopChunk (c + 1)
          end
    in
      loopChunk 0;
      setF16 (dst, bOff + 64, df)
    end

  fun quantizeBlock (qt : ggml_type, x : RealVector.vector, xOff : int,
                     dst : Word8Array.array, bOff : int) : unit =
    case qt of
      F32 => BinaryFloat.setF32LE (dst, bOff, RealVector.sub (x, xOff))
    | F16 => setF16 (dst, bOff, RealVector.sub (x, xOff))
    | BF16 => setBF16 (dst, bOff, RealVector.sub (x, xOff))
    | F64 => BinaryFloat.setF64LE (dst, bOff, RealVector.sub (x, xOff))
    | I8 => Binary.setI8 (dst, bOff, safeRound (RealVector.sub (x, xOff), ~128, 127))
    | I16 => Binary.setI16LE (dst, bOff, safeRound (RealVector.sub (x, xOff), ~32768, 32767))
    | I32 =>
        let
          val v = safeRoundInf (RealVector.sub (x, xOff),
                    IntInf.fromInt ~2147483648, IntInf.fromInt 2147483647)
        in
          Binary.setI32LE (dst, bOff, Int32.fromLarge v)
        end
    | I64 =>
        let
          val minI64 = IntInf.~ (IntInf.<< (IntInf.fromInt 1, 0w63))
          val maxI64 = IntInf.- (IntInf.<< (IntInf.fromInt 1, 0w63), IntInf.fromInt 1)
        in
          Binary.setI64LE (dst, bOff, safeRoundInf (RealVector.sub (x, xOff), minI64, maxI64))
        end
    | Q4_0 => quantQ4_0 (x, xOff, dst, bOff)
    | Q4_1 => quantQ4_1 (x, xOff, dst, bOff)
    | Q5_0 => quantQ5_0 (x, xOff, dst, bOff)
    | Q5_1 => quantQ5_1 (x, xOff, dst, bOff)
    | Q8_0 => quantQ8_0 (x, xOff, dst, bOff)
    | Q8_1 => quantQ8_1 (x, xOff, dst, bOff)
    | Q2_K => quantQ2_K (x, xOff, dst, bOff)
    | Q3_K => quantQ3_K (x, xOff, dst, bOff)
    | Q4_K => quantQ4_K (x, xOff, dst, bOff)
    | Q5_K => quantQ5_K (x, xOff, dst, bOff)
    | Q6_K => quantQ6_K (x, xOff, dst, bOff)
    | Q8_K => quantQ8_K (x, xOff, dst, bOff)
    | IQ4_NL => quantIQ4_NL (x, xOff, dst, bOff)
    | IQ4_XS => quantIQ4_XS (x, xOff, dst, bOff)
    | TQ1_0 => quantTQ1_0 (x, xOff, dst, bOff)
    | TQ2_0 => quantTQ2_0 (x, xOff, dst, bOff)

  fun f32TensorToRealVec (x : Tensor.f32) : RealVector.vector =
    let
      val bytes = Tensor.toCompactBytes x
      val n = Tensor.size x
    in
      RealVector.tabulate (n, fn i => BinaryFloat.getF32LE (bytes, i * 4))
    end

  fun quantizeFromRealVec (qt : ggml_type, shp : int list, rv : RealVector.vector) : qtensor =
    let
      val totalBytesInf = tensorBytes qt shp
      val n = RealVector.length rv
    in
      if n = 0 then
        {qtype = qt, shape = shp, bytes = Word8Vector.fromList []}
      else if qt = F32 then
        let
          val dst = Word8Array.array (n * 4, 0w0)
          fun loop i =
            if i >= n then ()
            else (BinaryFloat.setF32LE (dst, i * 4, RealVector.sub (rv, i)); loop (i + 1))
          val () = loop 0
        in
          {qtype = F32, shape = shp, bytes = Word8Array.vector dst}
        end
      else
        let
          val totalBytes = IntInf.toInt totalBytesInf
          val bs = blockSize qt
          val bb = blockBytes qt
          val nBlocks = n div bs
          val dst = Word8Array.array (totalBytes, 0w0)
          fun loop b =
            if b >= nBlocks then ()
            else (quantizeBlock (qt, rv, b * bs, dst, b * bb); loop (b + 1))
          val () = loop 0
        in
          {qtype = qt, shape = shp, bytes = Word8Array.vector dst}
        end
    end

  fun quantize (qt : ggml_type) (x : Tensor.f32) : qtensor =
    let
      val shp = Tensor.shape x
      val _ = tensorBytes qt shp
    in
      if qt = F32 then
        {qtype = F32, shape = shp, bytes = Tensor.toCompactBytes x}
      else
        quantizeFromRealVec (qt, shp, f32TensorToRealVec x)
    end

  fun quantizeF64 (qt : ggml_type) (x : Tensor.f64) : qtensor =
    let
      val shp = Tensor.shape x
      val _ = tensorBytes qt shp
    in
      quantizeFromRealVec (qt, shp, Tensor.toRealVector x)
    end

  (* ---- Fused Activation Quantization (Q8_0, Q8_1, Q8_K) & Integer Block Dot ---- *)

  datatype act_kind =
      ActQ8_0
    | ActQ8_1
    | ActQ8_K
    | ActFloat

  fun actKindFor (qt : ggml_type) : act_kind =
    case qt of
      Q4_0 => ActQ8_0
    | Q5_0 => ActQ8_0
    | Q8_0 => ActQ8_0
    | IQ4_NL => ActQ8_0
    | Q4_1 => ActQ8_1
    | Q5_1 => ActQ8_1
    | Q8_1 => ActQ8_1
    | Q2_K => ActQ8_K
    | Q3_K => ActQ8_K
    | Q4_K => ActQ8_K
    | Q5_K => ActQ8_K
    | Q6_K => ActQ8_K
    | Q8_K => ActQ8_K
    | IQ4_XS => ActQ8_K
    | TQ1_0 => ActQ8_K
    | TQ2_0 => ActQ8_K
    | _ => ActFloat

  type act_buf = {
    scales : RealVector.vector,
    sums : RealVector.vector,
    quants : int vector,
    bsums : int vector,
    floats : RealVector.vector
  }

  fun quantizeActRowQ8 (withSum : bool, x : Word8Vector.vector, xElemOff : int, cols : int) : act_buf =
    let
      val nBlocks = cols div 32
      val scales = RealArray.array (nBlocks, 0.0)
      val sums = RealArray.array (if withSum then nBlocks else 0, 0.0)
      val quants = Array.array (cols, 0)
      fun loopB b =
        if b >= nBlocks then ()
        else
          let
            val base = b * 32
            val byteBase = (xElemOff + base) * 4
            fun findAmax (i, amax) =
              if i >= 32 then amax
              else
                let val v = Real.abs (BinaryFloat.getF32LE (x, byteBase + i * 4))
                in findAmax (i + 1, Real.max (amax, v)) end
            val amax = findAmax (0, 0.0)
            val df = clampF16Scale (amax / 127.0)
            val id = safeInvScale df
            val () = RealArray.update (scales, b, df)
            fun loopI (i, sumQ) =
              if i >= 32 then
                if withSum then RealArray.update (sums, b, df * Real.fromInt sumQ) else ()
              else
                let
                  val v = BinaryFloat.getF32LE (x, byteBase + i * 4)
                  val q = safeRound (v * id, ~127, 127)
                in
                  Array.update (quants, base + i, q);
                  loopI (i + 1, sumQ + q)
                end
          in
            loopI (0, 0);
            loopB (b + 1)
          end
      val () = loopB 0
    in
      {
        scales = RealArray.vector scales,
        sums = RealArray.vector sums,
        quants = Array.vector quants,
        bsums = Vector.fromList [],
        floats = RealVector.fromList []
      }
    end

  fun quantizeActRowQ8_K (x : Word8Vector.vector, xElemOff : int, cols : int) : act_buf =
    let
      val nBlocks = cols div 256
      val scales = RealArray.array (nBlocks, 0.0)
      val quants = Array.array (cols, 0)
      val bsums = Array.array (nBlocks * 16, 0)
      fun loopB b =
        if b >= nBlocks then ()
        else
          let
            val base = b * 256
            val byteBase = (xElemOff + base) * 4
            fun findAmax (i, amax) =
              if i >= 256 then amax
              else
                let val v = Real.abs (BinaryFloat.getF32LE (x, byteBase + i * 4))
                in findAmax (i + 1, Real.max (amax, v)) end
            val amax = findAmax (0, 0.0)
            val df = clampF32Scale (amax / 127.0)
            val id = safeInvScale df
            val () = RealArray.update (scales, b, df)
            val bsBase = b * 16
            fun loopG g =
              if g >= 16 then ()
              else
                let
                  val gBase = g * 16
                  fun loopL (l, sumG) =
                    if l >= 16 then Array.update (bsums, bsBase + g, sumG)
                    else
                      let
                        val idx = base + gBase + l
                        val v = BinaryFloat.getF32LE (x, (xElemOff + idx) * 4)
                        val q = safeRound (v * id, ~127, 127)
                      in
                        Array.update (quants, idx, q);
                        loopL (l + 1, sumG + q)
                      end
                in
                  loopL (0, 0);
                  loopG (g + 1)
                end
          in
            loopG 0;
            loopB (b + 1)
          end
      val () = loopB 0
    in
      {
        scales = RealArray.vector scales,
        sums = RealVector.fromList [],
        quants = Array.vector quants,
        bsums = Array.vector bsums,
        floats = RealVector.fromList []
      }
    end

  fun prepareActRow (qt : ggml_type, xBytes : Word8Vector.vector, xElemOff : int, cols : int) : act_buf =
    case actKindFor qt of
      ActQ8_0 => quantizeActRowQ8 (false, xBytes, xElemOff, cols)
    | ActQ8_1 => quantizeActRowQ8 (true, xBytes, xElemOff, cols)
    | ActQ8_K => quantizeActRowQ8_K (xBytes, xElemOff, cols)
    | ActFloat =>
        {
          scales = RealVector.fromList [],
          sums = RealVector.fromList [],
          quants = Vector.fromList [],
          bsums = Vector.fromList [],
          floats = RealVector.tabulate (cols, fn i => BinaryFloat.getF32LE (xBytes, (xElemOff + i) * 4))
        }

  (* ---- Block-Level Fused Dot Products ---- *)

  fun dotRowQ4_0 (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 18
            val dw = getF16 (w, bOff)
            val dx = RealVector.sub (scales, b)
            val xBase = b * 32
            fun loopJ (j, sumi) =
              if j >= 16 then sumi
              else
                let
                  val byte = getU8 (w, bOff + 2 + j)
                  val q0 = andb (byte, 15) - 8
                  val q1 = rsh (byte, 4) - 8
                in
                  loopJ (j + 1, sumi + q0 * Vector.sub (qx, xBase + j)
                                     + q1 * Vector.sub (qx, xBase + j + 16))
                end
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt (loopJ (0, 0)))
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowQ4_1 (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val sums = #sums act
      val qx = #quants act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 20
            val dw = getF16 (w, bOff)
            val mw = getF16 (w, bOff + 2)
            val dx = RealVector.sub (scales, b)
            val sx = RealVector.sub (sums, b)
            val xBase = b * 32
            fun loopJ (j, sumi) =
              if j >= 16 then sumi
              else
                let
                  val byte = getU8 (w, bOff + 4 + j)
                  val q0 = andb (byte, 15)
                  val q1 = rsh (byte, 4)
                in
                  loopJ (j + 1, sumi + q0 * Vector.sub (qx, xBase + j)
                                     + q1 * Vector.sub (qx, xBase + j + 16))
                end
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt (loopJ (0, 0)) + mw * sx)
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowQ5_0 (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 22
            val dw = getF16 (w, bOff)
            val qh = Binary.getU32LE (w, bOff + 2)
            val dx = RealVector.sub (scales, b)
            val xBase = b * 32
            fun loopJ (j, sumi) =
              if j >= 16 then sumi
              else
                let
                  val byte = getU8 (w, bOff + 6 + j)
                  val b0 = if Word32.andb (qh, Word32.<< (0w1, Word.fromInt j)) <> 0w0 then 16 else 0
                  val b1 = if Word32.andb (qh, Word32.<< (0w1, Word.fromInt (j + 16))) <> 0w0 then 16 else 0
                  val q0 = orb (andb (byte, 15), b0) - 16
                  val q1 = orb (rsh (byte, 4), b1) - 16
                in
                  loopJ (j + 1, sumi + q0 * Vector.sub (qx, xBase + j)
                                     + q1 * Vector.sub (qx, xBase + j + 16))
                end
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt (loopJ (0, 0)))
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowQ5_1 (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val sums = #sums act
      val qx = #quants act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 24
            val dw = getF16 (w, bOff)
            val mw = getF16 (w, bOff + 2)
            val qh = Binary.getU32LE (w, bOff + 4)
            val dx = RealVector.sub (scales, b)
            val sx = RealVector.sub (sums, b)
            val xBase = b * 32
            fun loopJ (j, sumi) =
              if j >= 16 then sumi
              else
                let
                  val byte = getU8 (w, bOff + 8 + j)
                  val b0 = if Word32.andb (qh, Word32.<< (0w1, Word.fromInt j)) <> 0w0 then 16 else 0
                  val b1 = if Word32.andb (qh, Word32.<< (0w1, Word.fromInt (j + 16))) <> 0w0 then 16 else 0
                  val q0 = orb (andb (byte, 15), b0)
                  val q1 = orb (rsh (byte, 4), b1)
                in
                  loopJ (j + 1, sumi + q0 * Vector.sub (qx, xBase + j)
                                     + q1 * Vector.sub (qx, xBase + j + 16))
                end
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt (loopJ (0, 0)) + mw * sx)
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowQ8_0 (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 34
            val dw = getF16 (w, bOff)
            val dx = RealVector.sub (scales, b)
            val xBase = b * 32
            fun loopJ (j, sumi) =
              if j >= 32 then sumi
              else loopJ (j + 1, sumi + getI8 (w, bOff + 2 + j) * Vector.sub (qx, xBase + j))
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt (loopJ (0, 0)))
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowQ8_1 (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 36
            val dw = getF16 (w, bOff)
            val dx = RealVector.sub (scales, b)
            val xBase = b * 32
            fun loopJ (j, sumi) =
              if j >= 32 then sumi
              else loopJ (j + 1, sumi + getI8 (w, bOff + 4 + j) * Vector.sub (qx, xBase + j))
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt (loopJ (0, 0)))
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowIQ4_NL (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 18
            val dw = getF16 (w, bOff)
            val dx = RealVector.sub (scales, b)
            val xBase = b * 32
            fun loopJ (j, sumi) =
              if j >= 16 then sumi
              else
                let
                  val byte = getU8 (w, bOff + 2 + j)
                  val v0 = Vector.sub (iq4nlTable, andb (byte, 15))
                  val v1 = Vector.sub (iq4nlTable, rsh (byte, 4))
                in
                  loopJ (j + 1, sumi + v0 * Vector.sub (qx, xBase + j)
                                     + v1 * Vector.sub (qx, xBase + j + 16))
                end
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt (loopJ (0, 0)))
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowQ2_K (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      val bsums = #bsums act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 84
            val qsOff = bOff + 16
            val dw = getF16 (w, bOff + 80)
            val dminw = getF16 (w, bOff + 82)
            val dx = RealVector.sub (scales, b)
            val xBase = b * 256
            val bsBase = b * 16
            fun sub16Dot (qBase, shift, xOff16) =
              let
                fun loopL (l, s) =
                  if l >= 16 then s
                  else
                    let val q = andb (rsh (getU8 (w, qBase + l), shift), 3)
                    in loopL (l + 1, s + q * Vector.sub (qx, xOff16 + l)) end
              in
                loopL (0, 0)
              end
            fun loopChunk (c, sumSc, sumMn) =
              if c >= 2 then (sumSc, sumMn)
              else
                let
                  val qBase = qsOff + 32 * c
                  val isBase = 8 * c
                  val xChunk = xBase + 128 * c
                  fun loopPass (p, s1, s2) =
                    if p >= 4 then (s1, s2)
                    else
                      let
                        val shift = 2 * p
                        val is0 = isBase + 2 * p
                        val is1 = is0 + 1
                        val sc0 = getU8 (w, bOff + is0)
                        val sc1 = getU8 (w, bOff + is1)
                        val d0 = andb (sc0, 15)
                        val m0 = rsh (sc0, 4)
                        val d1 = andb (sc1, 15)
                        val m1 = rsh (sc1, 4)
                        val xPass = xChunk + 32 * p
                        val dot0 = sub16Dot (qBase, shift, xPass)
                        val dot1 = sub16Dot (qBase + 16, shift, xPass + 16)
                        val bs0 = Vector.sub (bsums, bsBase + is0)
                        val bs1 = Vector.sub (bsums, bsBase + is1)
                      in
                        loopPass (p + 1, s1 + d0 * dot0 + d1 * dot1,
                                         s2 + m0 * bs0 + m1 * bs1)
                      end
                  val (s1', s2') = loopPass (0, sumSc, sumMn)
                in
                  loopChunk (c + 1, s1', s2')
                end
            val (sumSc, sumMn) = loopChunk (0, 0, 0)
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt sumSc - dminw * dx * Real.fromInt sumMn)
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowQ3_K (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 110
            val hmOff = bOff
            val qsOff = bOff + 32
            val scOff = bOff + 96
            val dw = getF16 (w, bOff + 108)
            val dx = RealVector.sub (scales, b)
            val scVec = unpackQ3Scales (w, scOff)
            val xBase = b * 256
            fun sub16Dot (qBase, hmBase, shift, mBit, xOff16) =
              let
                fun loopL (l, s) =
                  if l >= 16 then s
                  else
                    let
                      val qLow = andb (rsh (getU8 (w, qBase + l), shift), 3)
                      val qHigh = if andb (getU8 (w, hmBase + l), mBit) <> 0 then 0 else 4
                    in
                      loopL (l + 1, s + (qLow - qHigh) * Vector.sub (qx, xOff16 + l))
                    end
              in
                loopL (0, 0)
              end
            fun loopChunk (c, sumi) =
              if c >= 2 then sumi
              else
                let
                  val qBase = qsOff + 32 * c
                  val isBase = 8 * c
                  val xChunk = xBase + 128 * c
                  fun loopPass (p, sAcc) =
                    if p >= 4 then sAcc
                    else
                      let
                        val shift = 2 * p
                        val mBit = lsh (1, 4 * c + p)
                        val is0 = isBase + 2 * p
                        val xPass = xChunk + 32 * p
                        val d0 = Vector.sub (scVec, is0) * sub16Dot (qBase, hmOff, shift, mBit, xPass)
                        val d1 = Vector.sub (scVec, is0 + 1) * sub16Dot (qBase + 16, hmOff + 16, shift, mBit, xPass + 16)
                      in
                        loopPass (p + 1, sAcc + d0 + d1)
                      end
                in
                  loopChunk (c + 1, loopPass (0, sumi))
                end
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt (loopChunk (0, 0)))
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowQ4_K (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      val bsums = #bsums act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 144
            val dw = getF16 (w, bOff)
            val dminw = getF16 (w, bOff + 2)
            val scOff = bOff + 4
            val qsOff = bOff + 16
            val dx = RealVector.sub (scales, b)
            val xBase = b * 256
            val bsBase = b * 16
            fun loopChunk (j, sumSc, sumMn) =
              if j >= 4 then (sumSc, sumMn)
              else
                let
                  val is = 2 * j
                  val (sc1, m1) = getScaleMinK4 (is, w, scOff)
                  val (sc2, m2) = getScaleMinK4 (is + 1, w, scOff)
                  val qBase = qsOff + 32 * j
                  val xChunk = xBase + 64 * j
                  fun loopL (l, s1, s2) =
                    if l >= 32 then (s1, s2)
                    else
                      let
                        val byte = getU8 (w, qBase + l)
                        val q0 = andb (byte, 15)
                        val q1 = rsh (byte, 4)
                      in
                        loopL (l + 1,
                               s1 + q0 * Vector.sub (qx, xChunk + l),
                               s2 + q1 * Vector.sub (qx, xChunk + 32 + l))
                      end
                  val (d1, d2) = loopL (0, 0, 0)
                  val bs1 = Vector.sub (bsums, bsBase + 4 * j) + Vector.sub (bsums, bsBase + 4 * j + 1)
                  val bs2 = Vector.sub (bsums, bsBase + 4 * j + 2) + Vector.sub (bsums, bsBase + 4 * j + 3)
                in
                  loopChunk (j + 1, sumSc + sc1 * d1 + sc2 * d2, sumMn + m1 * bs1 + m2 * bs2)
                end
            val (sumSc, sumMn) = loopChunk (0, 0, 0)
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt sumSc - dminw * dx * Real.fromInt sumMn)
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowQ5_K (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      val bsums = #bsums act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 176
            val dw = getF16 (w, bOff)
            val dminw = getF16 (w, bOff + 2)
            val scOff = bOff + 4
            val qhOff = bOff + 16
            val qsOff = bOff + 48
            val dx = RealVector.sub (scales, b)
            val xBase = b * 256
            val bsBase = b * 16
            fun loopChunk (j, sumSc, sumMn) =
              if j >= 4 then (sumSc, sumMn)
              else
                let
                  val is = 2 * j
                  val (sc1, m1) = getScaleMinK4 (is, w, scOff)
                  val (sc2, m2) = getScaleMinK4 (is + 1, w, scOff)
                  val u1 = lsh (1, 2 * j)
                  val u2 = lsh (2, 2 * j)
                  val qBase = qsOff + 32 * j
                  val xChunk = xBase + 64 * j
                  fun loopL (l, s1, s2) =
                    if l >= 32 then (s1, s2)
                    else
                      let
                        val byte = getU8 (w, qBase + l)
                        val hb = getU8 (w, qhOff + l)
                        val q0 = andb (byte, 15) + (if andb (hb, u1) <> 0 then 16 else 0)
                        val q1 = rsh (byte, 4) + (if andb (hb, u2) <> 0 then 16 else 0)
                      in
                        loopL (l + 1,
                               s1 + q0 * Vector.sub (qx, xChunk + l),
                               s2 + q1 * Vector.sub (qx, xChunk + 32 + l))
                      end
                  val (d1, d2) = loopL (0, 0, 0)
                  val bs1 = Vector.sub (bsums, bsBase + 4 * j) + Vector.sub (bsums, bsBase + 4 * j + 1)
                  val bs2 = Vector.sub (bsums, bsBase + 4 * j + 2) + Vector.sub (bsums, bsBase + 4 * j + 3)
                in
                  loopChunk (j + 1, sumSc + sc1 * d1 + sc2 * d2, sumMn + m1 * bs1 + m2 * bs2)
                end
            val (sumSc, sumMn) = loopChunk (0, 0, 0)
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt sumSc - dminw * dx * Real.fromInt sumMn)
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowQ6_K (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 210
            val qlOff = bOff
            val qhOff = bOff + 128
            val scOff = bOff + 192
            val dw = getF16 (w, bOff + 208)
            val dx = RealVector.sub (scales, b)
            val xBase = b * 256
            fun loopChunk (c, sumi) =
              if c >= 2 then sumi
              else
                let
                  val ql = qlOff + 64 * c
                  val qh = qhOff + 32 * c
                  val sc = scOff + 8 * c
                  val xC = xBase + 128 * c
                  fun loopHalf (h, sAcc) =
                    if h >= 2 then sAcc
                    else
                      let
                        val s0 = getI8 (w, sc + h)
                        val s2 = getI8 (w, sc + h + 2)
                        val s4 = getI8 (w, sc + h + 4)
                        val s6 = getI8 (w, sc + h + 6)
                        val lStart = 16 * h
                        val lEnd = lStart + 16
                        fun loopL (l, a0, a2, a4, a6) =
                          if l >= lEnd then (a0, a2, a4, a6)
                          else
                            let
                              val b0 = getU8 (w, ql + l)
                              val b1 = getU8 (w, ql + l + 32)
                              val hb = getU8 (w, qh + l)
                              val q1 = orb (andb (b0, 15), lsh (andb (hb, 3), 4)) - 32
                              val q2 = orb (andb (b1, 15), lsh (andb (rsh (hb, 2), 3), 4)) - 32
                              val q3 = orb (rsh (b0, 4), lsh (andb (rsh (hb, 4), 3), 4)) - 32
                              val q4 = orb (rsh (b1, 4), lsh (andb (rsh (hb, 6), 3), 4)) - 32
                            in
                              loopL (l + 1,
                                     a0 + q1 * Vector.sub (qx, xC + l),
                                     a2 + q2 * Vector.sub (qx, xC + l + 32),
                                     a4 + q3 * Vector.sub (qx, xC + l + 64),
                                     a6 + q4 * Vector.sub (qx, xC + l + 96))
                            end
                        val (a0, a2, a4, a6) = loopL (lStart, 0, 0, 0, 0)
                      in
                        loopHalf (h + 1, sAcc + s0 * a0 + s2 * a2 + s4 * a4 + s6 * a6)
                      end
                in
                  loopChunk (c + 1, loopHalf (0, sumi))
                end
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt (loopChunk (0, 0)))
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowQ8_K (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 292
            val dw = BinaryFloat.getF32LE (w, bOff)
            val dx = RealVector.sub (scales, b)
            val xBase = b * 256
            fun loopJ (j, sumi) =
              if j >= 256 then sumi
              else loopJ (j + 1, sumi + getI8 (w, bOff + 4 + j) * Vector.sub (qx, xBase + j))
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt (loopJ (0, 0)))
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowIQ4_XS (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 136
            val dw = getF16 (w, bOff)
            val scalesH = Binary.getU16LE (w, bOff + 2)
            val scLOff = bOff + 4
            val qsOff = bOff + 8
            val dx = RealVector.sub (scales, b)
            val xBase = b * 256
            fun loopSub (ib, sumi) =
              if ib >= 8 then sumi
              else
                let
                  val lo = andb (rsh (getU8 (w, scLOff + ib div 2), 4 * (ib mod 2)), 15)
                  val hi = lsh (andb (rsh (scalesH, 2 * ib), 3), 4)
                  val ls = orb (lo, hi) - 32
                  val qBase = qsOff + 16 * ib
                  val xSub = xBase + 32 * ib
                  fun loopJ (j, s) =
                    if j >= 16 then s
                    else
                      let
                        val byte = getU8 (w, qBase + j)
                        val v0 = Vector.sub (iq4nlTable, andb (byte, 15))
                        val v1 = Vector.sub (iq4nlTable, rsh (byte, 4))
                      in
                        loopJ (j + 1, s + v0 * Vector.sub (qx, xSub + j)
                                        + v1 * Vector.sub (qx, xSub + j + 16))
                      end
                in
                  loopSub (ib + 1, sumi + ls * loopJ (0, 0))
                end
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt (loopSub (0, 0)))
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowTQ1_0 (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      fun trit (qByte, p3) = rsh (andb (qByte * p3, 255) * 3, 8) - 1
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 54
            val qsOff = bOff
            val qhOff = bOff + 48
            val dw = getF16 (w, bOff + 52)
            val dx = RealVector.sub (scales, b)
            val xBase = b * 256
            fun loop1 (n, sumi) =
              if n >= 5 then sumi
              else
                let
                  val p3 = Vector.sub (pow3Table, n)
                  val xP = xBase + 32 * n
                  fun loopM (m, s) =
                    if m >= 32 then s
                    else loopM (m + 1, s + trit (getU8 (w, qsOff + m), p3) * Vector.sub (qx, xP + m))
                in
                  loop1 (n + 1, loopM (0, sumi))
                end
            fun loop2 (n, sumi) =
              if n >= 5 then sumi
              else
                let
                  val p3 = Vector.sub (pow3Table, n)
                  val xP = xBase + 160 + 16 * n
                  fun loopM (m, s) =
                    if m >= 16 then s
                    else loopM (m + 1, s + trit (getU8 (w, qsOff + 32 + m), p3) * Vector.sub (qx, xP + m))
                in
                  loop2 (n + 1, loopM (0, sumi))
                end
            fun loop3 (n, sumi) =
              if n >= 4 then sumi
              else
                let
                  val p3 = Vector.sub (pow3Table, n)
                  val xP = xBase + 240 + 4 * n
                  fun loopM (m, s) =
                    if m >= 4 then s
                    else loopM (m + 1, s + trit (getU8 (w, qhOff + m), p3) * Vector.sub (qx, xP + m))
                in
                  loop3 (n + 1, loopM (0, sumi))
                end
            val sumi = loop3 (0, loop2 (0, loop1 (0, 0)))
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt sumi)
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowTQ2_0 (w : Word8Vector.vector, wByteOff : int, nBlocks : int, act : act_buf) : real =
    let
      val scales = #scales act
      val qx = #quants act
      fun loopB (b, acc) =
        if b >= nBlocks then acc
        else
          let
            val bOff = wByteOff + b * 66
            val dw = getF16 (w, bOff + 64)
            val dx = RealVector.sub (scales, b)
            val xBase = b * 256
            fun loopChunk (c, sumi) =
              if c >= 2 then sumi
              else
                let
                  val qBase = bOff + 32 * c
                  val xChunk = xBase + 128 * c
                  fun loopL (l, sAcc) =
                    if l >= 4 then sAcc
                    else
                      let
                        val shift = 2 * l
                        val xPass = xChunk + 32 * l
                        fun loopM (m, s) =
                          if m >= 32 then s
                          else
                            let val q = andb (rsh (getU8 (w, qBase + m), shift), 3) - 1
                            in loopM (m + 1, s + q * Vector.sub (qx, xPass + m)) end
                      in
                        loopL (l + 1, loopM (0, sAcc))
                      end
                in
                  loopChunk (c + 1, loopL (0, sumi))
                end
          in
            loopB (b + 1, acc + dw * dx * Real.fromInt (loopChunk (0, 0)))
          end
    in
      loopB (0, 0.0)
    end

  fun dotRowNative (qt : ggml_type, w : Word8Vector.vector, wByteOff : int, cols : int, xf : RealVector.vector) : real =
    let
      fun loop (i, acc) =
        if i >= cols then acc
        else
          let
            val wv =
              case qt of
                F32 => BinaryFloat.getF32LE (w, wByteOff + i * 4)
              | F16 => getF16 (w, wByteOff + i * 2)
              | BF16 => getBF16 (w, wByteOff + i * 2)
              | F64 => BinaryFloat.getF64LE (w, wByteOff + i * 8)
              | I8 => Real.fromInt (getI8 (w, wByteOff + i))
              | I16 => Real.fromInt (Binary.getI16LE (w, wByteOff + i * 2))
              | I32 => Real.fromInt (Int32.toInt (Binary.getI32LE (w, wByteOff + i * 4)))
              | I64 => Real.fromLargeInt (Binary.getI64LE (w, wByteOff + i * 8))
              | _ => 0.0
          in
            loop (i + 1, acc + wv * RealVector.sub (xf, i))
          end
    in
      loop (0, 0.0)
    end

  fun dotRowFused (qt : ggml_type, w : Word8Vector.vector, wByteOff : int, cols : int, act : act_buf) : real =
    let
      val nBlocks = cols div blockSize qt
    in
      case qt of
        Q4_0 => dotRowQ4_0 (w, wByteOff, nBlocks, act)
      | Q4_1 => dotRowQ4_1 (w, wByteOff, nBlocks, act)
      | Q5_0 => dotRowQ5_0 (w, wByteOff, nBlocks, act)
      | Q5_1 => dotRowQ5_1 (w, wByteOff, nBlocks, act)
      | Q8_0 => dotRowQ8_0 (w, wByteOff, nBlocks, act)
      | Q8_1 => dotRowQ8_1 (w, wByteOff, nBlocks, act)
      | Q2_K => dotRowQ2_K (w, wByteOff, nBlocks, act)
      | Q3_K => dotRowQ3_K (w, wByteOff, nBlocks, act)
      | Q4_K => dotRowQ4_K (w, wByteOff, nBlocks, act)
      | Q5_K => dotRowQ5_K (w, wByteOff, nBlocks, act)
      | Q6_K => dotRowQ6_K (w, wByteOff, nBlocks, act)
      | Q8_K => dotRowQ8_K (w, wByteOff, nBlocks, act)
      | IQ4_NL => dotRowIQ4_NL (w, wByteOff, nBlocks, act)
      | IQ4_XS => dotRowIQ4_XS (w, wByteOff, nBlocks, act)
      | TQ1_0 => dotRowTQ1_0 (w, wByteOff, nBlocks, act)
      | TQ2_0 => dotRowTQ2_0 (w, wByteOff, nBlocks, act)
      | _ => dotRowNative (qt, w, wByteOff, cols, #floats act)
    end

  (* ---- Public vecDot, vecDotQuant, matVec, matMul ---- *)

  fun vecDot (w : qtensor, x : Tensor.f32) : real =
    let
      val opName = "GgufQuant.vecDot"
      val n = validateQTensor (opName, w)
      val xShp = Tensor.shape x
      val () =
        case (#shape w, xShp) of
          ([nw], [nx]) =>
            if nw <> nx then
              NnError.shapeError (opName,
                "vector length mismatch: " ^ Int.toString nw ^ " vs " ^ Int.toString nx)
            else ()
        | _ => NnError.shapeError (opName, "vecDot expects two 1-D vectors")
    in
      if n = 0 then 0.0
      else
        let
          val xBytes = Tensor.toCompactBytes x
          val act = prepareActRow (#qtype w, xBytes, 0, n)
        in
          dotRowFused (#qtype w, #bytes w, 0, n, act)
        end
    end

  fun unpackActQ8_0 (withSum : bool, bytes : Word8Vector.vector, cols : int) : act_buf =
    let
      val nBlocks = cols div 32
      val bb = if withSum then 36 else 34
      val qOff = if withSum then 4 else 2
      val scales = RealArray.array (nBlocks, 0.0)
      val sums = RealArray.array (if withSum then nBlocks else 0, 0.0)
      val quants = Array.array (cols, 0)
      fun loopB b =
        if b >= nBlocks then ()
        else
          let
            val bOff = b * bb
            val () = RealArray.update (scales, b, getF16 (bytes, bOff))
            val () = if withSum then RealArray.update (sums, b, getF16 (bytes, bOff + 2)) else ()
            val base = b * 32
            fun loopI i =
              if i >= 32 then ()
              else (Array.update (quants, base + i, getI8 (bytes, bOff + qOff + i)); loopI (i + 1))
          in
            loopI 0;
            loopB (b + 1)
          end
      val () = loopB 0
    in
      {
        scales = RealArray.vector scales,
        sums = RealArray.vector sums,
        quants = Array.vector quants,
        bsums = Vector.fromList [],
        floats = RealVector.fromList []
      }
    end

  fun unpackActQ8_K (bytes : Word8Vector.vector, cols : int) : act_buf =
    let
      val nBlocks = cols div 256
      val scales = RealArray.array (nBlocks, 0.0)
      val quants = Array.array (cols, 0)
      val bsums = Array.array (nBlocks * 16, 0)
      fun loopB b =
        if b >= nBlocks then ()
        else
          let
            val bOff = b * 292
            val () = RealArray.update (scales, b, BinaryFloat.getF32LE (bytes, bOff))
            val base = b * 256
            fun loopI i =
              if i >= 256 then ()
              else (Array.update (quants, base + i, getI8 (bytes, bOff + 4 + i)); loopI (i + 1))
            val bsBase = b * 16
            fun loopG g =
              if g >= 16 then ()
              else (Array.update (bsums, bsBase + g, Binary.getI16LE (bytes, bOff + 260 + 2 * g)); loopG (g + 1))
          in
            loopI 0;
            loopG 0;
            loopB (b + 1)
          end
      val () = loopB 0
    in
      {
        scales = RealArray.vector scales,
        sums = RealVector.fromList [],
        quants = Array.vector quants,
        bsums = Array.vector bsums,
        floats = RealVector.fromList []
      }
    end

  fun vecDotQuant (w : qtensor, x : qtensor) : real =
    let
      val opName = "GgufQuant.vecDotQuant"
      val nw = validateQTensor (opName, w)
      val nx = validateQTensor (opName, x)
      val () =
        case (#shape w, #shape x) of
          ([a], [b]) =>
            if a <> b then
              NnError.shapeError (opName,
                "vector length mismatch: " ^ Int.toString a ^ " vs " ^ Int.toString b)
            else ()
        | _ => NnError.shapeError (opName, "vecDotQuant expects two 1-D qtensors")
    in
      if nw = 0 then 0.0
      else
        case (actKindFor (#qtype w), #qtype x) of
          (ActQ8_0, Q8_0) =>
            dotRowFused (#qtype w, #bytes w, 0, nw, unpackActQ8_0 (false, #bytes x, nx))
        | (ActQ8_1, Q8_1) =>
            dotRowFused (#qtype w, #bytes w, 0, nw, unpackActQ8_0 (true, #bytes x, nx))
        | (ActQ8_K, Q8_K) =>
            dotRowFused (#qtype w, #bytes w, 0, nw, unpackActQ8_K (#bytes x, nx))
        | _ => vecDot (w, dequantizeF32 x)
    end

  fun matVec (w : qtensor, x : Tensor.f32) : Tensor.f32 =
    let
      val opName = "GgufQuant.matVec"
      val _ = validateQTensor (opName, w)
      val (rows, cols) =
        case #shape w of
          [r, c] => (r, c)
        | _ => NnError.shapeError (opName, "expected 2-D weight qtensor [rows, cols]")
      val xCols =
        case Tensor.shape x of
          [c] => c
        | _ => NnError.shapeError (opName, "expected 1-D input tensor [cols]")
      val () =
        if xCols <> cols then
          NnError.shapeError (opName,
            "inner dimension mismatch: weight cols " ^ Int.toString cols
            ^ " vs vector len " ^ Int.toString xCols)
        else ()
    in
      case #qgemv (NnBackend.currentBackend ())
             {qtype = typeName (#qtype w), rows = rows, cols = cols,
              qweights = #bytes w, x = x} of
        SOME y => y
      | NONE =>
          if rows = 0 orelse cols = 0 then Tensor.zeros D.f32 [rows]
          else
            let
              val xBytes = Tensor.toCompactBytes x
              val act = prepareActRow (#qtype w, xBytes, 0, cols)
              val rb = rowBytes (#qtype w) cols
              val wBytes = #bytes w
              val outBytes = Word8Array.array (rows * 4, 0w0)
              fun loopR r =
                if r >= rows then ()
                else
                  let
                    val v = dotRowFused (#qtype w, wBytes, r * rb, cols, act)
                  in
                    BinaryFloat.setF32LE (outBytes, r * 4, v);
                    loopR (r + 1)
                  end
              val () = loopR 0
            in
              Tensor.fromBytes D.f32 {shape = [rows], order = Tensor.COrder, bytes = Word8Array.vector outBytes}
            end
    end

  fun matMul (w : qtensor, x : Tensor.f32) : Tensor.f32 =
    let
      val opName = "GgufQuant.matMul"
      val _ = validateQTensor (opName, w)
      val (rows, cols) =
        case #shape w of
          [r, c] => (r, c)
        | _ => NnError.shapeError (opName, "expected 2-D weight qtensor [rows, cols]")
      val xShp = Tensor.shape x
      val rk = List.length xShp
      val () =
        if rk < 1 then
          NnError.shapeError (opName, "expected input tensor of rank >= 1, got scalar")
        else ()
      val xCols = List.nth (xShp, rk - 1)
      val () =
        if xCols <> cols then
          NnError.shapeError (opName,
            "inner dimension mismatch: weight cols " ^ Int.toString cols
            ^ " vs input last dim " ^ Int.toString xCols)
        else ()
    in
      if rk = 1 then matVec (w, x)
      else
        let
          val prefix = List.take (xShp, rk - 1)
          val outShp = prefix @ [rows]
          val mInf = prodShape (opName, prefix)
          val () =
            if IntInf.> (mInf, maxIntInf) then
              NnError.limitError (opName, "batch size exceeds addressable int range")
            else ()
          val m = IntInf.toInt mInf
          val x2d = Tensor.reshape (Tensor.contiguous x, [m, cols])
        in
          case #qgemm (NnBackend.currentBackend ())
                 {qtype = typeName (#qtype w), rows = rows, cols = cols,
                  qweights = #bytes w, x = x2d} of
            SOME y => Tensor.reshape (y, outShp)
          | NONE =>
              if m = 0 orelse rows = 0 orelse cols = 0 then
                Tensor.zeros D.f32 outShp
              else
                let
                  val outBytesInf = IntInf.* (IntInf.* (mInf, IntInf.fromInt rows), IntInf.fromInt 4)
                  val () =
                    if IntInf.> (outBytesInf, maxIntInf) then
                      NnError.limitError (opName, "matMul output byte size exceeds addressable int range")
                    else ()
                  val xBytes = Tensor.toCompactBytes x2d
                  val rb = rowBytes (#qtype w) cols
                  val wBytes = #bytes w
                  val outBytes = Word8Array.array (m * rows * 4, 0w0)
                  fun loopB b =
                    if b >= m then ()
                    else
                      let
                        val act = prepareActRow (#qtype w, xBytes, b * cols, cols)
                        val outRowOff = b * rows
                        fun loopR r =
                          if r >= rows then ()
                          else
                            let
                              val v = dotRowFused (#qtype w, wBytes, r * rb, cols, act)
                            in
                              BinaryFloat.setF32LE (outBytes, (outRowOff + r) * 4, v);
                              loopR (r + 1)
                            end
                      in
                        loopR 0;
                        loopB (b + 1)
                      end
                  val () = loopB 0
                in
                  Tensor.fromBytes D.f32 {shape = outShp, order = Tensor.COrder, bytes = Word8Array.vector outBytes}
                end
        end
    end
end
