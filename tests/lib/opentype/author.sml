(* libraries: test/unit unicode compress geom2d *)
(* OpenType M4 tests: from-scratch authoring (createTrueType, createCff) and
   glyph replacement (replaceGlyph) across lines, quadratics, cubics, elliptical arcs,
   auto-.notdef prepend, custom UPM FontMatrix, post names, and BMP + astral cmap. *)
structure OpenTypeAuthorTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) = Real.abs (a - b) <= eps

  val cubicContour = [
    Geom2d.SegCubic (Geom2d.pt (0.0, 0.0), Geom2d.pt (0.0, 400.0),
                     Geom2d.pt (400.0, 400.0), Geom2d.pt (400.0, 0.0)),
    Geom2d.SegLine (Geom2d.pt (400.0, 0.0), Geom2d.pt (0.0, 0.0))
  ]

  val quadContour = [
    Geom2d.SegQuad (Geom2d.pt (50.0, 0.0), Geom2d.pt (250.0, 600.0), Geom2d.pt (450.0, 0.0)),
    Geom2d.SegLine (Geom2d.pt (450.0, 0.0), Geom2d.pt (50.0, 0.0))
  ]

  val arcContour = [
    Geom2d.SegArc {from = Geom2d.pt (100.0, 200.0), rx = 100.0, ry = 100.0,
                   xAxisRotationDeg = 0.0, largeArc = false, sweep = true,
                   to = Geom2d.pt (300.0, 200.0)},
    Geom2d.SegArc {from = Geom2d.pt (300.0, 200.0), rx = 100.0, ry = 100.0,
                   xAxisRotationDeg = 0.0, largeArc = false, sweep = true,
                   to = Geom2d.pt (100.0, 200.0)}
  ]

  fun testCreateTrueType () =
    let
      val spec : OpenTypeOutline.font_spec = {
        familyName = "RuneAuthorTT",
        styleName = "Regular",
        postScriptName = "RuneAuthorTT-Regular",
        unitsPerEm = 1000,
        ascender = 800,
        descender = ~200,
        lineGap = 50,
        glyphs = [
          {name = "A", codepoints = [65], advanceWidth = 500, lsb = 0, contours = [cubicContour]},
          {name = "B", codepoints = [66, 0x1F600], advanceWidth = 500, lsb = 50, contours = [quadContour]},
          {name = "circleGlyph", codepoints = [67], advanceWidth = 400, lsb = 100, contours = [arcContour]}
        ]
      }
      val f = OpenTypeOutline.createTrueType spec
      val bytes = OpenType.toBytes f
      val () = check ("createTrueType flavor", OpenType.flavor f = OpenType.TrueType)
      val () = check ("createTrueType verifyChecksums", OpenType.verifyChecksums bytes)
      val () = check ("auto-prepended .notdef gives 4 glyphs", OpenType.glyphCount f = 4)
      val () = check ("post v2.0 glyph names preserved",
                      OpenType.glyphName (f, 0) = SOME ".notdef"
                      andalso OpenType.glyphName (f, 1) = SOME "A"
                      andalso OpenType.glyphName (f, 3) = SOME "circleGlyph")
      val () = check ("BMP and astral cmap lookup",
                      OpenType.glyphId (f, 65) = SOME 1
                      andalso OpenType.glyphId (f, 66) = SOME 2
                      andalso OpenType.glyphId (f, 0x1F600) = SOME 2
                      andalso OpenType.glyphId (f, 67) = SOME 3)

      (* Cubic contour maxY = 300.0 (cubic (0,0)-(0,400)-(400,400)-(400,0) at t=0.5 has y=300) *)
      val oA = OpenTypeOutline.glyphOutline (f, 1)
      val () = check ("cubic subdivided to TrueType bbox ~ [0,400]x[0,300]",
                      case #bbox oA of
                        Geom2d.Box b => approx (2.0, #minX b, 0.0) andalso approx (2.0, #maxX b, 400.0)
                                        andalso approx (2.0, #minY b, 0.0) andalso approx (2.0, #maxY b, 300.0)
                      | _ => false)

      (* Quad contour exact bbox [50,450]x[0,300] *)
      val oB = OpenTypeOutline.glyphOutline (f, 2)
      val () = check ("quad contour exact TrueType bbox [50,450]x[0,300]",
                      case #bbox oB of
                        Geom2d.Box b => approx (1.0e~4, #minX b, 50.0) andalso approx (1.0e~4, #maxX b, 450.0)
                                        andalso approx (1.0e~4, #minY b, 0.0) andalso approx (1.0e~4, #maxY b, 300.0)
                      | _ => false)

      (* Circle arc center (200,200) r=100 -> bbox [100,300]x[100,300] *)
      val oC = OpenTypeOutline.glyphOutline (f, 3)
      val () = check ("arc contour TrueType bbox ~ [100,300]x[100,300]",
                      case #bbox oC of
                        Geom2d.Box b => approx (2.0, #minX b, 100.0) andalso approx (2.0, #maxX b, 300.0)
                                        andalso approx (2.0, #minY b, 100.0) andalso approx (2.0, #maxY b, 300.0)
                      | _ => false)
    in
      ()
    end

  fun testCreateCffAndReplaceGlyph () =
    let
      val spec : OpenTypeOutline.font_spec = {
        familyName = "RuneAuthorCFF",
        styleName = "Bold",
        postScriptName = "RuneAuthorCFF-Bold",
        unitsPerEm = 2048,
        ascender = 1600,
        descender = ~400,
        lineGap = 0,
        glyphs = [
          {name = ".notdef", codepoints = [], advanceWidth = 1000, lsb = 0, contours = []},
          {name = "A", codepoints = [65], advanceWidth = 500, lsb = 0, contours = [cubicContour]},
          {name = "B", codepoints = [66], advanceWidth = 500, lsb = 50, contours = [quadContour]},
          {name = "O", codepoints = [79], advanceWidth = 400, lsb = 100, contours = [arcContour]}
        ]
      }
      val f = OpenTypeOutline.createCff spec
      val bytes = OpenType.toBytes f
      val () = check ("createCff flavor = Cff", OpenType.flavor f = OpenType.Cff)
      val () = check ("createCff verifyChecksums", OpenType.verifyChecksums bytes)
      val () = check ("explicit .notdef not duplicated (4 glyphs)", OpenType.glyphCount f = 4)
      val () = check ("createCff post v3.0 returns NONE", OpenType.glyphName (f, 1) = NONE)

      val oA = OpenTypeOutline.glyphOutline (f, 1)
      val () = check ("CFF cubic exact bbox [0,400]x[0,300]",
                      case #bbox oA of
                        Geom2d.Box b => approx (0.01, #minX b, 0.0) andalso approx (0.01, #maxX b, 400.0)
                                        andalso approx (0.01, #minY b, 0.0) andalso approx (0.01, #maxY b, 300.0)
                      | _ => false)
      val oB = OpenTypeOutline.glyphOutline (f, 2)
      val () = check ("CFF elevated quad exact bbox [50,450]x[0,300]",
                      case #bbox oB of
                        Geom2d.Box b => approx (0.05, #minX b, 50.0) andalso approx (0.05, #maxX b, 450.0)
                                        andalso approx (0.05, #minY b, 0.0) andalso approx (0.05, #maxY b, 300.0)
                      | _ => false)
      val oO = OpenTypeOutline.glyphOutline (f, 3)
      val () = check ("CFF arc circle bbox ~ [100,300]x[100,300]",
                      case #bbox oO of
                        Geom2d.Box b => approx (0.5, #minX b, 100.0) andalso approx (0.5, #maxX b, 300.0)
                                        andalso approx (0.5, #minY b, 100.0) andalso approx (0.5, #maxY b, 300.0)
                      | _ => false)

      (* replaceGlyph on BOTH TrueType and CFF *)
      val newRect = [
        Geom2d.SegLine (Geom2d.pt (10.0, 20.0), Geom2d.pt (310.0, 20.0)),
        Geom2d.SegLine (Geom2d.pt (310.0, 20.0), Geom2d.pt (310.0, 520.0)),
        Geom2d.SegLine (Geom2d.pt (310.0, 520.0), Geom2d.pt (10.0, 520.0)),
        Geom2d.SegLine (Geom2d.pt (10.0, 520.0), Geom2d.pt (10.0, 20.0))
      ]
      val fCffRep = OpenTypeOutline.replaceGlyph (f, 1, {advanceWidth = 777, lsb = 10, contours = [newRect]})
      val () = check ("replaceGlyph CFF checksum-valid", OpenType.verifyChecksums (OpenType.toBytes fCffRep))
      val rA = OpenTypeOutline.glyphOutline (fCffRep, 1)
      val () = check ("replaceGlyph CFF updated metrics & bbox",
                      #advanceWidth rA = 777 andalso #lsb rA = 10 andalso
                      (case #bbox rA of
                         Geom2d.Box b => approx (0.01, #minX b, 10.0) andalso approx (0.01, #maxX b, 310.0)
                                         andalso approx (0.01, #minY b, 20.0) andalso approx (0.01, #maxY b, 520.0)
                       | _ => false))
      val () = check ("replaceGlyph CFF leaves GID 2 untouched",
                      case #bbox (OpenTypeOutline.glyphOutline (fCffRep, 2)) of
                        Geom2d.Box b => approx (0.05, #maxX b, 450.0)
                      | _ => false)

      val fTT = OpenTypeOutline.createTrueType spec
      val fTTRep = OpenTypeOutline.replaceGlyph (fTT, 2, {advanceWidth = 888, lsb = 10, contours = [newRect]})
      val () = check ("replaceGlyph TrueType checksum-valid", OpenType.verifyChecksums (OpenType.toBytes fTTRep))
      val rB = OpenTypeOutline.glyphOutline (fTTRep, 2)
      val () = check ("replaceGlyph TrueType updated metrics & bbox",
                      #advanceWidth rB = 888 andalso #lsb rB = 10 andalso
                      (case #bbox rB of
                         Geom2d.Box b => approx (1.0e~4, #minX b, 10.0) andalso approx (1.0e~4, #maxX b, 310.0)
                                         andalso approx (1.0e~4, #minY b, 20.0) andalso approx (1.0e~4, #maxY b, 520.0)
                       | _ => false))
    in
      ()
    end

  val tests =
    Test.describe "opentype/author"
      [Test.it "create-truetype-curves-and-arcs" testCreateTrueType,
       Test.it "create-cff-and-replace-glyph" testCreateCffAndReplaceGlyph]
end

structure OpenTypeAuthorTestsMain =
  Main (struct val name = "opentype/author" val tests = OpenTypeAuthorTests.tests end)
val () = OpenTypeAuthorTestsMain.main ()
