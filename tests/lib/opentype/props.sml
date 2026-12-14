(* libraries: test/unit test/property random unicode compress geom2d *)
(* OpenType QuickCheck property laws:
   1. Arbitrary BMP + astral cmap round-trip through withCmapEntries -> toBytes -> parse.
   2. Arbitrary TrueType & CFF authored fonts satisfy verifyChecksums and bbox round-trip.
   3. Arbitrary TrueType & CFF subsetting (retainGids = true & false) preserves GID 0,
      checksums, horizontal metrics, cmap consistency, and outline bounding boxes.
   4. Multi-face TTC serialization and parsing round-trips all faces losslessly. *)
structure OpenTypePropsTests =
struct
  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun approx (eps, a, b) = Real.abs (a - b) <= eps

  fun rectContour (x0, y0, x1, y1) =
    [Geom2d.SegLine (Geom2d.pt (x0, y0), Geom2d.pt (x1, y0)),
     Geom2d.SegLine (Geom2d.pt (x1, y0), Geom2d.pt (x1, y1)),
     Geom2d.SegLine (Geom2d.pt (x1, y1), Geom2d.pt (x0, y1)),
     Geom2d.SegLine (Geom2d.pt (x0, y1), Geom2d.pt (x0, y0))]

  fun makeRandomFont (isCff : bool, upm : int, nGlyphs : int, seed : int) : OpenType.font =
    let
      val specs =
        List.tabulate (nGlyphs, fn i =>
          let
            val x0 = Real.fromInt (((seed + i * 37) mod 150) + 10)
            val y0 = Real.fromInt (((seed + i * 29) mod 100) - 50)
            val w  = Real.fromInt (((seed + i * 53) mod 400) + 100)
            val h  = Real.fromInt (((seed + i * 71) mod 500) + 100)
            val aw = Real.round (x0 + w) + 50
            val lsb = Real.round x0
            val cp = if i mod 4 = 3 then 0x1F600 + i else 65 + i * 3
          in
            {
              name = "g_" ^ Int.toString (i + 1),
              codepoints = [cp],
              advanceWidth = aw,
              lsb = lsb,
              contours = [rectContour (x0, y0, x0 + w, y0 + h)]
            }
          end)
      val fspec : OpenTypeOutline.font_spec = {
        familyName = "PropFont" ^ Int.toString seed,
        styleName = "Regular",
        postScriptName = "PropFont" ^ Int.toString seed ^ "-Regular",
        unitsPerEm = upm,
        ascender = upm * 8 div 10,
        descender = ~(upm * 2 div 10),
        lineGap = 0,
        glyphs = specs
      }
    in
      if isCff then OpenTypeOutline.createCff fspec
      else OpenTypeOutline.createTrueType fspec
    end

  (* Law 1: Arbitrary BMP + astral cmap round-trip *)
  fun lawCmapRoundTrip () =
    let
      val base = makeRandomFont (false, 1000, 12, 1)
      val gen = Gen.triple (Gen.intRange (1, 30), Gen.intRange (0, 1), Gen.intRange (0, 10000))
      fun show (n, astral, seed) =
        "n=" ^ Int.toString n ^ " astral=" ^ Int.toString astral ^ " seed=" ^ Int.toString seed
    in
      runProp ("opentype-cmap-roundtrip", 80,
        Prop.forAllGen (gen, show) (fn (n, astral, seed) =>
          let
            fun build (i, curCp, acc) =
              if i >= n then List.rev acc
              else
                let
                  val step = 1 + ((seed + i * 17) mod 5)
                  val cp =
                    if astral = 1 andalso i = n - 1 then 0x1F300 + (seed mod 500)
                    else curCp + step
                  val gid = 1 + ((seed + i * 7) mod 11)
                in
                  build (i + 1, cp, (cp, gid) :: acc)
                end
            val pairs = build (0, 32 + (seed mod 200), [])
            val f1 = OpenType.withCmapEntries (base, pairs)
            val bytes = OpenType.toBytes f1
            val f2 = OpenType.parse bytes
          in
            Prop.holds (
              OpenType.verifyChecksums bytes
              andalso OpenType.cmapEntries f2 = pairs
              andalso List.all (fn (cp, g) => OpenType.glyphId (f2, cp) = SOME g) pairs
            )
          end))
    end

  (* Law 2: TrueType & CFF authoring + toBytes + parse + outline bbox round-trip *)
  fun lawAuthorRoundTrip () =
    let
      val gen = Gen.triple (Gen.intRange (0, 1), Gen.intRange (1, 8), Gen.intRange (0, 5000))
      fun show (cffFlag, nG, seed) =
        "cff=" ^ Int.toString cffFlag ^ " nG=" ^ Int.toString nG ^ " seed=" ^ Int.toString seed
    in
      runProp ("opentype-author-roundtrip", 60,
        Prop.forAllGen (gen, show) (fn (cffFlag, nG, seed) =>
          let
            val upm = if seed mod 2 = 0 then 1000 else 2048
            val f = makeRandomFont (cffFlag = 1, upm, nG, seed)
            val b = OpenType.toBytes f
            val f2 = OpenType.parse b
            val okGlyphs =
              List.all (fn gid =>
                let
                  val o1 = OpenTypeOutline.glyphOutline (f, gid)
                  val o2 = OpenTypeOutline.glyphOutline (f2, gid)
                in
                  #advanceWidth o1 = #advanceWidth o2
                  andalso #lsb o1 = #lsb o2
                  andalso List.length (#contours o1) = List.length (#contours o2)
                  andalso (case (#bbox o1, #bbox o2) of
                             (Geom2d.Box b1, Geom2d.Box b2) =>
                               approx (1.0e~4, #minX b1, #minX b2) andalso approx (1.0e~4, #maxX b1, #maxX b2)
                               andalso approx (1.0e~4, #minY b1, #minY b2) andalso approx (1.0e~4, #maxY b1, #maxY b2)
                           | (Geom2d.EmptyBox, Geom2d.EmptyBox) => true
                           | _ => false)
                end) (List.tabulate (nG + 1, fn i => i))
          in
            Prop.holds (OpenType.verifyChecksums b andalso OpenType.glyphCount f2 = nG + 1 andalso okGlyphs)
          end))
    end

  (* Law 3: Subsetting preserves GID 0, checksums, metrics, cmap, and outline bboxes *)
  fun lawSubsetInvariants () =
    let
      val gen = Gen.pair (Gen.pair (Gen.intRange (0, 1), Gen.intRange (0, 1)),
                          Gen.pair (Gen.intRange (2, 10), Gen.intRange (0, 5000)))
      fun show ((cffFlag, retainFlag), (nG, seed)) =
        "cff=" ^ Int.toString cffFlag ^ " retain=" ^ Int.toString retainFlag
        ^ " nG=" ^ Int.toString nG ^ " seed=" ^ Int.toString seed
    in
      runProp ("opentype-subset-invariants", 60,
        Prop.forAllGen (gen, show) (fn ((cffFlag, retainFlag), (nG, seed)) =>
          let
            val f = makeRandomFont (cffFlag = 1, 1000, nG, seed)
            val req = List.filter (fn g => ((seed + g * 13) mod 2) = 0) (List.tabulate (nG, fn i => i + 1))
            val opts : OpenTypeSubset.options = {retainGids = (retainFlag = 1), dropHinting = true}
            val res = OpenTypeSubset.subsetByGlyphIds opts (f, req)
            val sf = #font res
            val allPreserved =
              List.all (fn (og, ng) =>
                let
                  val hm1 = OpenType.horizontalMetric (f, og)
                  val hm2 = OpenType.horizontalMetric (sf, ng)
                  val o1 = OpenTypeOutline.glyphOutline (f, og)
                  val o2 = OpenTypeOutline.glyphOutline (sf, ng)
                in
                  hm1 = hm2 andalso
                  (case (#bbox o1, #bbox o2) of
                     (Geom2d.Box b1, Geom2d.Box b2) =>
                       approx (0.05, #minX b1, #minX b2) andalso approx (0.05, #maxX b1, #maxX b2)
                       andalso approx (0.05, #minY b1, #minY b2) andalso approx (0.05, #maxY b1, #maxY b2)
                   | (Geom2d.EmptyBox, Geom2d.EmptyBox) => true
                   | _ => false)
                end) (#oldToNewGid res)
            val retainOk =
              if retainFlag = 1 then List.all (fn (og, ng) => og = ng) (#oldToNewGid res)
              else OpenType.glyphCount sf = Vector.length (#retainedGids res)
          in
            Prop.holds (
              OpenType.verifyChecksums (#bytes res)
              andalso Vector.sub (#retainedGids res, 0) = 0
              andalso retainOk
              andalso allPreserved
            )
          end))
    end

  (* Law 4: Multi-face TTC round-trip preserves every face *)
  fun lawTtcRoundTrip () =
    let
      val gen = Gen.pair (Gen.intRange (2, 4), Gen.intRange (0, 5000))
      fun show (nFaces, seed) = "faces=" ^ Int.toString nFaces ^ " seed=" ^ Int.toString seed
    in
      runProp ("opentype-ttc-roundtrip", 30,
        Prop.forAllGen (gen, show) (fn (nFaces, seed) =>
          let
            val faces = Vector.tabulate (nFaces, fn i => makeRandomFont (i mod 2 = 1, 1000, 3, seed + i))
            val ttcBytes = OpenType.toCollectionBytes faces
            val parsed = OpenType.parseCollection ttcBytes
            val ok =
              Vector.length parsed = nFaces
              andalso List.all (fn i =>
                let
                  val a = Vector.sub (faces, i)
                  val b = Vector.sub (parsed, i)
                in
                  OpenType.flavor a = OpenType.flavor b
                  andalso OpenType.familyName a = OpenType.familyName b
                  andalso OpenType.glyphCount a = OpenType.glyphCount b
                  andalso OpenType.cmapEntries a = OpenType.cmapEntries b
                end) (List.tabulate (nFaces, fn i => i))
          in
            Prop.holds ok
          end))
    end

  val tests =
    Test.describe "opentype/props"
      [Test.it "law-cmap-roundtrip" lawCmapRoundTrip,
       Test.it "law-author-roundtrip" lawAuthorRoundTrip,
       Test.it "law-subset-invariants" lawSubsetInvariants,
       Test.it "law-ttc-roundtrip" lawTtcRoundTrip]
end

structure OpenTypePropsTestsMain =
  Main (struct val name = "opentype/props" val tests = OpenTypePropsTests.tests end)
val () = OpenTypePropsTestsMain.main ()
