(* libraries: test/unit geom2d gis *)
(* Unit tests for GisError, GisLimits, and GeoGeom (docs/plans/lib/gis.md, M3). *)
structure GisGeomTests =
struct
  val check = Expect.that
  val eq = Expect.eq
  val raises = Expect.raises
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun isGisErr code (E.GisError {code = c, ...}) = c = code
    | isGisErr _ _ = false

  fun testErrorAndLimits () =
    let
      val e = {code = E.InvalidWkt, message = "bad token", detail = SOME "col 4"}
    in
      check ("GisError codeName", E.codeName E.ProjectionDomain = "ProjectionDomain");
      check ("GisError toString with detail", E.toString e = "InvalidWkt: bad token (col 4)");
      check ("GisError exnToString",
        E.exnToString (E.GisError {code = E.InvalidCrs, message = "unknown", detail = NONE}) = "InvalidCrs: unknown");
      raises ("GisError fail", isGisErr E.TopologyError, fn () => E.fail (E.TopologyError, "boom"));
      raises ("GisError failDetail", isGisErr E.FormatError, fn () => E.failDetail (E.FormatError, "bad", "x"));
      check ("GisLimits defaults validate", (L.validate L.defaults; true));
      check ("GisLimits unlimited validate", (L.validate L.unlimited; true));
      check ("GisLimits strict < defaults < unlimited",
        #maxCoords L.strict < #maxCoords L.defaults
        andalso IntInf.< (#maxInputBytes L.strict, #maxInputBytes L.defaults)
        andalso IntInf.< (#maxInputBytes L.defaults, #maxInputBytes L.unlimited)
        andalso IntInf.> (#maxInputBytes L.unlimited, IntInf.<< (IntInf.fromInt 1, 0w31)));
      raises ("GisLimits zero cap rejected with InvalidConfig", isGisErr E.InvalidConfig, fn () =>
        L.validate {
          maxCoords = 0, maxRings = 1, maxParts = 1, maxNestingDepth = 1,
          maxInputBytes = IntInf.fromInt 1, maxGridCells = 1, maxBufferSegments = 1, maxOverlayNodes = 1
        });
      raises ("GisLimits negative maxInputBytes rejected with InvalidConfig", isGisErr E.InvalidConfig, fn () =>
        L.validate {
          maxCoords = 1, maxRings = 1, maxParts = 1, maxNestingDepth = 1,
          maxInputBytes = IntInf.fromInt ~1, maxGridCells = 1, maxBufferSegments = 1, maxOverlayNodes = 1
        });
      raises ("GisLimits negative input bytes rejected with InvalidInput", isGisErr E.InvalidInput, fn () =>
        L.checkInputBytes (L.strict, IntInf.fromInt ~5));
      raises ("GisLimits negative coords rejected with InvalidInput", isGisErr E.InvalidInput, fn () =>
        L.checkCoords (L.strict, ~1));
      raises ("GisLimits negative depth rejected with InvalidInput", isGisErr E.InvalidInput, fn () =>
        L.checkDepth (L.strict, ~1));
      raises ("GisLimits invalid cap in checkCap rejected with InvalidConfig", isGisErr E.InvalidConfig, fn () =>
        L.checkCoords ({
          maxCoords = 0, maxRings = 1, maxParts = 1, maxNestingDepth = 1,
          maxInputBytes = IntInf.fromInt 1, maxGridCells = 1, maxBufferSegments = 1, maxOverlayNodes = 1
        }, 1));
      raises ("GisLimits checkInputBytes", isGisErr E.LimitExceeded, fn () =>
        L.checkInputBytes (L.strict, IntInf.+ (#maxInputBytes L.strict, IntInf.fromInt 1)));
      let
        val hugeCap = IntInf.<< (IntInf.fromInt 1, 0w35) (* 32 GiB > 31-bit int *)
        val hugeLim : L.limits = {
          maxCoords = 1000, maxRings = 100, maxParts = 100, maxNestingDepth = 64,
          maxInputBytes = hugeCap, maxGridCells = 1000, maxBufferSegments = 1000, maxOverlayNodes = 1000
        }
      in
        L.validate hugeLim;
        L.checkInputBytes (hugeLim, IntInf.<< (IntInf.fromInt 1, 0w34));
        raises ("GisLimits huge IntInf cap exceeded", isGisErr E.LimitExceeded, fn () =>
          L.checkInputBytes (hugeLim, IntInf.+ (hugeCap, IntInf.fromInt 1)))
      end
    end

  fun testCoordsAndConstructors () =
    let
      val c2 = G.xy (1.5, ~2.5)
      val c3z = G.xyz (1.0, 2.0, 3.0)
      val c3m = G.xym (1.0, 2.0, 4.0)
      val c4 = G.xyzm (1.0, 2.0, 3.0, 4.0)
      val nanCoord = G.xy (Real.posInf - Real.posInf, 1.0)
      val infCoord = G.xy (1.0, Real.posInf)
      val p = G.point c3z
      val ls = G.lineString (Vector.fromList [c2, G.xy (4.0, 5.0)])
      val ring = Vector.fromList [G.xy (0.0, 0.0), G.xy (10.0, 0.0), G.xy (10.0, 10.0), G.xy (0.0, 10.0), G.xy (0.0, 0.0)]
      val hole = Vector.fromList [G.xy (2.0, 2.0), G.xy (2.0, 4.0), G.xy (4.0, 4.0), G.xy (4.0, 2.0), G.xy (2.0, 2.0)]
      val poly = G.polygon {exterior = ring, holes = Vector.fromList [hole]}
      val gc = G.geometryCollection (Vector.fromList [G.withSrid (SOME 4326) p, G.withSrid (SOME 4326) ls])
      val gcMixed = G.geometryCollection (Vector.fromList [G.withSrid (SOME 4326) p, G.withSrid (SOME 3857) ls])
    in
      check ("coord dimensions",
        G.coordDim c2 = G.XY andalso G.coordDim c3z = G.XYZ
        andalso G.coordDim c3m = G.XYM andalso G.coordDim c4 = G.XYZM);
      check ("dimComponents",
        G.dimComponents G.XY = 2 andalso G.dimComponents G.XYZ = 3
        andalso G.dimComponents G.XYM = 3 andalso G.dimComponents G.XYZM = 4);
      check ("non-finite coordinates allowed in GeoGeom and detected by isFiniteCoord",
        G.isFiniteCoord c4 andalso not (G.isFiniteCoord nanCoord) andalso not (G.isFiniteCoord infCoord));
      check ("non-finite envelope returns NONE if all non-finite",
        not (isSome (G.envelope (G.point nanCoord))));
      check ("geomTypeName",
        G.geomTypeName p = "Point" andalso G.geomTypeName ls = "LineString"
        andalso G.geomTypeName poly = "Polygon" andalso G.geomTypeName gc = "GeometryCollection");
      check ("counts on polygon with hole",
        G.coordCount poly = 10 andalso G.ringCount poly = 2 andalso G.partCount poly = 1);
      check ("empty geometry checks",
        G.isEmpty (G.empty G.XY (G.Point NONE))
        andalso G.isEmpty (G.empty G.XYZ (G.Polygon NONE))
        andalso G.isEmpty (G.geometryCollection (Vector.fromList [G.empty G.XY (G.Point NONE)]))
        andalso not (G.isEmpty poly));
      check ("collection inherits common SRID and joins dim",
        #srid gc = SOME 4326 andalso #dim gc = G.XYZ andalso #srid gcMixed = NONE);
      check ("toPoints flattens coordinates in order",
        Vector.length (G.toPoints gc) = 3);
      check ("Geom2d point bridge",
        G.coordEqual (G.fromGeom2dPoint (Geom2d.pt (3.0, 4.0)), G.xy (3.0, 4.0))
        andalso Real.== (#x (G.toGeom2dPoint (G.xy (3.0, 4.0))), 3.0))
    end

  fun testEnvelopeAndTransforms () =
    let
      val ringCW = Vector.fromList [
        G.xy (10.0, 0.0), G.xy (10.0, 10.0), G.xy (0.0, 10.0), G.xy (0.0, 0.0), G.xy (10.0, 0.0)
      ]
      val holeCCW = Vector.fromList [
        G.xy (4.0, 2.0), G.xy (4.0, 4.0), G.xy (2.0, 4.0), G.xy (2.0, 2.0), G.xy (4.0, 2.0)
      ]
      val poly = G.withSrid (SOME 4326) (G.polygon {exterior = ringCW, holes = Vector.fromList [holeCCW]})
      val norm = G.normalize poly
      val shifted = G.transformCoords (fn c => G.xy (#x c + 1.0, #y c - 2.0)) poly
      val d3 = G.force3d 99.0 (G.force2d poly)
      val d4 = G.forceDim G.XYZM poly
      val rev = G.reverse (G.lineString (Vector.fromList [G.xy (1.0, 2.0), G.xy (3.0, 4.0)]))
      val b1 = Option.valOf (G.envelope poly)
      val b2 = {minX = 5.0, minY = 5.0, maxX = 15.0, maxY = 15.0}
      val bu = G.bboxUnion (b1, b2)
    in
      check ("envelope bounds",
        approx (#minX b1, 0.0, 1.0e~12) andalso approx (#maxX b1, 10.0, 1.0e~12)
        andalso approx (#minY b1, 0.0, 1.0e~12) andalso approx (#maxY b1, 10.0, 1.0e~12));
      check ("bbox predicates",
        G.bboxIntersects (b1, b2) andalso G.bboxContains (bu, b1) andalso G.bboxContains (bu, b2)
        andalso G.bboxContainsCoord (b1, G.xy (5.0, 5.0))
        andalso not (G.bboxContainsCoord (b1, G.xy (11.0, 5.0))));
      check ("transformCoords preserves SRID and updates coords",
        #srid shifted = SOME 4326 andalso
        G.coordApproxEqual 1.0e~12 (Vector.sub (G.toPoints shifted, 0), G.xy (11.0, ~2.0)));
      check ("force2d and force3d",
        #dim d3 = G.XYZ andalso
        (case #z (Vector.sub (G.toPoints d3, 0)) of SOME z => approx (z, 99.0, 1.0e~12) | NONE => false));
      check ("forceDim XYZM",
        #dim d4 = G.XYZM andalso isSome (#z (Vector.sub (G.toPoints d4, 0)))
        andalso isSome (#m (Vector.sub (G.toPoints d4, 0))));
      check ("reverse LineString",
        G.coordEqual (Vector.sub (G.toPoints rev, 0), G.xy (3.0, 4.0)));
      check ("normalize orients exterior CCW from smallest vertex and hole CW",
        case #geom norm of
          G.Polygon (SOME {exterior, holes}) =>
            G.coordEqual (Vector.sub (exterior, 0), G.xy (0.0, 0.0))
            andalso G.coordEqual (Vector.sub (exterior, 1), G.xy (10.0, 0.0))
            andalso G.coordEqual (Vector.sub (Vector.sub (holes, 0), 0), G.xy (2.0, 2.0))
            andalso G.coordEqual (Vector.sub (Vector.sub (holes, 0), 1), G.xy (2.0, 4.0))
        | _ => false);
      check ("normalize is idempotent",
        G.equalsExact 1.0e~12 (norm, G.normalize norm))
    end

  fun testCurveLinearization () =
    let
      val arc = G.linearizeArc {
        p0 = G.xyz (1.0, 0.0, 0.0),
        p1 = G.xyz (0.0, 1.0, 5.0),
        p2 = G.xyz (~1.0, 0.0, 10.0),
        segmentsPerQuadrant = 8,
        tolerance = NONE
      }
      val fullCircle = G.linearizeArc {
        p0 = G.xy (0.0, 0.0),
        p1 = G.xy (2.0, 0.0),
        p2 = G.xy (0.0, 0.0),
        segmentsPerQuadrant = 4,
        tolerance = NONE
      }
      val collinear = G.linearizeArc {
        p0 = G.xy (0.0, 0.0),
        p1 = G.xy (1.0, 0.0),
        p2 = G.xy (2.0, 0.0),
        segmentsPerQuadrant = 8,
        tolerance = NONE
      }
      val circle = G.linearizeCircle {center = G.xy (3.0, 4.0), radius = 2.0, segments = 24}
      val tinyArc = G.linearizeArc {
        p0 = G.xy (1.0e~6, 0.0),
        p1 = G.xy (0.0, 1.0e~6),
        p2 = G.xy (~1.0e~6, 0.0),
        segmentsPerQuadrant = 4,
        tolerance = NONE
      }
      val hugeSegArc = G.linearizeArc {
        p0 = G.xy (1.0, 0.0),
        p1 = G.xy (0.0, 1.0),
        p2 = G.xy (~1.0, 0.0),
        segmentsPerQuadrant = 1000000000,
        tolerance = NONE
      }
      val allOnUnitCircle =
        Vector.all (fn c => approx (Math.sqrt (#x c * #x c + #y c * #y c), 1.0, 1.0e~11)) arc
      val allOnFullCircle =
        Vector.all (fn c =>
          let val dx = #x c - 1.0 val dy = #y c
          in approx (Math.sqrt (dx * dx + dy * dy), 1.0, 1.0e~11) end) fullCircle
      val allOnTinyCircle =
        Vector.all (fn c => approx (Math.sqrt (#x c * #x c + #y c * #y c), 1.0e~6, 1.0e~15)) tinyArc
    in
      check ("arc endpoints and radius",
        Vector.length arc = 17 andalso allOnUnitCircle
        andalso G.coordApproxEqual 1.0e~12 (Vector.sub (arc, 0), G.xyz (1.0, 0.0, 0.0))
        andalso G.coordApproxEqual 1.0e~12 (Vector.sub (arc, 8), G.xyz (0.0, 1.0, 5.0))
        andalso G.coordApproxEqual 1.0e~12 (Vector.sub (arc, 16), G.xyz (~1.0, 0.0, 10.0)));
      check ("full circle when p0 = p2",
        Vector.length fullCircle = 17 andalso allOnFullCircle);
      check ("collinear arc degenerates cleanly",
        Vector.length collinear = 3);
      check ("tiny-scale 1e-6 arc stays curved (scale-invariant collinearity)",
        Vector.length tinyArc = 9 andalso allOnTinyCircle);
      check ("huge segmentsPerQuadrant clamps without Overflow",
        Vector.length hugeSegArc <= 4097 andalso Vector.length hugeSegArc >= 3);
      check ("linearizeCircle closed ring",
        Vector.length circle = 25
        andalso G.coordEqual (Vector.sub (circle, 0), Vector.sub (circle, 24)));
      raises ("linearizeCircle rejects negative radius", isGisErr E.InvalidInput, fn () =>
        ignore (G.linearizeCircle {center = G.xy (0.0, 0.0), radius = ~1.0, segments = 16}));
      raises ("linearizeCircle rejects non-finite center", isGisErr E.InvalidGeometry, fn () =>
        ignore (G.linearizeCircle {center = G.xy (Real.posInf, 0.0), radius = 1.0, segments = 16}));
      raises ("linearizeArc rejects NaN point", isGisErr E.InvalidGeometry, fn () =>
        ignore (G.linearizeArc {
          p0 = G.xy (Real.posInf - Real.posInf, 0.0), p1 = G.xy (0.0, 1.0), p2 = G.xy (1.0, 0.0),
          segmentsPerQuadrant = 4, tolerance = NONE
        }))
    end

  fun testAuditRegressions () =
    let
      val emptyPolyStruct = G.make NONE G.XY (G.Polygon (SOME {exterior = Vector.fromList [], holes = Vector.fromList []}))
      val nanVal = Real.posInf - Real.posInf
      val mpWithNan = G.multiPoint (Vector.fromList [G.xy (1.0, 2.0), G.xy (nanVal, 0.0), G.xy (~1.0, 3.0)])
      val normNan = G.normalize mpWithNan
      val closedA = G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (2.0, 0.0), G.xy (1.0, 1.0), G.xy (0.0, 0.0)])
      val closedB = G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (1.0, 1.0), G.xy (2.0, 0.0), G.xy (0.0, 0.0)])
      val negSridLarge = G.withSrid (SOME ~4326) (G.lineString (Vector.tabulate (20, fn i => G.xy (Real.fromInt i, 0.0))))
      val mixedGc = G.GeometryCollection (Vector.fromList [G.Point NONE, G.Point (SOME (G.xyz (1.0, 2.0, 3.0)))])
      val pNeg = GisRepl.prettyGeoGeom 4 () negSridLarge
      val pMixed = GisRepl.prettyGeom 4 () mixedGc
      val _ = (pNeg, pMixed)
    in
      check ("empty Polygon (SOME empty) has ringCount 0",
        G.isEmpty emptyPolyStruct andalso G.ringCount emptyPolyStruct = 0);
      check ("normalize handles NaN coordinates deterministically",
        G.coordCount normNan = 3);
      check ("normalize canonicalizes closed LineString reversal",
        G.equalsExact 1.0e~12 (G.normalize closedA, G.normalize closedB))
    end

  fun testGisRepl () =
    let
      val () = GisRepl.installPrinters ()
      val saved = GisRepl.getPrintOptions ()
      val () = GisRepl.setPrintOptions {
        precision = 4, maxCoords = 8, maxWidth = 80, showSrid = true, showDetails = true
      }
      val pt = G.withSrid (SOME 4326) (G.point (G.xy (1.25, 2.5)))
      val tr = Proj.create (Crs.wgs84, Crs.webMercator)
      val cell = S2Cell.fromToken "14"
      val h = H3.fromString "8928308280fffff"
      val p0 = GisRepl.prettyGeoGeom 0 () pt
      val p1 = GisRepl.prettyGeoGeom 4 () pt
      val pCrs = GisRepl.prettyCrs 4 () Crs.wgs84
      val pProj = GisRepl.prettyProj 4 () tr
      val pS2 = GisRepl.prettyS2Cell 4 () cell
      val pH3 = GisRepl.prettyH3 4 () h
      val () = GisRepl.setPrintOptions saved
      val _ = (p0, p1, pCrs, pProj, pS2, pH3)
    in
      check ("GisRepl options restored", #precision (GisRepl.getPrintOptions ()) = #precision saved)
    end

  val tests =
    Test.describe "gis/geom"
      [Test.it "error-and-limits" testErrorAndLimits,
       Test.it "coords-and-constructors" testCoordsAndConstructors,
       Test.it "envelope-and-transforms" testEnvelopeAndTransforms,
       Test.it "curve-linearization" testCurveLinearization,
       Test.it "audit-regressions" testAuditRegressions,
       Test.it "gis-repl" testGisRepl]
end

structure GisGeomMain = Main (struct val name = "gis/geom" val tests = GisGeomTests.tests end)
val () = GisGeomMain.main ()
