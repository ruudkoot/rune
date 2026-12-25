(* libraries: test/unit test/property collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* QuickCheck property tests for GraphViz, GraphVizStat, GraphViz3d, and GraphAnim:
   1. GraphViz.graph_view screenToWorld o worldToScreen exact round-trip within 1e-9.
   2. GraphAnim.interpolateLayout exact boundary identity and finite intermediate bounds.
   3. GraphViz.toImage bit-identical deterministic pixel output.
   4. GraphViz3d finite 3D coordinates across random small graphs and algorithms.
   5. GraphVizStat community coloring and centrality sizing preserve topology and bounds. *)
structure GraphVizPropsTests =
struct
  val check = Expect.that
  structure G = Geom2d
  structure GV = GraphViz
  structure GVS = GraphVizStat
  structure GV3 = GraphViz3d
  structure GA = GraphAnim

  fun genReal (lo : real, hi : real) : real Gen.gen =
    Gen.map (fn k => lo + (hi - lo) * (Real.fromInt k / 1000.0)) (Gen.intRange (0, 1000))

  fun runProp (name, seedW, testsN, prop) =
    let
      val cfg : Check.config = {
        seed = SOME seedW, tests = testsN, maxSize = 20,
        maxDiscards = 200, maxShrinks = 100, exhaustiveBelow = 0, smallScope = 10
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then check (name, true)
      else Expect.fail (Check.report name res)
    end

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun lawGraphViewRoundTrip () =
    let
      val book = FontBook.default ()
      val d1 = GV.withSizePt (240.0, 160.0) (GV.chain () [0, 1, 2, 3])
      val d2 = GV.withSizePt (300.0, 210.0) (GV.cycle () [0, 1, 2, 3, 4])
      val comp = VizFigure.compile book (VizFigure.row 12.0 [
        VizFigure.single (GV.toPanel d1),
        VizFigure.single (GV.toPanel d2)
      ])
      val panels = GV.extractPanels comp
      val gen = Gen.triple (Gen.intRange (0, 1), genReal (~100.0, 300.0), genReal (~100.0, 300.0))
    in
      runProp ("graph-view-world-screen-roundtrip", 0w4101, 100,
        Prop.forAllGen (gen, fn _ => "<panel, x, y>") (fn (pid, x, y) =>
          let
            val vw = #view (List.nth (panels, pid))
            val p = G.pt (x, y)
            val pBack = (#screenToWorld vw) ((#worldToScreen vw) p)
          in
            Prop.holds (approx (1.0e~9, #x pBack, x) andalso approx (1.0e~9, #y pBack, y))
          end))
    end

  fun lawAnimInterpolationInvariants () =
    let
      val book = FontBook.default ()
      val g = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (0, 3, ())]
      }
      val l0 = #layout (GV.compile book (GV.withLayout (GV.LayoutLayered GraphLayered.defaultOptions) (GV.diagram g)))
      val l1 = #layout (GV.compile book (GV.withLayout (GV.LayoutCircular GraphCircular.defaultOptions) (GV.diagram g)))
      val gen = Gen.pair (Gen.intRange (0, 4), genReal (0.0, 1.0))
    in
      runProp ("anim-interp-boundary-and-finite", 0w4202, 80,
        Prop.forAllGen (gen, fn _ => "<easing, t>") (fn (ek, t) =>
          let
            val e =
              case ek of
                0 => GA.EaseLinear
              | 1 => GA.EaseInOutQuad
              | 2 => GA.EaseInOutCubic
              | 3 => GA.EaseOutCubic
              | _ => GA.EaseInOutSine
            val opts : GA.morph_options = {
              easing = e, colorSpace = ColorPalette.InterpOklab,
              edgeSamples = 12, enterExitScale = 0.25
            }
            val lm = GA.interpolateLayout opts t (l0, l1)
            val b0Ok = case GA.layoutDiff (l0, GA.interpolateLayout opts 0.0 (l0, l1)) of G.EmptyBox => true | _ => false
            val b1Ok = case GA.layoutDiff (l1, GA.interpolateLayout opts 1.0 (l0, l1)) of G.EmptyBox => true | _ => false
            val nodesOk = Vector.length (#nodes lm) = 4 andalso Vector.all (fn n : GraphGeom.node_geom =>
              G.isFinitePoint (#center n)) (#nodes lm)
            val edgesOk = Vector.length (#edges lm) = 4 andalso Vector.all (fn eg : GraphGeom.edge_geom =>
              List.all G.isFiniteSegment (#segments eg)) (#edges lm)
          in
            Prop.holds (b0Ok andalso b1Ok andalso nodesOk andalso edgesOk)
          end))
    end

  fun lawDeterministicOutput () =
    let
      val book = FontBook.default ()
      val d = GV.withSizePt (120.0, 90.0) (GV.withTitle "Det" (GV.chain () [0, 1, 2]))
      val b1 = Image.toCompactBytes (GV.toImage (book, {dpi = 72.0, supersample = 1}) d)
      val b2 = Image.toCompactBytes (GV.toImage (book, {dpi = 72.0, supersample = 1}) d)
      val n = Word8Vector.length b1
      fun eq i = i >= n orelse (Word8Vector.sub (b1, i) = Word8Vector.sub (b2, i) andalso eq (i + 1))
    in
      check ("GraphViz.toImage produces bit-identical output across repeated compilations",
        n = Word8Vector.length b2 andalso eq 0)
    end

  fun lawGraph3dFinite () =
    let
      val gen = Gen.pair (Gen.intRange (2, 8), Gen.intRange (0, 3))
    in
      runProp ("graph3d-finite-layouts", 0w4303, 32,
        Prop.forAllGen (gen, fn _ => "<n, alg>") (fn (n, ak) =>
          let
            val g = Graph.fromEdges Graph.Undirected {
              nodes = List.tabulate (n, fn i => i),
              edges = List.tabulate (n, fn i => (i, (i + 1) mod n, ()))
            }
            val alg =
              case ak of
                0 => GV3.ForceFr3d
              | 1 => GV3.StressMajorization3d
              | 2 => GV3.Multilevel3d
              | _ => GV3.Spherical3d
            val l = GV3.layout3d (GV3.withIterations 25 (GV3.withAlgorithm alg (GV3.diagram3d g)))
            val ok = Vector.length (#nodes l) = n andalso Vector.all (fn ng : GraphGeom.node_geom3d =>
              Real.isFinite (#x (#pos ng)) andalso Real.isFinite (#y (#pos ng))
              andalso Real.isFinite (#z (#pos ng))) (#nodes l)
          in
            Prop.holds ok
          end))
    end

  fun lawStatPreservesTopology () =
    let
      val book = FontBook.default ()
      val gen = Gen.intRange (3, 10)
    in
      runProp ("stat-community-centrality-preserves-topology", 0w4404, 20,
        Prop.forAllGen (gen, fn n => Int.toString n) (fn n =>
          let
            val g = Graph.fromEdges Graph.Undirected {
              nodes = List.tabulate (n, fn i => i),
              edges = List.tabulate (n, fn i => (i, (i + 1) mod n, 1.0))
            }
            val st = GVS.sizeByCentrality GVS.CentDegree (GVS.colorByCommunity GVS.CommLouvain (GVS.fromGraph g))
            val cg = GV.compile book (GVS.toDiagram st)
          in
            Prop.holds (Vector.length (#nodes (#layout cg)) = n
                        andalso Vector.length (#edges (#layout cg)) = n)
          end))
    end

  val tests =
    Test.describe "graphviz/props"
      [Test.it "graph-view-world-screen-roundtrip" lawGraphViewRoundTrip,
       Test.it "anim-interpolation-invariants" lawAnimInterpolationInvariants,
       Test.it "deterministic-output" lawDeterministicOutput,
       Test.it "graph3d-finite-layouts" lawGraph3dFinite,
       Test.it "stat-community-centrality-preserves-topology" lawStatPreservesTopology]
end

structure GraphVizPropsTestsMain =
  Main (struct val name = "graphviz/props" val tests = GraphVizPropsTests.tests end)
val () = GraphVizPropsTestsMain.main ()
