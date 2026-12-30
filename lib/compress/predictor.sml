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

  fun rowBytesInf (columns, colors, bpc) =
    IntInf.div (
      IntInf.+ (
        IntInf.* (IntInf.* (IntInf.fromInt columns, IntInf.fromInt colors),
                  IntInf.fromInt bpc),
        IntInf.fromInt 7),
      IntInf.fromInt 8)

  (* ---- TIFF Horizontal Predictor (Code 2) ---- *)

  fun tiffHoriz (isApply, {columns, colors, bitsPerComponent, kind = _} : params, data) =
    let
      val () =
        if not (isTiffHorizBpc bitsPerComponent) then
          fail ("PREDICTOR-PARAM", "TiffHorizontal requires bitsPerComponent in {1,2,4,8,16,32}", 0)
        else ()
      val wcInf = IntInf.* (IntInf.fromInt columns, IntInf.fromInt colors)
      val rBytesInf = rowBytesInf (columns, colors, bitsPerComponent)
      val inLen = Word8Vector.length data
    in
      if inLen = 0 then Word8Vector.fromList []
      else
        let
          val inLenInf = IntInf.fromInt inLen
          val () =
            if IntInf.> (rBytesInf, inLenInf) orelse IntInf.mod (inLenInf, rBytesInf) <> IntInf.fromInt 0 then
              fail ("PREDICTOR-SIZE", "input length is not a multiple of row byte width", 0)
            else if IntInf.> (wcInf, IntInf.fromInt Array.maxLen) then
              fail ("PREDICTOR-SIZE", "row sample count exceeds Array.maxLen", 0)
            else ()
          val wc = IntInf.toInt wcInf
          val rowBytes = IntInf.toInt rBytesInf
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
          val readU16Arr = Binary.getU16BEArr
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
                      val cur = Binary.getU16BE (data, off)
                      val res =
                        if isApply then (cur - Binary.getU16BE (data, prevOff) + 65536) mod 65536
                        else (cur + readU16Arr (out, prevOff)) mod 65536
                    in
                      Binary.setU16BE (out, off, res);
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
          val readU32Arr = Binary.getU32BEArr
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
                      val cur = Binary.getU32BE (data, off)
                      val res =
                        if isApply then Word32.- (cur, Binary.getU32BE (data, prevOff))
                        else Word32.+ (cur, readU32Arr (out, prevOff))
                    in
                      Binary.setU32BE (out, off, res);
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
    end

  (* ---- TIFF Floating-Point Predictor (Code 3, Adobe Tech Note 3) ---- *)

  fun tiffFloat (isApply, {columns, colors, bitsPerComponent, kind = _} : params, data) =
    let
      val () =
        if not (isTiffFloatBpc bitsPerComponent) then
          fail ("PREDICTOR-PARAM", "TiffFloat requires bitsPerComponent in {16,32,64}", 0)
        else ()
      val bps = bitsPerComponent div 8
      val wcInf = IntInf.* (IntInf.fromInt columns, IntInf.fromInt colors)
      val rBytesInf = IntInf.* (wcInf, IntInf.fromInt bps)
      val inLen = Word8Vector.length data
    in
      if inLen = 0 then Word8Vector.fromList []
      else
        let
          val inLenInf = IntInf.fromInt inLen
          val () =
            if IntInf.> (rBytesInf, inLenInf) orelse IntInf.mod (inLenInf, rBytesInf) <> IntInf.fromInt 0 then
              fail ("PREDICTOR-SIZE", "input length is not a multiple of float row byte width", 0)
            else ()
          val wc = IntInf.toInt wcInf
          val rowBytes = IntInf.toInt rBytesInf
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
    end

  (* ---- PNG Predictors (Codes 10..15) ---- *)

  fun unfilterPngRow {src, srcOff, prev, hasPrev, dst, rowBytes, bpp} : unit =
    let
      val effBpp = Int.max (1, bpp)
      val ft = Word8.toInt (Word8Vector.sub (src, srcOff))
      val dataOff = srcOff + 1
    in
      case ft of
        0 =>
          let fun loop i = if i >= rowBytes then () else (Word8Array.update (dst, i, Word8Vector.sub (src, dataOff + i)); loop (i + 1))
          in loop 0 end
      | 1 =>
          let
            fun loop i =
              if i >= rowBytes then ()
              else
                let val x = Word8Vector.sub (src, dataOff + i)
                    val v = if i < effBpp then x else Word8.+ (x, Word8Array.sub (dst, i - effBpp))
                in Word8Array.update (dst, i, v); loop (i + 1) end
          in loop 0 end
      | 2 =>
          if not hasPrev then
            let fun loop i = if i >= rowBytes then () else (Word8Array.update (dst, i, Word8Vector.sub (src, dataOff + i)); loop (i + 1))
            in loop 0 end
          else
            let
              fun loop i =
                if i >= rowBytes then ()
                else (Word8Array.update (dst, i, Word8.+ (Word8Vector.sub (src, dataOff + i), Word8Array.sub (prev, i))); loop (i + 1))
            in loop 0 end
      | 3 =>
          if not hasPrev then
            let
              fun loop i =
                if i >= rowBytes then ()
                else
                  let
                    val x = Word8.toInt (Word8Vector.sub (src, dataOff + i))
                    val a = if i < effBpp then 0 else Word8.toInt (Word8Array.sub (dst, i - effBpp))
                  in Word8Array.update (dst, i, Word8.fromInt ((x + (a div 2)) mod 256)); loop (i + 1) end
            in loop 0 end
          else
            let
              fun loop i =
                if i >= rowBytes then ()
                else
                  let
                    val x = Word8.toInt (Word8Vector.sub (src, dataOff + i))
                    val a = if i < effBpp then 0 else Word8.toInt (Word8Array.sub (dst, i - effBpp))
                    val b = Word8.toInt (Word8Array.sub (prev, i))
                  in Word8Array.update (dst, i, Word8.fromInt ((x + ((a + b) div 2)) mod 256)); loop (i + 1) end
            in loop 0 end
      | 4 =>
          if not hasPrev then
            let
              fun loop i =
                if i >= rowBytes then ()
                else
                  let
                    val x = Word8.toInt (Word8Vector.sub (src, dataOff + i))
                    val a = if i < effBpp then 0 else Word8.toInt (Word8Array.sub (dst, i - effBpp))
                  in Word8Array.update (dst, i, Word8.fromInt ((x + paeth (a, 0, 0)) mod 256)); loop (i + 1) end
            in loop 0 end
          else
            let
              fun loop i =
                if i >= rowBytes then ()
                else
                  let
                    val x = Word8.toInt (Word8Vector.sub (src, dataOff + i))
                    val a = if i < effBpp then 0 else Word8.toInt (Word8Array.sub (dst, i - effBpp))
                    val b = Word8.toInt (Word8Array.sub (prev, i))
                    val c = if i < effBpp then 0 else Word8.toInt (Word8Array.sub (prev, i - effBpp))
                  in Word8Array.update (dst, i, Word8.fromInt ((x + paeth (a, b, c)) mod 256)); loop (i + 1) end
            in loop 0 end
      | _ => fail ("PREDICTOR-FILTER", "invalid PNG filter byte " ^ Int.toString ft, srcOff)
    end

  fun signedAbsByteW64 (w : Word8.word) : Word64.word =
    let val b = Word8.toInt w
    in Word64.fromInt (if b < 128 then b else 256 - b) end

  fun applyPngFilterOnly (ft : int, cur : Word8Array.array, prev : Word8Array.array, hasPrev : bool,
                          dst : Word8Array.array, dstOff : int, rowBytes : int, bpp : int) : unit =
    case ft of
      0 =>
        let fun loop i = if i >= rowBytes then () else (Word8Array.update (dst, dstOff + i, Word8Array.sub (cur, i)); loop (i + 1))
        in loop 0 end
    | 1 =>
        let
          fun loop i =
            if i >= rowBytes then ()
            else
              let
                val x = Word8Array.sub (cur, i)
                val f = if i < bpp then x else Word8.- (x, Word8Array.sub (cur, i - bpp))
              in Word8Array.update (dst, dstOff + i, f); loop (i + 1) end
        in loop 0 end
    | 2 =>
        let
          fun loop i =
            if i >= rowBytes then ()
            else
              let
                val x = Word8Array.sub (cur, i)
                val f = if hasPrev then Word8.- (x, Word8Array.sub (prev, i)) else x
              in Word8Array.update (dst, dstOff + i, f); loop (i + 1) end
        in loop 0 end
    | 3 =>
        let
          fun loop i =
            if i >= rowBytes then ()
            else
              let
                val x = Word8.toInt (Word8Array.sub (cur, i))
                val a = if i < bpp then 0 else Word8.toInt (Word8Array.sub (cur, i - bpp))
                val b = if hasPrev then Word8.toInt (Word8Array.sub (prev, i)) else 0
                val f = Word8.fromInt ((x - ((a + b) div 2)) mod 256)
              in Word8Array.update (dst, dstOff + i, f); loop (i + 1) end
        in loop 0 end
    | _ =>
        let
          fun loop i =
            if i >= rowBytes then ()
            else
              let
                val x = Word8.toInt (Word8Array.sub (cur, i))
                val a = if i < bpp then 0 else Word8.toInt (Word8Array.sub (cur, i - bpp))
                val b = if hasPrev then Word8.toInt (Word8Array.sub (prev, i)) else 0
                val c = if hasPrev andalso i >= bpp then Word8.toInt (Word8Array.sub (prev, i - bpp)) else 0
                val f = Word8.fromInt ((x - paeth (a, b, c)) mod 256)
              in Word8Array.update (dst, dstOff + i, f); loop (i + 1) end
        in loop 0 end

  fun applyPngFilterAndSad (ft : int, cur : Word8Array.array, prev : Word8Array.array, hasPrev : bool,
                            dst : Word8Array.array, dstOff : int, rowBytes : int, bpp : int) : Word64.word =
    case ft of
      0 =>
        let
          fun loop (i, sad) =
            if i >= rowBytes then sad
            else
              let val x = Word8Array.sub (cur, i)
              in Word8Array.update (dst, dstOff + i, x); loop (i + 1, Word64.+ (sad, signedAbsByteW64 x)) end
        in loop (0, 0w0) end
    | 1 =>
        let
          fun loop (i, sad) =
            if i >= rowBytes then sad
            else
              let
                val x = Word8Array.sub (cur, i)
                val f = if i < bpp then x else Word8.- (x, Word8Array.sub (cur, i - bpp))
              in Word8Array.update (dst, dstOff + i, f); loop (i + 1, Word64.+ (sad, signedAbsByteW64 f)) end
        in loop (0, 0w0) end
    | 2 =>
        let
          fun loop (i, sad) =
            if i >= rowBytes then sad
            else
              let
                val x = Word8Array.sub (cur, i)
                val f = if hasPrev then Word8.- (x, Word8Array.sub (prev, i)) else x
              in Word8Array.update (dst, dstOff + i, f); loop (i + 1, Word64.+ (sad, signedAbsByteW64 f)) end
        in loop (0, 0w0) end
    | 3 =>
        let
          fun loop (i, sad) =
            if i >= rowBytes then sad
            else
              let
                val x = Word8.toInt (Word8Array.sub (cur, i))
                val a = if i < bpp then 0 else Word8.toInt (Word8Array.sub (cur, i - bpp))
                val b = if hasPrev then Word8.toInt (Word8Array.sub (prev, i)) else 0
                val f = Word8.fromInt ((x - ((a + b) div 2)) mod 256)
              in Word8Array.update (dst, dstOff + i, f); loop (i + 1, Word64.+ (sad, signedAbsByteW64 f)) end
        in loop (0, 0w0) end
    | _ =>
        let
          fun loop (i, sad) =
            if i >= rowBytes then sad
            else
              let
                val x = Word8.toInt (Word8Array.sub (cur, i))
                val a = if i < bpp then 0 else Word8.toInt (Word8Array.sub (cur, i - bpp))
                val b = if hasPrev then Word8.toInt (Word8Array.sub (prev, i)) else 0
                val c = if hasPrev andalso i >= bpp then Word8.toInt (Word8Array.sub (prev, i - bpp)) else 0
                val f = Word8.fromInt ((x - paeth (a, b, c)) mod 256)
              in Word8Array.update (dst, dstOff + i, f); loop (i + 1, Word64.+ (sad, signedAbsByteW64 f)) end
        in loop (0, 0w0) end

  fun filterPngRow {kind, cur, prev, hasPrev, out, outOff, rowBytes, bpp, trial, best} : unit =
    let
      val effBpp = Int.max (1, bpp)
      fun emitFixed ft =
        (Word8Array.update (out, outOff, Word8.fromInt ft);
         applyPngFilterOnly (ft, cur, prev, hasPrev, out, outOff + 1, rowBytes, effBpp))
    in
      case kind of
        PngNone => emitFixed 0
      | PngSub => emitFixed 1
      | PngUp => emitFixed 2
      | PngAverage => emitFixed 3
      | PngPaeth => emitFixed 4
      | _ =>
          let
            val bestSad = ref (applyPngFilterAndSad (0, cur, prev, hasPrev, best, 0, rowBytes, effBpp))
            val bestFt = ref 0
            fun tryFt ft =
              if ft > 4 then ()
              else
                let val sad = applyPngFilterAndSad (ft, cur, prev, hasPrev, trial, 0, rowBytes, effBpp)
                in
                  if Word64.< (sad, !bestSad) then
                    (bestSad := sad;
                     bestFt := ft;
                     Word8ArraySlice.copy {src = Word8ArraySlice.slice (trial, 0, SOME rowBytes), dst = best, di = 0})
                  else ();
                  tryFt (ft + 1)
                end
            val () = tryFt 1
          in
            Word8Array.update (out, outOff, Word8.fromInt (!bestFt));
            Word8ArraySlice.copy {src = Word8ArraySlice.slice (best, 0, SOME rowBytes), dst = out, di = outOff + 1}
          end
    end

  fun pngApply ({kind, columns, colors, bitsPerComponent} : params, data) =
    let
      val () =
        if not (isPngBpc bitsPerComponent) then
          fail ("PREDICTOR-PARAM", "PNG predictor requires bitsPerComponent in {1,2,4,8,16,32}", 0)
        else ()
      val rBytesInf = rowBytesInf (columns, colors, bitsPerComponent)
      val inLen = Word8Vector.length data
    in
      if inLen = 0 then Word8Vector.fromList []
      else
        let
          val inLenInf = IntInf.fromInt inLen
          val () =
            if IntInf.> (rBytesInf, inLenInf) orelse IntInf.mod (inLenInf, rBytesInf) <> IntInf.fromInt 0 then
              fail ("PREDICTOR-SIZE", "input length is not a multiple of raw row byte width", 0)
            else ()
          val rawRowBytes = IntInf.toInt rBytesInf
          val encRowBytesInf = IntInf.+ (rBytesInf, IntInf.fromInt 1)
          val numRowsInf = IntInf.div (inLenInf, rBytesInf)
          val outLenInf = IntInf.* (numRowsInf, encRowBytesInf)
          val () =
            if IntInf.> (outLenInf, IntInf.fromInt Word8Array.maxLen) then
              fail ("OUTPUT-LIMIT", "PNG predictor output exceeds maximum array length", 0)
            else ()
          val bpp = Int.max (1, IntInf.toInt (rowBytesInf (1, colors, bitsPerComponent)))
          val encRowBytes = IntInf.toInt encRowBytesInf
          val numRows = IntInf.toInt numRowsInf
          val out = Word8Array.array (IntInf.toInt outLenInf, 0w0)
          val cur = Word8Array.array (rawRowBytes, 0w0)
          val prev = Word8Array.array (rawRowBytes, 0w0)
          val scratchLen = if kind = PngOptimum then rawRowBytes else 0
          val trial = Word8Array.array (scratchLen, 0w0)
          val best = Word8Array.array (scratchLen, 0w0)
          fun doRow r =
            if r >= numRows then ()
            else
              (Word8ArraySlice.copyVec {
                 src = Word8VectorSlice.slice (data, r * rawRowBytes, SOME rawRowBytes),
                 dst = cur, di = 0
               };
               filterPngRow {
                 kind = kind, cur = cur, prev = prev, hasPrev = r > 0,
                 out = out, outOff = r * encRowBytes, rowBytes = rawRowBytes,
                 bpp = bpp, trial = trial, best = best
               };
               Word8Array.copy {src = cur, dst = prev, di = 0};
               doRow (r + 1))
        in
          doRow 0;
          Word8Array.vector out
        end
    end

  fun pngUnapply ({kind = _, columns, colors, bitsPerComponent} : params, data) =
    let
      val () =
        if not (isPngBpc bitsPerComponent) then
          fail ("PREDICTOR-PARAM", "PNG predictor requires bitsPerComponent in {1,2,4,8,16,32}", 0)
        else ()
      val rBytesInf = rowBytesInf (columns, colors, bitsPerComponent)
      val encRowBytesInf = IntInf.+ (rBytesInf, IntInf.fromInt 1)
      val inLen = Word8Vector.length data
    in
      if inLen = 0 then Word8Vector.fromList []
      else
        let
          val inLenInf = IntInf.fromInt inLen
          val () =
            if IntInf.> (encRowBytesInf, inLenInf) orelse IntInf.mod (inLenInf, encRowBytesInf) <> IntInf.fromInt 0 then
              fail ("PREDICTOR-SIZE", "input length is not a multiple of filtered PNG row width", 0)
            else ()
          val rawRowBytes = IntInf.toInt rBytesInf
          val encRowBytes = IntInf.toInt encRowBytesInf
          val bpp = Int.max (1, IntInf.toInt (rowBytesInf (1, colors, bitsPerComponent)))
          val numRows = inLen div encRowBytes
          val out = Word8Array.array (numRows * rawRowBytes, 0w0)
          val cur = Word8Array.array (rawRowBytes, 0w0)
          val prev = Word8Array.array (rawRowBytes, 0w0)
          fun doRow r =
            if r >= numRows then ()
            else
              (unfilterPngRow {
                 src = data, srcOff = r * encRowBytes,
                 prev = prev, hasPrev = r > 0, dst = cur,
                 rowBytes = rawRowBytes, bpp = bpp
               };
               Word8ArraySlice.copy {
                 src = Word8ArraySlice.slice (cur, 0, SOME rawRowBytes),
                 dst = out, di = r * rawRowBytes
               };
               Word8Array.copy {src = cur, dst = prev, di = 0};
               doRow (r + 1))
        in
          doRow 0;
          Word8Array.vector out
        end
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
