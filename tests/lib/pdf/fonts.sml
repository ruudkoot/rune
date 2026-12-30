(* libraries: test/unit unicode geom2d opentype *)
(* PDF M8 Font tests: Standard 14 Type 1 fonts & AFM metrics, Adobe /ToUnicode
   CMap builder/parser (chunking > 100 entries, astral UTF-16BE surrogate pairs,
   beginbfrange scalar/array/ligature), and subsetted OpenType TrueType
   (/CIDFontType2 + /FontFile2) and CFF (/CIDFontType0 + /FontFile3 /OpenType)
   embedding with kerning and round-trip text extraction. *)
structure PdfFontsTests =
struct
  val check = Expect.that

  fun makeSyntheticGlyphs () : OpenTypeOutline.glyph_spec list =
    let
      val sq = [[
        Geom2d.SegLine (Geom2d.pt (50.0, 0.0), Geom2d.pt (550.0, 0.0)),
        Geom2d.SegLine (Geom2d.pt (550.0, 0.0), Geom2d.pt (550.0, 700.0)),
        Geom2d.SegLine (Geom2d.pt (550.0, 700.0), Geom2d.pt (50.0, 700.0)),
        Geom2d.SegLine (Geom2d.pt (50.0, 700.0), Geom2d.pt (50.0, 0.0))
      ]]
    in
      [
        {name = "space",   codepoints = [0x20],    advanceWidth = 300, lsb = 0,  contours = []},
        {name = "A",       codepoints = [0x41],    advanceWidth = 600, lsb = 50, contours = sq},
        {name = "B",       codepoints = [0x42],    advanceWidth = 650, lsb = 50, contours = sq},
        {name = "V",       codepoints = [0x56],    advanceWidth = 600, lsb = 50, contours = sq},
        {name = "eacute",  codepoints = [0x00E9],  advanceWidth = 550, lsb = 50, contours = sq},
        {name = "alpha",   codepoints = [0x03B1],  advanceWidth = 580, lsb = 50, contours = sq},
        {name = "unused",  codepoints = [0x005A],  advanceWidth = 700, lsb = 50, contours = sq},
        {name = "u1F600",  codepoints = [0x1F600], advanceWidth = 900, lsb = 50, contours = sq}
      ]
    end

  fun makeSyntheticTrueType () : OpenType.font =
    OpenTypeOutline.createTrueType {
      familyName = "RuneTestTT",
      styleName = "Regular",
      postScriptName = "RuneTestTT-Regular",
      unitsPerEm = 1000,
      ascender = 800,
      descender = ~200,
      lineGap = 100,
      glyphs = makeSyntheticGlyphs ()
    }

  fun makeSyntheticCff () : OpenType.font =
    OpenTypeOutline.createCff {
      familyName = "RuneTestCFF",
      styleName = "Regular",
      postScriptName = "RuneTestCFF-Regular",
      unitsPerEm = 1000,
      ascender = 800,
      descender = ~200,
      lineGap = 100,
      glyphs = makeSyntheticGlyphs ()
    }

  (* Attach a simple Format 0 'kern' table with a negative kerning pair (gid1, gid3) = -120 *)
  fun attachKernPair (ot : OpenType.font, leftGid : int, rightGid : int, kernVal : int) : OpenType.font =
    let
      fun u16 (n : int) : Word8.word list =
        let val w = Word.andb (Word.fromInt n, 0wxFFFF)
        in [Word8.fromInt (Word.toInt (Word.>> (w, 0w8))),
            Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF)))] end
      val kernBytes = Word8Vector.fromList (
        u16 0 @ u16 1 @               (* version 0, nTables 1 *)
        u16 0 @ u16 20 @ u16 1 @      (* subtable version 0, length 20, coverage 1 (horiz) *)
        u16 1 @ u16 6 @ u16 0 @ u16 0 @ (* nPairs 1, searchRange 6, entrySelector 0, rangeShift 0 *)
        u16 leftGid @ u16 rightGid @ u16 kernVal
      )
    in
      OpenType.withRawTable (ot, "kern", kernBytes)
    end

  fun testStandard14 () =
    let
      val all14 = [
        (PdfFont.Courier, "Courier", true),
        (PdfFont.CourierBold, "Courier-Bold", true),
        (PdfFont.CourierOblique, "Courier-Oblique", true),
        (PdfFont.CourierBoldOblique, "Courier-BoldOblique", true),
        (PdfFont.Helvetica, "Helvetica", true),
        (PdfFont.HelveticaBold, "Helvetica-Bold", true),
        (PdfFont.HelveticaOblique, "Helvetica-Oblique", true),
        (PdfFont.HelveticaBoldOblique, "Helvetica-BoldOblique", true),
        (PdfFont.TimesRoman, "Times-Roman", true),
        (PdfFont.TimesBold, "Times-Bold", true),
        (PdfFont.TimesItalic, "Times-Italic", true),
        (PdfFont.TimesBoldItalic, "Times-BoldItalic", true),
        (PdfFont.Symbol, "Symbol", false),
        (PdfFont.ZapfDingbats, "ZapfDingbats", false)
      ]
      val () =
        List.app (fn (s14, expectedName, hasWinAnsi) =>
          let
            val fh = PdfFont.standard14Font s14
            val (st, r) = PdfFont.embedIntoStore (PdfCos.emptyStore, fh)
          in
            case PdfCos.lookup (st, r) of
              SOME (PdfCos.Dict d) => (
                check (expectedName ^ " BaseFont",
                       PdfCos.asName (valOf (PdfCos.dictGet (d, "BaseFont"))) = SOME expectedName);
                check (expectedName ^ " WinAnsi presence",
                       Option.isSome (PdfCos.dictGet (d, "Encoding")) = hasWinAnsi)
              )
            | _ => check (expectedName ^ " dict present", false)
          end) all14

      val helv = PdfFont.standard14Font PdfFont.Helvetica
      val cour = PdfFont.standard14Font PdfFont.Courier
      val times = PdfFont.standard14Font PdfFont.TimesRoman
      (* WinAnsi Euro U+20AC -> 0x80, em-dash U+2014 -> 0x97, e-acute U+00E9 -> 0xE9 *)
      val winText = Utf8.implode [0x20AC, 0x2014, 0x00E9]
      val winBytes = PdfFont.encodeUtf8 (helv, winText)
      val () = check ("WinAnsi encodes Euro/emdash/eacute accurately",
                      winBytes = Word8Vector.fromList [0wx80, 0wx97, 0wxE9])
      val () = check ("Courier 10pt 'Hello' = 30.0pt",
                      Real.abs (PdfFont.measureUtf8 (cour, 10.0, "Hello") - 30.0) < 1.0e~6)
      (* Helvetica AFM: 'A'=667, 'V'=667, 'i'=222 -> 1556 * 12 / 1000 = 18.672 *)
      val () = check ("Helvetica AFM widths accurate",
                      Real.abs (PdfFont.measureUtf8 (helv, 12.0, "AVi") - 18.672) < 1.0e~6)
      (* Times AFM: 'W'=944, 'i'=278 -> 1222 * 10 / 1000 = 12.22 *)
      val () = check ("Times-Roman AFM widths accurate",
                      Real.abs (PdfFont.measureUtf8 (times, 10.0, "Wi") - 12.22) < 1.0e~6)
    in () end

  fun testToUnicodeCMapRoundTripAndRanges () =
    let
      (* 250 entries -> must chunk into 3 beginbfchar blocks (100, 100, 50) + astral surrogate pairs *)
      val pairs =
        (1, 0x1F600) :: (2, 0x1D400) ::
        List.tabulate (248, fn i => (i + 3, 0x0041 + (i mod 50)))
      val cmapBytes = PdfFont.buildToUnicodeCMap pairs
      val cmapStr = Byte.bytesToString cmapBytes
      val () = check ("contains begincodespacerange <0000> <FFFF>",
                      String.isSubstring "<0000> <FFFF>" cmapStr)
      val () = check ("encodes U+1F600 as surrogate pair <D83DDE00>",
                      String.isSubstring "<0001> <D83DDE00>" cmapStr)
      val () = check ("chunks to 100 beginbfchar",
                      String.isSubstring "100 beginbfchar" cmapStr
                      andalso String.isSubstring "50 beginbfchar" cmapStr)
      val parsed = PdfFont.parseToUnicodeCMap cmapBytes
      val () = check ("250 entries round-tripped cleanly", List.length parsed = 250)
      val () = check ("astral U+1F600 decoded from surrogate pair",
                      List.hd parsed = (1, [0x1F600]))
      val () = check ("astral U+1D400 decoded from surrogate pair",
                      List.nth (parsed, 1) = (2, [0x1D400]))

      (* Test parsing beginbfrange (scalar increment, array targets, multi-char ligature, astral range) *)
      val customCmap = Byte.stringToBytes (
        "begincmap\n"
        ^ "1 begincodespacerange\n<0000> <FFFF>\nendcodespacerange\n"
        ^ "3 beginbfrange\n"
        ^ "<0010> <0012> <0041>\n"
        ^ "<0020> <0022> [<00660069> <0066006C> <D83DDE00>]\n"
        ^ "<0030> <0031> <D83DDE01>\n"
        ^ "endbfrange\nendcmap\n"
      )
      val rParsed = PdfFont.parseToUnicodeCMap customCmap
      val () = check ("beginbfrange scalar/array/ligature/astral parsed accurately",
                      rParsed = [
                        (0x10, [0x41]), (0x11, [0x42]), (0x12, [0x43]),
                        (0x20, [0x66, 0x69]), (0x21, [0x66, 0x6C]), (0x22, [0x1F600]),
                        (0x30, [0x1F601]), (0x31, [0x1F602])
                      ])
    in () end

  fun testTrueTypeSubsetAndKerning () =
    let
      val ot0 = makeSyntheticTrueType ()
      val gidA = valOf (OpenType.glyphId (ot0, 0x41))
      val gidV = valOf (OpenType.glyphId (ot0, 0x56))
      val ot = attachKernPair (ot0, gidA, gidV, ~120)
      val fh = PdfFont.fromOpenType ot

      (* Encode BMP + accented + Greek + astral emoji *)
      val sample = "AV " ^ Utf8.implode [0x00E9, 0x03B1, 0x1F600]
      val tjItems = PdfFont.encodeKerningUtf8 (fh, "AV")
      val () = check ("encodeKerningUtf8 emits positive TJ adjust for negative kern (-120 -> +120)",
                      case tjItems of
                        [PdfContent.TjText _, PdfContent.TjAdjust adj, PdfContent.TjText _] =>
                          Real.abs (adj - 120.0) < 1.0e~6
                      | _ => false)
      (* Width of "AV" at 10pt: (600 + 600 - 120) * 10 / 1000 = 10.8pt *)
      val () = check ("measureUtf8 includes OpenType kerning",
                      Real.abs (PdfFont.measureUtf8 (fh, 10.0, "AV") - 10.8) < 1.0e~6)

      (* Test addFont-THEN-encodeUtf8 lazy subsetting inside a full PDF document *)
      val fh2 = PdfFont.fromOpenType ot
      val d0 = Pdf.empty ()
      val (d1, fName) = Pdf.addFont (d0, "F1", fh2)
      val (d2, p0) = Pdf.addBlankPage (d1, PdfPage.a4)
      val encodedSample = PdfFont.encodeUtf8 (fh2, sample)
      val d3 = Pdf.updatePage (d2, p0, PdfPage.withContents [
        PdfContent.BeginText,
        PdfContent.SetFont (fName, 14.0),
        PdfContent.MoveText (50.0, 750.0),
        PdfContent.ShowText encodedSample,
        PdfContent.EndText
      ])
      val pdfBytes = Pdf.write d3
      val parsed = Pdf.parse pdfBytes
      val () = check ("TrueType subset PDF extracts exact BMP + Greek + astral Unicode",
                      Pdf.extractPageText (parsed, 0) = sample)

      (* Inspect COS font structure *)
      val st = Pdf.store parsed
      val hasCidType2AndFf2 =
        List.exists (fn r =>
          case PdfCos.lookup (st, r) of
            SOME (PdfCos.Dict d) =>
              PdfCos.asName (getOpt (PdfCos.dictGet (d, "Subtype"), PdfCos.Null)) = SOME "CIDFontType2"
              andalso PdfCos.asName (getOpt (PdfCos.dictGet (d, "CIDToGIDMap"), PdfCos.Null)) = SOME "Identity"
              andalso (case PdfCos.dictGet (d, "FontDescriptor") of
                         SOME descRef =>
                           (case PdfCos.resolve (st, descRef) of
                              PdfCos.Dict dd =>
                                Option.isSome (PdfCos.dictGet (dd, "FontFile2"))
                                andalso (case PdfCos.dictGet (dd, "FontName") of
                                           SOME (PdfCos.Name nm) =>
                                             String.size nm > 7 andalso String.sub (nm, 6) = #"+"
                                         | _ => false)
                            | _ => false)
                       | NONE => false)
          | _ => false) (PdfCos.objectRefs st)
      val () = check ("TrueType emits CIDFontType2 + CIDToGIDMap /Identity + FontFile2 + ABCDEF+ tag",
                      hasCidType2AndFf2)
    in () end

  fun testCffSubsetEmbedding () =
    let
      val ot = makeSyntheticCff ()
      val fh = PdfFont.fromOpenType ot
      val sample = "AB " ^ Utf8.implode [0x00E9, 0x1F600]
      (* Encode BEFORE addFont too! *)
      val encoded = PdfFont.encodeUtf8 (fh, sample)
      val d0 = Pdf.empty ()
      val (d1, fName) = Pdf.addFont (d0, "FCff", fh)
      val (d2, p0) = Pdf.addBlankPage (d1, PdfPage.a4)
      val d3 = Pdf.updatePage (d2, p0, PdfPage.withContents [
        PdfContent.BeginText,
        PdfContent.SetFont (fName, 12.0),
        PdfContent.MoveText (50.0, 700.0),
        PdfContent.ShowText encoded,
        PdfContent.EndText
      ])
      val parsed = Pdf.parse (Pdf.write d3)
      val () = check ("CFF subset PDF extracts exact Unicode including astral emoji",
                      Pdf.extractPageText (parsed, 0) = sample)

      val st = Pdf.store parsed
      val hasCidType0AndFf3 =
        List.exists (fn r =>
          case PdfCos.lookup (st, r) of
            SOME (PdfCos.Dict d) =>
              PdfCos.asName (getOpt (PdfCos.dictGet (d, "Subtype"), PdfCos.Null)) = SOME "CIDFontType0"
              andalso (case PdfCos.dictGet (d, "FontDescriptor") of
                         SOME descRef =>
                           (case PdfCos.resolve (st, descRef) of
                              PdfCos.Dict dd =>
                                (case PdfCos.dictGet (dd, "FontFile3") of
                                   SOME ffRef =>
                                     (case PdfCos.resolve (st, ffRef) of
                                        PdfCos.Stream {dict = ffd, ...} =>
                                          PdfCos.asName (getOpt (PdfCos.dictGet (ffd, "Subtype"), PdfCos.Null))
                                          = SOME "OpenType"
                                      | _ => false)
                                 | NONE => false)
                            | _ => false)
                       | NONE => false)
          | _ => false) (PdfCos.objectRefs st)
      val () = check ("CFF emits CIDFontType0 + FontFile3 /Subtype /OpenType", hasCidType0AndFf3)
    in () end

  fun testCmapSurrogateCarryAndRangeBomb () =
    let
      (* 1. UTF-16BE surrogate-pair boundary carry: <D83DDFFF> (U+1F7FF) + 1 = U+1F800 (<D83EDC00>) *)
      val carryCmap = Byte.stringToBytes (
        "begincmap\n1 begincodespacerange\n<0000> <FFFF>\nendcodespacerange\n"
        ^ "1 beginbfrange\n<0001> <0003> <D83DDFFF>\nendbfrange\nendcmap\n"
      )
      val carryParsed = PdfFont.parseToUnicodeCMap carryCmap
      val () = check ("beginbfrange carries across UTF-16BE surrogate pair boundary 0xDFFF -> 0xDC00",
                      carryParsed = [
                        (1, [0x1F7FF]), (2, [0x1F800]), (3, [0x1F801])
                      ])

      (* 2. Cumulative beginbfrange DoS bomb & 4-byte overflow values bounded to <= 65536 *)
      val bombRanges =
        String.concat (List.tabulate (30, fn i =>
          let
            val lo = i * 4096
            val hi = lo + 4095
            fun hex6 n =
              let
                fun d sh =
                  let val v = Word.toInt (Word.andb (Word.>> (Word.fromInt n, sh), 0wxF))
                  in if v < 10 then Char.chr (0x30 + v) else Char.chr (0x41 + v - 10) end
              in CharVector.fromList [d 0w20, d 0w16, d 0w12, d 0w8, d 0w4, d 0w0] end
          in
            "<" ^ hex6 lo ^ "> <" ^ hex6 hi ^ "> <0041>\n"
          end))
      val bombCmap = Byte.stringToBytes (
        "begincmap\n"
        ^ "31 beginbfrange\n"
        ^ bombRanges
        ^ "<00000000> <FFFFFFFF> <0041>\n"
        ^ "endbfrange\nendcmap\n"
      )
      val bombParsed = PdfFont.parseToUnicodeCMap bombCmap
      val () = check ("multi-range CMap bomb capped at <= 65536 entries without Overflow",
                      List.length bombParsed <= 65536 andalso List.length bombParsed > 0)
    in () end

  val tests =
    Test.describe "pdf/fonts"
      [Test.it "standard14-metrics-and-winansi" testStandard14,
       Test.it "tounicode-cmap-chunking-and-ranges" testToUnicodeCMapRoundTripAndRanges,
       Test.it "truetype-subset-kerning-and-unicode" testTrueTypeSubsetAndKerning,
       Test.it "cff-subset-and-unicode" testCffSubsetEmbedding,
       Test.it "cmap-surrogate-carry-and-range-bomb" testCmapSurrogateCarryAndRangeBomb]
end

structure PdfFontsTestsMain =
  Main (struct val name = "pdf/fonts" val tests = PdfFontsTests.tests end)
val () = PdfFontsTestsMain.main ()
