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

  val tests =
    Test.describe "graph/hyper"
      [Test.it "undirected-hypergraph" testUndirectedHypergraph,
       Test.it "directed-hypergraph" testDirectedHypergraph]
end

structure GraphHyperTestsMain =
  Main (struct val name = "graph/hyper" val tests = GraphHyperTests.tests end)
val () = GraphHyperTestsMain.main ()
