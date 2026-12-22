(* libraries: test/unit color geom2d math/float font draw viz gis gis/viz *)
(* Unit tests for GeoLabel: polylabel anchors, collision-free greedy + simulated
   annealing layout, soft text halos, and curved DrawTextPath river/road labels
   (docs/plans/lib/gis.md, M17). *)
structure GisVizLabelTests =
struct
  val check = Expect.that
  val raises = Expect.raises
  structure E = GisError
  structure G = GeoGeom
  structure GT = GeoTopo
  structure G2 = Geom2d
  structure GL = GeoLabel

  fun isErr code (E.GisError {code = c, ...}) = c = code
    | isErr _ _ = false

  fun boxesOverlap (a : G2.box, b : G2.box) : bool =
    #minX a < #maxX b andalso #maxX a > #minX b
    andalso #minY a < #maxY b andalso #maxY a > #minY b

  fun allPairwiseDisjoint ([] : GL.placed_label list) = true
    | allPairwiseDisjoint (x :: xs) =
        not (List.exists (fn y => boxesOverlap (#bbox x, #bbox y)) xs)
        andalso allPairwiseDisjoint xs

  fun testPolygonAnchors () =
    let
      (* Concave C-shape whose centroid lies outside the polygon in the bay *)
      val cShape = Wkt.fromString
        "POLYGON ((0 0, 10 0, 10 2, 2 2, 2 8, 10 8, 10 10, 0 10, 0 0))"
      val anchorOpt = GL.polygonAnchor {tolerance = 0.05, geometry = cShape}
      val screenPoly = Vector.fromList [
        G2.pt (0.0, 0.0), G2.pt (100.0, 0.0), G2.pt (100.0, 100.0), G2.pt (0.0, 100.0)
      ]
      val hole = Vector.fromList [
        G2.pt (25.0, 25.0), G2.pt (75.0, 25.0), G2.pt (75.0, 75.0), G2.pt (25.0, 75.0)
      ]
      val scrOpt = GL.screenPolygonAnchor {
        tolerancePt = 0.5,
        exterior = screenPoly,
        holes = Vector.fromList [hole]
      }
    in
      check ("polygonAnchor places concave C-shape label strictly inside",
        case anchorOpt of
          NONE => false
        | SOME c => GT.contains (cShape, G.point c));
      check ("screenPolygonAnchor avoids central hole",
        case scrOpt of
          NONE => false
        | SOME p =>
            #x p >= 0.0 andalso #x p <= 100.0
            andalso not (#x p > 26.0 andalso #x p < 74.0 andalso #y p > 26.0 andalso #y p < 74.0));
      raises ("polygonAnchor rejects non-positive tolerance", isErr E.InvalidGeometry, fn () =>
        GL.polygonAnchor {tolerance = 0.0, geometry = cShape})
    end

  fun testCollisionFreeLayoutAndAnnealing () =
    let
      val book = FontBook.default ()
      val th = VizTheme.publication
      val opts0 = GL.defaultLayoutOptions {book = book, theme = th}
      val opts : GL.layout_options = {
        book = book,
        theme = th,
        defaultStyle = #defaultStyle opts0,
        bounds = SOME (G2.boxFromRect {x = 0.0, y = 0.0, width = 320.0, height = 220.0}),
        annealIterations = 300,
        seed = 0wx123456789ABCDEF1
      }
      (* Dense cluster around (120, 100) plus city labels *)
      val reqs = [
        {text = "London", anchor = G2.pt (120.0, 100.0), priority = 10.0, offsetPt = 3.0, style = NONE},
        {text = "Paris", anchor = G2.pt (122.0, 104.0), priority = 9.0, offsetPt = 3.0, style = NONE},
        {text = "Brussels", anchor = G2.pt (121.0, 99.0), priority = 8.0, offsetPt = 3.0, style = NONE},
        {text = "Amsterdam", anchor = G2.pt (124.0, 96.0), priority = 7.0, offsetPt = 3.0, style = NONE},
        {text = "Madrid", anchor = G2.pt (70.0, 155.0), priority = 6.0, offsetPt = 3.0, style = NONE},
        {text = "Berlin", anchor = G2.pt (180.0, 90.0), priority = 6.5, offsetPt = 3.0, style = NONE},
        {text = "Rome", anchor = G2.pt (175.0, 145.0), priority = 6.0, offsetPt = 3.0, style = NONE},
        {text = "TooCloseDup", anchor = G2.pt (120.0, 100.0), priority = 0.1, offsetPt = 0.0, style = NONE}
      ]
      val res1 = GL.placeLabels opts reqs
      val res2 = GL.placeLabels opts reqs
      val hasHaloGroup =
        case #node (List.hd (#placed res1)) of
          Draw.Group _ => true
        | _ => false
      val samePositions =
        List.length (#placed res1) = List.length (#placed res2)
        andalso ListPair.all (fn (a, b) =>
          #text a = #text b andalso G2.dist (#origin a, #origin b) < 1.0e~12)
          (#placed res1, #placed res2)
    in
      check ("All placed labels are strictly pairwise collision-free",
        allPairwiseDisjoint (#placed res1));
      check ("Multiple crowded cluster labels are placed without overlap",
        List.length (#placed res1) >= 6);
      check ("Highest priority label is always placed",
        List.exists (fn p => #text p = "London") (#placed res1));
      check ("Placed labels include soft Draw.labelHalo Group",
        hasHaloGroup);
      check ("Label layout is deterministic for fixed seed",
        samePositions);
      check ("Combined label node has valid bounds",
        case Draw.bounds (#node res1) of G2.Box _ => true | G2.EmptyBox => false)
    end

  fun testCurvedPathLabels () =
    let
      val book = FontBook.default ()
      val th = VizTheme.publication
      val st = GL.defaultStyle th
      val cubicRiver = [
        G2.SegCubic (G2.pt (10.0, 80.0), G2.pt (60.0, 20.0), G2.pt (120.0, 130.0), G2.pt (190.0, 60.0))
      ]
      val nd1 = GL.placeAlongPath {
        book = book, theme = th,
        path = cubicRiver,
        text = "Danube River",
        style = st,
        align = FontLayout.AlignCenter,
        normalOffsetPt = 3.0,
        upright = true
      }
      (* Right-to-left polyline that upright=true should flip for readability *)
      val rtlPts = Vector.fromList [
        G2.pt (180.0, 40.0), G2.pt (120.0, 55.0), G2.pt (60.0, 45.0), G2.pt (10.0, 60.0)
      ]
      val nd2 = GL.placeAlongPoints {
        book = book, theme = th,
        points = rtlPts,
        text = "Amazon Basin",
        style = st,
        align = FontLayout.AlignCenter,
        normalOffsetPt = 2.0,
        upright = true
      }
    in
      check ("Curved Bezier river label produces valid haloed bounds",
        case (nd1, Draw.bounds nd1) of
          (Draw.Group _, G2.Box b) => #maxX b > #minX b andalso #maxY b > #minY b
        | _ => false);
      check ("Upright polyline river label produces valid bounds",
        case Draw.bounds nd2 of
          G2.Box b => #maxX b > #minX b andalso #maxY b > #minY b
        | G2.EmptyBox => false)
    end

  val tests =
    Test.describe "gis/viz/labels"
      [Test.it "polygon-anchors" testPolygonAnchors,
       Test.it "collision-free-annealing" testCollisionFreeLayoutAndAnnealing,
       Test.it "curved-path-labels" testCurvedPathLabels]
end

structure GisVizLabelMain = Main (struct val name = "gis/viz/labels" val tests = GisVizLabelTests.tests end)
val () = GisVizLabelMain.main ()
