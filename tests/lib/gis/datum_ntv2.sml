(* libraries: test/unit binary gis *)
(* Unit tests for datum transformations: 3/7/14-parameter time-dependent Helmert,
   Molodensky & Abridged Molodensky, NTv2 .gsb LE/BE parent+child subgrid parser,
   bilinear evaluation, and forward/inverse grid shift pipelines
   (docs/plans/lib/gis.md, M7). *)
structure GisDatumNtv2Tests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure D = Geodesy
  structure C = Crs
  structure P = Proj
  structure B = Binary
  structure BB = ByteBuf

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun approx (a, b, eps) = Real.abs (a - b) <= eps

  fun pad8 s =
    let
      val n = String.size s
    in
      if n >= 8 then String.substring (s, 0, 8)
      else s ^ CharVector.tabulate (8 - n, fn _ => #" ")
    end

  fun pushIntRec (b, ord, key, v) =
    (BB.pushString (b, pad8 key);
     BB.pushU32 ord (b, Word32.fromInt v);
     BB.pushZeros (b, 4))

  fun pushStrRec (b, key, v) =
    (BB.pushString (b, pad8 key);
     BB.pushString (b, pad8 v))

  fun pushF64Rec (b, ord, key, v) =
    (BB.pushString (b, pad8 key);
     BB.pushF64 ord (b, v))

  (* Builds a valid NTv2 .gsb binary in memory (parent + optional child sub-grid) *)
  fun buildNtv2Binary (ord, subgrids) =
    let
      val b = BB.new 1024
      val () = pushIntRec (b, ord, "NUM_OREC", 11)
      val () = pushIntRec (b, ord, "NUM_SREC", 11)
      val () = pushIntRec (b, ord, "NUM_FILE", List.length subgrids)
      val () = pushStrRec (b, "GS_TYPE ", "SECONDS ")
      val () = pushStrRec (b, "VERSION ", "NTv2.0  ")
      val () = pushStrRec (b, "SYSTEM_F", "NAD27   ")
      val () = pushStrRec (b, "SYSTEM_T", "WGS84   ")
      val () = pushF64Rec (b, ord, "MAJOR_F ", 6378206.4)
      val () = pushF64Rec (b, ord, "MINOR_F ", 6356583.8)
      val () = pushF64Rec (b, ord, "MAJOR_T ", 6378137.0)
      val () = pushF64Rec (b, ord, "MINOR_T ", 6356752.314)
      fun writeSub {name, parent, sLatDeg, nLatDeg, wLonDeg, eLonDeg, dLatDeg, dLonDeg, fnLatSec, fnLonSec} =
        let
          (* NTv2 stores bounds in arcseconds and longitudes positive WEST *)
          val sLat = sLatDeg * 3600.0
          val nLat = nLatDeg * 3600.0
          val eLongWest = ~eLonDeg * 3600.0
          val wLongWest = ~wLonDeg * 3600.0
          val latInc = dLatDeg * 3600.0
          val lonInc = dLonDeg * 3600.0
          val rows = Real.round ((nLat - sLat) / latInc) + 1
          val cols = Real.round ((wLongWest - eLongWest) / lonInc) + 1
          val gsCount = rows * cols
          fun writeRow r =
            if r >= rows then ()
            else
              let
                val latDeg = sLatDeg + Real.fromInt r * dLatDeg
                fun writeCol cWest =
                  if cWest >= cols then ()
                  else
                    let
                      val lonDeg = eLonDeg - Real.fromInt cWest * dLonDeg
                      val latSh = fnLatSec (lonDeg, latDeg)
                      (* NTv2 lon shift is positive WEST = -eastShift *)
                      val lonWestSh = ~(fnLonSec (lonDeg, latDeg))
                    in
                      BB.pushF32 ord (b, latSh);
                      BB.pushF32 ord (b, lonWestSh);
                      BB.pushF32 ord (b, 0.01);
                      BB.pushF32 ord (b, 0.01);
                      writeCol (cWest + 1)
                    end
              in
                writeCol 0;
                writeRow (r + 1)
              end
        in
          pushStrRec (b, "SUB_NAME", name);
          pushStrRec (b, "PARENT  ", parent);
          pushStrRec (b, "CREATED ", "20261221");
          pushStrRec (b, "UPDATED ", "20261221");
          pushF64Rec (b, ord, "S_LAT   ", sLat);
          pushF64Rec (b, ord, "N_LAT   ", nLat);
          pushF64Rec (b, ord, "E_LONG  ", eLongWest);
          pushF64Rec (b, ord, "W_LONG  ", wLongWest);
          pushF64Rec (b, ord, "LAT_INC ", latInc);
          pushF64Rec (b, ord, "LON_INC ", lonInc);
          pushIntRec (b, ord, "GS_COUNT", gsCount);
          writeRow 0
        end
    in
      List.app writeSub subgrids;
      BB.toVector b
    end

  fun testHelmertAndMolodensky () =
    let
      (* 3-param, 7-param, and 14-param time-dependent Helmert pipelines *)
      val p0 = G.xyz (0.5, 51.5, 50.0)
      val tr3 = P.pipeline [
        P.GeodeticToGeocentric D.airy1830,
        P.Helmert3 {dx = 375.0, dy = ~111.0, dz = 431.0},
        P.GeocentricToGeodetic D.wgs84
      ]
      val q3 = P.transformCoord tr3 p0
      val p3Back = P.transformCoord (P.inverse tr3) q3

      val tr7 = P.create (C.fromEpsg 4277, C.wgs84)
      val q7 = P.transformCoord tr7 (G.xy (~0.1276, 51.5072))
      val p7Back = P.transformCoord (P.inverse tr7) q7

      (* OSGB36 London datum shift vs WGS84 should move ~100m (~0.001 deg) *)
      val dLonMeters = (#x q7 - ~0.1276) * 111320.0 * Math.cos (51.5072 * Math.pi / 180.0)
      val dLatMeters = (#y q7 - 51.5072) * 111320.0

      (* 14-parameter time-dependent Helmert (rate check over 10 years) *)
      val base14 = {
        dx = 0.0, dy = 0.0, dz = 0.0, rx = 0.0, ry = 0.0, rz = 0.0, ds = 0.0,
        ddx = 0.02, ddy = ~0.01, ddz = 0.03, drx = 0.0, dry = 0.0, drz = 0.0, dds = 0.0,
        epochYear = 2010.0
      }
      val crs14 = C.withShift (C.Helmert14 base14) C.etrs89
      val tr2010 = P.createWith {gridProvider = P.emptyGridProvider, epochYear = SOME 2010.0} (crs14, C.wgs84)
      val tr2020 = P.createWith {gridProvider = P.emptyGridProvider, epochYear = SOME 2020.0} (crs14, C.wgs84)
      val ecef2010 = P.transformCoord tr2010 (G.xyz (10.0, 50.0, 100.0))
      val ecef2020 = P.transformCoord tr2020 (G.xyz (10.0, 50.0, 100.0))
      val g2010 = D.geodeticToEcef D.wgs84 {latDeg = #y ecef2010, lonDeg = #x ecef2010, altMeters = valOf (#z ecef2010)}
      val g2020 = D.geodeticToEcef D.wgs84 {latDeg = #y ecef2020, lonDeg = #x ecef2020, altMeters = valOf (#z ecef2020)}
      val disp = Math.sqrt (
        (#x g2020 - #x g2010) * (#x g2020 - #x g2010) +
        (#y g2020 - #y g2010) * (#y g2020 - #y g2010) +
        (#z g2020 - #z g2010) * (#z g2020 - #z g2010))

      (* Molodensky & Abridged Molodensky *)
      val trMol = P.pipeline [P.Molodensky {src = D.airy1830, dst = D.wgs84, dx = 375.0, dy = ~111.0, dz = 431.0, abridged = false}]
      val trAbr = P.pipeline [P.Molodensky {src = D.airy1830, dst = D.wgs84, dx = 375.0, dy = ~111.0, dz = 431.0, abridged = true}]
      val m1 = P.transformCoord trMol p0
      val m1Back = P.transformCoord (P.inverse trMol) m1
      val a1 = P.transformCoord trAbr p0
      val a1Back = P.transformCoord (P.inverse trAbr) a1
    in
      check ("Helmert3 roundtrip",
        approx (#x p3Back, #x p0, 1.0e~9)
        andalso approx (#y p3Back, #y p0, 1.0e~9)
        andalso approx (valOf (#z p3Back), valOf (#z p0), 1.0e~6));
      check ("OSGB36 -> WGS84 Helmert7 datum shift magnitude and roundtrip",
        Real.abs dLonMeters > 50.0 andalso Real.abs dLatMeters > 20.0
        andalso approx (#x p7Back, ~0.1276, 1.0e~12)
        andalso approx (#y p7Back, 51.5072, 1.0e~12));
      check ("Helmert14 10-year velocity displacement = sqrt(0.2^2 + 0.1^2 + 0.3^2) m",
        approx (disp, Math.sqrt (0.04 + 0.01 + 0.09), 1.0e~4));
      check ("Molodensky agrees with Geocentric Helmert3 within 0.05m and roundtrips",
        approx (#x m1, #x q3, 1.0e~6) andalso approx (#y m1, #y q3, 1.0e~6)
        andalso approx (#x m1Back, #x p0, 1.0e~6) andalso approx (#y m1Back, #y p0, 1.0e~6));
      check ("Abridged Molodensky roundtrips",
        approx (#x a1Back, #x p0, 1.0e~6) andalso approx (#y a1Back, #y p0, 1.0e~6));
      let
        val poleRes = P.transformCoord trMol (G.xyz (0.0, 90.0, 0.0))
        val trId14 = P.createWith {gridProvider = P.emptyGridProvider, epochYear = SOME 2020.0} (crs14, crs14)
      in
        check ("Molodensky handles pole lat=90 without NaN",
          G.isFiniteCoord poleRes andalso approx (#y poleRes, 90.0, 0.01));
        check ("Helmert14 identity pipeline collapses to empty steps",
          List.null (P.steps trId14))
      end
    end

  fun testNtv2LeBeAndSubgrids () =
    let
      val subgrids = [
        {
          name = "PARENT  ", parent = "        ",
          sLatDeg = 40.0, nLatDeg = 44.0, wLonDeg = ~80.0, eLonDeg = ~76.0,
          dLatDeg = 1.0, dLonDeg = 1.0,
          fnLatSec = fn (lon, lat) => 1.5 + 0.25 * (lat - 40.0),
          fnLonSec = fn (lon, lat) => ~2.0 + 0.5 * (lon + 80.0)
        },
        {
          name = "CHILD1  ", parent = "PARENT  ",
          sLatDeg = 41.0, nLatDeg = 42.0, wLonDeg = ~79.0, eLonDeg = ~78.0,
          dLatDeg = 0.5, dLonDeg = 0.5,
          fnLatSec = fn (_, _) => 10.0,
          fnLonSec = fn (_, _) => ~12.0
        }
      ]
      val bytesLe = buildNtv2Binary (B.LittleEndian, subgrids)
      val bytesBe = buildNtv2Binary (B.BigEndian, subgrids)
      val gridLe = P.parseNtv2Gsb bytesLe
      val gridBe = P.parseNtv2Gsb bytesBe
      val info = P.shiftGridInfo gridLe
    in
      check ("NTv2 parsed parent + 1 child subgrid",
        #name info = "PARENT" andalso #subGridCount info = 1
        andalso #cols info = 5 andalso #rows info = 5);
      (* Inside parent only: (-77.0, 43.0) -> dLat = 1.5 + 0.75 = 2.25", dLon = -2.0 + 1.5 = -0.5" *)
      (case (P.evalShiftGrid gridLe (~77.0, 43.0), P.evalShiftGrid gridBe (~77.0, 43.0)) of
        (SOME (dlLe, dpLe), SOME (dlBe, dpBe)) =>
          check ("NTv2 LE & BE match on parent bilinear interp",
            approx (dlLe, ~0.5, 1.0e~5) andalso approx (dpLe, 2.25, 1.0e~5)
            andalso approx (dlLe, dlBe, 1.0e~5) andalso approx (dpLe, dpBe, 1.0e~5))
      | _ => Expect.fail "expected parent grid match");
      (* Inside child subgrid: (-78.5, 41.5) -> child wins with (-12.0", 10.0") *)
      (case P.evalShiftGrid gridLe (~78.5, 41.5) of
        SOME (dl, dp) =>
          check ("NTv2 child subgrid overrides parent",
            approx (dl, ~12.0, 1.0e~5) andalso approx (dp, 10.0, 1.0e~5))
      | NONE => Expect.fail "expected child subgrid match");
      (* Outside parent bounds -> NONE *)
      check ("NTv2 returns NONE outside grid bounds",
        not (isSome (P.evalShiftGrid gridLe (~90.0, 41.5))));
      (* End-to-end GridShift CRS pipeline + inverse iteration *)
      let
        val prov = P.gridProviderFromList [("test_ntv2", gridLe)]
        val srcCrs = C.withShift (C.GridShift "test_ntv2") C.nad27
        val tr = P.createWith {gridProvider = prov, epochYear = NONE} (srcCrs, C.wgs84)
        val pt = G.xy (~77.25, 43.25)
        val shifted = P.transformCoord tr pt
        val recovered = P.transformCoord (P.inverse tr) shifted
      in
        check ("NTv2 forward + inverse pipeline roundtrips < 1e-10 deg",
          Real.abs (#x shifted - #x pt) > 1.0e~5
          andalso approx (#x recovered, #x pt, 1.0e~10)
          andalso approx (#y recovered, #y pt, 1.0e~10));
        raises ("missing grid raises DatumUnsupported", isErr E.DatumUnsupported, fn () =>
          P.createWith {gridProvider = P.emptyGridProvider, epochYear = NONE} (srcCrs, C.wgs84))
      end
    end

  fun testNtv2BombsAndErrors () =
    let
      val badMagic = Byte.stringToBytes "BAD_MAGIC_HEADER_0123456789ABCDEF"
      val b = BB.new 512
      val () = pushIntRec (b, B.LittleEndian, "NUM_OREC", 11)
      val () = pushIntRec (b, B.LittleEndian, "NUM_SREC", 11)
      val () = pushIntRec (b, B.LittleEndian, "NUM_FILE", 1)
      val () = pushStrRec (b, "GS_TYPE ", "SECONDS ")
      val () = pushStrRec (b, "VERSION ", "NTv2.0  ")
      val () = pushStrRec (b, "SYSTEM_F", "A       ")
      val () = pushStrRec (b, "SYSTEM_T", "B       ")
      val () = pushF64Rec (b, B.LittleEndian, "MAJOR_F ", 6378137.0)
      val () = pushF64Rec (b, B.LittleEndian, "MINOR_F ", 6356752.0)
      val () = pushF64Rec (b, B.LittleEndian, "MAJOR_T ", 6378137.0)
      val () = pushF64Rec (b, B.LittleEndian, "MINOR_T ", 6356752.0)
      val () = pushStrRec (b, "SUB_NAME", "BOMB    ")
      val () = pushStrRec (b, "PARENT  ", "        ")
      val () = pushStrRec (b, "CREATED ", "20261221")
      val () = pushStrRec (b, "UPDATED ", "20261221")
      val () = pushF64Rec (b, B.LittleEndian, "S_LAT   ", 0.0)
      val () = pushF64Rec (b, B.LittleEndian, "N_LAT   ", 3600.0)
      val () = pushF64Rec (b, B.LittleEndian, "E_LONG  ", ~3600.0)
      val () = pushF64Rec (b, B.LittleEndian, "W_LONG  ", 0.0)
      val () = pushF64Rec (b, B.LittleEndian, "LAT_INC ", 3600.0)
      val () = pushF64Rec (b, B.LittleEndian, "LON_INC ", 3600.0)
      val () = pushIntRec (b, B.LittleEndian, "GS_COUNT", 999999999)
      val bombBytes = BB.toVector b
      val cyclicBytes = buildNtv2Binary (B.LittleEndian, [
        {
          name = "SUB_A   ", parent = "SUB_B   ",
          sLatDeg = 40.0, nLatDeg = 41.0, wLonDeg = ~80.0, eLonDeg = ~79.0,
          dLatDeg = 1.0, dLonDeg = 1.0,
          fnLatSec = fn (_, _) => 0.0, fnLonSec = fn (_, _) => 0.0
        },
        {
          name = "SUB_B   ", parent = "SUB_A   ",
          sLatDeg = 40.0, nLatDeg = 41.0, wLonDeg = ~80.0, eLonDeg = ~79.0,
          dLatDeg = 1.0, dLonDeg = 1.0,
          fnLatSec = fn (_, _) => 0.0, fnLonSec = fn (_, _) => 0.0
        }
      ])
      val unreachableCycleBytes = buildNtv2Binary (B.LittleEndian, [
        {
          name = "ROOT    ", parent = "        ",
          sLatDeg = 40.0, nLatDeg = 41.0, wLonDeg = ~80.0, eLonDeg = ~79.0,
          dLatDeg = 1.0, dLonDeg = 1.0,
          fnLatSec = fn (_, _) => 0.0, fnLonSec = fn (_, _) => 0.0
        },
        {
          name = "SUB_A   ", parent = "SUB_B   ",
          sLatDeg = 40.0, nLatDeg = 41.0, wLonDeg = ~80.0, eLonDeg = ~79.0,
          dLatDeg = 1.0, dLonDeg = 1.0,
          fnLatSec = fn (_, _) => 0.0, fnLonSec = fn (_, _) => 0.0
        },
        {
          name = "SUB_B   ", parent = "SUB_A   ",
          sLatDeg = 40.0, nLatDeg = 41.0, wLonDeg = ~80.0, eLonDeg = ~79.0,
          dLatDeg = 1.0, dLonDeg = 1.0,
          fnLatSec = fn (_, _) => 0.0, fnLonSec = fn (_, _) => 0.0
        }
      ])
      val dupSubNameBytes = buildNtv2Binary (B.LittleEndian, [
        {
          name = "ROOT    ", parent = "        ",
          sLatDeg = 40.0, nLatDeg = 41.0, wLonDeg = ~80.0, eLonDeg = ~79.0,
          dLatDeg = 1.0, dLonDeg = 1.0,
          fnLatSec = fn (_, _) => 0.0, fnLonSec = fn (_, _) => 0.0
        },
        {
          name = "DUP     ", parent = "ROOT    ",
          sLatDeg = 40.0, nLatDeg = 41.0, wLonDeg = ~80.0, eLonDeg = ~79.0,
          dLatDeg = 1.0, dLonDeg = 1.0,
          fnLatSec = fn (_, _) => 0.0, fnLonSec = fn (_, _) => 0.0
        },
        {
          name = "DUP     ", parent = "ROOT    ",
          sLatDeg = 40.0, nLatDeg = 41.0, wLonDeg = ~80.0, eLonDeg = ~79.0,
          dLatDeg = 1.0, dLonDeg = 1.0,
          fnLatSec = fn (_, _) => 0.0, fnLonSec = fn (_, _) => 0.0
        }
      ])
      val nanShiftBytes = buildNtv2Binary (B.LittleEndian, [
        {
          name = "NANGRID ", parent = "        ",
          sLatDeg = 40.0, nLatDeg = 41.0, wLonDeg = ~80.0, eLonDeg = ~79.0,
          dLatDeg = 1.0, dLonDeg = 1.0,
          fnLatSec = fn (_, _) => Real.posInf - Real.posInf, fnLonSec = fn (_, _) => 0.0
        }
      ])
      val validGrid = P.makeShiftGrid {
        lonMinDeg = 0.0, latMinDeg = 0.0, dLonDeg = 1.0, dLatDeg = 1.0,
        cols = 2, rows = 2,
        dLonArcSec = Vector.fromList [0.0, 0.0, 0.0, 0.0],
        dLatArcSec = Vector.fromList [0.0, 0.0, 0.0, 0.0]
      }
    in
      raises ("truncated .gsb fails", isErr E.FormatError, fn () => P.parseNtv2Gsb badMagic);
      raises ("bogus GS_COUNT .gsb bomb rejected before allocation", isErr E.LimitExceeded, fn () =>
        P.parseNtv2Gsb bombBytes);
      raises ("cyclic subgrid chain A->B->A fails with FormatError", isErr E.FormatError, fn () =>
        P.parseNtv2Gsb cyclicBytes);
      raises ("unreachable cyclic subgrid fails with FormatError", isErr E.FormatError, fn () =>
        P.parseNtv2Gsb unreachableCycleBytes);
      raises ("duplicate subgrid names rejected to prevent exponential tree blowup", isErr E.FormatError, fn () =>
        P.parseNtv2Gsb dupSubNameBytes);
      raises ("NTv2 NaN shift node rejected with FormatError", isErr E.FormatError, fn () =>
        P.parseNtv2Gsb nanShiftBytes);
      raises ("makeShiftGrid rejects NaN shift values", isErr E.DatumUnsupported, fn () =>
        P.makeShiftGrid {
          lonMinDeg = 0.0, latMinDeg = 0.0, dLonDeg = 1.0, dLatDeg = 1.0,
          cols = 2, rows = 2,
          dLonArcSec = Vector.fromList [Real.posInf - Real.posInf, 0.0, 0.0, 0.0],
          dLatArcSec = Vector.fromList [0.0, 0.0, 0.0, 0.0]
        });
      check ("evalShiftGrid returns NONE for NaN input without raising Domain",
        not (isSome (P.evalShiftGrid validGrid (Real.posInf - Real.posInf, 0.5))));
      raises ("makeShiftGrid rejects mismatched vector length", isErr E.DatumUnsupported, fn () =>
        P.makeShiftGrid {
          lonMinDeg = 0.0, latMinDeg = 0.0, dLonDeg = 1.0, dLatDeg = 1.0,
          cols = 2, rows = 2,
          dLonArcSec = Vector.fromList [0.0], dLatArcSec = Vector.fromList [0.0]
        })
    end

  val tests =
    Test.describe "gis/datum-ntv2"
      [Test.it "helmert-and-molodensky" testHelmertAndMolodensky,
       Test.it "ntv2-le-be-subgrids" testNtv2LeBeAndSubgrids,
       Test.it "ntv2-bombs-and-errors" testNtv2BombsAndErrors]
end

structure GisDatumNtv2Main = Main (struct val name = "gis/datum-ntv2" val tests = GisDatumNtv2Tests.tests end)
val () = GisDatumNtv2Main.main ()
