(* libraries: test/unit binary gis gis/io *)
(* Unit tests for Mvt (Mapbox Vector Tiles v2.1 encoder, decoder, dictionary
   dedup, ring winding, feature clipping, and bomb limits) (docs/plans/lib/gis.md, M11). *)
structure GisMvtTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom

  fun isCode code (E.GisError {code = c, ...}) = c = code
    | isCode _ _ = false

  fun testRoundTripAllTypes () =
    let
      val ptFeat : Mvt.feature = {
        id = SOME (IntInf.fromInt 1),
        tags = [("kind", Mvt.StringVal "city"),
                ("pop", Mvt.IntVal (IntInf.fromInt 850000)),
                ("capital", Mvt.BoolVal true),
                ("rank", Mvt.FloatVal 1.5)],
        geomType = Mvt.PointGeom,
        geometry = Mvt.Points (Vector.fromList [(100, 200), (150, 250)])
      }
      val lineFeat : Mvt.feature = {
        id = SOME (IntInf.fromInt 2),
        tags = [("kind", Mvt.StringVal "road"),
                ("lanes", Mvt.UintVal (IntInf.fromInt 4)),
                ("elev", Mvt.SintVal (IntInf.fromInt ~12)),
                ("len", Mvt.DoubleVal 123.25)],
        geomType = Mvt.LineStringGeom,
        geometry = Mvt.Lines (Vector.fromList [
          Vector.fromList [(10, 10), (100, 10), (100, 100)],
          Vector.fromList [(200, 200), (300, 250)]
        ])
      }
      (* Polygon with CW outer ring (positive shoelace in Y-down) and CCW hole (negative shoelace) *)
      val outerRing = Vector.fromList [(0, 0), (1000, 0), (1000, 1000), (0, 1000), (0, 0)]
      val holeRing = Vector.fromList [(200, 200), (200, 400), (400, 400), (400, 200), (200, 200)]
      val polyFeat : Mvt.feature = {
        id = SOME (IntInf.fromInt 3),
        tags = [("kind", Mvt.StringVal "park")],
        geomType = Mvt.PolygonGeom,
        geometry = Mvt.Polygons (Vector.fromList [{exterior = outerRing, holes = Vector.fromList [holeRing]}])
      }
      val lyr : Mvt.layer = {
        version = 2,
        name = "test_layer",
        extent = 4096,
        features = [ptFeat, lineFeat, polyFeat]
      }
      val raw = Mvt.encode {layers = [lyr]}
      val dec = Mvt.decode raw
      val decLyr = hd (#layers dec)
      val decFs = #features decLyr
    in
      check ("layer count preserved", length (#layers dec) = 1);
      check ("layer name/version/extent preserved",
        #name decLyr = "test_layer" andalso #version decLyr = 2 andalso #extent decLyr = 4096);
      check ("3 features decoded", length decFs = 3);
      check ("point feature roundtrip",
        case List.nth (decFs, 0) of
          {id = SOME i, geomType = Mvt.PointGeom, geometry = Mvt.Points pts, tags} =>
            i = IntInf.fromInt 1 andalso Vector.length pts = 2
            andalso Vector.sub (pts, 1) = (150, 250)
            andalso length tags = 4
        | _ => false);
      check ("line feature roundtrip",
        case List.nth (decFs, 1) of
          {geomType = Mvt.LineStringGeom, geometry = Mvt.Lines ls, ...} =>
            Vector.length ls = 2 andalso Vector.length (Vector.sub (ls, 0)) = 3
        | _ => false);
      check ("polygon with hole roundtrip",
        case List.nth (decFs, 2) of
          {geomType = Mvt.PolygonGeom, geometry = Mvt.Polygons ps, ...} =>
            Vector.length ps = 1
            andalso Vector.length (#holes (Vector.sub (ps, 0))) = 1
        | _ => false)
    end

  fun testDictDeduplication () =
    let
      val feats = List.tabulate (100, fn i =>
        {id = SOME (IntInf.fromInt i),
         tags = [("category", Mvt.StringVal "building"), ("source", Mvt.StringVal "osm")],
         geomType = Mvt.PointGeom,
         geometry = Mvt.Points (Vector.fromList [(i * 10, i * 10)])})
      val bytes = Mvt.encode {layers = [{version = 2, name = "buildings", extent = 4096, features = feats}]}
      val dec = Mvt.decode bytes
    in
      check ("100 features share dictionary compactly", Word8Vector.length bytes < 2500);
      check ("all 100 features decoded with tags",
        length (#features (hd (#layers dec))) = 100
        andalso ListPair.allEq (fn ((k1, v1), (k2, v2)) => k1 = k2 andalso Mvt.propValueEqual (v1, v2))
          (#tags (hd (#features (hd (#layers dec)))),
           [("category", Mvt.StringVal "building"), ("source", Mvt.StringVal "osm")]))
    end

  fun testFromFeaturesAndToFeatures () =
    let
      val xyz = {z = 2, x = 2, y = 1}
      val b = TileGrid.tileToBounds xyz
      val cx = 0.5 * (#minX b + #maxX b)
      val cy = 0.5 * (#minY b + #maxY b)
      val poly = G.polygon {
        exterior = Vector.fromList [
          G.xy (cx - 10.0, cy - 10.0), G.xy (cx + 10.0, cy - 10.0),
          G.xy (cx + 10.0, cy + 10.0), G.xy (cx - 10.0, cy + 10.0),
          G.xy (cx - 10.0, cy - 10.0)
        ],
        holes = Vector.fromList [
          Vector.fromList [
            G.xy (cx - 2.0, cy - 2.0), G.xy (cx + 2.0, cy - 2.0),
            G.xy (cx + 2.0, cy + 2.0), G.xy (cx - 2.0, cy + 2.0),
            G.xy (cx - 2.0, cy - 2.0)
          ]
        ]
      }
      val outsidePt = G.point (G.xy (~120.0, ~45.0))
      val inFeats = [
        {id = SOME "10", geometry = SOME poly, props = [("name", "box")]},
        {id = SOME "11", geometry = SOME outsidePt, props = [("name", "far")]}
      ]
      val tile = Mvt.fromFeatures Mvt.defaultEncodeOptions xyz [("zones", inFeats)]
      val lyr = hd (#layers tile)
      val outFeats = Mvt.toFeatures xyz lyr
      val outFeats3857 = Mvt.toFeaturesInCrs 3857 xyz lyr
    in
      check ("outside point clipped away", length (#features lyr) = 1);
      check ("clipped polygon preserves exterior + hole in MVT",
        case #geometry (hd (#features lyr)) of
          Mvt.Polygons ps => Vector.length ps = 1 andalso Vector.length (#holes (Vector.sub (ps, 0))) = 1
        | _ => false);
      check ("toFeatures produces SRID 4326 polygon",
        case outFeats of
          [{geometry = SOME g, props, ...}] =>
            #srid g = SOME 4326 andalso G.geomTypeName g = "Polygon" andalso props = [("name", "box")]
        | _ => false);
      check ("toFeaturesInCrs 3857 produces SRID 3857 polygon",
        case outFeats3857 of
          [{geometry = SOME g, ...}] => #srid g = SOME 3857
        | _ => false)
    end

  fun testBombsAndMalformed () =
    let
      (* MVT Feature claiming MoveTo count = 1000000 *)
      val fb = ByteBuf.new 32
      val () = ByteBuf.pushIntByte (fb, 24)  (* field 3 type = 1 (Point) *)
      val () = ByteBuf.pushIntByte (fb, 1)
      val () = ByteBuf.pushIntByte (fb, 34)  (* field 4 geometry packed *)
      val cmds = ByteBuf.new 16
      val () = Leb128.pushUnsigned (cmds, IntInf.fromInt (1000000 * 8 + 1))
      val () = Leb128.pushUnsigned (cmds, IntInf.fromInt 0)
      val () = Leb128.pushUnsigned (cmds, IntInf.fromInt 0)
      val () = Leb128.pushUnsigned (cmds, IntInf.fromInt (ByteBuf.length cmds))
      val () = ByteBuf.pushSlice (fb, ByteBuf.toSlice cmds)

      val lb = ByteBuf.new 64
      val () = ByteBuf.pushIntByte (lb, 120) (* field 15 version = 2 *)
      val () = ByteBuf.pushIntByte (lb, 2)
      val () = ByteBuf.pushIntByte (lb, 10)  (* field 1 name = "x" *)
      val () = ByteBuf.pushIntByte (lb, 1)
      val () = ByteBuf.pushString (lb, "x")
      val () = ByteBuf.pushIntByte (lb, 18)  (* field 2 feature *)
      val () = Leb128.pushUnsigned (lb, IntInf.fromInt (ByteBuf.length fb))
      val () = ByteBuf.pushSlice (lb, ByteBuf.toSlice fb)

      val tb = ByteBuf.new 64
      val () = ByteBuf.pushIntByte (tb, 26)  (* field 3 layer *)
      val () = Leb128.pushUnsigned (tb, IntInf.fromInt (ByteBuf.length lb))
      val () = ByteBuf.pushSlice (tb, ByteBuf.toSlice lb)
      val bombTile = ByteBuf.toVector tb
    in
      raises ("reject MVT bogus MoveTo count bomb", isCode E.LimitExceeded, fn () =>
        ignore (Mvt.decode bombTile));
      raises ("reject MVT zero extent on encode", isCode E.FormatError, fn () =>
        ignore (Mvt.encode {layers = [{version = 2, name = "bad", extent = 0, features = []}]}));
      raises ("reject MVT invalid tile in fromFeatures", isCode E.InvalidGridCell, fn () =>
        ignore (Mvt.fromFeatures Mvt.defaultEncodeOptions {z = 0, x = 1, y = 0} []))
    end

  fun testAuditRegressions () =
    let
      (* 1. cmdCount = 0x1FFFFFFF (MoveTo with max 29-bit repeat count) must raise LimitExceeded cleanly *)
      val fb = ByteBuf.new 32
      val () = (
        ByteBuf.pushIntByte (fb, 24); ByteBuf.pushIntByte (fb, 1);
        ByteBuf.pushIntByte (fb, 34)
      )
      val cmds = ByteBuf.new 16
      val () = (
        Leb128.pushUnsigned (cmds, IntInf.* (IntInf.fromInt 536870911, IntInf.fromInt 8) + IntInf.fromInt 1);
        Leb128.pushUnsigned (cmds, IntInf.fromInt 0);
        Leb128.pushUnsigned (cmds, IntInf.fromInt 0);
        Leb128.pushUnsigned (fb, IntInf.fromInt (ByteBuf.length cmds));
        ByteBuf.pushSlice (fb, ByteBuf.toSlice cmds)
      )
      val lb = ByteBuf.new 64
      val () = (
        ByteBuf.pushIntByte (lb, 120); ByteBuf.pushIntByte (lb, 2);
        ByteBuf.pushIntByte (lb, 10); ByteBuf.pushIntByte (lb, 1); ByteBuf.pushString (lb, "x");
        ByteBuf.pushIntByte (lb, 18);
        Leb128.pushUnsigned (lb, IntInf.fromInt (ByteBuf.length fb));
        ByteBuf.pushSlice (lb, ByteBuf.toSlice fb)
      )
      val tb = ByteBuf.new 64
      val () = (
        ByteBuf.pushIntByte (tb, 26);
        Leb128.pushUnsigned (tb, IntInf.fromInt (ByteBuf.length lb));
        ByteBuf.pushSlice (tb, ByteBuf.toSlice lb)
      )
      val maxRepeatBomb = ByteBuf.toVector tb

      (* 2. Negative SintVal / IntVal / DoubleVal formats with ASCII '-' (not SML '~') in toFeatures *)
      val negLyr : Mvt.layer = {
        version = 2, name = "neg", extent = 4096,
        features = [{
          id = SOME (IntInf.fromInt 7),
          tags = [("s", Mvt.SintVal (IntInf.fromInt ~12)), ("d", Mvt.DoubleVal (~1.5))],
          geomType = Mvt.PointGeom,
          geometry = Mvt.Points (Vector.fromList [(2048, 2048)])
        }]
      }
      val negFeats = Mvt.toFeatures {z = 0, x = 0, y = 0} negLyr

      (* 3. Cumulative maxCoords across multiple features in one layer *)
      val fivePtFeats = List.tabulate (5, fn i => {
        id = SOME (IntInf.fromInt i),
        tags = [],
        geomType = Mvt.PointGeom,
        geometry = Mvt.Points (Vector.fromList [(i * 10, i * 10), (i * 10 + 1, i * 10 + 1)])
      })
      val tenCoordTile = Mvt.encode {layers = [{version = 2, name = "p", extent = 4096, features = fivePtFeats}]}
      val tightLim : GisLimits.limits = {
        maxCoords = 6, maxRings = 8, maxParts = 16, maxNestingDepth = 16,
        maxInputBytes = IntInf.fromInt 65536, maxGridCells = 16, maxBufferSegments = 16, maxOverlayNodes = 16
      }

      (* 4. Mismatched geomType vs geometry rejected on encode *)
      val badLayer : Mvt.layer = {
        version = 2, name = "mismatch", extent = 4096,
        features = [{
          id = NONE, tags = [], geomType = Mvt.PointGeom,
          geometry = Mvt.Lines (Vector.fromList [])
        }]
      }
    in
      raises ("rejects MVT cmdCount = 0x1FFFFFFF bomb cleanly", isCode E.LimitExceeded, fn () =>
        ignore (Mvt.decode maxRepeatBomb));
      check ("toFeatures formats negative tags with ASCII '-' not '~'",
        case negFeats of
          [{props, ...}] =>
            List.exists (fn (k, v) => k = "s" andalso v = "-12") props
            andalso List.exists (fn (k, v) => k = "d" andalso String.isPrefix "-" v) props
        | _ => false);
      raises ("enforces cumulative maxCoords across multiple features", isCode E.LimitExceeded, fn () =>
        ignore (Mvt.decodeWith {limits = tightLim} tenCoordTile));
      raises ("rejects mismatched geomType and geometry on encode", isCode E.FormatError, fn () =>
        ignore (Mvt.encode {layers = [badLayer]}))
    end

  val tests =
    Test.describe "gis/io/mvt"
      [Test.it "roundtrip-all-types" testRoundTripAllTypes,
       Test.it "dictionary-deduplication" testDictDeduplication,
       Test.it "from-and-to-features" testFromFeaturesAndToFeatures,
       Test.it "bombs-and-malformed" testBombsAndMalformed,
       Test.it "audit-regressions" testAuditRegressions]
end

structure GisMvtMain = Main (struct val name = "gis/io/mvt" val tests = GisMvtTests.tests end)
val () = GisMvtMain.main ()
