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

  fun testAuditRegressions () =
    let
      (* 1. Hotine Oblique Mercator Variant A (noUoff=true) vs Variant B (noUoff=false) *)
      val omercA = C.make {
        name = "OMERC Variant A",
        kind = C.Projected {
          baseCrs = C.wgs84Datum,
          method = C.ObliqueMercator,
          params = {
            lat0Deg = 4.0, lon0Deg = 115.0, lat1Deg = 0.0, lat2Deg = 0.0,
            k0 = 0.99984, x0 = 0.0, y0 = 0.0, aziDeg = 53.31582047222222,
            rectifiedGridAngleDeg = 53.13010236111111, heightMeters = 0.0,
            south = false, zone = NONE, noUoff = true, sweep = NONE
          },
          unit = C.metre,
          axisOrder = C.EastNorth
        },
        authority = NONE, scope = NONE, area = NONE
      }
      val omercB = C.make {
        name = "OMERC Variant B",
        kind = C.Projected {
          baseCrs = C.wgs84Datum,
          method = C.ObliqueMercator,
          params = {
            lat0Deg = 4.0, lon0Deg = 115.0, lat1Deg = 0.0, lat2Deg = 0.0,
            k0 = 0.99984, x0 = 590476.87, y0 = 442857.65, aziDeg = 53.31582047222222,
            rectifiedGridAngleDeg = 53.13010236111111, heightMeters = 0.0,
            south = false, zone = NONE, noUoff = false, sweep = NONE
          },
          unit = C.metre,
          axisOrder = C.EastNorth
        },
        authority = NONE, scope = NONE, area = NONE
      }
      val omercAStr = PJ.toString omercA
      val omercBStr = PJ.toString omercB
      val omercARt = PJ.fromString omercAStr
      val omercBRt = PJ.fromString omercBStr

      (* 2. Southern-hemisphere TransverseMercator must NOT set south=true *)
      val tmSouthLat = C.make {
        name = "Southern TM",
        kind = C.Projected {
          baseCrs = C.wgs84Datum,
          method = C.TransverseMercator,
          params = {
            lat0Deg = ~35.0, lon0Deg = 149.0, lat1Deg = 0.0, lat2Deg = 0.0,
            k0 = 0.9996, x0 = 500000.0, y0 = 10000000.0, aziDeg = 0.0,
            rectifiedGridAngleDeg = 0.0, heightMeters = 0.0,
            south = false, zone = NONE, noUoff = false, sweep = NONE
          },
          unit = C.metre,
          axisOrder = C.EastNorth
        },
        authority = NONE, scope = NONE, area = NONE
      }
      val tmSouthRt = PJ.fromString (PJ.toString tmSouthLat)
      val tmSouthFlag =
        case C.kind tmSouthRt of
          C.Projected {params, ...} => #south params
        | _ => true

      (* 3. Polar Stereographic Variant B (lat1 = -71, no lat0) sets south=true *)
      val psVarBJson =
        "{\"type\":\"ProjectedCRS\",\"name\":\"Antarctic PS VarB\"," ^
        "\"base_crs\":{\"type\":\"GeographicCRS\",\"name\":\"WGS 84\",\"datum\":{\"type\":\"GeodeticReferenceFrame\"," ^
        "\"name\":\"WGS 84\",\"ellipsoid\":{\"name\":\"WGS 84\",\"semi_major_axis\":6378137,\"inverse_flattening\":298.257223563}}}," ^
        "\"conversion\":{\"name\":\"PSB\",\"method\":{\"name\":\"Polar Stereographic (variant B)\"}," ^
        "\"parameters\":[{\"name\":\"Latitude of standard parallel\",\"value\":-71,\"unit\":\"degree\"}," ^
        "{\"name\":\"Longitude of origin\",\"value\":0,\"unit\":\"degree\"}]}}"
      val psVarB = PJ.fromString psVarBJson
      val psVarBSouth =
        case C.kind psVarB of
          C.Projected {params, ...} => #south params
        | _ => false

      (* 4. Krovak round-trip (EPSG:5514 North Orientated vs South Orientated) *)
      val krovakNE = C.fromEpsg 5514
      val krovakNERt = PJ.fromString (PJ.toString krovakNE)

      (* 5. Helmert7 units (arc-second / ppm emitted, mas / ppb / mm / Coordinate Frame parsed) *)
      val osgbJsonStr = PJ.toString (C.fromEpsg 27700)
      val coordFrameJson =
        "{\"type\":\"BoundCRS\",\"source_crs\":{\"type\":\"GeographicCRS\",\"name\":\"Test\",\"datum\":{\"type\":\"GeodeticReferenceFrame\"," ^
        "\"name\":\"Test\",\"ellipsoid\":{\"name\":\"WGS 84\",\"semi_major_axis\":{\"value\":6378.137,\"unit\":\"kilometre\"},\"inverse_flattening\":298.257223563}}," ^
        "\"prime_meridian\":{\"name\":\"Paris\",\"longitude\":{\"value\":2.5969213,\"unit\":\"grad\"}}}," ^
        "\"target_crs\":{\"type\":\"GeographicCRS\",\"name\":\"WGS 84\",\"datum\":{\"type\":\"GeodeticReferenceFrame\"," ^
        "\"name\":\"WGS 84\",\"ellipsoid\":{\"name\":\"WGS 84\",\"semi_major_axis\":6378137,\"inverse_flattening\":298.257223563}}}," ^
        "\"transformation\":{\"type\":\"Transformation\",\"name\":\"CF\",\"method\":{\"name\":\"Coordinate Frame rotation (geog2D domain)\"}," ^
        "\"parameters\":[" ^
        "{\"name\":\"X-axis translation\",\"value\":1000,\"unit\":\"millimetre\"}," ^
        "{\"name\":\"Y-axis translation\",\"value\":2,\"unit\":\"metre\"}," ^
        "{\"name\":\"Z-axis translation\",\"value\":3,\"unit\":\"metre\"}," ^
        "{\"name\":\"X-axis rotation\",\"value\":500,\"unit\":\"milliarc-second\"}," ^
        "{\"name\":\"Y-axis rotation\",\"value\":0,\"unit\":\"arc-second\"}," ^
        "{\"name\":\"Z-axis rotation\",\"value\":0,\"unit\":\"arc-second\"}," ^
        "{\"name\":\"Scale difference\",\"value\":2500,\"unit\":\"parts per billion\"}" ^
        "]}}"
      val cfCrs = PJ.fromString coordFrameJson
      val (cfShiftOk, cfPmOk, cfEllOk) =
        case C.datum cfCrs of
          SOME d =>
            let
              val shOk =
                case #shift d of
                  C.Helmert7 {dx, dy, dz, rx, ds, ...} =>
                    Real.abs (dx - 1.0) < 1.0e~9 andalso Real.abs (dy - 2.0) < 1.0e~9
                    andalso Real.abs (dz - 3.0) < 1.0e~9
                    andalso Real.abs (rx - (~0.5)) < 1.0e~9
                    andalso Real.abs (ds - 2.5) < 1.0e~9
                | _ => false
              val pmOk = Real.abs (#lonDeg (#primeMeridian d) - 2.33722917) < 1.0e~7
              val ellOk = Real.abs (#a (#ellipsoid d) - 6378137.0) < 1.0e~6
            in (shOk, pmOk, ellOk) end
        | NONE => (false, false, false)
    in
      check ("OMERC variant A encodes variant A", String.isSubstring "variant A" omercAStr);
      check ("OMERC variant B encodes variant B", String.isSubstring "variant B" omercBStr);
      check ("OMERC variant A roundtrip preserves noUoff=true", C.isSame (omercA, omercARt));
      check ("OMERC variant B roundtrip preserves noUoff=false", C.isSame (omercB, omercBRt));
      check ("OMERC variants A and B are not equal", not (C.isSame (omercARt, omercBRt)));
      check ("Southern TM does not set south=true", not tmSouthFlag);
      check ("PolarStereographic variant B sets south=true", psVarBSouth);
      check ("Krovak EPSG:5514 roundtrip", C.isSame (krovakNE, krovakNERt));
      check ("Helmert7 emits arc-second unit", String.isSubstring "arc-second" osgbJsonStr);
      check ("Helmert7 emits parts per million unit", String.isSubstring "parts per million" osgbJsonStr);
      check ("Coordinate Frame shift units & sign", cfShiftOk);
      check ("Top-level CRS prime_meridian in grads", cfPmOk);
      check ("Measured ellipsoid semi_major_axis in km", cfEllOk);
      raises ("rejects non-RFC number 1.e5 in direct fromJson", isCode E.InvalidCrs, fn () =>
        ignore (PJ.fromJson L.defaults (Json.Object [
          ("type", Json.String "GeographicCRS"),
          ("datum", Json.Object [("ellipsoid", Json.Object [("radius", Json.Number "1.e5")])])
        ])));
      raises ("rejects 3-component CompoundCRS", isCode E.InvalidCrs, fn () =>
        ignore (PJ.fromJson L.defaults (Json.Object [
          ("type", Json.String "CompoundCRS"),
          ("components", Json.Array [PJ.toJson C.wgs84, PJ.toJson (C.fromEpsg 3855), PJ.toJson C.wgs84])
        ])))
    end

  val tests =
    Test.describe "gis/io/projjson"
      [Test.it "all-crs-kinds-roundtrip" testAllCrsKindsRoundtrip,
       Test.it "transform-parity-without-authority" testTransformParityWithoutAuthority,
       Test.it "external-variants-and-errors" testExternalProjJsonVariantsAndErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GisProjJsonMain = Main (struct val name = "gis/io/projjson" val tests = GisProjJsonTests.tests end)
val () = GisProjJsonMain.main ()
