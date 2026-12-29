(* libraries: test/unit geom2d math/float gis *)
(* Unit tests for GeoValid validity checks, makeValid, simplification, and segmentize (docs/plans/lib/gis.md, M4). *)
structure GisValidTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure T = GeoTopo
  structure V = GeoValid

  fun approx (a, b, eps) = Real.abs (a - b) <= eps
  fun isGisErr code (E.GisError {code = c, ...}) = c = code
    | isGisErr _ _ = false

  fun wkt s = Wkt.fromString s

  fun testValidityCategories () =
    let
      val validSq = wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0))"
      val validHoleTouchOne = wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (5 0, 7 3, 3 3, 5 0))"
      val validMpTouchOne = wkt "MULTIPOLYGON (((0 0, 2 0, 2 2, 0 2, 0 0)), ((2 2, 4 2, 4 4, 2 4, 2 2)))"
      val validIslandInHole = wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (2 2, 2 8, 8 8, 8 2, 2 2))"
      val validMpIsland =
        G.multiPolygon (Vector.fromList [
          {exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (10.0, 0.0), G.xy (10.0, 10.0), G.xy (0.0, 10.0), G.xy (0.0, 0.0)],
           holes = Vector.fromList [Vector.fromList [G.xy (2.0, 2.0), G.xy (2.0, 8.0), G.xy (8.0, 8.0), G.xy (8.0, 2.0), G.xy (2.0, 2.0)]]},
          {exterior = Vector.fromList [G.xy (4.0, 4.0), G.xy (6.0, 4.0), G.xy (6.0, 6.0), G.xy (4.0, 6.0), G.xy (4.0, 4.0)],
           holes = Vector.fromList []}
        ])
      val _ = validIslandInHole

      val nanPt = G.point (G.xy (Real.posInf - Real.posInf, 1.0))
      val onePtLine = G.lineString (Vector.fromList [G.xy (1.0, 2.0)])
      val threePtRing = G.polygon {
        exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (1.0, 0.0), G.xy (0.0, 0.0)],
        holes = Vector.fromList []
      }
      val unclosed = G.polygon {
        exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (2.0, 0.0), G.xy (2.0, 2.0), G.xy (0.0, 2.0)],
        holes = Vector.fromList []
      }
      val repeatedRing = wkt "POLYGON ((0 0, 0 0, 0 0, 0 0))"
      val bowtie = wkt "POLYGON ((0 0, 2 2, 2 0, 0 2, 0 0))"
      val figure8 = wkt "POLYGON ((0 0, 2 0, 1 1, 2 2, 0 2, 1 1, 0 0))"
      val holeCross = wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (5 5, 15 5, 15 8, 5 8, 5 5))"
      val holeOutside = wkt "POLYGON ((0 0, 4 0, 4 4, 0 4, 0 0), (6 6, 8 6, 8 8, 6 8, 6 6))"
      val nestedHoles = wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (1 1, 1 9, 9 9, 9 1, 1 1), (3 3, 3 7, 7 7, 7 3, 3 3))"
      val nestedShells = wkt "MULTIPOLYGON (((0 0, 10 0, 10 10, 0 10, 0 0)), ((2 2, 4 2, 4 4, 2 4, 2 2)))"
      val mpShareEdge = wkt "MULTIPOLYGON (((0 0, 2 0, 2 2, 0 2, 0 0)), ((2 0, 4 0, 4 2, 2 2, 2 0)))"
      val disconnHole = wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (5 0, 8 5, 5 10, 2 5, 5 0))"
      val disconnCycle = wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (5 0, 8 3, 5 5, 2 3, 5 0), (5 5, 8 7, 5 10, 2 7, 5 5))"
    in
      check ("valid simple polygon passes", V.isValid validSq);
      check ("valid polygon with hole touching exterior at 1 vertex passes", V.isValid validHoleTouchOne);
      check ("valid MultiPolygon touching at 1 vertex passes", V.isValid validMpTouchOne);
      check ("valid MultiPolygon with island inside hole passes", V.isValid validMpIsland);
      check ("NonFiniteCoord detected with witness",
        let val d = V.isValidDetail nanPt
        in not (#valid d) andalso #reason d = V.NonFiniteCoord andalso isSome (#witness d) end);
      check ("TooFewPoints for 1-point line and 3-point ring",
        #reason (V.isValidDetail onePtLine) = V.TooFewPoints
        andalso #reason (V.isValidDetail threePtRing) = V.TooFewPoints);
      check ("UnclosedRing detected",
        #reason (V.isValidDetail unclosed) = V.UnclosedRing);
      check ("RepeatedPoint detected on collapsed ring",
        #reason (V.isValidDetail repeatedRing) = V.RepeatedPoint);
      check ("RingSelfIntersection detected on bowtie and figure-8",
        let
          val d1 = V.isValidDetail bowtie
          val d2 = V.isValidDetail figure8
        in
          #reason d1 = V.RingSelfIntersection andalso isSome (#witness d1)
          andalso #reason d2 = V.RingSelfIntersection
        end);
      check ("SelfIntersection on hole crossing and MultiPolygon shared edge",
        #reason (V.isValidDetail holeCross) = V.SelfIntersection
        andalso #reason (V.isValidDetail mpShareEdge) = V.SelfIntersection);
      check ("HoleOutsideShell detected",
        #reason (V.isValidDetail holeOutside) = V.HoleOutsideShell);
      check ("NestedHoles detected",
        #reason (V.isValidDetail nestedHoles) = V.NestedHoles);
      check ("NestedShells detected",
        #reason (V.isValidDetail nestedShells) = V.NestedShells);
      check ("DisconnectedInterior detected for 2-point touch and hole cycle",
        #reason (V.isValidDetail disconnHole) = V.DisconnectedInterior
        andalso #reason (V.isValidDetail disconnCycle) = V.DisconnectedInterior)
    end

  fun testMakeValid () =
    let
      val bowtie = G.withSrid (SOME 4326) (wkt "POLYGON ((0 0, 2 2, 2 0, 0 2, 0 0))")
      val repairedBowtie = V.makeValid bowtie
      val unclosed = G.polygon {
        exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (3.0, 0.0), G.xy (3.0, 2.0), G.xy (0.0, 2.0)],
        holes = Vector.fromList []
      }
      val holeCross = wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (5 5, 15 5, 15 8, 5 8, 5 5))"
      val disconn = wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (5 0, 8 5, 5 10, 2 5, 5 0))"
      val mpOverlap = wkt "MULTIPOLYGON (((0 0, 4 0, 4 4, 0 4, 0 0)), ((2 0, 6 0, 6 4, 2 4, 2 0)))"
    in
      check ("makeValid repairs bowtie into 2 valid triangles of area 2 with SRID",
        V.isValid repairedBowtie andalso #srid repairedBowtie = SOME 4326
        andalso G.partCount repairedBowtie = 2
        andalso approx (T.area repairedBowtie, 2.0, 1.0e~9));
      check ("makeValid repairs unclosed ring",
        V.isValid (V.makeValid unclosed) andalso approx (T.area (V.makeValid unclosed), 6.0, 1.0e~9));
      check ("makeValid repairs crossing hole",
        V.isValid (V.makeValid holeCross) andalso approx (T.area (V.makeValid holeCross), 85.0, 1.0e~9));
      check ("makeValid repairs disconnected interior into 2 valid polygons",
        V.isValid (V.makeValid disconn) andalso G.partCount (V.makeValid disconn) = 2);
      check ("makeValid repairs overlapping MultiPolygon",
        V.isValid (V.makeValid mpOverlap) andalso approx (T.area (V.makeValid mpOverlap), 24.0, 1.0e~9))
    end

  fun testSimplifyAndSegmentize () =
    let
      val lineZM = G.lineString (Vector.fromList [
        G.xyzm (0.0, 0.0, 10.0, 1.0),
        G.xyzm (1.0, 0.05, 20.0, 2.0),
        G.xyzm (2.0, 0.0, 30.0, 3.0)
      ])
      val dp = V.simplifyDouglasPeucker (0.1, lineZM)
      val vw = V.simplifyVisvalingam (0.1, lineZM)
      (* Narrow U-channel polygon where naive DP/VW at huge tolerance would self-intersect,
         but simplifyPreserveTopology keeps it valid. *)
      val narrowU = wkt "POLYGON ((0 0, 10 0, 10 10, 8 10, 8 1, 2 1, 2 10, 0 10, 0 0))"
      val topoSimp = V.simplifyPreserveTopology (50.0, narrowU)
      val seg = V.segmentize (1.0, G.lineString (Vector.fromList [
        G.xyzm (0.0, 0.0, 0.0, 0.0), G.xyzm (3.0, 0.0, 6.0, 30.0)
      ]))
      val segPts = G.toPoints seg
    in
      check ("DP preserves endpoints and Z/M",
        G.coordCount dp = 2 andalso #dim dp = G.XYZM
        andalso (case #z (Vector.sub (G.toPoints dp, 1)) of SOME z => approx (z, 30.0, 1.0e~9) | NONE => false));
      check ("Visvalingam preserves endpoints and Z/M",
        G.coordCount vw = 2 andalso #dim vw = G.XYZM);
      check ("simplifyPreserveTopology preserves validity even at large tolerance",
        V.isValid topoSimp andalso T.area topoSimp > 0.0);
      check ("segmentize subdivides and interpolates Z/M",
        Vector.length segPts = 4
        andalso approx (#x (Vector.sub (segPts, 1)), 1.0, 1.0e~9)
        andalso (case #z (Vector.sub (segPts, 1)) of SOME z => approx (z, 2.0, 1.0e~9) | NONE => false));
      raises ("negative DP tolerance raises InvalidGeometry",
        isGisErr E.InvalidGeometry, fn () => V.simplifyDouglasPeucker (~1.0, lineZM));
      raises ("zero segmentize length raises InvalidGeometry",
        isGisErr E.InvalidGeometry, fn () => V.segmentize (0.0, lineZM))
    end

  fun testValidityAndSimplifyRegressions () =
    let
      val dupClose = wkt "POLYGON ((0 0, 2 0, 2 2, 0 2, 0 0, 0 0))"
      val tinyValid = G.polygon {
        exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (1.0e~10, 0.0), G.xy (0.0, 1.0e~10), G.xy (0.0, 0.0)],
        holes = Vector.fromList []
      }
      val twoHolesSameVertex =
        wkt "POLYGON ((0 0, 10 0, 10 10, 0 10, 0 0), (0 0, 4 1, 4 2, 0 0), (0 0, 2 4, 1 4, 0 0))"
      val mpChordOverlap =
        wkt "MULTIPOLYGON (((0 0, 10 0, 10 10, 0 10, 0 0)), ((0 0, 10 10, 0 100, -10 10, 0 0)))"
      val gcCollinearTrap =
        wkt "GEOMETRYCOLLECTION (LINESTRING (0 0, 5 -0.1, 10 0), LINESTRING (-5 0, 15 0))"
      val gcSimp = V.simplifyPreserveTopology (1.0, gcCollinearTrap)
      val segTiny = V.segmentize (1.0e~300, wkt "LINESTRING (0 0, 1 0)")
    in
      check ("trailing duplicate closing vertex is valid",
        V.isValid dupClose);
      check ("tiny positive-area geographic ring is valid",
        V.isValid tinyValid);
      check ("two holes touching exterior at same single vertex do not disconnect interior",
        V.isValid twoHolesSameVertex);
      check ("MultiPolygon overlapping via chord between shared vertices is invalid",
        not (V.isValid mpChordOverlap));
      check ("simplifyPreserveTopology refuses shortcut creating collinear segment overlap",
        G.coordCount gcSimp = 5);
      check ("segmentize caps tiny maxSegLen cleanly without Overflow",
        G.coordCount segTiny = 65537)
    end

  val tests =
    Test.describe "gis/valid"
      [Test.it "validity-categories" testValidityCategories,
       Test.it "make-valid" testMakeValid,
       Test.it "simplify-and-segmentize" testSimplifyAndSegmentize,
       Test.it "validity-and-simplify-regressions" testValidityAndSimplifyRegressions]
end

structure GisValidMain = Main (struct val name = "gis/valid" val tests = GisValidTests.tests end)
val () = GisValidMain.main ()
