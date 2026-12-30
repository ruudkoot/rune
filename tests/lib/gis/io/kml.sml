(* libraries: test/unit zip xml io gis gis/io *)
(* Unit tests for Kml (OGC KML 2.2, KMZ archives, GeoGeom conversion, and
   XML/ZIP bomb limits) (docs/plans/lib/gis.md, M10). *)
structure GisKmlTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun testKml22RoundTrip () =
    let
      val st : Kml.style = {
        id = SOME "blueLine",
        lineStyle = SOME {color = SOME "ffff0000", width = SOME 2.5},
        polyStyle = SOME {color = SOME "7f00ff00", fill = SOME true, outline = SOME true},
        iconStyle = SOME {color = SOME "ffffffff", scale = SOME 1.1, href = SOME "https://example.org/pin.png"}
      }
      val sm : Kml.style_map = {
        id = SOME "map1",
        normalUrl = SOME "#blueLine",
        highlightUrl = SOME "#blueLine"
      }
      val outer = Vector.fromList [G.xyz (0.0, 0.0, 10.0), G.xyz (4.0, 0.0, 10.0),
                                   G.xyz (4.0, 4.0, 10.0), G.xyz (0.0, 4.0, 10.0), G.xyz (0.0, 0.0, 10.0)]
      val hole = Vector.fromList [G.xyz (1.0, 1.0, 10.0), G.xyz (1.0, 2.0, 10.0),
                                  G.xyz (2.0, 2.0, 10.0), G.xyz (2.0, 1.0, 10.0), G.xyz (1.0, 1.0, 10.0)]
      val pm1 : Kml.placemark = {
        id = SOME "pm1",
        name = SOME "Zone A",
        description = SOME "Polygon with hole",
        visibility = SOME true,
        styleUrl = SOME "#map1",
        inlineStyle = NONE,
        extendedData = SOME {
          data = [{name = "pop", displayName = SOME "Population", value = "1234"}],
          schemaData = [("#schema1", [{name = "code", value = "A1"}])]
        },
        geometry = SOME (Kml.KmlMultiGeometry [
          Kml.KmlPoint {coord = G.xyz (2.0, 2.0, 50.0), extrude = true, altitudeMode = SOME Kml.RelativeToGround},
          Kml.KmlPolygon {outer = outer, inner = Vector.fromList [hole],
                          extrude = false, tessellate = true, altitudeMode = SOME Kml.Absolute}
        ])
      }
      val doc : Kml.t = {
        styles = [],
        styleMaps = [],
        features = [
          Kml.Document {
            id = SOME "doc1",
            name = SOME "Root Doc",
            description = NONE,
            styles = [st],
            styleMaps = [sm],
            features = [
              Kml.Folder {
                id = SOME "fld1",
                name = SOME "Layer 1",
                description = NONE,
                visibility = SOME true,
                openFolder = SOME false,
                styles = [],
                styleMaps = [],
                features = [Kml.Placemark pm1]
              }
            ]
          }
        ]
      }
      val xml = Kml.toStringWith {pretty = true, writeXmlDecl = true} doc
      val parsed = Kml.parse xml
    in
      check ("KML root Document parsed",
        case #features parsed of
          [Kml.Document d] =>
            #name d = SOME "Root Doc"
            andalso length (#styles d) = 1
            andalso length (#styleMaps d) = 1
            andalso (case #features d of
                       [Kml.Folder f] =>
                         #name f = SOME "Layer 1"
                         andalso #openFolder f = SOME false
                         andalso (case #features f of
                                    [Kml.Placemark p] =>
                                      #id p = SOME "pm1"
                                      andalso #styleUrl p = SOME "#map1"
                                      andalso isSome (#extendedData p)
                                      andalso isSome (#geometry p)
                                  | _ => false)
                     | _ => false)
        | _ => false);
      let
        val feats = Kml.toFeatures parsed
      in
        check ("toFeatures extracts ExtendedData props",
          case feats of
            [f] =>
              #id f = SOME "pm1"
              andalso List.exists (fn (k, v) => k = "pop" andalso v = "1234") (#props f)
              andalso List.exists (fn (k, v) => k = "code" andalso v = "A1") (#props f)
          | _ => false)
      end
    end

  fun testKmzRoundTripAndRootSelection () =
    let
      val g = G.withSrid (SOME 4326) (G.polygon {
        exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (2.0, 0.0), G.xy (2.0, 2.0), G.xy (0.0, 2.0), G.xy (0.0, 0.0)],
        holes = Vector.fromList []
      })
      val kml = Kml.fromGeoGeom {name = SOME "Box"} g
      val kmzBytes = Kml.toKmzBytes kml
      val back = Kml.fromKmzBytes kmzBytes
      val tmpPath = "/tmp/m10_kml_test.kmz"
      val () = Kml.toKmzFile tmpPath kml
      val fromFile = Kml.fromKmzFile tmpPath
      val () = FileIo.removeTree tmpPath

      (* Archive with nested KML + doc.kml should select doc.kml *)
      val kmlDocXml = Byte.stringToBytes (Kml.toString (Kml.fromGeoGeom {name = SOME "Preferred"} (G.point (G.xy (10.0, 20.0)))))
      val kmlOtherXml = Byte.stringToBytes (Kml.toString (Kml.fromGeoGeom {name = SOME "Other"} (G.point (G.xy (0.0, 0.0)))))
      val customKmz = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "sub/extra.kml", data = kmlOtherXml},
        {header = Zip.makeEntryHeader "doc.kml", data = kmlDocXml}
      ]
      val chosen = Kml.fromKmzBytes customKmz
      val chosenFeats = Kml.toFeatures chosen
    in
      check ("KMZ roundtrip preserves polygon",
        G.equalsExact 1.0e~9 (Kml.toGeoGeom back, g));
      check ("KMZ file write/read roundtrip",
        G.equalsExact 1.0e~9 (Kml.toGeoGeom fromFile, g));
      check ("KMZ prefers doc.kml over nested .kml entries",
        case chosenFeats of
          [f] => List.exists (fn (k, v) => k = "name" andalso v = "Preferred") (#props f)
        | _ => false)
    end

  fun testGeoGeomAllTypes () =
    let
      val pts = G.withSrid (SOME 4326) (G.multiPoint (Vector.fromList [G.xy (1.0, 2.0), G.xy (3.0, 4.0)]))
      val lines = G.withSrid (SOME 4326) (G.multiLineString (Vector.fromList [
        Vector.fromList [G.xy (0.0, 0.0), G.xy (1.0, 1.0)],
        Vector.fromList [G.xy (2.0, 2.0), G.xy (3.0, 3.0)]
      ]))
      val polys = G.withSrid (SOME 4326) (G.multiPolygon (Vector.fromList [
        {exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (1.0, 0.0), G.xy (1.0, 1.0), G.xy (0.0, 0.0)],
         holes = Vector.fromList []},
        {exterior = Vector.fromList [G.xy (5.0, 5.0), G.xy (6.0, 5.0), G.xy (6.0, 6.0), G.xy (5.0, 5.0)],
         holes = Vector.fromList []}
      ]))
      val gc = G.withSrid (SOME 4326) (G.geometryCollection (Vector.fromList [pts, lines]))
      fun roundtrip g = Kml.toGeoGeom (Kml.parse (Kml.toString (Kml.fromGeoGeom {name = NONE} g)))
    in
      check ("MultiPoint KML roundtrip", G.equalsExact 1.0e~9 (roundtrip pts, pts));
      check ("MultiLineString KML roundtrip", G.equalsExact 1.0e~9 (roundtrip lines, lines));
      check ("MultiPolygon KML roundtrip", G.equalsExact 1.0e~9 (roundtrip polys, polys));
      check ("GeometryCollection KML roundtrip", G.geomTypeName (roundtrip gc) = "GeometryCollection")
    end

  fun testErrorsAndBombs () =
    let
      val badKmls = [
        "<notkml/>",
        "<kml><Placemark><Point><coordinates>999,0</coordinates></Point></Placemark></kml>",
        "<kml><Placemark><Point><coordinates>0,95</coordinates></Point></Placemark></kml>",
        "<kml><Placemark><Point><coordinates>NaN,0</coordinates></Point></Placemark></kml>",
        "<kml><Placemark><Polygon><innerBoundaryIs><LinearRing><coordinates>0,0 1,0 1,1 0,0</coordinates></LinearRing></innerBoundaryIs></Polygon></Placemark></kml>"
      ]
      val noKmlZip = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "readme.txt", data = Byte.stringToBytes "hello"}
      ]
      (* Zip bomb: large compressible payload exceeding strict maxInputBytes *)
      val bigKmlPayload =
        "<kml><Document>" ^
        String.concat (List.tabulate (4000, fn _ => "<Placemark><Point><coordinates>1,2</coordinates></Point></Placemark>")) ^
        "</Document></kml>"
      val zipBomb = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "doc.kml", data = Byte.stringToBytes bigKmlPayload}
      ]
      fun mkDeep 0 = "<Point><coordinates>1,2</coordinates></Point>"
        | mkDeep k = "<MultiGeometry>" ^ mkDeep (k - 1) ^ "</MultiGeometry>"
      val depthBomb = "<kml><Placemark>" ^ mkDeep 32 ^ "</Placemark></kml>"
      val entityBomb =
        "<?xml version=\"1.0\"?>\n" ^
        "<!DOCTYPE kml [<!ENTITY a \"abcdef\">" ^
        "<!ENTITY b \"&a;&a;&a;&a;&a;\">" ^
        "<!ENTITY c \"&b;&b;&b;&b;&b;\">" ^
        "<!ENTITY d \"&c;&c;&c;&c;&c;\">]>\n" ^
        "<kml><Document><name>&d;</name></Document></kml>"
      val xxeBomb =
        "<?xml version=\"1.0\"?>\n" ^
        "<!DOCTYPE kml [<!ENTITY ext SYSTEM \"file:///etc/passwd\">]>\n" ^
        "<kml><Placemark id=\"&ext;\"/></kml>"
      val xxeContent =
        "<?xml version=\"1.0\"?>\n" ^
        "<!DOCTYPE kml [<!ENTITY ext SYSTEM \"file:///etc/passwd\">]>\n" ^
        "<kml><Document><name>&ext;</name></Document></kml>"
    in
      List.app (fn s =>
        raises ("reject invalid KML: " ^ s, isCode E.FormatError, fn () => ignore (Kml.parse s))) badKmls;
      raises ("reject KMZ with no .kml entry", isCode E.FormatError, fn () =>
        ignore (Kml.fromKmzBytes noKmlZip));
      raises ("reject non-zip bytes as KMZ", isCode E.FormatError, fn () =>
        ignore (Kml.fromKmzBytes (Byte.stringToBytes "not a zip")));
      raises ("reject KMZ exceeding maxInputBytes", isCode E.LimitExceeded, fn () =>
        ignore (Kml.fromKmzBytesWith {limits = GisLimits.strict} zipBomb));
      raises ("reject KML depth bomb", isCode E.LimitExceeded, fn () =>
        ignore (Kml.parseWith {limits = GisLimits.strict} depthBomb));
      raises ("reject KML entity bomb", isCode E.LimitExceeded, fn () =>
        ignore (Kml.parse entityBomb));
      raises ("reject KML XXE external entity in attr", isCode E.FormatError, fn () =>
        ignore (Kml.parse xxeBomb));
      check ("KML XXE external entity in content is never resolved",
        case #features (Kml.parse xxeContent) of
          [Kml.Document {name = SOME n, ...}] => not (String.isSubstring "root" n)
        | _ => false)
    end

  fun testAuditRegressions () =
    let
      val sciKml = Kml.parse "<kml><Placemark><Point><coordinates>1.e1,2.e1,1.e2</coordinates></Point></Placemark></kml>"
      val sciGeom = Kml.toGeoGeom sciKml
      val gxTrackXml =
        "<kml xmlns=\"http://www.opengis.net/kml/2.2\" xmlns:gx=\"http://www.google.com/kml/ext/2.2\">" ^
        "<Placemark><name>Flight</name><gx:Track>" ^
        "<when>2026-01-01T00:00:00Z</when><when>2026-01-01T00:01:00Z</when>" ^
        "<gx:coord>4.9 52.3 10</gx:coord><gx:coord>5.0 52.4 20</gx:coord>" ^
        "</gx:Track></Placemark></kml>"
      val gxGeom = Kml.toGeoGeom (Kml.parse gxTrackXml)
      val partLim : GisLimits.limits = {
        maxCoords = 100, maxRings = 16, maxParts = 2, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 65536, maxGridCells = 64, maxBufferSegments = 64, maxOverlayNodes = 64
      }
      val manyPlacemarks = "<kml><Placemark/><Placemark/><Placemark/></kml>"
      val traversalKmz = Zip.createBytes Zip.defaultWriteOptions [
        {header = Zip.makeEntryHeader "../doc.kml", data = Byte.stringToBytes "<kml/>"}
      ]
    in
      check ("1.e1,2.e1,1.e2 parsed as (10,20,100)",
        G.equalsExact 1.0e~9 (sciGeom, G.withSrid (SOME 4326) (G.point (G.xyz (10.0, 20.0, 100.0)))));
      check ("gx:Track decoded as 3D LineString with 2 points",
        G.geomTypeName gxGeom = "LineString" andalso G.coordCount gxGeom = 2 andalso #dim gxGeom = G.XYZ);
      raises ("rejects trailing junk in KML coordinate", isCode E.FormatError, fn () =>
        ignore (Kml.parse "<kml><Placemark><Point><coordinates>10.5abc,20</coordinates></Point></Placemark></kml>"));
      raises ("rejects <4-coord LinearRing", isCode E.FormatError, fn () =>
        ignore (Kml.parse "<kml><Placemark><Polygon><outerBoundaryIs><LinearRing><coordinates>0,0 1,0 0,0</coordinates></LinearRing></outerBoundaryIs></Polygon></Placemark></kml>"));
      raises ("enforces maxParts on empty Placemarks", isCode E.LimitExceeded, fn () =>
        ignore (Kml.parseWith {limits = partLim} manyPlacemarks));
      raises ("rejects path traversal entry in KMZ", isCode E.FormatError, fn () =>
        ignore (Kml.fromKmzBytes traversalKmz))
    end

  val tests =
    Test.describe "gis/io/kml"
      [Test.it "kml-2.2-roundtrip" testKml22RoundTrip,
       Test.it "kmz-roundtrip-and-root" testKmzRoundTripAndRootSelection,
       Test.it "geogeom-all-types" testGeoGeomAllTypes,
       Test.it "errors-and-bombs" testErrorsAndBombs,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GisKmlMain = Main (struct val name = "gis/io/kml" val tests = GisKmlTests.tests end)
val () = GisKmlMain.main ()
