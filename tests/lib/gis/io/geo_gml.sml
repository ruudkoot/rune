(* libraries: test/unit xml io gis gis/io *)
(* Unit tests for GeoGml (OGC GML 3.2 Simple Features Profile geometry and
   FeatureCollection codec, SRS/axis-order handling, and XML limits)
   (docs/plans/lib/gis.md, M10). *)
structure GisGeoGmlTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun testSrsAndAxisOrder () =
    let
      val i4326 = GeoGml.parseSrsName "urn:ogc:def:crs:EPSG::4326"
      val iHttp = GeoGml.parseSrsName "http://www.opengis.net/def/crs/EPSG/0/4326"
      val iCrs84 = GeoGml.parseSrsName "urn:ogc:def:crs:OGC:1.3:CRS84"
      val i3857 = GeoGml.parseSrsName "EPSG:3857"

      (* In EPSG:4326 AuthorityOrder, GML pos is (lat, lon) = (52.37, 4.89). *)
      val gml4326 =
        "<gml:Point xmlns:gml=\"http://www.opengis.net/gml/3.2\" srsName=\"urn:ogc:def:crs:EPSG::4326\">" ^
        "<gml:pos>52.37 4.89</gml:pos></gml:Point>"
      val pAuth = GeoGml.parseGeom gml4326
      val pLonLat = GeoGml.parseGeomWith
        {limits = GisLimits.defaults, axisOrder = GeoGml.ForceLonLat, arcSegments = 16, arcTolerance = NONE}
        gml4326
      val serializedAuth = GeoGml.toGeomString pAuth
      val reparsedAuth = GeoGml.parseGeom serializedAuth
    in
      check ("parseSrsName URN EPSG:4326",
        #srid i4326 = SOME 4326 andalso #swapAxes i4326 andalso isSome (#crs i4326));
      check ("parseSrsName HTTP EPSG:4326",
        #srid iHttp = SOME 4326 andalso #swapAxes iHttp);
      check ("parseSrsName CRS84 does not swap axes",
        #srid iCrs84 = SOME 4326 andalso not (#swapAxes iCrs84));
      check ("parseSrsName EPSG:3857 does not swap axes",
        #srid i3857 = SOME 3857 andalso not (#swapAxes i3857));
      check ("formatSrsName variants",
        GeoGml.formatSrsName GeoGml.UrnOgc 4326 = "urn:ogc:def:crs:EPSG::4326"
        andalso GeoGml.formatSrsName GeoGml.HttpOgc 3857 = "http://www.opengis.net/def/crs/EPSG/0/3857"
        andalso GeoGml.formatSrsName GeoGml.ShortEpsg 28992 = "EPSG:28992");
      check ("AuthorityOrder swaps EPSG:4326 lat/lon into GIS (lon, lat)",
        G.equalsExact 1.0e~12 (pAuth, G.withSrid (SOME 4326) (G.point (G.xy (4.89, 52.37)))));
      check ("ForceLonLat preserves raw (x, y) order",
        G.equalsExact 1.0e~12 (pLonLat, G.withSrid (SOME 4326) (G.point (G.xy (52.37, 4.89)))));
      check ("Serialized EPSG:4326 GML emits lat lon and roundtrips",
        String.isSubstring "52.37 4.89" serializedAuth andalso G.equalsExact 1.0e~12 (reparsedAuth, pAuth))
    end

  fun testAllGeometryTypes () =
    let
      val pt3d = G.withSrid (SOME 3857) (G.point (G.xyz (100.0, 200.0, 50.0)))
      val line = G.withSrid (SOME 3857) (G.lineString (Vector.fromList [
        G.xy (0.0, 0.0), G.xy (10.0, 10.0), G.xy (20.0, 0.0)
      ]))
      val poly = G.withSrid (SOME 3857) (G.polygon {
        exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (10.0, 0.0), G.xy (10.0, 10.0), G.xy (0.0, 10.0), G.xy (0.0, 0.0)],
        holes = Vector.fromList [Vector.fromList [G.xy (2.0, 2.0), G.xy (2.0, 4.0), G.xy (4.0, 4.0), G.xy (4.0, 2.0), G.xy (2.0, 2.0)]]
      })
      val mpt = G.withSrid (SOME 3857) (G.multiPoint (Vector.fromList [G.xy (1.0, 2.0), G.xy (3.0, 4.0)]))
      val mline = G.withSrid (SOME 3857) (G.multiLineString (Vector.fromList [
        Vector.fromList [G.xy (0.0, 0.0), G.xy (1.0, 1.0)],
        Vector.fromList [G.xy (2.0, 2.0), G.xy (3.0, 3.0)]
      ]))
      val mpoly = G.withSrid (SOME 3857) (G.multiPolygon (Vector.fromList [
        {exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (2.0, 0.0), G.xy (2.0, 2.0), G.xy (0.0, 0.0)], holes = Vector.fromList []},
        {exterior = Vector.fromList [G.xy (5.0, 5.0), G.xy (7.0, 5.0), G.xy (7.0, 7.0), G.xy (5.0, 5.0)], holes = Vector.fromList []}
      ]))
      val gc = G.withSrid (SOME 3857) (G.geometryCollection (Vector.fromList [pt3d, line]))

      (* Curve with LineStringSegment + Arc, Surface with PolygonPatch, and GML 2 coordinates *)
      val curveXml =
        "<gml:Curve xmlns:gml=\"http://www.opengis.net/gml/3.2\" srsName=\"EPSG:3857\">" ^
        "  <gml:segments>" ^
        "    <gml:LineStringSegment><gml:posList srsDimension=\"2\">0 0 1 0</gml:posList></gml:LineStringSegment>" ^
        "    <gml:Arc><gml:posList srsDimension=\"2\">1 0 2 1 3 0</gml:posList></gml:Arc>" ^
        "  </gml:segments>" ^
        "</gml:Curve>"
      val surfaceXml =
        "<gml:Surface xmlns:gml=\"http://www.opengis.net/gml/3.2\" srsName=\"EPSG:3857\">" ^
        "  <gml:patches><gml:PolygonPatch>" ^
        "    <gml:exterior><gml:LinearRing><gml:posList>0 0 5 0 5 5 0 5 0 0</gml:posList></gml:LinearRing></gml:exterior>" ^
        "  </gml:PolygonPatch></gml:patches>" ^
        "</gml:Surface>"
      val coordsXml =
        "<gml:LineString xmlns:gml=\"http://www.opengis.net/gml\" srsName=\"CRS:84\">" ^
        "  <gml:coordinates decimal=\".\" cs=\",\" ts=\" \">1.5,2.5 3.5,4.5</gml:coordinates>" ^
        "</gml:LineString>"

      fun rt g = GeoGml.parseGeom (GeoGml.toGeomString g)
      val cGeom = GeoGml.parseGeom curveXml
      val sGeom = GeoGml.parseGeom surfaceXml
      val coordsGeom = GeoGml.parseGeom coordsXml
    in
      check ("GML Point 3D roundtrip", G.equalsExact 1.0e~9 (rt pt3d, pt3d));
      check ("GML LineString roundtrip", G.equalsExact 1.0e~9 (rt line, line));
      check ("GML Polygon with hole roundtrip", G.equalsExact 1.0e~9 (rt poly, poly));
      check ("GML MultiPoint roundtrip", G.equalsExact 1.0e~9 (rt mpt, mpt));
      check ("GML MultiCurve roundtrip", G.equalsExact 1.0e~9 (rt mline, mline));
      check ("GML MultiSurface roundtrip", G.equalsExact 1.0e~9 (rt mpoly, mpoly));
      check ("GML MultiGeometry roundtrip", G.geomTypeName (rt gc) = "GeometryCollection" andalso G.partCount (rt gc) = 2);
      check ("GML Curve linearizes Arc + LineStringSegment",
        G.geomTypeName cGeom = "LineString" andalso G.coordCount cGeom >= 18);
      check ("GML Surface decodes PolygonPatch",
        G.geomTypeName sGeom = "Polygon" andalso G.coordCount sGeom = 5);
      check ("GML coordinates decodes custom cs/ts/decimal",
        G.equalsExact 1.0e~9 (coordsGeom, G.withSrid (SOME 4326) (G.lineString (Vector.fromList [G.xy (1.5, 2.5), G.xy (3.5, 4.5)]))))
    end

  fun testFeatureCollectionRoundTrip () =
    let
      val fc : GeoGml.feature_collection = {
        id = SOME "fc.42",
        srid = SOME 4326,
        bounds = NONE,
        features = [
          {id = SOME "f1",
           geometry = SOME (G.withSrid (SOME 4326) (G.point (G.xy (4.89, 52.37)))),
           props = [("city", "Amsterdam"), ("country", "NL")]},
          {id = SOME "f2",
           geometry = SOME (G.withSrid (SOME 4326) (G.lineString (Vector.fromList [G.xy (2.35, 48.85), G.xy (4.89, 52.37)]))),
           props = [("route", "Paris-AMS")]}
        ]
      }
      val xml = GeoGml.toFeatureCollectionStringWith
        {pretty = true, writeXmlDecl = true, axisOrder = GeoGml.AuthorityOrder,
         srsFormat = GeoGml.UrnOgc, emitBoundedBy = true, idPrefix = "test"}
        fc
      val parsed = GeoGml.parseFeatureCollection xml
      val tmpPath = "/tmp/m10_gml_test.gml"
      val () = GeoGml.writeFile tmpPath fc
      val fromFile = GeoGml.parseFile tmpPath
      val () = FileIo.removeTree tmpPath
    in
      check ("FeatureCollection id and srid preserved",
        #id parsed = SOME "fc.42" andalso #srid parsed = SOME 4326);
      check ("FeatureCollection boundedBy Envelope decoded",
        case #bounds parsed of
          SOME b => Real.abs (#minX b - 2.35) < 1.0e~9 andalso Real.abs (#maxY b - 52.37) < 1.0e~9
        | NONE => false);
      check ("FeatureCollection features and props roundtrip",
        case #features parsed of
          [pf1, pf2] =>
            #id pf1 = SOME "f1"
            andalso List.exists (fn (k, v) => k = "city" andalso v = "Amsterdam") (#props pf1)
            andalso isSome (#geometry pf1)
            andalso (case (#geometry pf1, #geometry (hd (#features fc))) of
                       (SOME a, SOME b) => G.equalsExact 1.0e~9 (a, b)
                     | _ => false)
            andalso #id pf2 = SOME "f2"
            andalso isSome (#geometry pf2)
        | _ => false);
      check ("GML file write/read roundtrip",
        length (#features fromFile) = 2)
    end

  fun testErrorsAndBombs () =
    let
      val badGmls = [
        "<gml:Unknown xmlns:gml=\"http://www.opengis.net/gml/3.2\"/>",
        "<gml:LineString xmlns:gml=\"http://www.opengis.net/gml/3.2\"><gml:posList srsDimension=\"2\">1 2 3</gml:posList></gml:LineString>",
        "<gml:Point xmlns:gml=\"http://www.opengis.net/gml/3.2\"><gml:pos>1 2 3 4 5</gml:pos></gml:Point>",
        "<gml:Point xmlns:gml=\"http://www.opengis.net/gml/3.2\" srsDimension=\"5\"><gml:pos>1 2</gml:pos></gml:Point>",
        "<gml:Polygon xmlns:gml=\"http://www.opengis.net/gml/3.2\"><gml:exterior/></gml:Polygon>"
      ]
      fun mkDeep 0 = "<gml:Point><gml:pos>1 2</gml:pos></gml:Point>"
        | mkDeep k = "<gml:MultiGeometry><gml:geometryMember>" ^ mkDeep (k - 1) ^ "</gml:geometryMember></gml:MultiGeometry>"
      val depthBomb = "<gml:MultiGeometry xmlns:gml=\"http://www.opengis.net/gml/3.2\"><gml:geometryMember>" ^ mkDeep 16 ^ "</gml:geometryMember></gml:MultiGeometry>"
      val entityBomb =
        "<?xml version=\"1.0\"?>\n" ^
        "<!DOCTYPE gml:Point [<!ENTITY a \"12345\">" ^
        "<!ENTITY b \"&a;&a;&a;&a;&a;\">" ^
        "<!ENTITY c \"&b;&b;&b;&b;&b;\">" ^
        "<!ENTITY d \"&c;&c;&c;&c;&c;\">]>\n" ^
        "<gml:Point xmlns:gml=\"http://www.opengis.net/gml/3.2\" srsName=\"&d;\"><gml:pos>1 2</gml:pos></gml:Point>"
      val xxeBomb =
        "<?xml version=\"1.0\"?>\n" ^
        "<!DOCTYPE gml:Point [<!ENTITY ext SYSTEM \"file:///etc/passwd\">]>\n" ^
        "<gml:Point xmlns:gml=\"http://www.opengis.net/gml/3.2\" srsName=\"&ext;\"><gml:pos>1 2</gml:pos></gml:Point>"
      val strictCoordLim : GisLimits.limits = {
        maxCoords = 4, maxRings = 4, maxParts = 4, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 65536, maxGridCells = 64, maxBufferSegments = 64, maxOverlayNodes = 64
      }
      val manyCoords =
        "<gml:LineString xmlns:gml=\"http://www.opengis.net/gml/3.2\"><gml:posList>0 0 1 1 2 2 3 3 4 4</gml:posList></gml:LineString>"
    in
      List.app (fn s =>
        raises ("reject invalid GML: " ^ s, isCode E.FormatError, fn () => ignore (GeoGml.parseGeom s))) badGmls;
      raises ("reject GML nesting depth bomb", isCode E.LimitExceeded, fn () =>
        ignore (GeoGml.parseGeomWith
          {limits = GisLimits.strict, axisOrder = GeoGml.AuthorityOrder, arcSegments = 16, arcTolerance = NONE}
          depthBomb));
      raises ("reject GML entity/DTD bomb", isCode E.LimitExceeded, fn () =>
        ignore (GeoGml.parseGeom entityBomb));
      raises ("reject GML XXE external entity", isCode E.FormatError, fn () =>
        ignore (GeoGml.parseGeom xxeBomb));
      raises ("reject GML exceeding maxCoords", isCode E.LimitExceeded, fn () =>
        ignore (GeoGml.parseGeomWith
          {limits = strictCoordLim, axisOrder = GeoGml.AuthorityOrder, arcSegments = 16, arcTolerance = NONE}
          manyCoords))
    end

  fun testAuditRegressions () =
    let
      val sciPt = GeoGml.parseGeom
        "<gml:Point xmlns:gml=\"http://www.opengis.net/gml/3.2\" srsName=\"CRS:84\"><gml:pos>1.e1 2.e1</gml:pos></gml:Point>"
      val verUrn = GeoGml.parseSrsName "urn:ogc:def:crs:EPSG:9.9:4326"
      val httpsEpsg = GeoGml.parseSrsName "https://www.opengis.net/def/crs/EPSG/0/4326"
      val hugeEpsg = GeoGml.parseSrsName "EPSG:999999999999999999999999"
      val tightLim : GisLimits.limits = {
        maxCoords = 10, maxRings = 4, maxParts = 4, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 65536, maxGridCells = 64, maxBufferSegments = 64, maxOverlayNodes = 64
      }
      val circleXml =
        "<gml:Curve xmlns:gml=\"http://www.opengis.net/gml/3.2\" srsName=\"EPSG:3857\">" ^
        "<gml:segments><gml:Circle><gml:posList srsDimension=\"2\">1 0 0 1 -1 0</gml:posList></gml:Circle></gml:segments></gml:Curve>"
      val manyEmptyFeats =
        "<gml:FeatureCollection xmlns:gml=\"http://www.opengis.net/gml/3.2\" xmlns:sf=\"http://www.opengis.net/sf/2.0\">" ^
        "<gml:featureMember><sf:F/></gml:featureMember>" ^
        "<gml:featureMember><sf:F/></gml:featureMember>" ^
        "<gml:featureMember><sf:F/></gml:featureMember>" ^
        "<gml:featureMember><sf:F/></gml:featureMember>" ^
        "<gml:featureMember><sf:F/></gml:featureMember></gml:FeatureCollection>"
    in
      check ("1.e1 2.e1 parsed as (10, 20)",
        G.equalsExact 1.0e~9 (sciPt, G.withSrid (SOME 4326) (G.point (G.xy (10.0, 20.0)))));
      check ("versioned URN EPSG:9.9:4326 parsed with swapAxes=true",
        #srid verUrn = SOME 4326 andalso #swapAxes verUrn);
      check ("https EPSG URL parsed with swapAxes=true",
        #srid httpsEpsg = SOME 4326 andalso #swapAxes httpsEpsg);
      check ("overflowing EPSG code does not raise Overflow",
        not (isSome (#srid hugeEpsg)));
      raises ("rejects trailing junk in GML pos", isCode E.FormatError, fn () =>
        ignore (GeoGml.parseGeom
          "<gml:Point xmlns:gml=\"http://www.opengis.net/gml/3.2\" srsName=\"CRS:84\"><gml:pos>10abc 20</gml:pos></gml:Point>"));
      raises ("rejects overflowing srsDimension cleanly", isCode E.FormatError, fn () =>
        ignore (GeoGml.parseGeom
          "<gml:Point xmlns:gml=\"http://www.opengis.net/gml/3.2\" srsDimension=\"99999999999999999999\"><gml:pos>1 2</gml:pos></gml:Point>"));
      raises ("enforces maxCoords on linearized GML Circle", isCode E.LimitExceeded, fn () =>
        ignore (GeoGml.parseGeomWith
          {limits = tightLim, axisOrder = GeoGml.AuthorityOrder, arcSegments = 16, arcTolerance = NONE}
          circleXml));
      raises ("enforces maxParts on empty FeatureCollection members", isCode E.LimitExceeded, fn () =>
        ignore (GeoGml.parseFeatureCollectionWith
          {limits = tightLim, axisOrder = GeoGml.AuthorityOrder, arcSegments = 16, arcTolerance = NONE}
          manyEmptyFeats))
    end

  val tests =
    Test.describe "gis/io/geo_gml"
      [Test.it "srs-and-axis-order" testSrsAndAxisOrder,
       Test.it "all-geometry-types" testAllGeometryTypes,
       Test.it "feature-collection-roundtrip" testFeatureCollectionRoundTrip,
       Test.it "errors-and-bombs" testErrorsAndBombs,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GisGeoGmlMain = Main (struct val name = "gis/io/geo_gml" val tests = GisGeoGmlTests.tests end)
val () = GisGeoGmlMain.main ()
