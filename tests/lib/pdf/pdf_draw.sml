(* libraries: test/unit unicode color geom2d image font draw pdf/draw *)
(* Unit and live differential tests for PdfDraw (M11):
   - Draw.scene -> PDF 2.0 and PDF 1.7 export via PdfDraw.fromDraw / fromDrawBytes
   - Vector paths, cubic Beziers, NonZero vs EvenOdd stars, dashed/capped/joined
     strokes, gradient strokes, LinearGradient (sRGB, Oklab, translucent alpha),
     RadialGradient with focal point, ImagePattern tiling, Clip, Mask (Alpha &
     Luminance), isolated Opacity, W3C Blend modes, embedded RGBA Raster images
   - Text (GlyphRun, Paragraph mixed prose+math, LaTeX Math) in both subsetted
     embedded OpenType Type0/CIDFont + /ToUnicode mode and embedOutlineFallback
     vector outline mode
   - PdfValidate (0 errors, 0 warnings on ProfilePdf2_0), XMP title/author,
     deterministic serialization, invalid dimension guards
   - Live differential verification against MuPDF (mutool info, mutool clean,
     mutool draw -r 72 -F ppm pixel MAE vs DrawRaster), Ghostscript 10.02, and
     Poppler (pdftotext Unicode text extraction) *)
