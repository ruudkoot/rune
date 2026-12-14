(* Standalone example: 2-page PDF 2.0 / PDF/A-4 technical report with an
   in-memory geometric TrueType Unicode /Type0 font (/Identity-H + /ToUnicode
   covering ASCII, Latin-1 U+00E9, and astral U+1F600), Geom2d curves & arcs,
   Color.t styling, embedded RGBA8 PNG (/SMask), zero-recompression RGB8 JPEG
   (/DCTDecode), zero-recompression bilevel TIFF G4 (/CCITTFaxDecode), /Outlines
   bookmarks, /Link URI & internal-page annotations, Tagged PDF /StructTreeRoot,
   PDF/A-4 /OutputIntents, XMP /Metadata, and full PdfValidate + round-trip
   text and image extraction verification. *)
structure PdfTypesetReportExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("typeset_report failed: " ^ msg)

  fun fmt1 (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 1)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 1)) x

  fun vecEqual (a : Word8Vector.vector, b : Word8Vector.vector) : bool =
    let
      val n = Word8Vector.length a
      fun loop i =
        if i >= n then true
        else if Word8Vector.sub (a, i) <> Word8Vector.sub (b, i) then false
        else loop (i + 1)
    in
      n = Word8Vector.length b andalso loop 0
    end

  fun containsSubstr (haystack : string, needle : string) : bool =
    let
      val hn = String.size haystack
      val nn = String.size needle
      fun matchAt (i, j) =
        if j >= nn then true
        else if String.sub (haystack, i + j) <> String.sub (needle, j) then false
        else matchAt (i, j + 1)
      fun scan i =
        if i + nn > hn then false
        else if matchAt (i, 0) then true
        else scan (i + 1)
    in
      nn = 0 orelse scan 0
    end

  fun hasPrefix (bytes : Word8Vector.vector, prefix : string) : bool =
    let
      val n = String.size prefix
      fun loop i =
        if i >= n then true
        else if Word8.toInt (Word8Vector.sub (bytes, i)) <> Char.ord (String.sub (prefix, i))
        then false
        else loop (i + 1)
    in
      Word8Vector.length bytes >= n andalso loop 0
    end

  fun rectCw (x0 : real, y0 : real, x1 : real, y1 : real) : Geom2d.segment list =
    [Geom2d.SegLine (Geom2d.pt (x0, y0), Geom2d.pt (x0, y1)),
     Geom2d.SegLine (Geom2d.pt (x0, y1), Geom2d.pt (x1, y1)),
     Geom2d.SegLine (Geom2d.pt (x1, y1), Geom2d.pt (x1, y0)),
     Geom2d.SegLine (Geom2d.pt (x1, y0), Geom2d.pt (x0, y0))]

  fun rectCcw (x0 : real, y0 : real, x1 : real, y1 : real) : Geom2d.segment list =
    [Geom2d.SegLine (Geom2d.pt (x0, y0), Geom2d.pt (x1, y0)),
     Geom2d.SegLine (Geom2d.pt (x1, y0), Geom2d.pt (x1, y1)),
     Geom2d.SegLine (Geom2d.pt (x1, y1), Geom2d.pt (x0, y1)),
     Geom2d.SegLine (Geom2d.pt (x0, y1), Geom2d.pt (x0, y0))]

  (* Author a self-contained geometric TrueType font covering printable ASCII
     (0x20..0x7E), Latin-1 e-acute (U+00E9), and astral grinning badge (U+1F600). *)
  fun buildReportFont () : OpenType.font =
    let
      fun asciiGlyph (cp : int) : OpenTypeOutline.glyph_spec =
        if cp = 0x20 then
          {name = "space", codepoints = [0x20], advanceWidth = 280, lsb = 0, contours = []}
        else
          let
            val isUpper = cp >= 0x41 andalso cp <= 0x5A
            val isDigit = cp >= 0x30 andalso cp <= 0x39
            val h = if isUpper orelse isDigit then 700.0 else 500.0
            val w = if cp = Char.ord #"i" orelse cp = Char.ord #"l" orelse cp = Char.ord #"."
                    then 260.0 else 480.0
            val x1 = 60.0 + w
            val outer = rectCw (60.0, 0.0, x1, h)
            val hole =
              if w > 300.0 then [rectCcw (140.0, 90.0, x1 - 80.0, h - 90.0)]
              else []
            val nm = "u" ^ Int.toString cp
          in
            {
              name = nm,
              codepoints = [cp],
              advanceWidth = Real.round (x1 + 60.0),
              lsb = 60,
              contours = outer :: hole
            }
          end

      val asciiGlyphs = List.tabulate (95, fn i => asciiGlyph (0x20 + i))

      val eacuteGlyph : OpenTypeOutline.glyph_spec = {
        name = "eacute",
        codepoints = [0x00E9],
        advanceWidth = 540,
        lsb = 60,
        contours = [
          rectCw (60.0, 0.0, 480.0, 500.0),
          rectCcw (150.0, 90.0, 390.0, 410.0),
          rectCw (210.0, 560.0, 360.0, 700.0)
        ]
      }

      val astralGlyph : OpenTypeOutline.glyph_spec = {
        name = "u1F600",
        codepoints = [0x1F600],
        advanceWidth = 680,
        lsb = 50,
        contours = [
          [Geom2d.SegLine (Geom2d.pt (50.0, 0.0), Geom2d.pt (50.0, 460.0)),
           Geom2d.SegQuad (Geom2d.pt (50.0, 460.0), Geom2d.pt (340.0, 760.0), Geom2d.pt (630.0, 460.0)),
           Geom2d.SegLine (Geom2d.pt (630.0, 460.0), Geom2d.pt (630.0, 0.0)),
           Geom2d.SegLine (Geom2d.pt (630.0, 0.0), Geom2d.pt (50.0, 0.0))],
          rectCcw (190.0, 140.0, 490.0, 340.0)
        ]
      }
    in
      OpenTypeOutline.createTrueType {
        familyName = "RuneReportSans",
        styleName = "Regular",
        postScriptName = "RuneReportSans-Regular",
        unitsPerEm = 1000,
        ascender = 800,
        descender = ~200,
        lineGap = 100,
        glyphs = asciiGlyphs @ [eacuteGlyph, astralGlyph]
      }
    end

  (* Synthesize a 16x16 RGBA8 badge with smooth alpha gradient for PNG /SMask. *)
  fun buildRgbaBadge () : Image.t =
    Image.tabulate {
      width = 16,
      height = 16,
      layout = Image.Rgba8,
      colorSpace = Image.SRgb,
      alpha = Image.Unassociated
    } (fn (x, y) =>
      let
        val u = Real.fromInt x / 15.0
        val v = Real.fromInt y / 15.0
        val a = if x < 2 orelse y < 2 then 0.0
                else if x >= 14 orelse y >= 14 then 0.5
                else 1.0
      in
        (0.15 + 0.75 * u, 0.25 + 0.65 * (1.0 - v), 0.80, a)
      end)

  (* Synthesize a 24x16 RGB8 gradient image for zero-recompression JPEG /DCTDecode. *)
  fun buildJpegPhoto () : Image.t =
    Image.tabulate {
      width = 24,
      height = 16,
      layout = Image.Rgb8,
      colorSpace = Image.SRgb,
      alpha = Image.Opaque
    } (fn (x, y) =>
      let
        val u = Real.fromInt x / 23.0
        val v = Real.fromInt y / 15.0
      in
        (0.12 + 0.80 * u, 0.22 + 0.65 * v, 0.85 - 0.60 * u, 1.0)
      end)

  (* Synthesize a 32x16 pure bilevel scan for zero-recompression TIFF G4 /CCITTFaxDecode. *)
  fun buildBilevelDiagram () : Image.t =
    let
      val w = 32
      val h = 16
      val bytes = Word8Vector.tabulate (w * h, fn idx =>
        let
          val x = idx mod w
          val y = idx div w
          val black = x = 0 orelse x = w - 1 orelse y = 0 orelse y = h - 1
                      orelse (x >= 4 andalso x <= 12 andalso y >= 4 andalso y <= 11
                              andalso ((x + y) mod 2 = 0))
                      orelse (x >= 18 andalso x <= 27 andalso (y = 6 orelse y = 10))
        in
          if black then 0w0 else 0w255
        end)
    in
      Image.fromBytes {
        width = w,
        height = h,
        layout = Image.Gray8,
        colorSpace = Image.SGray,
        alpha = Image.Opaque,
        bytes = bytes
      }
    end

  fun lookupPageXObjectRef (st : PdfCos.store, pg : PdfPage.page, xName : string) : PdfCos.obj_ref =
    case PdfCos.lookup (st, PdfPage.pageRef pg) of
      SOME (PdfCos.Dict pd) =>
        (case PdfCos.dictGet (pd, "Resources") of
           SOME rObj =>
             (case PdfCos.resolve (st, rObj) of
                PdfCos.Dict rd =>
                  (case PdfCos.dictGet (rd, "XObject") of
                     SOME xObj =>
                       (case PdfCos.resolve (st, xObj) of
                          PdfCos.Dict xd =>
                            (case PdfCos.dictGet (xd, xName) of
                               SOME (PdfCos.Ref r) => r
                             | _ => raise Fail ("XObject ref missing for " ^ xName))
                        | _ => raise Fail "XObject entry is not a dict")
                   | NONE => raise Fail "Resources missing /XObject")
              | _ => raise Fail "Resources is not a dict")
         | NONE => raise Fail "Page missing /Resources")
    | _ => raise Fail "Page dict missing from store"

  fun xobjectFilterName (st : PdfCos.store, r : PdfCos.obj_ref) : string option =
    case PdfCos.lookup (st, r) of
      SOME (PdfCos.Stream {dict, ...}) =>
        (case PdfCos.dictGet (dict, "Filter") of
           SOME v => PdfCos.asName (PdfCos.resolve (st, v))
         | NONE => NONE)
    | _ => NONE

  fun xobjectHasSMask (st : PdfCos.store, r : PdfCos.obj_ref) : bool =
    case PdfCos.lookup (st, r) of
      SOME (PdfCos.Stream {dict, ...}) => Option.isSome (PdfCos.dictGet (dict, "SMask"))
    | _ => false

  fun main () =
    let
      (* Pure 7-bit ASCII construction of UTF-8 sequences for U+00E9 and U+1F600. *)
      val eacuteUtf8 = Byte.bytesToString (Word8Vector.fromList [0wxC3, 0wxA9])
      val grinUtf8 = Byte.bytesToString (Word8Vector.fromList [0wxF0, 0wx9F, 0wx98, 0wx80])

      val titleLine = "Rune PDF 2.0 Technical Report"
      val unicodeLine = "Caf" ^ eacuteUtf8 ^ " Unicode Spec " ^ grinUtf8
      val page2Line = "Embedded Raster Assets & Vector Graphics"

      (* 1. Author geometric TrueType font and prepare raster assets in memory. *)
      val reportOtFont = buildReportFont ()
      val fontHandle = PdfFont.fromOpenType reportOtFont
      val titleWidthPt = PdfFont.measureUtf8 (fontHandle, 20.0, titleLine)
      val () = need (titleWidthPt > 100.0, "measured title width unexpectedly small")

      val pngSrc = buildRgbaBadge ()
      val pngBytes = Png.encode pngSrc
      val pngDecoded = Png.decode pngBytes

      val jpgSrc = buildJpegPhoto ()
      val jpgBytes = Jpeg.encode jpgSrc

      val tiffSrc = buildBilevelDiagram ()
      val tiffG4Opts : Tiff.encode_options = {
        byteOrder = Tiff.LittleEndian,
        bigTiff = false,
        compression = Tiff.CcittGroup4,
        predictor = Tiff.PredNone,
        storage = Tiff.Strips 16,
        jpegQuality = 85,
        dpi = NONE,
        orientation = NONE,
        exif = NONE,
        icc = NONE,
        extraTags = []
      }
      val tiffBytes = Tiff.encodeWith tiffG4Opts tiffSrc

      (* 2. Assemble 2-page PDF 2.0 document with fonts, images, vector paths,
            annotations, outlines, Tagged PDF structure, OutputIntent, and XMP. *)
      val doc0 = Pdf.empty ()
      val (doc1, p0Idx) = Pdf.addBlankPage (doc0, PdfPage.a4)
      val (doc2, p1Idx) = Pdf.addBlankPage (doc1, PdfPage.a4)
      val (doc3, fName) = Pdf.addFont (doc2, "F1", fontHandle)
      val (doc4, pngXName) = Pdf.addImage (doc3, "ImPng", pngDecoded)
      val (doc5, jpgXName) = Pdf.addJpeg (doc4, "ImJpg", jpgBytes)
      val (doc6, tiffXName) = Pdf.addTiffG4 (doc5, "ImTiff", tiffBytes)

      (* Color.t palette for vector banner and curves *)
      val navyColor = Color.fromRgb8 (24, 52, 92)
      val tealColor = Color.fromHsl {h = 186.0, s = 0.72, l = 0.42, a = 1.0}
      val coralColor = Color.fromRgb8 (212, 82, 58)
      val inkColor = Color.fromRgb8 (20, 24, 30)

      (* Geom2d vector diagram combining line, quadratic Bezier, cubic Bezier, and elliptical arc *)
      val diagramSegs : Geom2d.segment list = [
        Geom2d.SegLine (Geom2d.pt (72.0, 560.0), Geom2d.pt (160.0, 560.0)),
        Geom2d.SegQuad (Geom2d.pt (160.0, 560.0), Geom2d.pt (230.0, 650.0), Geom2d.pt (300.0, 560.0)),
        Geom2d.SegCubic (Geom2d.pt (300.0, 560.0), Geom2d.pt (340.0, 500.0),
                         Geom2d.pt (390.0, 620.0), Geom2d.pt (440.0, 560.0)),
        Geom2d.SegArc {
          from = Geom2d.pt (440.0, 560.0),
          rx = 42.0,
          ry = 28.0,
          xAxisRotationDeg = 0.0,
          largeArc = false,
          sweep = true,
          to = Geom2d.pt (520.0, 560.0)
        }
      ]
      val diagramOps = PdfContent.fromGeom2dSegments diagramSegs

      val page0Ops : PdfContent.op_code list =
        [
          PdfContent.Save,
          PdfContent.setFillColor navyColor,
          PdfContent.Rect (56.0, 742.0, 483.0, 52.0),
          PdfContent.Fill,
          PdfContent.Restore,

          PdfContent.BeginMarkedProps ("H1", PdfCos.Dict [("MCID", PdfCos.Int 0)]),
          PdfContent.BeginText,
          PdfContent.setFillColor Color.white,
          PdfContent.SetFont (fName, 20.0),
          PdfContent.MoveText (72.0, 760.0),
          PdfContent.ShowText (PdfFont.encodeUtf8 (fontHandle, titleLine)),
          PdfContent.EndText,
          PdfContent.EndMarked,

          PdfContent.BeginMarkedProps ("P", PdfCos.Dict [("MCID", PdfCos.Int 1)]),
          PdfContent.BeginText,
          PdfContent.setFillColor inkColor,
          PdfContent.SetFont (fName, 13.0),
          PdfContent.MoveText (72.0, 700.0),
          PdfContent.ShowTextAdjusted (PdfFont.encodeKerningUtf8 (fontHandle, unicodeLine)),
          PdfContent.EndText,
          PdfContent.EndMarked,

          PdfContent.BeginMarkedProps ("Figure", PdfCos.Dict [("MCID", PdfCos.Int 2)]),
          PdfContent.Save,
          PdfContent.setStrokeColor tealColor,
          PdfContent.SetLineWidth 2.5,
          PdfContent.SetLineCap 1,
          PdfContent.SetLineJoin 1
        ] @ diagramOps @ [
          PdfContent.Stroke,
          PdfContent.setFillColor coralColor,
          PdfContent.Rect (72.0, 495.0, 140.0, 24.0),
          PdfContent.Fill,
          PdfContent.Restore,
          PdfContent.EndMarked
        ]

      val page0Anns : PdfPage.annotation list = [
        PdfPage.LinkPage {
          rect = {llx = 72.0, lly = 495.0, urx = 212.0, ury = 519.0},
          targetPage = p1Idx,
          targetY = SOME 760.0
        },
        PdfPage.LinkUri {
          rect = {llx = 230.0, lly = 495.0, urx = 420.0, ury = 519.0},
          uri = "https://example.org/rune-pdf-a4"
        }
      ]

      val page1Ops : PdfContent.op_code list = [
        PdfContent.BeginMarkedProps ("H2", PdfCos.Dict [("MCID", PdfCos.Int 0)]),
        PdfContent.BeginText,
        PdfContent.setFillColor navyColor,
        PdfContent.SetFont (fName, 16.0),
        PdfContent.MoveText (72.0, 760.0),
        PdfContent.ShowText (PdfFont.encodeUtf8 (fontHandle, page2Line)),
        PdfContent.EndText,
        PdfContent.EndMarked,

        PdfContent.BeginMarkedProps ("Figure", PdfCos.Dict [("MCID", PdfCos.Int 1)]),
        PdfContent.Save,
        PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (72.0, 560.0), Geom2d.scale (120.0, 120.0))),
        PdfContent.PaintXObject pngXName,
        PdfContent.Restore,

        PdfContent.Save,
        PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (220.0, 560.0), Geom2d.scale (144.0, 96.0))),
        PdfContent.PaintXObject jpgXName,
        PdfContent.Restore,

        PdfContent.Save,
        PdfContent.ConcatMatrix (Geom2d.mul (Geom2d.translate (392.0, 560.0), Geom2d.scale (128.0, 64.0))),
        PdfContent.PaintXObject tiffXName,
        PdfContent.Restore,
        PdfContent.EndMarked
      ]

      val doc7 = Pdf.updatePage (doc6, p0Idx, fn pg =>
        PdfPage.withAnnotations page0Anns (PdfPage.withContents page0Ops pg))
      val doc8 = Pdf.updatePage (doc7, p1Idx, fn pg => PdfPage.withContents page1Ops pg)

      val doc9 = Pdf.withOutlines [
        Pdf.OutlineItem {
          title = "1. Overview",
          targetPage = p0Idx,
          targetY = SOME 780.0,
          openByDefault = true,
          children = [
            Pdf.OutlineItem {
              title = "1.1 Vector Diagram",
              targetPage = p0Idx,
              targetY = SOME 650.0,
              openByDefault = true,
              children = []
            }
          ]
        },
        Pdf.OutlineItem {
          title = "2. Embedded Assets",
          targetPage = p1Idx,
          targetY = SOME 760.0,
          openByDefault = true,
          children = []
        }
      ] doc8

      val doc10 = Pdf.withStructTree (
        Pdf.StructElem {
          role = "Document",
          lang = SOME "en-US",
          altText = NONE,
          pageIndex = NONE,
          mcid = NONE,
          children = [
            Pdf.StructElem {
              role = "H1", lang = NONE, altText = NONE,
              pageIndex = SOME p0Idx, mcid = SOME 0, children = []
            },
            Pdf.StructElem {
              role = "P", lang = NONE, altText = NONE,
              pageIndex = SOME p0Idx, mcid = SOME 1, children = []
            },
            Pdf.StructElem {
              role = "Figure", lang = NONE,
              altText = SOME "Vector curve and arc diagram",
              pageIndex = SOME p0Idx, mcid = SOME 2, children = []
            },
            Pdf.StructElem {
              role = "H2", lang = NONE, altText = NONE,
              pageIndex = SOME p1Idx, mcid = SOME 0, children = []
            },
            Pdf.StructElem {
              role = "Figure", lang = NONE,
              altText = SOME "Embedded PNG, JPEG, and TIFF G4 figures",
              pageIndex = SOME p1Idx, mcid = SOME 1, children = []
            }
          ]
        }
      ) doc9

      val srgbProf = Icc.srgbProfile ()
      val doc11 = Pdf.withOutputIntents [{
        subtype = "GTS_PDFA1",
        outputConditionIdentifier = "sRGB IEC61966-2.1",
        info = "sRGB IEC61966-2.1",
        registryName = SOME "http://www.color.org",
        destOutputProfile = srgbProf
      }] doc10

      val xmpIn : Pdf.xmp_info = {
        title = SOME "Rune PDF 2.0 Technical Report",
        authors = ["Rune Graphics Pipeline"],
        subject = SOME "PDF/A-4 archival report with Unicode OpenType and multi-format imagery",
        keywords = ["pdf2.0", "pdfa-4", "opentype", "geom2d"],
        creatorTool = SOME "Rune typeset_report",
        producer = SOME "Rune lib/pdf",
        createDate = SOME "2026-12-07T12:00:00Z",
        modifyDate = SOME "2026-12-07T12:00:00Z",
        pdfaPart = SOME (4, "")
      }
      val finalDoc = Pdf.withXmpMetadata xmpIn doc11

      (* 3. Validate PDF/A-4 before serialization, write PDF 2.0, and re-parse. *)
      val preDiags = PdfValidate.validate PdfValidate.ProfilePdfA4 finalDoc
      val () = need (List.null preDiags andalso PdfValidate.isValid PdfValidate.ProfilePdfA4 finalDoc,
                     "pre-write PDF/A-4 validation reported diagnostics")

      val pdfBytes = Pdf.write finalDoc
      val () = need (hasPrefix (pdfBytes, "%PDF-2.0"), "missing %PDF-2.0 header")

      val parsedDoc = Pdf.parse pdfBytes
      val () = need (Pdf.version parsedDoc = Pdf.Pdf2_0, "re-parsed version <> Pdf2_0")
      val () = need (Pdf.pageCount parsedDoc = 2, "re-parsed page count <> 2")

      val postDiags = PdfValidate.validate PdfValidate.ProfilePdfA4 parsedDoc
      val postErrs = List.filter (fn d => #severity d = PdfValidate.SeverityError) postDiags
      val () = need (List.null postErrs andalso PdfValidate.isValid PdfValidate.ProfilePdfA4 parsedDoc,
                     "post-parse PDF/A-4 validation failed")

      (* 4. Verify Unicode /ToUnicode text extraction across ASCII, Latin-1, and astral U+1F600. *)
      val text0 = Pdf.extractPageText (parsedDoc, 0)
      val text1 = Pdf.extractPageText (parsedDoc, 1)
      val () = need (containsSubstr (text0, titleLine), "page 0 missing ASCII title")
      val () = need (containsSubstr (text0, "Caf" ^ eacuteUtf8), "page 0 missing Latin-1 U+00E9")
      val () = need (containsSubstr (text0, grinUtf8), "page 0 missing astral U+1F600")
      val () = need (containsSubstr (text1, page2Line), "page 1 missing heading text")

      (* 5. Verify XMP metadata, annotations, Outlines, and StructTreeRoot round-trip. *)
      val xmpOut =
        case Pdf.xmpMetadata parsedDoc of
          SOME x => x
        | NONE => raise Fail "re-parsed PDF missing XMP /Metadata"
      val () = need (#title xmpOut = SOME "Rune PDF 2.0 Technical Report"
                     andalso #authors xmpOut = ["Rune Graphics Pipeline"]
                     andalso #pdfaPart xmpOut = SOME (4, ""),
                     "XMP metadata round-trip mismatch")

      val parsedAnns = PdfPage.annotations (Pdf.getPage (parsedDoc, 0))
      val () = need (List.length parsedAnns = 2, "expected 2 Link annotations on page 0")
      val hasLinkPage =
        List.exists (fn a => case a of PdfPage.LinkPage {targetPage = 1, ...} => true | _ => false) parsedAnns
      val hasLinkUri =
        List.exists (fn a => case a of PdfPage.LinkUri {uri = "https://example.org/rune-pdf-a4", ...} => true
                                     | _ => false) parsedAnns
      val () = need (hasLinkPage andalso hasLinkUri, "round-tripped Link annotations mismatch")

      val parsedStore = Pdf.store parsedDoc
      val () =
        case PdfCos.lookup (parsedStore, Pdf.catalogRef parsedDoc) of
          SOME (PdfCos.Dict cd) =>
            need (Option.isSome (PdfCos.dictGet (cd, "Outlines"))
                  andalso Option.isSome (PdfCos.dictGet (cd, "StructTreeRoot"))
                  andalso Option.isSome (PdfCos.dictGet (cd, "OutputIntents")),
                  "catalog missing Outlines/StructTreeRoot/OutputIntents")
        | _ => need (false, "parsed catalog missing")

      (* 6. Verify all 3 Image XObjects and extract them back via PdfImage.extractImage. *)
      val parsedPage1 = Pdf.getPage (parsedDoc, 1)
      val pngRef = lookupPageXObjectRef (parsedStore, parsedPage1, pngXName)
      val jpgRef = lookupPageXObjectRef (parsedStore, parsedPage1, jpgXName)
      val tiffRef = lookupPageXObjectRef (parsedStore, parsedPage1, tiffXName)

      val () = need (xobjectHasSMask (parsedStore, pngRef), "PNG Image XObject missing /SMask")
      val () = need (xobjectFilterName (parsedStore, jpgRef) = SOME "DCTDecode",
                     "JPEG Image XObject did not preserve /DCTDecode")
      val () = need (xobjectFilterName (parsedStore, tiffRef) = SOME "CCITTFaxDecode",
                     "TIFF G4 Image XObject did not preserve /CCITTFaxDecode")

      val extPng = PdfImage.extractImage (parsedStore, pngRef)
      val extJpg = PdfImage.extractImage (parsedStore, jpgRef)
      val extTiff = PdfImage.extractImage (parsedStore, tiffRef)

      val () = need (Image.width extPng = 16 andalso Image.height extPng = 16
                     andalso Image.layout extPng = Image.Rgba8
                     andalso vecEqual (Image.toCompactBytes pngSrc, Image.toCompactBytes extPng),
                     "extracted PNG RGBA8 + /SMask pixel mismatch")
      val () = need (Image.width extJpg = 24 andalso Image.height extJpg = 16
                     andalso Image.layout extJpg = Image.Rgb8,
                     "extracted JPEG dimensions/layout mismatch")
      val () = need (Image.width extTiff = 32 andalso Image.height extTiff = 16
                     andalso Image.layout extTiff = Image.Gray8
                     andalso vecEqual (Image.toCompactBytes tiffSrc, Image.toCompactBytes extTiff),
                     "extracted TIFF G4 bilevel pixel mismatch")
    in
      print "PDF 2.0 / PDF/A-4 Typeset Report Example\n";
      print ("  document: %PDF-2.0 pages=" ^ Int.toString (Pdf.pageCount parsedDoc) ^
             " bytes=" ^ Int.toString (Word8Vector.length pdfBytes) ^
             " pdfa4Errors=" ^ Int.toString (List.length postErrs) ^ "\n");
      print ("  font: Type0/Identity-H+ToUnicode titleWidth=" ^ fmt1 titleWidthPt ^
             "pt unicodeExtract=(ascii=true, u00e9=true, u1f600=true)\n");
      print ("  vectors: geom2dOps=" ^ Int.toString (List.length diagramOps) ^
             " outlines=true structTree=true links=" ^ Int.toString (List.length parsedAnns) ^ "\n");
      print ("  images: png=16x16/SMask(exact=true) jpeg=24x16/DCTDecode tiffG4=32x16/CCITTFaxDecode(exact=true)\n");
      print ("  xmp: title=\"" ^ Option.getOpt (#title xmpOut, "") ^
             "\" pdfaPart=4 outputIntent=\"sRGB IEC61966-2.1\"\n")
    end
end

val () = PdfTypesetReportExample.main ()
