(* libraries: test/unit geom3d mesh *)
(* Unit tests for HalfEdge topological surface mesh and Euler operators. *)
structure MeshHalfEdgeTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxPt3 (eps, p1 : Geom3d.point3, p2 : Geom3d.point3) =
    approx (eps, #x p1, #x p2)
    andalso approx (eps, #y p1, #y p2)
    andalso approx (eps, #z p1, #z p2)

  fun testFromToAndNavigation () =
    let
      val box = MeshPrim.box {width = 2.0, height = 2.0, depth = 2.0}
      (* Weld box first so it's a single closed manifold surface *)
      val closedBox = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false} box
      val heBox = HalfEdge.fromMesh closedBox
      val () = HalfEdge.verifyInvariants heBox

      val torus = MeshPrim.torus {majorRadius = 2.0, minorRadius = 0.5, majorSegments = 12, minorSegments = 8}
      val closedTorus = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false} torus
      val heTorus = HalfEdge.fromMesh closedTorus
      val () = HalfEdge.verifyInvariants heTorus

      (* Open 2x2 grid plane *)
      val pln = MeshPrim.plane {width = 2.0, depth = 2.0, segX = 2, segZ = 2}
      val hePln = HalfEdge.fromMesh pln
      val () = HalfEdge.verifyInvariants hePln

      (* Lossless PolyMesh round-trip *)
      val pBox = MeshPrim.polyBox {width = 1.0, height = 2.0, depth = 3.0}
      (* Note: polyBox might have split corners if UV/normals differ; check vertex/face counts *)
      val hePoly = HalfEdge.fromPolyMesh pBox
      val () = HalfEdge.verifyInvariants hePoly
      val pBoxBack = HalfEdge.toPolyMesh hePoly
      val mBack = HalfEdge.toMesh hePoly

      (* O(1) navigation checks on closedBox *)
      val e0 = 0
      val (h0, h1) = HalfEdge.edgeHalfEdges (heBox, e0)
      val f0 = valOf (HalfEdge.face (heBox, h0))
      val fEdges = HalfEdge.faceHalfEdges (heBox, f0)
      val fVerts = HalfEdge.faceVertices (heBox, f0)
      val v0 = HalfEdge.origin (heBox, h0)
      val out0 = HalfEdge.vertexOutgoing (heBox, v0)
      val nbrs0 = HalfEdge.vertexNeighbors (heBox, v0)
      val faces0 = HalfEdge.vertexFaces (heBox, v0)

      val moved = HalfEdge.setPosition (heBox, v0, Geom3d.pt3 (10.0, 10.0, 10.0))
      val () = HalfEdge.verifyInvariants moved
    in
      check ("closed welded box invariants: V=8 E=18 F=12 chi=2 genus=0",
        HalfEdge.isClosed heBox
        andalso HalfEdge.vertexCount heBox = 8
        andalso HalfEdge.edgeCount heBox = 18
        andalso HalfEdge.faceCount heBox = 12
        andalso HalfEdge.halfEdgeCount heBox = 36
        andalso HalfEdge.eulerCharacteristic heBox = 2
        andalso HalfEdge.genus heBox = SOME 0
        andalso List.null (HalfEdge.boundaryLoops heBox));
      check ("closed welded torus invariants: chi=0 genus=1",
        HalfEdge.isClosed heTorus
        andalso HalfEdge.eulerCharacteristic heTorus = 0
        andalso HalfEdge.genus heTorus = SOME 1);
      check ("open plane boundary loops & genus=NONE",
        not (HalfEdge.isClosed hePln)
        andalso HalfEdge.eulerCharacteristic hePln = 1
        andalso HalfEdge.genus hePln = NONE
        andalso List.length (HalfEdge.boundaryLoops hePln) = 1
        andalso List.length (hd (HalfEdge.boundaryLoops hePln)) = 8);
      check ("PolyMesh round-trip preserves face count and quad arity",
        PolyMesh.faceCount pBoxBack = PolyMesh.faceCount pBox
        andalso PolyMesh.isPureQuads pBoxBack
        andalso Mesh.triangleCount mBack = 12);
      check ("half-edge twin/next/prev/face/vertex circulation",
        HalfEdge.twin (heBox, h0) = h1
        andalso HalfEdge.twin (heBox, h1) = h0
        andalso HalfEdge.origin (heBox, h0) = HalfEdge.target (heBox, h1)
        andalso HalfEdge.next (heBox, HalfEdge.prev (heBox, h0)) = h0
        andalso HalfEdge.prev (heBox, HalfEdge.next (heBox, h0)) = h0
        andalso HalfEdge.edge (heBox, h0) = e0
        andalso isSome (HalfEdge.vertexHalfEdge (heBox, v0))
        andalso HalfEdge.faceHalfEdge (heBox, f0) >= 0
        andalso List.length fEdges = 3
        andalso List.length fVerts = 3
        andalso List.length out0 = HalfEdge.vertexValence (heBox, v0)
        andalso List.length nbrs0 = List.length out0
        andalso List.length faces0 = List.length out0
        andalso approxPt3 (1.0e~12, HalfEdge.position (moved, v0), Geom3d.pt3 (10.0, 10.0, 10.0)));
      check ("boundary predicates on open plane",
        List.exists (fn e => HalfEdge.isBoundaryEdge (hePln, e))
          (List.tabulate (HalfEdge.edgeCount hePln, fn i => i))
        andalso List.exists (fn h => HalfEdge.isBoundaryHalfEdge (hePln, h))
                  (List.tabulate (HalfEdge.halfEdgeCount hePln, fn i => i))
        andalso List.exists (fn v => HalfEdge.isBoundaryVertex (hePln, v))
                  (List.tabulate (HalfEdge.vertexCount hePln, fn i => i)))
    end

  fun testFromMeshRepair () =
    let
      (* Build 3 triangles sharing edge (0, 1) -> non-manifold edge + flipped triangle *)
      val nonManifold = Mesh.fromPointsAndTriangles {
        positions = Vector.fromList [
          Geom3d.pt3 (0.0, 0.0, 0.0),
          Geom3d.pt3 (1.0, 0.0, 0.0),
          Geom3d.pt3 (0.5, 1.0, 0.0),
          Geom3d.pt3 (0.5, ~1.0, 0.0),
          Geom3d.pt3 (0.5, 0.0, 1.0)
        ],
        triangles = Vector.fromList [
          (0, 1, 2),
          (0, 1, 3), (* incompatible winding with (0, 1, 2) *)
          (0, 1, 4)  (* 3rd face on edge (0, 1) -> non-manifold *)
        ]
      }
      val rejectsStrict =
        (ignore (HalfEdge.fromMesh nonManifold); false)
        handle MeshError.MeshError {category = MeshError.NonManifold, ...} => true
             | MeshError.MeshError {category = MeshError.Topology, ...} => true
      val rep = HalfEdge.fromMeshRepair nonManifold
      val () = HalfEdge.verifyInvariants (#mesh rep)
    in
      check ("fromMesh rejects non-manifold/incompatible winding", rejectsStrict);
      check ("fromMeshRepair produces valid manifold half-edge mesh",
        HalfEdge.faceCount (#mesh rep) = 3
        andalso not (List.null (#nonManifoldEdges rep))
        andalso #flippedFaces rep >= 0)
    end

  fun testEulerOperators () =
    let
      (* Start with welded octahedron (V=6, E=12, F=8) *)
      val oct = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.platonic {solid = MeshPrim.Octahedron, radius = 1.0})
      val he0 = HalfEdge.fromMesh oct
      val () = HalfEdge.verifyInvariants he0

      (* 1. Split a face: V += 1, E += 3, F += 2 -> chi unchanged *)
      val (he1, vCenter) = HalfEdge.splitFace (he0, 0, Geom3d.pt3 (0.4, 0.4, 0.4))
      val () = HalfEdge.verifyInvariants he1

      (* 2. Split an edge: V += 1, E += 3, F += 2 -> chi unchanged *)
      val (he2, vEdge) = HalfEdge.splitEdge (he1, 0, Geom3d.pt3 (0.5, 0.0, 0.0))
      val () = HalfEdge.verifyInvariants he2

      (* 3. Flip a flippable interior edge: V, E, F unchanged *)
      val flipEdgeOpt =
        List.find (fn e => HalfEdge.canFlipEdge (he2, e))
          (List.tabulate (HalfEdge.edgeCount he2, fn i => i))
      val he3 =
        case flipEdgeOpt of
          SOME e => HalfEdge.flipEdge (he2, e)
        | NONE => raise Fail "expected a flippable edge"
      val () = HalfEdge.verifyInvariants he3

      (* 4. Collapse a collapsible edge: V -= 1, E -= 3, F -= 2 -> chi unchanged *)
      val colEdgeOpt =
        List.find (fn e => HalfEdge.canCollapseEdge (he3, e))
          (List.tabulate (HalfEdge.edgeCount he3, fn i => i))
      val (he4, keptV) =
        case colEdgeOpt of
          SOME e => HalfEdge.collapseEdge (he3, e, Geom3d.pt3 (0.45, 0.2, 0.2))
        | NONE => raise Fail "expected a collapsible edge"
      val () = HalfEdge.verifyInvariants he4

      (* 5. On a tetrahedron (K4), no edge can be flipped or collapsed without creating degeneracy *)
      val tet = MeshRepair.weldVertices {tolerance = 1.0e~9, preserveAttributes = false}
                  (MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0})
      val heTet = HalfEdge.fromMesh tet
      val tetNoFlip =
        List.all (fn e => not (HalfEdge.canFlipEdge (heTet, e)))
          (List.tabulate (HalfEdge.edgeCount heTet, fn i => i))
      val tetNoCollapse =
        List.all (fn e => not (HalfEdge.canCollapseEdge (heTet, e)))
          (List.tabulate (HalfEdge.edgeCount heTet, fn i => i))
    in
      check ("splitFace updates V+1, E+3, F+2 and preserves chi=2",
        vCenter = 6
        andalso HalfEdge.vertexCount he1 = 7
        andalso HalfEdge.edgeCount he1 = 15
        andalso HalfEdge.faceCount he1 = 10
        andalso HalfEdge.eulerCharacteristic he1 = 2);
      check ("splitEdge updates V+1, E+3, F+2 and preserves chi=2",
        vEdge = 7
        andalso HalfEdge.vertexCount he2 = 8
        andalso HalfEdge.edgeCount he2 = 18
        andalso HalfEdge.faceCount he2 = 12
        andalso HalfEdge.eulerCharacteristic he2 = 2);
      check ("flipEdge preserves V, E, F and chi=2",
        HalfEdge.vertexCount he3 = 8
        andalso HalfEdge.edgeCount he3 = 18
        andalso HalfEdge.faceCount he3 = 12
        andalso HalfEdge.eulerCharacteristic he3 = 2);
      check ("collapseEdge updates V-1, E-3, F-2 and preserves chi=2",
        keptV >= 0
        andalso HalfEdge.vertexCount he4 = 7
        andalso HalfEdge.edgeCount he4 = 15
        andalso HalfEdge.faceCount he4 = 10
        andalso HalfEdge.eulerCharacteristic he4 = 2);
      check ("tetrahedron link-condition blocks flip and collapse",
        tetNoFlip andalso tetNoCollapse)
    end

  fun testAuditRegressions () =
    let
      (* 1. Mixed triangle + 5-gon manifold mesh where collapsing boundary edge (0,1)
         would repeat vertex 0 in the 5-gon (0,2,1,4,3). *)
      val mixedPm = PolyMesh.fromRaw {
        name = SOME "mixed_poly",
        positions = RealVector.fromList [
          0.0, 0.0, 0.0,
          1.0, 0.0, 0.0,
          0.5, 0.5, 0.0,
          0.0, 1.0, 0.0,
          1.0, 1.0, 0.0
        ],
        normals = NONE, texcoords = NONE, colors = NONE,
        faceOffsets = Vector.fromList [0, 3, 8],
        facePositions = Vector.fromList [0, 1, 2,  0, 2, 1, 4, 3],
        faceNormals = NONE, faceTexcoords = NONE, faceColors = NONE,
        faceMaterialIds = NONE, faceSmoothingGroups = NONE
      }
      val heMixed = HalfEdge.fromPolyMesh mixedPm
      val () = HalfEdge.verifyInvariants heMixed
      val edge01Opt =
        List.find (fn e =>
          let
            val (h0, h1) = HalfEdge.edgeHalfEdges (heMixed, e)
            val u = HalfEdge.origin (heMixed, h0)
            val v = HalfEdge.origin (heMixed, h1)
          in
            (u = 0 andalso v = 1) orelse (u = 1 andalso v = 0)
          end) (List.tabulate (HalfEdge.edgeCount heMixed, fn i => i))
      val blockedSharedPolyCollapse =
        case edge01Opt of
          SOME e => not (HalfEdge.canCollapseEdge (heMixed, e))
        | NONE => false

      (* 2. fromMeshRepair on Mobius-like conflicting winding + 3-face non-manifold edge + pinch *)
      val nastyMesh = Mesh.fromPointsAndTriangles {
        positions = Vector.fromList [
          Geom3d.pt3 (0.0, 0.0, 0.0),
          Geom3d.pt3 (1.0, 0.0, 0.0),
          Geom3d.pt3 (0.5, 1.0, 0.0),
          Geom3d.pt3 (0.5, ~1.0, 0.0),
          Geom3d.pt3 (0.5, 0.0, 1.0),
          Geom3d.pt3 (2.0, 0.0, 0.0),
          Geom3d.pt3 (1.5, 1.0, 0.0)
        ],
        triangles = Vector.fromList [
          (* 3 faces sharing (0, 1), two with identical direction + same-dir conflict *)
          (0, 1, 2), (0, 1, 3), (0, 1, 4),
          (* Extra triangle creating a pinch/conflict through vertex 1 *)
          (1, 5, 6)
        ]
      }
      val rep = HalfEdge.fromMeshRepair nastyMesh
      val () = HalfEdge.verifyInvariants (#mesh rep)
    in
      check ("canCollapseEdge rejects collapse that would pinch a shared N-gon face",
        blockedSharedPolyCollapse);
      check ("fromMeshRepair produces valid manifold HalfEdge on 3-face same-dir + pinch mesh",
        HalfEdge.faceCount (#mesh rep) = 4
        andalso not (List.null (#nonManifoldEdges rep)))
    end

  val tests =
    Test.describe "mesh/half_edge"
      [Test.it "construction-and-navigation" testFromToAndNavigation,
       Test.it "fromMeshRepair-nonmanifold" testFromMeshRepair,
       Test.it "euler-operators" testEulerOperators,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MeshHalfEdgeTestsMain =
  Main (struct val name = "mesh/half_edge" val tests = MeshHalfEdgeTests.tests end)
val () = MeshHalfEdgeTestsMain.main ()
