(* libraries: test/unit graph collections *)
(* Unit tests for GraphError, GraphLimits, Graph, and GraphBuilder. *)
structure GraphCoreTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun testErrorAndLimits () =
    let
      val msg = GraphError.format {code = GraphError.NotPlanar, message = "K5 found"}
      val lim = {
        maxNodes = 2,
        maxEdges = 1,
        maxCrossings = 0,
        maxIsoStates = 10,
        exactBudget = {maxNodes = 5, maxSteps = 5, maxPivots = 5}
      }
      val badLim = {
        maxNodes = ~1,
        maxEdges = 1,
        maxCrossings = 0,
        maxIsoStates = 10,
        exactBudget = {maxNodes = 5, maxSteps = 5, maxPivots = 5}
      }
      val g0 = Graph.emptyWithLimits lim Graph.Directed
      val (g1, _) = Graph.addNode (g0, "a")
      val (g2, _) = Graph.addNode (g1, "b")
      val (g3, _) = Graph.addEdge (g2, {src = 0, dst = 1, data = 1.0})
    in
      check ("format error", msg = "NotPlanar: K5 found");
      check ("codeToString", GraphError.codeToString GraphError.BudgetExceeded = "BudgetExceeded");
      check ("negative limit rejected", raisesCode GraphError.InvalidArgument (fn () => GraphLimits.validate badLim));
      check ("maxNodes enforced on Graph", raisesCode GraphError.LimitExceeded (fn () => Graph.addNode (g2, "c")));
      check ("maxEdges enforced on Graph", raisesCode GraphError.LimitExceeded (fn () => Graph.addEdge (g3, {src = 1, dst = 0, data = 2.0})))
    end

  fun testGraphDirectionsMultiAndLoops () =
    let
      val gd = Graph.fromEdges Graph.Directed {
        nodes = ["a", "b", "c"],
        edges = [(0, 1, 2.0), (0, 1, 3.0), (1, 1, 5.0), (1, 2, 7.0)]
      }
      val gu = Graph.fromEdges Graph.Undirected {
        nodes = ["a", "b", "c"],
        edges = [(0, 1, 2.0), (0, 1, 3.0), (1, 1, 5.0), (1, 2, 7.0)]
      }
      val gm = Graph.fromMixedEdges {
        nodes = [0, 1, 2],
        edges = [
          {src = 0, dst = 1, data = 1.0, directed = true},
          {src = 1, dst = 2, data = 2.0, directed = false}
        ]
      }
    in
      check ("directed counts", Graph.nodeCount gd = 3 andalso Graph.edgeCount gd = 4);
      check ("directed degs", Graph.outDegree (gd, 1) = 2 andalso Graph.inDegree (gd, 1) = 3 andalso Graph.degree (gd, 1) = 5);
      check ("undirected degs", Graph.outDegree (gu, 0) = 2 andalso Graph.inDegree (gu, 0) = 2 andalso Graph.degree (gu, 1) = 4);
      check ("mixed edge flags", Graph.edgeDirected (gm, 0) andalso not (Graph.edgeDirected (gm, 1)));
      check ("mixed deg of 1", Graph.degree (gm, 1) = 2);
      check ("cannot add undir to Directed",
        raisesCode GraphError.InvalidArgument (fn () => Graph.addUndirectedEdge (gd, {src = 0, dst = 2, data = 1.0})));
      check ("cannot add dir to Undirected",
        raisesCode GraphError.InvalidArgument (fn () => Graph.addDirectedEdge (gu, {src = 0, dst = 2, data = 1.0})))
    end

  fun testGraphMutationsAndAlgebra () =
    let
      val g0 = Graph.fromEdges Graph.Undirected {
        nodes = ["A", "B", "C", "D"],
        edges = [(0, 1, 1), (1, 2, 2), (2, 3, 3), (0, 2, 4)]
      }
      val gRem = Graph.removeNode (g0, 1)
      val gCon = Graph.contractEdge (g0, 0, fn (a, b) => a ^ "+" ^ b)
      val k3 = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2],
        edges = [(0, 1, ()), (1, 2, ())]
      }
      val comp = Graph.complement () k3
      val lg = Graph.lineGraph (Graph.fromEdges Graph.Directed {
        nodes = ["v0", "v1", "v2"],
        edges = [(0, 1, "e0"), (1, 2, "e1")]
      })
      val p2 = Graph.fromEdges Graph.Undirected {nodes = [0, 1], edges = [(0, 1, "x")]}
      val p3 = Graph.fromEdges Graph.Undirected {nodes = [0, 1, 2], edges = [(0, 1, "y"), (1, 2, "z")]}
      val prod = Graph.cartesianProduct (p2, p3)
      val {csr, nodeToDense, denseToNode} = Graph.toCsrWithMap Real.fromInt gRem
      val gBack = Graph.fromCsr csr
    in
      check ("removeNode updates edges", Graph.nodeCount gRem = 3 andalso Graph.edgeCount gRem = 2);
      check ("contractEdge merges and drops parallel AB",
        Graph.nodeCount gCon = 3 andalso Graph.nodeLabel (gCon, 0) = "A+B"
        andalso Graph.edgeCount gCon = 3 andalso not (Graph.hasNode (gCon, 1)));
      check ("complement of P3 has 1 edge (0-2)", Graph.edgeCount comp = 1);
      check ("lineGraph of P3 directed has 2 nodes, 1 edge",
        Graph.nodeCount lg = 2 andalso Graph.edgeCount lg = 1);
      check ("cartesian product K2 x P3 has 6 nodes, 7 edges",
        Graph.nodeCount prod = 6 andalso Graph.edgeCount prod = 7);
      check ("toCsrWithMap compacts sparse node ids",
        GraphCsr.nodeCount csr = 3 andalso Vector.length denseToNode = 3 andalso nodeToDense 2 = 1);
      check ("fromCsr roundtrip", Graph.nodeCount gBack = 3 andalso Graph.edgeCount gBack = 2)
    end

  fun testGraphBuilder () =
    let
      val b = GraphBuilder.new GraphCsr.Mixed
      val ns = GraphBuilder.addNodes (b, ["n0", "n1", "n2", "n3"])
      val n0 = List.nth (ns, 0)
      val n1 = List.nth (ns, 1)
      val n2 = List.nth (ns, 2)
      val n3 = List.nth (ns, 3)
      val e0 = GraphBuilder.addDirectedEdge (b, {src = n0, dst = n1, data = 2.0})
      val e1 = GraphBuilder.addUndirectedEdge (b, {src = n1, dst = n2, data = 3.0})
      val e2 = GraphBuilder.addDirectedEdge (b, {src = n2, dst = n3, data = 4.0})
      val _ = GraphBuilder.addDirectedEdge (b, {src = n1, dst = n3, data = 5.0})
      val () = GraphBuilder.removeNode (b, n0)
      val n0Reused = GraphBuilder.addNode (b, "reused")
      val () = GraphBuilder.contractEdge (b, e1, fn (a, b) => a ^ "+" ^ b)
      val gFrozen = GraphBuilder.freeze b
      val csrFrozen = GraphBuilder.freezeCsr (b, fn w => w)
      val () = GraphBuilder.compact b
    in
      check ("free-list reused n0", n0Reused = n0);
      check ("contractEdge updated counts",
        GraphBuilder.nodeCount b = 3 andalso GraphBuilder.edgeCount b = 2);
      check ("freeze matches builder",
        Graph.nodeCount gFrozen = 3 andalso Graph.edgeCount gFrozen = 2
        andalso Graph.nodeLabel (gFrozen, n1) = "n1+n2");
      check ("freezeCsr dense",
        GraphCsr.nodeCount csrFrozen = 3 andalso GraphCsr.edgeCount csrFrozen = 2);
      check ("compact keeps counts", GraphBuilder.nodeCount b = 3 andalso GraphBuilder.edgeCount b = 2)
    end

  fun testGraphRepl () =
    let
      val () = GraphLimits.validate GraphLimits.default
      val () = GraphLimits.validate GraphLimits.strict
      val () = GraphLimits.validate GraphLimits.unlimited
      val () = GraphRepl.installPrinters ()
      val saved = GraphRepl.getPrintOptions ()
      val () = GraphRepl.setPrintOptions {
        maxNodes = 4, maxEdges = 4, showDegrees = true, showWeights = true, precision = 3
      }
      val g = Graph.fromEdges Graph.Directed {
        nodes = ["a", "b", "c"],
        edges = [(0, 1, 1.5), (1, 2, 2.5)]
      }
      val csr = Graph.toCsr (fn w => w) g
      fun showStr (s, _) = Compiler.PrettyString s
      fun showReal (r, _) = Compiler.PrettyString (Real.toString r)
      val pG0 = GraphRepl.prettyGraph 0 (showStr, showReal) g
      val pG1 = GraphRepl.prettyGraph 4 (showStr, showReal) g
      val pC0 = GraphRepl.prettyCsr 0 () csr
      val pC1 = GraphRepl.prettyCsr 4 () csr
      val () = GraphRepl.setPrintOptions saved
      val _ = (pG0, pG1, pC0, pC1)
    in
      check ("GraphRepl options restored", #maxNodes (GraphRepl.getPrintOptions ()) = #maxNodes saved)
    end

  fun testCoreAuditRegressions () =
    let
      (* 1. GraphBuilder.contractEdge exception safety when merge raises *)
      val b = GraphBuilder.new GraphCsr.Undirected
      val u0 = GraphBuilder.addNode (b, "u0")
      val u1 = GraphBuilder.addNode (b, "u1")
      val u2 = GraphBuilder.addNode (b, "u2")
      val e01 = GraphBuilder.addEdge (b, {src = u0, dst = u1, data = 1.0})
      val _ = GraphBuilder.addEdge (b, {src = u1, dst = u2, data = 2.0})
      val failedMerge =
        (GraphBuilder.contractEdge (b, e01, fn _ => raise Fail "boom"); false)
        handle Fail "boom" => true
      (* 2. GraphBuilder.addEdges atomicity on bad endpoint mid-list *)
      val badBatch =
        raisesCode GraphError.InvalidNode (fn () =>
          GraphBuilder.addEdges (b, [
            {src = u0, dst = u2, data = 3.0},
            {src = u0, dst = 999, data = 4.0}
          ]))
      (* 3. Graph.complement on directed and undirected graphs *)
      val gDir = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, 1), (1, 2, 1), (2, 3, 1)]
      }
      val cDir = Graph.complement 0 gDir
      val gUnd = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3],
        edges = [(0, 1, 1), (1, 2, 1)]
      }
      val cUnd = Graph.complement 0 gUnd
      (* 4. Graph.lineGraph on directed sink star + undirected star *)
      val sinkStar = Graph.fromEdges Graph.Directed {
        nodes = [0, 1, 2, 3, 4],
        edges = [(1, 0, 1), (2, 0, 1), (3, 0, 1), (4, 0, 1)]
      }
      val lgSink = Graph.lineGraph sinkStar
      val uStar = Graph.fromEdges Graph.Undirected {
        nodes = [0, 1, 2, 3, 4],
        edges = [(0, 1, 1), (0, 2, 1), (0, 3, 1), (0, 4, 1)]
      }
      val lgUStar = Graph.lineGraph uStar
      (* 5. Graph.cartesianProduct LimitExceeded on tight limits *)
      val tinyLim : GraphLimits.limits = {
        maxNodes = 6,
        maxEdges = 6,
        maxCrossings = 10,
        maxIsoStates = 10,
        exactBudget = {maxNodes = 10, maxSteps = 10, maxPivots = 10}
      }
      val gA0 = Graph.emptyWithLimits tinyLim Graph.Undirected
      val (gA1, a0) = Graph.addNode (gA0, 0)
      val (gA2, a1) = Graph.addNode (gA1, 1)
      val (gA3, a2) = Graph.addNode (gA2, 2)
      val (gA, _) = Graph.addEdge (gA3, {src = a0, dst = a1, data = 1})
      val _ = a2
      val prodExceeds =
        raisesCode GraphError.LimitExceeded (fn () =>
          Graph.cartesianProduct (gA, gA))
    in
      check ("contractEdge merge exception keeps builder intact",
        failedMerge andalso GraphBuilder.nodeCount b = 3 andalso GraphBuilder.edgeCount b = 2
        andalso GraphBuilder.nodeLabel (b, u0) = "u0" andalso GraphBuilder.nodeLabel (b, u1) = "u1");
      check ("addEdges bad endpoint is atomic",
        badBatch andalso GraphBuilder.edgeCount b = 2);
      check ("directed complement edge count",
        Graph.nodeCount cDir = 4 andalso Graph.edgeCount cDir = 9);
      check ("undirected complement edge count",
        Graph.nodeCount cUnd = 4 andalso Graph.edgeCount cUnd = 4);
      check ("directed sink star lineGraph has 0 edges",
        Graph.nodeCount lgSink = 4 andalso Graph.edgeCount lgSink = 0);
      check ("undirected K_{1,4} lineGraph is K_4 (6 edges)",
        Graph.nodeCount lgUStar = 4 andalso Graph.edgeCount lgUStar = 6);
      check ("cartesianProduct respects maxNodes limit", prodExceeds)
    end

  val tests =
    Test.describe "graph/core"
      [Test.it "error-and-limits" testErrorAndLimits,
       Test.it "directions-multi-loops" testGraphDirectionsMultiAndLoops,
       Test.it "mutations-and-algebra" testGraphMutationsAndAlgebra,
       Test.it "builder-freelist-freeze" testGraphBuilder,
       Test.it "graph-repl" testGraphRepl,
       Test.it "audit-regressions" testCoreAuditRegressions]
end

structure GraphCoreTestsMain =
  Main (struct val name = "graph/core" val tests = GraphCoreTests.tests end)
val () = GraphCoreTestsMain.main ()
