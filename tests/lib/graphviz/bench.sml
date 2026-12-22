(* libraries: test/unit collections random color geom2d geom3d math/float font image draw viz graph graphviz *)
(* M22 scale benchmark suite for lib/graphviz:
   PivotMDS, Yifan Hu (sfdp), ForceAtlas2, and Barnes-Hut quadtree on 10^3 - 10^4
   nodes; Sugiyama / ELK layered layout on 240 nodes with ports and clusters; and
   OGDF planarization / orthogonal layout on Rome-style fixtures (10 - 100 nodes).

   Default invocation (no --bench argument) runs fast (< 2s) unit smoke checks
   under Test.describe "graphviz/bench" + Main so `make test-lib` stays fast.
   Passing `--bench` runs full -O2 scale workloads suitable for `bin/runevm --count`. *)
structure GraphVizBench =
struct
  val check = Expect.that
  structure G2 = Geom2d
  structure GF = GraphForce
  structure GL = GraphLayered
  structure GO = GraphOrtho
  structure GP = GraphPort

  fun fmt (digits : int) (x : real) : string =
    if not (Real.isFinite x) then
      if x > 0.0 then "inf" else if x < 0.0 then "-inf" else "nan"
    else if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  fun padR (width : int, s : string) : string =
    if String.size s >= width then s
    else s ^ CharVector.tabulate (width - String.size s, fn _ => #" ")

  fun padL (width : int, s : string) : string =
    if String.size s >= width then s
    else CharVector.tabulate (width - String.size s, fn _ => #" ") ^ s

  fun timeMs (f : unit -> 'a) : 'a * real =
    let
      val t0 = Timer.startRealTimer ()
      val res = f ()
      val ms = Time.toReal (Timer.checkRealTimer t0) * 1000.0
    in
      (res, ms)
    end

  fun ratePerSec (amount : real, ms : real) : real =
    if ms > 0.001 then amount / (ms / 1000.0) else 0.0

  fun printMdHeader () : unit = (
    print "GraphViz M22 Scale Benchmark Suite\n\n";
    print ("| " ^ padR (40, "Workload") ^ " | " ^ padR (20, "Scale (V / E)") ^ " | "
           ^ padL (10, "Time (ms)") ^ " | " ^ padL (16, "Throughput") ^ " | "
           ^ "Details |\n");
    print ("|" ^ CharVector.tabulate (42, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (22, fn _ => #"-")
           ^ "|" ^ CharVector.tabulate (11, fn _ => #"-") ^ ":"
           ^ "|" ^ CharVector.tabulate (17, fn _ => #"-") ^ ":"
           ^ "|---------|\n")
  )

  fun printMdRow (workload : string, scope : string, ms : real,
                  throughput : string, details : string) : unit =
    print ("| " ^ padR (40, workload) ^ " | " ^ padR (20, scope) ^ " | "
           ^ padL (10, fmt 1 ms) ^ " | " ^ padL (16, throughput) ^ " | "
           ^ details ^ " |\n")

  fun scaleStr (g : ('n, 'e) Graph.t) : string =
    Int.toString (Graph.nodeCount g) ^ " / " ^ Int.toString (Graph.edgeCount g)

  (* ---- Deterministic graph fixtures ---- *)

  fun makeSparseBaGraph (n : int, m : int, seed : Word64.word) : (int, unit) Graph.t =
    let
      val (csr, _) = GraphGen.barabasiAlbert {
        direction = GraphCsr.Undirected, n = n, m = m
      } (Random.fromSeed seed)
    in
      Graph.mapEdges (fn _ => ()) (Graph.fromCsr csr)
    end

  fun makeGridGraph (rows : int, cols : int) : (int, unit) Graph.t =
    Graph.mapEdges (fn _ => ()) (Graph.fromCsr (GraphGen.grid (GraphCsr.Undirected, {rows = rows, cols = cols})))

  (* Rome-style sparse near-planar graph with n nodes and ~1.35 * n edges *)
  fun makeRomeStyleGraph (n : int, seed : Word64.word) : (int, unit) Graph.t =
    let
      val rng0 = Random.fromSeed seed
      val spine = List.tabulate (n - 1, fn i => (i, i + 1, ()))
      val extraCount = Int.max (1, (n * 35) div 100)
      fun addExtra (0, _, acc) = acc
        | addExtra (k, rng, acc) =
            let
              val (u, rng1) = Random.int (0, n - 1) rng
              val (off, rng2) = Random.int (2, Int.min (n - 1, 8)) rng1
              val v = (u + off) mod n
            in
              if u = v then addExtra (k, rng2, acc)
              else addExtra (k - 1, rng2, (u, v, ()) :: acc)
            end
      val extras = addExtra (extraCount, rng0, [])
    in
      Graph.fromEdges Graph.Undirected {
        nodes = List.tabulate (n, fn i => i),
        edges = spine @ extras
      }
    end

  (* Layered DAG with ranks * width nodes, skip edges, ELK ports, and nested clusters *)
  fun makeLayeredPortClusterDag (ranks : int, width : int)
      : (int, unit) Graph.t * GL.options =
    let
      val n = ranks * width
      fun nid (r, c) = r * width + c
      fun buildEdges (r, c, acc) =
        if r >= ranks - 1 then List.rev acc
        else if c >= width then buildEdges (r + 1, 0, acc)
        else
          let
            val u = nid (r, c)
            val v1 = nid (r + 1, c)
            val v2 = nid (r + 1, (c + 1) mod width)
            val acc1 = (u, v1, ()) :: (u, v2, ()) :: acc
            val acc2 =
              if r + 2 < ranks andalso c mod 4 = 0 then
                (u, nid (r + 2, (c + 2) mod width), ()) :: acc1
              else acc1
          in
            buildEdges (r, c + 1, acc2)
          end
      val edges = buildEdges (0, 0, [])
      val g = Graph.fromEdges Graph.Directed {
        nodes = List.tabulate (n, fn i => i),
        edges = edges
      }
      (* 2-level cluster hierarchy: 0 -> {1, 2}, 1 -> {3, 4}, 2 -> {5, 6} *)
      val h = GraphHierarchy.fromTree {
        root = 0,
        children = fn 0 => [1, 2] | 1 => [3, 4] | 2 => [5, 6] | _ => [],
        nodeCluster = fn u => 3 + ((u * 4) div Int.max (1, n)),
        clusterCount = 7,
        nodeCount = n
      }
      fun mkSpec (id, side, ord) : GP.port_spec = {
        id = id, side = side, order = ord, ratio = NONE,
        borderOffsetPt = 0.0, localOffset = NONE, size = {width = 4.0, height = 4.0}
      }
      val opts : GL.options = {
        rankdir = GL.RankTB,
        cycleBreaker = GL.CycleGreedyFas,
        rankAssigner = GL.RankNetworkSimplex,
        crossingMinimizer = GL.CrossBarycenter,
        coordAssigner = GL.CoordBrandesKopf,
        edgeRouter = GL.RouteSpline,
        nodesepPt = 20.0,
        ranksepPt = 36.0,
        clusterPaddingPt = 10.0,
        defaultNodeSize = {width = 32.0, height = 20.0},
        defaultNodeShape = GraphShape.RoundedBox,
        nodeSize = fn _ => {width = 32.0, height = 20.0},
        nodeShape = fn _ => GraphShape.RoundedBox,
        nodePorts = fn _ => SOME {
          constraint = GP.PortsFixedOrder,
          ports = [
            mkSpec ("in", GP.PortNorth, 0),
            mkSpec ("out", GP.PortSouth, 0)
          ]
        },
        edgePorts = fn _ => SOME {
          srcPort = SOME "out",
          dstPort = SOME "in",
          weight = 1.0,
          minLen = 1
        },
        rankConstraints = [],
        hierarchy = SOME h,
        hyperedges = [],
        swimlaneOrientation = GL.LaneNone,
        swimlanes = [],
        limits = GraphVizLimits.defaultLimits,
        crossingPasses = 4,
        phaseHooks = GL.defaultHooks
      }
    in
      (g, opts)
    end

  fun mkForceOpts (alg : GF.algorithm, maxIter : int, pivots : int) : GF.options = {
    algorithm = alg,
    maxIterations = maxIter,
    tol = #tol GF.defaultOptions,
    seed = #seed GF.defaultOptions,
    edgeWeight = #edgeWeight GF.defaultOptions,
    defaultNodeSize = #defaultNodeSize GF.defaultOptions,
    defaultNodeShape = #defaultNodeShape GF.defaultOptions,
    nodeSize = #nodeSize GF.defaultOptions,
    nodeShape = #nodeShape GF.defaultOptions,
    initialPositions = NONE,
    warmStart = NONE,
    pinned = #pinned GF.defaultOptions,
    pinnedPositions = [],
    hierarchy = NONE,
    limits = GraphVizLimits.defaultLimits,
    stress = GF.defaultStress,
    pivotMds = {pivots = pivots, edgeLengthPt = 40.0, refineIterations = 0},
    cola = GF.defaultCola,
    spectral = GF.defaultSpectral,
    fr = GF.defaultFr,
    sfdp = GF.defaultSfdp,
    fmmm = GF.defaultFmmm,
    forceAtlas2 = GF.defaultForceAtlas2,
    openOrd = GF.defaultOpenOrd,
    clusterOrganic = GF.defaultClusterOrganic
  }

  (* ---- Fast smoke unit tests (< 2s) ---- *)

  fun testSmoke () : unit =
    let
      val gSmall = makeSparseBaGraph (40, 2, 0w5)
      val lMds = GF.layout (mkForceOpts (GF.PivotMds, 10, 12)) gSmall
      val lSfdp = GF.layout (mkForceOpts (GF.YifanHuSfdp, 20, 12)) gSmall
      val lFa2 = GF.layout (mkForceOpts (GF.ForceAtlas2, 20, 12)) gSmall

      val (gDag, lOpts) = makeLayeredPortClusterDag (4, 6)
      val rDag = GL.layoutWithResult lOpts gDag

      val gRome = makeRomeStyleGraph (15, 0w9)
      val rOrtho = GO.layoutWithResult GO.defaultOptions gRome
    in
      check ("force layouts (PivotMDS/sfdp/FA2) complete on 40 nodes",
        Vector.length (#nodes lMds) = 40
        andalso Vector.length (#nodes lSfdp) = 40
        andalso Vector.length (#nodes lFa2) = 40);
      check ("layered port+cluster layout completes on 24 nodes",
        Vector.length (#nodes (#layout rDag)) = 24
        andalso Vector.length (#clusters (#layout rDag)) >= 1);
      check ("ortho layout completes strictly orthogonal on 15-node Rome fixture",
        Vector.length (#nodes (#layout rOrtho)) = 15
        andalso GO.isStrictlyOrthogonal (#layout rOrtho))
    end

  val tests =
    Test.describe "graphviz/bench"
      [Test.it "scale-smoke" testSmoke]

  (* ---- Full -O2 scale benchmarks (--bench) ---- *)

  fun benchForceAndBarnesHut () : real =
    let
      val g1k = makeSparseBaGraph (1000, 2, 0w101)
      val g3k = makeGridGraph (55, 55) (* 3025 nodes *)
      val g5k = makeSparseBaGraph (5000, 2, 0w202)

      val (lMds1k, mds1kMs) = timeMs (fn () =>
        GF.layout (mkForceOpts (GF.PivotMds, 10, 32)) g1k)
      val (lMds5k, mds5kMs) = timeMs (fn () =>
        GF.layout (mkForceOpts (GF.PivotMds, 10, 32)) g5k)

      val (rSfdp1k, sfdp1kMs) = timeMs (fn () =>
        GF.layoutWithResult (mkForceOpts (GF.YifanHuSfdp, 40, 32)) g1k)
      val (rSfdp3k, sfdp3kMs) = timeMs (fn () =>
        GF.layoutWithResult (mkForceOpts (GF.YifanHuSfdp, 35, 32)) g3k)

      val (rFa1k, fa1kMs) = timeMs (fn () =>
        GF.layoutWithResult (mkForceOpts (GF.ForceAtlas2, 40, 32)) g1k)
      val (rFa3k, fa3kMs) = timeMs (fn () =>
        GF.layoutWithResult (mkForceOpts (GF.ForceAtlas2, 30, 32)) g3k)

      (* Direct Barnes-Hut 10,000-node quadtree build + multipole force sweep *)
      val bodies10k = Vector.tabulate (10000, fn i =>
        let
          val ang = Real.fromInt i * 0.6180339887
          val r = Math.sqrt (Real.fromInt i) * 5.0
        in
          {id = i, pos = G2.pt (r * Math.cos ang, r * Math.sin ang), mass = 1.0}
        end)
      val (bhSum, bh10kMs) = timeMs (fn () =>
        let
          val qt = Geom2dSpatial.buildQuadtree {quadrupole = false} bodies10k
          fun sweep (i, acc) =
            if i >= 10000 then acc
            else
              let
                val p = #pos (Vector.sub (bodies10k, i))
                val (fx, fy) = Geom2dSpatial.foldForces {theta = 0.8, softening = 1.0e~4}
                  qt p (fn (fnNode, (ax, ay)) =>
                    let
                      val dx = #x p - #x (#pos fnNode)
                      val dy = #y p - #y (#pos fnNode)
                    in
                      (ax + dx / #distSq fnNode, ay + dy / #distSq fnNode)
                    end) (0.0, 0.0)
              in
                sweep (i + 1, acc + Real.abs fx + Real.abs fy)
              end
        in
          sweep (0, 0.0)
        end)
    in
      printMdRow ("GraphForce.PivotMds (1k BA)", scaleStr g1k, mds1kMs,
                  fmt 0 (ratePerSec (Real.fromInt (Graph.nodeCount g1k), mds1kMs)) ^ " V/s",
                  "32 landmarks, " ^ Int.toString (Vector.length (#nodes lMds1k)) ^ " placed");
      printMdRow ("GraphForce.PivotMds (5k BA)", scaleStr g5k, mds5kMs,
                  fmt 0 (ratePerSec (Real.fromInt (Graph.nodeCount g5k), mds5kMs)) ^ " V/s",
                  "32 landmarks, " ^ Int.toString (Vector.length (#nodes lMds5k)) ^ " placed");
      printMdRow ("GraphForce.YifanHuSfdp (1k BA)", scaleStr g1k, sfdp1kMs,
                  fmt 0 (ratePerSec (Real.fromInt (Graph.nodeCount g1k), sfdp1kMs)) ^ " V/s",
                  Int.toString (#iterations rSfdp1k) ^ " iters, E=" ^ fmt 1 (#energy rSfdp1k));
      printMdRow ("GraphForce.YifanHuSfdp (3k Grid)", scaleStr g3k, sfdp3kMs,
                  fmt 0 (ratePerSec (Real.fromInt (Graph.nodeCount g3k), sfdp3kMs)) ^ " V/s",
                  Int.toString (#iterations rSfdp3k) ^ " iters");
      printMdRow ("GraphForce.ForceAtlas2 (1k BA)", scaleStr g1k, fa1kMs,
                  fmt 0 (ratePerSec (Real.fromInt (Graph.nodeCount g1k), fa1kMs)) ^ " V/s",
                  Int.toString (#iterations rFa1k) ^ " iters (Barnes-Hut)");
      printMdRow ("GraphForce.ForceAtlas2 (3k Grid)", scaleStr g3k, fa3kMs,
                  fmt 0 (ratePerSec (Real.fromInt (Graph.nodeCount g3k), fa3kMs)) ^ " V/s",
                  Int.toString (#iterations rFa3k) ^ " iters (Barnes-Hut)");
      printMdRow ("Geom2dSpatial Barnes-Hut (10k)", "10000 bodies", bh10kMs,
                  fmt 0 (ratePerSec (10000.0, bh10kMs)) ^ " V/s",
                  "theta=0.8, |F|=" ^ fmt 1 bhSum);
      mds1kMs + mds5kMs + sfdp1kMs + sfdp3kMs + fa1kMs + fa3kMs + bh10kMs
    end

  fun benchLayeredAndOrtho () : real =
    let
      (* 240-node layered DAG with ELK ports and nested clusters *)
      val (g240, opts240) = makeLayeredPortClusterDag (12, 20)
      val (rLay240, lay240Ms) = timeMs (fn () => GL.layoutWithResult opts240 g240)

      (* Rome-style fixtures (10, 30, 60, 100 nodes) under OrthoTamassia & OrthoKandinsky *)
      val rome10 = makeRomeStyleGraph (10, 0w11)
      val rome30 = makeRomeStyleGraph (30, 0w31)
      val rome60 = makeRomeStyleGraph (60, 0w61)
      val rome100 = makeRomeStyleGraph (100, 0w101)

      val (r10, t10) = timeMs (fn () => GO.layoutWithResult GO.defaultOptions rome10)
      val (r30, t30) = timeMs (fn () => GO.layoutWithResult GO.defaultOptions rome30)
      val (r60, t60) = timeMs (fn () => GO.layoutWithResult GO.defaultOptions rome60)
      val (r100, t100) = timeMs (fn () => GO.layoutWithResult GO.defaultOptions rome100)
      val kandOpts = GO.withAlgorithm GO.OrthoKandinsky GO.defaultOptions
      val (rk60, tk60) = timeMs (fn () => GO.layoutWithResult kandOpts rome60)
    in
      printMdRow ("GraphLayered Sugiyama+Ports+Clust", scaleStr g240, lay240Ms,
                  fmt 0 (ratePerSec (Real.fromInt (Graph.nodeCount g240), lay240Ms)) ^ " V/s",
                  Int.toString (#dummyCount rLay240) ^ " dummies, "
                  ^ Int.toString (#crossingCount rLay240) ^ " crossings, "
                  ^ Int.toString (Vector.length (#clusters (#layout rLay240))) ^ " clusters");
      printMdRow ("GraphOrtho Tamassia (Rome-10)", scaleStr rome10, t10,
                  fmt 0 (ratePerSec (10.0, t10)) ^ " V/s",
                  Int.toString (#crossingCount r10) ^ " cross, " ^ Int.toString (#bendCount r10) ^ " bends");
      printMdRow ("GraphOrtho Tamassia (Rome-30)", scaleStr rome30, t30,
                  fmt 0 (ratePerSec (30.0, t30)) ^ " V/s",
                  Int.toString (#crossingCount r30) ^ " cross, " ^ Int.toString (#bendCount r30) ^ " bends");
      printMdRow ("GraphOrtho Tamassia (Rome-60)", scaleStr rome60, t60,
                  fmt 0 (ratePerSec (60.0, t60)) ^ " V/s",
                  Int.toString (#crossingCount r60) ^ " cross, " ^ Int.toString (#bendCount r60) ^ " bends");
      printMdRow ("GraphOrtho Tamassia (Rome-100)", scaleStr rome100, t100,
                  fmt 0 (ratePerSec (100.0, t100)) ^ " V/s",
                  Int.toString (#crossingCount r100) ^ " cross, " ^ Int.toString (#bendCount r100) ^ " bends");
      printMdRow ("GraphOrtho Kandinsky (Rome-60)", scaleStr rome60, tk60,
                  fmt 0 (ratePerSec (60.0, tk60)) ^ " V/s",
                  Int.toString (#crossingCount rk60) ^ " cross, " ^ Int.toString (#bendCount rk60) ^ " bends");
      lay240Ms + t10 + t30 + t60 + t100 + tk60
    end

  fun runBench (args : string list) : unit =
    let
      fun has s = List.exists (fn a => a = s) args
      val wantCat = has "force" orelse has "layered"
      fun doCat c = not wantCat orelse has c
      val () = printMdHeader ()
      val t1 = if doCat "force" then benchForceAndBarnesHut () else 0.0
      val t2 = if doCat "layered" then benchLayeredAndOrtho () else 0.0
    in
      printMdRow ("TOTAL", "GraphViz M22 suite", t1 + t2, "-", "deterministic offline layouts")
    end
end

structure GraphVizBenchMain =
  Main (struct val name = "graphviz/bench" val tests = GraphVizBench.tests end)

val () =
  let
    val args = CommandLine.arguments ()
    val isBench = List.exists (fn a => a = "--bench") args
  in
    if isBench then GraphVizBench.runBench args
    else GraphVizBenchMain.main ()
  end
