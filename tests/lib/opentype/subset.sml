(* libraries: test/unit unicode compress geom2d *)
(* OpenType M5 tests: OpenTypeSubset for TrueType (incl. transitive composite
   closure and hinting drop) and CFF, under both retainGids = false (compact)
   and retainGids = true (PDF /CIDToGIDMap /Identity compatible). *)
structure OpenTypeSubsetTests =
struct
  val check = Expect.that

  fun u16 n =
    let val w = Word.andb (Word.fromInt n, 0wxFFFF)
    in [Word8.fromInt (Word.toInt (Word.>> (w, 0w8))),
        Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF)))] end
  fun approx (eps, a, b) = Real.abs (a - b) <= eps
  fun pad4 (bs : Word8.word list) : Word8.word list =
    let val r = List.length bs mod 4 in if r = 0 then bs else bs @ List.tabulate (4 - r, fn _ => 0w0 : Word8.word) end

  fun rectContour (x0, y0, x1, y1) =
    [Geom2d.SegLine (Geom2d.pt (x0, y0), Geom2d.pt (x1, y0)),
     Geom2d.SegLine (Geom2d.pt (x1, y0), Geom2d.pt (x1, y1)),
     Geom2d.SegLine (Geom2d.pt (x1, y1), Geom2d.pt (x0, y1)),
     Geom2d.SegLine (Geom2d.pt (x0, y1), Geom2d.pt (x0, y0))]

  fun rawSimpleSquare (x0, y0, x1, y1, instrLen) =
    let
      val pts = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]
      fun enc ([], _, _, xa, ya) = (List.concat (List.rev xa), List.concat (List.rev ya))
        | enc ((x, y) :: r, px, py, xa, ya) = enc (r, x, y, u16 (x - px) :: xa, u16 (y - py) :: ya)
      val (xs, ys) = enc (pts, 0, 0, [], [])
      val instrs = List.tabulate (instrLen, fn _ => 0wx2D)
    in
      List.concat [
        u16 1, u16 x0, u16 y0, u16 x1, u16 y1,
        u16 3, u16 instrLen, instrs,
        [0w1, 0w1, 0w1, 0w1], xs, ys
      ]
    end

  fun patchU16 (v, off, n) =
    let val bs = u16 n
    in Word8Vector.tabulate (Word8Vector.length v, fn i =>
         if i = off then List.nth (bs, 0)
         else if i = off + 1 then List.nth (bs, 1)
         else Word8Vector.sub (v, i)) end

  (* Build a 6-glyph TrueType font with hinting tables AND a 2-level composite chain:
     GID 0: .notdef
     GID 1 ('A'): simple [0,100]x[0,200] with 4 bytes of hinting instructions
     GID 2 ('B'): simple [0,80]x[0,80] (unused when subsetting 'E')
     GID 3 ('C'): simple [0,40]x[300,350] (diacritic)
     GID 4 ('D'): composite -> GID 1 (0,0) + GID 3 (30,0)
     GID 5 ('E'): composite -> GID 4 (100,0)  (2-level transitive composite: 5 -> 4 -> {1, 3}!) *)
  fun makeCompositeHintedTT () : OpenType.font =
    let
      val base = OpenTypeOutline.createTrueType {
        familyName = "CompSub", styleName = "Regular", postScriptName = "CompSub-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = [
          {name = "A", codepoints = [65], advanceWidth = 500, lsb = 0, contours = []},
          {name = "B", codepoints = [66], advanceWidth = 510, lsb = 0, contours = []},
          {name = "C", codepoints = [67], advanceWidth = 520, lsb = 0, contours = []},
          {name = "D", codepoints = [68], advanceWidth = 530, lsb = 0, contours = []},
          {name = "E", codepoints = [69], advanceWidth = 540, lsb = 15, contours = []}
        ]
      }
      val g0 = rawSimpleSquare (50, 0, 450, 700, 0)
      val g1 = rawSimpleSquare (0, 0, 100, 200, 4)
      val g2 = rawSimpleSquare (0, 0, 80, 80, 0)
      val g3 = rawSimpleSquare (0, 300, 40, 350, 0)
      val g4 = List.concat [
        u16 65535, u16 0, u16 0, u16 100, u16 350,
        u16 0x0023, u16 1, u16 0, u16 0,
        u16 0x0003, u16 3, u16 30, u16 0
      ]
      val g5 = List.concat [
        u16 65535, u16 100, u16 0, u16 200, u16 350,
        u16 0x0003, u16 4, u16 100, u16 0
      ]
      fun pack ([], cur, oa, da) = (List.rev (cur :: oa), Word8Vector.fromList (List.concat (List.rev da)))
        | pack (g :: r, cur, oa, da) =
            let val p = pad4 g in pack (r, cur + List.length p, cur :: oa, p :: da) end
      val (offs, glyf) = pack ([g0, g1, g2, g3, g4, g5], 0, [], [])
      val loca = Word8Vector.fromList (List.concat (List.map (fn o' => u16 (o' div 2)) offs))
      val head = patchU16 (Option.valOf (OpenType.rawTable (base, "head")), 50, 0)
      val dummyHint = Word8Vector.fromList [0w1, 0w2, 0w3, 0w4]
      val f1 = OpenType.withRawTable (base, "head", head)
      val f2 = OpenType.withRawTable (f1, "loca", loca)
      val f3 = OpenType.withRawTable (f2, "glyf", glyf)
      val f4 = OpenType.withRawTable (f3, "fpgm", dummyHint)
      val f5 = OpenType.withRawTable (f4, "prep", dummyHint)
      val f6 = OpenType.withRawTable (f5, "cvt ", dummyHint)
      val f7 = OpenType.withRawTable (f6, "hdmx", dummyHint)
      val f8 = OpenType.withRawTable (f7, "LTSH", dummyHint)
      val f9 = OpenType.withRawTable (f8, "VDMX", dummyHint)
    in
      OpenType.parse (OpenType.toBytes f9)
    end

  fun testTrueTypeSubsetting () =
    let
      val orig = makeCompositeHintedTT ()
      val origOutlineE = OpenTypeOutline.glyphOutline (orig, 5)

      (* 1. Compact subsetting by codepoint 'E' (69): must transitively retain {0, 1, 3, 4, 5}, drop 2! *)
      val resCompact = OpenTypeSubset.subsetByCodepoints {retainGids = false, dropHinting = true} (orig, [69])
      val subC = #font resCompact
      val () = check ("compact subset checksum-valid", OpenType.verifyChecksums (#bytes resCompact))
      val () = check ("transitive composite closure retained {0,1,3,4,5}",
                      #retainedGids resCompact = Vector.fromList [0, 1, 3, 4, 5])
      val () = check ("compact oldToNewGid maps (0->0,1->1,3->2,4->3,5->4)",
                      #oldToNewGid resCompact = [(0, 0), (1, 1), (3, 2), (4, 3), (5, 4)])
      val () = check ("compact glyphCount = 5", OpenType.glyphCount subC = 5)
      val () = check ("compact cmap maps 'E' -> 4 and 'B' -> NONE",
                      OpenType.glyphId (subC, 69) = SOME 4 andalso OpenType.glyphId (subC, 66) = NONE)
      val () = check ("dropHinting removes fpgm/prep/cvt/hdmx/LTSH/VDMX",
                      List.all (fn t => OpenType.rawTable (subC, t) = NONE)
                               ["fpgm", "prep", "cvt ", "hdmx", "LTSH", "VDMX"])
      val subOutlineE = OpenTypeOutline.glyphOutline (subC, 4)
      val () = check ("compact remapped composite 'E' reproduces exact outline bbox [100,200]x[0,350]",
                      #advanceWidth subOutlineE = 540 andalso #lsb subOutlineE = 15 andalso
                      (case (#bbox origOutlineE, #bbox subOutlineE) of
                         (Geom2d.Box a, Geom2d.Box b) =>
                           approx (1.0e~4, #minX a, #minX b) andalso approx (1.0e~4, #maxX a, #maxX b)
                           andalso approx (1.0e~4, #minY a, #minY b) andalso approx (1.0e~4, #maxY a, #maxY b)
                       | _ => false))

      (* 2. retainGids = true: keeps GIDs 0..5 with GID 2 empty *)
      val resRetain = OpenTypeSubset.subsetByCodepoints {retainGids = true, dropHinting = false} (orig, [69])
      val subR = #font resRetain
      val () = check ("retainGids subset checksum-valid", OpenType.verifyChecksums (#bytes resRetain))
      val () = check ("retainGids glyphCount = 6 (0..maxRetainedGid)", OpenType.glyphCount subR = 6)
      val () = check ("retainGids oldToNewGid is identity on retained set",
                      #oldToNewGid resRetain = [(0, 0), (1, 1), (3, 3), (4, 4), (5, 5)])
      val () = check ("retainGids unused slot GID 2 has empty outline",
                      List.null (#contours (OpenTypeOutline.glyphOutline (subR, 2))))
      val () = check ("retainGids keeps 'E' at original GID 5 with exact bbox",
                      OpenType.glyphId (subR, 69) = SOME 5 andalso
                      (case #bbox (OpenTypeOutline.glyphOutline (subR, 5)) of
                         Geom2d.Box b => approx (1.0e~4, #minX b, 100.0) andalso approx (1.0e~4, #maxY b, 350.0)
                       | _ => false))
      val () = check ("dropHinting=false keeps fpgm/prep/cvt ",
                      Option.isSome (OpenType.rawTable (subR, "fpgm"))
                      andalso Option.isSome (OpenType.rawTable (subR, "prep"))
                      andalso Option.isSome (OpenType.rawTable (subR, "cvt ")))

      (* 3. Empty request always retains GID 0 (.notdef) *)
      val resEmpty = OpenTypeSubset.subsetByGlyphIds OpenTypeSubset.defaultOptions (orig, [])
      val () = check ("empty subset retains .notdef (GID 0)",
                      #retainedGids resEmpty = Vector.fromList [0]
                      andalso OpenType.glyphCount (#font resEmpty) = 1
                      andalso OpenType.verifyChecksums (#bytes resEmpty))
    in
      ()
    end

  fun testCffSubsetting () =
    let
      val cffOrig = OpenTypeOutline.createCff {
        familyName = "CffSub", styleName = "Regular", postScriptName = "CffSub-Regular",
        unitsPerEm = 1000, ascender = 800, descender = ~200, lineGap = 0,
        glyphs = [
          {name = "A", codepoints = [65], advanceWidth = 500, lsb = 10, contours = [rectContour (10.0, 0.0, 490.0, 700.0)]},
          {name = "B", codepoints = [66], advanceWidth = 550, lsb = 20, contours = [rectContour (20.0, 0.0, 520.0, 650.0)]},
          {name = "C", codepoints = [67], advanceWidth = 600, lsb = 30, contours = [rectContour (30.0, 50.0, 570.0, 600.0)]}
        ]
      }
      val rCompact = OpenTypeSubset.subsetByCodepoints {retainGids = false, dropHinting = true} (cffOrig, [67])
      val sc = #font rCompact
      val () = check ("CFF compact subset flavor = Cff & checksum-valid",
                      OpenType.flavor sc = OpenType.Cff andalso OpenType.verifyChecksums (#bytes rCompact))
      val () = check ("CFF compact glyphCount = 2, 'C' -> GID 1",
                      OpenType.glyphCount sc = 2 andalso OpenType.glyphId (sc, 67) = SOME 1
                      andalso OpenType.glyphId (sc, 65) = NONE)
      val oc = OpenTypeOutline.glyphOutline (sc, 1)
      val () = check ("CFF compact outline & metric preserved",
                      #advanceWidth oc = 600 andalso #lsb oc = 30 andalso
                      (case #bbox oc of
                         Geom2d.Box b => approx (0.01, #minX b, 30.0) andalso approx (0.01, #maxX b, 570.0)
                                         andalso approx (0.01, #minY b, 50.0) andalso approx (0.01, #maxY b, 600.0)
                       | _ => false))

      val rRetain = OpenTypeSubset.subsetByGlyphIds {retainGids = true, dropHinting = true} (cffOrig, [3])
      val sr = #font rRetain
      val () = check ("CFF retainGids keeps GID 3 at slot 3 (count=4), empty slots 1 & 2",
                      OpenType.glyphCount sr = 4
                      andalso OpenType.verifyChecksums (#bytes rRetain)
                      andalso List.null (#contours (OpenTypeOutline.glyphOutline (sr, 1)))
                      andalso List.null (#contours (OpenTypeOutline.glyphOutline (sr, 2)))
                      andalso List.length (#contours (OpenTypeOutline.glyphOutline (sr, 3))) = 1)
    in
      ()
    end

  val tests =
    Test.describe "opentype/subset"
      [Test.it "truetype-composite-closure-compact-and-retain-gids" testTrueTypeSubsetting,
       Test.it "cff-compact-and-retain-gids" testCffSubsetting]
end

structure OpenTypeSubsetTestsMain =
  Main (struct val name = "opentype/subset" val tests = OpenTypeSubsetTests.tests end)
val () = OpenTypeSubsetTestsMain.main ()
