(* libraries: test/unit *)
(* Exif GPS coordinate tests: WGS84 DMS rational encoding/decoding across
   N/S/E/W hemispheres, above/below/at sea level altitude, tag removal when
   altitude is NONE, endianness & APP1 round-trips, malformed GpsIfd handling,
   and validation errors. *)
structure ExifGpsTests =
struct
  val check = Expect.that

  fun hasCode expected (Exif.ExifError {code, ...}) = code = expected
    | hasCode _ _ = false

  fun approx eps (a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun testRoundTripHemispheresAndAltitude () =
    let
      val cases = [
        ("Amsterdam above sea level", 52.3676, 4.9041, SOME 12.5),
        ("Sydney no altitude", ~33.8688, 151.2093, NONE),
        ("Dead Sea below sea level", 31.5590, 35.4732, SOME ~430.5),
        ("Quito high altitude", ~0.1807, ~78.4678, SOME 2850.0),
        ("Zero origin", 0.0, 0.0, SOME 0.0),
        ("North Pole", 90.0, 0.0, SOME 1.0),
        ("South Pole antimeridian", ~90.0, ~180.0, NONE),
        ("Positive antimeridian", 45.123456, 180.0, SOME 100.25),
        ("Carry rounding near 60 sec", 45.9999999, ~122.9999999, SOME 0.001)
      ]
    in
      List.app (fn (label, lat, lon, alt) =>
        List.app (fn order =>
          let
            val ordName = case order of Exif.LittleEndian => "II" | Exif.BigEndian => "MM"
            val base = Exif.setOrientation (Exif.empty, 6)
            val withGps = Exif.setGpsCoord (base, {latDeg = lat, lonDeg = lon, altMeters = alt})
            val bytes = Exif.toBytes order withGps
            val parsed = Exif.parse bytes
            val app1Parsed = Exif.parseApp1 (Exif.toApp1Bytes order withGps)
          in
            check (label ^ " (" ^ ordName ^ ") preserves orientation",
                   Exif.orientation parsed = SOME 6);
            check (label ^ " (" ^ ordName ^ ") gpsCoord matches",
                   case Exif.gpsCoord parsed of
                     NONE => false
                   | SOME c =>
                       approx 1.0e~7 (#latDeg c, lat)
                       andalso approx 1.0e~7 (#lonDeg c, lon)
                       andalso (case (alt, #altMeters c) of
                                  (NONE, NONE) => true
                                | (SOME a, SOME b) => approx 1.0e~3 (a, b)
                                | _ => false));
            check (label ^ " (" ^ ordName ^ ") APP1 gpsCoord matches",
                   case Exif.gpsCoord app1Parsed of
                     NONE => false
                   | SOME c =>
                       approx 1.0e~7 (#latDeg c, lat)
                       andalso approx 1.0e~7 (#lonDeg c, lon))
          end) [Exif.LittleEndian, Exif.BigEndian]) cases
    end

  fun testOverwriteRemovesAltitudeTags () =
    let
      val e1 = Exif.setGpsCoord (Exif.empty, {latDeg = 10.0, lonDeg = 20.0, altMeters = SOME 500.0})
      val e2 = Exif.setGpsCoord (e1, {latDeg = 10.0, lonDeg = 20.0, altMeters = NONE})
      val rt = Exif.parse (Exif.toBytes Exif.LittleEndian e2)
    in
      check ("overwrite with altMeters = NONE removes 0x0005",
             Exif.lookup (rt, Exif.GpsIfd, 0x0005) = NONE);
      check ("overwrite with altMeters = NONE removes 0x0006",
             Exif.lookup (rt, Exif.GpsIfd, 0x0006) = NONE);
      check ("overwrite with altMeters = NONE decodes altMeters = NONE",
             case Exif.gpsCoord rt of
               SOME {latDeg, lonDeg, altMeters = NONE} =>
                 approx 1.0e~7 (latDeg, 10.0) andalso approx 1.0e~7 (lonDeg, 20.0)
             | _ => false)
    end

  fun testMalformedAndAbsentDecoding () =
    let
      val validLatLon =
        Exif.setGpsCoord (Exif.empty, {latDeg = 37.7749, lonDeg = ~122.4194, altMeters = NONE})
      (* Missing tags -> NONE *)
      val noGps = Exif.gpsCoord Exif.empty
      (* Zero denominator in latitude -> NONE *)
      val zeroDen = Exif.set (validLatLon, {
        ifd = Exif.GpsIfd, tag = 0x0002,
        value = Exif.Rationals (Vector.fromList [(0w37, 0w1), (0w46, 0w0), (0w0, 0w1)])
      })
      (* Out-of-range latitude > 90 -> NONE *)
      val badLatRange = Exif.set (validLatLon, {
        ifd = Exif.GpsIfd, tag = 0x0002,
        value = Exif.Rationals (Vector.fromList [(0w91, 0w1), (0w0, 0w1), (0w0, 0w1)])
      })
      (* Out-of-range longitude > 180 -> NONE *)
      val badLonRange = Exif.set (validLatLon, {
        ifd = Exif.GpsIfd, tag = 0x0004,
        value = Exif.Rationals (Vector.fromList [(0w181, 0w1), (0w0, 0w1), (0w0, 0w1)])
      })
      (* Invalid ref -> NONE *)
      val badRef = Exif.set (validLatLon, {
        ifd = Exif.GpsIfd, tag = 0x0001, value = Exif.Ascii "X"
      })
      (* Altitude without AltitudeRef defaults to above sea level *)
      val altNoRef = Exif.set (validLatLon, {
        ifd = Exif.GpsIfd, tag = 0x0006,
        value = Exif.Rationals (Vector.fromList [(0w250, 0w2)])
      })
      (* Malformed AltitudeRef = 0w2 yields altMeters = NONE while lat/lon succeed *)
      val badAltRef = Exif.set (altNoRef, {
        ifd = Exif.GpsIfd, tag = 0x0005,
        value = Exif.Bytes (Word8Vector.fromList [0w2])
      })
      (* Zero denominator in altitude yields altMeters = NONE while lat/lon succeed *)
      val badAltZeroDen = Exif.set (validLatLon, {
        ifd = Exif.GpsIfd, tag = 0x0006,
        value = Exif.Rationals (Vector.fromList [(0w100, 0w0)])
      })
    in
      check ("empty exif -> gpsCoord NONE", not (isSome noGps));
      check ("zero denominator in lat -> NONE", not (isSome (Exif.gpsCoord zeroDen)));
      check ("lat > 90 -> NONE", not (isSome (Exif.gpsCoord badLatRange)));
      check ("lon > 180 -> NONE", not (isSome (Exif.gpsCoord badLonRange)));
      check ("invalid lat ref -> NONE", not (isSome (Exif.gpsCoord badRef)));
      check ("altitude without ref defaults to positive",
             case Exif.gpsCoord altNoRef of
               SOME {altMeters = SOME a, ...} => approx 1.0e~9 (a, 125.0)
             | _ => false);
      check ("malformed altRef keeps lat/lon and yields altMeters = NONE",
             case Exif.gpsCoord badAltRef of
               SOME {latDeg, lonDeg, altMeters = NONE} =>
                 approx 1.0e~7 (latDeg, 37.7749) andalso approx 1.0e~7 (lonDeg, ~122.4194)
             | _ => false);
      check ("zero denominator alt keeps lat/lon and yields altMeters = NONE",
             case Exif.gpsCoord badAltZeroDen of
               SOME {latDeg, lonDeg, altMeters = NONE} =>
                 approx 1.0e~7 (latDeg, 37.7749) andalso approx 1.0e~7 (lonDeg, ~122.4194)
             | _ => false)
    end

  fun testValidationErrors () =
    let
      val nanVal = 0.0 / 0.0
      val infVal = 1.0 / 0.0
      val ninfVal = ~1.0 / 0.0
    in
      Expect.raises ("lat < ~90 -> InvalidHeader", hasCode Exif.InvalidHeader,
        fn () => ignore (Exif.setGpsCoord (Exif.empty, {latDeg = ~90.001, lonDeg = 0.0, altMeters = NONE})));
      Expect.raises ("lat > 90 -> InvalidHeader", hasCode Exif.InvalidHeader,
        fn () => ignore (Exif.setGpsCoord (Exif.empty, {latDeg = 90.001, lonDeg = 0.0, altMeters = NONE})));
      Expect.raises ("lon < ~180 -> InvalidHeader", hasCode Exif.InvalidHeader,
        fn () => ignore (Exif.setGpsCoord (Exif.empty, {latDeg = 0.0, lonDeg = ~180.001, altMeters = NONE})));
      Expect.raises ("lon > 180 -> InvalidHeader", hasCode Exif.InvalidHeader,
        fn () => ignore (Exif.setGpsCoord (Exif.empty, {latDeg = 0.0, lonDeg = 180.001, altMeters = NONE})));
      Expect.raises ("lat NaN -> InvalidHeader", hasCode Exif.InvalidHeader,
        fn () => ignore (Exif.setGpsCoord (Exif.empty, {latDeg = nanVal, lonDeg = 0.0, altMeters = NONE})));
      Expect.raises ("lon Inf -> InvalidHeader", hasCode Exif.InvalidHeader,
        fn () => ignore (Exif.setGpsCoord (Exif.empty, {latDeg = 0.0, lonDeg = infVal, altMeters = NONE})));
      Expect.raises ("alt NaN -> InvalidHeader", hasCode Exif.InvalidHeader,
        fn () => ignore (Exif.setGpsCoord (Exif.empty, {latDeg = 0.0, lonDeg = 0.0, altMeters = SOME nanVal})));
      Expect.raises ("alt -Inf -> InvalidHeader", hasCode Exif.InvalidHeader,
        fn () => ignore (Exif.setGpsCoord (Exif.empty, {latDeg = 0.0, lonDeg = 0.0, altMeters = SOME ninfVal})))
    end

  val tests =
    Test.describe "exif/gps"
      [Test.it "roundtrip-hemispheres-and-altitude" testRoundTripHemispheresAndAltitude,
       Test.it "overwrite-removes-altitude-tags" testOverwriteRemovesAltitudeTags,
       Test.it "malformed-and-absent-decoding" testMalformedAndAbsentDecoding,
       Test.it "validation-errors" testValidationErrors]
end

structure ExifGpsMain =
  Main (struct val name = "exif/gps" val tests = ExifGpsTests.tests end)
val () = ExifGpsMain.main ()
