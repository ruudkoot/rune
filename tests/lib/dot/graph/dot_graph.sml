(* libraries: test/unit collections graph dot dot/graph *)
(* Unit tests for DotGraph bidirectional conversion with Graph.t and GraphHierarchy.t. *)
structure DotGraphTests =
struct
  val check = Expect.that

  fun raisesCode (expected : DotError.error_code, f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle DotError.DotError {code, ...} => code = expected
         | _ => false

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
        ^ "  a:p1 -- b:p2 [weight=1.0];\n"
        ^ "  b:p3 -- a:p4 [label=\"merged\"];\n"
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

      (* Directed strict keeps a->b and b->a distinct, merging repeated a->b *)
      val dirSrc =
        "strict digraph D {\n"
        ^ "  a -> b [weight=1.0];\n"
        ^ "  b -> a [weight=2.0];\n"
        ^ "  a -> b [label=\"merged\"];\n"
        ^ "}\n"
      val (dg, _) = DotGraph.toGraph (DotParse.parse dirSrc)
      val dEdges = Graph.edges dg
      val dEdge0 = #data (#2 (hd dEdges))
    in
      check ("strict undirected deduplicates b--a into a--b",
             Graph.nodeCount g = 2 andalso Graph.edgeCount g = 1);
      check ("merged edge keeps weight and label",
             (case #weight edge1 of SOME w => Real.== (w, 1.0) | NONE => false)
             andalso Option.isSome (#label edge1));
      check ("reversed undirected strict merge swaps ports to original endpoints",
             #tailport edge1 = SOME "p4" andalso #headport edge1 = SOME "p3");
      check ("fromAttrGraph -> DotPrint -> DotParse -> DotGraph roundtrips",
             Graph.nodeCount g2 = 2 andalso Graph.edgeCount g2 = 1);
      check ("strict directed preserves reverse edge and merges duplicate",
             Graph.edgeCount dg = 2
             andalso (case #weight dEdge0 of SOME w => Real.== (w, 1.0) | NONE => false)
             andalso Option.isSome (#label dEdge0))
    end

  fun testSubgraphScopingAndClusters () =
    let
      val src =
        "digraph G {\n"
        ^ "  label=\"Root\";\n"
        ^ "  node [shape=box];\n"
        ^ "  edge [weight=2.0, tailport=n];\n"
        ^ "  pre;\n"
        ^ "  subgraph cluster_c0 {\n"
        ^ "    label=\"C0\";\n"
        ^ "    node [shape=diamond];\n"
        ^ "    edge [weight=9.0];\n"
        ^ "    inside;\n"
        ^ "    pre;\n"
        ^ "    subgraph {\n"
        ^ "      label=\"AnonOnly\";\n"
        ^ "      node [shape=circle];\n"
        ^ "      anonNode;\n"
        ^ "    }\n"
        ^ "    afterAnon;\n"
        ^ "  }\n"
        ^ "  subgraph cluster_c0 {\n"
        ^ "    reopened;\n"
        ^ "  }\n"
        ^ "  outside;\n"
        ^ "  inside:p1 -> outside [tailport=p2];\n"
        ^ "  outside:p3 -> afterAnon;\n"
        ^ "}\n"
      val res = DotGraph.toGraphWithMap (DotParse.parse src)
      val g = #graph res
      val h = #hierarchy res
      fun nodeA nm = Graph.nodeLabel (g, valOf (StringMap.find (#nameToNode res, nm)))
      fun nodeC nm = GraphHierarchy.nodeCluster (h, valOf (StringMap.find (#nameToNode res, nm)))
      val eList = Graph.edges g
      val e1 = #data (#2 (List.nth (eList, 0)))
      val e2 = #data (#2 (List.nth (eList, 1)))
      val c0Attrs = Vector.sub (#clusterAttrs res, 1)
    in
      check ("root label preserved across subgraphs",
             case #label (#graphAttrs res) of
               SOME (DotAttr.TextLabel "Root") => true
             | _ => false);
      check ("cluster_c0 label not clobbered by anonymous subgraph",
             case #label c0Attrs of
               SOME (DotAttr.TextLabel "C0") => true
             | _ => false);
      check ("reopened cluster_c0 reuses single cluster id",
             GraphHierarchy.clusterCount h = 2);
      check ("pre moved from root into cluster_c0",
             nodeC "pre" = 1 andalso nodeC "reopened" = 1 andalso nodeC "outside" = 0);
      check ("node defaults scoped and restored after subgraphs",
             #shape (nodeA "pre") = SOME DotAttr.ShapeBox
             andalso #shape (nodeA "inside") = SOME DotAttr.ShapeDiamond
             andalso #shape (nodeA "anonNode") = SOME DotAttr.ShapeCircle
             andalso #shape (nodeA "afterAnon") = SOME DotAttr.ShapeDiamond
             andalso #shape (nodeA "outside") = SOME DotAttr.ShapeBox);
      check ("edge defaults restored and explicit tailport overrides node port",
             (case #weight e1 of SOME w => Real.== (w, 2.0) | NONE => false)
             andalso #tailport e1 = SOME "p2"
             andalso #tailport e2 = SOME "p3")
    end

  fun testSubgraphEndpointDedupAndCartesian () =
    let
      val ast1 = DotParse.parse "digraph G { { a; a -> b; } -> c; }"
      val (g1, _) = DotGraph.toGraph ast1
      val ast2 = DotParse.parse "digraph G { { a; b; } -> { c; d; }; }"
      val (g2, _) = DotGraph.toGraph ast2
    in
      check ("{ a; a -> b; } -> c deduplicates subgraph endpoint nodes to 3 edges",
             Graph.nodeCount g1 = 3 andalso Graph.edgeCount g1 = 3);
      check ("{ a; b; } -> { c; d; } expands 2x2 Cartesian product",
             Graph.nodeCount g2 = 4 andalso Graph.edgeCount g2 = 4)
    end

  fun testValidationAndLimits () =
    let
      val badDigraph : DotAst.graph = {
        strict = false,
        kind = DotAst.DigraphKind,
        id = NONE,
        stmts = [
          DotAst.EdgeStmt {
            head = DotAst.NodeEndpoint (DotAst.simpleNode "a"),
            rest = [(DotAst.UndirectedOp, DotAst.NodeEndpoint (DotAst.simpleNode "b"))],
            attrs = []
          }
        ]
      }
      val badGraph : DotAst.graph = {
        strict = false,
        kind = DotAst.GraphKind,
        id = NONE,
        stmts = [
          DotAst.EdgeStmt {
            head = DotAst.NodeEndpoint (DotAst.simpleNode "a"),
            rest = [(DotAst.DirectedOp, DotAst.NodeEndpoint (DotAst.simpleNode "b"))],
            attrs = []
          }
        ]
      }
      val emptyChain : DotAst.graph = {
        strict = false,
        kind = DotAst.DigraphKind,
        id = NONE,
        stmts = [
          DotAst.EdgeStmt {
            head = DotAst.NodeEndpoint (DotAst.simpleNode "a"),
            rest = [],
            attrs = []
          }
        ]
      }
      val tinyChainLim : DotLimits.limits = {
        maxInputBytes = 100000,
        maxNodes = 1000,
        maxEdges = 1000,
        maxSubgraphDepth = 128,
        maxChainLen = 2,
        maxHtmlDepth = 64,
        maxTableCells = 5000,
        maxAttrBytes = 65536,
        maxXdotOps = 1000
      }
      val chain3 = DotParse.parse "digraph G { a -> b -> c -> d; }"
    in
      check ("digraph rejects UndirectedOp",
             raisesCode (DotError.GraphError, fn () => DotGraph.toGraph badDigraph));
      check ("undirected graph rejects DirectedOp",
             raisesCode (DotError.GraphError, fn () => DotGraph.toGraph badGraph));
      check ("edge stmt rejects empty rest chain",
             raisesCode (DotError.GraphError, fn () => DotGraph.toGraph emptyChain));
      check ("toGraphWithLimits enforces maxChainLen",
             raisesCode (DotError.LimitExceeded, fn () =>
               DotGraph.toGraphWithLimits tinyChainLim chain3))
    end

  fun testDeepNestingStackSafety () =
    let
      fun nest (0, inner) = inner
        | nest (d, inner) =
            nest (d - 1, [DotAst.SubgraphStmt (DotAst.Subgraph {
              id = SOME (DotAst.Ident ("cluster_" ^ Int.toString d)),
              stmts = inner
            })])
      val deepAst : DotAst.graph = {
        strict = false,
        kind = DotAst.DigraphKind,
        id = SOME (DotAst.Ident "Deep"),
        stmts = nest (1200, [DotAst.NodeStmt {node = DotAst.simpleNode "leaf", attrs = []}])
      }
      val highLim : DotLimits.limits = {
        maxInputBytes = 16777216,
        maxNodes = 1000000,
        maxEdges = 2000000,
        maxSubgraphDepth = 2000,
        maxChainLen = 4096,
        maxHtmlDepth = 64,
        maxTableCells = 50000,
        maxAttrBytes = 1048576,
        maxXdotOps = 1000000
      }
      val res = DotGraph.toGraphWithLimits highLim deepAst
      val astBack = DotGraph.fromAttrGraph {
        kind = DotAst.DigraphKind,
        strict = false,
        id = SOME (DotAst.Ident "Deep"),
        graphAttrs = DotAttr.defaultGraphAttrs
      } (#graph res, #hierarchy res)
      val res2 = DotGraph.toGraphWithLimits highLim astBack
    in
      check ("default limits reject 1200-deep subgraph",
             raisesCode (DotError.LimitExceeded, fn () => DotGraph.toGraph deepAst));
      check ("1200-deep subgraph converts and roundtrips iteratively without stack overflow",
             Graph.nodeCount (#graph res) = 1
             andalso GraphHierarchy.clusterCount (#hierarchy res) = 1201
             andalso GraphHierarchy.clusterCount (#hierarchy res2) = 1201)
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
       Test.it "subgraph-scoping-and-clusters" testSubgraphScopingAndClusters,
       Test.it "subgraph-endpoint-dedup-and-cartesian" testSubgraphEndpointDedupAndCartesian,
       Test.it "validation-and-limits" testValidationAndLimits,
       Test.it "deep-nesting-stack-safety" testDeepNestingStackSafety,
       Test.it "empty-graph" testEmptyGraph]
end

structure DotGraphTestsMain =
  Main (struct val name = "dot/graph" val tests = DotGraphTests.tests end)
val () = DotGraphTestsMain.main ()
