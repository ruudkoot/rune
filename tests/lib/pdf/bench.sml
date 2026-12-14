(* libraries: test/unit unicode encoding digest compress pretty xml color geom2d icc exif image png jpeg tiff opentype *)
(* M13 performance benchmark suite for lib/tiff, lib/opentype, and lib/pdf.

   Default invocation (no --bench argument) runs a fast (< 2s) unit-test suite
   under Test.describe "pdf/bench" + Main so `make test-lib` stays fast.
   Passing `--bench` runs the full -O2 benchmark workloads (multi-page TIFF 6.0,
   129-font OpenType parsing & subsetting, and 100-page PDF 2.0 generation,
   parsing, and text extraction) and prints a Markdown-ready results table
   suitable for `bin/runevm --count`. *)
structure PdfBench =
struct
  val check = Expect.that

  (* ---- Formatting and timing helpers ---- *)

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun printMdHeader () : unit = (
    print "PDF / OpenType / TIFF M13 Benchmark Suite\n\n";
    print ("| " ^ padR (44, "Workload") ^ " | " ^ padR (16, "Scope") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (15, "Throughput") ^ " | "
           ^ "Output / Details |\n");
    print ("|" ^ CharVector.tabulate (46, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (18, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (16, fn _ => #"-") ^ ":"
           ^ "|------------------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (44, workload) ^ " | " ^ padR (16, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (15, throughput) ^ " | "
           ^ details ^ " |\n")

  (* ---- Fast synthetic image generators for TIFF workloads ---- *)

  fun makeRgb8 (w : int, h : int) : Image.t =
    let
      val arr = Word8Array.array (w * h * 3, 0w0)
      fun clamp255 x = if x < 0 then 0 else if x > 255 then 255 else x
      fun row (y, pos) =
        if y >= h then ()
        else
          let
            val gy = (y * 220) div h
            val band = ((y div 32) mod 2) * 18
            fun col (x, p) =
              if x >= w then p
              else
                let
                  val gx = (x * 220) div w
                  val wave = ((x * 7 + y * 5) mod 64) - 32
                  val r = clamp255 (18 + gx + (wave div 4))
                  val g = clamp255 (20 + (220 - gy) + band - (wave div 4))
                  val b = clamp255 (24 + ((gx + gy) div 2) + (wave div 3))
                in
                  Word8Array.update (arr, p, Word8.fromInt r);
                  Word8Array.update (arr, p + 1, Word8.fromInt g);
                  Word8Array.update (arr, p + 2, Word8.fromInt b);
                  col (x + 1, p + 3)
                end
          in
            row (y + 1, col (0, pos))
          end
      val () = row (0, 0)
    in
      Image.fromBytes {
        width = w,
        height = h,
        layout = Image.Rgb8,
        colorSpace = Image.SRgb,
        alpha = Image.Opaque,
        bytes = Word8Array.vector arr
      }
    end

  (* Synthetic scanned document page (white background with horizontal text-like
     black bars and thin rules) for realistic CCITT Group 4 facsimile ratios. *)
  fun makeBilevelDoc (w : int, h : int) : Image.t =
    let
      val arr = Word8Array.array (w * h, 0w255)
      fun row (y, pos) =
        if y >= h then ()
        else
          let
            val inBorder = y < 16 orelse y >= h - 16
            val lineBand = (y mod 24) >= 8 andalso (y mod 24) < 16
            val isRule = (y mod 128) = 4
            fun col (x, p) =
              if x >= w then p
              else
                let
                  val margin = x < 32 orelse x >= w - 32
                  val black =
                    if inBorder orelse margin then false
                    else if isRule then true
                    else if lineBand then
                      let
                        val wordCell = (x + (y div 24) * 17) mod 48
                        val glyphBit = ((x div 3) + (y mod 8)) mod 5
                      in
                        wordCell < 36 andalso glyphBit < 2
                      end
                    else false
                in
                  if black then Word8Array.update (arr, p, 0w0) else ();
                  col (x + 1, p + 1)
                end
          in
            row (y + 1, col (0, pos))
          end
      val () = row (0, 0)
    in
      Image.fromBytes {
        width = w,
        height = h,
        layout = Image.Gray8,
        colorSpace = Image.SGray,
        alpha = Image.Opaque,
        bytes = Word8Array.vector arr
      }
    end

  (* Fast smooth Float32x4 HDR gradient built by replicating a 256-entry
     IEEE-754 binary32 ramp so setup stays negligible at 512x512. *)
  fun makeFloat32x4 (w : int, h : int) : Image.t =
    let
      val rampImg = Image.tabulate {
        width = 256, height = 1,
        layout = Image.Float32x4,
        colorSpace = Image.LinearSRgb,
        alpha = Image.Opaque
      } (fn (i, _) =>
        let val t = Real.fromInt i / 255.0
        in (t * 2.5, (1.0 - t) * 1.75 + 0.125, t * t * 3.0, 1.0) end)
      val ramp = Image.toCompactBytes rampImg
      val arr = Word8Array.array (w * h * 16, 0w0)
      fun copy16 (srcOff, dstOff, k) =
        if k >= 16 then ()
        else (
          Word8Array.update (arr, dstOff + k, Word8Vector.sub (ramp, srcOff + k));
          copy16 (srcOff, dstOff, k + 1)
        )
      fun row (y, pos) =
        if y >= h then ()
        else
          let
            val yShift = (y * 255) div h
            fun col (x, p) =
              if x >= w then p
              else
                let
                  val idx = (((x * 255) div w) + yShift) mod 256
                in
                  copy16 (idx * 16, p, 0);
                  col (x + 1, p + 16)
                end
          in
            row (y + 1, col (0, pos))
          end
      val () = row (0, 0)
    in
      Image.fromBytes {
        width = w,
        height = h,
        layout = Image.Float32x4,
        colorSpace = Image.LinearSRgb,
        alpha = Image.Opaque,
        bytes = Word8Array.vector arr
      }
    end

  (* ---- Synthetic OpenType authoring helpers (fallback + fast unit tests) ---- *)

  fun makeAuthoredGlyphs (includeFullAscii : bool) : OpenTypeOutline.glyph_spec list =
    let
      fun rectContours (x0 : real, y0 : real, x1 : real, y1 : real) : Geom2d.segment list list =
        [[
          Geom2d.SegLine (Geom2d.pt (x0, y0), Geom2d.pt (x1, y0)),
          Geom2d.SegLine (Geom2d.pt (x1, y0), Geom2d.pt (x1, y1)),
          Geom2d.SegLine (Geom2d.pt (x1, y1), Geom2d.pt (x0, y1)),
          Geom2d.SegLine (Geom2d.pt (x0, y1), Geom2d.pt (x0, y0))
        ]]
      val extraCps = [0x00C4, 0x00E9, 0x03B1, 0x03C0, 0x2014]
      val asciiCps =
        if includeFullAscii then List.tabulate (95, fn i => 32 + i)
        else [32, 45, 46, 48, 49, 50, 51, 52, 53, 54, 55, 56, 57, 58,
              65, 66, 67, 68, 69, 70, 71, 72, 73, 76, 77, 78, 79, 80, 82, 83, 84, 85, 86,
              97, 98, 99, 100, 101, 102, 103, 104, 105, 107, 108, 109, 110, 111, 112,
              114, 115, 116, 117, 118, 119, 120, 121]
      val allCps = asciiCps @ extraCps
      fun mkGlyph (cp : int) : OpenTypeOutline.glyph_spec =
        if cp = 32 then
          {name = "space", codepoints = [32], advanceWidth = 280, lsb = 0, contours = []}
        else
          let
            val w = 420.0 + Real.fromInt ((cp * 37) mod 180)
            val h = 560.0 + Real.fromInt ((cp * 23) mod 160)
          in
            {
              name = "u" ^ Int.toString cp,
              codepoints = [cp],
              advanceWidth = Real.round (w + 100.0),
              lsb = 50,
              contours = rectContours (50.0, 0.0, 50.0 + w, h)
            }
          end
    in
      List.map mkGlyph allCps
    end

  fun makeSyntheticTrueType (name : string, fullAscii : bool) : OpenType.font =
    OpenTypeOutline.createTrueType {
      familyName = name,
      styleName = "Regular",
      postScriptName = name ^ "-Regular",
      unitsPerEm = 1000,
      ascender = 800,
      descender = ~200,
      lineGap = 100,
      glyphs = makeAuthoredGlyphs fullAscii
    }

  fun makeSyntheticCff (name : string, fullAscii : bool) : OpenType.font =
    OpenTypeOutline.createCff {
      familyName = name,
      styleName = "Regular",
      postScriptName = name ^ "-Regular",
      unitsPerEm = 1000,
      ascender = 800,
      descender = ~200,
      lineGap = 100,
      glyphs = makeAuthoredGlyphs fullAscii
    }

  (* ---- File I/O & recursive system font discovery (pure Basis) ---- *)

  fun readBytes (path : string) : Word8Vector.vector =
    let
      val ins = BinIO.openIn path
      fun loop acc =
        let val chunk = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length chunk = 0 then Word8Vector.concat (List.rev acc)
          else loop (chunk :: acc)
        end
      val res = loop [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in
      res
    end

  fun toLowerAscii (s : string) : string =
    String.map (fn c => if c >= #"A" andalso c <= #"Z"
                        then Char.chr (Char.ord c + 32)
                        else c) s

  fun isFontFilename (name : string) : bool =
    let val lo = toLowerAscii name
    in String.isSuffix ".ttf" lo orelse String.isSuffix ".otf" lo end

  fun mergeSortStrings (xs : string list) : string list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xr, y :: yr) =
            if x <= y then x :: merge (xr, y :: yr)
            else y :: merge (x :: xr, yr)
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: r, a, b) = split (r, x :: a, y :: b)
      fun sort [] = []
        | sort [x] = [x]
        | sort zs =
            let val (a, b) = split (zs, [], [])
            in merge (sort a, sort b) end
    in
      sort xs
    end

  fun discoverSystemFonts (root : string) : string list =
    let
      val exists =
        (OS.FileSys.isDir root) handle OS.SysErr _ => false
      fun walk (dir : string, depth : int, acc : string list) : string list =
        if depth > 16 then acc
        else
          let
            val dsOpt = (SOME (OS.FileSys.openDir dir)) handle OS.SysErr _ => NONE
          in
            case dsOpt of
              NONE => acc
            | SOME ds =>
                let
                  fun lp cur =
                    case ((OS.FileSys.readDir ds) handle OS.SysErr _ => NONE) of
                      NONE => cur
                    | SOME entry =>
                        if entry = "." orelse entry = ".." then lp cur
                        else
                          let
                            val full = dir ^ "/" ^ entry
                            val isD = (OS.FileSys.isDir full) handle OS.SysErr _ => false
                          in
                            if isD then lp (walk (full, depth + 1, cur))
                            else if isFontFilename entry then
                              let val ok = (OS.FileSys.access (full, [OS.FileSys.A_READ]))
                                           handle OS.SysErr _ => false
                              in lp (if ok then full :: cur else cur) end
                            else lp cur
                          end
                  val out = lp acc handle ex => (OS.FileSys.closeDir ds; raise ex)
                  val () = OS.FileSys.closeDir ds
                in
                  out
                end
          end
    in
      if not exists then []
      else mergeSortStrings (walk (root, 0, []))
    end

  (* ---- Shared PDF 2.0 multi-page generator ---- *)

  val unicodeAccentWord = "Caf" ^ Utf8.implode [0x00E9]
  val unicodeDash = Utf8.implode [0x2014]
  val unicodeAlpha = Utf8.implode [0x03B1]

  fun buildPdf20Doc (otFont : OpenType.font, numPages : int) : Pdf.document =
    let
      val fh = PdfFont.fromOpenType otFont
      val (d0, fName) = Pdf.addFont (Pdf.empty (), "F1", fh)
      val waveSegs = [
        Geom2d.SegCubic (
          Geom2d.pt (72.0, 120.0),
          Geom2d.pt (180.0, 175.0),
          Geom2d.pt (410.0, 65.0),
          Geom2d.pt (523.0, 120.0))
      ]
      val waveOps = PdfContent.fromGeom2dSegments waveSegs

      fun addPages (i : int, doc : Pdf.document) : Pdf.document =
        if i >= numPages then doc
        else
          let
            val (doc1, pIdx) = Pdf.addBlankPage (doc, PdfPage.a4)
            val pageNum = i + 1
            val headerTxt =
              "Rune PDF 2.0 Report " ^ unicodeDash ^ " Page " ^ Int.toString pageNum
              ^ " of " ^ Int.toString numPages
            val line1 =
              "Section " ^ Int.toString pageNum ^ ": " ^ unicodeAccentWord
              ^ " & " ^ unicodeAlpha ^ "-channel vector geometry."
            val line2 =
              "Embedded OpenType /Identity-H subset with /ToUnicode CMap and /ObjStm."
            val line3 =
              "Deterministic ISO 32000-2:2020 cross-reference stream benchmark record #"
              ^ Int.toString (pageNum * 17) ^ "."
            val barW = 40.0 + Real.fromInt ((pageNum * 37) mod 360)
            val ops =
              [
                PdfContent.Save,
                PdfContent.SetFillRgb (0.14, 0.24, 0.42),
                PdfContent.Rect (56.0, 760.0, 483.0, 34.0),
                PdfContent.Fill,
                PdfContent.SetStrokeRgb (0.72, 0.76, 0.84),
                PdfContent.SetLineWidth 1.0,
                PdfContent.Rect (56.0, 72.0, 483.0, 672.0),
                PdfContent.Stroke,
                PdfContent.SetFillRgb (0.20, 0.52, 0.72),
                PdfContent.Rect (72.0, 560.0, barW, 18.0),
                PdfContent.Fill,
                PdfContent.SetStrokeRgb (0.85, 0.35, 0.18),
                PdfContent.SetLineWidth 1.5
              ]
              @ waveOps
              @ [
                PdfContent.Stroke,
                PdfContent.Restore,
                PdfContent.BeginText,
                PdfContent.SetFillRgb (1.0, 1.0, 1.0),
                PdfContent.SetFont (fName, 13.0),
                PdfContent.MoveText (68.0, 772.0),
                PdfContent.ShowText (PdfFont.encodeUtf8 (fh, headerTxt)),
                PdfContent.SetFillRgb (0.10, 0.10, 0.12),
                PdfContent.SetFont (fName, 10.5),
                PdfContent.MoveText (4.0, ~60.0),
                PdfContent.ShowText (PdfFont.encodeUtf8 (fh, line1)),
                PdfContent.MoveText (0.0, ~18.0),
                PdfContent.ShowText (PdfFont.encodeUtf8 (fh, line2)),
                PdfContent.MoveText (0.0, ~18.0),
                PdfContent.ShowText (PdfFont.encodeUtf8 (fh, line3)),
                PdfContent.EndText
              ]
            val doc2 = Pdf.updatePage (doc1, pIdx, PdfPage.withContents ops)
          in
            addPages (i + 1, doc2)
          end
    in
      addPages (0, d0)
    end

  val pdf20ObjStmWriteOpts : Pdf.write_options = {
    version = Pdf.Pdf2_0,
    xref = Pdf.XrefStream {useObjectStreams = true},
    compressStreams = true,
    deterministicId = true
  }

  (* ---- Fast unit tests for `make test-lib` (< 2s) ---- *)

  fun testTiffFast () : unit =
    let
      val imgRgb = makeRgb8 (64, 64)
      val imgBi = makeBilevelDoc (64, 64)
      val imgF32 = makeFloat32x4 (32, 32)
      val optsRgb : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Lzw, predictor = Tiff.PredHorizontal,
        storage = Tiff.Strips 32, jpegQuality = 85,
        dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
      }
      val optsBi : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.CcittGroup4, predictor = Tiff.PredNone,
        storage = Tiff.Strips 64, jpegQuality = 85,
        dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
      }
      val optsF32 : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Deflate, predictor = Tiff.PredFloatingPoint,
        storage = Tiff.Strips 16, jpegQuality = 85,
        dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
      }
      val encoded = Tiff.encodeDocument [(optsRgb, imgRgb), (optsBi, imgBi), (optsF32, imgF32)]
      val doc = Tiff.decodeDocument encoded
      val ps = #pages doc
    in
      check ("3-page TIFF encode/decode page count = 3", Vector.length ps = 3);
      check ("page 0 Rgb8 LZW+Pred2 lossless",
             Image.toCompactBytes (#image (Vector.sub (ps, 0))) = Image.toCompactBytes imgRgb);
      check ("page 1 bilevel CCITT G4 lossless",
             Image.toCompactBytes (#image (Vector.sub (ps, 1))) = Image.toCompactBytes imgBi);
      check ("page 2 Float32x4 Deflate+Pred3 lossless",
             Image.toCompactBytes (#image (Vector.sub (ps, 2))) = Image.toCompactBytes imgF32)
    end

  fun testOpenTypeFast () : unit =
    let
      val ttBytes = OpenType.toBytes (makeSyntheticTrueType ("BenchFastTT", false))
      val cffBytes = OpenType.toBytes (makeSyntheticCff ("BenchFastCFF", false))
      val tt = OpenType.parse ttBytes
      val cff = OpenType.parse cffBytes
      val cps = [32, 65, 66, 67, 0x00E9, 0x03B1]
      val ttSub = OpenTypeSubset.subsetByCodepoints OpenTypeSubset.defaultOptions (tt, cps)
      val cffSub = OpenTypeSubset.subsetByCodepoints OpenTypeSubset.defaultOptions (cff, cps)
    in
      check ("TrueType parse + checksums valid", OpenType.verifyChecksums ttBytes);
      check ("CFF parse + checksums valid", OpenType.verifyChecksums cffBytes);
      check ("TrueType subset shrinks glyphCount and passes checksums",
             OpenType.glyphCount (#font ttSub) < OpenType.glyphCount tt
             andalso OpenType.verifyChecksums (#bytes ttSub)
             andalso Option.isSome (OpenType.glyphId (#font ttSub, 0x03B1)));
      check ("CFF subset shrinks glyphCount and passes checksums",
             OpenType.glyphCount (#font cffSub) < OpenType.glyphCount cff
             andalso OpenType.verifyChecksums (#bytes cffSub)
             andalso Option.isSome (OpenType.glyphId (#font cffSub, 0x00E9)))
    end

  fun testPdf5PageFast () : unit =
    let
      val ot = makeSyntheticTrueType ("BenchPdfFast", true)
      val doc = buildPdf20Doc (ot, 5)
      val bytes = Pdf.writeWith pdf20ObjStmWriteOpts doc
      val parsed = Pdf.parse bytes
      val t0 = Pdf.extractPageText (parsed, 0)
      val t4 = Pdf.extractPageText (parsed, 4)
    in
      check ("5-page PDF 2.0 header %PDF-2.0",
             String.isPrefix "%PDF-2.0" (Byte.bytesToString (Word8VectorSlice.vector
               (Word8VectorSlice.slice (bytes, 0, SOME 8)))));
      check ("5-page PDF 2.0 parsed pageCount = 5", Pdf.pageCount parsed = 5);
      check ("page 0 extracted Unicode text matches",
             String.isSubstring ("Page 1 of 5") t0
             andalso String.isSubstring unicodeAccentWord t0
             andalso String.isSubstring unicodeAlpha t0);
      check ("page 4 extracted Unicode text matches",
             String.isSubstring ("Page 5 of 5") t4
             andalso String.isSubstring unicodeDash t4)
    end

  val tests =
    Test.describe "pdf/bench"
      [Test.it "tiff-encode-decode" testTiffFast,
       Test.it "opentype-parse-and-subset" testOpenTypeFast,
       Test.it "pdf20-5page-roundtrip" testPdf5PageFast]

  (* ---- Full -O2 benchmark workloads (--bench) ---- *)

  fun benchTiff () : unit =
    let
      val imgRgb = makeRgb8 (1024, 1024)
      val imgBi = makeBilevelDoc (1024, 1024)
      val imgF32 = makeFloat32x4 (512, 512)

      val optsRgb : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Lzw, predictor = Tiff.PredHorizontal,
        storage = Tiff.Strips 64, jpegQuality = 85,
        dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
      }
      val optsBi : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.CcittGroup4, predictor = Tiff.PredNone,
        storage = Tiff.Strips 1024, jpegQuality = 85,
        dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
      }
      val optsF32 : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian, bigTiff = false,
        compression = Tiff.Deflate, predictor = Tiff.PredFloatingPoint,
        storage = Tiff.Strips 64, jpegQuality = 85,
        dpi = NONE, orientation = NONE, exif = NONE, icc = NONE, extraTags = []
      }

      val (rgbBytes, rgbEncMs) = timeMs (fn () => Tiff.encodeWith optsRgb imgRgb)
      val (rgbDec, rgbDecMs) = timeMs (fn () => Tiff.decode rgbBytes)
      val () = if Image.toCompactBytes rgbDec = Image.toCompactBytes imgRgb then ()
               else raise Fail "TIFF Rgb8 LZW+Pred2 decode mismatch"

      val (biBytes, biEncMs) = timeMs (fn () => Tiff.encodeWith optsBi imgBi)
      val (biDec, biDecMs) = timeMs (fn () => Tiff.decode biBytes)
      val () = if Image.toCompactBytes biDec = Image.toCompactBytes imgBi then ()
               else raise Fail "TIFF Bilevel CCITT G4 decode mismatch"

      val (f32Bytes, f32EncMs) = timeMs (fn () => Tiff.encodeWith optsF32 imgF32)
      val (f32Dec, f32DecMs) = timeMs (fn () => Tiff.decode f32Bytes)
      val () = if Image.toCompactBytes f32Dec = Image.toCompactBytes imgF32 then ()
               else raise Fail "TIFF Float32x4 Deflate+Pred3 decode mismatch"

      val (mpBytes, mpEncMs) = timeMs (fn () =>
        Tiff.encodeDocument [(optsRgb, imgRgb), (optsBi, imgBi), (optsF32, imgF32)])
      val (mpDoc, mpDecMs) = timeMs (fn () => Tiff.decodeDocument mpBytes)
      val () = if Vector.length (#pages mpDoc) = 3 then ()
               else raise Fail "TIFF 3-page decodeDocument page count mismatch"

      val mp1024 = 1.048576
      val mp512 = 0.262144
      val mpTotal = mp1024 + mp1024 + mp512
    in
      printMdRow ("TIFF encode Rgb8 LZW+Pred2", "1024x1024", rgbEncMs,
                  fmt 2 (ratePerSec (mp1024, rgbEncMs)) ^ " MP/s",
                  Int.toString (Word8Vector.length rgbBytes) ^ " B");
      printMdRow ("TIFF decode Rgb8 LZW+Pred2", "1024x1024", rgbDecMs,
                  fmt 2 (ratePerSec (mp1024, rgbDecMs)) ^ " MP/s",
                  "lossless");
      printMdRow ("TIFF encode Bilevel CCITT Group 4", "1024x1024", biEncMs,
                  fmt 2 (ratePerSec (mp1024, biEncMs)) ^ " MP/s",
                  Int.toString (Word8Vector.length biBytes) ^ " B");
      printMdRow ("TIFF decode Bilevel CCITT Group 4", "1024x1024", biDecMs,
                  fmt 2 (ratePerSec (mp1024, biDecMs)) ^ " MP/s",
                  "lossless");
      printMdRow ("TIFF encode Float32x4 Deflate+Pred3", "512x512", f32EncMs,
                  fmt 2 (ratePerSec (mp512, f32EncMs)) ^ " MP/s",
                  Int.toString (Word8Vector.length f32Bytes) ^ " B");
      printMdRow ("TIFF decode Float32x4 Deflate+Pred3", "512x512", f32DecMs,
                  fmt 2 (ratePerSec (mp512, f32DecMs)) ^ " MP/s",
                  "lossless");
      printMdRow ("TIFF encodeDocument (3 pages)", "3p mixed", mpEncMs,
                  fmt 2 (ratePerSec (mpTotal, mpEncMs)) ^ " MP/s",
                  Int.toString (Word8Vector.length mpBytes) ^ " B");
      printMdRow ("TIFF decodeDocument (3 pages)", "3p mixed", mpDecMs,
                  fmt 2 (ratePerSec (mpTotal, mpDecMs)) ^ " MP/s",
                  "3 pages verified")
    end

  fun benchOpenType () : OpenType.font =
    let
      val paths = discoverSystemFonts "/usr/share/fonts"
      val sampleCps = [32, 48, 65, 66, 72, 79, 84, 97, 101, 111, 0x00C4, 0x00E9, 0x03B1]
      val subsetCps =
        List.tabulate (95, fn i => 32 + i)
        @ [0x00A9, 0x00B0, 0x00C4, 0x00D6, 0x00DC, 0x00E4, 0x00E9, 0x00F6, 0x00FC,
           0x03B1, 0x03B2, 0x03C0, 0x2013, 0x2014, 0x201C, 0x201D, 0x2022, 0x20AC]

      fun inspectOne (bytes : Word8Vector.vector) : int * int * bool =
        let
          val f = OpenType.parse bytes
          val m = OpenType.metrics f
          val gc = #numGlyphs m
          val cmapCnt = List.length (OpenType.cmapEntries f)
          val () = List.app (fn cp =>
            case OpenType.glyphId (f, cp) of
              SOME gid => ignore (OpenType.horizontalMetric (f, gid))
            | NONE => ()) sampleCps
          val isCff =
            case OpenType.flavor f of
              OpenType.TrueType => false
            | OpenType.Cff => true
            | OpenType.Cff2 => true
        in
          (gc, cmapCnt, isCff)
        end

      val (fontCount, totalBytes, totalGlyphs, totalCmaps, ttCount, cffCount, totalMs,
           ttfTargetOpt, otfTargetOpt, sourceDesc) =
        if not (List.null paths) then
          let
            val nRef = ref 0
            val bytesRef = ref 0
            val glyphsRef = ref 0
            val cmapsRef = ref 0
            val ttRef = ref 0
            val cffRef = ref 0
            val msRef = ref 0.0
            val dejavuRef : (string * Word8Vector.vector) option ref = ref NONE
            val firstTtfRef : (string * Word8Vector.vector) option ref = ref NONE
            val nimbusRef : (string * Word8Vector.vector) option ref = ref NONE
            val firstOtfRef : (string * Word8Vector.vector) option ref = ref NONE

            fun step (p : string) : unit =
              let
                val raw = readBytes p
                val ((gc, cc, isCff), dt) = timeMs (fn () => inspectOne raw)
                val lo = toLowerAscii p
              in
                nRef := !nRef + 1;
                bytesRef := !bytesRef + Word8Vector.length raw;
                glyphsRef := !glyphsRef + gc;
                cmapsRef := !cmapsRef + cc;
                if isCff then cffRef := !cffRef + 1 else ttRef := !ttRef + 1;
                msRef := !msRef + dt;
                if String.isSuffix "/dejavusans.ttf" lo then
                  dejavuRef := SOME ("DejaVuSans.ttf", raw)
                else ();
                if not (Option.isSome (!firstTtfRef)) andalso String.isSuffix ".ttf" lo then
                  firstTtfRef := SOME (OS.Path.file p, raw)
                else ();
                if String.isSuffix "/nimbussans-regular.otf" lo then
                  nimbusRef := SOME ("NimbusSans-Regular.otf", raw)
                else ();
                if not (Option.isSome (!firstOtfRef)) andalso String.isSuffix ".otf" lo then
                  firstOtfRef := SOME (OS.Path.file p, raw)
                else ()
              end

            val () = List.app step paths
            val ttfPick = case !dejavuRef of SOME x => SOME x | NONE => !firstTtfRef
            val otfPick = case !nimbusRef of SOME x => SOME x | NONE => !firstOtfRef
          in
            (!nRef, !bytesRef, !glyphsRef, !cmapsRef, !ttRef, !cffRef, !msRef,
             ttfPick, otfPick, "system")
          end
        else
          let
            val synthTt = OpenType.toBytes (makeSyntheticTrueType ("FallbackTT", true))
            val synthCff = OpenType.toBytes (makeSyntheticCff ("FallbackCFF", true))
            val corpus =
              List.tabulate (10, fn _ => synthTt) @ List.tabulate (10, fn _ => synthCff)
            val bytesRef = ref 0
            val glyphsRef = ref 0
            val cmapsRef = ref 0
            val ttRef = ref 0
            val cffRef = ref 0
            val msRef = ref 0.0
            val () = List.app (fn raw =>
              let val ((gc, cc, isCff), dt) = timeMs (fn () => inspectOne raw)
              in
                bytesRef := !bytesRef + Word8Vector.length raw;
                glyphsRef := !glyphsRef + gc;
                cmapsRef := !cmapsRef + cc;
                if isCff then cffRef := !cffRef + 1 else ttRef := !ttRef + 1;
                msRef := !msRef + dt
              end) corpus
          in
            (List.length corpus, !bytesRef, !glyphsRef, !cmapsRef, !ttRef, !cffRef, !msRef,
             SOME ("FallbackTT.ttf", synthTt), SOME ("FallbackCFF.otf", synthCff), "authored")
          end

      val totalMiB = Real.fromInt totalBytes / 1048576.0
      val () = printMdRow (
        "OpenType parse+metrics+cmap (" ^ sourceDesc ^ ")",
        Int.toString fontCount ^ " fonts",
        totalMs,
        fmt 1 (ratePerSec (Real.fromInt fontCount, totalMs)) ^ " f/s",
        fmt 1 totalMiB ^ " MiB, " ^ Int.toString ttCount ^ " TT/"
        ^ Int.toString cffCount ^ " CFF, " ^ Int.toString totalGlyphs ^ " glyphs, "
        ^ Int.toString totalCmaps ^ " cmap"
      )

      val (ttfName, ttfBytes) =
        case ttfTargetOpt of
          SOME x => x
        | NONE => ("FallbackTT.ttf", OpenType.toBytes (makeSyntheticTrueType ("FallbackTT", true)))
      val ttfFont = OpenType.parse ttfBytes
      val (ttfSub, ttfSubMs) = timeMs (fn () =>
        OpenTypeSubset.subsetByCodepoints OpenTypeSubset.defaultOptions (ttfFont, subsetCps))
      val () = if OpenType.verifyChecksums (#bytes ttfSub) then ()
               else raise Fail ("OpenTypeSubset checksum failed for " ^ ttfName)
      val ttfOrigLen = Word8Vector.length ttfBytes
      val ttfSubLen = Word8Vector.length (#bytes ttfSub)
      val () = printMdRow (
        "OpenTypeSubset TrueType (" ^ ttfName ^ ")",
        Int.toString (OpenType.glyphCount ttfFont) ^ "->"
        ^ Int.toString (OpenType.glyphCount (#font ttfSub)) ^ " g",
        ttfSubMs,
        fmt 1 (ratePerSec (Real.fromInt ttfOrigLen / 1024.0, ttfSubMs)) ^ " KiB/s",
        Int.toString ttfOrigLen ^ " -> " ^ Int.toString ttfSubLen ^ " B"
      )

      val (otfName, otfBytes) =
        case otfTargetOpt of
          SOME x => x
        | NONE => ("FallbackCFF.otf", OpenType.toBytes (makeSyntheticCff ("FallbackCFF", true)))
      val otfFont = OpenType.parse otfBytes
      val (otfSub, otfSubMs) = timeMs (fn () =>
        OpenTypeSubset.subsetByCodepoints OpenTypeSubset.defaultOptions (otfFont, subsetCps))
      val () = if OpenType.verifyChecksums (#bytes otfSub) then ()
               else raise Fail ("OpenTypeSubset checksum failed for " ^ otfName)
      val otfOrigLen = Word8Vector.length otfBytes
      val otfSubLen = Word8Vector.length (#bytes otfSub)
      val () = printMdRow (
        "OpenTypeSubset CFF (" ^ otfName ^ ")",
        Int.toString (OpenType.glyphCount otfFont) ^ "->"
        ^ Int.toString (OpenType.glyphCount (#font otfSub)) ^ " g",
        otfSubMs,
        fmt 1 (ratePerSec (Real.fromInt otfOrigLen / 1024.0, otfSubMs)) ^ " KiB/s",
        Int.toString otfOrigLen ^ " -> " ^ Int.toString otfSubLen ^ " B"
      )
    in
      ttfFont
    end

  fun benchPdf (otFont : OpenType.font) : unit =
    let
      val nPages = 100
      val (pdfBytes, genMs) = timeMs (fn () =>
        Pdf.writeWith pdf20ObjStmWriteOpts (buildPdf20Doc (otFont, nPages)))
      val pdfLen = Word8Vector.length pdfBytes
      val (parsed, parseMs) = timeMs (fn () => Pdf.parse pdfBytes)
      val () = if Pdf.pageCount parsed = nPages then ()
               else raise Fail "100-page PDF parse pageCount mismatch"

      val ((totalChars, p0Txt, p49Txt, p99Txt), extMs) = timeMs (fn () =>
        let
          fun lp (i, accChars, s0, s49, s99) =
            if i >= nPages then (accChars, s0, s49, s99)
            else
              let
                val txt = Pdf.extractPageText (parsed, i)
                val c = String.size txt
                val () = if c > 0 then ()
                         else raise Fail ("empty extracted text on page " ^ Int.toString i)
              in
                lp (i + 1, accChars + c,
                    if i = 0 then txt else s0,
                    if i = 49 then txt else s49,
                    if i = 99 then txt else s99)
              end
        in
          lp (0, 0, "", "", "")
        end)
      val () =
        if String.isSubstring "Page 1 of 100" p0Txt
           andalso String.isSubstring unicodeAccentWord p0Txt
           andalso String.isSubstring "Page 50 of 100" p49Txt
           andalso String.isSubstring "Page 100 of 100" p99Txt
           andalso String.isSubstring unicodeAlpha p99Txt
        then ()
        else raise Fail "100-page PDF extracted text verification failed"
    in
      printMdRow ("PDF 2.0 generate+write (/XRef+/ObjStm)", "100 pages", genMs,
                  fmt 1 (ratePerSec (Real.fromInt nPages, genMs)) ^ " pg/s",
                  Int.toString pdfLen ^ " B (subset font + vectors)");
      printMdRow ("PDF 2.0 Pdf.parse", "100 pages", parseMs,
                  fmt 1 (ratePerSec (Real.fromInt nPages, parseMs)) ^ " pg/s",
                  Int.toString (Pdf.pageCount parsed) ^ " pages");
      printMdRow ("PDF 2.0 Pdf.extractPageText", "100 pages", extMs,
                  fmt 1 (ratePerSec (Real.fromInt nPages, extMs)) ^ " pg/s",
                  Int.toString totalChars ^ " UTF-8 bytes extracted")
    end

  fun runBench (args : string list) : unit =
    let
      fun has s = List.exists (fn a => a = s) args
      val wantCat = has "tiff" orelse has "opentype" orelse has "pdf"
      fun doCat c = not wantCat orelse has c
      val () = printMdHeader ()
      val () = if doCat "tiff" then benchTiff () else ()
      val pdfFont =
        if doCat "opentype" then benchOpenType ()
        else makeSyntheticTrueType ("BenchPdf", true)
      val () = if doCat "pdf" then benchPdf pdfFont else ()
    in
      ()
    end
end

structure PdfBenchMain =
  Main (struct val name = "pdf/bench" val tests = PdfBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then PdfBench.runBench args
    else PdfBenchMain.main ()
  end
