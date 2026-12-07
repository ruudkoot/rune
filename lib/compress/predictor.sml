(* TIFF Horizontal (2), TIFF Floating-Point (3, Adobe Tech Note 3), and PNG
   (10..15) row differencing predictors.

   Implements: PREDICTOR *)
structure Predictor :> PREDICTOR =
struct
  datatype kind =
      PredNone
    | TiffHorizontal
    | TiffFloat
    | PngNone
    | PngSub
    | PngUp
    | PngAverage
    | PngPaeth
    | PngOptimum

  type params = {
    kind : kind,
    columns : int,
    colors : int,
    bitsPerComponent : int
  }

  fun fail (code, message, byteOffset) =
    raise Deflate.CompressError {code = code, message = message, byteOffset = byteOffset}

  fun fromPdfCode 1 = SOME PredNone
    | fromPdfCode 2 = SOME TiffHorizontal
    | fromPdfCode 3 = SOME TiffFloat
    | fromPdfCode 10 = SOME PngNone
    | fromPdfCode 11 = SOME PngSub
    | fromPdfCode 12 = SOME PngUp
    | fromPdfCode 13 = SOME PngAverage
    | fromPdfCode 14 = SOME PngPaeth
    | fromPdfCode 15 = SOME PngOptimum
    | fromPdfCode _ = NONE

  fun toPdfCode PredNone = 1
    | toPdfCode TiffHorizontal = 2
    | toPdfCode TiffFloat = 3
    | toPdfCode PngNone = 10
    | toPdfCode PngSub = 11
    | toPdfCode PngUp = 12
    | toPdfCode PngAverage = 13
    | toPdfCode PngPaeth = 14
    | toPdfCode PngOptimum = 15

  fun checkBase {kind = _, columns, colors, bitsPerComponent} =
    (if columns <= 0 then
       fail ("PREDICTOR-PARAM", "columns must be positive", 0)
     else ();
     if colors <= 0 then
       fail ("PREDICTOR-PARAM", "colors must be positive", 0)
     else ();
     if bitsPerComponent <= 0 then
       fail ("PREDICTOR-PARAM", "bitsPerComponent must be positive", 0)
     else ())

  fun isTiffHorizBpc b =
    b = 1 orelse b = 2 orelse b = 4 orelse b = 8 orelse b = 16 orelse b = 32

  fun isTiffFloatBpc b =
    b = 16 orelse b = 32 orelse b = 64

  fun isPngBpc b =
    b = 1 orelse b = 2 orelse b = 4 orelse b = 8 orelse b = 16 orelse b = 32

  fun paeth (a, b, c) =
    let
      val p = a + b - c
      val pa = Int.abs (p - a)
      val pb = Int.abs (p - b)
      val pc = Int.abs (p - c)
    in
      if pa <= pb andalso pa <= pc then a
      else if pb <= pc then b
      else c
    end

  (* ---- TIFF Horizontal Predictor (Code 2) ---- *)

  fun tiffHoriz (isApply, {columns, colors, bitsPerComponent, kind = _} : params, data) =
    let
      val () =
        if not (isTiffHorizBpc bitsPerComponent) then
          fail ("PREDICTOR-PARAM", "TiffHorizontal requires bitsPerComponent in {1,2,4,8,16,32}", 0)
        else ()
      val wc = columns * colors
      val rowBytes = (wc * bitsPerComponent + 7) div 8
      val inLen = Word8Vector.length data
      val () =
        if inLen mod rowBytes <> 0 then
          fail ("PREDICTOR-SIZE", "input length is not a multiple of row byte width", 0)
        else ()
      val numRows = inLen div rowBytes
      val out = Word8Array.array (inLen, 0w0)
    in
      if bitsPerComponent = 8 then
        let
          fun doRow r =
            if r >= numRows then ()
            else
              let
                val base = r * rowBytes
                val initLimit = Int.min (colors, rowBytes)
                fun copyInit i =
                  if i >= initLimit then ()
                  else
                    (Word8Array.update (out, base + i, Word8Vector.sub (data, base + i));
                     copyInit (i + 1))
                fun doRest i =
                  if i >= rowBytes then ()
                  else
                    let
                      val cur = Word8Vector.sub (data, base + i)
                      val v =
                        if isApply then
                          Word8.- (cur, Word8Vector.sub (data, base + i - colors))
                        else
                          Word8.+ (cur, Word8Array.sub (out, base + i - colors))
                    in
                      Word8Array.update (out, base + i, v);
                      doRest (i + 1)
                    end
              in
                copyInit 0;
                doRest colors;
                doRow (r + 1)
              end
        in
          doRow 0;
          Word8Array.vector out
        end
      else if bitsPerComponent = 16 then
        let
          fun readU16Vec (v, off) =
            let
              val hi = Word.fromInt (Word8.toInt (Word8Vector.sub (v, off)))
              val lo = Word.fromInt (Word8.toInt (Word8Vector.sub (v, off + 1)))
            in
              Word.orb (Word.<< (hi, 0w8), lo)
            end
          fun readU16Arr (a, off) =
            let
              val hi = Word.fromInt (Word8.toInt (Word8Array.sub (a, off)))
              val lo = Word.fromInt (Word8.toInt (Word8Array.sub (a, off + 1)))
            in
              Word.orb (Word.<< (hi, 0w8), lo)
            end
          fun writeU16Arr (a, off, w) =
            (Word8Array.update (a, off, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w8), 0wxFF))));
             Word8Array.update (a, off + 1, Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF)))))
          fun doRow r =
            if r >= numRows then ()
            else
              let
                val base = r * rowBytes
                val initLimit = Int.min (colors, wc)
                fun copyInit j =
                  if j >= initLimit then ()
                  else
                    let val off = base + j * 2
                    in
                      Word8Array.update (out, off, Word8Vector.sub (data, off));
                      Word8Array.update (out, off + 1, Word8Vector.sub (data, off + 1));
                      copyInit (j + 1)
                    end
                fun doRest j =
                  if j >= wc then ()
                  else
                    let
                      val off = base + j * 2
                      val prevOff = base + (j - colors) * 2
                      val cur = readU16Vec (data, off)
                      val res =
                        if isApply then Word.andb (Word.- (cur, readU16Vec (data, prevOff)), 0wxFFFF)
                        else Word.andb (Word.+ (cur, readU16Arr (out, prevOff)), 0wxFFFF)
                    in
                      writeU16Arr (out, off, res);
                      doRest (j + 1)
                    end
              in
                copyInit 0;
                doRest colors;
                doRow (r + 1)
              end
        in
          doRow 0;
          Word8Array.vector out
        end
      else if bitsPerComponent = 32 then
        let
          fun readU32Vec (v, off) =
            let
              val b0 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off)))
              val b1 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 1)))
              val b2 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 2)))
              val b3 = Word32.fromInt (Word8.toInt (Word8Vector.sub (v, off + 3)))
            in
              Word32.orb (Word32.<< (b0, 0w24),
                Word32.orb (Word32.<< (b1, 0w16),
                  Word32.orb (Word32.<< (b2, 0w8), b3)))
            end
          fun readU32Arr (a, off) =
            let
              val b0 = Word32.fromInt (Word8.toInt (Word8Array.sub (a, off)))
              val b1 = Word32.fromInt (Word8.toInt (Word8Array.sub (a, off + 1)))
              val b2 = Word32.fromInt (Word8.toInt (Word8Array.sub (a, off + 2)))
              val b3 = Word32.fromInt (Word8.toInt (Word8Array.sub (a, off + 3)))
            in
              Word32.orb (Word32.<< (b0, 0w24),
                Word32.orb (Word32.<< (b1, 0w16),
                  Word32.orb (Word32.<< (b2, 0w8), b3)))
            end
          fun writeU32Arr (a, off, w) =
            (Word8Array.update (a, off, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w24), 0wxFF))));
             Word8Array.update (a, off + 1, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w16), 0wxFF))));
             Word8Array.update (a, off + 2, Word8.fromInt (Word32.toInt (Word32.andb (Word32.>> (w, 0w8), 0wxFF))));
             Word8Array.update (a, off + 3, Word8.fromInt (Word32.toInt (Word32.andb (w, 0wxFF)))))
          fun doRow r =
            if r >= numRows then ()
            else
              let
                val base = r * rowBytes
                val initLimit = Int.min (colors, wc)
                fun copyInit j =
                  if j >= initLimit then ()
                  else
                    let val off = base + j * 4
                    in
                      Word8Array.update (out, off, Word8Vector.sub (data, off));
                      Word8Array.update (out, off + 1, Word8Vector.sub (data, off + 1));
                      Word8Array.update (out, off + 2, Word8Vector.sub (data, off + 2));
                      Word8Array.update (out, off + 3, Word8Vector.sub (data, off + 3));
                      copyInit (j + 1)
                    end
                fun doRest j =
                  if j >= wc then ()
                  else
                    let
                      val off = base + j * 4
                      val prevOff = base + (j - colors) * 4
                      val cur = readU32Vec (data, off)
                      val res =
                        if isApply then Word32.- (cur, readU32Vec (data, prevOff))
                        else Word32.+ (cur, readU32Arr (out, prevOff))
                    in
                      writeU32Arr (out, off, res);
                      doRest (j + 1)
                    end
              in
                copyInit 0;
                doRest colors;
                doRow (r + 1)
              end
        in
          doRow 0;
          Word8Array.vector out
        end
      else
        (* Sub-byte packed big-endian samples: bpc in {1, 2, 4} *)
        let
          val spb = 8 div bitsPerComponent
          val modulus =
            if bitsPerComponent = 1 then 2
            else if bitsPerComponent = 2 then 4
            else 16
          val samples = Array.array (wc, 0)
          val outSamples = Array.array (wc, 0)

          fun unpackRow base =
            let
              fun go j =
                if j >= wc then ()
                else
                  let
                    val bv = Word8.toInt (Word8Vector.sub (data, base + (j div spb)))
                    val slot = j mod spb
                    val shift = Word.fromInt (8 - (slot + 1) * bitsPerComponent)
                    val s = Word.toInt (Word.>> (Word.fromInt bv, shift)) mod modulus
                  in
                    Array.update (samples, j, s);
                    go (j + 1)
                  end
            in
              go 0
            end

          fun packRow (base, srcArr) =
            let
              fun doByte bi =
                if bi >= rowBytes then ()
                else
                  let
                    val j0 = bi * spb
                    fun build (slot, acc) =
                      if slot >= spb then acc
                      else
                        let
                          val j = j0 + slot
                          val v = if j < wc then Array.sub (srcArr, j) else 0
                        in
                          build (slot + 1, acc * modulus + v)
                        end
                  in
                    Word8Array.update (out, base + bi, Word8.fromInt (build (0, 0)));
                    doByte (bi + 1)
                  end
            in
              doByte 0
            end

          fun doRow r =
            if r >= numRows then ()
            else
              let
                val base = r * rowBytes
                val () = unpackRow base
                val initLimit = Int.min (colors, wc)
                fun copyInit j =
                  if j >= initLimit then ()
                  else (Array.update (outSamples, j, Array.sub (samples, j)); copyInit (j + 1))
                fun doRest j =
                  if j >= wc then ()
                  else
                    let
                      val cur = Array.sub (samples, j)
                      val v =
                        if isApply then
                          (cur - Array.sub (samples, j - colors) + modulus) mod modulus
                        else
                          (cur + Array.sub (outSamples, j - colors)) mod modulus
                    in
                      Array.update (outSamples, j, v);
                      doRest (j + 1)
                    end
              in
                copyInit 0;
                doRest colors;
                packRow (base, outSamples);
                doRow (r + 1)
              end
        in
          doRow 0;
          Word8Array.vector out
        end
    end

  (* ---- TIFF Floating-Point Predictor (Code 3, Adobe Tech Note 3) ---- *)

  fun tiffFloat (isApply, {columns, colors, bitsPerComponent, kind = _} : params, data) =
    let
      val () =
        if not (isTiffFloatBpc bitsPerComponent) then
          fail ("PREDICTOR-PARAM", "TiffFloat requires bitsPerComponent in {16,32,64}", 0)
        else ()
      val bps = bitsPerComponent div 8
      val wc = columns * colors
      val rowBytes = wc * bps
      val inLen = Word8Vector.length data
      val () =
        if inLen mod rowBytes <> 0 then
          fail ("PREDICTOR-SIZE", "input length is not a multiple of float row byte width", 0)
        else ()
      val numRows = inLen div rowBytes
      val out = Word8Array.array (inLen, 0w0)
      val shuffled = Word8Array.array (rowBytes, 0w0)
      val initLimit = Int.min (colors, rowBytes)

      fun doRow r =
        if r >= numRows then ()
        else
          let
            val base = r * rowBytes
          in
            if isApply then
              let
                (* 1. Transpose row into bps byte planes (MSB plane k=0 first) *)
                fun transposeS s =
                  if s >= wc then ()
                  else
                    let
                      val srcOff = base + s * bps
                      fun loopK k =
                        if k >= bps then ()
                        else
                          (Word8Array.update (shuffled, k * wc + s, Word8Vector.sub (data, srcOff + k));
                           loopK (k + 1))
                    in
                      loopK 0;
                      transposeS (s + 1)
                    end
                (* 2. Horizontal byte delta across whole rowBytes with stride colors *)
                fun copyInit i =
                  if i >= initLimit then ()
                  else (Word8Array.update (out, base + i, Word8Array.sub (shuffled, i)); copyInit (i + 1))
                fun diffRest i =
                  if i >= rowBytes then ()
                  else
                    (Word8Array.update (out, base + i,
                       Word8.- (Word8Array.sub (shuffled, i), Word8Array.sub (shuffled, i - colors)));
                     diffRest (i + 1))
              in
                transposeS 0;
                copyInit 0;
                diffRest colors;
                doRow (r + 1)
              end
            else
              let
                (* 1. Accumulate horizontal byte sum across whole rowBytes with stride colors *)
                fun copyInit i =
                  if i >= initLimit then ()
                  else (Word8Array.update (shuffled, i, Word8Vector.sub (data, base + i)); copyInit (i + 1))
                fun accRest i =
                  if i >= rowBytes then ()
                  else
                    (Word8Array.update (shuffled, i,
                       Word8.+ (Word8Vector.sub (data, base + i), Word8Array.sub (shuffled, i - colors)));
                     accRest (i + 1))
                (* 2. Un-transpose planes back to big-endian samples *)
                fun untransposeS s =
                  if s >= wc then ()
                  else
                    let
                      val dstOff = base + s * bps
                      fun loopK k =
                        if k >= bps then ()
                        else
                          (Word8Array.update (out, dstOff + k, Word8Array.sub (shuffled, k * wc + s));
                           loopK (k + 1))
                    in
                      loopK 0;
                      untransposeS (s + 1)
                    end
              in
                copyInit 0;
                accRest colors;
                untransposeS 0;
                doRow (r + 1)
              end
          end
    in
      doRow 0;
      Word8Array.vector out
    end

  (* ---- PNG Predictors (Codes 10..15) ---- *)

  fun pngApply ({kind, columns, colors, bitsPerComponent} : params, data) =
    let
      val () =
        if not (isPngBpc bitsPerComponent) then
          fail ("PREDICTOR-PARAM", "PNG predictor requires bitsPerComponent in {1,2,4,8,16,32}", 0)
        else ()
      val rawRowBytes = (columns * colors * bitsPerComponent + 7) div 8
      val bpp = Int.max (1, (colors * bitsPerComponent + 7) div 8)
      val encRowBytes = 1 + rawRowBytes
      val inLen = Word8Vector.length data
      val () =
        if inLen mod rawRowBytes <> 0 then
          fail ("PREDICTOR-SIZE", "input length is not a multiple of raw row byte width", 0)
        else ()
      val numRows = inLen div rawRowBytes
      val out = Word8Array.array (numRows * encRowBytes, 0w0)

      fun rawAt (r, x) = Word8.toInt (Word8Vector.sub (data, r * rawRowBytes + x))

      fun filtVal (tag, r, x) =
        let
          val cur = rawAt (r, x)
          val a = if x >= bpp then rawAt (r, x - bpp) else 0
          val b = if r > 0 then rawAt (r - 1, x) else 0
          val c = if r > 0 andalso x >= bpp then rawAt (r - 1, x - bpp) else 0
          val pred =
            case tag of
              0 => 0
            | 1 => a
            | 2 => b
            | 3 => (a + b) div 2
            | _ => paeth (a, b, c)
        in
          (cur - pred + 256) mod 256
        end

      fun rowSad (tag, r) =
        let
          fun go (x, acc) =
            if x >= rawRowBytes then acc
            else
              let
                val v = filtVal (tag, r, x)
                val mag = if v <= 128 then v else 256 - v
              in
                go (x + 1, acc + mag)
              end
        in
          go (0, 0)
        end

      fun chooseTag r =
        case kind of
          PngNone => 0
        | PngSub => 1
        | PngUp => 2
        | PngAverage => 3
        | PngPaeth => 4
        | _ =>
            let
              fun best (t, bTag, bSad) =
                if t > 4 then bTag
                else
                  let val s = rowSad (t, r)
                  in
                    if s < bSad then best (t + 1, t, s)
                    else best (t + 1, bTag, bSad)
                  end
            in
              best (1, 0, rowSad (0, r))
            end

      fun doRow r =
        if r >= numRows then ()
        else
          let
            val tag = chooseTag r
            val outBase = r * encRowBytes
            val () = Word8Array.update (out, outBase, Word8.fromInt tag)
            fun writeBytes x =
              if x >= rawRowBytes then ()
              else
                (Word8Array.update (out, outBase + 1 + x, Word8.fromInt (filtVal (tag, r, x)));
                 writeBytes (x + 1))
          in
            writeBytes 0;
            doRow (r + 1)
          end
    in
      doRow 0;
      Word8Array.vector out
    end

  fun pngUnapply ({kind = _, columns, colors, bitsPerComponent} : params, data) =
    let
      val () =
        if not (isPngBpc bitsPerComponent) then
          fail ("PREDICTOR-PARAM", "PNG predictor requires bitsPerComponent in {1,2,4,8,16,32}", 0)
        else ()
      val rawRowBytes = (columns * colors * bitsPerComponent + 7) div 8
      val bpp = Int.max (1, (colors * bitsPerComponent + 7) div 8)
      val encRowBytes = 1 + rawRowBytes
      val inLen = Word8Vector.length data
      val () =
        if inLen mod encRowBytes <> 0 then
          fail ("PREDICTOR-SIZE", "input length is not a multiple of filtered PNG row width", 0)
        else ()
      val numRows = inLen div encRowBytes
      val out = Word8Array.array (numRows * rawRowBytes, 0w0)

      fun doRow r =
        if r >= numRows then ()
        else
          let
            val inBase = r * encRowBytes
            val outBase = r * rawRowBytes
            val tag = Word8.toInt (Word8Vector.sub (data, inBase))
            val () =
              if tag < 0 orelse tag > 4 then
                fail ("PREDICTOR-FILTER", "invalid PNG filter byte " ^ Int.toString tag, inBase)
              else ()
            fun recon x =
              if x >= rawRowBytes then ()
              else
                let
                  val f = Word8.toInt (Word8Vector.sub (data, inBase + 1 + x))
                  val a = if x >= bpp then Word8.toInt (Word8Array.sub (out, outBase + x - bpp)) else 0
                  val b = if r > 0 then Word8.toInt (Word8Array.sub (out, outBase - rawRowBytes + x)) else 0
                  val c =
                    if r > 0 andalso x >= bpp then
                      Word8.toInt (Word8Array.sub (out, outBase - rawRowBytes + x - bpp))
                    else 0
                  val pred =
                    case tag of
                      0 => 0
                    | 1 => a
                    | 2 => b
                    | 3 => (a + b) div 2
                    | _ => paeth (a, b, c)
                in
                  Word8Array.update (out, outBase + x, Word8.fromInt ((f + pred) mod 256));
                  recon (x + 1)
                end
          in
            recon 0;
            doRow (r + 1)
          end
    in
      doRow 0;
      Word8Array.vector out
    end

  fun apply (p : params) data =
    (checkBase p;
     case #kind p of
       PredNone => data
     | TiffHorizontal => tiffHoriz (true, p, data)
     | TiffFloat => tiffFloat (true, p, data)
     | _ => pngApply (p, data))

  fun unapply (p : params) data =
    (checkBase p;
     case #kind p of
       PredNone => data
     | TiffHorizontal => tiffHoriz (false, p, data)
     | TiffFloat => tiffFloat (false, p, data)
     | _ => pngUnapply (p, data))
end
