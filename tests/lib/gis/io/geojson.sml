(* libraries: test/unit gis gis/io json io *)
(* Unit tests for GeoJson (RFC 7946, foreign members, right-hand rule, antimeridian,
   RFC 8142 GeoJSONSeq, NDJSON, and O(1)-memory streaming) (docs/plans/lib/gis.md, M9). *)
structure GisGeoJsonTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure L = GisLimits
  structure G = GeoGeom
  structure GJ = GeoJson

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun isLimitOrFormat (E.GisError {code = E.LimitExceeded, ...}) = true
    | isLimitOrFormat (E.GisError {code = E.FormatError, ...}) = true
    | isLimitOrFormat _ = false

  fun signedArea (ring : G.coord vector) : real =
    let val n = Vector.length ring in
      if n < 3 then 0.0
      else
        let
          fun loop (i, acc) =
            if i >= n then acc * 0.5
            else
              let
                val j = if i + 1 = n then 0 else i + 1
                val p = Vector.sub (ring, i)
                val q = Vector.sub (ring, j)
              in
                loop (i + 1, acc + (#x p * #y q - #x q * #y p))
              end
        in
          loop (0, 0.0)
        end
    end

  fun testAllGeometryTypes () =
    let
      val geoms = [
        G.empty G.XY (G.Point NONE),
        G.point (G.xy (~122.4194, 37.7749)),
        G.point (G.xyz (10.0, 20.0, 150.5)),
        G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (3.0, 4.0)]),
        G.polygon {
          exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (10.0, 0.0), G.xy (10.0, 10.0), G.xy (0.0, 10.0), G.xy (0.0, 0.0)],
          holes = Vector.fromList [Vector.fromList [G.xy (2.0, 2.0), G.xy (2.0, 4.0), G.xy (4.0, 4.0), G.xy (4.0, 2.0), G.xy (2.0, 2.0)]]
        },
        G.multiPoint (Vector.fromList [G.xy (1.0, 2.0), G.xy (3.0, 4.0)]),
        G.multiLineString (Vector.fromList [
          Vector.fromList [G.xy (0.0, 0.0), G.xy (1.0, 1.0)],
          Vector.fromList [G.xy (2.0, 2.0), G.xy (3.0, 3.0)]
        ]),
        G.multiPolygon (Vector.fromList [{
          exterior = Vector.fromList [G.xy (0.0, 0.0), G.xy (2.0, 0.0), G.xy (2.0, 2.0), G.xy (0.0, 2.0), G.xy (0.0, 0.0)],
          holes = Vector.fromList []
        }]),
        G.geometryCollection (Vector.fromList [
          G.point (G.xy (1.0, 2.0)),
          G.lineString (Vector.fromList [G.xy (0.0, 0.0), G.xy (5.0, 5.0)])
        ])
      ]
    in
      List.app (fn g =>
        let
          val enc = GJ.encodeGeom g
          val dec = GJ.decodeGeom enc
        in
          check ("GeoJson roundtrip " ^ G.geomTypeName g, G.equalsExact 1.0e~12 (g, dec))
        end) geoms
    end

  fun testFeatureForeignAndBbox () =
    let
      val raw =
        "{\"type\":\"FeatureCollection\",\"bbox\":[0,0,5,5],\"customTop\":\"meta\"," ^
        "\"features\":[{\"type\":\"Feature\",\"id\":42,\"geometry\":{\"type\":\"Point\",\"coordinates\":[1,2]}," ^
        "\"properties\":{\"name\":\"Alpha\"},\"color\":\"#ff0000\"}," ^
        "{\"type\":\"Feature\",\"id\":\"f2\",\"geometry\":null,\"properties\":null,\"tag\":true}]}"
      val obj = GJ.decode raw
      val reEnc = GJ.encode obj
      val obj2 = GJ.decode reEnc
    in
      case obj2 of
        GJ.FeatureCollectionObject {features, bbox, foreign} =>
          (check ("FeatureCollection has 2 features", List.length features = 2);
           check ("FeatureCollection preserves bbox",
             case bbox of SOME b => Real.== (#maxX b, 5.0) | NONE => false);
           check ("FeatureCollection preserves foreign member",
             foreign = [("customTop", Json.String "meta")]);
           case features of
             [f1, f2] =>
               (check ("f1 numeric id preserved", #id f1 = SOME (GJ.NumberId "42"));
                check ("f1 foreign preserved", #foreign f1 = [("color", Json.String "#ff0000")]);
                check ("f2 string id preserved", #id f2 = SOME (GJ.StringId "f2"));
                check ("f2 null geometry preserved", not (isSome (#geometry f2)));
                check ("f2 null properties decoded as empty", List.null (#properties f2));
                check ("f2 foreign preserved", #foreign f2 = [("tag", Json.Bool true)]))
           | _ => check ("expected 2 features", false))
      | _ => check ("expected FeatureCollectionObject", false)
    end

  fun testStrictRfc7946WindingAndAntimeridian () =
    let
      (* CW exterior and CCW hole -> strictRfc7946Options fixes to CCW exterior and CW hole *)
      val cwExt = Vector.fromList [G.xy (0.0, 0.0), G.xy (0.0, 10.0), G.xy (10.0, 10.0), G.xy (10.0, 0.0), G.xy (0.0, 0.0)]
      val ccwHole = Vector.fromList [G.xy (2.0, 2.0), G.xy (4.0, 2.0), G.xy (4.0, 4.0), G.xy (2.0, 4.0), G.xy (2.0, 2.0)]
      val badPoly = G.polygon {exterior = cwExt, holes = Vector.fromList [ccwHole]}
      val enc = GJ.encodeGeomWith GJ.strictRfc7946Options badPoly
      val dec = GJ.decodeGeom enc
      val crossLine = G.lineString (Vector.fromList [G.xy (170.0, 0.0), G.xy (~170.0, 0.0)])
      val splitEnc = GJ.encodeGeomWith GJ.strictRfc7946Options crossLine
      val splitDec = GJ.decodeGeom splitEnc
    in
      case #geom dec of
        G.Polygon (SOME {exterior, holes}) =>
          (check ("normalized exterior ring is CCW (area > 0)", signedArea exterior > 0.0);
           check ("normalized hole ring is CW (area < 0)", signedArea (Vector.sub (holes, 0)) < 0.0))
      | _ => check ("expected Polygon", false);
      check ("antimeridian line split into 2 parts", G.partCount splitDec = 2)
    end

  fun testStreamingSeqNdjsonAndFc () =
    let
      val feats = List.tabulate (120, fn i =>
        GJ.makeFeature (
          SOME (G.point (G.xy (Real.fromInt i * 0.5, Real.fromInt i * ~0.25))),
          [("idx", Json.int i), ("label", Json.String ("feature-" ^ Int.toString i ^ "-" ^ CharVector.tabulate (200, fn _ => #"x")))]
        ))
      (* Streaming writer -> GeoJsonSeq *)
      val (sinkSeq, finSeq) = ByteSink.toBytes ()
      val wSeq = GJ.openStreamWriter {format = GJ.GeoJsonSeq, options = GJ.defaultOptions} sinkSeq
      val _ = List.app (fn f => GJ.writeFeature (wSeq, f)) feats
      val _ = GJ.closeStreamWriter wSeq
      val seqBytes = finSeq ()

      (* Streaming writer -> Ndjson *)
      val (sinkNd, finNd) = ByteSink.toBytes ()
      val wNd = GJ.openStreamWriter {format = GJ.Ndjson, options = GJ.defaultOptions} sinkNd
      val _ = List.app (fn f => GJ.writeFeature (wNd, f)) feats
      val _ = GJ.closeStreamWriter wNd
      val ndBytes = finNd ()

      (* Streaming reader -> fold over > 16 KiB source *)
      val seqCount = GJ.foldStreamFeatures {format = GJ.GeoJsonSeq, options = GJ.defaultOptions}
        (ByteSource.fromBytes seqBytes) (fn (_, c) => c + 1) 0
      val ndCount = GJ.foldStreamFeatures {format = GJ.Ndjson, options = GJ.defaultOptions}
        (ByteSource.fromBytes ndBytes) (fn (_, c) => c + 1) 0

      (* Streaming FeatureCollection reader *)
      val fcStr = GJ.encodeFeatures feats
      val rFc = GJ.openFeatureCollectionReader GJ.defaultOptions (ByteSource.fromBytes (Byte.stringToBytes fcStr))
      fun drain (acc) =
        case GJ.nextFeature rFc of
          NONE => (GJ.closeStreamReader rFc; acc)
        | SOME _ => drain (acc + 1)
      val fcCount = drain 0
    in
      check ("GeoJSONSeq starts with 0x1E", Word8Vector.sub (seqBytes, 0) = 0wx1E);
      check ("GeoJSONSeq stream read count = 120", seqCount = 120);
      check ("NDJSON stream read count = 120", ndCount = 120);
      check ("FeatureCollection stream read count = 120", fcCount = 120);
      check ("decodeSeq roundtrip count", List.length (GJ.decodeSeq (Byte.bytesToString seqBytes)) = 120);
      check ("decodeNdjson roundtrip count", List.length (GJ.decodeNdjson (Byte.bytesToString ndBytes)) = 120)
    end

  fun testLimitsAndErrors () =
    let
      val tinyLim : L.limits = {
        maxCoords = 3, maxRings = 4, maxParts = 4, maxNestingDepth = 4,
        maxInputBytes = IntInf.fromInt 1024, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
      }
      val tinyOpts : GJ.options = {
        limits = tinyLim, normalizeWinding = false, splitAntimeridian = false,
        emitBbox = false, precision = NONE
      }
      val deepJson = "{\"type\":\"GeometryCollection\",\"geometries\":[{\"type\":\"GeometryCollection\",\"geometries\":[{\"type\":\"GeometryCollection\",\"geometries\":[{\"type\":\"GeometryCollection\",\"geometries\":[]}]}]}]}"
      val manyCoords = "{\"type\":\"LineString\",\"coordinates\":[[0,0],[1,1],[2,2],[3,3]]}"
    in
      raises ("rejects nesting depth > limit", isLimitOrFormat, fn () =>
        ignore (GJ.decodeWith tinyOpts deepJson));
      raises ("rejects coord count > maxCoords", isCode E.LimitExceeded, fn () =>
        ignore (GJ.decodeWith tinyOpts manyCoords));
      raises ("rejects invalid geometry type", isCode E.FormatError, fn () =>
        ignore (GJ.decode "{\"type\":\"Bogus\",\"coordinates\":[0,0]}"));
      raises ("rejects invalid bbox length", isCode E.FormatError, fn () =>
        ignore (GJ.decode "{\"type\":\"Point\",\"coordinates\":[0,0],\"bbox\":[0,0,1]}"));
      raises ("rejects non-finite coordinate on encode", isCode E.InvalidGeometry, fn () =>
        ignore (GJ.encodeGeom (G.point (G.xy (Real.posInf, 0.0)))))
    end

  fun testAuditRegressions () =
    let
      val ringLim : L.limits = {
        maxCoords = 100, maxRings = 2, maxParts = 10, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 8192, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
      }
      val ringOpts : GJ.options = {
        limits = ringLim, normalizeWinding = false, splitAntimeridian = false,
        emitBbox = false, precision = NONE
      }
      val sq = "[[[0,0],[1,0],[1,1],[0,1],[0,0]]]"
      val threePolys = "{\"type\":\"MultiPolygon\",\"coordinates\":[" ^ sq ^ "," ^ sq ^ "," ^ sq ^ "]}"
      val mixedFc =
        "{\"type\":\"FeatureCollection\",\"features\":[" ^
        "{\"type\":\"Feature\",\"geometry\":{\"type\":\"Point\",\"coordinates\":[0,0]},\"properties\":{}}," ^
        "{\"type\":\"Feature\",\"geometry\":{\"type\":\"Point\",\"coordinates\":[1,2,3]},\"properties\":{}}]}"
      val mixedGeom = GJ.decodeGeom mixedFc
    in
      raises ("rejects unclosed Polygon LinearRing", isCode E.FormatError, fn () =>
        ignore (GJ.decode "{\"type\":\"Polygon\",\"coordinates\":[[[0,0],[1,0],[1,1],[0,1]]]}"));
      raises ("rejects <4-coord Polygon LinearRing", isCode E.FormatError, fn () =>
        ignore (GJ.decode "{\"type\":\"Polygon\",\"coordinates\":[[[0,0],[1,0],[0,0]]]}"));
      raises ("rejects 1-point LineString", isCode E.FormatError, fn () =>
        ignore (GJ.decode "{\"type\":\"LineString\",\"coordinates\":[[0,0]]}"));
      raises ("rejects 1-coord Position", isCode E.FormatError, fn () =>
        ignore (GJ.decode "{\"type\":\"Point\",\"coordinates\":[0]}"));
      raises ("rejects non-numeric 3rd/6th element in 6-element bbox", isCode E.FormatError, fn () =>
        ignore (GJ.decode "{\"type\":\"Point\",\"coordinates\":[0,0],\"bbox\":[0,0,\"bad\",1,1,2]}"));
      raises ("rejects inverted minY > maxY bbox", isCode E.FormatError, fn () =>
        ignore (GJ.decode "{\"type\":\"Point\",\"coordinates\":[0,0],\"bbox\":[0,5,1,2]}"));
      raises ("rejects duplicate structural GeoJSON key", isCode E.FormatError, fn () =>
        ignore (GJ.decode "{\"type\":\"Point\",\"type\":\"LineString\",\"coordinates\":[0,0]}"));
      raises ("enforces cumulative maxRings across MultiPolygon", isCode E.LimitExceeded, fn () =>
        ignore (GJ.decodeWith ringOpts threePolys));
      raises ("rejects non-RFC number 1.e5 in direct fromJson", isCode E.FormatError, fn () =>
        ignore (GJ.fromJson GJ.defaultOptions (Json.Object [
          ("type", Json.String "Point"),
          ("coordinates", Json.Array [Json.Number "1.e5", Json.Number "2"])
        ])));
      check ("mixed 2D/3D FeatureCollection preserves XYZ dim in decodeGeom",
        #dim mixedGeom = G.XYZ);
      raises ("rejects trailing garbage in streaming FeatureCollection", isCode E.FormatError, fn () =>
        let
          val r = GJ.openFeatureCollectionReader GJ.defaultOptions
            (ByteSource.fromBytes (Byte.stringToBytes "{\"type\":\"FeatureCollection\",\"features\":[]} 123"))
          fun drain () = case GJ.nextFeature r of NONE => () | SOME _ => drain ()
        in drain () end)
    end

  val tests =
    Test.describe "gis/io/geojson"
      [Test.it "all-geometry-types" testAllGeometryTypes,
       Test.it "feature-foreign-and-bbox" testFeatureForeignAndBbox,
       Test.it "strict-rfc7946-winding-and-antimeridian" testStrictRfc7946WindingAndAntimeridian,
       Test.it "streaming-seq-ndjson-and-fc" testStreamingSeqNdjsonAndFc,
       Test.it "limits-and-errors" testLimitsAndErrors,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GisGeoJsonMain = Main (struct val name = "gis/io/geojson" val tests = GisGeoJsonTests.tests end)
val () = GisGeoJsonMain.main ()
