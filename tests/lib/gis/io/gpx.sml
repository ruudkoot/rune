(* libraries: test/unit calendar xml io gis gis/io *)
(* Unit tests for Gpx (GPX 1.0/1.1 reader, writer, GeoGeom conversion, and
   XML bomb limits) (docs/plans/lib/gis.md, M10). *)
structure GisGpxTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun approx (a : real, b : real) = Real.abs (a - b) <= 1.0e~9

  fun testGpx11RoundTrip () =
    let
      val t1 = DateTime.instantFromUtcPlain
        (DateTime.makePlain
          (CivilDate.fromYmd {year = 2026, month = 6, day = 15},
           TimeOfDay.fromHms {hour = 12, minute = 30, second = 45}))
      val t2 = DateTime.instantFromUtcPlain
        (DateTime.makePlain
          (CivilDate.fromYmd {year = 2026, month = 6, day = 15},
           TimeOfDay.fromHms {hour = 12, minute = 31, second = 15}))
      val w1 : Gpx.waypoint = {
        lat = 52.370216, lon = 4.895168, ele = SOME 12.5, time = SOME t1,
        magVar = SOME 1.2, geoidHeight = SOME 43.0,
        name = SOME "Start", cmt = SOME "Square", desc = SOME "Amsterdam Dam",
        src = SOME "gps", links = [{href = "https://example.org/dam", text = SOME "Dam", linkType = SOME "text/html"}],
        sym = SOME "Flag, Blue", wptType = SOME "landmark", fix = SOME "3d",
        sat = SOME 9, hdop = SOME 0.8, vdop = SOME 1.1, pdop = SOME 1.4,
        ageOfDgpsData = SOME 2.0, dgpsId = SOME 42, extensions = []
      }
      val w2 : Gpx.waypoint = {
        lat = 52.375, lon = 4.90, ele = SOME 15.0, time = SOME t2,
        magVar = NONE, geoidHeight = NONE, name = SOME "End", cmt = NONE,
        desc = NONE, src = NONE, links = [], sym = NONE, wptType = NONE,
        fix = NONE, sat = NONE, hdop = NONE, vdop = NONE, pdop = NONE,
        ageOfDgpsData = NONE, dgpsId = NONE, extensions = []
      }
      val rte : Gpx.route = {
        name = SOME "City Walk", cmt = NONE, desc = SOME "Short route",
        src = NONE, links = [], number = SOME 1, rteType = SOME "foot",
        extensions = [], points = [w1, w2]
      }
      val trk : Gpx.track = {
        name = SOME "Morning Run", cmt = NONE, desc = NONE, src = SOME "watch",
        links = [], number = SOME 7, trkType = SOME "running", extensions = [],
        segments = [{points = [w1, w2], extensions = []}, {points = [w2], extensions = []}]
      }
      val doc : Gpx.t = {
        version = Gpx.V1_1,
        creator = "RuneGisTest/1.0",
        metadata = SOME {
          name = SOME "Sample GPX",
          desc = SOME "Test metadata",
          author = SOME {name = SOME "Ada", email = SOME "ada@example.org", link = NONE},
          copyright = SOME {author = "Example", year = SOME 2026, license = SOME "CC0"},
          links = [{href = "https://example.org", text = SOME "Home", linkType = NONE}],
          time = SOME t1,
          keywords = SOME "test,gpx",
          bounds = SOME {minLat = 52.0, minLon = 4.0, maxLat = 53.0, maxLon = 5.0},
          extensions = []
        },
        waypoints = [w1],
        routes = [rte],
        tracks = [trk],
        extensions = []
      }
      val xml = Gpx.toStringWith {pretty = true, writeXmlDecl = true} doc
      val parsed = Gpx.parse xml
    in
      check ("GPX 1.1 version preserved", #version parsed = Gpx.V1_1);
      check ("GPX 1.1 creator preserved", #creator parsed = "RuneGisTest/1.0");
      check ("GPX 1.1 metadata author email preserved",
        case #metadata parsed of
          SOME m =>
            (case #author m of
               SOME a => #email a = SOME "ada@example.org" andalso #name a = SOME "Ada"
             | NONE => false)
            andalso #time m = SOME t1
        | NONE => false);
      check ("GPX 1.1 waypoint fields roundtrip",
        case #waypoints parsed of
          [pw] =>
            approx (#lat pw, 52.370216) andalso approx (#lon pw, 4.895168)
            andalso (case #ele pw of SOME e => approx (e, 12.5) | NONE => false)
            andalso #time pw = SOME t1
            andalso #sat pw = SOME 9 andalso #dgpsId pw = SOME 42
            andalso #name pw = SOME "Start"
        | _ => false);
      check ("GPX 1.1 route roundtrip",
        case #routes parsed of
          [pr] => #name pr = SOME "City Walk" andalso #number pr = SOME 1 andalso length (#points pr) = 2
        | _ => false);
      check ("GPX 1.1 track segments roundtrip",
        case #tracks parsed of
          [pt] => #name pt = SOME "Morning Run" andalso length (#segments pt) = 2
        | _ => false)
    end

  fun testGpx10AndFile () =
    let
      val gpx10Xml =
        "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n" ^
        "<gpx version=\"1.0\" creator=\"gpsbabel\" xmlns=\"http://www.topografix.com/GPX/1/0\">\n" ^
        "  <name>Legacy 1.0</name>\n" ^
        "  <author>Bob</author>\n" ^
        "  <email>bob@example.com</email>\n" ^
        "  <url>https://example.com</url>\n" ^
        "  <urlname>Site</urlname>\n" ^
        "  <time>2025-01-02T03:04:05Z</time>\n" ^
        "  <bounds minlat=\"10.0\" minlon=\"20.0\" maxlat=\"11.0\" maxlon=\"21.0\"/>\n" ^
        "  <wpt lat=\"10.5\" lon=\"20.5\"><ele>100</ele><name>P1</name><url>https://p1</url><urlname>P1</urlname></wpt>\n" ^
        "  <trk><name>T1</name><trkseg><trkpt lat=\"10.1\" lon=\"20.1\"/></trkseg></trk>\n" ^
        "</gpx>"
      val parsed = Gpx.parse gpx10Xml
      val reserialized = Gpx.toString parsed
      val reparsed = Gpx.parse reserialized
      val tmpPath = "/tmp/m10_gpx_test.gpx"
      val () = Gpx.writeFile tmpPath parsed
      val fromFile = Gpx.parseFile tmpPath
      val () = FileIo.removeTree tmpPath
    in
      check ("GPX 1.0 version detected", #version parsed = Gpx.V1_0);
      check ("GPX 1.0 metadata parsed",
        case #metadata parsed of
          SOME m => #name m = SOME "Legacy 1.0" andalso isSome (#bounds m)
        | NONE => false);
      check ("GPX 1.0 waypoint url parsed",
        case #waypoints parsed of
          [w] => length (#links w) = 1 andalso #href (hd (#links w)) = "https://p1"
        | _ => false);
      check ("GPX 1.0 reserialized roundtrip",
        #version reparsed = Gpx.V1_0 andalso length (#tracks reparsed) = 1);
      check ("GPX file write/read roundtrip",
        length (#waypoints fromFile) = 1 andalso length (#tracks fromFile) = 1)
    end

  fun testGeoGeomConversions () =
    let
      val t1 = DateTime.instantFromEpochSeconds (IntInf.fromInt 1700000000, 0)
      val w0 = Gpx.makeWaypoint (37.7749, ~122.4194)
      val w1 : Gpx.waypoint = {
        lat = 37.7749, lon = ~122.4194, ele = SOME 10.0, time = SOME t1,
        magVar = NONE, geoidHeight = NONE, name = SOME "SF", cmt = NONE,
        desc = NONE, src = NONE, links = [], sym = NONE, wptType = NONE,
        fix = NONE, sat = NONE, hdop = NONE, vdop = NONE, pdop = NONE,
        ageOfDgpsData = NONE, dgpsId = NONE, extensions = []
      }
      val gPt = Gpx.waypointToGeom w1
      val trk1 : Gpx.track = {
        name = SOME "Single", cmt = NONE, desc = NONE, src = NONE, links = [],
        number = NONE, trkType = NONE, extensions = [],
        segments = [{points = [w0, w1], extensions = []}]
      }
      val trk2 : Gpx.track = {
        name = SOME "Multi", cmt = NONE, desc = NONE, src = NONE, links = [],
        number = NONE, trkType = NONE, extensions = [],
        segments = [{points = [w0, w1], extensions = []}, {points = [w1, w0], extensions = []}]
      }
      val gTrk1 = Gpx.trackToGeom trk1
      val gTrk2 = Gpx.trackToGeom trk2
      val gpxFrom = Gpx.fromGeoGeom {creator = "conv", name = SOME "Converted"} gTrk2
      val feats = Gpx.toFeatures gpxFrom
      val gpxBack = Gpx.fromFeatures {creator = "conv"} feats
    in
      check ("waypointToGeom produces XYZM Point SRID 4326",
        #srid gPt = SOME 4326 andalso #dim gPt = G.XYZM andalso G.geomTypeName gPt = "Point");
      check ("single-segment trackToGeom produces LineString SRID 4326",
        #srid gTrk1 = SOME 4326 andalso G.geomTypeName gTrk1 = "LineString");
      check ("multi-segment trackToGeom produces MultiLineString SRID 4326",
        #srid gTrk2 = SOME 4326 andalso G.geomTypeName gTrk2 = "MultiLineString");
      check ("fromGeoGeom/toFeatures/fromFeatures roundtrip",
        length (#tracks gpxBack) = 1 andalso G.equalsExact 1.0e~6 (Gpx.toGeoGeom gpxBack, gTrk2))
    end

  fun testErrorsAndBombs () =
    let
      val badXmls = [
        "<notgpx/>",
        "<gpx version=\"2.0\" creator=\"x\"/>",
        "<gpx version=\"1.1\" creator=\"x\"><wpt lat=\"91.0\" lon=\"0.0\"/></gpx>",
        "<gpx version=\"1.1\" creator=\"x\"><wpt lat=\"0.0\" lon=\"181.0\"/></gpx>",
        "<gpx version=\"1.1\" creator=\"x\"><wpt lat=\"NaN\" lon=\"0.0\"/></gpx>",
        "<gpx version=\"1.1\" creator=\"x\"><wpt lat=\"~1\" lon=\"0.0\"/></gpx>",
        "<gpx version=\"1.1\" creator=\"x\"><wpt lat=\"0.0\" lon=\"0.0\"><time>not-a-date</time></wpt></gpx>"
      ]
      fun mkDeep 0 = "<wpt lat=\"0\" lon=\"0\"/>"
        | mkDeep k = "<extensions><nest>" ^ mkDeep (k - 1) ^ "</nest></extensions>"
      val depthBomb = "<gpx version=\"1.1\" creator=\"x\">" ^ mkDeep 40 ^ "</gpx>"
      val entityBomb =
        "<?xml version=\"1.0\"?>\n" ^
        "<!DOCTYPE gpx [<!ENTITY a \"1234567890\">" ^
        "<!ENTITY b \"&a;&a;&a;&a;&a;\">" ^
        "<!ENTITY c \"&b;&b;&b;&b;&b;\">" ^
        "<!ENTITY d \"&c;&c;&c;&c;&c;\">]>\n" ^
        "<gpx version=\"1.1\" creator=\"&d;\"/>"
      val xxeBomb =
        "<?xml version=\"1.0\"?>\n" ^
        "<!DOCTYPE gpx [<!ENTITY ext SYSTEM \"file:///etc/passwd\">]>\n" ^
        "<gpx version=\"1.1\" creator=\"&ext;\"/>"
      val manyWpts =
        "<gpx version=\"1.1\" creator=\"x\">" ^
        String.concat (List.tabulate (50, fn _ => "<wpt lat=\"1\" lon=\"2\"/>")) ^
        "</gpx>"
      val strictCoordLim : GisLimits.limits = {
        maxCoords = 10, maxRings = 16, maxParts = 16, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 65536, maxGridCells = 64, maxBufferSegments = 64, maxOverlayNodes = 64
      }
      val tinyBytesLim : GisLimits.limits = {
        maxCoords = 100, maxRings = 16, maxParts = 16, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 32, maxGridCells = 64, maxBufferSegments = 64, maxOverlayNodes = 64
      }
    in
      List.app (fn s =>
        raises ("reject invalid GPX: " ^ s, isCode E.FormatError, fn () => ignore (Gpx.parse s))) badXmls;
      raises ("reject XML depth bomb", isCode E.LimitExceeded, fn () =>
        ignore (Gpx.parseWith {limits = GisLimits.strict} depthBomb));
      raises ("reject XML entity expansion bomb", isCode E.LimitExceeded, fn () =>
        ignore (Gpx.parse entityBomb));
      raises ("reject XXE external entity", isCode E.FormatError, fn () =>
        ignore (Gpx.parse xxeBomb));
      raises ("reject maxCoords limit exceeded", isCode E.LimitExceeded, fn () =>
        ignore (Gpx.parseWith {limits = strictCoordLim} manyWpts));
      raises ("reject maxInputBytes limit exceeded", isCode E.LimitExceeded, fn () =>
        ignore (Gpx.parseWith {limits = tinyBytesLim} "<gpx version=\"1.1\" creator=\"long-creator-name\"/>"))
    end

  fun testAuditRegressions () =
    let
      val sciDoc = Gpx.parse "<gpx version=\"1.1\" creator=\"t\"><wpt lat=\"1.e1\" lon=\"2.5e1\"><ele>1.e2</ele></wpt></gpx>"
      val wSci = hd (#waypoints sciDoc)
      val partLim : GisLimits.limits = {
        maxCoords = 100, maxRings = 16, maxParts = 2, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 65536, maxGridCells = 64, maxBufferSegments = 64, maxOverlayNodes = 64
      }
      val manyEmptyTrks = "<gpx version=\"1.1\" creator=\"t\"><trk/><trk/><trk/></gpx>"
    in
      check ("1.e1 latitude parsed as 10.0", approx (#lat wSci, 10.0));
      check ("1.e2 elevation parsed as 100.0",
        case #ele wSci of SOME e => approx (e, 100.0) | NONE => false);
      raises ("rejects trailing junk in float attribute", isCode E.FormatError, fn () =>
        ignore (Gpx.parse "<gpx version=\"1.1\" creator=\"t\"><wpt lat=\"10.5abc\" lon=\"0\"/></gpx>"));
      raises ("rejects trailing junk in int element", isCode E.FormatError, fn () =>
        ignore (Gpx.parse "<gpx version=\"1.1\" creator=\"t\"><wpt lat=\"10\" lon=\"0\"><sat>5x</sat></wpt></gpx>"));
      raises ("rejects inverted bounds minlat > maxlat", isCode E.FormatError, fn () =>
        ignore (Gpx.parse "<gpx version=\"1.1\" creator=\"t\"><metadata><bounds minlat=\"20\" minlon=\"0\" maxlat=\"10\" maxlon=\"1\"/></metadata></gpx>"));
      raises ("enforces maxParts on empty <trk/> elements", isCode E.LimitExceeded, fn () =>
        ignore (Gpx.parseWith {limits = partLim} manyEmptyTrks));
      raises ("rejects overflowing M timestamp in fromGeoGeom", isCode E.FormatError, fn () =>
        ignore (Gpx.fromGeoGeom {creator = "t", name = NONE} (G.point (G.xym (1.0, 2.0, 1.0e308)))))
    end

  val tests =
    Test.describe "gis/io/gpx"
      [Test.it "gpx-1.1-roundtrip" testGpx11RoundTrip,
       Test.it "gpx-1.0-and-file" testGpx10AndFile,
       Test.it "geogeom-conversions" testGeoGeomConversions,
       Test.it "errors-and-bombs" testErrorsAndBombs,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GisGpxMain = Main (struct val name = "gis/io/gpx" val tests = GisGpxTests.tests end)
val () = GisGpxMain.main ()
