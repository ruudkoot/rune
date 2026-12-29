(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* Unit tests for GraphForce stress, MDS, and spectral engines: Kamada-Kawai,
   Gansner-Koren-North Stress Majorization (CG and SparseSym), Brandes-Pich
   PivotMDS (including large-scale grids), Spectral/Hall, steppable bit-identity,
   warm-starting, pinned nodes, and coincident-node tie-breaking. *)
structure GraphForceStressMdsTests =
struct
  val check = Expect.that
  structure GF = GraphForce
  structure GG = GraphGeom
  structure LM = LayoutMetrics
  structure G = Geom2d

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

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

  fun allFiniteLayout (lay : GG.layout) : bool =
    Vector.all (fn (ng : GG.node_geom) =>
      G.isFinitePoint (#center ng)
      andalso Real.isFinite (#minX (#box ng))
      andalso Real.isFinite (#maxY (#box ng))) (#nodes lay)
    andalso Vector.all (fn (eg : GG.edge_geom) =>
      List.all G.isFiniteSegment (#segments eg)) (#edges lay)

  fun mkCycle n =
    Graph.fromEdges Graph.Undirected {
      nodes = List.tabulate (n, fn i => i),
      edges = List.tabulate (n, fn i => (i, (i + 1) mod n, ()))
    }

  fun mkPath n =
    Graph.fromEdges Graph.Undirected {
      nodes = List.tabulate (n, fn i => i),
      edges = List.tabulate (Int.max (0, n - 1), fn i => (i, i + 1, ()))
    }

  fun mkGrid (rows, cols) =
    let
      val hEdges = List.concat (List.tabulate (rows, fn r =>
        List.tabulate (Int.max (0, cols - 1), fn c =>
          (r * cols + c, r * cols + c + 1, ()))))
      val vEdges = List.concat (List.tabulate (Int.max (0, rows - 1), fn r =>
        List.tabulate (cols, fn c =>
          (r * cols + c, (r + 1) * cols + c, ()))))
    in
      Graph.fromEdges Graph.Undirected {
        nodes = List.tabulate (rows * cols, fn i => i),
        edges = hEdges @ vEdges
      }
    end

  fun mkPetersen () =
    Graph.fromEdges Graph.Undirected {
      nodes = List.tabulate (10, fn i => i),
      edges =
        List.tabulate (5, fn i => (i, (i + 1) mod 5, ()))
        @ List.tabulate (5, fn i => (i, 5 + i, ()))
        @ List.tabulate (5, fn i => (5 + i, 5 + ((i + 2) mod 5), ()))
    }

  fun nodeCenter (lay : GG.layout, u : Graph.node_id) : G.point =
    case GG.findNode (lay, u) of
      SOME ng => #center ng
    | NONE => G.origin

  fun withMaxIter (n : int, opts : GF.options) : GF.options = {
    algorithm = #algorithm opts,
    maxIterations = n,
    tol = #tol opts,
    seed = #seed opts,
    edgeWeight = #edgeWeight opts,
    defaultNodeSize = #defaultNodeSize opts,
    defaultNodeShape = #defaultNodeShape opts,
    nodeSize = #nodeSize opts,
    nodeShape = #nodeShape opts,
    initialPositions = #initialPositions opts,
    warmStart = #warmStart opts,
    pinned = #pinned opts,
    pinnedPositions = #pinnedPositions opts,
    hierarchy = #hierarchy opts,
    limits = #limits opts,
    stress = #stress opts,
    pivotMds = #pivotMds opts,
    cola = #cola opts,
    spectral = #spectral opts,
    fr = #fr opts,
    sfdp = #sfdp opts,
    fmmm = #fmmm opts,
    forceAtlas2 = #forceAtlas2 opts,
    openOrd = #openOrd opts,
    clusterOrganic = #clusterOrganic opts
  }

  fun withPinned (pinPts, opts : GF.options) : GF.options = {
    algorithm = #algorithm opts,
    maxIterations = #maxIterations opts,
    tol = #tol opts,
    seed = #seed opts,
    edgeWeight = #edgeWeight opts,
    defaultNodeSize = #defaultNodeSize opts,
    defaultNodeShape = #defaultNodeShape opts,
    nodeSize = #nodeSize opts,
    nodeShape = #nodeShape opts,
    initialPositions = #initialPositions opts,
    warmStart = #warmStart opts,
    pinned = #pinned opts,
    pinnedPositions = pinPts,
    hierarchy = #hierarchy opts,
    limits = #limits opts,
    stress = #stress opts,
    pivotMds = #pivotMds opts,
    cola = #cola opts,
    spectral = #spectral opts,
    fr = #fr opts,
    sfdp = #sfdp opts,
    fmmm = #fmmm opts,
    forceAtlas2 = #forceAtlas2 opts,
    openOrd = #openOrd opts,
    clusterOrganic = #clusterOrganic opts
  }

  fun withInitPos (initPts, warmOpt, opts : GF.options) : GF.options = {
    algorithm = #algorithm opts,
    maxIterations = #maxIterations opts,
    tol = #tol opts,
    seed = #seed opts,
    edgeWeight = #edgeWeight opts,
    defaultNodeSize = #defaultNodeSize opts,
    defaultNodeShape = #defaultNodeShape opts,
    nodeSize = #nodeSize opts,
    nodeShape = #nodeShape opts,
    initialPositions = initPts,
    warmStart = warmOpt,
    pinned = #pinned opts,
    pinnedPositions = #pinnedPositions opts,
    hierarchy = #hierarchy opts,
    limits = #limits opts,
    stress = #stress opts,
    pivotMds = #pivotMds opts,
    cola = #cola opts,
    spectral = #spectral opts,
    fr = #fr opts,
    sfdp = #sfdp opts,
    fmmm = #fmmm opts,
    forceAtlas2 = #forceAtlas2 opts,
    openOrd = #openOrd opts,
    clusterOrganic = #clusterOrganic opts
  }

  fun withStressSolver (sol : GF.linear_solver, opts : GF.options) : GF.options = {
    algorithm = #algorithm opts,
    maxIterations = #maxIterations opts,
    tol = #tol opts,
    seed = #seed opts,
    edgeWeight = #edgeWeight opts,
    defaultNodeSize = #defaultNodeSize opts,
    defaultNodeShape = #defaultNodeShape opts,
    nodeSize = #nodeSize opts,
    nodeShape = #nodeShape opts,
    initialPositions = #initialPositions opts,
    warmStart = #warmStart opts,
    pinned = #pinned opts,
    pinnedPositions = #pinnedPositions opts,
    hierarchy = #hierarchy opts,
    limits = #limits opts,
    stress = {
      edgeLengthPt = #edgeLengthPt (#stress opts),
      weightAlpha = #weightAlpha (#stress opts),
      linearSolver = sol,
      solverTol = #solverTol (#stress opts),
      disconnectedGapPt = #disconnectedGapPt (#stress opts)
    },
    pivotMds = #pivotMds opts,
    cola = #cola opts,
    spectral = #spectral opts,
    fr = #fr opts,
    sfdp = #sfdp opts,
    fmmm = #fmmm opts,
    forceAtlas2 = #forceAtlas2 opts,
    openOrd = #openOrd opts,
    clusterOrganic = #clusterOrganic opts
  }

  fun testKamadaKawaiAndStressMaj () =
    let
      val c6 = mkCycle 6
      val grid33 = mkGrid (3, 3)

      val kkOpts = withMaxIter (120, GF.withAlgorithm GF.KamadaKawai GF.defaultOptions)
      val kkRes = GF.layoutWithResult kkOpts c6
      val kkGrid = GF.layout kkOpts grid33

      (* Stress Majorization: verify monotonically decreasing energy step-by-step *)
      val smCgOpts = withStressSolver (GF.SolveCg,
        withMaxIter (60, GF.withAlgorithm GF.StressMajorization GF.defaultOptions))
      val smSymOpts = withStressSolver (GF.SolveSparseSym,
        withMaxIter (60, GF.withAlgorithm GF.StressMajorization GF.defaultOptions))

      fun checkMonotonic (opts, g) =
        let
          val st0 = GF.init opts g
          fun walk (st, i, prevE, ok) =
            if i >= 25 orelse GF.converged st then (ok, GF.energy st)
            else
              let
                val st' = GF.step st
                val e' = GF.energy st'
              in
                walk (st', i + 1, e', ok andalso e' <= prevE + 1.0e~7)
              end
        in
          walk (st0, 0, GF.energy st0, true)
        end

      val (monoKk, eEndKk) = checkMonotonic (kkOpts, c6)
      val (monoCg, eEndCg) = checkMonotonic (smCgOpts, grid33)
      val (monoSym, eEndSym) = checkMonotonic (smSymOpts, grid33)
      val smGridCg = GF.layout smCgOpts grid33
      val smGridSym = GF.layout smSymOpts grid33
      val mGrid = LM.evaluate (grid33, smGridSym)
      val kkStress = LM.normalizedStress (c6, #layout kkRes)
    in
      check ("KamadaKawai decreases energy monotonically and achieves zero crossings on C6 and 3x3 grid",
        monoKk andalso eEndKk >= 0.0
        andalso allFiniteLayout (#layout kkRes)
        andalso allFiniteLayout kkGrid
        andalso LM.crossings (#layout kkRes) = 0
        andalso LM.crossings kkGrid = 0
        andalso kkStress < 0.15);
      check ("StressMajorization energy decreases monotonically under SolveCg and SolveSparseSym",
        monoCg andalso monoSym
        andalso approx (1.0e~3, eEndCg, eEndSym)
        andalso LM.crossings smGridCg = 0
        andalso LM.crossings smGridSym = 0
        andalso #normalizedStress mGrid < 0.08)
    end

  fun testPivotMdsAndScale () =
    let
      val pet = mkPetersen ()
      val grid10 = mkGrid (10, 10)
      val pmOpts0 = GF.withAlgorithm GF.PivotMds GF.defaultOptions
      val layPet = GF.layout pmOpts0 pet
      val layGrid10 = GF.layout pmOpts0 grid10

      (* Refined PivotMDS *)
      val pmRefOpts : GF.options = {
        algorithm = GF.PivotMds,
        maxIterations = 20,
        tol = #tol GF.defaultOptions,
        seed = #seed GF.defaultOptions,
        edgeWeight = #edgeWeight GF.defaultOptions,
        defaultNodeSize = #defaultNodeSize GF.defaultOptions,
        defaultNodeShape = #defaultNodeShape GF.defaultOptions,
        nodeSize = #nodeSize GF.defaultOptions,
        nodeShape = #nodeShape GF.defaultOptions,
        initialPositions = NONE,
        warmStart = NONE,
        pinned = fn _ => false,
        pinnedPositions = [],
        hierarchy = NONE,
        limits = GraphVizLimits.defaultLimits,
        stress = GF.defaultStress,
        pivotMds = {pivots = 25, edgeLengthPt = 50.0, refineIterations = 10},
        cola = GF.defaultCola,
        spectral = GF.defaultSpectral,
        fr = GF.defaultFr,
        sfdp = GF.defaultSfdp,
        fmmm = GF.defaultFmmm,
        forceAtlas2 = GF.defaultForceAtlas2,
        openOrd = GF.defaultOpenOrd,
        clusterOrganic = GF.defaultClusterOrganic
      }
      val st0 = GF.init pmRefOpts grid10
      val st1 = GF.step st0
      val stEnd = GF.stepN (st0, 20)
      val e1 = GF.energy st1
      val eEnd = GF.energy stEnd

      (* Scale test: 2000-node path/grid with PivotMDS *)
      val bigGrid = mkGrid (40, 50)
      val pmBigOpts : GF.options = {
        algorithm = GF.PivotMds,
        maxIterations = 5,
        tol = #tol GF.defaultOptions,
        seed = #seed GF.defaultOptions,
        edgeWeight = #edgeWeight GF.defaultOptions,
        defaultNodeSize = #defaultNodeSize GF.defaultOptions,
        defaultNodeShape = #defaultNodeShape GF.defaultOptions,
        nodeSize = #nodeSize GF.defaultOptions,
        nodeShape = #nodeShape GF.defaultOptions,
        initialPositions = NONE,
        warmStart = NONE,
        pinned = fn _ => false,
        pinnedPositions = [],
        hierarchy = NONE,
        limits = GraphVizLimits.defaultLimits,
        stress = GF.defaultStress,
        pivotMds = {pivots = 30, edgeLengthPt = 30.0, refineIterations = 0},
        cola = GF.defaultCola,
        spectral = GF.defaultSpectral,
        fr = #fr GF.defaultOptions,
        sfdp = #sfdp GF.defaultOptions,
        fmmm = #fmmm GF.defaultOptions,
        forceAtlas2 = #forceAtlas2 GF.defaultOptions,
        openOrd = #openOrd GF.defaultOptions,
        clusterOrganic = #clusterOrganic GF.defaultOptions
      }
      val bigLay = GF.layout pmBigOpts bigGrid
    in
      check ("PivotMds lays out Petersen and 10x10 grid cleanly",
        allFiniteLayout layPet
        andalso allFiniteLayout layGrid10
        andalso LM.crossings layGrid10 = 0
        andalso #widthPt layGrid10 > 100.0);
      check ("PivotMds sparse refinement reduces edge stress energy",
        eEnd <= e1 + 1.0e~6);
      check ("PivotMds scales cleanly to 2000-node grid",
        Vector.length (#nodes bigLay) = 2000
        andalso allFiniteLayout bigLay
        andalso #widthPt bigLay > 100.0)
    end

  fun testSpectralHall () =
    let
      val path6 = mkPath 6
      val spOpts = GF.withAlgorithm GF.SpectralHall GF.defaultOptions
      val layPath = GF.layout spOpts path6
      val xs = List.tabulate (6, fn u => #x (nodeCenter (layPath, u)))
      fun isStrictMono cmp (a :: (tl as (b :: _))) = cmp (a, b) andalso isStrictMono cmp tl
        | isStrictMono _ _ = true
      val monoPath = isStrictMono (fn (a, b) => a < b) xs orelse isStrictMono (fn (a, b) => a > b) xs

      (* Disconnected 2-component graph *)
      val discG = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4, 5],
        edges = [(0, 1, ()), (1, 2, ()), (2, 0, ()), (3, 4, ()), (4, 5, ()), (5, 3, ())]
      }
      val layDisc = GF.layout spOpts discG
    in
      check ("SpectralHall orders path vertices monotonically along Fiedler axis",
        allFiniteLayout layPath andalso monoPath);
      check ("SpectralHall separates disconnected components cleanly",
        allFiniteLayout layDisc
        andalso G.dist (nodeCenter (layDisc, 0), nodeCenter (layDisc, 3)) > 40.0)
    end

  fun testSteppablePinningWarmStartAndDegenerates () =
    let
      val g = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, ()), (1, 2, ()), (2, 3, ()), (3, 4, ()), (0, 4, ()), (0, 0, ()), (1, 2, ())]
      }
      val algs = [GF.KamadaKawai, GF.StressMajorization, GF.PivotMds, GF.SpectralHall]

      val bitIdenticalAll = List.all (fn alg =>
        let
          val opts = withMaxIter (40, GF.withAlgorithm alg GF.defaultOptions)
          val layMono = GF.layout opts g
          val stEnd = GF.stepN (GF.init opts g, #maxIterations opts)
          val layStepped = GF.snapshot stEnd
        in
          layoutBitEqual (layMono, layStepped)
        end) algs

      (* Pinned nodes stay at exact pinned coordinates *)
      val pinOpts = withPinned ([(0, G.pt (~100.0, 25.0)), (3, G.pt (100.0, ~25.0))],
        withMaxIter (50, GF.withAlgorithm GF.StressMajorization GF.defaultOptions))
      val pinLay = GF.layout pinOpts g
      val p0 = nodeCenter (pinLay, 0)
      val p3 = nodeCenter (pinLay, 3)

      (* Coincident initial positions at origin *)
      val coinPos = SOME [(0, G.origin), (1, G.origin), (2, G.origin), (3, G.origin), (4, G.origin)]
      val coinAllOk = List.all (fn alg =>
        let
          val opts = withInitPos (coinPos, NONE, withMaxIter (30, GF.withAlgorithm alg GF.defaultOptions))
          val lay = GF.layout opts g
        in
          allFiniteLayout lay
          andalso G.dist (nodeCenter (lay, 0), nodeCenter (lay, 2)) > 1.0
        end) algs

      (* Warm start *)
      val warmLay = GF.layout (withInitPos (NONE, SOME pinLay,
        withMaxIter (10, GF.withAlgorithm GF.StressMajorization GF.defaultOptions))) g

      (* Empty and 1-node graphs *)
      val emptyLay = GF.layout GF.defaultOptions (Graph.empty Graph.Undirected)
      val singleG = Graph.fromEdges Graph.Undirected {nodes = [0], edges = [(0, 0, ())]}
      val singleLay = GF.layout GF.defaultOptions singleG

      (* Invalid option rejection *)
      val badRaised =
        (ignore (GF.init (withMaxIter (~1, GF.defaultOptions)) g); false)
        handle GraphError.GraphError {code = GraphError.InvalidArgument, ...} => true
             | _ => false
    in
      check ("stepN vs layout is bit-identical across all stress and spectral solvers",
        bitIdenticalAll);
      check ("pinnedPositions hold nodes strictly fixed",
        Real.== (#x p0, ~100.0) andalso Real.== (#y p0, 25.0)
        andalso Real.== (#x p3, 100.0) andalso Real.== (#y p3, ~25.0));
      check ("coincident initial positions break ties deterministically with no NaN/Inf",
        coinAllOk andalso allFiniteLayout warmLay);
      check ("empty and single-node graphs and invalid option checks behave cleanly",
        Vector.length (#nodes emptyLay) = 0
        andalso Vector.length (#nodes singleLay) = 1
        andalso allFiniteLayout singleLay
        andalso badRaised)
    end

  fun testStressHardeningAndPivotLimits () =
    let
      val c5 = mkCycle 5
      val base = GF.defaultOptions
      (* Extreme weightAlpha must clamp cleanly instead of overflowing to Inf/NaN *)
      val extremeAlphaOpts : GF.options = {
        algorithm = GF.StressMajorization,
        maxIterations = 15,
        tol = #tol base, seed = #seed base, edgeWeight = #edgeWeight base,
        defaultNodeSize = #defaultNodeSize base, defaultNodeShape = #defaultNodeShape base,
        nodeSize = #nodeSize base, nodeShape = #nodeShape base,
        initialPositions = NONE, warmStart = NONE,
        pinned = fn _ => false, pinnedPositions = [], hierarchy = NONE,
        limits = GraphVizLimits.defaultLimits,
        stress = {
          edgeLengthPt = 50.0,
          weightAlpha = 1000.0,
          linearSolver = GF.SolveCg,
          solverTol = 1.0e~6,
          disconnectedGapPt = 100.0
        },
        pivotMds = #pivotMds base, cola = #cola base, spectral = #spectral base,
        fr = #fr base, sfdp = #sfdp base, fmmm = #fmmm base,
        forceAtlas2 = #forceAtlas2 base, openOrd = #openOrd base,
        clusterOrganic = #clusterOrganic base
      }
      val layAlpha = GF.layout extremeAlphaOpts c5

      (* PivotMds memory safety limit: k > 2048 rejected immediately with LimitExceeded *)
      val bigPath = mkPath 2100
      val hugePivOpts : GF.options = {
        algorithm = GF.PivotMds,
        maxIterations = 2,
        tol = #tol base, seed = #seed base, edgeWeight = #edgeWeight base,
        defaultNodeSize = #defaultNodeSize base, defaultNodeShape = #defaultNodeShape base,
        nodeSize = #nodeSize base, nodeShape = #nodeShape base,
        initialPositions = NONE, warmStart = NONE,
        pinned = fn _ => false, pinnedPositions = [], hierarchy = NONE,
        limits = GraphVizLimits.defaultLimits,
        stress = #stress base,
        pivotMds = {pivots = 2100, edgeLengthPt = 40.0, refineIterations = 0},
        cola = #cola base, spectral = #spectral base,
        fr = #fr base, sfdp = #sfdp base, fmmm = #fmmm base,
        forceAtlas2 = #forceAtlas2 base, openOrd = #openOrd base,
        clusterOrganic = #clusterOrganic base
      }
      val pivRejected =
        (ignore (GF.init hugePivOpts bigPath); false)
        handle GraphError.GraphError {code = GraphError.LimitExceeded, ...} => true
             | _ => false

      (* SpectralHall on small K3 triangle stays finite *)
      val tri = mkCycle 3
      val layTri = GF.layout (GF.withAlgorithm GF.SpectralHall base) tri
    in
      check ("StressMajorization clamps extreme weightAlpha cleanly without NaN/Inf",
        allFiniteLayout layAlpha);
      check ("PivotMds rejects excessive pivot count with LimitExceeded before dense allocation",
        pivRejected);
      check ("SpectralHall lays out 3-node triangle cleanly with finite coordinates",
        Vector.length (#nodes layTri) = 3 andalso allFiniteLayout layTri)
    end

  val tests =
    Test.describe "graphviz/force-stress-mds"
      [Test.it "kamada-kawai-and-stress-majorization" testKamadaKawaiAndStressMaj,
       Test.it "pivot-mds-and-scale" testPivotMdsAndScale,
       Test.it "spectral-hall" testSpectralHall,
       Test.it "steppable-pinning-warm-start-and-degenerates" testSteppablePinningWarmStartAndDegenerates,
       Test.it "stress-hardening-and-pivot-limits" testStressHardeningAndPivotLimits]
end

structure GraphForceStressMdsTestsMain =
  Main (struct val name = "graphviz/force-stress-mds" val tests = GraphForceStressMdsTests.tests end)
val () = GraphForceStressMdsTestsMain.main ()
