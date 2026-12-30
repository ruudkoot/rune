(* libraries: test/unit geom2d geom3d mesh *)
(* Unit tests for MeshError, MeshLimits, Mesh, PolyMesh, and MeshPrim. *)
structure MeshCoreTests =
struct
  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun approxVec3 (eps, v1 : Geom3d.vec3, v2 : Geom3d.vec3) =
    approx (eps, #dx v1, #dx v2)
    andalso approx (eps, #dy v1, #dy v2)
    andalso approx (eps, #dz v1, #dz v2)

  fun approxPt3 (eps, p1 : Geom3d.point3, p2 : Geom3d.point3) =
    approx (eps, #x p1, #x p2)
    andalso approx (eps, #y p1, #y p2)
    andalso approx (eps, #z p1, #z p2)

  fun signedVolumeOfMesh (m : Mesh.t) : real =
    let
      val nt = Mesh.triangleCount m
      fun loop (i, acc) =
        if i >= nt then acc / 6.0
        else
          let
            val (p0, p1, p2) = Mesh.trianglePositions (m, i)
            val v0 = Geom3d.vec3 (#x p0, #y p0, #z p0)
            val v1 = Geom3d.vec3 (#x p1, #y p1, #z p1)
            val v2 = Geom3d.vec3 (#x p2, #y p2, #z p2)
          in
            loop (i + 1, acc + Geom3d.dot3 (v0, Geom3d.cross3 (v1, v2)))
          end
    in
      loop (0, 0.0)
    end

  fun surfaceAreaOfMesh (m : Mesh.t) : real =
    let
      val nt = Mesh.triangleCount m
      fun loop (i, acc) =
        if i >= nt then acc
        else loop (i + 1, acc + Geom3d.triangleArea3 (Mesh.trianglePositions (m, i)))
    in
      loop (0, 0.0)
    end

  (* ---- MeshError & MeshLimits ---- *)

  fun testErrorAndLimits () =
    let
      val cats = [
        (MeshError.Syntax, "Syntax"),
        (MeshError.Format, "Format"),
        (MeshError.Topology, "Topology"),
        (MeshError.NonManifold, "NonManifold"),
        (MeshError.Degenerate, "Degenerate"),
        (MeshError.InvalidAttribute, "InvalidAttribute"),
        (MeshError.InvalidIndex, "InvalidIndex"),
        (MeshError.Unsupported, "Unsupported"),
        (MeshError.LimitExceeded, "LimitExceeded"),
        (MeshError.Convergence, "Convergence"),
        (MeshError.CsgFailure, "CsgFailure"),
        (MeshError.Compression, "Compression"),
        (MeshError.ExternalRef, "ExternalRef"),
        (MeshError.IoError, "IoError")
      ]
      val catOk = List.all (fn (c, s) => MeshError.categoryToString c = s) cats

      val failRaised =
        (MeshError.fail (MeshError.Topology, "E_TOPO", "bad edge"); false)
        handle MeshError.MeshError e =>
          #category e = MeshError.Topology andalso #code e = "E_TOPO"
          andalso String.isSubstring "E_TOPO" (MeshError.formatError e)

      val failCaughtByError =
        (MeshError.fail (MeshError.Topology, "E_TOPO", "bad edge"); false)
        handle MeshError.Error e =>
          #category e = MeshError.Topology andalso #code e = "E_TOPO"
          andalso #message e = "bad edge"

      val errorCaughtByMeshError =
        (raise MeshError.Error {
           category = MeshError.Degenerate,
           code = "E_ALIAS_1",
           message = "raised via Error"
         }; false)
        handle MeshError.MeshError e =>
          #category e = MeshError.Degenerate andalso #code e = "E_ALIAS_1"
          andalso #message e = "raised via Error"

      val meshErrorCaughtByError =
        (raise MeshError.MeshError {
           category = MeshError.LimitExceeded,
           code = "E_ALIAS_2",
           message = "raised via MeshError"
         }; false)
        handle MeshError.Error e =>
          #category e = MeshError.LimitExceeded andalso #code e = "E_ALIAS_2"
          andalso #message e = "raised via MeshError"

      val strict = MeshLimits.strict
      val def = MeshLimits.default
      val perm = MeshLimits.permissive
      val unlim = MeshLimits.unlimited
      val presetOrder =
        #maxVertices strict < #maxVertices def
        andalso #maxVertices def < #maxVertices perm
        andalso #maxVertices perm <= #maxVertices unlim

      fun expectLimit f =
        (f (); false)
        handle MeshError.MeshError {category = MeshError.LimitExceeded, ...} => true

      val badZeroLim : MeshLimits.limits = {
        maxVertices = 0,
        maxTriangles = #maxTriangles strict,
        maxPolygons = #maxPolygons strict,
        maxPolygonArity = #maxPolygonArity strict,
        maxAttributes = #maxAttributes strict,
        maxMorphTargets = #maxMorphTargets strict,
        maxSceneNodes = #maxSceneNodes strict,
        maxSceneDepth = #maxSceneDepth strict,
        maxBuffers = #maxBuffers strict,
        maxBvhDepth = #maxBvhDepth strict,
        maxOctreeDepth = #maxOctreeDepth strict,
        maxCsgTriangles = #maxCsgTriangles strict,
        maxVoxelCells = #maxVoxelCells strict
      }

      val validateOk =
        (MeshLimits.validate strict;
         MeshLimits.validate def;
         MeshLimits.validate perm;
         MeshLimits.validate unlim;
         true)
        andalso expectLimit (fn () => MeshLimits.validate badZeroLim)

      val guardsOk =
        (MeshLimits.checkVertices (strict, #maxVertices strict);
         MeshLimits.checkTriangles (strict, #maxTriangles strict);
         MeshLimits.checkPolygons (strict, #maxPolygons strict);
         MeshLimits.checkPolygonArity (strict, 3);
         MeshLimits.checkSceneDepth (strict, #maxSceneDepth strict);
         MeshLimits.checkVoxelCells (strict, 4, 4, 4);
         true)
        andalso expectLimit (fn () => MeshLimits.checkVertices (strict, ~1))
        andalso expectLimit (fn () => MeshLimits.checkVertices (strict, #maxVertices strict + 1))
        andalso expectLimit (fn () => MeshLimits.checkTriangles (strict, #maxTriangles strict + 1))
        andalso expectLimit (fn () => MeshLimits.checkPolygons (strict, #maxPolygons strict + 1))
        andalso expectLimit (fn () => MeshLimits.checkPolygonArity (strict, 2))
        andalso expectLimit (fn () => MeshLimits.checkPolygonArity (strict, #maxPolygonArity strict + 1))
        andalso expectLimit (fn () => MeshLimits.checkSceneDepth (strict, #maxSceneDepth strict + 1))
        andalso expectLimit (fn () => MeshLimits.checkVoxelCells (strict, 100000, 100000, 100000))
    in
      check ("MeshError categories", catOk);
      check ("MeshError fail and formatError", failRaised);
      check ("MeshError.Error and MeshError.MeshError share identical exception identity",
        failCaughtByError andalso errorCaughtByMeshError andalso meshErrorCaughtByError);
      check ("MeshLimits presets ordering", presetOrder);
      check ("MeshLimits validate rejects zero/negative caps", validateOk);
      check ("MeshLimits pre-allocation guards and overflow safety", guardsOk)
    end

  (* ---- Mesh construction, channels, transforms, normals & MikkTSpace ---- *)

  fun testMeshCore () =
    let
      val () = Mesh.validate Mesh.empty
      val b = Mesh.newBuilder ()
      val v0 = Mesh.addVertex (b, Geom3d.pt3 (0.0, 0.0, 0.0))
      val v1 = Mesh.addVertexFull b {
        pos = Geom3d.pt3 (2.0, 0.0, 0.0),
        normal = SOME Geom3d.unitZ,
        uv0 = SOME (Geom2d.pt (1.0, 0.0)),
        color = SOME (1.0, 0.0, 0.0, 1.0)
      }
      val v2 = Mesh.addVertexFull b {
        pos = Geom3d.pt3 (0.0, 2.0, 0.0),
        normal = SOME Geom3d.unitZ,
        uv0 = SOME (Geom2d.pt (0.0, 1.0)),
        color = SOME (0.0, 1.0, 0.0, 1.0)
      }
      val () = Mesh.addTriangle (b, v0, v1, v2)
      val () = Mesh.addTriangleMat (b, v0, v1, v2, 3)
      val built = Mesh.finishBuilder (SOME "tri-pair") b
      val () = Mesh.validate built

      val raw = Mesh.toRaw built
      val rebuilt = Mesh.fromRaw raw

      (* Validation error paths *)
      val nanErr =
        (ignore (Mesh.fromPointsAndTriangles {
          positions = Vector.fromList [Geom3d.pt3 (0.0 / 0.0, 0.0, 0.0)],
          triangles = Vector.fromList []
        }); false)
        handle MeshError.MeshError {category = MeshError.Degenerate, ...} => true
             | MeshError.MeshError _ => true
      val idxErr =
        (ignore (Mesh.fromPointsAndTriangles {
          positions = Vector.fromList [Geom3d.origin3, Geom3d.pt3 (1.0, 0.0, 0.0)],
          triangles = Vector.fromList [(0, 1, 2)]
        }); false)
        handle MeshError.MeshError {category = MeshError.InvalidIndex, ...} => true
      val attrLenErr =
        (ignore (Mesh.withNormals (built, SOME (RealVector.fromList [0.0, 0.0, 1.0]))); false)
        handle MeshError.MeshError {category = MeshError.InvalidAttribute, ...} => true

      (* Coordinate conversion & negative-det transform *)
      val box = MeshPrim.box {width = 2.0, height = 3.0, depth = 4.0}
      val origVol = signedVolumeOfMesh box
      val reflXf = Geom3d.scale4 (~1.0, 1.0, 1.0)
      val reflBox = Mesh.transform (reflXf, box)
      val reflVol = signedVolumeOfMesh reflBox
      val zUp = Mesh.convertCoordinateSystem {from = Mesh.YUpRightHanded, to = Mesh.ZUpRightHanded} box
      val backYUp = Mesh.convertCoordinateSystem {from = Mesh.ZUpRightHanded, to = Mesh.YUpRightHanded} zUp
      val leftHand = Mesh.convertCoordinateSystem {from = Mesh.YUpRightHanded, to = Mesh.YUpLeftHanded} box
      val backRight = Mesh.convertCoordinateSystem {from = Mesh.YUpLeftHanded, to = Mesh.YUpRightHanded} leftHand

      (* Normals & MikkTSpace tangents *)
      val noTanErr =
        (ignore (Mesh.computeTangents (Mesh.withTexcoords0 (box, NONE))); false)
        handle MeshError.MeshError {category = MeshError.InvalidAttribute, ...} => true
      val mTan = Mesh.computeTangents (Mesh.computeVertexNormals Mesh.AngleWeighted box)
      val tanVec = valOf (Mesh.tangents mTan)
      val normVec = valOf (Mesh.normals mTan)
      val nv = Mesh.vertexCount mTan
      val tanOrthoOk =
        List.all (fn i =>
          let
            val nx = RealVector.sub (normVec, 3 * i)
            val ny = RealVector.sub (normVec, 3 * i + 1)
            val nz = RealVector.sub (normVec, 3 * i + 2)
            val tx = RealVector.sub (tanVec, 4 * i)
            val ty = RealVector.sub (tanVec, 4 * i + 1)
            val tz = RealVector.sub (tanVec, 4 * i + 2)
            val w = RealVector.sub (tanVec, 4 * i + 3)
            val tLen = Math.sqrt (tx * tx + ty * ty + tz * tz)
            val dotTN = tx * nx + ty * ny + tz * nz
          in
            approx (1.0e~12, tLen, 1.0)
            andalso Real.abs dotTN < 1.0e~12
            andalso (Real.== (w, 1.0) orelse Real.== (w, ~1.0))
          end) (List.tabulate (nv, fn i => i))

      (* CreaseAngle, UniformWeighted, AreaWeighted normals *)
      val nArea = Mesh.computeVertexNormals Mesh.AreaWeighted box
      val nUnif = Mesh.computeVertexNormals Mesh.UniformWeighted box
      val nCrease = Mesh.computeVertexNormals (Mesh.CreaseAngle 0.5) box

      (* Custom attrs, merge, extractSubmesh, splitByMaterial, flipWinding, flipV *)
      val withCustom =
        Mesh.withCustomFaceAttr (
          Mesh.withCustomVertexAttr (built, "vid",
            Mesh.CustomInt {components = 1, data = Vector.fromList [10, 20, 30]}),
          "weight",
          Mesh.CustomReal {components = 1, data = RealVector.fromList [0.25, 0.75]})
      val matParts = Mesh.splitByMaterial withCustom
      val sub0 = Mesh.extractSubmesh (withCustom, Vector.fromList [1])
      val merged = Mesh.merge [box, Mesh.transform (Geom3d.translate4 (5.0, 0.0, 0.0), box)]
      val flippedV = Mesh.flipV box
      val uvsOrig = valOf (Mesh.texcoords0 box)
      val uvsFlip = valOf (Mesh.texcoords0 flippedV)
      val flipVOk =
        List.all (fn i =>
          approx (1.0e~12, RealVector.sub (uvsOrig, 2 * i), RealVector.sub (uvsFlip, 2 * i))
          andalso approx (1.0e~12, 1.0 - RealVector.sub (uvsOrig, 2 * i + 1), RealVector.sub (uvsFlip, 2 * i + 1)))
          (List.tabulate (Mesh.vertexCount box, fn i => i))
    in
      check ("Mesh.empty is empty", Mesh.isEmpty Mesh.empty andalso Mesh.vertexCount Mesh.empty = 0);
      check ("Mesh builder & toRaw/fromRaw",
        Mesh.name rebuilt = SOME "tri-pair"
        andalso Mesh.vertexCount rebuilt = 3
        andalso Mesh.triangleCount rebuilt = 2
        andalso Mesh.triangleIndices (rebuilt, 1) = (0, 1, 2)
        andalso approxPt3 (1.0e~12, Mesh.vertexPos (rebuilt, 1), Geom3d.pt3 (2.0, 0.0, 0.0))
        andalso isSome (Mesh.normals rebuilt)
        andalso isSome (Mesh.texcoords0 rebuilt)
        andalso isSome (Mesh.colors rebuilt)
        andalso isSome (Mesh.materialIds rebuilt));
      check ("Mesh validation rejects NaN, invalid index, bad attr length",
        nanErr andalso idxErr andalso attrLenErr);
      check ("Mesh negative-det transform preserves positive outward volume",
        approx (1.0e~12, origVol, 24.0) andalso approx (1.0e~12, reflVol, 24.0));
      check ("Mesh coordinate system conversion round-trip",
        approx (1.0e~12, signedVolumeOfMesh backYUp, 24.0)
        andalso approx (1.0e~12, signedVolumeOfMesh backRight, 24.0));
      check ("Mesh.flipWinding negates signed volume",
        approx (1.0e~12, signedVolumeOfMesh (Mesh.flipWinding box), ~24.0));
      check ("Mesh.computeTangents requires UVs and produces orthonormal MikkTSpace frame",
        noTanErr andalso tanOrthoOk);
      check ("Mesh.computeVertexNormals modes produce valid meshes",
        Mesh.vertexCount nArea = Mesh.vertexCount box
        andalso Mesh.vertexCount nUnif = Mesh.vertexCount box
        andalso Mesh.vertexCount nCrease >= Mesh.vertexCount box);
      check ("Mesh custom attrs, splitByMaterial, extractSubmesh, merge, flipV",
        isSome (Mesh.customVertexAttr (withCustom, "vid"))
        andalso isSome (Mesh.customFaceAttr (withCustom, "weight"))
        andalso List.length matParts = 2
        andalso Mesh.triangleCount sub0 = 1
        andalso Mesh.triangleCount merged = 2 * Mesh.triangleCount box
        andalso flipVOk)
    end

  (* ---- PolyMesh ---- *)

  fun testPolyMesh () =
    let
      (* L-shaped concave non-convex 6-gon in XY plane: area = 3.0 *)
      val lShape = PolyMesh.fromRaw {
        name = SOME "L-poly",
        positions = RealVector.fromList [
          0.0, 0.0, 0.0,
          2.0, 0.0, 0.0,
          2.0, 1.0, 0.0,
          1.0, 1.0, 0.0,
          1.0, 2.0, 0.0,
          0.0, 2.0, 0.0
        ],
        normals = NONE,
        texcoords = NONE,
        colors = NONE,
        faceOffsets = Vector.fromList [0, 6],
        facePositions = Vector.fromList [0, 1, 2, 3, 4, 5],
        faceNormals = NONE,
        faceTexcoords = NONE,
        faceColors = NONE,
        faceMaterialIds = NONE,
        faceSmoothingGroups = NONE
      }
      val mEarcut = PolyMesh.toMesh PolyMesh.Earcut lShape
      val mMinArea = PolyMesh.toMesh PolyMesh.MinArea lShape
      val areaEarcut = surfaceAreaOfMesh mEarcut
      val areaMin = surfaceAreaOfMesh mMinArea

      val qBox = MeshPrim.polyBox {width = 2.0, height = 3.0, depth = 4.0}
      val mBoxFan = PolyMesh.toMesh PolyMesh.Fan qBox
      val mBoxEarcut = PolyMesh.toMesh PolyMesh.Earcut qBox
      val pmFromTri = PolyMesh.fromMesh mBoxFan

      val qRefl = PolyMesh.transform (Geom3d.scale4 (~1.0, 1.0, 1.0), qBox)
      val mRefl = PolyMesh.toMesh PolyMesh.Earcut qRefl
    in
      check ("PolyMesh.empty", PolyMesh.vertexCount PolyMesh.empty = 0 andalso PolyMesh.faceCount PolyMesh.empty = 0);
      check ("PolyMesh L-shape Earcut & MinArea preserve area = 3.0",
        PolyMesh.faceArity (lShape, 0) = 6
        andalso approxVec3 (1.0e~12, PolyMesh.faceNormal (lShape, 0), Geom3d.unitZ)
        andalso Mesh.triangleCount mEarcut = 4
        andalso approx (1.0e~12, areaEarcut, 3.0)
        andalso approx (1.0e~12, areaMin, 3.0));
      check ("PolyMesh quad box and fromMesh",
        PolyMesh.isPureQuads qBox
        andalso not (PolyMesh.isPureTriangles qBox)
        andalso PolyMesh.faceCount qBox = 6
        andalso PolyMesh.cornerCount qBox = 24
        andalso PolyMesh.isPureTriangles pmFromTri
        andalso approx (1.0e~12, signedVolumeOfMesh mBoxFan, 24.0)
        andalso approx (1.0e~12, signedVolumeOfMesh mBoxEarcut, 24.0)
        andalso approx (1.0e~12, signedVolumeOfMesh mRefl, 24.0))
    end

  (* ---- MeshPrim ---- *)

  fun testPrimitives () =
    let
      val box = MeshPrim.box {width = 2.0, height = 3.0, depth = 4.0}
      val boxSub = MeshPrim.boxSubdivided {width = 2.0, height = 2.0, depth = 2.0, segX = 2, segY = 3, segZ = 2}
      val uvSph = MeshPrim.uvSphere {radius = 1.5, slices = 24, stacks = 12}
      val icoSph = MeshPrim.icoSphere {radius = 1.5, subdivisions = 2}
      val cyl = MeshPrim.cylinder {radiusBottom = 1.0, radiusTop = 1.0, height = 3.0, slices = 24, stacks = 2, capped = true}
      val cone = MeshPrim.cone {radius = 1.0, height = 3.0, slices = 24, capped = true}
      val cap = MeshPrim.capsule {radius = 0.5, cylinderHeight = 2.0, slices = 16, hemiStacks = 6}
      val tor = MeshPrim.torus {majorRadius = 2.0, minorRadius = 0.5, majorSegments = 24, minorSegments = 12}
      val pln = MeshPrim.plane {width = 4.0, depth = 6.0, segX = 2, segZ = 3}
      val pTor = MeshPrim.polyTorus {majorRadius = 2.0, minorRadius = 0.5, majorSegments = 12, minorSegments = 8}

      (* Platonic solids *)
      val tet = MeshPrim.platonic {solid = MeshPrim.Tetrahedron, radius = 1.0}
      val cub = MeshPrim.platonic {solid = MeshPrim.Cube, radius = 1.0}
      val oct = MeshPrim.platonic {solid = MeshPrim.Octahedron, radius = 1.0}
      val dod = MeshPrim.platonic {solid = MeshPrim.Dodecahedron, radius = 1.0}
      val ico = MeshPrim.platonic {solid = MeshPrim.Icosahedron, radius = 1.0}
      val dodRep = MeshRepair.inspect {checkSelfIntersections = false} dod
      (* Analytical unit-circumradius regular dodecahedron:
         edge a = 4 / (sqrt(3) * (1 + sqrt(5))), V = (15 + 7*sqrt(5))/4 * a^3,
         A = 3*sqrt(25 + 10*sqrt(5)) * a^2 *)
      val sqrt5 = Math.sqrt 5.0
      val dodEdge = 4.0 / (Math.sqrt 3.0 * (1.0 + sqrt5))
      val dodExactVol = ((15.0 + 7.0 * sqrt5) / 4.0) * dodEdge * dodEdge * dodEdge
      val dodExactArea = 3.0 * Math.sqrt (25.0 + 10.0 * sqrt5) * dodEdge * dodEdge

      (* 2D -> 3D extrude2d with square hole *)
      val ext = MeshPrim.extrude2d {
        polygon = {
          exterior = Vector.fromList [
            Geom2d.pt (~2.0, ~2.0), Geom2d.pt (2.0, ~2.0),
            Geom2d.pt (2.0, 2.0), Geom2d.pt (~2.0, 2.0)
          ],
          holes = Vector.fromList [
            Vector.fromList [
              Geom2d.pt (~1.0, ~1.0), Geom2d.pt (~1.0, 1.0),
              Geom2d.pt (1.0, 1.0), Geom2d.pt (1.0, ~1.0)
            ]
          ]
        },
        depth = 3.0,
        bevelSize = 0.0,
        bevelSegments = 0,
        capped = true
      }

      (* revolve2d cylinder profile: area = (16 - 4)*3 = 36 for extrude; pi*r^2*h for revolve *)
      val rev = MeshPrim.revolve2d {
        profile = Vector.fromList [
          Geom2d.pt (0.0, 0.0), Geom2d.pt (1.0, 0.0),
          Geom2d.pt (1.0, 2.0), Geom2d.pt (0.0, 2.0)
        ],
        segments = 32,
        angleRad = 2.0 * Math.pi,
        weldPoles = true
      }

      (* sweepPolyline with BishopFrame & FrenetFrame *)
      val sqProf = Vector.fromList [
        Geom2d.pt (~0.25, ~0.25), Geom2d.pt (0.25, ~0.25),
        Geom2d.pt (0.25, 0.25), Geom2d.pt (~0.25, 0.25)
      ]
      val spine = Vector.fromList [
        Geom3d.pt3 (0.0, 0.0, 0.0),
        Geom3d.pt3 (0.0, 1.0, 0.0),
        Geom3d.pt3 (1.0, 2.0, 0.5),
        Geom3d.pt3 (2.0, 2.0, 1.0)
      ]
      val swBishop = MeshPrim.sweepPolyline {
        profile = sqProf, spine = spine, closedSpine = false,
        frame = MeshPrim.BishopFrame, capped = true
      }
      val swFrenet = MeshPrim.sweepPolyline {
        profile = sqProf, spine = spine, closedSpine = false,
        frame = MeshPrim.FrenetFrame, capped = true
      }
    in
      check ("box & boxSubdivided volume = 24 / 8",
        approx (1.0e~12, signedVolumeOfMesh box, 24.0)
        andalso approx (1.0e~12, signedVolumeOfMesh boxSub, 8.0)
        andalso Mesh.triangleCount boxSub = 2 * (2 * 2 * 3 + 2 * 2 * 2 + 2 * 3 * 2));
      check ("uvSphere & icoSphere positive enclosed volume",
        signedVolumeOfMesh uvSph > 12.0 andalso signedVolumeOfMesh icoSph > 12.0);
      check ("cylinder, cone, capsule, torus, plane",
        signedVolumeOfMesh cyl > 8.5 andalso signedVolumeOfMesh cyl < 9.5
        andalso signedVolumeOfMesh cone > 2.9 andalso signedVolumeOfMesh cone < 3.2
        andalso signedVolumeOfMesh cap > 1.8
        andalso signedVolumeOfMesh tor > 9.0
        andalso Mesh.triangleCount pln = 12
        andalso PolyMesh.isPureQuads pTor);
      check ("Platonic solid triangle counts (4, 12, 8, 36, 20)",
        Mesh.triangleCount tet = 4
        andalso Mesh.triangleCount cub = 12
        andalso Mesh.triangleCount oct = 8
        andalso Mesh.triangleCount dod = 36
        andalso Mesh.triangleCount ico = 20);
      check ("Dodecahedron (r=1) regression: V=20, T=36, chi=2, watertight, exact volume & area < 1e-10",
        Mesh.vertexCount dod = 20
        andalso Mesh.triangleCount dod = 36
        andalso #eulerCharacteristic dodRep = 2
        andalso #isWatertight dodRep
        andalso approx (1.0e~10, signedVolumeOfMesh dod, dodExactVol)
        andalso approx (1.0e~10, signedVolumeOfMesh dod, 2.78516386312)
        andalso approx (1.0e~10, surfaceAreaOfMesh dod, dodExactArea)
        andalso approx (1.0e~10, surfaceAreaOfMesh dod, 10.5146222424));
      check ("extrude2d with hole volume = 36.0",
        approx (1.0e~11, signedVolumeOfMesh ext, 36.0));
      check ("revolve2d volume approximates 2*pi",
        Real.abs (signedVolumeOfMesh rev - 2.0 * Math.pi) < 0.2);
      check ("sweepPolyline Bishop & Frenet frames produce positive volume",
        signedVolumeOfMesh swBishop > 0.5 andalso signedVolumeOfMesh swFrenet > 0.5)
    end

  fun testAuditRegressions () =
    let
      (* 1. Mesh.transform preserves morph target normalDeltas magnitude *)
      val baseTri = Mesh.fromRaw {
        name = SOME "morph_tri",
        positions = RealVector.fromList [0.0, 0.0, 0.0,  1.0, 0.0, 0.0,  0.0, 1.0, 0.0],
        indices = Vector.fromList [0, 1, 2],
        normals = SOME (RealVector.fromList [0.0, 0.0, 1.0,  0.0, 0.0, 1.0,  0.0, 0.0, 1.0]),
        tangents = NONE,
        texcoords0 = SOME (RealVector.fromList [0.0, 0.0,  1.0, 0.0,  0.0, 1.0]),
        texcoords1 = NONE,
        colors = NONE,
        joints = NONE,
        weights = NONE,
        materialIds = NONE,
        morphTargets = Vector.fromList [{
          name = SOME "tiny_delta",
          positionDeltas = RealVector.fromList [0.0, 0.0, 0.1,  0.0, 0.0, 0.1,  0.0, 0.0, 0.1],
          normalDeltas = SOME (RealVector.fromList [0.1, 0.0, 0.0,  0.0, 0.2, 0.0,  0.0, 0.0, 0.05]),
          tangentDeltas = NONE
        }],
        customVertexAttrs = [],
        customFaceAttrs = []
      }
      val xformedId = Mesh.transform (Geom3d.identity4, baseTri)
      val ndId = valOf (#normalDeltas (Vector.sub (#morphTargets (Mesh.toRaw xformedId), 0)))
      val morphDeltaOk =
        approx (1.0e~12, RealVector.sub (ndId, 0), 0.1)
        andalso approx (1.0e~12, RealVector.sub (ndId, 4), 0.2)
        andalso approx (1.0e~12, RealVector.sub (ndId, 8), 0.05)

      (* 2. Mesh.flipWinding negates tangent handedness w *)
      val withTan = Mesh.computeTangents baseTri
      val tanBefore = valOf (Mesh.tangents withTan)
      val flippedTan = valOf (Mesh.tangents (Mesh.flipWinding withTan))
      val flipTanOk =
        approx (1.0e~12, RealVector.sub (flippedTan, 3), ~(RealVector.sub (tanBefore, 3)))
        andalso approx (1.0e~12, RealVector.sub (flippedTan, 7), ~(RealVector.sub (tanBefore, 7)))
        andalso approx (1.0e~12, RealVector.sub (flippedTan, 11), ~(RealVector.sub (tanBefore, 11)))

      (* 3. Extreme scale normals & tangents (1e-100 and 1e100) *)
      val tinyTri = Mesh.transform (Geom3d.scale4 (1.0e~100, 1.0e~100, 1.0e~100), baseTri)
      val hugeTri = Mesh.transform (Geom3d.scale4 (1.0e100, 1.0e100, 1.0e100), baseTri)
      val tinyNorms = valOf (Mesh.normals (Mesh.computeVertexNormals Mesh.AreaWeighted tinyTri))
      val hugeNorms = valOf (Mesh.normals (Mesh.computeVertexNormals Mesh.AreaWeighted hugeTri))
      val tinyTan = valOf (Mesh.tangents (Mesh.computeTangents (Mesh.computeVertexNormals Mesh.AreaWeighted tinyTri)))
      val hugeTan = valOf (Mesh.tangents (Mesh.computeTangents (Mesh.computeVertexNormals Mesh.AreaWeighted hugeTri)))
      val extremeScaleOk =
        approx (1.0e~12, RealVector.sub (tinyNorms, 2), 1.0)
        andalso approx (1.0e~12, RealVector.sub (hugeNorms, 2), 1.0)
        andalso approx (1.0e~12, RealVector.sub (tinyTan, 0), 1.0)
        andalso approx (1.0e~12, RealVector.sub (hugeTan, 0), 1.0)

      (* 4. CreaseAngle rejects negative and NaN angles *)
      val badCreaseNeg =
        (ignore (Mesh.computeVertexNormals (Mesh.CreaseAngle ~0.1) baseTri); false)
        handle MeshError.MeshError {category = MeshError.Degenerate, ...} => true
      val badCreaseNan =
        (ignore (Mesh.computeVertexNormals (Mesh.CreaseAngle (0.0 / 0.0)) baseTri); false)
        handle MeshError.MeshError {category = MeshError.Degenerate, ...} => true

      (* 5. Mesh.merge ignores Mesh.empty so attributes and name are preserved *)
      val box = MeshPrim.box {width = 1.0, height = 1.0, depth = 1.0}
      val mergedEmpty = Mesh.merge [Mesh.empty, box, Mesh.empty]
      val mergeEmptyOk =
        Mesh.triangleCount mergedEmpty = Mesh.triangleCount box
        andalso isSome (Mesh.normals mergedEmpty)
        andalso isSome (Mesh.texcoords0 mergedEmpty)
        andalso Mesh.name mergedEmpty = Mesh.name box

      (* 6. PolyMesh.toMesh handles normals = SOME _, faceNormals = NONE without Subscript *)
      val pmUnindexedNorms = PolyMesh.fromRaw {
        name = SOME "unindexed_norms",
        positions = RealVector.fromList [0.0, 0.0, 0.0,  1.0, 0.0, 0.0,  1.0, 1.0, 0.0,  0.0, 1.0, 0.0],
        normals = SOME (RealVector.fromList [0.0, 0.0, 1.0]),
        texcoords = SOME (RealVector.fromList [0.0, 0.0]),
        colors = NONE,
        faceOffsets = Vector.fromList [0, 4],
        facePositions = Vector.fromList [0, 1, 2, 3],
        faceNormals = NONE,
        faceTexcoords = NONE,
        faceColors = NONE,
        faceMaterialIds = NONE,
        faceSmoothingGroups = NONE
      }
      val mUnindexed = PolyMesh.toMesh PolyMesh.Earcut pmUnindexedNorms
      val unindexedOk =
        Mesh.triangleCount mUnindexed = 2
        andalso not (isSome (Mesh.normals mUnindexed))
        andalso not (isSome (Mesh.texcoords0 mUnindexed))

      (* 7. PolyMesh.faceNormal far from origin & extreme small scale *)
      val off = 1.0e8
      val farPoly = PolyMesh.fromRaw {
        name = NONE,
        positions = RealVector.fromList [
          off, off, off,
          off + 1.0, off, off,
          off + 1.0, off + 1.0, off,
          off, off + 1.0, off
        ],
        normals = NONE, texcoords = NONE, colors = NONE,
        faceOffsets = Vector.fromList [0, 4],
        facePositions = Vector.fromList [0, 1, 2, 3],
        faceNormals = NONE, faceTexcoords = NONE, faceColors = NONE,
        faceMaterialIds = NONE, faceSmoothingGroups = NONE
      }
      val tinyPoly = PolyMesh.fromRaw {
        name = NONE,
        positions = RealVector.fromList [
          0.0, 0.0, 0.0,
          1.0e~160, 0.0, 0.0,
          1.0e~160, 1.0e~160, 0.0,
          0.0, 1.0e~160, 0.0
        ],
        normals = NONE, texcoords = NONE, colors = NONE,
        faceOffsets = Vector.fromList [0, 4],
        facePositions = Vector.fromList [0, 1, 2, 3],
        faceNormals = NONE, faceTexcoords = NONE, faceColors = NONE,
        faceMaterialIds = NONE, faceSmoothingGroups = NONE
      }
      val farTinyNormOk =
        approxVec3 (1.0e~12, PolyMesh.faceNormal (farPoly, 0), Geom3d.unitZ)
        andalso approxVec3 (1.0e~12, PolyMesh.faceNormal (tinyPoly, 0), Geom3d.unitZ)

      (* 8. PolyMesh.MinArea with collinear edge vertex & reflex vertex on diagonal *)
      val colPoly = PolyMesh.fromRaw {
        name = NONE,
        positions = RealVector.fromList [
          0.0, 0.0, 0.0,
          0.5, 0.0, 0.0,
          1.0, 0.0, 0.0,
          1.0, 1.0, 0.0,
          0.0, 1.0, 0.0
        ],
        normals = NONE, texcoords = NONE, colors = NONE,
        faceOffsets = Vector.fromList [0, 5],
        facePositions = Vector.fromList [0, 1, 2, 3, 4],
        faceNormals = NONE, faceTexcoords = NONE, faceColors = NONE,
        faceMaterialIds = NONE, faceSmoothingGroups = NONE
      }
      val mColMin = PolyMesh.toMesh PolyMesh.MinArea colPoly
      (* Concave notch: reflex vertex 3=(0,0) lies right on segment between 1=(1,-1) and 5=(-1,1)
         with both edges 2->3 and 3->4 on the same side of diagonal (1,5). *)
      val reflexPoly = PolyMesh.fromRaw {
        name = NONE,
        positions = RealVector.fromList [
          ~1.0, ~1.0, 0.0,
           1.0, ~1.0, 0.0,
           1.0, ~0.5, 0.0,
           0.0,  0.0, 0.0,
           1.0,  0.5, 0.0,
          ~1.0,  1.0, 0.0
        ],
        normals = NONE, texcoords = NONE, colors = NONE,
        faceOffsets = Vector.fromList [0, 6],
        facePositions = Vector.fromList [0, 1, 2, 3, 4, 5],
        faceNormals = NONE, faceTexcoords = NONE, faceColors = NONE,
        faceMaterialIds = NONE, faceSmoothingGroups = NONE
      }
      val mReflexMin = PolyMesh.toMesh PolyMesh.MinArea reflexPoly
      (* Exact area: 2x2 square (4.0) minus notch (1,-0.5)-(0,0)-(1,0.5) (0.5) minus top corner (1,0.5)-(1,1)-(-1,1) (0.5) = 3.0 *)
      val minAreaOk =
        approx (1.0e~12, surfaceAreaOfMesh mColMin, 1.0)
        andalso approx (1.0e~12, surfaceAreaOfMesh mReflexMin, 3.0)

      (* 9. MeshPrim.extrude2d top bevel is symmetric convex fillet (not concave scoop) *)
      val bevExt = MeshPrim.extrude2d {
        polygon = {
          exterior = Vector.fromList [
            Geom2d.pt (~1.0, ~1.0), Geom2d.pt (1.0, ~1.0),
            Geom2d.pt (1.0, 1.0), Geom2d.pt (~1.0, 1.0)
          ],
          holes = Vector.fromList []
        },
        depth = 2.0,
        bevelSize = 0.2,
        bevelSegments = 4,
        capped = true
      }
      (* Check mid-bevel ring at bottom (s=2, angle=pi/4 -> z = 0.2*(1-cos(pi/4)) ~ 0.0586)
         and top (s=2, angle=pi/4 -> z = 1.8 + 0.2*sin(pi/4) ~ 1.9414):
         both must have max |x| = 0.8 + 0.2*sin(pi/4) ~ 0.9414 (> 0.92, convex!). *)
      val bevPos = Mesh.positions bevExt
      val bevV = Mesh.vertexCount bevExt
      fun maxAbsXInZ (zLo, zHi) =
        let
          fun loop (i, m) =
            if i >= bevV then m
            else
              let
                val x = Real.abs (RealVector.sub (bevPos, 3 * i))
                val z = RealVector.sub (bevPos, 3 * i + 2)
              in
                if z > zLo andalso z < zHi then loop (i + 1, Real.max (m, x))
                else loop (i + 1, m)
              end
        in
          loop (0, 0.0)
        end
      val botMidX = maxAbsXInZ (0.04, 0.08)
      val topMidX = maxAbsXInZ (1.92, 1.96)
      val expectedFilletX = 0.8 + 0.2 * Math.sin (Math.pi * 0.25)
      val topBevelConvexOk =
        approx (1.0e~6, botMidX, expectedFilletX)
        andalso approx (1.0e~6, topMidX, expectedFilletX)
        andalso signedVolumeOfMesh bevExt > 7.5
    in
      check ("Mesh.transform preserves morph normalDeltas magnitude", morphDeltaOk);
      check ("Mesh.flipWinding negates tangent handedness w", flipTanOk);
      check ("Mesh extreme-scale (1e-100 & 1e100) normals and tangents stay unit finite", extremeScaleOk);
      check ("Mesh.CreaseAngle rejects negative and NaN angles", badCreaseNeg andalso badCreaseNan);
      check ("Mesh.merge skips Mesh.empty without dropping attributes or name", mergeEmptyOk);
      check ("PolyMesh.toMesh handles unindexed normals/UVs without Subscript", unindexedOk);
      check ("PolyMesh.faceNormal is accurate far from origin and at 1e-160", farTinyNormOk);
      check ("PolyMesh.MinArea handles collinear edge and reflex-on-diagonal vertices", minAreaOk);
      check ("MeshPrim.extrude2d top bevel forms symmetric convex quarter-circle fillet", topBevelConvexOk)
    end

  val tests =
    Test.describe "mesh/core"
      [Test.it "MeshError-and-MeshLimits" testErrorAndLimits,
       Test.it "Mesh-core-ops" testMeshCore,
       Test.it "PolyMesh-ops" testPolyMesh,
       Test.it "MeshPrim-generators" testPrimitives,
       Test.it "audit-regressions" testAuditRegressions]
end

structure MeshCoreTestsMain =
  Main (struct val name = "mesh/core" val tests = MeshCoreTests.tests end)
val () = MeshCoreTestsMain.main ()
