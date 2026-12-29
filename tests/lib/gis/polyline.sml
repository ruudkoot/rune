(* libraries: test/unit gis *)
(* Unit tests for Polyline (Google Polyline5 and Valhalla/OSRM Polyline6) (docs/plans/lib/gis.md, M3). *)
structure GisPolylineTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun approxCoord eps (a : G.coord, b : G.coord) =
    Real.abs (#x a - #x b) <= eps andalso Real.abs (#y a - #y b) <= eps

  fun testGoogleAndValhallaVectors () =
    let
      val googlePts = Vector.fromList [
        G.xy (~120.2, 38.5),
        G.xy (~120.95, 40.7),
        G.xy (~126.453, 43.252)
      ]
      val googleRef = "_p~iF~ps|U_ulLnnqC_mqNvxq\096@"
      val enc5 = Polyline.encode googlePts
      val dec5 = Polyline.decode googleRef

      val enc6 = Polyline.encode6 googlePts
      val dec6 = Polyline.decode6 enc6

      val emptyEnc = Polyline.encode (Vector.fromList [])
      val emptyDec = Polyline.decode ""

      val samePts = Vector.fromList [G.xy (10.0, 20.0), G.xy (10.0, 20.0)]
      val encSame = Polyline.encode samePts
      val decSame = Polyline.decode encSame

      val gLine = G.lineString googlePts
    in
      check ("Google Polyline5 official vector encode", enc5 = googleRef);
      check ("Google Polyline5 official vector decode",
        Vector.length dec5 = 3
        andalso approxCoord 1.0e~6 (Vector.sub (dec5, 0), Vector.sub (googlePts, 0))
        andalso approxCoord 1.0e~6 (Vector.sub (dec5, 1), Vector.sub (googlePts, 1))
        andalso approxCoord 1.0e~6 (Vector.sub (dec5, 2), Vector.sub (googlePts, 2)));
      check ("Valhalla Polyline6 roundtrip within 1e-6",
        Vector.length dec6 = 3
        andalso approxCoord 1.0e~6 (Vector.sub (dec6, 0), Vector.sub (googlePts, 0))
        andalso approxCoord 1.0e~6 (Vector.sub (dec6, 2), Vector.sub (googlePts, 2)));
      check ("empty polyline", emptyEnc = "" andalso Vector.length emptyDec = 0);
      check ("repeated point zero delta",
        Vector.length decSame = 2 andalso approxCoord 1.0e~5 (Vector.sub (decSame, 1), G.xy (10.0, 20.0)));
      check ("encodeGeom and decodeToGeom",
        Polyline.encodeGeom 5 gLine = googleRef
        andalso G.equalsExact 1.0e~5 (gLine, Polyline.decodeToGeom 5 googleRef))
    end

  fun testErrorsAndLimits () =
    let
      val lim = GisLimits.strict
    in
      raises ("invalid negative precision", isCode E.FormatError, fn () =>
        ignore (Polyline.encodeWithPrecision ~1 (Vector.fromList [])));
      raises ("invalid excessive precision", isCode E.FormatError, fn () =>
        ignore (Polyline.decodeWithPrecision 9 ""));
      raises ("invalid ASCII byte < 63", isCode E.FormatError, fn () =>
        ignore (Polyline.decode "abc!def"));
      raises ("truncated delta", isCode E.FormatError, fn () =>
        ignore (Polyline.decode "_p~iF"));
      raises ("varint overflow bomb", isCode E.FormatError, fn () =>
        ignore (Polyline.decode "~~~~~~~~~~~~~~~~~~~~~~"));
      raises ("non-LineString rejected by encodeGeom", isCode E.InvalidGeometry, fn () =>
        ignore (Polyline.encodeGeom 5 (G.point (G.xy (0.0, 0.0)))));
      raises ("non-finite coord rejected by encode", isCode E.InvalidGeometry, fn () =>
        ignore (Polyline.encode (Vector.fromList [G.xy (Real.posInf, 0.0)])));
      raises ("huge finite coord rejected with InvalidGeometry instead of Overflow", isCode E.InvalidGeometry, fn () =>
        ignore (Polyline.encode (Vector.fromList [G.xy (1.0e20, 0.0)])));
      raises ("65-bit varint overshoot at shift=60 rejected with FormatError", isCode E.FormatError, fn () =>
        ignore (Polyline.decode "~~~~~~~~~~~~O?"));
      raises ("decodeWith enforces maxInputBytes", isCode E.LimitExceeded, fn () =>
        ignore (Polyline.decodeWith lim 5 (String.implode (List.tabulate (IntInf.toInt (#maxInputBytes lim) + 1, fn _ => #"?")))))
    end

  val tests =
    Test.describe "gis/polyline"
      [Test.it "google-and-valhalla-vectors" testGoogleAndValhallaVectors,
       Test.it "errors-and-limits" testErrorsAndLimits]
end

structure GisPolylineMain = Main (struct val name = "gis/polyline" val tests = GisPolylineTests.tests end)
val () = GisPolylineMain.main ()
