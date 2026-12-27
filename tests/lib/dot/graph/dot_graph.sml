(* libraries: test/unit collections graph dot dot/graph *)
(* Unit tests for DotGraph bidirectional conversion with Graph.t and GraphHierarchy.t. *)
structure DotGraphTests =
struct
  val check = Expect.that

  fun testDirectedClustersAndDefaults () =
    let
      val src =
        "digraph G {\n"
        ^ "  rankdir=LR;\n"
        ^ "  node [shape=box];\n"
        ^ "  edge [weight=2.0];\n"
        ^ "  subgraph cluster_outer {\n"
        ^ "    label=\"Outer\";\n"
        ^ "    a:p1:nw -> b:se -> c;\n"
        ^ "    subgraph cluster_inner {\n"
        ^ "      node [shape=ellipse];\n"
        ^ "      d;\n"
        ^ "    }\n"
        ^ "  }\n"
        ^ "  { a b } -> d [weight=5.0];\n"
        ^ "}\n"
      val ast = DotParse.parse src
      val res = DotGraph.toGraphWithMap ast
      val g = #graph res
      val h = #hierarchy res
      val naA = Graph.nodeLabel (g, valOf (StringMap.find (#nameToNode res, "a")))
      val naD = Graph.nodeLabel (g, valOf (StringMap.find (#nameToNode res, "d")))
      val edges = Graph.edges g
      val firstEdge = #data (#2 (hd edges))
    in
      check ("4 nodes, 4 edges", Graph.nodeCount g = 4 andalso Graph.edgeCount g = 4);
      check ("directed graph", Graph.direction g = Graph.Directed);
      check ("rankdir=LR extracted", #rankdir (#graphAttrs res) = SOME DotAttr.RankLR);
      check ("node a inherits shape=box", #shape naA = SOME DotAttr.ShapeBox);
      check ("node d inherits overridden shape=ellipse", #shape naD = SOME DotAttr.ShapeEllipse);
      check ("edge inherits port and weight",
             #tailport firstEdge = SOME "p1:nw"
             andalso #headport firstEdge = SOME "se"
             andalso (case #weight firstEdge of SOME w => Real.== (w, 2.0) | NONE => false));
      check ("hierarchy has 3 clusters (root, outer, inner)",
             GraphHierarchy.clusterCount h = 3);
      check ("d is at depth 2 in hierarchy",
             let val idD = valOf (StringMap.find (#nameToNode res, "d"))
                 val cD = GraphHierarchy.nodeCluster (h, idD)
             in GraphHierarchy.depth (h, cD) = 2 end)
    end

  fun testStrictDeduplicationAndRoundTrip () =
    let
      val src =
        "strict graph S {\n"
        ^ "  a -- b [weight=1.0];\n"
        ^ "  b -- a [label=\"merged\"];\n"
        ^ "}\n"
      val ast = DotParse.parse src
      val (g, h) = DotGraph.toGraph ast
      val edge1 = #data (#2 (hd (Graph.edges g)))
      val ast2 = DotGraph.fromAttrGraph {
        kind = DotAst.GraphKind,
        strict = true,
        id = SOME (DotAst.Ident "S"),
        graphAttrs = DotAttr.defaultGraphAttrs
      } (g, h)
      val printed = DotPrint.toString ast2
      val (g2, _) = DotGraph.toGraph (DotParse.parse printed)
    in
      check ("strict undirected deduplicates b--a into a--b",
             Graph.nodeCount g = 2 andalso Graph.edgeCount g = 1);
      check ("merged edge keeps weight and label",
             (case #weight edge1 of SOME w => Real.== (w, 1.0) | NONE => false) andalso Option.isSome (#label edge1));
      check ("fromAttrGraph -> DotPrint -> DotParse -> DotGraph roundtrips",
             Graph.nodeCount g2 = 2 andalso Graph.edgeCount g2 = 1)
    end

  fun testEmptyGraph () =
    let
      val (g, h) = DotGraph.toGraph (DotParse.parse "digraph Empty {}")
    in
      check ("empty graph has 0 nodes and 0 edges",
             Graph.nodeCount g = 0 andalso Graph.edgeCount g = 0);
      check ("empty graph hierarchy has 1 root cluster",
             GraphHierarchy.clusterCount h = 1)
    end

  val tests =
    Test.describe "dot/graph"
      [Test.it "directed-clusters-defaults-and-ports" testDirectedClustersAndDefaults,
       Test.it "strict-dedup-and-roundtrip" testStrictDeduplicationAndRoundTrip,
       Test.it "empty-graph" testEmptyGraph]
end

structure DotGraphTestsMain =
  Main (struct val name = "dot/graph" val tests = DotGraphTests.tests end)
val () = DotGraphTestsMain.main ()
