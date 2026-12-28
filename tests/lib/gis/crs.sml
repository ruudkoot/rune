(* libraries: test/unit gis *)
(* Unit tests for Crs: units, prime meridians, axis order, WKT2/WKT1/+proj= codecs,
   and offline EPSG registry (docs/plans/lib/gis.md, M7). *)
structure GisCrsTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure C = Crs

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun testUnitsPmAndAxes () =
    (check ("unit factors",
       Real.== (#toBaseFactor C.metre, 1.0)
       andalso Real.== (#toBaseFactor C.kilometre, 1000.0)
       andalso approx (#toBaseFactor C.foot, 0.3048, 1.0e~12)
       andalso approx (#toBaseFactor C.usSurveyFoot, 1200.0 / 3937.0, 1.0e~12)
       andalso approx (#toBaseFactor C.degree, Math.pi / 180.0, 1.0e~15)
       andalso approx (#toBaseFactor C.grad, Math.pi / 200.0, 1.0e~15));
     raises ("customUnit rejects zero factor", isErr E.InvalidCrs, fn () =>
       C.customUnit {name = "bad", kind = C.Linear, toBaseFactor = 0.0, epsg = NONE});
     check ("prime meridians",
       Real.== (#lonDeg C.greenwich, 0.0)
       andalso approx (#lonDeg C.paris, 2.33722917, 1.0e~9)
       andalso #lonDeg C.ferro < 0.0
       andalso #lonDeg C.rome > 0.0);
     check ("axisOrder predicates",
       C.isLatLonOrder C.LatLon
       andalso C.isLatLonOrder C.LatLonH
       andalso C.isLatLonOrder C.NorthEast
       andalso not (C.isLatLonOrder C.LonLat)
       andalso not (C.isLatLonOrder C.EastNorth)
       andalso List.length (C.axisOrderAxes (C.GeocentricXYZ, C.metre)) = 3))

  fun testRegistryAndBuiltinEpsg () =
    let
      val sz = C.registrySize C.builtinRegistry
      val codes = C.listEpsg C.builtinRegistry
      val mustExist = [
        4326, 4979, 4978, 4322, 4258, 4269, 4267, 4314,
        27700, 28992, 2154, 25832, 3035, 3031, 3413, 3995,
        2056, 21781, 31287, 3006, 23031, 23032, 23033,
        2229, 2263, 2286, 6668, 2451, 3112, 7844, 2193,
        4490, 4610, 5070, 5514, 8857, 54009, 54030, 54042,
        7405, 9518, 32601, 32632, 32660, 32701, 32760, 32661, 32761
      ]
      val custom =
        C.withAuthority (SOME {authority = "RUNE", code = 90001})
          (C.withAxisOrder C.LonLat C.wgs84)
      val reg1 = C.register (custom, C.emptyRegistry)
      val reg2 = C.registerMany ([C.wgs84, C.webMercator], reg1)
    in
      check ("builtinRegistry has >= 350 CRSs (got " ^ Int.toString sz ^ ")", sz >= 350);
      check ("listEpsg sorted ascending",
        case codes of
          a :: b :: _ => a < b
        | _ => false);
      List.app (fn code =>
        let val c = C.fromEpsg code handle _ => C.fromAuthority ("ESRI", code) in
          check ("lookup code " ^ Int.toString code,
            case C.authority c of SOME a => #code a = code | NONE => false)
        end) mustExist;
      check ("all 120 WGS84 UTM zones exist",
        List.all (fn z =>
          C.epsgCode (C.utmWgs84 (z, true)) = SOME (32600 + z)
          andalso C.epsgCode (C.utmWgs84 (z, false)) = SOME (32700 + z))
          (List.tabulate (60, fn i => i + 1)));
      check ("custom registry insert and lookup",
        C.registrySize reg2 = 3
        andalso isSome (C.lookupCode reg2 ("RUNE", 90001))
        andalso isSome (C.lookupEpsg reg2 3857)
        andalso not (isSome (C.lookupEpsg reg1 4326)));
      raises ("utmWgs84 rejects zone 0", isErr E.InvalidCrs, fn () => C.utmWgs84 (0, true));
      raises ("utmWgs84 rejects zone 61", isErr E.InvalidCrs, fn () => C.utmWgs84 (61, false));
      raises ("fromEpsg rejects unknown code", isErr E.InvalidCrs, fn () => C.fromEpsg 9999999)
    end

  fun testWkt2RoundTrips () =
    let
      val vert = C.fromEpsg 3855
      val eng = C.make {
        name = "Local Site",
        kind = C.Engineering {datumName = "Site Datum", unit = C.metre, axisOrder = C.EastNorth},
        authority = SOME {authority = "RUNE", code = 1001},
        scope = NONE, area = NONE
      }
      val crss = [
        C.wgs84,
        C.wgs84_3d,
        C.wgs84Geocentric,
        C.crs84,
        C.webMercator,
        C.fromEpsg 4807,
        C.fromEpsg 27700,
        C.fromEpsg 28992,
        C.fromEpsg 2154,
        C.fromEpsg 32632,
        C.fromEpsg 2229,
        C.fromEpsg 3031,
        vert,
        eng,
        C.fromEpsg 7405
      ]
    in
      List.app (fn c =>
        let
          val wkt = C.toWkt2 c
          val c' = C.fromWkt2 wkt
        in
          check ("WKT2 roundtrip: " ^ C.name c, C.isSame (c, c'))
        end) crss;
      check ("WKT2 Geocentric roundtrip preserves isGeocentric",
        C.isGeocentric (C.fromWkt2 (C.toWkt2 C.wgs84Geocentric)));
      check ("WKT2 EPSG:2229 preserves US survey foot unit from AXIS",
        approx (#toBaseFactor (C.unit (C.fromWkt2 (C.toWkt2 (C.fromEpsg 2229)))), 1200.0 / 3937.0, 1.0e~12));
      check ("WKT2 EPSG:4807 preserves grad unit and Paris prime meridian",
        let val c4807 = C.fromWkt2 (C.toWkt2 (C.fromEpsg 4807)) in
          approx (#toBaseFactor (C.unit c4807), Math.pi / 200.0, 1.0e~12)
          andalso (case C.datum c4807 of
                     SOME d => approx (#lonDeg (#primeMeridian d), 2.33722917, 1.0e~8)
                   | NONE => false)
        end);
      let
        val bnd = C.fromWkt2 (
          "BOUNDCRS[" ^
          "SOURCECRS[GEOGCRS[\"OSGB36\",DATUM[\"OSGB36\",ELLIPSOID[\"Airy 1830\",6377563.396,299.3249646]],CS[ellipsoidal,2],AXIS[\"Lat\",north],AXIS[\"Lon\",east],ANGLEUNIT[\"degree\",0.0174532925199433]]]," ^
          "TARGETCRS[GEOGCRS[\"WGS 84\",DATUM[\"WGS 84\",ELLIPSOID[\"WGS 84\",6378137,298.257223563]],CS[ellipsoidal,2],AXIS[\"Lat\",north],AXIS[\"Lon\",east],ANGLEUNIT[\"degree\",0.0174532925199433]]]," ^
          "ABRIDGEDTRANSFORMATION[\"OSGB36 to WGS84\",METHOD[\"Position Vector transformation\"]," ^
          "PARAMETER[\"X-axis translation\",446.448],PARAMETER[\"Y-axis translation\",-125.157]," ^
          "PARAMETER[\"Z-axis translation\",542.06],PARAMETER[\"X-axis rotation\",0.15]," ^
          "PARAMETER[\"Y-axis rotation\",0.247],PARAMETER[\"Z-axis rotation\",0.842]," ^
          "PARAMETER[\"Scale difference\",-20.489]]]")
        val bndCf = C.fromWkt2 (
          "BOUNDCRS[" ^
          "SOURCECRS[GEOGCRS[\"CF\",DATUM[\"CF\",ELLIPSOID[\"WGS 84\",6378137,298.257223563]],CS[ellipsoidal,2],AXIS[\"Lat\",north],AXIS[\"Lon\",east],ANGLEUNIT[\"degree\",0.0174532925199433]]]," ^
          "TARGETCRS[GEOGCRS[\"WGS 84\",DATUM[\"WGS 84\",ELLIPSOID[\"WGS 84\",6378137,298.257223563]],CS[ellipsoidal,2],AXIS[\"Lat\",north],AXIS[\"Lon\",east],ANGLEUNIT[\"degree\",0.0174532925199433]]]," ^
          "ABRIDGEDTRANSFORMATION[\"CF to WGS84\",METHOD[\"Coordinate Frame rotation (geog2D domain)\"]," ^
          "PARAMETER[\"X-axis translation\",1.0,LENGTHUNIT[\"kilometre\",1000]]," ^
          "PARAMETER[\"Y-axis translation\",2.0,LENGTHUNIT[\"metre\",1]]," ^
          "PARAMETER[\"Z-axis translation\",3.0,LENGTHUNIT[\"metre\",1]]," ^
          "PARAMETER[\"X-axis rotation\",0.5,ANGLEUNIT[\"arc-second\",4.84813681109536e-6]]," ^
          "PARAMETER[\"Y-axis rotation\",-0.25,ANGLEUNIT[\"arc-second\",4.84813681109536e-6]]," ^
          "PARAMETER[\"Z-axis rotation\",0.75,ANGLEUNIT[\"arc-second\",4.84813681109536e-6]]," ^
          "PARAMETER[\"Scale difference\",1.5,SCALEUNIT[\"parts per million\",1e-6]]]]")
      in
        check ("BOUNDCRS preserves Helmert7 shift",
          case C.datum bnd of
            SOME d => (case #shift d of C.Helmert7 h => approx (#dx h, 446.448, 1.0e~6) | _ => false)
          | NONE => false);
        check ("BOUNDCRS Coordinate Frame negates rotations and converts units",
          case C.datum bndCf of
            SOME d =>
              (case #shift d of
                 C.Helmert7 h =>
                   approx (#dx h, 1000.0, 1.0e~6) andalso approx (#dy h, 2.0, 1.0e~6)
                   andalso approx (#rx h, ~0.5, 1.0e~9) andalso approx (#ry h, 0.25, 1.0e~9)
                   andalso approx (#rz h, ~0.75, 1.0e~9) andalso approx (#ds h, 1.5, 1.0e~9)
               | _ => false)
          | NONE => false)
      end;
      (* Hotine Oblique Mercator Variant A (noUoff=true) vs Variant B (noUoff=false) *)
      let
        val omBase = {
          lat0Deg = 4.0, lon0Deg = 102.25, lat1Deg = 0.0, lat2Deg = 0.0,
          k0 = 0.99984, x0 = 804670.24, y0 = 0.0, aziDeg = 53.315820472,
          rectifiedGridAngleDeg = 53.130102361, heightMeters = 0.0,
          south = false, zone = NONE, noUoff = true, sweep = NONE
        }
        val omA = C.make {
          name = "OMERC A",
          kind = C.Projected {baseCrs = C.wgs84Datum, method = C.ObliqueMercator,
                              params = omBase, unit = C.metre, axisOrder = C.EastNorth},
          authority = NONE, scope = NONE, area = NONE
        }
        val omB = C.make {
          name = "OMERC B",
          kind = C.Projected {
            baseCrs = C.wgs84Datum, method = C.ObliqueMercator,
            params = {
              lat0Deg = 4.0, lon0Deg = 102.25, lat1Deg = 0.0, lat2Deg = 0.0,
              k0 = 0.99984, x0 = 804670.24, y0 = 0.0, aziDeg = 53.315820472,
              rectifiedGridAngleDeg = 53.130102361, heightMeters = 0.0,
              south = false, zone = NONE, noUoff = false, sweep = NONE
            },
            unit = C.metre, axisOrder = C.EastNorth
          },
          authority = NONE, scope = NONE, area = NONE
        }
        val rtA = C.fromWkt2 (C.toWkt2 omA)
        val rtB = C.fromWkt2 (C.toWkt2 omB)
      in
        check ("Hotine Oblique Mercator Variant A vs B noUoff roundtrips distinctly",
          C.isSame (omA, rtA) andalso C.isSame (omB, rtB) andalso not (C.isSame (omA, omB)))
      end;
      check ("isSame distinguishes withShift and withAxisOrder despite shared EPSG code",
        not (C.isSame (C.wgs84, C.withAxisOrder C.LonLat C.wgs84))
        andalso not (C.isSame (C.wgs84, C.withShift (C.Helmert3 {dx = 10.0, dy = 0.0, dz = 0.0}) C.wgs84)))
    end

  fun testWkt1AndProjStringRoundTrips () =
    let
      val crss = [
        C.wgs84,
        C.crs84,
        C.webMercator,
        C.fromEpsg 4807,
        C.fromEpsg 27700,
        C.fromEpsg 28992,
        C.fromEpsg 2154,
        C.fromEpsg 32632,
        C.fromEpsg 2229,
        C.fromEpsg 5070,
        C.fromEpsg 3035,
        C.fromEpsg 7405
      ]
    in
      List.app (fn c =>
        let
          val w1 = C.toWkt1 c
          val c1 = C.fromWkt1 w1
        in
          check ("WKT1 roundtrip: " ^ C.name c, C.isSame (c, c1))
        end) crss;
      let
        val c2229 = C.fromWkt1 (C.toWkt1 (C.fromEpsg 2229))
      in
        check ("WKT1 preserves US survey foot false easting in metres",
          case C.kind c2229 of
            C.Projected p => approx (#x0 (#params p), 2000000.0, 1.0e~6)
                             andalso approx (#toBaseFactor (#unit p), 1200.0 / 3937.0, 1.0e~12)
          | _ => false)
      end;
      let
        val pStrs = [
          C.toProjString C.wgs84,
          C.toProjString (C.fromEpsg 32632),
          C.toProjString (C.fromEpsg 27700),
          C.toProjString (C.fromEpsg 28992),
          C.toProjString (C.fromEpsg 2154),
          C.toProjString (C.fromEpsg 8857)
        ]
      in
        List.app (fn ps =>
          let
            val parsed = C.fromProjString ps
            val reEmitted = C.toProjString parsed
            val parsed2 = C.fromProjString reEmitted
          in
            check ("PROJ string roundtrip: " ^ ps, C.isSame (parsed, parsed2))
          end) pStrs
      end;
      let
        val dmsProj = C.fromProjString "+proj=tmerc +lat_0=49d30'0\"N +lon_0=2d0'0\"W +k=0.9996 +x_0=400000 +y_0=-100000 +ellps=airy"
        val negDmsProj = C.fromProjString "+proj=tmerc +lat_0=-45d30'0\" +lon_0=-12d15'0\" +ellps=WGS84"
        val sphereRProj = C.fromProjString "+proj=merc +R=6371000 +no_defs"
        val initProj = C.fromProjString "+init=epsg:32632"
        val parisProj = C.fromProjString "+proj=longlat +ellps=WGS84 +pm=paris +no_defs"
        val parisRt = C.fromProjString (C.toProjString parisProj)
        val geosProj = C.fromProjString "+proj=geos +h=35785831 +sweep=x +ellps=WGS84 +no_defs"
        val geosRt = C.fromProjString (C.toProjString geosProj)
      in
        check ("DMS PROJ angle parsing",
          case C.kind dmsProj of
            C.Projected p => approx (#lat0Deg (#params p), 49.5, 1.0e~9)
                             andalso approx (#lon0Deg (#params p), ~2.0, 1.0e~9)
          | _ => false);
        check ("negative DMS PROJ angle -45d30' = -45.5",
          case C.kind negDmsProj of
            C.Projected p => approx (#lat0Deg (#params p), ~45.5, 1.0e~9)
                             andalso approx (#lon0Deg (#params p), ~12.25, 1.0e~9)
          | _ => false);
        check ("+R=6371000 sets spherical ellipsoid",
          case C.ellipsoid sphereRProj of
            SOME e => approx (#a e, 6371000.0, 1.0e~9) andalso Real.== (#invF e, 0.0)
          | NONE => false);
        check ("+init=epsg:32632 resolves EPSG:32632", C.epsgCode initProj = SOME 32632);
        check ("+pm=paris sets and round-trips Paris prime meridian",
          C.isSame (parisProj, parisRt)
          andalso (case C.datum parisRt of
                     SOME d => approx (#lonDeg (#primeMeridian d), 2.33722917, 1.0e~8)
                   | NONE => false));
        check ("+sweep=x round-trips via toProjString",
          C.isSame (geosProj, geosRt))
      end;
      check ("auto-detect parse handles EPSG, CRS84, WKT2, WKT1, PROJ",
        C.epsgCode (C.parse "EPSG:4326") = SOME 4326
        andalso C.isSame (C.parse "OGC:CRS84", C.crs84)
        andalso C.isSame (C.parse (C.toWkt2 (C.fromEpsg 2154)), C.fromEpsg 2154)
        andalso C.isSame (C.parse (C.toWkt1 (C.fromEpsg 27700)), C.fromEpsg 27700)
        andalso C.isProjected (C.parse "+proj=utm +zone=10 +datum=WGS84"))
    end

  fun testMalformedAndBombs () =
    let
      fun mkDeepWkt d =
        if d <= 0 then "GEOGCRS[\"x\",DATUM[\"d\",ELLIPSOID[\"e\",6378137,298.257]],CS[ellipsoidal,2]]"
        else "BOUNDCRS[SOURCECRS[" ^ mkDeepWkt (d - 1) ^ "]]"
      val deepWkt = mkDeepWkt 40
    in
      raises ("deep WKT bomb exceeds maxNestingDepth", isErr E.LimitExceeded, fn () => C.fromWkt2 deepWkt);
      raises ("empty CRS fails", isErr E.InvalidCrs, fn () => C.parse "   ");
      raises ("gibberish CRS fails", isErr E.InvalidCrs, fn () => C.parse "not a crs");
      raises ("unterminated WKT string fails", isErr E.InvalidCrs, fn () => C.fromWkt2 "GEOGCRS[\"unclosed]");
      raises ("overflowing WKT2 authority code raises InvalidCrs", isErr E.InvalidCrs, fn () =>
        C.fromWkt2 "GEOGCRS[\"x\",DATUM[\"d\",ELLIPSOID[\"e\",6378137,298.257]],CS[ellipsoidal,2],ID[\"EPSG\",1e30]]");
      raises ("EPSG code with trailing junk raises InvalidCrs", isErr E.InvalidCrs, fn () =>
        C.parse "EPSG:4326foo");
      raises ("overflowing EPSG integer raises InvalidCrs", isErr E.InvalidCrs, fn () =>
        C.parse "EPSG:99999999999999999999999");
      raises ("register without authority fails", isErr E.InvalidCrs, fn () =>
        C.register (C.fromProjString "+proj=merc +ellps=WGS84", C.emptyRegistry))
    end

  val tests =
    Test.describe "gis/crs"
      [Test.it "units-pm-axes" testUnitsPmAndAxes,
       Test.it "registry-and-epsg" testRegistryAndBuiltinEpsg,
       Test.it "wkt2-roundtrips" testWkt2RoundTrips,
       Test.it "wkt1-and-proj-strings" testWkt1AndProjStringRoundTrips,
       Test.it "malformed-and-bombs" testMalformedAndBombs]
end

structure GisCrsMain = Main (struct val name = "gis/crs" val tests = GisCrsTests.tests end)
val () = GisCrsMain.main ()
