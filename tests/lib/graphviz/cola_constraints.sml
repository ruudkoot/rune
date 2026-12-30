(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for IPSep-CoLa (`GraphForce.IpsepCola`): VPSC horizontal/vertical
   separation constraints (`SepX`, `SepY`), alignment constraints (`AlignX`,
   `AlignY`), overlap removal, pinned nodes, cyclic/infeasible constraint
   rejection, and steppable bit-identity. *)
structure GraphForceColaTests =
struct
  val check = Expect.that
  structure GF = GraphForce
  structure GG = GraphGeom
  structure LM = LayoutMetrics
  structure G = Geom2d

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun allFiniteLayout (lay : GG.layout) : bool =
    Vector.all (fn (ng : GG.node_geom) =>
      G.isFinitePoint (#center ng)
      andalso Real.isFinite (#minX (#box ng))
      andalso Real.isFinite (#maxY (#box ng))) (#nodes lay)
    andalso Vector.all (fn (eg : GG.edge_geom) =>
      List.all G.isFiniteSegment (#segments eg)) (#edges lay)

  fun layoutBitEqual (l1 : GG.layout, l2 : GG.layout) : bool =
    Vector.length (#nodes l1) = Vector.length (#nodes l2)
    andalso
    let
      val n = Vector.length (#nodes l1)
      fun checkN i =
        if i >= n then true
        else
          let
            val n1 = Vector.sub (#nodes l1, i)
            val n2 = Vector.sub (#nodes l2, i)
          in
            #node n1 = #node n2
            andalso Real.== (#x (#center n1), #x (#center n2))
            andalso Real.== (#y (#center n1), #y (#center n2))
            andalso checkN (i + 1)
          end
    in
      checkN 0
    end

  fun mkComplete n =
    Graph.fromEdges Graph.Undirected {
      nodes = List.tabulate (n, fn i => i),
      edges = List.concat (List.tabulate (n, fn i =>
        List.tabulate (n - i - 1, fn jOff => (i, i + jOff + 1, ()))))
    }

  fun mkPath n =
    Graph.fromEdges Graph.Undirected {
      nodes = List.tabulate (n, fn i => i),
      edges = List.tabulate (Int.max (0, n - 1), fn i => (i, i + 1, ()))
    }

  fun nodeCenter (lay : GG.layout, u : Graph.node_id) : G.point =
    case GG.findNode (lay, u) of
      SOME ng => #center ng
    | NONE => G.origin

  fun makeColaOpts (cs : GF.constraint list, preventOv : bool,
                    maxIter : int, szFn : Graph.node_id -> G.size,
                    initPos, pinPts) : GF.options = {
    algorithm = GF.IpsepCola,
    maxIterations = maxIter,
    tol = #tol GF.defaultOptions,
    seed = #seed GF.defaultOptions,
    edgeWeight = #edgeWeight GF.defaultOptions,
    defaultNodeSize = #defaultNodeSize GF.defaultOptions,
    defaultNodeShape = #defaultNodeShape GF.defaultOptions,
    nodeSize = szFn,
    nodeShape = #nodeShape GF.defaultOptions,
    initialPositions = initPos,
    warmStart = NONE,
    pinned = fn _ => false,
    pinnedPositions = pinPts,
    hierarchy = NONE,
    limits = GraphVizLimits.defaultLimits,
    stress = GF.defaultStress,
    pivotMds = GF.defaultPivotMds,
    cola = {
      edgeLengthPt = 55.0,
      constraints = cs,
      preventOverlap = preventOv,
      nodePaddingPt = 8.0,
      clusterPaddingPt = 12.0,
      linearSolver = GF.SolveCg
    },
    spectral = GF.defaultSpectral,
    fr = GF.defaultFr,
    sfdp = GF.defaultSfdp,
    fmmm = GF.defaultFmmm,
    forceAtlas2 = GF.defaultForceAtlas2,
    openOrd = GF.defaultOpenOrd,
    clusterOrganic = GF.defaultClusterOrganic
  }

  fun testSepAndAlignConstraints () =
    let
      (* 6-node DAG: 0->1->2, 0->3->4, 2->5, 4->5 *)
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5],
        edges = [(0, 1, ()), (1, 2, ()), (0, 3, ()), (3, 4, ()), (2, 5, ()), (4, 5, ()), (1, 3, ())]
      }
      val cs = [
        GF.SepY {top = 0, bottom = 1, gap = 50.0},
        GF.SepY {top = 1, bottom = 2, gap = 50.0},
        GF.SepY {top = 2, bottom = 5, gap = 50.0},
        GF.SepX {left = 1, right = 3, gap = 70.0},
        GF.SepX {left = 2, right = 4, gap = 70.0},
        GF.AlignX [0, 5],
        GF.AlignY [1, 3],
        GF.AlignY [2, 4]
      ]
      val opts = makeColaOpts (cs, true, 60, fn _ => {width = 36.0, height = 24.0}, NONE, [])
      val lay = GF.layout opts g
      val p0 = nodeCenter (lay, 0)
      val p1 = nodeCenter (lay, 1)
      val p2 = nodeCenter (lay, 2)
      val p3 = nodeCenter (lay, 3)
      val p4 = nodeCenter (lay, 4)
      val p5 = nodeCenter (lay, 5)
    in
      check ("SepX and SepY separation gaps are strictly satisfied",
        allFiniteLayout lay
        andalso #y p0 + 50.0 <= #y p1 + 1.0e~6
        andalso #y p1 + 50.0 <= #y p2 + 1.0e~6
        andalso #y p2 + 50.0 <= #y p5 + 1.0e~6
        andalso #x p1 + 70.0 <= #x p3 + 1.0e~6
        andalso #x p2 + 70.0 <= #x p4 + 1.0e~6);
      check ("AlignX and AlignY groups share exact axis coordinates with zero node overlap",
        approx (1.0e~6, #x p0, #x p5)
        andalso approx (1.0e~6, #y p1, #y p3)
        andalso approx (1.0e~6, #y p2, #y p4)
        andalso approx (1.0e~6, LM.nodeOverlapArea lay, 0.0))
    end

  fun testOverlapRemovalWithCoincidentAlignedNodes () =
    let
      val g = mkComplete 5
      val cs = [GF.AlignX [0, 1, 2]]
      val coinPos = SOME (List.tabulate (5, fn i => (i, G.origin)))
      val szFn = fn u => if u = 0 then {width = 50.0, height = 30.0} else {width = 36.0, height = 28.0}
      val opts = makeColaOpts (cs, true, 60, szFn, coinPos, [])
      val lay = GF.layout opts g
      val p0 = nodeCenter (lay, 0)
      val p1 = nodeCenter (lay, 1)
      val p2 = nodeCenter (lay, 2)
    in
      check ("AlignX + preventOverlap separates coincident nodes vertically with zero overlap",
        allFiniteLayout lay
        andalso approx (1.0e~6, #x p0, #x p1)
        andalso approx (1.0e~6, #x p1, #x p2)
        andalso approx (1.0e~6, LM.nodeOverlapArea lay, 0.0))
    end

  fun testPinnedConstraintsSteppableAndInfeasible () =
    let
      val g = mkPath 4
      val cs = [GF.SepX {left = 0, right = 1, gap = 80.0}, GF.SepX {left = 1, right = 2, gap = 80.0}]
      val opts = makeColaOpts (cs, true, 50, fn _ => {width = 30.0, height = 24.0},
        NONE, [(0, G.pt (~100.0, 10.0))])
      val layMono = GF.layout opts g
      val layStep = GF.snapshot (GF.stepN (GF.init opts g, 50))
      val p0 = nodeCenter (layMono, 0)
      val p1 = nodeCenter (layMono, 1)
      val p2 = nodeCenter (layMono, 2)

      (* Cyclic SepX constraint must raise InvalidArgument *)
      val cycRaised =
        (ignore (GF.init (makeColaOpts ([
          GF.SepX {left = 0, right = 1, gap = 10.0},
          GF.SepX {left = 1, right = 0, gap = 10.0}
        ], false, 10, fn _ => {width = 20.0, height = 20.0}, NONE, [])) g); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false

      (* Contradictory AlignX + positive SepX must raise InvalidArgument *)
      val contraRaised =
        (ignore (GF.init (makeColaOpts ([
          GF.AlignX [0, 1],
          GF.SepX {left = 0, right = 1, gap = 5.0}
        ], false, 10, fn _ => {width = 20.0, height = 20.0}, NONE, [])) g); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false

      (* Unknown node in constraint must raise InvalidArgument *)
      val badNodeRaised =
        (ignore (GF.init (makeColaOpts ([
          GF.SepY {top = 0, bottom = 999, gap = 10.0}
        ], false, 10, fn _ => {width = 20.0, height = 20.0}, NONE, [])) g); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
    in
      check ("pinned node remains fixed while SepX constraints push downstream nodes",
        approx (1.0e~6, #x p0, ~100.0)
        andalso approx (1.0e~6, #y p0, 10.0)
        andalso #x p1 >= #x p0 + 80.0 - 1.0e~6
        andalso #x p2 >= #x p1 + 80.0 - 1.0e~6);
      check ("IpsepCola stepN vs layout is bit-identical",
        layoutBitEqual (layMono, layStep));
      check ("cyclic, contradictory, and unknown-node constraints raise InvalidArgument",
        cycRaised andalso contraRaised andalso badNodeRaised)
    end

  fun testPinnedInfeasibilitySelfGapAndSingleton () =
    let
      val g = mkPath 3
      (* Direct pinned-vs-pinned infeasibility: pin(0)=100, pin(1)=0, SepX 0->1 gap 10 *)
      val directPinInfeas =
        (ignore (GF.init (makeColaOpts ([
          GF.SepX {left = 0, right = 1, gap = 10.0}
        ], false, 10, fn _ => {width = 20.0, height = 20.0}, NONE,
          [(0, G.pt (100.0, 0.0)), (1, G.pt (0.0, 0.0))])) g); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false

      (* Transitive pinned-vs-pinned infeasibility: 0->2 (gap 8) -> 1 (gap 8), pin(0)=0, pin(1)=10 *)
      val transPinInfeas =
        (ignore (GF.init (makeColaOpts ([
          GF.SepX {left = 0, right = 2, gap = 8.0},
          GF.SepX {left = 2, right = 1, gap = 8.0}
        ], false, 10, fn _ => {width = 20.0, height = 20.0}, NONE,
          [(0, G.pt (0.0, 0.0)), (1, G.pt (10.0, 0.0))])) g); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false

      (* Trivially satisfied aligned SepX (gap <= 0) must succeed without false cycle error *)
      val trivLay = GF.layout (makeColaOpts ([
        GF.AlignX [0, 1],
        GF.SepX {left = 0, right = 1, gap = ~5.0}
      ], false, 15, fn _ => {width = 20.0, height = 20.0}, NONE, [])) g

      (* Single unpinned node must retain its initialPosition instead of jumping to (0, 0) *)
      val singleG = mkPath 1
      val singleLay = GF.layout (makeColaOpts ([], false, 10, fn _ => {width = 20.0, height = 20.0},
        SOME [(0, G.pt (42.0, ~17.0))], [])) singleG
      val sp0 = nodeCenter (singleLay, 0)
    in
      check ("direct and transitive pinned-vs-pinned infeasible constraints raise InvalidArgument",
        directPinInfeas andalso transPinInfeas);
      check ("trivially satisfied non-positive aligned SepX succeeds cleanly",
        allFiniteLayout trivLay
        andalso approx (1.0e~6, #x (nodeCenter (trivLay, 0)), #x (nodeCenter (trivLay, 1))));
      check ("single unpinned node in IpsepCola preserves its initialPosition",
        approx (1.0e~6, #x sp0, 42.0) andalso approx (1.0e~6, #y sp0, ~17.0))
    end

  val tests =
    Test.describe "graphviz/cola-constraints"
      [Test.it "sep-and-align-constraints" testSepAndAlignConstraints,
       Test.it "overlap-removal-with-coincident-aligned-nodes" testOverlapRemovalWithCoincidentAlignedNodes,
       Test.it "pinned-constraints-steppable-and-infeasible" testPinnedConstraintsSteppableAndInfeasible,
       Test.it "pinned-infeasibility-self-gap-and-singleton" testPinnedInfeasibilitySelfGapAndSingleton]
end

structure GraphForceColaTestsMain =
  Main (struct val name = "graphviz/cola-constraints" val tests = GraphForceColaTests.tests end)
val () = GraphForceColaTestsMain.main ()
