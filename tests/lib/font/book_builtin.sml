(* libraries: test/unit unicode color geom2d opentype icc image font *)
(* FontBook unit tests: pure-SML embedded text+math OpenType font validation,
   MATH table integrity, CSS Fonts Level 4 resolution, optical-size matching on
   Latin Modern (5..17 pt), typeface pairs (latinModernPair, dejaVuPair),
   x-height scaling (Scale=MatchLowercase), and codepoint fallback cascade. *)
structure FontBookTests =
struct
  val check = Expect.that

  fun testEmbeddedBuiltinFont () =
    let
      val book = FontBook.default ()
      val f = FontBook.resolve (book, FontBook.defaultQuery)
      val bytes = OpenType.toBytes f
      val m = OpenType.metrics f
      val fs = FontBook.faces book
    in
      check ("default book has 1 face", List.length fs = 1);
      check ("embedded font has MATH table", #hasMathTable (List.hd fs));
      check ("embedded font sfnt checksums valid", OpenType.verifyChecksums bytes);
      check ("embedded font UPM = 1000", #unitsPerEm m = 1000);
      check ("embedded font xHeight > 400",
             case #xHeight m of SOME xh => xh >= 400 | NONE => false);
      (* Printable ASCII 0x20..0x7E all present *)
      check ("all printable ASCII 0x20..0x7E mapped",
             List.all (fn i => Option.isSome (OpenType.glyphId (f, 0x20 + i)))
                      (List.tabulate (95, fn i => i)));
      (* Non-space ASCII glyphs have non-empty outlines and positive advance *)
      check ("non-space ASCII glyphs have outlines",
             List.all (fn i =>
               let
                 val cp = 0x21 + i
                 val gid = Option.valOf (OpenType.glyphId (f, cp))
                 val hm = OpenType.horizontalMetric (f, gid)
                 val out = OpenTypeOutline.glyphOutline (f, gid)
               in
                 #advanceWidth hm > 0 andalso not (List.null (#contours out))
               end) (List.tabulate (94, fn i => i)));
      (* Key Latin-1, math symbols, Greek, extensible delimiters, Math Italics *)
      let
        val requiredCps = [
          0x00C4, 0x00E9, 0x00F6, 0x00FC, 0x00DF,
          0x2212, 0x00B1, 0x00D7, 0x00F7, 0x2264, 0x2265, 0x2260, 0x2248,
          0x221E, 0x2202, 0x2207, 0x2208, 0x22C5, 0x2211, 0x220F, 0x222B, 0x221A,
          0x0391, 0x0394, 0x03A0, 0x03A3, 0x03A9,
          0x03B1, 0x03B2, 0x03B3, 0x03B4, 0x03C0, 0x03C3, 0x03C9,
          0x27E8, 0x27E9, 0x230A, 0x230B, 0x2308, 0x2309,
          0x1D434, 0x1D44D, 0x1D44E, 0x1D467, 0x210E
        ]
      in
        check ("all required math, Greek, and Math Italic codepoints mapped",
               List.all (fn cp => Option.isSome (OpenType.glyphId (f, cp))) requiredCps)
      end;
      (* Embedded font binary MATH table header valid (version 1.0) *)
      case OpenType.rawTable (f, "MATH") of
        NONE => check ("embedded MATH table exists", false)
      | SOME mv =>
          check ("embedded MATH table >= 224 bytes and version 1.0",
                 Word8Vector.length mv >= 224
                 andalso Word8Vector.sub (mv, 0) = 0w0
                 andalso Word8Vector.sub (mv, 1) = 0w1)
    end

  fun testCustomFontAndFallback () =
    let
      val rect = [
        Geom2d.SegLine (Geom2d.pt (50.0, 0.0), Geom2d.pt (50.0, 600.0)),
        Geom2d.SegLine (Geom2d.pt (50.0, 600.0), Geom2d.pt (450.0, 600.0)),
        Geom2d.SegLine (Geom2d.pt (450.0, 600.0), Geom2d.pt (450.0, 0.0)),
        Geom2d.SegLine (Geom2d.pt (450.0, 0.0), Geom2d.pt (50.0, 0.0))
      ]
      val custom = OpenTypeOutline.createTrueType {
        familyName = "CustomFallbackTest",
        styleName = "Bold",
        postScriptName = "CustomFallbackTest-Bold",
        unitsPerEm = 1000,
        ascender = 800,
        descender = ~200,
        lineGap = 0,
        glyphs = [{name = "uni2603", codepoints = [0x2603], advanceWidth = 500, lsb = 50, contours = [rect]}]
      }
      val b0 = FontBook.default ()
      val b1 = FontBook.addFontBytes (b0, OpenType.toBytes custom)
      val qCustom : FontBook.query = {
        families = ["CustomFallbackTest"],
        weight = 700,
        slant = FontBook.Upright,
        stretch = FontBook.NormalStretch,
        monospace = false
      }
      val resolved = FontBook.resolve (b1, qCustom)
      val fb = FontBook.resolveForCodepoint (b1, FontBook.defaultQuery, 0x2603)
    in
      check ("addFontBytes increases face count", List.length (FontBook.faces b1) = 2);
      check ("resolve finds custom family", OpenType.familyName resolved = SOME "CustomFallbackTest");
      check ("resolveForCodepoint cascades to face covering U+2603",
             OpenType.familyName fb = SOME "CustomFallbackTest"
             andalso Option.isSome (OpenType.glyphId (fb, 0x2603)))
    end

  fun testSystemOpticalSizesAndPairs () =
    let
      val hasLm =
        OS.FileSys.access ("/usr/share/texmf/fonts/opentype/public/lm/lmroman10-regular.otf",
                           [OS.FileSys.A_READ])
        handle OS.SysErr _ => false
    in
      if not hasLm then
        check ("host Latin Modern fonts absent (skipped)", true)
      else
        let
          val book = FontBook.withSystemFonts ()
          val fs = FontBook.faces book
          val lmQ = #prose FontBook.latinModernPair
          val f7 = FontBook.resolveOptical (book, lmQ, 7.0)
          val f10 = FontBook.resolveOptical (book, lmQ, 10.0)
          val f12 = FontBook.resolveOptical (book, lmQ, 12.0)
          val f17 = FontBook.resolveOptical (book, lmQ, 17.0)
          val lmMath = FontBook.resolveMath (book, FontBook.latinModernPair, 10.0)
          val dvMath = FontBook.resolveMath (book, FontBook.dejaVuPair, 10.0)
          (* Cross-family mismatch: LM Roman (x-height ~0.431) paired with DejaVu Math (~0.519) *)
          val crossPair : FontBook.typeface_pair = {
            prose = lmQ,
            mathFamily = "DejaVu Math TeX Gyre",
            scaleMathToExHeight = true
          }
          val crossMath = FontBook.resolveMath (book, crossPair, 10.0)
          val unscaledPair : FontBook.typeface_pair = {
            prose = lmQ,
            mathFamily = "DejaVu Math TeX Gyre",
            scaleMathToExHeight = false
          }
          val unscaledMath = FontBook.resolveMath (book, unscaledPair, 10.0)
        in
          check ("withSystemFonts discovers >= 50 faces", List.length fs >= 50);
          check ("resolveOptical 7pt selects LMRoman7-Regular",
                 OpenType.postScriptName f7 = SOME "LMRoman7-Regular");
          check ("resolveOptical 10pt selects LMRoman10-Regular",
                 OpenType.postScriptName f10 = SOME "LMRoman10-Regular");
          check ("resolveOptical 12pt selects LMRoman12-Regular",
                 OpenType.postScriptName f12 = SOME "LMRoman12-Regular");
          check ("resolveOptical 17pt selects LMRoman17-Regular",
                 OpenType.postScriptName f17 = SOME "LMRoman17-Regular");
          check ("latinModernPair resolves Latin Modern Math with 1:1 x-height scale",
                 OpenType.familyName (#font lmMath) = SOME "Latin Modern Math"
                 andalso Real.abs (#effectiveSizePt lmMath - 10.0) < 0.05);
          check ("dejaVuPair resolves DejaVu Math TeX Gyre",
                 OpenType.familyName (#font dvMath) = SOME "DejaVu Math TeX Gyre"
                 andalso #effectiveSizePt dvMath > 8.0 andalso #effectiveSizePt dvMath < 12.0);
          check ("scaleMathToExHeight shrinks DejaVu Math (ex=0.519) to match LM Roman (ex=0.431)",
                 #effectiveSizePt crossMath < 8.6 andalso #effectiveSizePt crossMath > 8.0);
          check ("scaleMathToExHeight=false preserves exact 10.0 pt",
                 Real.abs (#effectiveSizePt unscaledMath - 10.0) < 1.0e~9);
          check ("mathFont returns font with MATH table",
                 Option.isSome (OpenType.rawTable (FontBook.mathFont book, "MATH")))
        end
    end

  val tests =
    Test.describe "font/book_builtin"
      [Test.it "embedded-builtin-font" testEmbeddedBuiltinFont,
       Test.it "custom-font-and-fallback" testCustomFontAndFallback,
       Test.it "system-optical-sizes-and-pairs" testSystemOpticalSizesAndPairs]
end

structure FontBookTestsMain =
  Main (struct val name = "font/book_builtin" val tests = FontBookTests.tests end)
val () = FontBookTestsMain.main ()
