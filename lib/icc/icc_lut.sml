(* Multidimensional ICC LUT codecs and evaluators: mft1 (lut8Type), mft2
   (lut16Type), mAB (lutAToBType), and mBA (lutBToAType), with 6-simplex
   Sakamoto tetrahedral 3D interpolation and 16-corner 4D multilinear
   interpolation. *)
structure IccLut =
struct
  datatype encoding = V2Lab | V4Lab

  datatype clut =
      Clut8 of {
        grids : int vector,
        outChans : int,
        data : Word8Vector.vector,
        baseOff : int
      }
    | Clut16 of {
        grids : int vector,
        outChans : int,
        data : Word8Vector.vector,
        baseOff : int
      }

  type matrix34 = {m : ColorSpace.mat3, bias : real * real * real}

  datatype lut =
      LutMft of {
        enc : encoding,
        inChans : int,
        outChans : int,
        matrix : ColorSpace.mat3,
        inLuts : IccCurve.curve vector,
        clut : clut,
        outLuts : IccCurve.curve vector
      }
    | LutAB of {
        inChans : int,
        outChans : int,
        aCurves : IccCurve.curve vector option,
        clut : clut option,
        mCurves : IccCurve.curve vector option,
        matrix : matrix34 option,
        bCurves : IccCurve.curve vector
      }
    | LutBA of {
        inChans : int,
        outChans : int,
        bCurves : IccCurve.curve vector,
        matrix : matrix34 option,
        mCurves : IccCurve.curve vector option,
        clut : clut option,
        aCurves : IccCurve.curve vector option
      }

  datatype parse_result =
      Parsed of lut
    | Truncated of string
    | Unsupported of string

  fun encodingOf (LutMft {enc, ...}) = enc
    | encodingOf (LutAB _) = V4Lab
    | encodingOf (LutBA _) = V4Lab

  fun inChannelsOf (LutMft {inChans, ...}) = inChans
    | inChannelsOf (LutAB {inChans, ...}) = inChans
    | inChannelsOf (LutBA {inChans, ...}) = inChans

  fun outChannelsOf (LutMft {outChans, ...}) = outChans
    | outChannelsOf (LutAB {outChans, ...}) = outChans
    | outChannelsOf (LutBA {outChans, ...}) = outChans

  (* Safe product of grid dimensions bounded by available byte budget. *)
  fun clutNodesOpt (grids : int vector, outChans : int, elemBytes : int, availBytes : int)
      : int option =
    let
      val maxNodes =
        if outChans <= 0 orelse elemBytes <= 0 then 0
        else (availBytes div elemBytes) div outChans
      val n = Vector.length grids
      fun go (i, acc) =
        if i >= n then SOME acc
        else
          let val g = Vector.sub (grids, i)
          in
            if g < 1 orelse g > maxNodes orelse acc > maxNodes div g then NONE
            else go (i + 1, acc * g)
          end
    in
      if n <= 0 orelse maxNodes <= 0 then NONE
      else go (0, 1)
    end

  val maxLutChannels = 16

  fun parseMft1 (v : Word8Vector.vector, off : int, len : int) : parse_result =
    if len < 48 then Truncated "mft1 header truncated"
    else
      let
        val inC = IccBin.u8 (v, off + 8)
        val outC = IccBin.u8 (v, off + 9)
        val grid = IccBin.u8 (v, off + 10)
      in
        if inC < 1 orelse outC < 1 orelse grid < 1 then
          Truncated "mft1 has zero channels or grid points"
        else if inC > maxLutChannels orelse outC > maxLutChannels then
          Unsupported "mft1 exceeds maximum 16 channels"
        else
          let
            val mat = IccBin.s15Mat3 (v, off + 12)
            val inBytes = inC * 256
            val outBytes = outC * 256
            val remAfterLuts = len - 48 - inBytes - outBytes
          in
            if remAfterLuts < 0 then
              Truncated "mft1 input/output LUT tables truncated"
            else
              let
                val grids = Vector.tabulate (inC, fn _ => grid)
              in
                case clutNodesOpt (grids, outC, 1, remAfterLuts) of
                  NONE => Truncated "mft1 CLUT data truncated"
                | SOME nodes =>
                    let
                      val inBase = off + 48
                      val clutBase = inBase + inBytes
                      val clutBytes = nodes * outC
                      val outBase = clutBase + clutBytes
                      val inLuts = Vector.tabulate (inC, fn c =>
                        IccCurve.Table (Vector.tabulate (256, fn j =>
                          Real.fromInt (IccBin.u8 (v, inBase + c * 256 + j)) / 255.0)))
                      val outLuts = Vector.tabulate (outC, fn c =>
                        IccCurve.Table (Vector.tabulate (256, fn j =>
                          Real.fromInt (IccBin.u8 (v, outBase + c * 256 + j)) / 255.0)))
                    in
                      Parsed (LutMft {
                        enc = V4Lab,
                        inChans = inC,
                        outChans = outC,
                        matrix = mat,
                        inLuts = inLuts,
                        clut = Clut8 {
                          grids = grids,
                          outChans = outC,
                          data = v,
                          baseOff = clutBase
                        },
                        outLuts = outLuts
                      })
                    end
              end
          end
      end

  fun parseMft2 (v : Word8Vector.vector, off : int, len : int) : parse_result =
    if len < 52 then Truncated "mft2 header truncated"
    else
      let
        val inC = IccBin.u8 (v, off + 8)
        val outC = IccBin.u8 (v, off + 9)
        val grid = IccBin.u8 (v, off + 10)
        val inEnt = IccBin.u16 (v, off + 48)
        val outEnt = IccBin.u16 (v, off + 50)
      in
        if inC < 1 orelse outC < 1 orelse grid < 1
           orelse inEnt < 2 orelse outEnt < 2 then
          Truncated "mft2 has invalid channel, grid, or LUT entry counts"
        else if inC > maxLutChannels orelse outC > maxLutChannels then
          Unsupported "mft2 exceeds maximum 16 channels"
        else
          let
            val mat = IccBin.s15Mat3 (v, off + 12)
            val inBytes = inC * inEnt * 2
            val outBytes = outC * outEnt * 2
            val remAfterLuts = len - 52 - inBytes - outBytes
          in
            if remAfterLuts < 0 then
              Truncated "mft2 input/output LUT tables truncated"
            else
              let
                val grids = Vector.tabulate (inC, fn _ => grid)
              in
                case clutNodesOpt (grids, outC, 2, remAfterLuts) of
                  NONE => Truncated "mft2 CLUT data truncated"
                | SOME nodes =>
                    let
                      val inBase = off + 52
                      val clutBase = inBase + inBytes
                      val clutBytes = nodes * outC * 2
                      val outBase = clutBase + clutBytes
                      val inLuts = Vector.tabulate (inC, fn c =>
                        IccCurve.Table (Vector.tabulate (inEnt, fn j =>
                          Real.fromInt (IccBin.u16 (v, inBase + (c * inEnt + j) * 2)) / 65535.0)))
                      val outLuts = Vector.tabulate (outC, fn c =>
                        IccCurve.Table (Vector.tabulate (outEnt, fn j =>
                          Real.fromInt (IccBin.u16 (v, outBase + (c * outEnt + j) * 2)) / 65535.0)))
                    in
                      Parsed (LutMft {
                        enc = V2Lab,
                        inChans = inC,
                        outChans = outC,
                        matrix = mat,
                        inLuts = inLuts,
                        clut = Clut16 {
                          grids = grids,
                          outChans = outC,
                          data = v,
                          baseOff = clutBase
                        },
                        outLuts = outLuts
                      })
                    end
              end
          end
      end

  datatype curves_res =
      CurvesOk of IccCurve.curve vector
    | CurvesTrunc of string
    | CurvesUnsup of string

  fun parseCurveList (v : Word8Vector.vector, tagOff : int, tagLen : int,
                      relOff : int, count : int) : curves_res =
    if relOff < 0 orelse relOff > tagLen then
      CurvesTrunc "mAB/mBA curve offset out of bounds"
    else
      let
        fun loop (i, curRel, acc) =
          if i >= count then CurvesOk (Vector.fromList (List.rev acc))
          else if curRel > tagLen then CurvesTrunc "mAB/mBA curve list truncated"
          else
            let val avail = tagLen - curRel
            in
              case IccCurve.parseAt (v, tagOff + curRel, avail) of
                IccCurve.Parsed (c, paddedLen) =>
                  (* Last curve may not carry trailing padding at exact end of tag. *)
                  let
                    val step =
                      if i + 1 = count andalso curRel + paddedLen > tagLen then avail
                      else paddedLen
                  in
                    loop (i + 1, curRel + step, c :: acc)
                  end
              | IccCurve.Truncated msg => CurvesTrunc msg
              | IccCurve.Unsupported msg => CurvesUnsup msg
            end
      in
        loop (0, relOff, [])
      end

  datatype clut_res =
      ClutOk of clut
    | ClutTrunc of string
    | ClutUnsup of string

  fun parseABClut (v : Word8Vector.vector, tagOff : int, tagLen : int,
                   relOff : int, inC : int, outC : int) : clut_res =
    if relOff < 0 orelse relOff > tagLen orelse tagLen - relOff < 20 then
      ClutTrunc "mAB/mBA CLUT header truncated"
    else if inC > 16 then
      ClutUnsup "mAB/mBA CLUT exceeds 16 input channels"
    else
      let
        val base = tagOff + relOff
        val grids = Vector.tabulate (inC, fn i => IccBin.u8 (v, base + i))
        val prec = IccBin.u8 (v, base + 16)
        val avail = tagLen - relOff - 20
      in
        if prec <> 1 andalso prec <> 2 then
          ClutUnsup ("unsupported mAB/mBA CLUT precision " ^ Int.toString prec)
        else
          case clutNodesOpt (grids, outC, prec, avail) of
            NONE => ClutTrunc "mAB/mBA CLUT table truncated"
          | SOME _ =>
              if prec = 1 then
                ClutOk (Clut8 {
                  grids = grids,
                  outChans = outC,
                  data = v,
                  baseOff = base + 20
                })
              else
                ClutOk (Clut16 {
                  grids = grids,
                  outChans = outC,
                  data = v,
                  baseOff = base + 20
                })
      end

  fun parseMatrix34 (v : Word8Vector.vector, tagOff : int, tagLen : int, relOff : int)
      : matrix34 option =
    if relOff < 0 orelse relOff > tagLen orelse tagLen - relOff < 48 then NONE
    else
      let
        val base = tagOff + relOff
        val m = IccBin.s15Mat3 (v, base)
        val e10 = IccBin.s15Fixed16 (v, base + 36)
        val e11 = IccBin.s15Fixed16 (v, base + 40)
        val e12 = IccBin.s15Fixed16 (v, base + 44)
      in
        SOME {m = m, bias = (e10, e11, e12)}
      end

  fun parseABorBA (isAB : bool) (v : Word8Vector.vector, off : int, len : int)
      : parse_result =
    if len < 32 then Truncated "mAB/mBA header truncated"
    else
      let
        val inC = IccBin.u8 (v, off + 8)
        val outC = IccBin.u8 (v, off + 9)
        fun badSubOff oVal = oVal <> 0 andalso oVal < 32
      in
        if inC < 1 orelse outC < 1 then
          Truncated "mAB/mBA has zero channels"
        else if inC > maxLutChannels orelse outC > maxLutChannels then
          Unsupported "mAB/mBA exceeds maximum 16 channels"
        else
          case (IccBin.u32IntOpt (v, off + 12),
                IccBin.u32IntOpt (v, off + 16),
                IccBin.u32IntOpt (v, off + 20),
                IccBin.u32IntOpt (v, off + 24),
                IccBin.u32IntOpt (v, off + 28)) of
            (SOME offB, SOME offMat, SOME offM, SOME offClut, SOME offA) =>
              if offB = 0 then Truncated "mAB/mBA missing required B curves"
              else if badSubOff offB orelse badSubOff offMat orelse badSubOff offM
                      orelse badSubOff offClut orelse badSubOff offA then
                Truncated "mAB/mBA sub-element offset overlaps 32-byte header"
              else if offClut = 0 andalso inC <> outC then
                Truncated "mAB/mBA without CLUT requires matching input and output channel counts"
              else if offMat <> 0 andalso (if isAB then outC <> 3 else inC <> 3) then
                Truncated "mAB/mBA 3x3+3 matrix requires 3 channels on the B side"
              else
                let
                  val bCount = if isAB then outC else inC
                  val mCount = if isAB then outC else inC
                  val aCount = if isAB then inC else outC
                in
                  case parseCurveList (v, off, len, offB, bCount) of
                    CurvesTrunc msg => Truncated msg
                  | CurvesUnsup msg => Unsupported msg
                  | CurvesOk bCurves =>
                      let
                        val matRes =
                          if offMat = 0 then SOME NONE
                          else
                            (case parseMatrix34 (v, off, len, offMat) of
                               SOME m => SOME (SOME m)
                             | NONE => NONE)
                      in
                        case matRes of
                          NONE => Truncated "mAB/mBA matrix truncated"
                        | SOME matOpt =>
                            let
                              val mRes =
                                if offM = 0 then CurvesOk (Vector.fromList [])
                                else parseCurveList (v, off, len, offM, mCount)
                            in
                              case mRes of
                                CurvesTrunc msg => Truncated msg
                              | CurvesUnsup msg => Unsupported msg
                              | CurvesOk mVec =>
                                  let
                                    val mOpt = if offM = 0 then NONE else SOME mVec
                                    fun parseAfterClut clutOpt =
                                      let
                                        val aRes =
                                          if offA = 0 then CurvesOk (Vector.fromList [])
                                          else parseCurveList (v, off, len, offA, aCount)
                                      in
                                        case aRes of
                                          CurvesTrunc msg => Truncated msg
                                        | CurvesUnsup msg => Unsupported msg
                                        | CurvesOk aVec =>
                                            let
                                              val aOpt = if offA = 0 then NONE else SOME aVec
                                            in
                                              if isAB then
                                                Parsed (LutAB {
                                                  inChans = inC,
                                                  outChans = outC,
                                                  aCurves = aOpt,
                                                  clut = clutOpt,
                                                  mCurves = mOpt,
                                                  matrix = matOpt,
                                                  bCurves = bCurves
                                                })
                                              else
                                                Parsed (LutBA {
                                                  inChans = inC,
                                                  outChans = outC,
                                                  bCurves = bCurves,
                                                  matrix = matOpt,
                                                  mCurves = mOpt,
                                                  clut = clutOpt,
                                                  aCurves = aOpt
                                                })
                                            end
                                      end
                                  in
                                    if offClut = 0 then parseAfterClut NONE
                                    else
                                      case parseABClut (v, off, len, offClut, inC, outC) of
                                        ClutOk c => parseAfterClut (SOME c)
                                      | ClutTrunc msg => Truncated msg
                                      | ClutUnsup msg => Unsupported msg
                                  end
                            end
                      end
                end
          | _ => Truncated "mAB/mBA offset exceeds bounds"
      end

  fun parse (v : Word8Vector.vector, off : int, len : int) : parse_result =
    if len < 4 then Truncated "LUT tag shorter than 4 bytes"
    else
      case IccBin.fourCC (v, off) of
        "mft1" => parseMft1 (v, off, len)
      | "mft2" => parseMft2 (v, off, len)
      | "mAB " => parseABorBA true (v, off, len)
      | "mBA " => parseABorBA false (v, off, len)
      | other => Unsupported ("unsupported LUT tag type '" ^ other ^ "'")

  (* ---- CLUT evaluation (1D linear, 2D bilinear, 3D Sakamoto tetrahedral,
          4D multilinear, and general N-D multilinear) ---- *)

  fun sampleClut (c : clut, nodeIdx : int, ch : int) : real =
    case c of
      Clut8 {outChans, data, baseOff, ...} =>
        Real.fromInt (IccBin.u8 (data, baseOff + nodeIdx * outChans + ch)) / 255.0
    | Clut16 {outChans, data, baseOff, ...} =>
        Real.fromInt (IccBin.u16 (data, baseOff + (nodeIdx * outChans + ch) * 2)) / 65535.0

  fun clutGrids (Clut8 {grids, ...}) = grids
    | clutGrids (Clut16 {grids, ...}) = grids

  fun clutOutChans (Clut8 {outChans, ...}) = outChans
    | clutOutChans (Clut16 {outChans, ...}) = outChans

  fun axisCoord (x : real, g : int) : int * int * real =
    if g <= 1 then (0, 0, 0.0)
    else
      let
        val pos = IccBin.clamp01 x * Real.fromInt (g - 1)
        val i = Real.trunc pos
      in
        if i >= g - 1 then (g - 1, 0, 0.0)
        else if i < 0 then (0, 1, 0.0)
        else (i, 1, pos - Real.fromInt i)
      end

  fun evalClut1D (c : clut, grids : int vector, outC : int, inp : real vector) : real vector =
    let
      val (ix, dx, fx) = axisCoord (Vector.sub (inp, 0), Vector.sub (grids, 0))
    in
      Vector.tabulate (outC, fn ch =>
        let
          val c0 = sampleClut (c, ix, ch)
          val c1 = sampleClut (c, ix + dx, ch)
        in
          c0 + fx * (c1 - c0)
        end)
    end

  fun evalClut2D (c : clut, grids : int vector, outC : int, inp : real vector) : real vector =
    let
      val g0 = Vector.sub (grids, 0)
      val g1 = Vector.sub (grids, 1)
      val (ix, dx, fx) = axisCoord (Vector.sub (inp, 0), g0)
      val (iy, dy, fy) = axisCoord (Vector.sub (inp, 1), g1)
      val n00 = ix * g1 + iy
      val n01 = ix * g1 + (iy + dy)
      val n10 = (ix + dx) * g1 + iy
      val n11 = (ix + dx) * g1 + (iy + dy)
    in
      Vector.tabulate (outC, fn ch =>
        let
          val c00 = sampleClut (c, n00, ch)
          val c01 = sampleClut (c, n01, ch)
          val c10 = sampleClut (c, n10, ch)
          val c11 = sampleClut (c, n11, ch)
          val a = c00 + fy * (c01 - c00)
          val b = c10 + fy * (c11 - c10)
        in
          a + fx * (b - a)
        end)
    end

  (* 6-simplex Sakamoto tetrahedral interpolation for 3-input CLUTs. *)
  fun evalClut3DTetra (c : clut, grids : int vector, outC : int, inp : real vector)
      : real vector =
    let
      val g0 = Vector.sub (grids, 0)
      val g1 = Vector.sub (grids, 1)
      val g2 = Vector.sub (grids, 2)
      val (ix, dx, fx) = axisCoord (Vector.sub (inp, 0), g0)
      val (iy, dy, fy) = axisCoord (Vector.sub (inp, 1), g1)
      val (iz, dz, fz) = axisCoord (Vector.sub (inp, 2), g2)
      val s1 = g2
      val s0 = g1 * g2
      val base = ix * s0 + iy * s1 + iz
      val ox = dx * s0
      val oy = dy * s1
      val oz = dz
      val n000 = base
      val n111 = base + ox + oy + oz
    in
      if fx >= fy then
        if fy >= fz then
          let
            val n1 = base + ox
            val n2 = base + ox + oy
          in
            Vector.tabulate (outC, fn ch =>
              let
                val v0 = sampleClut (c, n000, ch)
                val v1 = sampleClut (c, n1, ch)
                val v2 = sampleClut (c, n2, ch)
                val v3 = sampleClut (c, n111, ch)
              in
                v0 + fx * (v1 - v0) + fy * (v2 - v1) + fz * (v3 - v2)
              end)
          end
        else if fx >= fz then
          let
            val n1 = base + ox
            val n2 = base + ox + oz
          in
            Vector.tabulate (outC, fn ch =>
              let
                val v0 = sampleClut (c, n000, ch)
                val v1 = sampleClut (c, n1, ch)
                val v2 = sampleClut (c, n2, ch)
                val v3 = sampleClut (c, n111, ch)
              in
                v0 + fx * (v1 - v0) + fz * (v2 - v1) + fy * (v3 - v2)
              end)
          end
        else
          let
            val n1 = base + oz
            val n2 = base + ox + oz
          in
            Vector.tabulate (outC, fn ch =>
              let
                val v0 = sampleClut (c, n000, ch)
                val v1 = sampleClut (c, n1, ch)
                val v2 = sampleClut (c, n2, ch)
                val v3 = sampleClut (c, n111, ch)
              in
                v0 + fz * (v1 - v0) + fx * (v2 - v1) + fy * (v3 - v2)
              end)
          end
      else
        if fz >= fy then
          let
            val n1 = base + oz
            val n2 = base + oy + oz
          in
            Vector.tabulate (outC, fn ch =>
              let
                val v0 = sampleClut (c, n000, ch)
                val v1 = sampleClut (c, n1, ch)
                val v2 = sampleClut (c, n2, ch)
                val v3 = sampleClut (c, n111, ch)
              in
                v0 + fz * (v1 - v0) + fy * (v2 - v1) + fx * (v3 - v2)
              end)
          end
        else if fz >= fx then
          let
            val n1 = base + oy
            val n2 = base + oy + oz
          in
            Vector.tabulate (outC, fn ch =>
              let
                val v0 = sampleClut (c, n000, ch)
                val v1 = sampleClut (c, n1, ch)
                val v2 = sampleClut (c, n2, ch)
                val v3 = sampleClut (c, n111, ch)
              in
                v0 + fy * (v1 - v0) + fz * (v2 - v1) + fx * (v3 - v2)
              end)
          end
        else
          let
            val n1 = base + oy
            val n2 = base + ox + oy
          in
            Vector.tabulate (outC, fn ch =>
              let
                val v0 = sampleClut (c, n000, ch)
                val v1 = sampleClut (c, n1, ch)
                val v2 = sampleClut (c, n2, ch)
                val v3 = sampleClut (c, n111, ch)
              in
                v0 + fy * (v1 - v0) + fx * (v2 - v1) + fz * (v3 - v2)
              end)
          end
    end

  (* Exact 16-corner 4D multilinear interpolation for 4-input (CMYK) CLUTs. *)
  fun evalClut4D (c : clut, grids : int vector, outC : int, inp : real vector) : real vector =
    let
      val g0 = Vector.sub (grids, 0)
      val g1 = Vector.sub (grids, 1)
      val g2 = Vector.sub (grids, 2)
      val g3 = Vector.sub (grids, 3)
      val (i0, d0, f0) = axisCoord (Vector.sub (inp, 0), g0)
      val (i1, d1, f1) = axisCoord (Vector.sub (inp, 1), g1)
      val (i2, d2, f2) = axisCoord (Vector.sub (inp, 2), g2)
      val (i3, d3, f3) = axisCoord (Vector.sub (inp, 3), g3)
      val s2 = g3
      val s1 = g2 * s2
      val s0 = g1 * s1
      val base = i0 * s0 + i1 * s1 + i2 * s2 + i3
      val o0 = d0 * s0
      val o1 = d1 * s1
      val o2 = d2 * s2
      val o3 = d3
      fun lerp (a, b, t) = a + t * (b - a)
    in
      Vector.tabulate (outC, fn ch =>
        let
          fun s off = sampleClut (c, off, ch)
          fun lerp3 b = lerp (s b, s (b + o3), f3)
          fun lerp2 b = lerp (lerp3 b, lerp3 (b + o2), f2)
          fun lerp1 b = lerp (lerp2 b, lerp2 (b + o1), f1)
        in
          lerp (lerp1 base, lerp1 (base + o0), f0)
        end)
    end

  (* General N-D multilinear interpolation for inChans >= 5. *)
  fun evalClutND (c : clut, grids : int vector, outC : int, inp : real vector) : real vector =
    let
      val dims = Vector.length grids
      val coords = Vector.tabulate (dims, fn d =>
        axisCoord (Vector.sub (inp, d), Vector.sub (grids, d)))
      val strides =
        let
          val arr = Array.array (dims, 1)
          fun fill d =
            if d < 0 then ()
            else (
              Array.update (arr, d, Array.sub (arr, d + 1) * Vector.sub (grids, d + 1));
              fill (d - 1)
            )
        in
          if dims >= 2 then fill (dims - 2) else ();
          Array.vector arr
        end
      fun evalDim (ch, d, nodeOff) =
        let
          val (i, delta, f) = Vector.sub (coords, d)
          val st = Vector.sub (strides, d)
          val b0 = nodeOff + i * st
          val skipHi = delta = 0 orelse Real.== (f, 0.0)
        in
          if d + 1 = dims then
            if skipHi then sampleClut (c, b0, ch)
            else
              let
                val v0 = sampleClut (c, b0, ch)
                val v1 = sampleClut (c, b0 + delta * st, ch)
              in
                v0 + f * (v1 - v0)
              end
          else if skipHi then
            evalDim (ch, d + 1, b0)
          else
            let
              val v0 = evalDim (ch, d + 1, b0)
              val v1 = evalDim (ch, d + 1, b0 + delta * st)
            in
              v0 + f * (v1 - v0)
            end
        end
    in
      Vector.tabulate (outC, fn ch => evalDim (ch, 0, 0))
    end

  fun evalClut (c : clut, inp : real vector) : real vector =
    let
      val grids = clutGrids c
      val outC = clutOutChans c
    in
      case Vector.length grids of
        1 => evalClut1D (c, grids, outC, inp)
      | 2 => evalClut2D (c, grids, outC, inp)
      | 3 => evalClut3DTetra (c, grids, outC, inp)
      | 4 => evalClut4D (c, grids, outC, inp)
      | _ => evalClutND (c, grids, outC, inp)
    end

  fun applyCurves (cs : IccCurve.curve vector, inp : real vector) : real vector =
    Vector.tabulate (Vector.length cs, fn i =>
      IccCurve.eval (Vector.sub (cs, i)) (Vector.sub (inp, i)))

  fun applyMatrix3 (m : ColorSpace.mat3, inp : real vector) : real vector =
    if Vector.length inp <> 3 then inp
    else
      let
        val (x', y', z') =
          ColorSpace.mat3MulVec (m, (Vector.sub (inp, 0),
                                     Vector.sub (inp, 1),
                                     Vector.sub (inp, 2)))
      in
        Vector.fromList [IccBin.clamp01 x', IccBin.clamp01 y', IccBin.clamp01 z']
      end

  fun applyMatrix34 ({m, bias = (e10, e11, e12)} : matrix34, inp : real vector)
      : real vector =
    if Vector.length inp <> 3 then inp
    else
      let
        val (x', y', z') =
          ColorSpace.mat3MulVec (m, (Vector.sub (inp, 0),
                                     Vector.sub (inp, 1),
                                     Vector.sub (inp, 2)))
      in
        Vector.fromList [
          IccBin.clamp01 (x' + e10),
          IccBin.clamp01 (y' + e11),
          IccBin.clamp01 (z' + e12)
        ]
      end

  (* Evaluate a parsed LUT on normalized [0, 1] input channels.
     `applyMftMatrix` must be true ONLY when the input space of mft1/mft2 is XYZ. *)
  fun eval (applyMftMatrix : bool) (l : lut) (inp : real vector) : real vector =
    case l of
      LutMft {matrix, inLuts, clut, outLuts, ...} =>
        let
          val v0 = if applyMftMatrix then applyMatrix3 (matrix, inp) else inp
          val v1 = applyCurves (inLuts, v0)
          val v2 = evalClut (clut, v1)
        in
          applyCurves (outLuts, v2)
        end
    | LutAB {aCurves, clut, mCurves, matrix, bCurves, ...} =>
        let
          val v1 = case aCurves of SOME cs => applyCurves (cs, inp) | NONE => inp
          val v2 = case clut of SOME c => evalClut (c, v1) | NONE => v1
          val v3 = case mCurves of SOME cs => applyCurves (cs, v2) | NONE => v2
          val v4 = case matrix of SOME mat => applyMatrix34 (mat, v3) | NONE => v3
        in
          applyCurves (bCurves, v4)
        end
    | LutBA {bCurves, matrix, mCurves, clut, aCurves, ...} =>
        let
          val v1 = applyCurves (bCurves, inp)
          val v2 = case matrix of SOME mat => applyMatrix34 (mat, v1) | NONE => v1
          val v3 = case mCurves of SOME cs => applyCurves (cs, v2) | NONE => v2
          val v4 = case clut of SOME c => evalClut (c, v3) | NONE => v3
        in
          case aCurves of SOME cs => applyCurves (cs, v4) | NONE => v4
        end
end
