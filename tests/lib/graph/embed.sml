(* libraries: test/unit graph *)
(* Unit tests for GraphEmbed DCEL: planar rotation systems, Euler characteristic,
   dual graphs, toroidal rejection, and 50,000-node iterative stack safety. *)
structure GraphEmbedTests =
struct
  val check = Expect.that

  fun testTetrahedronClean () =
    let
      val emb = GraphEmbed.fromRotationSystem {
        nodeCount = 4,
        edgeEndpoints = Vector.fromList [(0, 1), (0, 2), (0, 3), (1, 2), (1, 3), (2, 3)],
        dartOrder = Vector.fromList [
          [0, 2, 4],
          [1, 8, 6],
          [3, 7, 10],
          [5, 11, 9]
        ],
        outerFaceDart = SOME 0
      }
      val dual = GraphEmbed.dualGraph emb
      val f0Verts = GraphEmbed.faceVertices (emb, GraphEmbed.outerFace emb)
      val v0Darts = GraphEmbed.vertexDarts (emb, 0)
    in
      check ("K4 verifyEuler", GraphEmbed.verifyEuler emb);
      check ("K4 counts V=4 E=6 F=4",
        GraphEmbed.nodeCount emb = 4 andalso GraphEmbed.edgeCount emb = 6 andalso GraphEmbed.faceCount emb = 4);
      check ("K4 every face is a triangle",
        List.all (fn f => length (GraphEmbed.faceBoundary (emb, f)) = 3) (GraphEmbed.faces emb));
      check ("K4 vertex 0 has 3 darts", v0Darts = [0, 2, 4]);
      check ("K4 faceVertices has length 3", length f0Verts = 3);
      check ("K4 dual has 4 nodes and 6 edges",
        Graph.nodeCount dual = 4 andalso Graph.edgeCount dual = 6)
    end

  fun testDisconnectedAndToroidal () =
    let
      (* Two disjoint edges (0,1) and (2,3): V=4, E=2, F=2, c=2 => 4-2+2 = 4?
         Wait: in a single-sphere embedding each disjoint edge is a tree with 1 face?
         Actually fromRotationSystem gives 2 separate face cycles (one per edge), so F=2 and 4-2+2=4 != 1+2=3!
         Wait: on a sphere two disjoint edges share ONE outer face, which cannot be split into 2 faces without an edge,
         Wait: in DCEL, two disjoint single edges HAVE 2 faces in rotation system, NOT 1! *)
      (* Let's test K_{3,3} embedded on a torus via fromDarts: V=6, E=9, F=3 -> V-E+F = 0 != 2. *)
      (* K3,3 edges: (0,3),(0,4),(0,5),(1,3),(1,4),(1,5),(2,3),(2,4),(2,5) *)
      (* Toroidal 3-face embedding of K3,3 (each face is a 6-cycle):
         F0: 0->3->1->4->2->5->0  (darts 0, 7, 8, 15, 16, 5)
         F1: 0->4->1->5->2->3->0  (darts 2, 11, 10, 17, 12, 1)
         F2: 0->5->1->3->2->4->0  (darts 4, 9, 6, 13, 14, 3) *)
      val embTorus = GraphEmbed.fromRotationSystem {
        nodeCount = 6,
        edgeEndpoints = Vector.fromList [
          (0, 3), (0, 4), (0, 5),
          (1, 3), (1, 4), (1, 5),
          (2, 3), (2, 4), (2, 5)
        ],
        dartOrder = Vector.fromList [
          [0, 2, 4],
          [6, 8, 10],
          [12, 14, 16],
          [1, 7, 13],
          [3, 9, 15],
          [5, 11, 17]
        ],
        outerFaceDart = NONE
      }
    in
      check ("toroidal K3,3 has F=3 and fails verifyEuler",
        GraphEmbed.faceCount embTorus = 3 andalso not (GraphEmbed.verifyEuler embTorus))
    end

  fun testLargeCycleStackSafety () =
    let
      val n = 50000
      val eps = Vector.tabulate (n, fn i => (i, (i + 1) mod n))
      val dOrder = Vector.tabulate (n, fn i =>
        let
          val prevEdge = if i = 0 then n - 1 else i - 1
          val dOut = 2 * i
          val dBack = 2 * prevEdge + 1
        in
          [dOut, dBack]
        end)
      val emb = GraphEmbed.fromRotationSystem {
        nodeCount = n,
        edgeEndpoints = eps,
        dartOrder = dOrder,
        outerFaceDart = SOME 1
      }
    in
      check ("50k cycle planar Euler holds",
        GraphEmbed.verifyEuler emb andalso GraphEmbed.faceCount emb = 2);
      check ("50k faceBoundary iterative works",
        length (GraphEmbed.faceBoundary (emb, GraphEmbed.outerFace emb)) = n)
    end

  fun raisesCode (expected : GraphError.error_code) (f : unit -> 'a) : bool =
    (ignore (f ()); false)
    handle GraphError.GraphError {code, ...} => code = expected
         | _ => false

  fun testPinchedSelfLoopBridgeAndDisconnected () =
    let
      (* Two triangles sharing vertex 0 with two disconnected rotation cycles at vertex 0 *)
      val pinchedDarts = [
        {origin = 0, twin = 1, next = 2},
        {origin = 1, twin = 0, next = 5},
        {origin = 1, twin = 3, next = 4},
        {origin = 2, twin = 2, next = 1},
        {origin = 2, twin = 5, next = 0},
        {origin = 0, twin = 4, next = 3},
        {origin = 0, twin = 7, next = 8},
        {origin = 3, twin = 6, next = 11},
        {origin = 3, twin = 9, next = 10},
        {origin = 4, twin = 8, next = 7},
        {origin = 4, twin = 11, next = 6},
        {origin = 0, twin = 10, next = 9}
      ]

      (* Self-loop at vertex 0: V=1, E=1, F=2 *)
      val loopEmb = GraphEmbed.fromRotationSystem {
        nodeCount = 1,
        edgeEndpoints = Vector.fromList [(0, 0)],
        dartOrder = Vector.fromList [[0, 1]],
        outerFaceDart = SOME 0
      }
      val loopDual = GraphEmbed.dualGraph loopEmb

      (* Single bridge edge (0, 1): V=2, E=1, F=1; dual has 1 vertex and 1 self-loop *)
      val bridgeEmb = GraphEmbed.fromRotationSystem {
        nodeCount = 2,
        edgeEndpoints = Vector.fromList [(0, 1)],
        dartOrder = Vector.fromList [[0], [1]],
        outerFaceDart = SOME 0
      }
      val bridgeDual = GraphEmbed.dualGraph bridgeEmb

      (* Disconnected planar graph: two disjoint triangles (0,1,2) and (3,4,5) *)
      val discEmb = GraphEmbed.fromRotationSystem {
        nodeCount = 6,
        edgeEndpoints = Vector.fromList [(0, 1), (1, 2), (2, 0), (3, 4), (4, 5), (5, 3)],
        dartOrder = Vector.fromList [[0, 5], [2, 1], [4, 3], [6, 11], [8, 7], [10, 9]],
        outerFaceDart = NONE
      }

      (* Empty embedding *)
      val emptyEmb = GraphEmbed.fromDarts {nodeCount = 0, darts = [], outerFace = NONE}
    in
      check ("pinched multi-cycle vertex in fromDarts raises NotPlanar",
        raisesCode GraphError.NotPlanar (fn () =>
          GraphEmbed.fromDarts {nodeCount = 5, darts = pinchedDarts, outerFace = NONE}));
      check ("self-loop embedding satisfies Euler with F=2 and dual has 2 nodes, 1 edge",
        GraphEmbed.verifyEuler loopEmb
        andalso GraphEmbed.faceCount loopEmb = 2
        andalso GraphEmbed.vertexDarts (loopEmb, 0) = [0, 1]
        andalso Graph.nodeCount loopDual = 2
        andalso Graph.edgeCount loopDual = 1);
      check ("bridge dual graph has 1 node and 1 self-loop edge",
        GraphEmbed.verifyEuler bridgeEmb
        andalso GraphEmbed.faceCount bridgeEmb = 1
        andalso Graph.nodeCount bridgeDual = 1
        andalso Graph.edgeCount bridgeDual = 1);
      check ("disconnected two-triangle embedding satisfies per-component Euler",
        GraphEmbed.verifyEuler discEmb andalso GraphEmbed.faceCount discEmb = 4);
      check ("empty embedding verifies Euler and outerFace raises InvalidArgument",
        GraphEmbed.verifyEuler emptyEmb
        andalso raisesCode GraphError.InvalidArgument (fn () => GraphEmbed.outerFace emptyEmb))
    end

  val tests =
    Test.describe "graph/embed"
      [Test.it "tetrahedron-and-dual" testTetrahedronClean,
       Test.it "toroidal-k33-fails-euler" testDisconnectedAndToroidal,
       Test.it "large-cycle-50k-iterative" testLargeCycleStackSafety,
       Test.it "pinched-selfloop-bridge-disconnected" testPinchedSelfLoopBridgeAndDisconnected]
end

structure GraphEmbedTestsMain =
  Main (struct val name = "graph/embed" val tests = GraphEmbedTests.tests end)
val () = GraphEmbedTestsMain.main ()
