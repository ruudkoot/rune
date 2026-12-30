(* libraries: test/unit graph *)
(* Unit tests for GraphHyper: undirected and directed hyperedges, deduplication,
   clique expansion, star expansion, and Levi bipartite expansion. *)
structure GraphHyperTests =
struct
  val check = Expect.that

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun testUndirectedHypergraph () =
    let
      val h = GraphHyper.fromHyperedges GraphHyper.Undirected {
        nodes = ["v0", "v1", "v2", "v3"],
        hyperedges = [
          {sources = [0, 1, 2, 1], targets = [], data = "e0"},
          {sources = [2, 3], targets = [], data = "e1"}
        ]
      }
      val cg = GraphHyper.toCliqueGraph h
      val sg = GraphHyper.toStarGraph h
      val lg = GraphHyper.toLeviBipartite h
    in
      check ("deduplicated hyperedgeNodes", GraphHyper.hyperedgeNodes (h, 0) = [0, 1, 2]);
      check ("incidentHyperedges of node 2", GraphHyper.incidentHyperedges (h, 2) = [0, 1]);
      check ("clique expansion edges = 3 + 1 = 4",
        Graph.nodeCount cg = 4 andalso Graph.edgeCount cg = 4);
      check ("star expansion nodes = 4 + 2 = 6, edges = 3 + 2 = 5",
        Graph.nodeCount sg = 6 andalso Graph.edgeCount sg = 5);
      check ("levi bipartite edges have Incidence role",
        Graph.edgeCount lg = 5
        andalso List.all (fn (_, info) => #data info = GraphHyper.Incidence) (Graph.edges lg))
    end

  fun testDirectedHypergraph () =
    let
      val h = GraphHyper.fromHyperedges GraphHyper.Directed {
        nodes = [0, 1, 2, 3],
        hyperedges = [
          {sources = [0, 1], targets = [2, 3], data = 10}
        ]
      }
      val cg = GraphHyper.toCliqueGraph h
      val lg = GraphHyper.toLeviBipartite h
      val srcCount = List.length (List.filter (fn (_, info) => #data info = GraphHyper.SourceIncidence) (Graph.edges lg))
      val dstCount = List.length (List.filter (fn (_, info) => #data info = GraphHyper.TargetIncidence) (Graph.edges lg))
    in
      check ("directed clique expansion has 2x2 = 4 edges",
        Graph.direction cg = Graph.Directed andalso Graph.edgeCount cg = 4);
      check ("directed levi has 2 SourceIncidence and 2 TargetIncidence",
        srcCount = 2 andalso dstCount = 2);
      check ("invalid node in hyperedge raises",
        raisesCode GraphError.InvalidNode (fn () =>
          GraphHyper.addHyperedge (h, {sources = [99], targets = [], data = 0})))
    end

  fun testEmptySingletonAndOverlapEdgeCases () =
    let
      val hEmpty = GraphHyper.empty GraphHyper.Undirected
      val h = GraphHyper.fromHyperedges GraphHyper.Undirected {
        nodes = ["a", "b", "c"],
        hyperedges = [
          {sources = [], targets = [], data = "empty"},
          {sources = [1, 1], targets = [], data = "singleton"},
          {sources = [0, 1], targets = [1, 2], data = "both"}
        ]
      }
      val cg = GraphHyper.toCliqueGraph h
      val lg = GraphHyper.toLeviBipartite h

      val hd = GraphHyper.fromHyperedges GraphHyper.Directed {
        nodes = [0, 1],
        hyperedges = [{sources = [0, 1, 0], targets = [0, 1], data = 7}]
      }
      val cgd = GraphHyper.toCliqueGraph hd
      val lgd = GraphHyper.toLeviBipartite hd
    in
      check ("empty hypergraph has 0 nodes/hyperedges and empty expansions",
        GraphHyper.nodeCount hEmpty = 0 andalso GraphHyper.hyperedgeCount hEmpty = 0
        andalso Graph.nodeCount (GraphHyper.toCliqueGraph hEmpty) = 0
        andalso Graph.nodeCount (GraphHyper.toStarGraph hEmpty) = 0);
      check ("empty and singleton hyperedges deduplicated cleanly",
        null (GraphHyper.hyperedgeNodes (h, 0))
        andalso GraphHyper.hyperedgeNodes (h, 1) = [1]
        andalso GraphHyper.hyperedgeNodes (h, 2) = [0, 1, 2]);
      check ("clique graph adds 0 + 0 + 3 = 3 edges and Levi adds 0 + 1 + 3 = 4 edges",
        Graph.edgeCount cg = 3 andalso Graph.nodeCount lg = 6 andalso Graph.edgeCount lg = 4);
      check ("directed overlapping sources/targets skips self-loops in clique and keeps both in Levi",
        Graph.edgeCount cgd = 2 andalso Graph.edgeCount lgd = 4);
      check ("out-of-range queries raise InvalidNode / InvalidEdge",
        raisesCode GraphError.InvalidNode (fn () => GraphHyper.nodeLabel (h, 9))
        andalso raisesCode GraphError.InvalidNode (fn () => GraphHyper.incidentHyperedges (h, ~1))
        andalso raisesCode GraphError.InvalidEdge (fn () => GraphHyper.hyperedgeInfo (h, 9))
        andalso raisesCode GraphError.InvalidEdge (fn () => GraphHyper.hyperedgeNodes (h, ~1)))
    end

  val tests =
    Test.describe "graph/hyper"
      [Test.it "undirected-hypergraph" testUndirectedHypergraph,
       Test.it "directed-hypergraph" testDirectedHypergraph,
       Test.it "empty-singleton-and-overlap-edge-cases" testEmptySingletonAndOverlapEdgeCases]
end

structure GraphHyperTestsMain =
  Main (struct val name = "graph/hyper" val tests = GraphHyperTests.tests end)
val () = GraphHyperTestsMain.main ()
