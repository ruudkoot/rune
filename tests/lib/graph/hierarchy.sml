(* libraries: test/unit graph *)
(* Unit tests for GraphHierarchy: tree validation, O(log C) LCA, leaves,
   inducedCut, coarsening chains, dendrograms, and deep-tree stack safety. *)
structure GraphHierarchyTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun testTreeLcaAndCut () =
    let
      (* Cluster 0 (root) -> [1, 2]; 1 -> [3, 4]. Nodes: 0->3, 1->4, 2->2, 3->1 *)
      val h = GraphHierarchy.fromParentArray {
        clusterCount = 5,
        clusterParents = Vector.fromList [NONE, SOME 0, SOME 0, SOME 1, SOME 1],
        nodeClusters = Vector.fromList [3, 4, 2, 1]
      }
      val csr = GraphCsr.fromEdgesUnweighted {
        direction = GraphCsr.Undirected,
        nodeCount = 4,
        edges = [(0, 1), (0, 2), (1, 3), (2, 3)]
      }
      val cut1 = GraphHierarchy.inducedCut (h, 1, csr)
    in
      check ("root and depths",
        GraphHierarchy.root h = 0
        andalso GraphHierarchy.depth (h, 0) = 0
        andalso GraphHierarchy.depth (h, 3) = 2);
      check ("lca and nodeLca",
        GraphHierarchy.lca (h, 3, 4) = 1
        andalso GraphHierarchy.lca (h, 3, 2) = 0
        andalso GraphHierarchy.nodeLca (h, 0, 1) = 1
        andalso GraphHierarchy.nodeLca (h, 0, 2) = 0);
      check ("leaves of cluster 1", GraphHierarchy.leaves (h, 1) = [3, 0, 1]);
      check ("inducedCut of cluster 1 has edges (0,2) and (2,3)", cut1 = [1, 3]);
      check ("cycle rejected",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphHierarchy.fromParentArray {
            clusterCount = 3,
            clusterParents = Vector.fromList [NONE, SOME 2, SOME 1],
            nodeClusters = Vector.fromList [0]
          }))
    end

  fun testCoarseningAndDendrogram () =
    let
      val chain = [
        {fineToCoarse = Vector.fromList [0, 0, 1, 1], coarseCount = 2},
        {fineToCoarse = Vector.fromList [0, 0], coarseCount = 1}
      ]
      val hc = GraphHierarchy.fromCoarseningChain chain
      val hd = GraphHierarchy.fromDendrogram {
        leafCount = 3,
        merges = [
          {left = 0, right = 1, height = 1.5},
          {left = 3, right = 2, height = 3.0}
        ]
      }
    in
      check ("coarsening chain counts",
        GraphHierarchy.clusterCount hc = 3 andalso GraphHierarchy.nodeCount hc = 4
        andalso length (GraphHierarchy.coarseningLevels hc) = 2);
      check ("coarsening nodeLca",
        GraphHierarchy.nodeLca (hc, 0, 1) = 0 andalso GraphHierarchy.nodeLca (hc, 0, 2) = 2);
      check ("dendrogram root and height",
        GraphHierarchy.root hd = 4
        andalso approx (1.0e~12, GraphHierarchy.clusterHeight (hd, 3), 1.5)
        andalso approx (1.0e~12, GraphHierarchy.clusterHeight (hd, 4), 3.0)
        andalso GraphHierarchy.nodeLca (hd, 0, 1) = 3)
    end

  fun testDeepChainIterative () =
    let
      val d = 5000
      val parents = Vector.tabulate (d, fn i => if i = 0 then NONE else SOME (i - 1))
      val nodes = Vector.fromList [d - 1]
      val h = GraphHierarchy.fromParentArray {
        clusterCount = d,
        clusterParents = parents,
        nodeClusters = nodes
      }
      val lvls = GraphHierarchy.coarseningLevels h
      val hRound = GraphHierarchy.fromCoarseningChain lvls
    in
      check ("deep chain depth and lca",
        GraphHierarchy.depth (h, d - 1) = d - 1
        andalso GraphHierarchy.lca (h, d - 1, d div 2) = d div 2
        andalso GraphHierarchy.leaves (h, 0) = [0]);
      check ("deep chain coarseningLevels iterative O(depth) and round-trips",
        length lvls = d
        andalso GraphHierarchy.nodeCount hRound = 1
        andalso GraphHierarchy.clusterCount hRound = d)
    end

  fun testValidationAndEdgeCases () =
    let
      val hZeroNodes = GraphHierarchy.fromParentArray {
        clusterCount = 3,
        clusterParents = Vector.fromList [NONE, SOME 0, SOME 1],
        nodeClusters = Vector.fromList []
      }
      val hSingleLeaf = GraphHierarchy.fromDendrogram {leafCount = 1, merges = []}
    in
      check ("fromParentArray negative clusterCount raises InvalidArgument (not Size)",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphHierarchy.fromParentArray {
            clusterCount = ~1,
            clusterParents = Vector.fromList [],
            nodeClusters = Vector.fromList []
          }));
      check ("fromParentArray zero clusters with non-empty clusterParents raises InvalidArgument",
        raisesCode GraphError.InvalidArgument (fn () =>
          GraphHierarchy.fromParentArray {
            clusterCount = 0,
            clusterParents = Vector.fromList [NONE],
            nodeClusters = Vector.fromList []
          }));
      check ("fromDendrogram single leaf succeeds and wrong merge count raises InvalidArgument",
        GraphHierarchy.clusterCount hSingleLeaf = 1
        andalso GraphHierarchy.nodeCount hSingleLeaf = 1
        andalso raisesCode GraphError.InvalidArgument (fn () =>
          GraphHierarchy.fromDendrogram {leafCount = 3, merges = [{left = 0, right = 1, height = 1.0}]}));
      check ("coarseningLevels on 0-node multi-level hierarchy returns valid empty chain",
        null (GraphHierarchy.coarseningLevels hZeroNodes))
    end

  val tests =
    Test.describe "graph/hierarchy"
      [Test.it "tree-lca-and-cut" testTreeLcaAndCut,
       Test.it "coarsening-and-dendrogram" testCoarseningAndDendrogram,
       Test.it "deep-chain-5k" testDeepChainIterative,
       Test.it "validation-and-edge-cases" testValidationAndEdgeCases]
end

structure GraphHierarchyTestsMain =
  Main (struct val name = "graph/hierarchy" val tests = GraphHierarchyTests.tests end)
val () = GraphHierarchyTestsMain.main ()
