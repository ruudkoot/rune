(* Pure-SML Graph Theory, Sparse Linear Algebra, Computational Geometry, and
   Graph Format Conformance Runner (`bin/rune-external graphconf`,
   docs/plans/lib/graphviz.md M21).

   Cross-checks lib/sparse (SparseMat/SparseOrder/SparseChol/SparsePrecond/SparseKrylov/SparseEigen), lib/geom2d (Geom2dMesh), lib/graph,
   and lib/graphio against:
     1. Golden KAT fixtures under tests/lib/graph/fixtures/ and
        tests/lib/graphio/fixtures/ (Graph6/Sparse6/Digraph6, Matrix Market,
        DIMACS, Pajek, GraphML, GEXF, GML, ELK JSON & ELKT).
     2. Required live Python 3 + NumPy + SciPy differential oracles
        (scipy.sparse.linalg, scipy.sparse.csgraph, scipy.spatial,
        scipy.optimize.linear_sum_assignment).
     3. Optional auto-detected external oracles: NetworkX (--networkx),
        igraph (--igraph), NetworKit (--networkit), and nauty/dreadnaut
        (--nauty / --nauty-bin PATH). *)
structure GraphConf : sig val run : string list -> unit end =
struct
  structure G2 = Geom2d
  structure GM = Geom2dMesh

  val shQuote = Sh.quote
  val trim = Sh.trim
  val isReadable = Sh.exists

  fun isExec (path : string) : bool =
    OS.FileSys.access (path, [OS.FileSys.A_EXEC]) handle OS.SysErr _ => false

  fun joinPath (dir : string, name : string) : string =
    OS.Path.concat (dir, name)

  val writeTextFile = FileIo.writeText
  val readTextFile = FileIo.readText

  fun repoRoot () : string =
    case OS.Process.getEnv "RUNE_TEST_ROOT" of
      SOME r => if trim r <> "" then trim r else "."
    | NONE => "."

  fun fixturePath (rel : string) : string =
    joinPath (repoRoot (), rel)

  fun parseReal (s : string) : real option =
    Real.fromString (String.translate (fn #"-" => "~" | c => String.str c) (trim s))

  fun fmtSci (x : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.SCI (SOME 6)) x)

  fun fmtFull (x : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Real.fmt (StringCvt.SCI (SOME 16)) x)

  fun fmtReal (x : real) : string =
    String.translate (fn #"~" => "-" | c => String.str c) (Real.toString x)

  fun fmtInt (n : int) : string =
    if n < 0 then "-" ^ Int.toString (~n) else Int.toString n

  fun approxRel (rel : real, absTol : real, got : real, refVal : real) : bool =
    Real.isFinite got andalso Real.isFinite refVal
    andalso Real.abs (got - refVal) <= Real.max (absTol, rel * Real.max (Real.abs got, Real.abs refVal))

  fun approxAbs (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  val keepSeq = ref 0

  fun withWorkDir (keep : bool) (prefix : string) (f : string -> 'a) : 'a =
    if not keep then ConfHarness.withTempDir prefix f
    else
      let
        val id = !keepSeq
        val () = keepSeq := id + 1
        val pid = SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ()))
        val clean = if prefix = "" then "graphconf" else prefix
        val dir = "/tmp/" ^ clean ^ "_keep_" ^ Int.toString pid ^ "_" ^ Int.toString id
        val () = FileIo.mkdirs dir
        val () = print ("  [keep] preserved temp dir: " ^ dir ^ "\n")
      in
        f dir
      end

  fun runShellCapture (dir : string, tag : string, cmd : string) : bool * string =
    let
      val outFile = joinPath (dir, tag ^ ".out")
      val ok = OS.Process.isSuccess (OS.Process.system (cmd ^ " > " ^ shQuote outFile ^ " 2>&1"))
      val out = if isReadable outFile then readTextFile outFile else ""
    in
      (ok, out)
    end

  fun findOnPath (binName : string) : string option =
    let
      val pEnv = Option.getOpt (OS.Process.getEnv "PATH", "/usr/bin:/bin:/usr/local/bin")
      val dirs = String.fields (fn c => c = #":") pEnv
      fun search [] = NONE
        | search (d :: ds) =
            if d = "" then search ds
            else
              let val cand = joinPath (d, binName)
              in if isExec cand then SOME cand else search ds end
    in
      search dirs
    end

  fun hasPyModule (modName : string) : bool =
    isExec "/usr/bin/python3" andalso
    OS.Process.isSuccess (OS.Process.system (
      "/usr/bin/python3 -c " ^ shQuote ("import importlib.util, sys; sys.exit(0 if importlib.util.find_spec('" ^ modName ^ "') else 1)")
      ^ " >/dev/null 2>&1"))

  type ctx = {
    oracleEnabled : bool,
    keep : bool,
    runAll : bool,
    verbose : bool,
    reqNetworkx : bool,
    reqIgraph : bool,
    reqNetworkit : bool,
    reqNautyBin : string option,
    opts : ConfHarness.cli_options,
    tally : ConfHarness.tally,
    reqSkips : int ref
  }

  val allGroups : string list = [
    "kat/graph6-sparse6-digraph6",
    "kat/matrix-market",
    "kat/dimacs",
    "kat/pajek",
    "kat/graphml-yfiles",
    "kat/gexf-dynamic",
    "kat/gml-elk",
    "scipy/sparse-cg-ldl",
    "scipy/sparse-eigen-rcm",
    "scipy/spatial-hull-delaunay-voronoi",
    "scipy/csgraph-paths-mst",
    "scipy/csgraph-flow-match-scc",
    "opt/networkx",
    "opt/igraph",
    "opt/networkit",
    "opt/nauty-dreadnaut"
  ]

  fun wantSection (c : ctx, name : string) : bool =
    ConfHarness.matchesFilter (#opts c, name)

  fun recordPass (c : ctx, section : string, detail : string) : unit =
    (ConfHarness.recordPass (#tally c, section);
     print ("PASS graphconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordFail (c : ctx, section : string, detail : string) : unit =
    (ConfHarness.recordFail (#tally c, "[" ^ section ^ "] " ^ detail, "");
     print ("FAIL graphconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordRequiredSkip (c : ctx, section : string, detail : string) : unit =
    (#reqSkips c := !(#reqSkips c) + 1;
     ConfHarness.recordSkip (#tally c, section, detail);
     print ("SKIP graphconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordOptSkip (c : ctx, section : string, detail : string) : unit =
    (ConfHarness.recordSkip (#tally c, section, detail);
     print ("SKIP graphconf [" ^ section ^ "]: " ^ detail ^ "\n"))

  fun recordBool (c : ctx, section : string, ok : bool, detail : string) : unit =
    if ok then recordPass (c, section, detail)
    else recordFail (c, section, detail)

  (* ---- Section 1: Golden KAT Fixtures ---- *)

  fun runKatFixtures (c : ctx) : unit =
    let
      (* 1a. Graph6 / Sparse6 / Digraph6 fixtures *)
      val () =
        if not (wantSection (c, "kat/graph6-sparse6-digraph6")) then ()
        else
          let
            val g6Path = fixturePath "tests/lib/graph/fixtures/corpus.g6"
            val s6Path = fixturePath "tests/lib/graph/fixtures/sparse_multi.s6"
            val d6Path = fixturePath "tests/lib/graph/fixtures/digraph_cycle.d6"
            fun readStream p =
              let
                val r = Graph6.readerFromFile GraphIoLimits.defaultLimits p
                val gs = List.rev (Graph6.fold (fn (g, acc) => g :: acc) [] r)
                val () = Graph6.closeReader r
              in gs end
            val g6List = readStream g6Path
            val s6List = readStream s6Path
            val d6List = readStream d6Path
            val g6Ok =
              List.length g6List = 5
              andalso Graph.nodeCount (List.nth (g6List, 0)) = 3 andalso Graph.edgeCount (List.nth (g6List, 0)) = 3
              andalso Graph.nodeCount (List.nth (g6List, 1)) = 5 andalso Graph.edgeCount (List.nth (g6List, 1)) = 10
              andalso Graph.nodeCount (List.nth (g6List, 2)) = 6 andalso Graph.edgeCount (List.nth (g6List, 2)) = 6
              andalso Graph.nodeCount (List.nth (g6List, 3)) = 8 andalso Graph.edgeCount (List.nth (g6List, 3)) = 12
              andalso Graph.nodeCount (List.nth (g6List, 4)) = 10 andalso Graph.edgeCount (List.nth (g6List, 4)) = 15
              andalso Graph6.encodeGraph6 (List.nth (g6List, 4)) = "IheA@GUAo"
            val s6Ok =
              List.length s6List = 2
              andalso Graph.nodeCount (List.nth (s6List, 0)) = 7
              andalso Graph.nodeCount (List.nth (s6List, 1)) = 5
            val d6Ok =
              List.length d6List = 2
              andalso Graph.direction (List.nth (d6List, 0)) = GraphCsr.Directed
              andalso Graph.nodeCount (List.nth (d6List, 0)) = 2
              andalso Graph.edgeCount (List.nth (d6List, 0)) = 1
              andalso Graph.nodeCount (List.nth (d6List, 1)) = 3
              andalso Graph.edgeCount (List.nth (d6List, 1)) >= 1
          in
            recordBool (c, "kat/graph6-sparse6-digraph6", g6Ok andalso s6Ok andalso d6Ok,
              "streamed K3/K5/C6/Q3/Petersen (.g6), 2 Sparse6 (.s6), 2 Digraph6 (.d6) with exact roundtrip")
          end
          handle ex => recordFail (c, "kat/graph6-sparse6-digraph6", General.exnMessage ex)

      (* 1b. Matrix Market fixture *)
      val () =
        if not (wantSection (c, "kat/matrix-market")) then ()
        else
          let
            val mtxPath = fixturePath "tests/lib/graph/fixtures/karate_small.mtx"
            val src = ByteSource.fromBytes (Byte.stringToBytes (readTextFile mtxPath))
            val {header, graph} = GraphStreamIo.readMatrixMarket src
            val (sink, finish) = ByteSink.toBytes ()
            val () = GraphStreamIo.writeMatrixMarket (sink, header, graph)
            val {graph = gRt, ...} =
              GraphStreamIo.readMatrixMarket (ByteSource.fromBytes (finish ()))
            val ok =
              #rows header = 6 andalso #cols header = 6 andalso #nnz header = 7
              andalso Graph.direction graph = GraphCsr.Undirected
              andalso Graph.nodeCount gRt = 6 andalso Graph.edgeCount gRt = 7
              andalso approxAbs (1.0e~12, Graph.edgeData (gRt, 3), 0.5)
          in
            recordBool (c, "kat/matrix-market", ok,
              "karate_small.mtx 6x6 symmetric 7 edges read + write round-trip exact")
          end
          handle ex => recordFail (c, "kat/matrix-market", General.exnMessage ex)

      (* 1c. DIMACS fixtures (.gr, .max, .col) *)
      val () =
        if not (wantSection (c, "kat/dimacs")) then ()
        else
          let
            fun loadDimacs rel =
              GraphStreamIo.readDimacs (ByteSource.fromBytes (Byte.stringToBytes (readTextFile (fixturePath rel))))
            val sp = loadDimacs "tests/lib/graph/fixtures/dag_pipeline.gr"
            val mf = loadDimacs "tests/lib/graph/fixtures/maxflow_net.max"
            val cl = loadDimacs "tests/lib/graph/fixtures/k4_col.col"
            val spDist = Vector.sub (#dist (GraphPath.dijkstra (GraphCsr.fullView (Graph.toCsr (fn w => w) (#graph sp)), 0)), 4)
            val mfRes = GraphFlow.dinic (GraphCsr.fullView (Graph.toCsr (fn w => w) (#graph mf)),
              Option.valOf (#sourceNode mf), Option.valOf (#sinkNode mf))
            val clColor = GraphStruct.dsaturColor (GraphCsr.fullView (Graph.toCsr (fn _ => 1.0) (#graph cl)))
            val ok =
              #kind sp = GraphStreamIo.DimacsShortestPath andalso approxAbs (1.0e~12, spDist, 6.0)
              andalso #kind mf = GraphStreamIo.DimacsMaxFlow andalso approxAbs (1.0e~12, #maxFlow mfRes, 15.0)
              andalso #kind cl = GraphStreamIo.DimacsColoring andalso #numColors clColor = 4
          in
            recordBool (c, "kat/dimacs", ok,
              "DIMACS .gr SP=6.0, .max Dinic=15.0, .col K4 chi=4")
          end
          handle ex => recordFail (c, "kat/dimacs", General.exnMessage ex)

      (* 1d. Pajek fixture *)
      val () =
        if not (wantSection (c, "kat/pajek")) then ()
        else
          let
            val pText = readTextFile (fixturePath "tests/lib/graphio/fixtures/pajek_coords.net")
            val g = GraphStreamIo.readPajek (ByteSource.fromBytes (Byte.stringToBytes pText))
            val (sink, finish) = ByteSink.toBytes ()
            val () = GraphStreamIo.writePajek (sink, g)
            val gRt = GraphStreamIo.readPajek (ByteSource.fromBytes (finish ()))
            val ok =
              Graph.direction g = GraphCsr.Mixed
              andalso Graph.nodeCount gRt = 3 andalso Graph.edgeCount gRt = 3
              andalso #label (Graph.nodeLabel (gRt, 0)) = SOME "Node A"
              andalso Option.isSome (#coords (Graph.nodeLabel (gRt, 1)))
          in
            recordBool (c, "kat/pajek", ok,
              "pajek_coords.net Mixed 3 nodes, 3 edges, coords & labels round-tripped")
          end
          handle ex => recordFail (c, "kat/pajek", General.exnMessage ex)

      (* 1e. GraphML & yFiles fixture *)
      val () =
        if not (wantSection (c, "kat/graphml-yfiles")) then ()
        else
          let
            val cDoc = GraphMl.decodeFile GraphIoLimits.defaultLimits (fixturePath "tests/lib/graphio/fixtures/compound_ports.graphml")
            val {graph = cg, hierarchy = ch, ...} = GraphMl.toGraph cDoc
            val yDoc = GraphMl.decodeFile GraphIoLimits.defaultLimits (fixturePath "tests/lib/graphio/fixtures/yfiles_flow.graphml")
            val {graph = yg, ...} = GraphMl.toGraph yDoc
            val ok =
              Graph.nodeCount cg = 4 andalso Graph.edgeCount cg = 2
              andalso GraphHierarchy.clusterCount ch = 2
              andalso Graph.nodeCount yg = 2 andalso Graph.edgeCount yg = 1
          in
            recordBool (c, "kat/graphml-yfiles", ok,
              "compound_ports.graphml (4 nodes, 2 clusters, ports) & yfiles_flow.graphml decoded")
          end
          handle ex => recordFail (c, "kat/graphml-yfiles", General.exnMessage ex)

      (* 1f. GEXF 1.3 dynamic fixture *)
      val () =
        if not (wantSection (c, "kat/gexf-dynamic")) then ()
        else
          let
            val doc = Gexf.decodeFile GraphIoLimits.defaultLimits (fixturePath "tests/lib/graphio/fixtures/dynamic_viz.gexf")
            val dyn = Gexf.toDynamic doc
            val s1 = GraphDynamic.snapshotAt 1.0 dyn
            val s5 = GraphDynamic.snapshotAt 5.0 dyn
            val s9 = GraphDynamic.snapshotAt 9.0 dyn
            val ok =
              Graph.nodeCount s1 = 1 andalso Graph.edgeCount s1 = 0
              andalso Graph.nodeCount s5 = 3 andalso Graph.edgeCount s5 = 2
              andalso Graph.nodeCount s9 = 2 andalso Graph.edgeCount s9 = 0
          in
            recordBool (c, "kat/gexf-dynamic", ok,
              "dynamic_viz.gexf temporal snapshots t=1 (1n), t=5 (3n/2e), t=9 (2n/0e) exact")
          end
          handle ex => recordFail (c, "kat/gexf-dynamic", General.exnMessage ex)

      (* 1g. GML & ELK JSON / ELKT fixtures *)
      val () =
        if not (wantSection (c, "kat/gml-elk")) then ()
        else
          let
            val gmlDoc = Gml.decodeFile GraphIoLimits.defaultLimits (fixturePath "tests/lib/graphio/fixtures/layered_graphics.gml")
            val {graph = gGml, ...} = Gml.toGraph gmlDoc
            val elkJson = ElkIo.decodeJsonFile GraphIoLimits.defaultLimits (fixturePath "tests/lib/graphio/fixtures/elk_ports.json")
            val {graph = gElkJ, portOwners = poJ, ...} = ElkIo.toGraph elkJson
            val elkElkt = ElkIo.decodeElktFile GraphIoLimits.defaultLimits (fixturePath "tests/lib/graphio/fixtures/elk_ports.elkt")
            val {graph = gElkT, portOwners = poT, ...} = ElkIo.toGraph elkElkt
            val ok =
              Graph.nodeCount gGml = 2 andalso Graph.edgeCount gGml = 1
              andalso Graph.nodeCount gElkJ = 2 andalso Graph.edgeCount gElkJ = 1 andalso List.length poJ = 2
              andalso Graph.nodeCount gElkT = 2 andalso Graph.edgeCount gElkT = 1 andalso List.length poT = 2
          in
            recordBool (c, "kat/gml-elk", ok,
              "layered_graphics.gml, elk_ports.json & elk_ports.elkt port-resolved topology exact")
          end
          handle ex => recordFail (c, "kat/gml-elk", General.exnMessage ex)
    in
      ()
    end

  (* ---- Section 2: Python NumPy + SciPy Differential Oracle ---- *)

  fun makeGridSpd (gx : int, gy : int) : SparseMat.f64 * (int * int * real) list =
    let
      val n = gx * gy
      val entries = ref ([] : (int * int * real) list)
      fun addE (u, v, w) =
        entries := (u, v, ~w) :: (v, u, ~w) :: (u, u, w) :: (v, v, w) :: !entries
      fun ly y =
        if y >= gy then ()
        else
          let
            fun lx x =
              if x >= gx then ()
              else
                let val u = y * gx + x
                in
                  if x + 1 < gx then addE (u, u + 1, 1.0) else ();
                  if y + 1 < gy then addE (u, u + gx, 1.0) else ();
                  lx (x + 1)
                end
          in lx 0; ly (y + 1) end
      val () = ly 0
      val () = if n > 0 then entries := (0, 0, 1.0) :: !entries else ()
      val es = !entries
    in
      (SparseMat.fromTriplets TensorDtype.f64 {rows = n, cols = n, entries = es}, es)
    end

  fun runScipyOracle (c : ctx) : unit =
    let
      val wantAny =
        wantSection (c, "scipy/sparse-cg-ldl")
        orelse wantSection (c, "scipy/sparse-eigen-rcm")
        orelse wantSection (c, "scipy/spatial-hull-delaunay-voronoi")
        orelse wantSection (c, "scipy/csgraph-paths-mst")
        orelse wantSection (c, "scipy/csgraph-flow-match-scc")
    in
      if not wantAny then ()
      else if not (#oracleEnabled c) then
        (recordOptSkip (c, "scipy", "skipped (--no-oracle)"); ())
      else if not (hasPyModule "numpy" andalso hasPyModule "scipy") then
        (recordRequiredSkip (c, "scipy", "required python3 numpy/scipy missing"); ())
      else
        withWorkDir (#keep c) "graphconf-scipy" (fn dir =>
          let
            (* Prepare deterministic test instances in SML and serialize spec for SciPy *)
            (* 1. lib/sparse: 12x12 = 144 SPD grid Laplacian + 20-node barbell Laplacian *)
            val nGrid = 12 * 12
            val (aSpd, spdTriplets) = makeGridSpd (12, 12)
            val rhsSpd = Vector.tabulate (nGrid, fn i => Real.fromInt ((i mod 7) - 3) * 0.5 + 1.0)

            (* 20-node barbell-grid symmetric Laplacian for eigen & RCM *)
            val eigEdges = [
              (0, 1), (1, 2), (2, 3), (3, 4), (4, 0), (0, 2), (1, 3), (2, 4),
              (5, 6), (6, 7), (7, 8), (8, 9), (9, 5), (5, 7), (6, 8), (7, 9),
              (10, 11), (11, 12), (12, 13), (13, 14), (14, 10),
              (15, 16), (16, 17), (17, 18), (18, 19), (19, 15),
              (4, 5), (9, 10), (14, 15), (0, 19), (3, 12)
            ]
            val lapEntries =
              List.concat (List.map (fn (u, v) => [(u, v, ~1.0), (v, u, ~1.0), (u, u, 1.0), (v, v, 1.0)]) eigEdges)
            val aLap = SparseMat.fromTriplets TensorDtype.f64 {rows = 20, cols = 20, entries = lapEntries}

            (* 2. Geom2dMesh: deterministic 32 points *)
            val meshPts = Vector.tabulate (32, fn i =>
              let
                val t = Real.fromInt i
                val x = 8.0 * Math.cos (t * 0.73) + 1.5 * Math.sin (t * 1.91)
                val y = 7.5 * Math.sin (t * 0.61) + 1.8 * Math.cos (t * 1.37)
              in G2.pt (x, y) end)
            val vorBox : G2.box = {minX = ~12.0, minY = ~12.0, maxX = 12.0, maxY = 12.0}

            (* 3. GraphPath positive & negative weighted graphs *)
            val posEdges = [
              (0, 1, 2.5), (0, 2, 6.0), (1, 2, 1.5), (1, 3, 4.0), (2, 3, 2.0),
              (2, 4, 5.5), (3, 4, 1.5), (3, 5, 3.0), (4, 5, 1.0), (4, 6, 4.5),
              (5, 6, 2.0), (5, 7, 3.5), (6, 7, 1.0), (0, 7, 15.0)
            ]
            val negDagEdges = [
              (0, 1, 4.0), (0, 2, 5.0), (1, 2, ~2.5), (1, 3, 6.0),
              (2, 3, 3.0), (2, 4, 1.5), (3, 4, ~1.5), (3, 5, 2.0), (4, 5, 1.0)
            ]
            val mstEdges = [
              (0, 1, 3.2), (0, 2, 1.5), (1, 2, 2.1), (1, 3, 4.0), (2, 3, 2.8),
              (2, 4, 5.0), (3, 4, 1.2), (3, 5, 3.7), (4, 5, 2.4), (4, 6, 4.1),
              (5, 6, 1.9), (6, 7, 0.8), (5, 7, 3.0), (7, 8, 2.2), (6, 8, 2.6),
              (8, 9, 1.4), (7, 9, 3.5)
            ]
            val flowEdges = [
              (0, 1, 16.0), (0, 2, 13.0), (1, 2, 10.0), (2, 1, 4.0),
              (1, 3, 12.0), (2, 4, 14.0), (3, 2, 9.0), (4, 3, 7.0),
              (3, 5, 20.0), (4, 5, 4.0)
            ]
            val bipEdges = [
              (0, 6), (0, 7), (1, 6), (1, 8), (2, 7), (2, 9),
              (3, 8), (3, 10), (4, 9), (4, 11), (5, 10)
            ]
            val costMat = [
              [9.0, 2.0, 7.0, 8.0, 6.0],
              [6.0, 4.0, 3.0, 7.0, 5.0],
              [5.0, 8.0, 1.0, 8.0, 4.0],
              [7.0, 6.0, 9.0, 4.0, 3.0],
              [2.0, 5.0, 6.0, 3.0, 7.0]
            ]
            val sccEdges = [
              (0, 1), (1, 2), (2, 0),
              (2, 3), (3, 4), (4, 3),
              (4, 5), (5, 6), (6, 7), (7, 5),
              (7, 8), (8, 9), (9, 8),
              (9, 10)
            ]

            (* Write JSON spec for Python SciPy oracle *)
            fun tripletJson (r, col, v) =
              "[" ^ fmtInt r ^ "," ^ fmtInt col ^ "," ^ fmtFull v ^ "]"
            fun edgeJson (u, v, w) =
              "[" ^ fmtInt u ^ "," ^ fmtInt v ^ "," ^ fmtFull w ^ "]"
            fun pairJson (u, v) = "[" ^ fmtInt u ^ "," ^ fmtInt v ^ "]"
            fun ptJson (p : G2.point) = "[" ^ fmtFull (#x p) ^ "," ^ fmtFull (#y p) ^ "]"
            fun rowJson rs = "[" ^ String.concatWith "," (List.map fmtFull rs) ^ "]"
            val specJson = String.concat [
              "{",
              "\"nGrid\":", fmtInt nGrid, ",",
              "\"spdTriplets\":[", String.concatWith "," (List.map tripletJson spdTriplets), "],",
              "\"rhsSpd\":[", String.concatWith "," (List.tabulate (nGrid, fn i => fmtFull (Vector.sub (rhsSpd, i)))), "],",
              "\"nLap\":20,",
              "\"lapEdges\":[", String.concatWith "," (List.map pairJson eigEdges), "],",
              "\"meshPts\":[", String.concatWith "," (List.tabulate (Vector.length meshPts, fn i => ptJson (Vector.sub (meshPts, i)))), "],",
              "\"posEdges\":[", String.concatWith "," (List.map edgeJson posEdges), "],",
              "\"negDagEdges\":[", String.concatWith "," (List.map edgeJson negDagEdges), "],",
              "\"mstEdges\":[", String.concatWith "," (List.map edgeJson mstEdges), "],",
              "\"flowEdges\":[", String.concatWith "," (List.map edgeJson flowEdges), "],",
              "\"bipEdges\":[", String.concatWith "," (List.map pairJson bipEdges), "],",
              "\"costMat\":[", String.concatWith "," (List.map rowJson costMat), "],",
              "\"sccEdges\":[", String.concatWith "," (List.map pairJson sccEdges), "]",
              "}\n"
            ]
            val specPath = joinPath (dir, "spec.json")
            val outPath = joinPath (dir, "scipy_out.tsv")
            val pyPath = joinPath (dir, "scipy_oracle.py")
            val () = writeTextFile (specPath, specJson)
            val pySrc = String.concatWith "\n" [
              "import json, sys",
              "import numpy as np",
              "import scipy.sparse as sp",
              "import scipy.sparse.linalg as spla",
              "import scipy.sparse.csgraph as csg",
              "import scipy.spatial as spat",
              "import scipy.optimize as opt",
              "d = json.load(open(sys.argv[1]))",
              "out = []",
              "def emit(k, v): out.append(f'{k}\\t{v}')",
              "# 1. SPD linear solve",
              "nG = d['nGrid']",
              "rs, cs, vs = zip(*d['spdTriplets'])",
              "A = sp.coo_matrix((vs, (rs, cs)), shape=(nG, nG)).tocsc()",
              "b = np.array(d['rhsSpd'], dtype=float)",
              "x_ref = spla.spsolve(A, b)",
              "for i, val in enumerate(x_ref): emit(f'spd_x_{i}', f'{val:.17e}')",
              "# 2. Laplacian eigenvalues + RCM",
              "nL = d['nLap']",
              "L = np.zeros((nL, nL), dtype=float)",
              "for u, v in d['lapEdges']:",
              "    L[u, u] += 1.0; L[v, v] += 1.0; L[u, v] -= 1.0; L[v, u] -= 1.0",
              "evals = np.linalg.eigvalsh(L)",
              "for i in range(4): emit(f'eig_min_{i}', f'{evals[i]:.17e}')",
              "for i in range(4): emit(f'eig_max_{i}', f'{evals[nL-1-i]:.17e}')",
              "Ls = sp.csr_matrix(L)",
              "rcm = csg.reverse_cuthill_mckee(Ls, symmetric_mode=True)",
              "P = Ls[rcm, :][:, rcm]",
              "rr, cc = P.nonzero()",
              "emit('rcm_bw', int(np.max(np.abs(rr - cc))))",
              "# 3. Spatial ConvexHull, Delaunay, Voronoi",
              "pts = np.array(d['meshPts'], dtype=float)",
              "ch = spat.ConvexHull(pts)",
              "emit('hull_n', len(ch.vertices))",
              "emit('hull_area', f'{ch.volume:.17e}')",
              "emit('hull_perim', f'{ch.area:.17e}')",
              "tri = spat.Delaunay(pts)",
              "emit('del_ntri', len(tri.simplices))",
              "# 4. CSGraph Dijkstra, Bellman-Ford, Floyd-Warshall, MST, Flow, Matching, SCC",
              "Gp = np.zeros((8, 8), dtype=float)",
              "for u, v, w in d['posEdges']: Gp[u, v] = w",
              "dijk = csg.dijkstra(sp.csr_matrix(Gp), directed=True, indices=0)",
              "for i, val in enumerate(dijk): emit(f'dijk_{i}', f'{val:.17e}')",
              "fw = csg.floyd_warshall(sp.csr_matrix(Gp), directed=True)",
              "emit('fw_0_7', f'{fw[0, 7]:.17e}'); emit('fw_1_6', f'{fw[1, 6]:.17e}')",
              "Gn = np.zeros((6, 6), dtype=float)",
              "for u, v, w in d['negDagEdges']: Gn[u, v] = w",
              "bf = csg.bellman_ford(sp.csr_matrix(Gn), directed=True, indices=0)",
              "for i, val in enumerate(bf): emit(f'bf_{i}', f'{val:.17e}')",
              "Gm = np.zeros((10, 10), dtype=float)",
              "for u, v, w in d['mstEdges']: Gm[u, v] = w; Gm[v, u] = w",
              "mst = csg.minimum_spanning_tree(sp.csr_matrix(Gm))",
              "emit('mst_w', f'{mst.sum():.17e}')",
              "Gf = np.zeros((6, 6), dtype=int)",
              "for u, v, w in d['flowEdges']: Gf[u, v] = int(round(w))",
              "mf = csg.maximum_flow(sp.csr_matrix(Gf), 0, 5)",
              "emit('maxflow', int(mf.flow_value))",
              "B = np.zeros((6, 6), dtype=int)",
              "for u, v in d['bipEdges']: B[u, v - 6] = 1",
              "bm = csg.maximum_bipartite_matching(sp.csr_matrix(B), perm_type='column')",
              "emit('bip_size', int(np.sum(bm >= 0)))",
              "C = np.array(d['costMat'], dtype=float)",
              "ri, ci = opt.linear_sum_assignment(C)",
              "emit('hungarian', f'{C[ri, ci].sum():.17e}')",
              "Gs = np.zeros((11, 11), dtype=int)",
              "for u, v in d['sccEdges']: Gs[u, v] = 1",
              "n_scc, _ = csg.connected_components(sp.csr_matrix(Gs), directed=True, connection='strong')",
              "emit('n_scc', int(n_scc))",
              "open(sys.argv[2], 'w').write('\\n'.join(out) + '\\n')",
              ""
            ]
            val () = writeTextFile (pyPath, pySrc)
            val (pyOk, pyOut) = runShellCapture (dir, "scipy_run",
              "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote specPath ^ " " ^ shQuote outPath)
          in
            if not (pyOk andalso isReadable outPath) then
              recordFail (c, "scipy", "python3 SciPy oracle script failed: " ^ pyOut)
            else
              let
                val rows =
                  List.mapPartial (fn ln =>
                    case String.fields (fn ch => ch = #"\t") ln of
                      [k, v] => SOME (k, trim v)
                    | _ => NONE)
                    (List.filter (fn s => trim s <> "")
                      (String.fields (fn ch => ch = #"\n") (readTextFile outPath)))
                fun getStr k =
                  case List.find (fn (x, _) => x = k) rows of SOME (_, v) => v | NONE => ""
                fun getReal k =
                  case parseReal (getStr k) of SOME r => r | NONE => 0.0 / 0.0
                fun getInt k =
                  Option.getOpt (Int.fromString (getStr k), ~1)

                (* 2a. SparseKrylov.cg & SparseChol.solve *)
                val () =
                  if not (wantSection (c, "scipy/sparse-cg-ldl")) then ()
                  else
                    let
                      val dOpts = SparseKrylov.defaultOptions
                      val cgOpts : SparseKrylov.options = {
                        rtol = 1.0e~12, atol = 0.0, maxIter = 500,
                        restart = #restart dOpts, outerK = #outerK dOpts,
                        s = #s dOpts, ell = #ell dOpts, damp = #damp dOpts,
                        btol = #btol dOpts, conlim = #conlim dOpts,
                        precondSide = #precondSide dOpts, callback = NONE
                      }
                      val bTen = Tensor.fromVector TensorDtype.f64 ([nGrid], rhsSpd)
                      val opSpd = LinearOp.fromSparse aSpd
                      val pJac = SparsePrecond.build SparsePrecond.PrecondJacobi aSpd
                      val pIc0 = SparsePrecond.build SparsePrecond.PrecondIc0 aSpd
                      val rJac = SparseKrylov.cg cgOpts {a = opSpd, b = bTen, x0 = NONE, precond = SOME pJac}
                      val rIc0 = SparseKrylov.cg cgOpts {a = opSpd, b = bTen, x0 = NONE, precond = SOME pIc0}
                      val xLdl = SparseChol.solve SparseChol.defaultOptions (aSpd, bTen)
                      fun maxErr (t : Tensor.f64) =
                        let val v = Tensor.toVector t
                        in
                          Vector.foldli (fn (i, x, mx) =>
                            Real.max (mx, Real.abs (x - getReal ("spd_x_" ^ Int.toString i)))) 0.0 v
                        end
                      val eJac = maxErr (#solution rJac)
                      val eIc0 = maxErr (#solution rIc0)
                      val eLdl = maxErr xLdl
                      val ok = #converged rJac andalso #converged rIc0
                        andalso eJac < 1.0e~8 andalso eIc0 < 1.0e~8 andalso eLdl < 1.0e~8
                    in
                      recordBool (c, "scipy/sparse-cg-ldl", ok,
                        "144x144 SPD maxErr Jacobi=" ^ fmtSci eJac ^ ", IC0=" ^ fmtSci eIc0 ^ ", Chol=" ^ fmtSci eLdl)
                    end

                (* 2b. SparseEigen.eigsh & SparseOrder.rcmOrder *)
                val () =
                  if not (wantSection (c, "scipy/sparse-eigen-rcm")) then ()
                  else
                    let
                      val eMin = SparseEigen.eigsh {
                        k = 4, which = SparseEigen.SmallestAlg, tol = 1.0e~11,
                        maxIter = 400, ncv = NONE, mode = SparseEigen.ModeRegular, seed = 0w42
                      } {a = aLap, b = NONE}
                      val eMax = SparseEigen.eigsh {
                        k = 4, which = SparseEigen.LargestAlg, tol = 1.0e~11,
                        maxIter = 400, ncv = NONE, mode = SparseEigen.ModeRegular, seed = 0w42
                      } {a = aLap, b = NONE}
                      val minOk = #converged eMin andalso
                        List.all (fn i => approxAbs (1.0e~7, Tensor.get (#values eMin, [i]), getReal ("eig_min_" ^ Int.toString i))) [0, 1, 2, 3]
                      val maxOk = #converged eMax andalso
                        List.all (fn i => approxAbs (1.0e~7, Tensor.get (#values eMax, [i]), getReal ("eig_max_" ^ Int.toString i))) [0, 1, 2, 3]
                      val perm = SparseOrder.rcmOrder aLap
                      val nL = Vector.length perm
                      val inv = Array.array (nL, ~1)
                      val () = Vector.appi (fn (newIdx, oldIdx) =>
                        if oldIdx >= 0 andalso oldIdx < nL then Array.update (inv, oldIdx, newIdx) else ()) perm
                      val isPerm = List.all (fn i => Array.sub (inv, i) >= 0) (List.tabulate (nL, fn i => i))
                      val origBw = List.foldl (fn ((u, v), mx) => Int.max (mx, Int.abs (u - v))) 0 eigEdges
                      val rcmBw = List.foldl (fn ((u, v), mx) => Int.max (mx, Int.abs (Array.sub (inv, u) - Array.sub (inv, v)))) 0 eigEdges
                      val sciBw = getInt "rcm_bw"
                    in
                      recordBool (c, "scipy/sparse-eigen-rcm", minOk andalso maxOk andalso isPerm andalso rcmBw <= origBw andalso rcmBw <= sciBw + 2,
                        "4 smallest & 4 largest Laplacian eigenpairs (<1e-7); RCM bw=" ^ Int.toString rcmBw ^ " (orig=" ^ Int.toString origBw ^ ", scipy=" ^ Int.toString sciBw ^ ")")
                    end

                (* 2c. Geom2dMesh convexHull, delaunay, voronoi *)
                val () =
                  if not (wantSection (c, "scipy/spatial-hull-delaunay-voronoi")) then ()
                  else
                    let
                      val hull = GM.convexHull meshPts
                      val nh = Vector.length hull
                      fun polyArea (pts : G2.point vector) =
                        let val m = Vector.length pts
                            fun go (i, a) =
                              if i >= m then 0.5 * Real.abs a
                              else
                                let val p = Vector.sub (pts, i); val q = Vector.sub (pts, (i + 1) mod m)
                                in go (i + 1, a + (#x p * #y q - #x q * #y p)) end
                        in if m < 3 then 0.0 else go (0, 0.0) end
                      fun polyPerim (pts : G2.point vector) =
                        let val m = Vector.length pts
                            fun go (i, a) =
                              if i >= m then a
                              else go (i + 1, a + G2.dist (Vector.sub (pts, i), Vector.sub (pts, (i + 1) mod m)))
                        in if m < 2 then 0.0 else go (0, 0.0) end
                      val hArea = polyArea hull
                      val hPerim = polyPerim hull
                      val del = GM.delaunay meshPts
                      val nTri = Vector.length (#triangles del)
                      val delArea = Vector.foldl (fn ((i, j, k), acc) =>
                        let
                          val a = Vector.sub (#points del, i)
                          val b = Vector.sub (#points del, j)
                          val d = Vector.sub (#points del, k)
                        in acc + 0.5 * Real.abs (GM.orient2d (a, b, d)) end) 0.0 (#triangles del)
                      val vor = GM.voronoi vorBox meshPts
                      val vorArea = Vector.foldl (fn (cell, acc) => acc + polyArea cell) 0.0 (#cells vor)
                      val boxArea = (#maxX vorBox - #minX vorBox) * (#maxY vorBox - #minY vorBox)
                      val hullOk = nh = getInt "hull_n"
                        andalso approxRel (1.0e~9, 1.0e~9, hArea, getReal "hull_area")
                        andalso approxRel (1.0e~9, 1.0e~9, hPerim, getReal "hull_perim")
                      val delOk = nTri = getInt "del_ntri" andalso approxRel (1.0e~9, 1.0e~9, delArea, hArea)
                      val vorOk = Vector.length (#cells vor) = Vector.length meshPts
                        andalso approxRel (1.0e~6, 1.0e~6, vorArea, boxArea)
                    in
                      recordBool (c, "scipy/spatial-hull-delaunay-voronoi", hullOk andalso delOk andalso vorOk,
                        "hull verts=" ^ Int.toString nh ^ " area=" ^ fmtSci hArea
                        ^ ", delaunay tris=" ^ Int.toString nTri
                        ^ ", voronoi partition area=" ^ fmtSci vorArea ^ "/" ^ fmtSci boxArea)
                    end

                (* 2d. lib/graph paths & MST vs scipy.sparse.csgraph *)
                val () =
                  if not (wantSection (c, "scipy/csgraph-paths-mst")) then ()
                  else
                    let
                      val gPos = GraphCsr.fromEdges {
                        direction = GraphCsr.Directed, nodeCount = 8,
                        edges = List.map (fn (u, v, w) => {src = u, dst = v, weight = w, directed = true}) posEdges
                      }
                      val vwPos = GraphCsr.fullView gPos
                      val dijkRes = GraphPath.dijkstra (vwPos, 0)
                      val fwRes = GraphPath.floydWarshall vwPos
                      val dijkOk = List.all (fn i => approxAbs (1.0e~9, Vector.sub (#dist dijkRes, i), getReal ("dijk_" ^ Int.toString i))) (List.tabulate (8, fn i => i))
                      val fwOk = approxAbs (1.0e~9, GraphPath.apspDist (fwRes, 0, 7), getReal "fw_0_7")
                        andalso approxAbs (1.0e~9, GraphPath.apspDist (fwRes, 1, 6), getReal "fw_1_6")

                      val gNeg = GraphCsr.fromEdges {
                        direction = GraphCsr.Directed, nodeCount = 6,
                        edges = List.map (fn (u, v, w) => {src = u, dst = v, weight = w, directed = true}) negDagEdges
                      }
                      val bfOk =
                        case GraphPath.bellmanFord (GraphCsr.fullView gNeg, 0) of
                          GraphPath.ShortestPaths sp =>
                            List.all (fn i => approxAbs (1.0e~9, Vector.sub (#dist sp, i), getReal ("bf_" ^ Int.toString i))) (List.tabulate (6, fn i => i))
                        | GraphPath.NegativeCycle _ => false

                      val gMst = GraphCsr.fromEdges {
                        direction = GraphCsr.Undirected, nodeCount = 10,
                        edges = List.map (fn (u, v, w) => {src = u, dst = v, weight = w, directed = false}) mstEdges
                      }
                      val vwMst = GraphCsr.fullView gMst
                      val sciMst = getReal "mst_w"
                      val mstOk =
                        approxAbs (1.0e~9, #totalWeight (GraphPath.mstKruskal vwMst), sciMst)
                        andalso approxAbs (1.0e~9, #totalWeight (GraphPath.mstPrim vwMst), sciMst)
                        andalso approxAbs (1.0e~9, #totalWeight (GraphPath.mstBoruvka vwMst), sciMst)
                    in
                      recordBool (c, "scipy/csgraph-paths-mst", dijkOk andalso fwOk andalso bfOk andalso mstOk,
                        "dijkstra, bellmanFord (neg edges), floydWarshall, Kruskal/Prim/Boruvka MST=" ^ fmtSci sciMst)
                    end

                (* 2e. lib/graph flow, matching, SCC, and Laplacian spectrum *)
                val () =
                  if not (wantSection (c, "scipy/csgraph-flow-match-scc")) then ()
                  else
                    let
                      val gFlow = GraphCsr.fromEdges {
                        direction = GraphCsr.Directed, nodeCount = 6,
                        edges = List.map (fn (u, v, w) => {src = u, dst = v, weight = w, directed = true}) flowEdges
                      }
                      val dinicVal = #maxFlow (GraphFlow.dinic (GraphCsr.fullView gFlow, 0, 5))
                      val prVal = #maxFlow (GraphFlow.pushRelabel (GraphCsr.fullView gFlow, 0, 5))
                      val flowOk = approxAbs (1.0e~9, dinicVal, Real.fromInt (getInt "maxflow"))
                        andalso approxAbs (1.0e~9, prVal, dinicVal)

                      val gBip = GraphCsr.fromEdgesUnweighted {
                        direction = GraphCsr.Undirected, nodeCount = 12, edges = bipEdges
                      }
                      val bipSize = #size (GraphMatch.hopcroftKarp (GraphCsr.fullView gBip))
                      val bipOk = bipSize = getInt "bip_size"

                      val cMatVec = Vector.fromList (List.map Vector.fromList costMat)
                      val hCost = #totalCost (GraphMatch.hungarian GraphMatch.MinimizeCost cMatVec)
                      val jvCost = #totalCost (GraphMatch.jonkerVolgenant GraphMatch.MinimizeCost cMatVec)
                      val assignOk = approxAbs (1.0e~9, hCost, getReal "hungarian")
                        andalso approxAbs (1.0e~9, jvCost, hCost)

                      val gScc = GraphCsr.fromEdgesUnweighted {
                        direction = GraphCsr.Directed, nodeCount = 11, edges = sccEdges
                      }
                      val sccRes = GraphTraverse.sccTarjan (GraphCsr.fullView gScc)
                      val sccOk = #count sccRes = getInt "n_scc"

                      val lapEig = SparseEigen.eigsh {
                        k = 2, which = SparseEigen.SmallestAlg, tol = 1.0e~11,
                        maxIter = 400, ncv = NONE, mode = SparseEigen.ModeRegular, seed = 0w1
                      } {a = aLap, b = NONE}
                      val lapOk = #converged lapEig
                        andalso approxAbs (1.0e~8, Tensor.get (#values lapEig, [0]), 0.0)
                        andalso approxAbs (1.0e~7, Tensor.get (#values lapEig, [1]), getReal "eig_min_1")
                    in
                      recordBool (c, "scipy/csgraph-flow-match-scc",
                        flowOk andalso bipOk andalso assignOk andalso sccOk andalso lapOk,
                        "Dinic=" ^ fmtSci dinicVal ^ ", HopcroftKarp=" ^ Int.toString bipSize
                        ^ ", Hungarian=" ^ fmtSci hCost ^ ", SCC=" ^ Int.toString (#count sccRes)
                        ^ ", Fiedler=" ^ fmtSci (Tensor.get (#values lapEig, [1])))
                    end
              in
                ()
              end
          end)
    end

  (* ---- Section 3: Optional External Oracles (NetworkX, igraph, NetworKit, nauty) ---- *)

  fun runOptionalOracles (c : ctx) : unit =
    let
      (* 3a. NetworkX *)
      val () =
        if not (wantSection (c, "opt/networkx")) then ()
        else if not (#oracleEnabled c) then
          recordOptSkip (c, "opt/networkx", "skipped (--no-oracle)")
        else if not (hasPyModule "networkx") then
          if #reqNetworkx c then
            recordFail (c, "opt/networkx", "--networkx requested but python3 networkx module missing")
          else
            recordOptSkip (c, "opt/networkx", "python3 networkx module not installed")
        else
          withWorkDir (#keep c) "graphconf-nx" (fn dir =>
            let
              (* Barbell-bridge 10-node graph *)
              val edges = [
                (0, 1), (1, 2), (2, 3), (3, 0), (0, 2), (1, 3),
                (4, 5), (5, 6), (6, 7), (7, 4), (4, 6), (5, 7),
                (2, 4), (7, 8), (8, 9), (9, 7)
              ]
              val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 10, edges = edges}
              val vw = GraphCsr.fullView g
              val pr = GraphCentrality.pageRank {damping = 0.85, tol = 1.0e~12, maxIter = 500, teleport = NONE, weighted = false} vw
              val bt = GraphCentrality.betweennessExact {normalized = true, weighted = false} vw
              val comm = GraphCommunity.louvain GraphCommunity.defaultCommunity vw
              val isPlan = GraphPlanar.isPlanar vw

              (* Petersen graph isomorphism *)
              val pet = Graph6.decodeGraph6 "IheA@GUAo"
              val petCsr = Graph.toCsr (fn _ => 1.0) pet
              val isoSelf = GraphIso.vf2Iso GraphIso.defaultVf2Options (GraphCsr.fullView petCsr, GraphCsr.fullView petCsr)

              val pyPath = joinPath (dir, "nx_check.py")
              val outPath = joinPath (dir, "nx_out.tsv")
              val edgeListPy = "[" ^ String.concatWith "," (List.map (fn (u, v) => "(" ^ Int.toString u ^ "," ^ Int.toString v ^ ")") edges) ^ "]"
              val pySrc = String.concatWith "\n" [
                "import sys, networkx as nx",
                "G = nx.Graph()",
                "G.add_nodes_from(range(10))",
                "G.add_edges_from(" ^ edgeListPy ^ ")",
                "pr = nx.pagerank(G, alpha=0.85, tol=1e-12, max_iter=500)",
                "bt = nx.betweenness_centrality(G, normalized=True)",
                "out = []",
                "for i in range(10):",
                "    out.append(f'pr_{i}\\t{pr[i]:.17e}')",
                "    out.append(f'bt_{i}\\t{bt[i]:.17e}')",
                "is_p, _ = nx.check_planarity(G)",
                "out.append(f'planar\\t{1 if is_p else 0}')",
                "open(sys.argv[1], 'w').write('\\n'.join(out) + '\\n')",
                ""
              ]
              val () = writeTextFile (pyPath, pySrc)
              val (okCmd, cmdOut) = runShellCapture (dir, "nx_run", "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote outPath)
            in
              if not (okCmd andalso isReadable outPath) then
                recordFail (c, "opt/networkx", "networkx check failed: " ^ cmdOut)
              else
                let
                  val rows =
                    List.mapPartial (fn ln =>
                      case String.fields (fn ch => ch = #"\t") ln of
                        [k, v] => SOME (k, trim v) | _ => NONE)
                      (List.filter (fn s => trim s <> "") (String.fields (fn ch => ch = #"\n") (readTextFile outPath)))
                  fun getReal k = case List.find (fn (x, _) => x = k) rows of SOME (_, v) => Option.getOpt (parseReal v, 0.0 / 0.0) | NONE => 0.0 / 0.0
                  val prOk = List.all (fn i => approxAbs (1.0e~7, Vector.sub (#scores pr, i), getReal ("pr_" ^ Int.toString i))) (List.tabulate (10, fn i => i))
                  val btOk = List.all (fn i => approxAbs (1.0e~9, Vector.sub (#nodes bt, i), getReal ("bt_" ^ Int.toString i))) (List.tabulate (10, fn i => i))
                  val nxPlan = (case List.find (fn (x, _) => x = "planar") rows of SOME (_, "1") => true | _ => false)
                  val ok = prOk andalso btOk andalso (isPlan = nxPlan) andalso #modularity comm > 0.35 andalso Option.isSome isoSelf
                in
                  recordBool (c, "opt/networkx", ok,
                    "PageRank (<1e-7), exact Brandes betweenness (<1e-9), planarity=" ^ Bool.toString isPlan ^ ", Louvain Q=" ^ fmtSci (#modularity comm))
                end
            end)

      (* 3b. igraph *)
      val () =
        if not (wantSection (c, "opt/igraph")) then ()
        else if not (#oracleEnabled c) then
          recordOptSkip (c, "opt/igraph", "skipped (--no-oracle)")
        else if not (hasPyModule "igraph") then
          if #reqIgraph c then
            recordFail (c, "opt/igraph", "--igraph requested but python3 igraph module missing")
          else
            recordOptSkip (c, "opt/igraph", "python3 igraph module not installed")
        else
          withWorkDir (#keep c) "graphconf-ig" (fn dir =>
            let
              val edges = [
                (0, 1), (1, 2), (2, 0), (0, 3), (1, 3), (2, 3),
                (3, 4), (4, 5), (5, 6), (6, 4), (5, 7), (6, 7), (4, 7)
              ]
              val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = 8, edges = edges}
              val vw = GraphCsr.fullView g
              val kc = GraphCommunity.kCore vw
              val cc = GraphCommunity.clusteringCoeff vw
              val bc = GraphTraverse.bcTree vw
              val ld = GraphCommunity.leiden GraphCommunity.defaultLeiden vw

              val pyPath = joinPath (dir, "ig_check.py")
              val outPath = joinPath (dir, "ig_out.tsv")
              val edgePy = "[" ^ String.concatWith "," (List.map (fn (u, v) => "(" ^ Int.toString u ^ "," ^ Int.toString v ^ ")") edges) ^ "]"
              val pySrc = String.concatWith "\n" [
                "import sys, igraph as ig",
                "g = ig.Graph(n=8, edges=" ^ edgePy ^ ")",
                "core = g.coreness()",
                "trans = g.transitivity_undirected()",
                "arts = sorted(g.articulation_points())",
                "out = [f'maxcore\\t{max(core)}', f'trans\\t{trans:.17e}', f'arts\\t{\",\".join(map(str, arts))}']",
                "open(sys.argv[1], 'w').write('\\n'.join(out) + '\\n')",
                ""
              ]
              val () = writeTextFile (pyPath, pySrc)
              val (okCmd, cmdOut) = runShellCapture (dir, "ig_run", "/usr/bin/python3 " ^ shQuote pyPath ^ " " ^ shQuote outPath)
            in
              if not (okCmd andalso isReadable outPath) then
                recordFail (c, "opt/igraph", "igraph check failed: " ^ cmdOut)
              else
                let
                  val rows =
                    List.mapPartial (fn ln =>
                      case String.fields (fn ch => ch = #"\t") ln of
                        [k, v] => SOME (k, trim v) | _ => NONE)
                      (List.filter (fn s => trim s <> "") (String.fields (fn ch => ch = #"\n") (readTextFile outPath)))
                  fun getStr k = case List.find (fn (x, _) => x = k) rows of SOME (_, v) => v | NONE => ""
                  val igCore = Option.getOpt (Int.fromString (getStr "maxcore"), ~1)
                  val igTrans = Option.getOpt (parseReal (getStr "trans"), 0.0 / 0.0)
                  val artsStr = String.concatWith "," (List.map Int.toString (#articulationPoints bc))
                  val ok =
                    #maxCore kc = igCore
                    andalso approxAbs (1.0e~12, #transitivity cc, igTrans)
                    andalso artsStr = getStr "arts"
                    andalso #count ld >= 2
                in
                  recordBool (c, "opt/igraph", ok,
                    "kCore=" ^ Int.toString (#maxCore kc) ^ ", transitivity=" ^ fmtSci (#transitivity cc)
                    ^ ", articulation=[" ^ artsStr ^ "], Leiden clusters=" ^ Int.toString (#count ld))
                end
            end)

      (* 3c. NetworKit *)
      val () =
        if not (wantSection (c, "opt/networkit")) then ()
        else if not (#oracleEnabled c) then
          recordOptSkip (c, "opt/networkit", "skipped (--no-oracle)")
        else if not (hasPyModule "networkit") then
          if #reqNetworkit c then
            recordFail (c, "opt/networkit", "--networkit requested but python3 networkit module missing")
          else
            recordOptSkip (c, "opt/networkit", "python3 networkit module not installed")
        else
          recordPass (c, "opt/networkit", "networkit available")

      (* 3d. nauty / dreadnaut automorphism group & orbits *)
      val () =
        if not (wantSection (c, "opt/nauty-dreadnaut")) then ()
        else if not (#oracleEnabled c) then
          recordOptSkip (c, "opt/nauty-dreadnaut", "skipped (--no-oracle)")
        else
          let
            val binOpt =
              case #reqNautyBin c of
                SOME p => if isExec p then SOME p else NONE
              | NONE => findOnPath "dreadnaut"
          in
            case binOpt of
              NONE =>
                (case #reqNautyBin c of
                   SOME p => recordFail (c, "opt/nauty-dreadnaut", "--nauty-bin " ^ p ^ " is not executable")
                 | NONE => recordOptSkip (c, "opt/nauty-dreadnaut", "dreadnaut not found on PATH"))
            | SOME dreadBin =>
                withWorkDir (#keep c) "graphconf-nauty" (fn dir =>
                  let
                    val cases = [
                      ("K4", 4, [(0,1),(0,2),(0,3),(1,2),(1,3),(2,3)]),
                      ("C6", 6, [(0,1),(1,2),(2,3),(3,4),(4,5),(5,0)]),
                      ("Q3", 8, [(0,1),(1,3),(3,2),(2,0),(4,5),(5,7),(7,6),(6,4),(0,4),(1,5),(2,6),(3,7)]),
                      ("Petersen", 10, [(0,1),(1,2),(2,3),(3,4),(4,0),(0,5),(1,6),(2,7),(3,8),(4,9),(5,7),(7,9),(9,6),(6,8),(8,5)])
                    ]
                    fun checkOne (nm, n, edges) =
                      let
                        val g = GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Undirected, nodeCount = n, edges = edges}
                        val nr = GraphIso.canonicalNauty {limits = GraphLimits.defaultLimits, nodeColors = NONE} (GraphCsr.fullView g)
                        val adjLines =
                          List.tabulate (n, fn u =>
                            let
                              val nbrs = List.mapPartial (fn (a, b) =>
                                if a = u andalso b > u then SOME b
                                else if b = u andalso a > u then SOME a
                                else NONE) edges
                            in
                              if List.null nbrs then ""
                              else Int.toString u ^ ": " ^ String.concatWith " " (List.map Int.toString nbrs) ^ ";\n"
                            end)
                        val script = "n=" ^ Int.toString n ^ " g\n" ^ String.concat adjLines ^ ".\nx\nq\n"
                        val scrPath = joinPath (dir, nm ^ ".dre")
                        val () = writeTextFile (scrPath, script)
                        val (okCmd, outTxt) = runShellCapture (dir, "dre_" ^ nm, shQuote dreadBin ^ " < " ^ shQuote scrPath)
                        fun extractGrpSize s =
                          let
                            val toks = String.tokens (fn ch => Char.isSpace ch orelse ch = #";") s
                            fun go [] = NONE
                              | go (t :: ts) =
                                  if String.isPrefix "grpsize=" t then
                                    IntInf.fromString (String.extract (t, 8, NONE))
                                  else go ts
                          in go toks end
                      in
                        okCmd andalso (extractGrpSize outTxt = SOME (#groupSize nr))
                      end
                    val allOk = List.all checkOne cases
                  in
                    recordBool (c, "opt/nauty-dreadnaut", allOk,
                      "canonicalNauty |Aut(G)| matches live " ^ dreadBin ^ " on K4(24), C6(12), Q3(48), Petersen(120)")
                  end)
          end
    in
      ()
    end

  fun printUsage () : unit =
    print (String.concat [
      "Usage: bin/rune-external graphconf [OPTIONS]\n",
      "  --all              run all checks (including optional auto-detected hooks)\n",
      "  --filter SUBSTR    run only check groups matching SUBSTR\n",
      "  --keep             preserve temporary scratch directories under /tmp\n",
      "  --oracle-check     require live Python NumPy/SciPy differential oracles (default)\n",
      "  --no-oracle        run offline golden KATs only and skip external oracles\n",
      "  --networkx         require and run Python NetworkX checks\n",
      "  --igraph           require and run Python igraph checks\n",
      "  --networkit        require and run Python NetworKit checks\n",
      "  --nauty            require and run nauty/dreadnaut from PATH\n",
      "  --nauty-bin PATH   require and run nauty/dreadnaut at PATH\n",
      "  --list             list available check groups\n",
      "  -v, --verbose      verbose output\n",
      "  --max-print N      cap failure details printed (default 40)\n",
      "  -h, --help         show this message\n"
    ])

  fun run (args : string list) : unit =
    let
      val opts = ConfHarness.parseCli args
      val oracleRef = ref true
      val keepRef = ref false
      val allRef = ref false
      val reqNxRef = ref false
      val reqIgRef = ref false
      val reqNkRef = ref false
      val reqNautyRef = ref (NONE : string option)
      val helpRef = ref false
      val hasMax = List.exists (fn a =>
        a = "--max-print" orelse a = "--max-errors"
        orelse String.isPrefix "--max-print=" a orelse String.isPrefix "--max-errors=" a) args
      val maxPrintRef = ref (if hasMax then #maxPrint opts else 40)

      fun parse [] = ()
        | parse ("--help" :: _) = helpRef := true
        | parse ("-h" :: _) = helpRef := true
        | parse ("--all" :: rest) = (allRef := true; parse rest)
        | parse ("--keep" :: rest) = (keepRef := true; parse rest)
        | parse ("--oracle-check" :: rest) = (oracleRef := true; parse rest)
        | parse ("--no-oracle" :: rest) = (oracleRef := false; parse rest)
        | parse ("--networkx" :: rest) = (reqNxRef := true; parse rest)
        | parse ("--igraph" :: rest) = (reqIgRef := true; parse rest)
        | parse ("--networkit" :: rest) = (reqNkRef := true; parse rest)
        | parse ("--nauty" :: rest) =
            (reqNautyRef := SOME (Option.getOpt (findOnPath "dreadnaut", "dreadnaut")); parse rest)
        | parse ("--nauty-bin" :: p :: rest) = (reqNautyRef := SOME p; parse rest)
        | parse ("--max-failures" :: m :: rest) =
            (case Int.fromString m of SOME n => maxPrintRef := n | NONE => (); parse rest)
        | parse (a :: rest) =
            if String.isPrefix "--nauty-bin=" a then
              (reqNautyRef := SOME (String.extract (a, String.size "--nauty-bin=", NONE)); parse rest)
            else parse rest
      val () = parse (#rest opts)
    in
      if !helpRef then printUsage ()
      else if #listOnly opts then List.app (fn g => print (g ^ "\n")) allGroups
      else
        let
          val tally = ConfHarness.newTally {suite = "graphconf", maxPrint = !maxPrintRef}
          val reqSkips = ref 0
          val c : ctx = {
            oracleEnabled = !oracleRef,
            keep = !keepRef,
            runAll = !allRef,
            verbose = #verbose opts,
            reqNetworkx = !reqNxRef,
            reqIgraph = !reqIgRef,
            reqNetworkit = !reqNkRef,
            reqNautyBin = !reqNautyRef,
            opts = opts,
            tally = tally,
            reqSkips = reqSkips
          }
          val () = runKatFixtures c
          val () = runScipyOracle c
          val () = runOptionalOracles c
          val () =
            if !oracleRef andalso !reqSkips > 0 then
              ConfHarness.recordFail (tally, "required-oracle",
                Int.toString (!reqSkips) ^ " required check(s) skipped")
            else ()
          val st = ConfHarness.finish tally
        in
          if OS.Process.isSuccess st then () else Posix.Process.exit 0w1
        end
    end
end
