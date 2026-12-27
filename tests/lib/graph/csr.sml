(* libraries: test/unit graph *)
(* Unit and scale tests for GraphCsr: CSR/CSC indexing, weights, dense node/edge
   maps, validation, and 50,000-node / 100,000-edge construction. *)
structure GraphCsrTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun testDirectedUndirectedMixed () =
    let
      val gd = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 3,
        edges = [
          {src = 0, dst = 1, weight = 1.5, directed = true},
          {src = 0, dst = 1, weight = 2.5, directed = true},
          {src = 1, dst = 2, weight = ~3.0, directed = true},
          {src = 2, dst = 2, weight = 0.5, directed = true}
        ]
      }
      val gu = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 3,
        edges = [(0, 1), (1, 2)]
      }
      val gm = GraphCsr.fromEdges {
        direction = GraphCsr.Mixed,
        nodeCount = 3,
        edges = [
          {src = 0, dst = 1, weight = 2.0, directed = true},
          {src = 1, dst = 2, weight = 4.0, directed = false}
        ]
      }
      val {offsets = (lo, hi), dst, edges} = GraphCsr.outNeighbors (gd, 0)
      val sumIn1 = GraphCsr.foldIn (fn (src, _, acc) => acc + src) 0 (gd, 1)
    in
      check ("multi and self-loop detected", GraphCsr.isMulti gd andalso GraphCsr.hasSelfLoops gd);
      check ("unweighted defaults to 1.0",
        not (GraphCsr.hasWeights gu)
        andalso approx (1.0e~12, GraphCsr.edgeWeight (gu, 0), 1.0)
        andalso Vector.length (GraphCsr.weights gu) = 2);
      check ("outNeighbors slice length", hi - lo = 2 andalso Vector.sub (dst, lo) = 1 andalso Vector.sub (edges, lo) = 0);
      check ("inDegree and foldIn", GraphCsr.inDegree (gd, 1) = 2 andalso sumIn1 = 0);
      check ("undirected symmetric degrees",
        GraphCsr.outDegree (gu, 1) = 2 andalso GraphCsr.inDegree (gu, 1) = 2);
      check ("mixed edgeDirected", GraphCsr.edgeDirected (gm, 0) andalso not (GraphCsr.edgeDirected (gm, 1)));
      check ("mixed CSC degrees", GraphCsr.inDegree (gm, 1) = 2 andalso GraphCsr.outDegree (gm, 2) = 1)
    end

  fun testMapsAndValidation () =
    let
      val g = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = 3,
        edges = [(0, 1), (1, 2)]
      }
      val nm = GraphCsr.nodeMapTabulate (g, fn u => u * 10)
      val em = GraphCsr.edgeMap (g, "ok")
      val nan = 0.0 / 0.0
    in
      GraphCsr.nodeMapUpdate (nm, 2, 99);
      GraphCsr.edgeMapUpdate (em, 1, "changed");
      check ("nodeMap read/update",
        GraphCsr.nodeMapSub (nm, 0) = 0 andalso GraphCsr.nodeMapSub (nm, 2) = 99
        andalso GraphCsr.nodeMapLength nm = 3);
      check ("edgeMap read/update",
        GraphCsr.edgeMapSub (em, 0) = "ok" andalso GraphCsr.edgeMapSub (em, 1) = "changed"
        andalso GraphCsr.edgeMapLength em = 2);
      check ("nodeMap bounds error", raisesCode GraphError.InvalidNode (fn () => GraphCsr.nodeMapSub (nm, 3)));
      check ("edgeMap bounds error", raisesCode GraphError.InvalidEdge (fn () => GraphCsr.edgeMapSub (em, ~1)));
      check ("NaN weight rejected",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphCsr.fromEdges {
            direction = GraphCsr.Directed,
            nodeCount = 2,
            edges = [{src = 0, dst = 1, weight = nan, directed = true}]
          }));
      check ("bad endpoint rejected",
        raisesCode GraphError.InvalidNode (fn () =>
          GraphCsr.fromEdgesUnweighted {direction = GraphCsr.Directed, nodeCount = 2, edges = [(0, 5)]}))
    end

  fun testLargeCsr () =
    let
      val n = 50000
      val edges = List.tabulate (n - 1, fn i => (i, i + 1)) @ List.tabulate (n - 2, fn i => (i, i + 2))
      val g = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Directed,
        nodeCount = n,
        edges = edges
      }
    in
      check ("large CSR counts", GraphCsr.nodeCount g = 50000 andalso GraphCsr.edgeCount g = 99997);
      check ("large CSR O(1) degrees", GraphCsr.outDegree (g, 0) = 2 andalso GraphCsr.inDegree (g, 2) = 2)
    end

  fun testFromCsrConsistency () =
    let
      (* Valid undirected CSR with 1 regular edge (0,1) and 1 self-loop (1,1) *)
      val gOk = GraphCsr.fromCsr {
        direction = GraphCsr.Undirected,
        nodeCount = 2,
        outPtr = Vector.fromList [0, 1, 3],
        outDst = Vector.fromList [1, 0, 1],
        outEdge = Vector.fromList [0, 0, 1],
        edgeSrc = Vector.fromList [0, 1],
        edgeDst = Vector.fromList [1, 1],
        edgeWeights = NONE,
        edgeDirected = NONE
      }
    in
      check ("valid undirected+loop CSR accepted",
        GraphCsr.nodeCount gOk = 2 andalso GraphCsr.edgeCount gOk = 2
        andalso GraphCsr.hasSelfLoops gOk andalso not (GraphCsr.isMulti gOk));
      (* Mismatched outDst vs edgeDst *)
      check ("inconsistent outDst rejected",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphCsr.fromCsr {
            direction = GraphCsr.Directed,
            nodeCount = 3,
            outPtr = Vector.fromList [0, 1, 1, 1],
            outDst = Vector.fromList [2],
            outEdge = Vector.fromList [0],
            edgeSrc = Vector.fromList [0],
            edgeDst = Vector.fromList [1],
            edgeWeights = NONE,
            edgeDirected = NONE
          }));
      (* Missing reverse half of undirected non-loop edge *)
      check ("missing undirected reverse entry rejected",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphCsr.fromCsr {
            direction = GraphCsr.Undirected,
            nodeCount = 2,
            outPtr = Vector.fromList [0, 1, 1],
            outDst = Vector.fromList [1],
            outEdge = Vector.fromList [0],
            edgeSrc = Vector.fromList [0],
            edgeDst = Vector.fromList [1],
            edgeWeights = NONE,
            edgeDirected = NONE
          }));
      (* Duplicate adjacency entry for same directed edge *)
      check ("duplicate CSR edge entry rejected",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphCsr.fromCsr {
            direction = GraphCsr.Directed,
            nodeCount = 2,
            outPtr = Vector.fromList [0, 2, 2],
            outDst = Vector.fromList [1, 1],
            outEdge = Vector.fromList [0, 0],
            edgeSrc = Vector.fromList [0],
            edgeDst = Vector.fromList [1],
            edgeWeights = NONE,
            edgeDirected = NONE
          }))
    end

  val tests =
    Test.describe "graph/csr"
      [Test.it "directed-undirected-mixed" testDirectedUndirectedMixed,
       Test.it "maps-and-validation" testMapsAndValidation,
       Test.it "fromCsr-consistency" testFromCsrConsistency,
       Test.it "large-csr-50k" testLargeCsr]
end

structure GraphCsrTestsMain =
  Main (struct val name = "graph/csr" val tests = GraphCsrTests.tests end)
val () = GraphCsrTestsMain.main ()
