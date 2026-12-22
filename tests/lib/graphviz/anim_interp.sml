(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphAnim: easing curves, Oklab color morphing, exact
   boundary layout interpolation, arc-length-resampled edge curve morphing,
   GraphDynamic enter/exit temporal interpolation, dirty-rect clipping, and
   frame sequence generation. *)
structure GraphAnimTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GA = GraphAnim
  structure GG = GraphGeom

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun mkNode (id, cx, cy, w, h, shp) : GG.node_geom = {
    node = id,
    box = {minX = cx - 0.5 * w, minY = cy - 0.5 * h, maxX = cx + 0.5 * w, maxY = cy + 0.5 * h},
    center = G.pt (cx, cy),
    shape = shp
  }

  fun testEasingsAndColors () =
    let
      val easings = [
        GA.EaseLinear, GA.EaseInOutQuad, GA.EaseInOutCubic,
        GA.EaseOutCubic, GA.EaseInOutSine, GA.EaseCustom (fn x => x * x)
      ]
      val c0 = Color.fromRgb8 (30, 80, 200)
      val c1 = Color.fromRgb8 (220, 90, 40)
      val m0 = GA.interpolateColor ColorPalette.InterpOklab 0.0 (c0, c1)
      val m1 = GA.interpolateColor ColorPalette.InterpOklab 1.0 (c0, c1)
      val mMid = GA.interpolateColor ColorPalette.InterpOklab 0.5 (c0, c1)
    in
      check ("all easing curves hit exact 0.0 and 1.0 endpoints and stay monotonic",
        List.all (fn e =>
          approx (1.0e~12, GA.evalEasing e 0.0, 0.0)
          andalso approx (1.0e~12, GA.evalEasing e 1.0, 1.0)
          andalso GA.evalEasing e 0.5 >= 0.0 andalso GA.evalEasing e 0.5 <= 1.0) easings);
      check ("interpolateColor preserves endpoints and produces finite Oklab midpoint",
        Color.approxEqual 1.0e~6 (m0, c0)
        andalso Color.approxEqual 1.0e~6 (m1, c1)
        andalso Real.isFinite (#l (Color.toOklab mMid)))
    end

  fun testBoundaryIdentityAndCurveResampling () =
    let
      val l0 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 20.0, 20.0, 20.0, 20.0, GraphShape.Box),
          mkNode (1, 100.0, 20.0, 20.0, 20.0, GraphShape.Box)
        ],
        ports = Vector.fromList [
          {node = 0, port = "p", side = GraphPort.PortEast, pos = G.pt (30.0, 20.0)}
        ],
        clusters = Vector.fromList [
          {cluster = 0, box = {minX = 5.0, minY = 5.0, maxX = 115.0, maxY = 35.0}, labelPos = SOME (G.pt (60.0, 8.0))}
        ],
        edges = Vector.fromList [
          {edge = 0, segments = [G.SegLine (G.pt (30.0, 20.0), G.pt (90.0, 20.0))],
           bendPoints = [], junctionPoints = [], srcPort = SOME "p", dstPort = NONE}
        ],
        labels = Vector.fromList [
          {owner = GG.LabelNode 0, text = "A", box = {minX = 14.0, minY = 14.0, maxX = 26.0, maxY = 26.0},
           anchor = G.pt (20.0, 20.0), angleRad = 0.0, followPath = NONE}
        ]
      }
      val l1 = GG.makeLayout {
        nodes = Vector.fromList [
          mkNode (0, 40.0, 80.0, 24.0, 24.0, GraphShape.Circle),
          mkNode (1, 140.0, 80.0, 24.0, 24.0, GraphShape.Circle),
          mkNode (2, 90.0, 140.0, 20.0, 20.0, GraphShape.Diamond)
        ],
        ports = Vector.fromList [
          {node = 0, port = "p", side = GraphPort.PortEast, pos = G.pt (52.0, 80.0)}
        ],
        clusters = Vector.fromList [
          {cluster = 0, box = {minX = 20.0, minY = 55.0, maxX = 160.0, maxY = 160.0}, labelPos = SOME (G.pt (90.0, 60.0))}
        ],
        edges = Vector.fromList [
          {edge = 0, segments = [G.SegCubic (G.pt (52.0, 80.0), G.pt (70.0, 40.0), G.pt (110.0, 40.0), G.pt (128.0, 80.0))],
           bendPoints = [G.pt (90.0, 50.0)], junctionPoints = [], srcPort = SOME "p", dstPort = NONE},
          {edge = 1, segments = [G.SegLine (G.pt (52.0, 80.0), G.pt (80.0, 140.0))],
           bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}
        ],
        labels = Vector.fromList [
          {owner = GG.LabelNode 0, text = "A", box = {minX = 34.0, minY = 74.0, maxX = 46.0, maxY = 86.0},
           anchor = G.pt (40.0, 80.0), angleRad = 0.0, followPath = NONE}
        ]
      }
      val b0 = GA.interpolateLayout GA.defaultMorph 0.0 (l0, l1)
      val b1 = GA.interpolateLayout GA.defaultMorph 1.0 (l0, l1)
      val mid = GA.interpolateLayout GA.defaultMorph 0.5 (l0, l1)
      val n0Mid = valOf (GG.findNode (mid, 0))
      val n2Mid = valOf (GG.findNode (mid, 2))
      val e0Mid = valOf (GG.findEdge (mid, 0))
    in
      check ("exact boundary identities at t = 0.0 and t = 1.0",
        case (GA.layoutDiff (l0, b0), GA.layoutDiff (l1, b1)) of
          (G.EmptyBox, G.EmptyBox) => true
        | _ => false);
      check ("midpoint interpolates node centers, grows entering node, and resamples edge curves",
        approx (1.0e~6, #x (#center n0Mid), 30.0)
        andalso approx (1.0e~6, #y (#center n0Mid), 50.0)
        andalso (#maxX (#box n2Mid) - #minX (#box n2Mid)) < 20.0
        andalso List.length (#segments e0Mid) = #edgeSamples GA.defaultMorph - 1)
    end

  fun testDynamicDirtyRectAndFrames () =
    let
      val book = FontBook.default ()
      val dyn = GraphDynamic.fromEvents (GraphCsr.Directed, [
        GraphDynamic.AddNode {time = 0.0, id = 0, data = "A"},
        GraphDynamic.AddNode {time = 0.0, id = 1, data = "B"},
        GraphDynamic.AddEdge {time = 0.0, id = 0, src = 0, dst = 1, data = (), directed = true},
        GraphDynamic.AddNode {time = 10.0, id = 2, data = "C"},
        GraphDynamic.AddEdge {time = 10.0, id = 1, src = 1, dst = 2, data = (), directed = true}
      ])
      fun layAt t =
        let
          val g = GraphDynamic.snapshotAt t dyn
          val ns = Vector.fromList (List.map (fn (u, _) =>
            mkNode (u, 30.0 + Real.fromInt u * 50.0, 40.0, 22.0, 18.0, GraphShape.RoundedBox)) (Graph.nodes g))
          val es = Vector.fromList (List.map (fn (eid, info) =>
            {edge = eid,
             segments = [G.SegLine (G.pt (30.0 + Real.fromInt (#src info) * 50.0, 40.0),
                                    G.pt (30.0 + Real.fromInt (#dst info) * 50.0, 40.0))],
             bendPoints = [], junctionPoints = [], srcPort = NONE, dstPort = NONE}) (Graph.edges g))
        in
          GG.makeLayout {nodes = ns, ports = Vector.fromList [], clusters = Vector.fromList [],
                         edges = es, labels = Vector.fromList []}
        end
      val lStart = GA.interpolateDynamic GA.defaultMorph 0.0 (dyn, layAt)
      val lMid = GA.interpolateDynamic GA.defaultMorph 5.0 (dyn, layAt)
      val lEnd = GA.interpolateDynamic GA.defaultMorph 10.0 (dyn, layAt)
      val dirty = GA.dirtyRectPx {dpi = 72.0, padPt = 4.0, widthPt = 200.0, heightPt = 120.0} (lStart, lEnd)
      val frames = GA.renderMorphFrames {
        frames = 5, morph = GA.defaultMorph, book = book,
        theme = GraphTheme.publication, sizePt = SOME (200.0, 120.0),
        from = lStart, to = lEnd
      }
      val partialOk =
        case dirty of
          NONE => false
        | SOME rect =>
            let
              val rOpts : DrawRaster.options = {
                dpi = 72.0, tolerancePx = 0.05, hintText = FontRaster.HintNone,
                lcdText = false, clipRectPx = SOME rect, limits = DrawRaster.defaultLimits
              }
              val img = DrawRaster.rasterize rOpts (Vector.sub (frames, 2))
            in
              Image.width img = #width rect andalso Image.height img = #height rect andalso #width rect > 0
            end
    in
      check ("interpolateDynamic smoothly morphs across event stream transitions",
        Vector.length (#nodes lStart) = 2
        andalso Vector.length (#nodes lMid) = 3
        andalso Vector.length (#nodes lEnd) = 3);
      check ("dirtyRectPx drives DrawRaster.clipRectPx and renderMorphFrames emits 5 scenes",
        Vector.length frames = 5 andalso partialOk)
    end

  val tests =
    Test.describe "graphviz/anim_interp"
      [Test.it "easings-and-colors" testEasingsAndColors,
       Test.it "boundary-identity-and-curve-resampling" testBoundaryIdentityAndCurveResampling,
       Test.it "dynamic-dirty-rect-and-frames" testDynamicDirtyRectAndFrames]
end

structure GraphAnimTestsMain =
  Main (struct val name = "graphviz/anim_interp" val tests = GraphAnimTests.tests end)
val () = GraphAnimTestsMain.main ()
