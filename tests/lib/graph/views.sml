(* libraries: test/unit graph *)
(* Unit tests for GraphCsr zero-copy views: reverseView, undirectedView,
   filterNodes, filterEdges, and materialize. *)
structure GraphViewsTests =
struct
  val check = Expect.that

  fun testReverseAndUndirectedViews () =
    let
      val g = GraphCsr.fromEdges {
        direction = GraphCsr.Mixed,
        nodeCount = 4,
        edges = [
          {src = 0, dst = 1, weight = 1.0, directed = true},
          {src = 1, dst = 2, weight = 2.0, directed = false},
          {src = 2, dst = 3, weight = 3.0, directed = true},
          {src = 2, dst = 2, weight = 4.0, directed = true}
        ]
      }
      val rev = GraphCsr.reverseView (GraphCsr.fullView g)
      val und = GraphCsr.undirectedView (GraphCsr.fullView g)
      val matRev = GraphCsr.materialize rev
      val matUnd = GraphCsr.materialize und
      val outRev2 = GraphCsr.viewFoldOut (fn (v, _, acc) => v :: acc) [] (rev, 2)
      val outUnd2 = GraphCsr.viewFoldOut (fn (v, _, acc) => v :: acc) [] (und, 2)
    in
      check ("reverseView endpoints flipped only on directed",
        GraphCsr.viewEdgeEndpoints (rev, 0) = (1, 0)
        andalso GraphCsr.viewEdgeEndpoints (rev, 1) = (1, 2)
        andalso GraphCsr.viewEdgeDirected (rev, 0)
        andalso not (GraphCsr.viewEdgeDirected (rev, 1)));
      check ("reverseView degrees match materialized",
        GraphCsr.viewOutDegree (rev, 1) = GraphCsr.outDegree (matRev, 1)
        andalso GraphCsr.viewInDegree (rev, 0) = GraphCsr.inDegree (matRev, 0)
        andalso length outRev2 = 2);
      check ("undirectedView degrees match materialized (no double self-loop)",
        GraphCsr.viewOutDegree (und, 2) = GraphCsr.outDegree (matUnd, 2)
        andalso length outUnd2 = 3
        andalso GraphCsr.direction matUnd = GraphCsr.Undirected)
    end

  fun testFilteredViews () =
    let
      val g = GraphCsr.fromEdges {
        direction = GraphCsr.Directed,
        nodeCount = 5,
        edges = [
          {src = 0, dst = 1, weight = 1.0, directed = true},
          {src = 1, dst = 2, weight = 5.0, directed = true},
          {src = 2, dst = 3, weight = 2.0, directed = true},
          {src = 3, dst = 4, weight = 8.0, directed = true},
          {src = 0, dst = 3, weight = 9.0, directed = true}
        ]
      }
      val v1 =
        GraphCsr.filterEdges (fn e => GraphCsr.edgeWeight (g, e) >= 2.0)
          (GraphCsr.filterNodes (fn u => u >= 1 andalso u <= 3) (GraphCsr.fullView g))
      val m1 = GraphCsr.materialize v1
    in
      check ("viewHasNode/Edge respect predicates",
        not (GraphCsr.viewHasNode (v1, 0))
        andalso GraphCsr.viewHasNode (v1, 2)
        andalso not (GraphCsr.viewHasEdge (v1, 0))
        andalso not (GraphCsr.viewHasEdge (v1, 4))
        andalso GraphCsr.viewHasEdge (v1, 1)
        andalso GraphCsr.viewHasEdge (v1, 2));
      check ("filtered node outDegree is 0", GraphCsr.viewOutDegree (v1, 0) = 0);
      check ("materialized filtered view compacts",
        GraphCsr.nodeCount m1 = 3 andalso GraphCsr.edgeCount m1 = 2)
    end

  val tests =
    Test.describe "graph/views"
      [Test.it "reverse-and-undirected-views" testReverseAndUndirectedViews,
       Test.it "filtered-views" testFilteredViews]
end

structure GraphViewsTestsMain =
  Main (struct val name = "graph/views" val tests = GraphViewsTests.tests end)
val () = GraphViewsTestsMain.main ()