structure PdfDrawTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure P = DrawPath

  val opts72 : DrawRaster.options = {
    dpi = 72.0,
    tolerancePx = 0.05,
    hintText = FontRaster.HintNone,
    lcdText = false,
    clipRectPx = NONE,
    limits = DrawRaster.defaultLimits
  }

  val tmpSeq = ref 0

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun mkTempDir (tag : string) : string =
    let
      val pid = SysWord.toString (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
      fun tryNext () =
        let
          val () = tmpSeq := !tmpSeq + 1
          val path = "/tmp/" ^ tag ^ "-" ^ pid ^ "-" ^ Int.toString (!tmpSeq)
        in
          (OS.FileSys.mkDir path; path)
          handle OS.SysErr _ => tryNext ()
        end
    in tryNext () end

  fun rmTree (dir : string) : unit =
    ignore (OS.Process.system ("rm -rf " ^ dir))

  fun writeBytes (path : string, v : Word8Vector.vector) : unit =
    let
      val outs = BinIO.openOut path
      val () = (BinIO.output (outs, v); BinIO.closeOut outs)
               handle ex => (BinIO.closeOut outs; raise ex)
    in () end

  fun readBytes (path : string) : Word8Vector.vector =
    let
      val ins = BinIO.openIn path
      fun loop acc =
        let val v = BinIO.inputN (ins, 65536)
        in
          if Word8Vector.length v = 0 then Word8Vector.concat (List.rev acc)
          else loop (v :: acc)
        end
      val res = loop [] handle ex => (BinIO.closeIn ins; raise ex)
      val () = BinIO.closeIn ins
    in res end

  fun readText (path : string) : string =
    let
      val ins = TextIO.openIn path
      val s = TextIO.inputAll ins handle ex => (TextIO.closeIn ins; raise ex)
      val () = TextIO.closeIn ins
    in s end

  fun runCmdCapture (cmd : string, outFile : string) : bool * string =
    let
      val ok = OS.Process.isSuccess (OS.Process.system (cmd ^ " > " ^ outFile ^ " 2>&1"))
      val out = (readText outFile) handle IO.Io _ => ""
    in
      (ok, out)
    end

  fun starContours (cx : real, cy : real, r : real) : G.segment list list =
    let
      val pts = Vector.tabulate (5, fn i =>
        let val ang = ~Math.pi * 0.5 + Real.fromInt ((i * 2) mod 5) * (2.0 * Math.pi / 5.0)
        in G.pt (cx + r * Math.cos ang, cy + r * Math.sin ang) end)
    in
      P.polygon pts
    end

  (* Parse binary P6 PPM emitted by mutool draw -F ppm into (width, height, rgbBytes, offset) *)
  fun parsePpmP6 (bytes : Word8Vector.vector) : (int * int * Word8Vector.vector * int) option =
    let
      val n = Word8Vector.length bytes
      fun byteAt i = Word8.toInt (Word8Vector.sub (bytes, i))
      fun isSp b = b = 32 orelse b = 9 orelse b = 10 orelse b = 13
      fun skipWsAndComments i =
        if i >= n then i
        else if isSp (byteAt i) then skipWsAndComments (i + 1)
        else if byteAt i = 35 (* '#' *) then
          let fun skipLine j = if j >= n orelse byteAt j = 10 then j + 1 else skipLine (j + 1)
          in skipWsAndComments (skipLine (i + 1)) end
        else i
      fun readTok i =
        let
          val s = skipWsAndComments i
          fun endTok j = if j >= n orelse isSp (byteAt j) orelse byteAt j = 35 then j else endTok (j + 1)
          val e = endTok s
        in
          (Byte.unpackStringVec (Word8VectorSlice.slice (bytes, s, SOME (e - s))), e)
        end
      val (magic, p1) = readTok 0
      val (ws, p2) = readTok p1
      val (hs, p3) = readTok p2
      val (ms, p4) = readTok p3
      val dataOff = if p4 < n andalso isSp (byteAt p4) then p4 + 1 else p4
    in
      if magic <> "P6" then NONE
      else
        case (Int.fromString ws, Int.fromString hs, Int.fromString ms) of
          (SOME w, SOME h, SOME 255) =>
            if w > 0 andalso h > 0 andalso dataOff + w * h * 3 <= n then
              SOME (w, h, bytes, dataOff)
            else NONE
        | _ => NONE
    end

  fun maeImageVsPpm (img : Image.t, ppmBytes : Word8Vector.vector) : real option =
    case parsePpmP6 ppmBytes of
      NONE => NONE
    | SOME (pw, ph, buf, off) =>
        if pw <> Image.width img orelse ph <> Image.height img then NONE
        else
          let
            fun loopY (y, acc) =
              if y >= ph then acc
              else
                let
                  fun loopX (x, a) =
                    if x >= pw then a
                    else
                      let
                        val (r1, g1, b1, _) = Image.getRgba8 (img, x, y)
                        val k = off + (y * pw + x) * 3
                        val r2 = Word8.toInt (Word8Vector.sub (buf, k))
                        val g2 = Word8.toInt (Word8Vector.sub (buf, k + 1))
                        val b2 = Word8.toInt (Word8Vector.sub (buf, k + 2))
                        val d = Real.fromInt (Int.abs (Word8.toInt r1 - r2)
                                              + Int.abs (Word8.toInt g1 - g2)
                                              + Int.abs (Word8.toInt b1 - b2))
                      in
                        loopX (x + 1, a + d)
                      end
                in
                  loopY (y + 1, loopX (0, acc))
                end
          in
            SOME (loopY (0, 0.0) / Real.fromInt (pw * ph * 3))
          end

  fun makeRichScene (book : FontBook.t) : Draw.scene =
    let
      val rgbaImg = Image.fromBytes {
        width = 8, height = 8, layout = Image.Rgba8,
        colorSpace = Image.SRgb, alpha = Image.Unassociated,
        bytes = Word8Vector.tabulate (8 * 8 * 4, fn i =>
          let val p = i div 4; val x = p mod 8; val y = p div 8; val ch = i mod 4
              val odd = ((x div 2) + (y div 2)) mod 2 = 0
          in
            case ch of
              0 => if odd then 0w230 else 0w30
            | 1 => if odd then 0w70 else 0w180
            | 2 => if odd then 0w40 else 0w230
            | _ => if x < 4 then 0w255 else 0w160
          end)
      }
      val glyphs = FontShape.shapeRun (book, FontBook.defaultQuery, FontShape.defaultOptions 12.0, "Rune PDF")
      val para = FontLayout.layoutMixedMath {
        book = book, typeface = FontBook.latinModernPair, sizePt = 10.0,
        maxWidthPt = NONE, lineHeightFactor = 1.2, baseDir = FontBidi.DirLtr,
        wrap = FontLayout.NoWrap, align = FontLayout.AlignLeft, tabularNums = true
      } "Value $x^2 + 1$"
      val mathBox = FontMath.typeset (book, {
        typeface = FontBook.latinModernPair, sizePt = 12.0, style = FontMath.DisplayStyle
      }) "\\frac{a+b}{2}"
      val bez = P.build (
        P.closePath (
          P.cubicTo (G.pt (12.0, 58.0), G.pt (12.0, 14.0), G.pt (42.0, 14.0)) (
            P.cubicTo (G.pt (72.0, 14.0), G.pt (72.0, 58.0), G.pt (42.0, 58.0)) (
              P.moveTo (G.pt (42.0, 58.0)) P.empty))))
    in
      {
        widthPt = 200.0,
        heightPt = 160.0,
        background = SOME Color.white,
        root = Draw.Group [
          (* Oklab linear gradient background card *)
          Draw.Fill {
            contours = P.roundedRect ({minX = 6.0, minY = 6.0, maxX = 194.0, maxY = 154.0}, 8.0, 8.0),
            rule = Draw.NonZero,
            paint = Draw.LinearGradient {
              p0 = G.pt (6.0, 6.0), p1 = G.pt (194.0, 154.0),
              space = ColorPalette.InterpOklab,
              stops = [{offset = 0.0, color = Color.fromRgb8 (242, 246, 255)},
                       {offset = 1.0, color = Color.fromRgb8 (225, 238, 250)}]
            }
          },
          (* Translucent cubic Bezier fill + dashed stroke *)
          Draw.FillAndStroke {
            contours = bez,
            rule = Draw.NonZero,
            fill = Draw.LinearGradient {
              p0 = G.pt (12.0, 14.0), p1 = G.pt (72.0, 58.0),
              space = ColorPalette.InterpSrgb,
              stops = [{offset = 0.0, color = Color.fromRgba8 (30, 90, 210, 0.9)},
                       {offset = 0.5, color = Color.fromRgba8 (20, 170, 120, 0.6)},
                       {offset = 1.0, color = Color.fromRgba8 (230, 150, 20, 0.9)}]
            },
            style = {widthPt = 2.0, cap = P.CapRound, join = P.JoinRound, dash = [6.0, 3.0], dashOffset = 0.0},
            stroke = Draw.Solid (Color.fromRgb8 (20, 30, 60))
          },
          (* EvenOdd 5-point star with radial gradient *)
          Draw.Fill {
            contours = starContours (112.0, 36.0, 24.0),
            rule = Draw.EvenOdd,
            paint = Draw.RadialGradient {
              center = G.pt (112.0, 36.0), focal = G.pt (106.0, 32.0), radius = 24.0,
              space = ColorPalette.InterpSrgb,
              stops = [{offset = 0.0, color = Color.fromRgb8 (255, 240, 100)},
                       {offset = 1.0, color = Color.fromRgb8 (190, 30, 40)}]
            }
          },
          (* Clipped + isolated Opacity + Multiply blend *)
          Draw.Clip {
            contours = P.rect {minX = 148.0, minY = 14.0, maxX = 186.0, maxY = 58.0},
            rule = Draw.NonZero,
            child = Draw.Group [
              Draw.Opacity (0.55, Draw.Group [
                Draw.Fill {contours = P.circle (G.pt (162.0, 32.0), 18.0), rule = Draw.NonZero,
                           paint = Draw.Solid (Color.fromRgb8 (220, 40, 40))},
                Draw.Fill {contours = P.circle (G.pt (162.0, 32.0), 18.0), rule = Draw.NonZero,
                           paint = Draw.Solid (Color.fromRgb8 (220, 40, 40))}
              ]),
              Draw.Blend (Draw.Multiply, Draw.Fill {
                contours = P.circle (G.pt (174.0, 42.0), 18.0),
                rule = Draw.NonZero,
                paint = Draw.Solid (Color.fromRgb8 (40, 120, 220))
              })
            ]
          },
          (* Embedded RGBA Raster + ImagePattern *)
          Draw.Raster {
            image = rgbaImg,
            dest = {minX = 14.0, minY = 72.0, maxX = 54.0, maxY = 112.0},
            bilinear = false
          },
          Draw.Fill {
            contours = P.rect {minX = 14.0, minY = 120.0, maxX = 54.0, maxY = 144.0},
            rule = Draw.NonZero,
            paint = Draw.ImagePattern {image = rgbaImg, transform = G.scale (1.5, 1.5), bilinear = false}
          },
          (* Gradient-painted stroke *)
          Draw.Stroke {
            contours = P.polyline (Vector.fromList [G.pt (66.0, 74.0), G.pt (186.0, 74.0)]),
            style = {widthPt = 3.0, cap = P.CapButt, join = P.JoinMiter 4.0, dash = [], dashOffset = 0.0},
            paint = Draw.LinearGradient {
              p0 = G.pt (66.0, 74.0), p1 = G.pt (186.0, 74.0),
              space = ColorPalette.InterpSrgb,
              stops = [{offset = 0.0, color = Color.fromRgb8 (200, 40, 40)},
                       {offset = 1.0, color = Color.fromRgb8 (40, 40, 200)}]
            }
          },
          (* Mask (Luminance) *)
          Draw.Mask {
            mode = Draw.MaskLuminance,
            mask = Draw.Fill {
              contours = P.rect {minX = 152.0, minY = 84.0, maxX = 186.0, maxY = 118.0},
              rule = Draw.NonZero,
              paint = Draw.Solid (Color.fromRgb8 (180, 180, 180))
            },
            child = Draw.Fill {
              contours = P.circle (G.pt (169.0, 101.0), 20.0),
              rule = Draw.NonZero,
              paint = Draw.Solid (Color.fromRgb8 (20, 140, 90))
            }
          },
          (* Text, Paragraph, and Math *)
          Draw.GlyphRun {origin = G.pt (66.0, 96.0), glyphs = glyphs, paint = Draw.Solid Color.black},
          Draw.Paragraph {origin = G.pt (66.0, 104.0), paragraph = para, paint = Draw.Solid (Color.fromRgb8 (15, 35, 110))},
          Draw.Math {origin = G.pt (66.0, 144.0), mathBox = mathBox, paint = Draw.Solid Color.black}
        ]
      }
    end

  fun testValidationMetadataAndDeterminism () =
    let
      val book = FontBook.default ()
      val sc = makeRichScene book
      val opts20 : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Rune Vector Scene",
        author = SOME "Rune Graphics",
        embedOutlineFallback = false
      }
      val opts17 : PdfDraw.options = {
        version = Pdf.Pdf1_7,
        title = SOME "Rune PDF 1.7 Scene",
        author = NONE,
        embedOutlineFallback = false
      }
      val optsOutline : PdfDraw.options = {
        version = Pdf.Pdf2_0,
        title = SOME "Outline Fallback",
        author = NONE,
        embedOutlineFallback = true
      }

      val doc20 = PdfDraw.fromDraw (book, opts20) sc
      val diags20 = PdfValidate.validate PdfValidate.ProfilePdf2_0 doc20
      val bytes20a = PdfDraw.fromDrawBytes (book, opts20) sc
      val bytes20b = PdfDraw.fromDrawBytes (book, opts20) sc
      val parsed20 = Pdf.parse bytes20a

      val doc17 = PdfDraw.fromDraw (book, opts17) sc
      val diags17 = PdfValidate.validate PdfValidate.ProfilePdf1_7 doc17
      val bytes17 = PdfDraw.fromDrawBytes (book, opts17) sc
      val parsed17 = Pdf.parse bytes17

      val docOut = PdfDraw.fromDraw (book, optsOutline) sc
      val diagsOut = PdfValidate.validate PdfValidate.ProfilePdf2_0 docOut

      val pg0 = Pdf.getPage (parsed20, 0)
      val mb = PdfPage.mediaBox pg0
      val extracted = Pdf.extractPageText (parsed20, 0)
      val hdr20 = Byte.unpackStringVec (Word8VectorSlice.slice (bytes20a, 0, SOME 8))
      val hdr17 = Byte.unpackStringVec (Word8VectorSlice.slice (bytes17, 0, SOME 8))
    in
      check ("PDF 2.0 export passes PdfValidate ProfilePdf2_0 with 0 diagnostics",
             List.null diags20);
      check ("PDF 1.7 export passes PdfValidate ProfilePdf1_7 with 0 diagnostics",
             List.null diags17);
      check ("outline-fallback PDF 2.0 passes PdfValidate ProfilePdf2_0 with 0 diagnostics",
             List.null diagsOut);
      check ("headers match %PDF-2.0 and %PDF-1.7",
             hdr20 = "%PDF-2.0" andalso hdr17 = "%PDF-1.7");
      check ("fromDrawBytes is byte-for-byte deterministic",
             bytes20a = bytes20b);
      check ("parsed PDF has 1 page with exact MediaBox [0 0 200 160]",
             Pdf.pageCount parsed20 = 1 andalso Pdf.pageCount parsed17 = 1
             andalso Real.abs (#urx mb - 200.0) < 1.0e~4
             andalso Real.abs (#ury mb - 160.0) < 1.0e~4);
      check ("XMP metadata round-trips title and author",
             case Pdf.xmpMetadata parsed20 of
               SOME xmp => #title xmp = SOME "Rune Vector Scene" andalso #authors xmp = ["Rune Graphics"]
             | NONE => false);
      check ("Pdf.extractPageText recovers embedded Unicode GlyphRun text ('Rune PDF')",
             String.isSubstring "Rune PDF" extracted)
    end

  fun testInvalidDimensionsAndDegenerates () =
    let
      val book = FontBook.default ()
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      fun raisesPdfError (f : unit -> 'a) : bool =
        (ignore (f ()); false)
        handle PdfCos.PdfError _ => true
      val degenScene : Draw.scene = {
        widthPt = 40.0, heightPt = 40.0, background = SOME Color.white,
        root = Draw.Group [
          Draw.Fill {
            contours = [[G.SegLine (G.pt (nan, 0.0), G.pt (10.0, 10.0))]],
            rule = Draw.NonZero, paint = Draw.Solid Color.black
          },
          Draw.Fill {
            contours = P.rect {minX = 5.0, minY = 5.0, maxX = 20.0, maxY = 20.0},
            rule = Draw.NonZero,
            paint = Draw.LinearGradient {
              p0 = G.pt (5.0, 5.0), p1 = G.pt (5.0, 5.0),
              space = ColorPalette.InterpSrgb,
              stops = [{offset = 0.0, color = Color.black}]
            }
          },
          Draw.Opacity (nan, Draw.Empty)
        ]
      }
      val d = PdfDraw.fromDraw (book, PdfDraw.defaultOptions) degenScene
    in
      check ("zero, negative, NaN, Inf scene dimensions raise PdfCos.PdfError",
             raisesPdfError (fn () => PdfDraw.fromDraw (book, PdfDraw.defaultOptions) {widthPt = 0.0, heightPt = 10.0, background = NONE, root = Draw.Empty})
             andalso raisesPdfError (fn () => PdfDraw.fromDraw (book, PdfDraw.defaultOptions) {widthPt = ~5.0, heightPt = 10.0, background = NONE, root = Draw.Empty})
             andalso raisesPdfError (fn () => PdfDraw.fromDraw (book, PdfDraw.defaultOptions) {widthPt = nan, heightPt = 10.0, background = NONE, root = Draw.Empty})
             andalso raisesPdfError (fn () => PdfDraw.fromDraw (book, PdfDraw.defaultOptions) {widthPt = posInf, heightPt = 10.0, background = NONE, root = Draw.Empty}));
      check ("degenerate NaN segments & zero-length gradients still produce valid PDF 2.0",
             PdfValidate.isValid PdfValidate.ProfilePdf2_0 d)
    end

  fun testLiveMupdfGhostscriptAndPoppler () =
    if not (isExec "/usr/bin/mutool" andalso isExec "/usr/bin/gs" andalso isExec "/usr/bin/pdftotext") then
      check ("mutool / gs / pdftotext absent (skipped)", true)
    else
      let
        val book = FontBook.default ()
        val dir = mkTempDir "rune-pdfdraw-oracles"

        (* 1. Verify full rich scene in PDF 2.0 (embedded fonts), PDF 2.0 (outlines), and PDF 1.7 *)
        val rich = makeRichScene book
        val pdf20 = dir ^ "/rich_20.pdf"
        val pdfOut = dir ^ "/rich_outlines.pdf"
        val pdf17 = dir ^ "/rich_17.pdf"
        val () = writeBytes (pdf20, PdfDraw.fromDrawBytes (book, {
          version = Pdf.Pdf2_0, title = SOME "Rich 2.0", author = SOME "Rune", embedOutlineFallback = false
        }) rich)
        val () = writeBytes (pdfOut, PdfDraw.fromDrawBytes (book, {
          version = Pdf.Pdf2_0, title = SOME "Rich Outlines", author = NONE, embedOutlineFallback = true
        }) rich)
        val () = writeBytes (pdf17, PdfDraw.fromDrawBytes (book, {
          version = Pdf.Pdf1_7, title = SOME "Rich 1.7", author = NONE, embedOutlineFallback = false
        }) rich)

        fun verifyOracles (label : string, path : string) : unit =
          let
            val (miOk, miOut) = runCmdCapture ("/usr/bin/mutool info " ^ path, dir ^ "/mi.txt")
            val (mcOk, mcOut) = runCmdCapture ("/usr/bin/mutool clean -gggg " ^ path ^ " " ^ dir ^ "/clean.pdf", dir ^ "/mc.txt")
            val (gsOk, gsOut) = runCmdCapture ("/usr/bin/gs -q -dNODISPLAY -dBATCH -dNOPAUSE " ^ path, dir ^ "/gs.txt")
          in
            check (label ^ " mutool info exit 0 (" ^ miOut ^ ")", miOk);
            check (label ^ " mutool clean -gggg exit 0 (" ^ mcOut ^ ")", mcOk);
            check (label ^ " Ghostscript 0 errors/warnings (" ^ gsOut ^ ")",
                   gsOk andalso not (String.isSubstring "Error:" gsOut)
                   andalso not (String.isSubstring "Warning:" gsOut))
          end

        val () = verifyOracles ("PDF2.0-embedded", pdf20)
        val () = verifyOracles ("PDF2.0-outlines", pdfOut)
        val () = verifyOracles ("PDF1.7-embedded", pdf17)

        (* 2. Poppler pdftotext confirms Unicode text extraction from embedded Type0 font *)
        val (ptOk, ptOut) = runCmdCapture ("/usr/bin/pdftotext " ^ pdf20 ^ " -", dir ^ "/pt.txt")
        val () = check ("pdftotext extracts 'Rune PDF' from embedded Type0 font (" ^ ptOut ^ ")",
                        ptOk andalso String.isSubstring "Rune PDF" ptOut)

        (* 3. Pixel-level differential parity: DrawRaster (72 DPI) vs mutool draw -r 72 -F ppm *)
        val s1 : Draw.scene = {
          widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
          root = Draw.Group [
            Draw.Fill {contours = P.roundedRect ({minX = 10.0, minY = 10.0, maxX = 62.0, maxY = 50.0}, 8.0, 8.0),
                       rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (35, 95, 210))},
            Draw.Fill {contours = starContours (90.0, 36.0, 22.0),
                       rule = Draw.EvenOdd, paint = Draw.Solid (Color.fromRgb8 (200, 35, 50))},
            Draw.Stroke {contours = P.polyline (Vector.fromList [G.pt (12.0, 78.0), G.pt (58.0, 108.0), G.pt (108.0, 78.0)]),
                         style = {widthPt = 5.0, cap = P.CapRound, join = P.JoinRound, dash = [12.0, 6.0], dashOffset = 0.0},
                         paint = Draw.Solid (Color.fromRgb8 (15, 130, 65))}
          ]
        }

        val s2 : Draw.scene = {
          widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
          root = Draw.Group [
            Draw.Fill {
              contours = P.rect {minX = 10.0, minY = 10.0, maxX = 110.0, maxY = 52.0},
              rule = Draw.NonZero,
              paint = Draw.LinearGradient {
                p0 = G.pt (10.0, 31.0), p1 = G.pt (110.0, 31.0),
                space = ColorPalette.InterpOklab,
                stops = [{offset = 0.0, color = Color.fromRgb8 (20, 70, 230)},
                         {offset = 1.0, color = Color.fromRgb8 (245, 210, 20)}]
              }
            },
            Draw.Fill {
              contours = P.circle (G.pt (60.0, 88.0), 26.0),
              rule = Draw.NonZero,
              paint = Draw.RadialGradient {
                center = G.pt (60.0, 88.0), focal = G.pt (52.0, 82.0), radius = 26.0,
                space = ColorPalette.InterpSrgb,
                stops = [{offset = 0.0, color = Color.fromRgb8 (255, 245, 130)},
                         {offset = 1.0, color = Color.fromRgb8 (160, 25, 35)}]
              }
            }
          ]
        }

        val checkImg = Image.fromBytes {
          width = 4, height = 4, layout = Image.Rgb8,
          colorSpace = Image.SRgb, alpha = Image.Opaque,
          bytes = Word8Vector.tabulate (4 * 4 * 3, fn i =>
            let val p = i div 3; val x = p mod 4; val y = p div 4; val ch = i mod 3
                val odd = ((x div 2) + (y div 2)) mod 2 = 0
            in
              case ch of
                0 => if odd then 0w220 else 0w30
              | 1 => if odd then 0w50 else 0w170
              | _ => if odd then 0w40 else 0w220
            end)
        }
        val s3 : Draw.scene = {
          widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
          root = Draw.Group [
            Draw.Clip {
              contours = P.rect {minX = 12.0, minY = 12.0, maxX = 64.0, maxY = 64.0},
              rule = Draw.NonZero,
              child = Draw.Fill {
                contours = P.circle (G.pt (38.0, 38.0), 34.0),
                rule = Draw.NonZero,
                paint = Draw.Solid (Color.fromRgb8 (20, 140, 210))
              }
            },
            Draw.Opacity (0.5, Draw.Group [
              Draw.Fill {contours = P.rect {minX = 72.0, minY = 16.0, maxX = 108.0, maxY = 56.0},
                         rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (200, 30, 30))},
              Draw.Fill {contours = P.rect {minX = 72.0, minY = 16.0, maxX = 108.0, maxY = 56.0},
                         rule = Draw.NonZero, paint = Draw.Solid (Color.fromRgb8 (200, 30, 30))}
            ]),
            Draw.Raster {
              image = checkImg,
              dest = {minX = 20.0, minY = 76.0, maxX = 100.0, maxY = 108.0},
              bilinear = false
            }
          ]
        }

        val s4 : Draw.scene = {
          widthPt = 120.0, heightPt = 120.0, background = SOME Color.white,
          root = Draw.Group [
            Draw.GlyphRun {
              origin = G.pt (14.0, 40.0),
              glyphs = FontShape.shapeRun (book, FontBook.defaultQuery, FontShape.defaultOptions 16.0, "ABC 123"),
              paint = Draw.Solid Color.black
            },
            Draw.Math {
              origin = G.pt (18.0, 90.0),
              mathBox = FontMath.typeset (book, {
                typeface = FontBook.latinModernPair, sizePt = 16.0, style = FontMath.DisplayStyle
              }) "\\frac{x^2+1}{2}",
              paint = Draw.Solid (Color.fromRgb8 (15, 25, 70))
            }
          ]
        }

        fun checkPixelParity (label : string, sc : Draw.scene, maxMae : real) : unit =
          let
            val pPath = dir ^ "/" ^ label ^ ".pdf"
            val ppmPath = dir ^ "/" ^ label ^ ".ppm"
            val () = writeBytes (pPath, PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) sc)
            val (okDraw, drawLog) = runCmdCapture (
              "/usr/bin/mutool draw -q -r 72 -F ppm -o " ^ ppmPath ^ " " ^ pPath,
              dir ^ "/md_" ^ label ^ ".log")
            val refImg = DrawRaster.rasterize opts72 sc
          in
            if not okDraw then
              check ("mutool draw [" ^ label ^ "] failed: " ^ drawLog, false)
            else
              case maeImageVsPpm (refImg, readBytes ppmPath) of
                NONE => check ("parse PPM [" ^ label ^ "] failed", false)
              | SOME mae =>
                  check ("MuPDF vs DrawRaster [" ^ label ^ "] MAE=" ^ Real.toString mae
                         ^ " < " ^ Real.toString maxMae,
                         mae < maxMae)
          end

        val () = checkPixelParity ("vectors-stars-dash", s1, 5.0)
        val () = checkPixelParity ("gradients-oklab-radial", s2, 6.0)
        val () = checkPixelParity ("clip-opacity-raster", s3, 12.0)
        val () = checkPixelParity ("text-math-embedded", s4, 8.0)
        val () = rmTree dir
      in
        ()
      end

  fun testHardeningRegressions () =
    let
      val book = FontBook.default ()
      val nan = 0.0 / 0.0
      val posInf = 1.0 / 0.0
      val negInf = ~1.0 / 0.0
      val img2 = Image.fromBytes {
        width = 2, height = 2, layout = Image.Rgb8,
        colorSpace = Image.SRgb, alpha = Image.Opaque,
        bytes = Word8Vector.tabulate (12, fn i => Word8.fromInt (i * 20))
      }

      (* 1. Nearly-coincident gradient stops and sharp steps produce valid strictly-increasing /Bounds *)
      val tightStopsScene : Draw.scene = {
        widthPt = 100.0, heightPt = 80.0, background = SOME Color.white,
        root = Draw.Group [
          Draw.Fill {
            contours = P.rect {minX = 5.0, minY = 5.0, maxX = 45.0, maxY = 45.0},
            rule = Draw.NonZero,
            paint = Draw.LinearGradient {
              p0 = G.pt (5.0, 5.0), p1 = G.pt (45.0, 45.0),
              space = ColorPalette.InterpSrgb,
              stops = [
                {offset = 0.0, color = Color.fromRgb8 (255, 0, 0)},
                {offset = 1.0e~7, color = Color.fromRgb8 (200, 50, 0)},
                {offset = 0.5, color = Color.fromRgb8 (0, 255, 0)},
                {offset = 0.5 + 1.0e~7, color = Color.fromRgb8 (0, 128, 255)},
                {offset = 0.9999999, color = Color.fromRgb8 (0, 0, 200)},
                {offset = 1.0, color = Color.fromRgb8 (0, 0, 255)}
              ]
            }
          },
          Draw.Fill {
            contours = P.rect {minX = 50.0, minY = 5.0, maxX = 95.0, maxY = 45.0},
            rule = Draw.NonZero,
            paint = Draw.LinearGradient {
              p0 = G.pt (50.0, 5.0), p1 = G.pt (95.0, 45.0),
              space = ColorPalette.InterpSrgb,
              stops = [
                {offset = 0.0, color = Color.fromRgb8 (255, 0, 0)},
                {offset = 0.5, color = Color.fromRgb8 (255, 0, 0)},
                {offset = 0.5, color = Color.fromRgb8 (0, 0, 255)},
                {offset = 1.0, color = Color.fromRgb8 (0, 0, 255)}
              ]
            }
          }
        ]
      }
      val tightBytes = PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) tightStopsScene
      val tightDoc = Pdf.parse tightBytes
      val tightDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 tightDoc

      (* 2. Extreme/overflowing coordinates in gradients, strokes, rasters, glyphs, and deep nesting *)
      val sampleGlyphs = FontShape.shapeRun (book, FontBook.defaultQuery, FontShape.defaultOptions 12.0, "A")
      val badGlyphs =
        case sampleGlyphs of
          [] => []
        | g :: _ =>
            [
              {font = #font g, glyphId = ~1, codepoint = #codepoint g, cluster = 0,
               sizePt = 12.0, xAdvancePt = 6.0, yAdvancePt = 0.0, xOffsetPt = 0.0, yOffsetPt = 0.0},
              {font = #font g, glyphId = 999999, codepoint = #codepoint g, cluster = 0,
               sizePt = 12.0, xAdvancePt = 6.0, yAdvancePt = 0.0, xOffsetPt = 0.0, yOffsetPt = 0.0},
              {font = #font g, glyphId = #glyphId g, codepoint = #codepoint g, cluster = 0,
               sizePt = ~12.0, xAdvancePt = 6.0, yAdvancePt = 0.0, xOffsetPt = 0.0, yOffsetPt = 0.0},
              {font = #font g, glyphId = #glyphId g, codepoint = #codepoint g, cluster = 0,
               sizePt = nan, xAdvancePt = posInf, yAdvancePt = negInf, xOffsetPt = nan, yOffsetPt = 0.0}
            ]
      fun wrapDeep (0, n) = n
        | wrapDeep (k, n) = wrapDeep (k - 1, Draw.Transform (G.translate (0.1, 0.1), n))
      val extremeScene : Draw.scene = {
        widthPt = 100.0, heightPt = 100.0, background = SOME Color.white,
        root = Draw.Group [
          Draw.Fill {
            contours = P.rect {minX = 0.0, minY = 0.0, maxX = 20.0, maxY = 20.0},
            rule = Draw.NonZero,
            paint = Draw.LinearGradient {
              p0 = G.pt (~1.0e308, 0.0), p1 = G.pt (1.0e308, 0.0),
              space = ColorPalette.InterpSrgb,
              stops = [{offset = 0.0, color = Color.black}, {offset = 1.0, color = Color.white}]
            }
          },
          Draw.Fill {
            contours = P.rect {minX = 20.0, minY = 0.0, maxX = 40.0, maxY = 20.0},
            rule = Draw.NonZero,
            paint = Draw.RadialGradient {
              center = G.pt (1.0e308, 0.0), focal = G.pt (~1.0e308, 0.0), radius = 10.0,
              space = ColorPalette.InterpSrgb,
              stops = [{offset = 0.0, color = Color.black}, {offset = 1.0, color = Color.white}]
            }
          },
          Draw.Stroke {
            contours = P.rect {minX = 5.0, minY = 25.0, maxX = 35.0, maxY = 45.0},
            style = {widthPt = 2.0, cap = P.CapButt, join = P.JoinMiter nan,
                     dash = [1.0e308, 1.0e308], dashOffset = nan},
            paint = Draw.Solid Color.black
          },
          Draw.Raster {
            image = img2,
            dest = {minX = ~1.0e308, minY = 0.0, maxX = 1.0e308, maxY = 20.0},
            bilinear = false
          },
          Draw.GlyphRun {origin = G.pt (10.0, 60.0), glyphs = badGlyphs, paint = Draw.Solid Color.black},
          wrapDeep (300, Draw.Fill {
            contours = P.rect {minX = 1.0, minY = 1.0, maxX = 5.0, maxY = 5.0},
            rule = Draw.NonZero, paint = Draw.Solid Color.black
          })
        ]
      }
      val extBytes = PdfDraw.fromDrawBytes (book, PdfDraw.defaultOptions) extremeScene
      val extDoc = Pdf.parse extBytes
      val extDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 extDoc
      val extOutBytes = PdfDraw.fromDrawBytes (book, {
        version = Pdf.Pdf2_0, title = NONE, author = NONE, embedOutlineFallback = true
      }) extremeScene
      val extOutDiags = PdfValidate.validate PdfValidate.ProfilePdf2_0 (Pdf.parse extOutBytes)

      (* 3. ImagePattern inside Opacity Form XObject uses Form-local CTM (no double rootFlip) *)
      val patOpacityScene : Draw.scene = {
        widthPt = 100.0, heightPt = 80.0, background = SOME Color.white,
        root = Draw.Opacity (0.5, Draw.Fill {
          contours = P.rect {minX = 10.0, minY = 10.0, maxX = 60.0, maxY = 60.0},
          rule = Draw.NonZero,
          paint = Draw.ImagePattern {image = img2, transform = G.scale (2.0, 3.0), bilinear = false}
        })
      }
      val patDoc = PdfDraw.fromDraw (book, PdfDraw.defaultOptions) patOpacityScene
      val patSt = Pdf.store patDoc
      val patMatrixOk =
        case PdfCos.resolve (patSt, PdfCos.Ref (Pdf.catalogRef patDoc)) of
          PdfCos.Dict catD =>
            (case PdfCos.dictGet (catD, "Pages") of
               SOME pagesObj =>
                 (case PdfCos.resolve (patSt, pagesObj) of
                    PdfCos.Dict pagesD =>
                      (case PdfCos.dictGet (pagesD, "Kids") of
                         SOME (PdfCos.Array kids) =>
                           if Vector.length kids = 0 then false
                           else
                             (case PdfCos.resolve (patSt, Vector.sub (kids, 0)) of
                                PdfCos.Dict pgD =>
                                  (case PdfCos.dictGet (pgD, "Resources") of
                                     SOME resObj =>
                                       (case PdfCos.resolve (patSt, resObj) of
                                          PdfCos.Dict resD =>
                                            (case PdfCos.dictGet (resD, "Pattern") of
                                               SOME (PdfCos.Dict [(_, patRefObj)]) =>
                                                 (case PdfCos.resolve (patSt, patRefObj) of
                                                    PdfCos.Stream {dict = pDict, ...} =>
                                                      (case PdfCos.dictGet (pDict, "Matrix") of
                                                         SOME (PdfCos.Array arr) =>
                                                           if Vector.length arr = 6 then
                                                             (case (Vector.sub (arr, 0), Vector.sub (arr, 3), Vector.sub (arr, 5)) of
                                                                (PdfCos.Real a, PdfCos.Real d, PdfCos.Real f) =>
                                                                  Real.abs (a - 2.0) < 1.0e~6
                                                                  andalso Real.abs (d - 3.0) < 1.0e~6
                                                                  andalso Real.abs f < 1.0e~6
                                                              | _ => false)
                                                           else false
                                                       | _ => false)
                                                  | _ => false)
                                             | _ => false)
                                        | _ => false)
                                   | NONE => false)
                              | _ => false)
                       | _ => false)
                  | _ => false)
             | NONE => false)
        | _ => false
    in
      check ("tight & sharp gradient stops serialize to valid PDF 2.0",
             List.null tightDiags);
      check ("extreme coords, bad glyphs, overflowing raster, and depth>256 produce valid PDF 2.0",
             List.null extDiags andalso List.null extOutDiags);
      check ("ImagePattern inside Opacity Form XObject preserves form-local Matrix (no double rootFlip)",
             patMatrixOk andalso PdfValidate.isValid PdfValidate.ProfilePdf2_0 patDoc)
    end

  val tests =
    Test.describe "pdf/pdf_draw"
      [Test.it "validation-metadata-and-determinism" testValidationMetadataAndDeterminism,
       Test.it "invalid-dimensions-and-degenerates" testInvalidDimensionsAndDegenerates,
       Test.it "hardening-regressions" testHardeningRegressions,
       Test.it "live-mupdf-ghostscript-and-poppler" testLiveMupdfGhostscriptAndPoppler]
end

structure PdfDrawTestsMain =
  Main (struct val name = "pdf/pdf_draw" val tests = PdfDrawTests.tests end)
val () = PdfDrawTestsMain.main ()
