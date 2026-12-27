(* libraries: test/unit gis gis/io json *)
(* Unit tests for ProjJson (OGC PROJJSON 0.7 bidirectional Crs.t <-> Json.value)
   (docs/plans/lib/gis.md, M9). *)
structure GisProjJsonTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure C = Crs
  structure PJ = ProjJson

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun testAllCrsKindsRoundtrip () =
    let
      val eng = C.make {
        name = "Local Site",
        kind = C.Engineering {datumName = "Site Datum", unit = C.metre, axisOrder = C.EastNorth},
        authority = SOME {authority = "RUNE", code = 1001},
        scope = NONE, area = NONE
      }
      val gridCrs = C.withShift (C.GridShift "OSTN15") C.wgs84
      val crss = [
        C.wgs84,
        C.wgs84_3d,
        C.wgs84Geocentric,
        C.crs84,
        C.webMercator,
        C.utmWgs84 (32, true),
        C.utmWgs84 (18, false),
        C.fromEpsg 27700,
        C.fromEpsg 28992,
        C.fromEpsg 2154,
        C.fromEpsg 3031,
        C.fromEpsg 8857,
        C.fromEpsg 3855,
        C.fromEpsg 7405,
        C.fromEpsg 9518,
        eng,
        gridCrs
      ]
    in
      List.app (fn crs =>
        let
          val jsonStr = PJ.toString crs
          val parsed = PJ.fromString jsonStr
        in
          check ("PROJJSON roundtrip isSame for " ^ C.name crs, C.isSame (crs, parsed))
        end) crss
    end

  fun testTransformParityWithoutAuthority () =
    let
      val orig = C.withAuthority NONE (C.fromEpsg 28992)
      val rt = PJ.fromString (PJ.toPretty 2 orig)
      val trOrig = Proj.create (C.wgs84, orig)
      val trRt = Proj.create (C.wgs84, rt)
      val pOrig = Proj.transformCoord trOrig (G.xy (52.37, 4.90))
      val pRt = Proj.transformCoord trRt (G.xy (52.37, 4.90))
    in
      check ("projected without authority preserves semantic equality", C.isSame (orig, rt));
      check ("transform X parity < 1e-6 m", Real.abs (#x pOrig - #x pRt) < 1.0e~6);
      check ("transform Y parity < 1e-6 m", Real.abs (#y pOrig - #y pRt) < 1.0e~6)
    end

  fun testExternalProjJsonVariantsAndErrors () =
    let
      val geodSphere =
        "{\"type\":\"GeodeticCRS\",\"name\":\"Sphere Geodetic\",\"datum\":{\"type\":\"GeodeticReferenceFrame\"," ^
        "\"name\":\"Sphere\",\"ellipsoid\":{\"name\":\"Sphere\",\"radius\":6371000}}," ^
        "\"coordinate_system\":{\"subtype\":\"ellipsoidal\",\"axis\":[{\"name\":\"Longitude\",\"abbreviation\":\"lon\",\"direction\":\"east\",\"unit\":\"degree\"}," ^
        "{\"name\":\"Latitude\",\"abbreviation\":\"lat\",\"direction\":\"north\",\"unit\":\"degree\"}]}}"
      val c = PJ.fromString geodSphere
      val tinyLim : L.limits = {
        maxCoords = 10, maxRings = 4, maxParts = 4, maxNestingDepth = 2,
        maxInputBytes = IntInf.fromInt 4096, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
      }
    in
      check ("GeodeticCRS sphere radius parsed",
        case C.ellipsoid c of SOME ell => Real.abs (#a ell - 6371000.0) < 1.0e~9 | NONE => false);
      raises ("rejects unknown PROJJSON type", isCode E.InvalidCrs, fn () =>
        ignore (PJ.fromString "{\"type\":\"AlienCRS\",\"name\":\"X\"}"));
      raises ("rejects excessive nesting depth", isCode E.LimitExceeded, fn () =>
        ignore (PJ.fromStringWith tinyLim (PJ.toString C.webMercator)))
    end

  val tests =
    Test.describe "gis/io/projjson"
      [Test.it "all-crs-kinds-roundtrip" testAllCrsKindsRoundtrip,
       Test.it "transform-parity-without-authority" testTransformParityWithoutAuthority,
       Test.it "external-variants-and-errors" testExternalProjJsonVariantsAndErrors]
end

structure GisProjJsonMain = Main (struct val name = "gis/io/projjson" val tests = GisProjJsonTests.tests end)
val () = GisProjJsonMain.main ()
