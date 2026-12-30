(* Topological inspection, mesh repair, vertex welding, consistent winding
   orientation, Liepa minimum-dihedral hole filling, and exact Mirtich/Eberly
   polyhedral mass and inertia tensor properties. *)

(* Implements: MESH_REPAIR *)
structure MeshRepair :> MESH_REPAIR =
struct
  type mesh_report = {
    vertexCount : int,
    triangleCount : int,
    edgeCount : int,
    connectedComponents : int,
    boundaryEdges : int,
    boundaryLoops : int,
    nonManifoldEdges : int,
    nonManifoldVertices : int,
    degenerateTriangles : int,
    duplicateTriangles : int,
    unreferencedVertices : int,
    selfIntersections : int option,
    eulerCharacteristic : int,
    genus : int option,
    isManifold : bool,
    isWatertight : bool,
    isConsistentlyOriented : bool
  }

  type mass_properties = {
    surfaceArea : real,
    signedVolume : real,
    centerOfMass : Geom3d.point3,
    inertiaOrigin : Geom3d.mat3,
    inertiaCentroid : Geom3d.mat3,
    principalMoments : real * real * real,
    principalAxes : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3
  }

  type repair_options = {
    weldTolerance : real option,
    removeDegenerates : bool,
    removeDuplicates : bool,
    removeUnreferenced : bool,
    fixWinding : bool,
    orientOutward : bool,
    fillHolesMaxEdges : int option,
    fairFilledHoles : bool
  }

  val defaultRepairOptions : repair_options = {
    weldTolerance = SOME 1.0e~9,
    removeDegenerates = true,
    removeDuplicates = true,
    removeUnreferenced = true,
    fixWinding = true,
    orientOutward = true,
    fillHolesMaxEdges = SOME 64,
    fairFilledHoles = false
  }

  (* ---- Hash tables and internal helpers ---- *)

  structure IntTable = HashTableFn (
    struct
      type hash_key = int
      val hash = Hash.int
      fun same (a, b) = a = b
    end
  )

  structure BytesTable = HashTableFn (
    struct
      type hash_key = Word8Vector.vector
      fun hash v = Hash.bytes v
      fun same (a, b) = Word8Vector.collate Word8.compare (a, b) = EQUAL
    end
  )

  structure IntPairTable = HashTableFn (
    struct
      type hash_key = int * int
      fun hash (a, b) = Hash.pair (Hash.int, Hash.int) (a, b)
      fun same ((a1, b1), (a2, b2)) = a1 = a2 andalso b1 = b2
    end
  )

  structure IntTripleTable = HashTableFn (
    struct
      type hash_key = int * int * int
      fun hash (a, b, c) = Hash.triple (Hash.int, Hash.int, Hash.int) (a, b, c)
      fun same ((a1, b1, c1), (a2, b2, c2)) = a1 = a2 andalso b1 = b2 andalso c1 = c2
    end
  )

  fun sortTriple (a : int, b : int, c : int) : int * int * int =
    let
      val (a1, b1) = if a <= b then (a, b) else (b, a)
      val (b2, c2) = if b1 <= c then (b1, c) else (c, b1)
      val (a2, b3) = if a1 <= b2 then (a1, b2) else (b2, a1)
    in
      (a2, b3, c2)
    end

  fun orderedPair (a : int, b : int) : int * int =
    if a < b then (a, b) else (b, a)

  fun triPositionsAt (pos : RealVector.vector, idxs : int vector, f : int)
      : Geom3d.point3 * Geom3d.point3 * Geom3d.point3 =
    let
      val i0 = Vector.sub (idxs, 3 * f)
      val i1 = Vector.sub (idxs, 3 * f + 1)
      val i2 = Vector.sub (idxs, 3 * f + 2)
      fun pt i = {
        x = RealVector.sub (pos, 3 * i),
        y = RealVector.sub (pos, 3 * i + 1),
        z = RealVector.sub (pos, 3 * i + 2)
      }
    in
      (pt i0, pt i1, pt i2)
    end

  fun vertexPoint (pos : RealVector.vector, i : int) : Geom3d.point3 = {
    x = RealVector.sub (pos, 3 * i),
    y = RealVector.sub (pos, 3 * i + 1),
    z = RealVector.sub (pos, 3 * i + 2)
  }

  (* ---- Surface area, signed volume, and Mirtich/Eberly mass properties ---- *)

  fun surfaceArea (m : Mesh.t) : real =
    let
      val tCount = Mesh.triangleCount m
      val pos = Mesh.positions m
      val idxs = Mesh.indices m
      fun loop (f, acc) =
        if f >= tCount then acc
        else
          let val (p0, p1, p2) = triPositionsAt (pos, idxs, f)
          in loop (f + 1, acc + Geom3d.triangleArea3 (p0, p1, p2)) end
    in
      loop (0, 0.0)
    end

  fun signedVolumeShifted (m : Mesh.t, refPt : Geom3d.point3) : real =
    let
      val tCount = Mesh.triangleCount m
      val pos = Mesh.positions m
      val idxs = Mesh.indices m
      val rx = #x refPt
      val ry = #y refPt
      val rz = #z refPt
      fun loop (f, acc6) =
        if f >= tCount then acc6 / 6.0
        else
          let
            val (p0, p1, p2) = triPositionsAt (pos, idxs, f)
            val x0 = #x p0 - rx
            val y0 = #y p0 - ry
            val z0 = #z p0 - rz
            val x1 = #x p1 - rx
            val y1 = #y p1 - ry
            val z1 = #z p1 - rz
            val x2 = #x p2 - rx
            val y2 = #y p2 - ry
            val z2 = #z p2 - rz
            val cx = y1 * z2 - z1 * y2
            val cy = z1 * x2 - x1 * z2
            val cz = x1 * y2 - y1 * x2
          in
            loop (f + 1, acc6 + x0 * cx + y0 * cy + z0 * cz)
          end
    in
      loop (0, 0.0)
    end

  fun isClosedMesh (m : Mesh.t) : bool =
    let
      val tCount = Mesh.triangleCount m
      val idxs = Mesh.indices m
    in
      if tCount = 0 then false
      else
        let
          val edgeCounts : (int ref * int ref) IntPairTable.table =
            IntPairTable.new (Int.max (16, 3 * tCount))
          val keys = DynArray.new (Int.max (16, 3 * tCount), (0, 0))
          fun addEdge (a, b) =
            if a = b then ()
            else
              let
                val (u, v, fwd) = if a < b then (a, b, true) else (b, a, false)
              in
                case IntPairTable.find (edgeCounts, (u, v)) of
                  NONE =>
                    let val r = if fwd then (ref 1, ref 0) else (ref 0, ref 1)
                    in IntPairTable.insert (edgeCounts, (u, v), r); DynArray.push (keys, (u, v)) end
                | SOME (rf, rb) =>
                    if fwd then rf := !rf + 1 else rb := !rb + 1
              end
          fun loopT f =
            if f >= tCount then ()
            else
              let
                val i0 = Vector.sub (idxs, 3 * f)
                val i1 = Vector.sub (idxs, 3 * f + 1)
                val i2 = Vector.sub (idxs, 3 * f + 2)
              in
                addEdge (i0, i1);
                addEdge (i1, i2);
                addEdge (i2, i0);
                loopT (f + 1)
              end
          val () = loopT 0
          val nKeys = DynArray.length keys
          fun checkAll i =
            if i >= nKeys then true
            else
              let val (rf, rb) = IntPairTable.lookup (edgeCounts, DynArray.sub (keys, i))
              in
                if !rf = !rb then checkAll (i + 1) else false
              end
        in
          nKeys > 0 andalso checkAll 0
        end
    end

  fun signedVolume (m : Mesh.t) : real =
    if Mesh.triangleCount m = 0 orelse Mesh.vertexCount m = 0 then 0.0
    else if isClosedMesh m then
      signedVolumeShifted (m, vertexPoint (Mesh.positions m, 0))
    else
      signedVolumeShifted (m, Geom3d.origin3)

  fun subexpr (w0 : real, w1 : real, w2 : real) : real * real * real * real * real * real =
    let
      val temp0 = w0 + w1
      val f1 = temp0 + w2
      val temp1 = w0 * w0
      val temp2 = temp1 + w1 * temp0
      val f2 = temp2 + w2 * f1
      val f3 = w0 * temp1 + w1 * temp2 + w2 * f2
      val g0 = f2 + w0 * (f1 + w0)
      val g1 = f2 + w1 * (f1 + w1)
      val g2 = f2 + w2 * (f1 + w2)
    in
      (f1, f2, f3, g0, g1, g2)
    end

  fun maxExtentFrom (pos : RealVector.vector, vCount : int, shift : Geom3d.point3) : real =
    let
      val sx = #x shift
      val sy = #y shift
      val sz = #z shift
      fun loop (v, m) =
        if v >= vCount then m
        else
          let
            val m1 = Real.max (m, Real.abs (RealVector.sub (pos, 3 * v) - sx))
            val m2 = Real.max (m1, Real.abs (RealVector.sub (pos, 3 * v + 1) - sy))
            val m3 = Real.max (m2, Real.abs (RealVector.sub (pos, 3 * v + 2) - sz))
          in
            loop (v + 1, m3)
          end
    in
      loop (0, 0.0)
    end

  fun eberlyIntegralsScaled (m : Mesh.t, shift : Geom3d.point3, scale : real) =
    let
      val tCount = Mesh.triangleCount m
      val pos = Mesh.positions m
      val idxs = Mesh.indices m
      val sx = #x shift
      val sy = #y shift
      val sz = #z shift
      val invS = 1.0 / scale
      val useInv = Real.isFinite invS andalso invS > 0.0
      fun normCoord (c, s) = if useInv then (c - s) * invS else (c - s) / scale
      fun loop (f, areaAcc, i0Acc, ix, iy, iz, ixx, iyy, izz, ixy, iyz, izx) =
        if f >= tCount then
          (areaAcc,
           i0Acc / 6.0,
           ix / 24.0, iy / 24.0, iz / 24.0,
           ixx / 60.0, iyy / 60.0, izz / 60.0,
           ixy / 120.0, iyz / 120.0, izx / 120.0)
        else
          let
            val (p0, p1, p2) = triPositionsAt (pos, idxs, f)
            val x0 = normCoord (#x p0, sx)
            val y0 = normCoord (#y p0, sy)
            val z0 = normCoord (#z p0, sz)
            val x1 = normCoord (#x p1, sx)
            val y1 = normCoord (#y p1, sy)
            val z1 = normCoord (#z p1, sz)
            val x2 = normCoord (#x p2, sx)
            val y2 = normCoord (#y p2, sy)
            val z2 = normCoord (#z p2, sz)
            val a1 = x1 - x0
            val b1 = y1 - y0
            val c1 = z1 - z0
            val a2 = x2 - x0
            val b2 = y2 - y0
            val c2 = z2 - z0
            val dx = b1 * c2 - b2 * c1
            val dy = a2 * c1 - a1 * c2
            val dz = a1 * b2 - a2 * b1
            val area = 0.5 * Math.sqrt (dx * dx + dy * dy + dz * dz)
            val det6 = x0 * (y1 * z2 - z1 * y2) + y0 * (z1 * x2 - x1 * z2) + z0 * (x1 * y2 - y1 * x2)
            val (_, f2x, f3x, g0x, g1x, g2x) = subexpr (x0, x1, x2)
            val (_, f2y, f3y, g0y, g1y, g2y) = subexpr (y0, y1, y2)
            val (_, f2z, f3z, g0z, g1z, g2z) = subexpr (z0, z1, z2)
          in
            loop (f + 1,
              areaAcc + area,
              i0Acc + det6,
              ix + dx * f2x,
              iy + dy * f2y,
              iz + dz * f2z,
              ixx + dx * f3x,
              iyy + dy * f3y,
              izz + dz * f3z,
              ixy + dx * (y0 * g0x + y1 * g1x + y2 * g2x),
              iyz + dy * (z0 * g0y + z1 * g1y + z2 * g2y),
              izx + dz * (x0 * g0z + x1 * g1z + x2 * g2z))
          end
    in
      loop (0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
    end

  fun makeSymMat3 (xx : real, yy : real, zz : real, xy : real, yz : real, xz : real) : Geom3d.mat3 =
    ((xx, xy, xz),
     (xy, yy, yz),
     (xz, yz, zz))

  fun massProperties {density : real} (m : Mesh.t) : mass_properties =
    let
      val () =
        if not (Real.isFinite density) orelse density < 0.0 then
          MeshError.fail (MeshError.Degenerate, "REPAIR_INVALID_DENSITY",
            "massProperties density must be finite and non-negative")
        else ()
      val vCount = Mesh.vertexCount m
      val tCount = Mesh.triangleCount m
      val zeroProps : mass_properties = {
        surfaceArea = 0.0,
        signedVolume = 0.0,
        centerOfMass = Geom3d.origin3,
        inertiaOrigin = makeSymMat3 (0.0, 0.0, 0.0, 0.0, 0.0, 0.0),
        inertiaCentroid = makeSymMat3 (0.0, 0.0, 0.0, 0.0, 0.0, 0.0),
        principalMoments = (0.0, 0.0, 0.0),
        principalAxes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ)
      }
    in
      if vCount = 0 orelse tCount = 0 then zeroProps
      else
        let
          val closed = isClosedMesh m
          val pos = Mesh.positions m
          val shift =
            if closed then vertexPoint (pos, 0)
            else Geom3d.origin3
          val scale = maxExtentFrom (pos, vCount, shift)
        in
          if scale <= 0.0 orelse not (Real.isFinite scale) then zeroProps
          else
            let
              val (areaN, volN, ixN, iyN, izN, ixx0N, iyy0N, izz0N, ixy0N, iyz0N, izx0N) =
                eberlyIntegralsScaled (m, shift, scale)
              val s2 = scale * scale
              val s3 = s2 * scale
              val area = areaN * s2
              val vol = volN * s3
            in
              if Real.abs volN <= 1.0e~30 then
                {
                  surfaceArea = area,
                  signedVolume = vol,
                  centerOfMass = Geom3d.origin3,
                  inertiaOrigin = makeSymMat3 (0.0, 0.0, 0.0, 0.0, 0.0, 0.0),
                  inertiaCentroid = makeSymMat3 (0.0, 0.0, 0.0, 0.0, 0.0, 0.0),
                  principalMoments = (0.0, 0.0, 0.0),
                  principalAxes = (Geom3d.unitX, Geom3d.unitY, Geom3d.unitZ)
                }
              else
                let
                  val cxN = ixN / volN
                  val cyN = iyN / volN
                  val czN = izN / volN
                  val cx = #x shift + scale * cxN
                  val cy = #y shift + scale * cyN
                  val cz = #z shift + scale * czN
                  val com : Geom3d.point3 = {x = cx, y = cy, z = cz}
                  val mass = density * vol
                  (* Recompute centered integrals around COM directly when closed for maximum precision *)
                  val (cxxN, cyyN, czzN, cxyN, cyzN, czxN) =
                    if closed then
                      let val (_, _, _, _, _, xx, yy, zz, xy, yz, zx) =
                            eberlyIntegralsScaled (m, com, scale)
                      in (xx, yy, zz, xy, yz, zx) end
                    else
                      (ixx0N - volN * cxN * cxN,
                       iyy0N - volN * cyN * cyN,
                       izz0N - volN * czN * czN,
                       ixy0N - volN * cxN * cyN,
                       iyz0N - volN * cyN * czN,
                       izx0N - volN * czN * cxN)
                  val inXX = cyyN + czzN
                  val inYY = cxxN + czzN
                  val inZZ = cxxN + cyyN
                  val inXY = ~cxyN
                  val inYZ = ~cyzN
                  val inXZ = ~czxN
                  val normInertia = makeSymMat3 (inXX, inYY, inZZ, inXY, inYZ, inXZ)
                  val s5 = s3 * s2
                  val factor = density * s5
                  val icXX = factor * inXX
                  val icYY = factor * inYY
                  val icZZ = factor * inZZ
                  val icXY = factor * inXY
                  val icYZ = factor * inYZ
                  val icXZ = factor * inXZ
                  val inertiaCentroid = makeSymMat3 (icXX, icYY, icZZ, icXY, icYZ, icXZ)
                  val c2 = cx * cx + cy * cy + cz * cz
                  val ioXX = icXX + mass * (c2 - cx * cx)
                  val ioYY = icYY + mass * (c2 - cy * cy)
                  val ioZZ = icZZ + mass * (c2 - cz * cz)
                  val ioXY = icXY - mass * cx * cy
                  val ioYZ = icYZ - mass * cy * cz
                  val ioXZ = icXZ - mass * cx * cz
                  val inertiaOrigin = makeSymMat3 (ioXX, ioYY, ioZZ, ioXY, ioYZ, ioXZ)
                  val {values = (m0N, m1N, m2N),
                       vectors = ((v00, v01, v02), (v10, v11, v12), (v20, v21, v22))} =
                    Geom3d.symEigen3x3 normInertia
                  fun colVec c : Geom3d.vec3 =
                    case c of
                      0 => {dx = v00, dy = v10, dz = v20}
                    | 1 => {dx = v01, dy = v11, dz = v21}
                    | _ => {dx = v02, dy = v12, dz = v22}
                  val a0 = Geom3d.normalize3 (colVec 0)
                  val a1 = Geom3d.normalize3 (colVec 1)
                  val a2Raw = Geom3d.normalize3 (colVec 2)
                  val a2 =
                    if Geom3d.dot3 (Geom3d.cross3 (a0, a1), a2Raw) < 0.0 then
                      Geom3d.negVec3 a2Raw
                    else a2Raw
                in
                  {
                    surfaceArea = area,
                    signedVolume = vol,
                    centerOfMass = com,
                    inertiaOrigin = inertiaOrigin,
                    inertiaCentroid = inertiaCentroid,
                    principalMoments = (factor * m0N, factor * m1N, factor * m2N),
                    principalAxes = (a0, a1, a2)
                  }
                end
            end
        end
    end

  (* ---- Topology inspection ---- *)

  fun buildAdjacencyInfo (m : Mesh.t) =
    let
      val vCount = Mesh.vertexCount m
      val tCount = Mesh.triangleCount m
      val pos = Mesh.positions m
      val idxs = Mesh.indices m

      val vertUsed = Array.array (vCount, false)
      val edgeMap : {
        id : int,
        u : int,
        v : int,
        fwd : int ref,
        bwd : int ref,
        tris : (int * int * int) list ref (* (triIdx, dir, oppVert) *)
      } IntPairTable.table = IntPairTable.new (Int.max (16, 3 * tCount))
      val edgesDyn = DynArray.new (Int.max (16, 3 * tCount), {
        id = 0, u = 0, v = 0, fwd = ref 0, bwd = ref 0, tris = ref []
      })
      val seenTriSet : unit IntTripleTable.table = IntTripleTable.new (Int.max (16, tCount))
      val degenCount = ref 0
      val selfLoopCount = ref 0
      val dupCount = ref 0
      val vertIncTris = Array.array (vCount, [] : int list)
      val vertIncEdges = Array.array (vCount, [] : int list)

      fun addCorner (f, a, b, opp) =
        if a = b then ()
        else
          let
            val (u, v, dir) = if a < b then (a, b, 1) else (b, a, ~1)
          in
            case IntPairTable.find (edgeMap, (u, v)) of
              NONE =>
                let
                  val eid = DynArray.length edgesDyn
                  val recE = {
                    id = eid,
                    u = u,
                    v = v,
                    fwd = ref (if dir > 0 then 1 else 0),
                    bwd = ref (if dir < 0 then 1 else 0),
                    tris = ref [(f, dir, opp)]
                  }
                in
                  IntPairTable.insert (edgeMap, (u, v), recE);
                  DynArray.push (edgesDyn, recE);
                  Array.update (vertIncEdges, u, eid :: Array.sub (vertIncEdges, u));
                  Array.update (vertIncEdges, v, eid :: Array.sub (vertIncEdges, v))
                end
            | SOME recE =>
                (if dir > 0 then #fwd recE := !(#fwd recE) + 1
                 else #bwd recE := !(#bwd recE) + 1;
                 #tris recE := (f, dir, opp) :: !(#tris recE))
          end

      fun scanTri f =
        if f >= tCount then ()
        else
          let
            val i0 = Vector.sub (idxs, 3 * f)
            val i1 = Vector.sub (idxs, 3 * f + 1)
            val i2 = Vector.sub (idxs, 3 * f + 2)
            val () = (
              Array.update (vertUsed, i0, true);
              Array.update (vertUsed, i1, true);
              Array.update (vertUsed, i2, true)
            )
            val repeated = (i0 = i1 orelse i1 = i2 orelse i2 = i0)
            val p0 = vertexPoint (pos, i0)
            val p1 = vertexPoint (pos, i1)
            val p2 = vertexPoint (pos, i2)
            val area = Geom3d.triangleArea3 (p0, p1, p2)
            val () =
              if repeated then (selfLoopCount := !selfLoopCount + 1; degenCount := !degenCount + 1)
              else if area <= 1.0e~24 then degenCount := !degenCount + 1
              else ()
            val key = sortTriple (i0, i1, i2)
            val () =
              if IntTripleTable.member (seenTriSet, key) then
                dupCount := !dupCount + 1
              else
                IntTripleTable.insert (seenTriSet, key, ())
            val () = (
              Array.update (vertIncTris, i0, f :: Array.sub (vertIncTris, i0));
              if i1 <> i0 then Array.update (vertIncTris, i1, f :: Array.sub (vertIncTris, i1)) else ();
              if i2 <> i0 andalso i2 <> i1 then Array.update (vertIncTris, i2, f :: Array.sub (vertIncTris, i2)) else ()
            )
          in
            addCorner (f, i0, i1, i2);
            addCorner (f, i1, i2, i0);
            addCorner (f, i2, i0, i1);
            scanTri (f + 1)
          end
      val () = scanTri 0

      val eCount = DynArray.length edgesDyn
      val bndCount = ref 0
      val nmEdgeCount = ref 0
      val consistent = ref true
      val bndOutEdges = Array.array (vCount, [] : (int * int) list) (* (edgeId, dstVert) *)
      val vertBndDeg = Array.array (vCount, 0)

      fun inspectEdges e =
        if e >= eCount then ()
        else
          let
            val recE = DynArray.sub (edgesDyn, e)
            val fwd = !(#fwd recE)
            val bwd = !(#bwd recE)
            val tot = fwd + bwd
          in
            if tot = 1 then
              (bndCount := !bndCount + 1;
               Array.update (vertBndDeg, #u recE, Array.sub (vertBndDeg, #u recE) + 1);
               Array.update (vertBndDeg, #v recE, Array.sub (vertBndDeg, #v recE) + 1);
               (* Existing triangle traverses (src->dst): boundary half-edge goes (dst->src) *)
               case !(#tris recE) of
                 [(_, dir, _)] =>
                   let
                     val (bSrc, bDst) = if dir > 0 then (#v recE, #u recE) else (#u recE, #v recE)
                   in
                     Array.update (bndOutEdges, bSrc, (e, bDst) :: Array.sub (bndOutEdges, bSrc))
                   end
               | _ => ())
            else if tot > 2 then
              nmEdgeCount := !nmEdgeCount + 1
            else ();
            if fwd > 1 orelse bwd > 1 then consistent := false else ();
            inspectEdges (e + 1)
          end
      val () = inspectEdges 0

      (* Connected components over face-edge adjacency *)
      val compVisited = Array.array (tCount, false)
      val bfsQ = Array.array (Int.max (1, tCount), 0)
      fun countComponents (f, acc) =
        if f >= tCount then acc
        else if Array.sub (compVisited, f) then countComponents (f + 1, acc)
        else
          let
            val () = Array.update (compVisited, f, true)
            val () = Array.update (bfsQ, 0, f)
            fun bfs (hdIdx, tlIdx) =
              if hdIdx >= tlIdx then ()
              else
                let
                  val cur = Array.sub (bfsQ, hdIdx)
                  val a = Vector.sub (idxs, 3 * cur)
                  val b = Vector.sub (idxs, 3 * cur + 1)
                  val c = Vector.sub (idxs, 3 * cur + 2)
                  fun visitEdge (x, y, tl) =
                    if x = y then tl
                    else
                      case IntPairTable.find (edgeMap, orderedPair (x, y)) of
                        NONE => tl
                      | SOME recE =>
                          List.foldl (fn ((nb, _, _), tAcc) =>
                            if Array.sub (compVisited, nb) then tAcc
                            else (Array.update (compVisited, nb, true);
                                  Array.update (bfsQ, tAcc, nb);
                                  tAcc + 1)) tl (!(#tris recE))
                  val tl1 = visitEdge (a, b, tlIdx)
                  val tl2 = visitEdge (b, c, tl1)
                  val tl3 = visitEdge (c, a, tl2)
                in
                  bfs (hdIdx + 1, tl3)
                end
          in
            bfs (0, 1);
            countComponents (f + 1, acc + 1)
          end
      val compCount = if tCount = 0 then 0 else countComponents (0, 0)

      (* Boundary loops count *)
      val bndEdgeUsed = Array.array (eCount, false)
      fun traceBndLoops () =
        let
          val loops = ref 0
          fun sortOuts v =
            Array.update (bndOutEdges, v,
              ListSort.sort (fn ((e1, _), (e2, _)) => Int.compare (e1, e2)) (Array.sub (bndOutEdges, v)))
          val () =
            let fun s v = if v >= vCount then () else (sortOuts v; s (v + 1))
            in s 0 end
          fun nextUnused v =
            List.find (fn (e, _) => not (Array.sub (bndEdgeUsed, e))) (Array.sub (bndOutEdges, v))
          fun scanE e =
            if e >= eCount then !loops
            else
              let
                val recE = DynArray.sub (edgesDyn, e)
              in
                if !(#fwd recE) + !(#bwd recE) = 1 andalso not (Array.sub (bndEdgeUsed, e)) then
                  case !(#tris recE) of
                    [(_, dir, _)] =>
                      let
                        val (startV, firstDst) = if dir > 0 then (#v recE, #u recE) else (#u recE, #v recE)
                        val () = Array.update (bndEdgeUsed, e, true)
                        fun walk curV =
                          if curV = startV then loops := !loops + 1
                          else
                            case nextUnused curV of
                              NONE => loops := !loops + 1
                            | SOME (ne, ndst) =>
                                (Array.update (bndEdgeUsed, ne, true); walk ndst)
                      in
                        walk firstDst;
                        scanE (e + 1)
                      end
                  | _ => scanE (e + 1)
                else
                  scanE (e + 1)
              end
        in
          scanE 0
        end
      val bndLoops = if !bndCount = 0 then 0 else traceBndLoops ()

      (* Non-manifold vertices: > 2 boundary edges OR > 1 edge-connected fan around vertex *)
      val triMark = Array.array (tCount, ~1)
      fun countNmVerts (v, acc) =
        if v >= vCount then acc
        else if not (Array.sub (vertUsed, v)) then countNmVerts (v + 1, acc)
        else if Array.sub (vertBndDeg, v) > 2 then countNmVerts (v + 1, acc + 1)
        else
          let
            val incTris = Array.sub (vertIncTris, v)
          in
            case incTris of
              [] => countNmVerts (v + 1, acc)
            | t0 :: _ =>
                let
                  val () = List.app (fn t => Array.update (triMark, t, v)) incTris
                  val fanQ = DynArray.new (Int.max (8, List.length incTris), 0)
                  val () = Array.update (triMark, t0, ~2)
                  val () = DynArray.push (fanQ, t0)
                  fun walkFan head =
                    if head >= DynArray.length fanQ then ()
                    else
                      let
                        val curT = DynArray.sub (fanQ, head)
                        val a = Vector.sub (idxs, 3 * curT)
                        val b = Vector.sub (idxs, 3 * curT + 1)
                        val c = Vector.sub (idxs, 3 * curT + 2)
                        fun checkOther w =
                          if w = v then ()
                          else
                            case IntPairTable.find (edgeMap, orderedPair (v, w)) of
                              NONE => ()
                            | SOME recE =>
                                List.app (fn (nbT, _, _) =>
                                  if Array.sub (triMark, nbT) = v then
                                    (Array.update (triMark, nbT, ~2);
                                     DynArray.push (fanQ, nbT))
                                  else ()) (!(#tris recE))
                      in
                        checkOther a; checkOther b; checkOther c;
                        walkFan (head + 1)
                      end
                  val () = walkFan 0
                  val fanReached = DynArray.length fanQ
                  val totalInc = List.length incTris
                in
                  if fanReached < totalInc then countNmVerts (v + 1, acc + 1)
                  else countNmVerts (v + 1, acc)
                end
          end
      val nmVertCount = countNmVerts (0, 0)

      val unrefCount =
        let
          fun loop (v, acc) =
            if v >= vCount then acc
            else loop (v + 1, if Array.sub (vertUsed, v) then acc else acc + 1)
        in
          loop (0, 0)
        end
    in
      {
        vCount = vCount,
        tCount = tCount,
        eCount = eCount,
        compCount = compCount,
        bndCount = !bndCount,
        bndLoops = bndLoops,
        nmEdgeCount = !nmEdgeCount,
        nmVertCount = nmVertCount,
        degenCount = !degenCount,
        selfLoopCount = !selfLoopCount,
        dupCount = !dupCount,
        unrefCount = unrefCount,
        consistent = !consistent,
        euler = vCount - eCount + tCount,
        edgeMap = edgeMap,
        edgesDyn = edgesDyn
      }
    end

  fun inspect {checkSelfIntersections : bool} (m : Mesh.t) : mesh_report =
    let
      val info = buildAdjacencyInfo m
      val isManifold =
        #nmEdgeCount info = 0
        andalso #nmVertCount info = 0
        andalso #selfLoopCount info = 0
      val isWatertight =
        #tCount info > 0
        andalso #bndCount info = 0
        andalso isManifold
        andalso #consistent info
      val genusOpt =
        if #tCount info > 0
           andalso #unrefCount info = 0
           andalso #compCount info = 1
           andalso #bndCount info = 0
           andalso isManifold
           andalso #consistent info
        then
          let val twoG = 2 - #euler info
          in
            if twoG >= 0 andalso twoG mod 2 = 0 then SOME (twoG div 2)
            else NONE
          end
        else NONE
      val selfInterOpt =
        if not checkSelfIntersections then NONE
        else if #tCount info = 0 then SOME 0
        else
          let val bvh = MeshBvh.build MeshBvh.defaultMode m
          in SOME (List.length (MeshBvh.selfIntersections bvh)) end
    in
      {
        vertexCount = #vCount info,
        triangleCount = #tCount info,
        edgeCount = #eCount info,
        connectedComponents = #compCount info,
        boundaryEdges = #bndCount info,
        boundaryLoops = #bndLoops info,
        nonManifoldEdges = #nmEdgeCount info,
        nonManifoldVertices = #nmVertCount info,
        degenerateTriangles = #degenCount info,
        duplicateTriangles = #dupCount info,
        unreferencedVertices = #unrefCount info,
        selfIntersections = selfInterOpt,
        eulerCharacteristic = #euler info,
        genus = genusOpt,
        isManifold = isManifold,
        isWatertight = isWatertight,
        isConsistentlyOriented = #consistent info
      }
    end

  (* ---- Sub-selection & vertex compaction helpers ---- *)

  fun filterTriangles (m : Mesh.t, keepIdx : int vector) : Mesh.t =
    let
      val subT = Vector.length keepIdx
      val idxs = Mesh.indices m
      val newIdx = Vector.tabulate (3 * subT, fn k =>
        let
          val f = Vector.sub (keepIdx, k div 3)
        in
          Vector.sub (idxs, 3 * f + k mod 3)
        end)
      val newMatIds =
        Option.map (fn mids =>
          Vector.tabulate (subT, fn i => Vector.sub (mids, Vector.sub (keepIdx, i))))
          (Mesh.materialIds m)
      val newFaceAttrs =
        List.map (fn (k, attr) =>
          case attr of
            Mesh.CustomReal {components, data} =>
              (k, Mesh.CustomReal {
                components = components,
                data = RealVector.tabulate (subT * components, fn i =>
                  RealVector.sub (data, Vector.sub (keepIdx, i div components) * components + i mod components))
              })
          | Mesh.CustomInt {components, data} =>
              (k, Mesh.CustomInt {
                components = components,
                data = Vector.tabulate (subT * components, fn i =>
                  Vector.sub (data, Vector.sub (keepIdx, i div components) * components + i mod components))
              }))
          (#customFaceAttrs (Mesh.toRaw m))
      val raw = Mesh.toRaw m
    in
      Mesh.fromRaw {
        name = #name raw,
        positions = #positions raw,
        indices = newIdx,
        normals = #normals raw,
        tangents = #tangents raw,
        texcoords0 = #texcoords0 raw,
        texcoords1 = #texcoords1 raw,
        colors = #colors raw,
        joints = #joints raw,
        weights = #weights raw,
        materialIds = newMatIds,
        morphTargets = #morphTargets raw,
        customVertexAttrs = #customVertexAttrs raw,
        customFaceAttrs = newFaceAttrs
      }
    end

  fun removeDegenerateFaces {areaEps : real} (m : Mesh.t) : Mesh.t =
    let
      val () =
        if not (Real.isFinite areaEps) orelse areaEps < 0.0 then
          MeshError.fail (MeshError.Degenerate, "REPAIR_AREA_EPS",
            "removeDegenerateFaces areaEps must be finite and non-negative")
        else ()
      val tCount = Mesh.triangleCount m
      val pos = Mesh.positions m
      val idxs = Mesh.indices m
      val keep = DynArray.new (Int.max (16, tCount), 0)
      fun loop f =
        if f >= tCount then ()
        else
          let
            val i0 = Vector.sub (idxs, 3 * f)
            val i1 = Vector.sub (idxs, 3 * f + 1)
            val i2 = Vector.sub (idxs, 3 * f + 2)
          in
            if i0 <> i1 andalso i1 <> i2 andalso i2 <> i0 then
              let
                val p0 = vertexPoint (pos, i0)
                val p1 = vertexPoint (pos, i1)
                val p2 = vertexPoint (pos, i2)
              in
                if Geom3d.triangleArea3 (p0, p1, p2) > areaEps then
                  DynArray.push (keep, f)
                else ()
              end
            else ();
            loop (f + 1)
          end
      val () = loop 0
    in
      if DynArray.length keep = tCount then m
      else filterTriangles (m, DynArray.toVector keep)
    end

  fun removeDuplicateFaces (m : Mesh.t) : Mesh.t =
    let
      val tCount = Mesh.triangleCount m
      val idxs = Mesh.indices m
      val seen : unit IntTripleTable.table = IntTripleTable.new (Int.max (16, tCount))
      val keep = DynArray.new (Int.max (16, tCount), 0)
      fun loop f =
        if f >= tCount then ()
        else
          let
            val i0 = Vector.sub (idxs, 3 * f)
            val i1 = Vector.sub (idxs, 3 * f + 1)
            val i2 = Vector.sub (idxs, 3 * f + 2)
            val k = sortTriple (i0, i1, i2)
          in
            if IntTripleTable.member (seen, k) then ()
            else (IntTripleTable.insert (seen, k, ()); DynArray.push (keep, f));
            loop (f + 1)
          end
      val () = loop 0
    in
      if DynArray.length keep = tCount then m
      else filterTriangles (m, DynArray.toVector keep)
    end

  fun removeUnreferencedVertices (m : Mesh.t) : Mesh.t =
    let
      val vCount = Mesh.vertexCount m
      val tCount = Mesh.triangleCount m
    in
      if vCount = 0 then m
      else if tCount = 0 then Mesh.withName (Mesh.empty, Mesh.name m)
      else
        let
          val idxs = Mesh.indices m
          val used = Array.array (vCount, false)
          val nIdx = Vector.length idxs
          fun mark i =
            if i >= nIdx then ()
            else (Array.update (used, Vector.sub (idxs, i), true); mark (i + 1))
          val () = mark 0
          val remap = Array.array (vCount, ~1)
          val origDyn = DynArray.new (vCount, 0)
          fun buildMap v =
            if v >= vCount then ()
            else
              (if Array.sub (used, v) then
                 (Array.update (remap, v, DynArray.length origDyn);
                  DynArray.push (origDyn, v))
               else ();
               buildMap (v + 1))
          val () = buildMap 0
          val newV = DynArray.length origDyn
        in
          if newV = vCount then m
          else
            let
              val origVec = DynArray.toVector origDyn
              val raw = Mesh.toRaw m
              fun gatherReal (stride, rv) =
                RealVector.tabulate (newV * stride, fn i =>
                  RealVector.sub (rv, Vector.sub (origVec, i div stride) * stride + i mod stride))
              fun gatherInt (stride, iv) =
                Vector.tabulate (newV * stride, fn i =>
                  Vector.sub (iv, Vector.sub (origVec, i div stride) * stride + i mod stride))
              val newIdxs = Vector.tabulate (nIdx, fn i => Array.sub (remap, Vector.sub (idxs, i)))
            in
              Mesh.fromRaw {
                name = #name raw,
                positions = gatherReal (3, #positions raw),
                indices = newIdxs,
                normals = Option.map (fn rv => gatherReal (3, rv)) (#normals raw),
                tangents = Option.map (fn rv => gatherReal (4, rv)) (#tangents raw),
                texcoords0 = Option.map (fn rv => gatherReal (2, rv)) (#texcoords0 raw),
                texcoords1 = Option.map (fn rv => gatherReal (2, rv)) (#texcoords1 raw),
                colors = Option.map (fn rv => gatherReal (4, rv)) (#colors raw),
                joints = Option.map (fn iv => gatherInt (4, iv)) (#joints raw),
                weights = Option.map (fn rv => gatherReal (4, rv)) (#weights raw),
                materialIds = #materialIds raw,
                morphTargets = Vector.map (fn mt => {
                  name = #name mt,
                  positionDeltas = gatherReal (3, #positionDeltas mt),
                  normalDeltas = Option.map (fn rv => gatherReal (3, rv)) (#normalDeltas mt),
                  tangentDeltas = Option.map (fn rv => gatherReal (3, rv)) (#tangentDeltas mt)
                }) (#morphTargets raw),
                customVertexAttrs = List.map (fn (k, attr) =>
                  case attr of
                    Mesh.CustomReal {components, data} =>
                      (k, Mesh.CustomReal {components = components, data = gatherReal (components, data)})
                  | Mesh.CustomInt {components, data} =>
                      (k, Mesh.CustomInt {components = components, data = gatherInt (components, data)}))
                  (#customVertexAttrs raw),
                customFaceAttrs = #customFaceAttrs raw
              }
            end
        end
    end

  (* ---- Vertex welding using Geom3dSpatial ---- *)

  fun pt3ExactKey (p : Geom3d.point3) : Word8Vector.vector =
    let
      val buf = Word8Array.array (24, 0w0)
      fun nz r = if Real.== (r, 0.0) then 0.0 else r
    in
      PackRealLittle.update (buf, 0, nz (#x p));
      PackRealLittle.update (buf, 1, nz (#y p));
      PackRealLittle.update (buf, 2, nz (#z p));
      Word8Array.vector buf
    end

  fun weldVertices {tolerance : real, preserveAttributes : bool} (m : Mesh.t) : Mesh.t =
    let
      val () =
        if not (Real.isFinite tolerance) orelse tolerance < 0.0 then
          MeshError.fail (MeshError.Degenerate, "REPAIR_WELD_TOL",
            "weldVertices tolerance must be finite and non-negative")
        else ()
      val vCount = Mesh.vertexCount m
    in
      if vCount <= 1 then m
      else
        let
          val raw = Mesh.toRaw m
          val pos = #positions raw

          fun realSliceMatch (rv : RealVector.vector, stride : int, i : int, j : int, eps : real) : bool =
            let
              val bi = i * stride
              val bj = j * stride
              fun loop k =
                if k >= stride then true
                else if Real.abs (RealVector.sub (rv, bi + k) - RealVector.sub (rv, bj + k)) <= eps then
                  loop (k + 1)
                else false
            in
              loop 0
            end

          fun intSliceMatch (iv : int vector, stride : int, i : int, j : int) : bool =
            let
              val bi = i * stride
              val bj = j * stride
              fun loop k =
                if k >= stride then true
                else if Vector.sub (iv, bi + k) = Vector.sub (iv, bj + k) then loop (k + 1)
                else false
            in
              loop 0
            end

          fun isZeroVec3 ({dx, dy, dz} : Geom3d.vec3) =
            Real.== (dx, 0.0) andalso Real.== (dy, 0.0) andalso Real.== (dz, 0.0)

          fun attrsMatch (i : int, j : int) : bool =
            if not preserveAttributes then true
            else
              let
                val eps = if Real.== (tolerance, 0.0) then 0.0 else 1.0e~5
                val okN =
                  case #normals raw of
                    NONE => true
                  | SOME ns =>
                      let
                        val nx1 = RealVector.sub (ns, 3 * i)
                        val ny1 = RealVector.sub (ns, 3 * i + 1)
                        val nz1 = RealVector.sub (ns, 3 * i + 2)
                        val nx2 = RealVector.sub (ns, 3 * j)
                        val ny2 = RealVector.sub (ns, 3 * j + 1)
                        val nz2 = RealVector.sub (ns, 3 * j + 2)
                      in
                        if Real.== (tolerance, 0.0) then
                          Real.== (nx1, nx2) andalso Real.== (ny1, ny2) andalso Real.== (nz1, nz2)
                        else
                          let
                            val u1 = Geom3d.normalize3 {dx = nx1, dy = ny1, dz = nz1}
                            val u2 = Geom3d.normalize3 {dx = nx2, dy = ny2, dz = nz2}
                            val z1 = isZeroVec3 u1
                            val z2 = isZeroVec3 u2
                          in
                            if z1 andalso z2 then true
                            else if z1 orelse z2 then false
                            else Geom3d.dot3 (u1, u2) >= 0.999
                          end
                      end
                val okT = case #tangents raw of NONE => true | SOME ts => realSliceMatch (ts, 4, i, j, eps)
                val okU0 = case #texcoords0 raw of NONE => true | SOME uvs => realSliceMatch (uvs, 2, i, j, eps)
                val okU1 = case #texcoords1 raw of NONE => true | SOME uvs => realSliceMatch (uvs, 2, i, j, eps)
                val okC = case #colors raw of NONE => true | SOME cs => realSliceMatch (cs, 4, i, j, eps)
                val okJ = case #joints raw of NONE => true | SOME js => intSliceMatch (js, 4, i, j)
                val okW = case #weights raw of NONE => true | SOME ws => realSliceMatch (ws, 4, i, j, eps)
              in
                okN andalso okT andalso okU0 andalso okU1 andalso okC andalso okJ andalso okW
              end

          val remap = Array.array (vCount, ~1)
          val clusters = DynArray.new (vCount, [0])

          val () =
            if Real.== (tolerance, 0.0) then
              (* Exact coordinate hashing: O(V) at any scale and translation. *)
              let
                val buckets : int list ref BytesTable.table = BytesTable.new (Int.max (16, vCount))
                fun insertV v =
                  if v < 0 then ()
                  else
                    let val key = pt3ExactKey (vertexPoint (pos, v))
                    in
                      (case BytesTable.find (buckets, key) of
                         NONE => BytesTable.insert (buckets, key, ref [v])
                       | SOME r => r := v :: (!r));
                      insertV (v - 1)
                    end
                val () = insertV (vCount - 1)
                fun buildExact i =
                  if i >= vCount then ()
                  else if Array.sub (remap, i) >= 0 then buildExact (i + 1)
                  else
                    let
                      val cid = DynArray.length clusters
                      val key = pt3ExactKey (vertexPoint (pos, i))
                      val cands =
                        case BytesTable.find (buckets, key) of
                          NONE => [i]
                        | SOME r => !r
                      fun gather ([], acc) = acc
                        | gather (j :: rest, acc) =
                            if Array.sub (remap, j) >= 0 then gather (rest, acc)
                            else if j = i orelse attrsMatch (i, j) then
                              (Array.update (remap, j, cid); gather (rest, j :: acc))
                            else gather (rest, acc)
                      val members = gather (cands, [])
                      val finalMembers =
                        if Array.sub (remap, i) < 0 then
                          (Array.update (remap, i, cid); i :: members)
                        else members
                    in
                      DynArray.push (clusters, finalMembers);
                      buildExact (i + 1)
                    end
              in
                buildExact 0
              end
            else
              let
                val (ox, oy, oz, span) =
                  case Mesh.bounds m of
                    Geom3d.EmptyBox3 => (0.0, 0.0, 0.0, 1.0)
                  | Geom3d.Box3 b =>
                      (#minX b, #minY b, #minZ b,
                       Real.max (#maxX b - #minX b,
                         Real.max (#maxY b - #minY b, #maxZ b - #minZ b)))
                val shiftedPts = Vector.tabulate (vCount, fn i =>
                  let val p = vertexPoint (pos, i)
                  in (i, {x = #x p - ox, y = #y p - oy, z = #z p - oz}) end)
                val cellSize =
                  if Real.isFinite span andalso span > 0.0 then
                    Real.max (tolerance, span / 1.0e5)
                  else tolerance
                val grid = Geom3dSpatial.buildCellGrid cellSize shiftedPts

                fun buildClusters i =
                  if i >= vCount then ()
                  else if Array.sub (remap, i) >= 0 then buildClusters (i + 1)
                  else
                    let
                      val cid = DynArray.length clusters
                      val pi = #2 (Vector.sub (shiftedPts, i))
                      val cands = Geom3dSpatial.queryRadius (grid, pi, tolerance)
                      fun gather ([], acc) = acc
                        | gather ((j, _) :: rest, acc) =
                            if Array.sub (remap, j) >= 0 then gather (rest, acc)
                            else if j = i orelse attrsMatch (i, j) then
                              (Array.update (remap, j, cid); gather (rest, j :: acc))
                            else gather (rest, acc)
                      val members = gather (cands, [])
                      val finalMembers =
                        if Array.sub (remap, i) < 0 then
                          (Array.update (remap, i, cid); i :: members)
                        else members
                    in
                      DynArray.push (clusters, finalMembers);
                      buildClusters (i + 1)
                    end
              in
                buildClusters 0
              end

          val newV = DynArray.length clusters
        in
          if newV = vCount then m
          else
            let
              val repArr = Array.tabulate (newV, fn cid =>
                List.foldl Int.min (vCount + 1) (DynArray.sub (clusters, cid)))
              val newPos = RealArray.array (3 * newV, 0.0)
              fun fillPos cid =
                if cid >= newV then ()
                else
                  let
                    val members = DynArray.sub (clusters, cid)
                    val rep = Array.sub (repArr, cid)
                    val x0 = RealVector.sub (pos, 3 * rep)
                    val y0 = RealVector.sub (pos, 3 * rep + 1)
                    val z0 = RealVector.sub (pos, 3 * rep + 2)
                    val k = Real.fromInt (List.length members)
                    val (dx, dy, dz) =
                      List.foldl (fn (vi, (ax, ay, az)) =>
                        (ax + (RealVector.sub (pos, 3 * vi) - x0),
                         ay + (RealVector.sub (pos, 3 * vi + 1) - y0),
                         az + (RealVector.sub (pos, 3 * vi + 2) - z0)))
                        (0.0, 0.0, 0.0) members
                  in
                    RealArray.update (newPos, 3 * cid, x0 + dx / k);
                    RealArray.update (newPos, 3 * cid + 1, y0 + dy / k);
                    RealArray.update (newPos, 3 * cid + 2, z0 + dz / k);
                    fillPos (cid + 1)
                  end
              val () = fillPos 0
              fun gatherReal (stride, rv) =
                RealVector.tabulate (newV * stride, fn i =>
                  RealVector.sub (rv, Array.sub (repArr, i div stride) * stride + i mod stride))
              fun gatherInt (stride, iv) =
                Vector.tabulate (newV * stride, fn i =>
                  Vector.sub (iv, Array.sub (repArr, i div stride) * stride + i mod stride))
              val newNormals =
                case #normals raw of
                  NONE => NONE
                | SOME ns =>
                    let
                      val arr = RealArray.array (3 * newV, 0.0)
                      fun fillN cid =
                        if cid >= newV then ()
                        else
                          let
                            val members = DynArray.sub (clusters, cid)
                            val (sx, sy, sz) =
                              List.foldl (fn (vi, (ax, ay, az)) =>
                                (ax + RealVector.sub (ns, 3 * vi),
                                 ay + RealVector.sub (ns, 3 * vi + 1),
                                 az + RealVector.sub (ns, 3 * vi + 2)))
                                (0.0, 0.0, 0.0) members
                            val n = Geom3d.normalize3 {dx = sx, dy = sy, dz = sz}
                          in
                            RealArray.update (arr, 3 * cid, #dx n);
                            RealArray.update (arr, 3 * cid + 1, #dy n);
                            RealArray.update (arr, 3 * cid + 2, #dz n);
                            fillN (cid + 1)
                          end
                    in
                      fillN 0;
                      SOME (RealArray.vector arr)
                    end
              val oldIdxs = #indices raw
              val newIdxs = Vector.tabulate (Vector.length oldIdxs, fn i =>
                Array.sub (remap, Vector.sub (oldIdxs, i)))
            in
              Mesh.fromRaw {
                name = #name raw,
                positions = RealArray.vector newPos,
                indices = newIdxs,
                normals = newNormals,
                tangents = Option.map (fn rv => gatherReal (4, rv)) (#tangents raw),
                texcoords0 = Option.map (fn rv => gatherReal (2, rv)) (#texcoords0 raw),
                texcoords1 = Option.map (fn rv => gatherReal (2, rv)) (#texcoords1 raw),
                colors = Option.map (fn rv => gatherReal (4, rv)) (#colors raw),
                joints = Option.map (fn iv => gatherInt (4, iv)) (#joints raw),
                weights = Option.map (fn rv => gatherReal (4, rv)) (#weights raw),
                materialIds = #materialIds raw,
                morphTargets = Vector.map (fn mt => {
                  name = #name mt,
                  positionDeltas = gatherReal (3, #positionDeltas mt),
                  normalDeltas = Option.map (fn rv => gatherReal (3, rv)) (#normalDeltas mt),
                  tangentDeltas = Option.map (fn rv => gatherReal (3, rv)) (#tangentDeltas mt)
                }) (#morphTargets raw),
                customVertexAttrs = List.map (fn (k, attr) =>
                  case attr of
                    Mesh.CustomReal {components, data} =>
                      (k, Mesh.CustomReal {components = components, data = gatherReal (components, data)})
                  | Mesh.CustomInt {components, data} =>
                      (k, Mesh.CustomInt {components = components, data = gatherInt (components, data)}))
                  (#customVertexAttrs raw),
                customFaceAttrs = #customFaceAttrs raw
              }
            end
        end
    end

  (* ---- Connected components ---- *)

  fun splitConnectedComponents (m : Mesh.t) : Mesh.t list =
    let
      val tCount = Mesh.triangleCount m
    in
      if tCount = 0 then []
      else
        let
          val idxs = Mesh.indices m
          val edgeTris : int list ref IntPairTable.table = IntPairTable.new (Int.max (16, 3 * tCount))
          fun addE (a, b, f) =
            if a = b then ()
            else
              let val k = orderedPair (a, b)
              in
                case IntPairTable.find (edgeTris, k) of
                  NONE => IntPairTable.insert (edgeTris, k, ref [f])
                | SOME r => r := f :: !r
              end
          fun gather f =
            if f >= tCount then ()
            else
              let
                val a = Vector.sub (idxs, 3 * f)
                val b = Vector.sub (idxs, 3 * f + 1)
                val c = Vector.sub (idxs, 3 * f + 2)
              in
                addE (a, b, f); addE (b, c, f); addE (c, a, f);
                gather (f + 1)
              end
          val () = gather 0

          val visited = Array.array (tCount, false)
          val bfsQ = Array.array (tCount, 0)
          fun collectComps (f, acc) =
            if f >= tCount then acc
            else if Array.sub (visited, f) then collectComps (f + 1, acc)
            else
              let
                val () = Array.update (visited, f, true)
                val () = Array.update (bfsQ, 0, f)
                fun bfs (hdIdx, tlIdx) =
                  if hdIdx >= tlIdx then tlIdx
                  else
                    let
                      val cur = Array.sub (bfsQ, hdIdx)
                      val a = Vector.sub (idxs, 3 * cur)
                      val b = Vector.sub (idxs, 3 * cur + 1)
                      val c = Vector.sub (idxs, 3 * cur + 2)
                      fun pushNbs (x, y, tl) =
                        if x = y then tl
                        else
                          case IntPairTable.find (edgeTris, orderedPair (x, y)) of
                            NONE => tl
                          | SOME r =>
                              List.foldl (fn (nb, tAcc) =>
                                if Array.sub (visited, nb) then tAcc
                                else (Array.update (visited, nb, true);
                                      Array.update (bfsQ, tAcc, nb);
                                      tAcc + 1)) tl (!r)
                      val tl1 = pushNbs (a, b, tlIdx)
                      val tl2 = pushNbs (b, c, tl1)
                      val tl3 = pushNbs (c, a, tl2)
                    in
                      bfs (hdIdx + 1, tl3)
                    end
                val compLen = bfs (0, 1)
                val trisList = List.tabulate (compLen, fn i => Array.sub (bfsQ, i))
                val sortedTris = Vector.fromList (ListSort.sort Int.compare trisList)
              in
                collectComps (f + 1, (compLen, Vector.sub (sortedTris, 0), sortedTris) :: acc)
              end
          val comps = collectComps (0, [])
          val ordered =
            ListSort.sort (fn ((n1, f1, _), (n2, f2, _)) =>
              case Int.compare (n2, n1) of
                EQUAL => Int.compare (f1, f2)
              | c => c) comps
        in
          List.map (fn (_, _, tris) => Mesh.extractSubmesh (m, tris)) ordered
        end
    end

  fun keepLargestComponent (m : Mesh.t) : Mesh.t =
    case splitConnectedComponents m of
      [] => Mesh.withName (Mesh.empty, Mesh.name m)
    | c :: _ => c

  (* ---- Winding orientation repair ---- *)

  fun fixWinding {orientOutward : bool} (m : Mesh.t) : Mesh.t =
    let
      val tCount = Mesh.triangleCount m
      val vCount = Mesh.vertexCount m
    in
      if tCount = 0 then m
      else
        let
          val pos = Mesh.positions m
          val idxs = Mesh.indices m
          (* Build undirected edge -> list of (triIdx, dir) *)
          val edgeTris : (int * int) list ref IntPairTable.table =
            IntPairTable.new (Int.max (16, 3 * tCount))
          fun addE (a, b, f) =
            if a = b then ()
            else
              let
                val (u, v, dir) = if a < b then (a, b, 1) else (b, a, ~1)
              in
                case IntPairTable.find (edgeTris, (u, v)) of
                  NONE => IntPairTable.insert (edgeTris, (u, v), ref [(f, dir)])
                | SOME r => r := (f, dir) :: !r
              end
          fun gather f =
            if f >= tCount then ()
            else
              let
                val a = Vector.sub (idxs, 3 * f)
                val b = Vector.sub (idxs, 3 * f + 1)
                val c = Vector.sub (idxs, 3 * f + 2)
              in
                addE (a, b, f); addE (b, c, f); addE (c, a, f);
                gather (f + 1)
              end
          val () = gather 0

          val visited = Array.array (tCount, false)
          val flip = Array.array (tCount, false)
          val bfsQ = Array.array (tCount, 0)

          fun orientComps seed =
            if seed >= tCount then ()
            else if Array.sub (visited, seed) then orientComps (seed + 1)
            else
              let
                val () = Array.update (visited, seed, true)
                val () = Array.update (flip, seed, false)
                val () = Array.update (bfsQ, 0, seed)
                fun bfs (hdIdx, tlIdx, nFlip) =
                  if hdIdx >= tlIdx then (tlIdx, nFlip)
                  else
                    let
                      val cur = Array.sub (bfsQ, hdIdx)
                      val curFl = Array.sub (flip, cur)
                      val a = Vector.sub (idxs, 3 * cur)
                      val b = Vector.sub (idxs, 3 * cur + 1)
                      val c = Vector.sub (idxs, 3 * cur + 2)
                      fun stepEdge (x, y, tl, nf) =
                        if x = y then (tl, nf)
                        else
                          let
                            val (u, v, d1) = if x < y then (x, y, 1) else (y, x, ~1)
                          in
                            case IntPairTable.find (edgeTris, (u, v)) of
                              NONE => (tl, nf)
                            | SOME r =>
                                (* Only propagate cleanly across manifold (2-face) edges first *)
                                let val items = !r
                                in
                                  if List.length items = 2 then
                                    List.foldl (fn ((nb, d2), (tAcc, fAcc)) =>
                                      if Array.sub (visited, nb) then (tAcc, fAcc)
                                      else
                                        let
                                          val wantFlip = if d1 = d2 then not curFl else curFl
                                        in
                                          Array.update (visited, nb, true);
                                          Array.update (flip, nb, wantFlip);
                                          Array.update (bfsQ, tAcc, nb);
                                          (tAcc + 1, if wantFlip then fAcc + 1 else fAcc)
                                        end) (tl, nf) items
                                  else (tl, nf)
                                end
                          end
                      val (tl1, nf1) = stepEdge (a, b, tlIdx, nFlip)
                      val (tl2, nf2) = stepEdge (b, c, tl1, nf1)
                      val (tl3, nf3) = stepEdge (c, a, tl2, nf2)
                    in
                      bfs (hdIdx + 1, tl3, nf3)
                    end
                val (compSize, nFlipped) = bfs (0, 1, 0)
                val shouldInvert =
                  if not orientOutward then nFlipped > compSize - nFlipped
                  else
                    let
                      (* Compute scale-normalized signed volume shifted to component anchor *)
                      val pAnchor = vertexPoint (pos, Vector.sub (idxs, 3 * Array.sub (bfsQ, 0)))
                      val (sx, sy, sz) =
                        let
                          val a0x = #x pAnchor val a0y = #y pAnchor val a0z = #z pAnchor
                          fun sumC (i, ax, ay, az) =
                            if i >= compSize then
                              let val k = 3.0 * Real.fromInt compSize
                              in (a0x + ax / k, a0y + ay / k, a0z + az / k) end
                            else
                              let
                                val f = Array.sub (bfsQ, i)
                                val p0 = vertexPoint (pos, Vector.sub (idxs, 3 * f))
                                val p1 = vertexPoint (pos, Vector.sub (idxs, 3 * f + 1))
                                val p2 = vertexPoint (pos, Vector.sub (idxs, 3 * f + 2))
                              in
                                sumC (i + 1,
                                  ax + (#x p0 - a0x) + (#x p1 - a0x) + (#x p2 - a0x),
                                  ay + (#y p0 - a0y) + (#y p1 - a0y) + (#y p2 - a0y),
                                  az + (#z p0 - a0z) + (#z p1 - a0z) + (#z p2 - a0z))
                              end
                        in
                          sumC (0, 0.0, 0.0, 0.0)
                        end
                      fun findCompScale (i, m) =
                        if i >= compSize then m
                        else
                          let
                            val f = Array.sub (bfsQ, i)
                            fun updP (vi, acc) =
                              let val p = vertexPoint (pos, vi)
                              in
                                Real.max (acc,
                                  Real.max (Real.abs (#x p - sx),
                                    Real.max (Real.abs (#y p - sy), Real.abs (#z p - sz))))
                              end
                            val m1 = updP (Vector.sub (idxs, 3 * f), m)
                            val m2 = updP (Vector.sub (idxs, 3 * f + 1), m1)
                            val m3 = updP (Vector.sub (idxs, 3 * f + 2), m2)
                          in
                            findCompScale (i + 1, m3)
                          end
                      val compScale = findCompScale (0, 0.0)
                      val invS = if compScale > 0.0 then 1.0 / compScale else 0.0
                      val useInv = Real.isFinite invS andalso invS > 0.0
                      fun nc (c, s) = if useInv then (c - s) * invS else (c - s) / compScale
                      fun sumVol (i, acc6) =
                        if i >= compSize then acc6 / 6.0
                        else
                          let
                            val f = Array.sub (bfsQ, i)
                            val i0 = Vector.sub (idxs, 3 * f)
                            val (i1, i2) =
                              if Array.sub (flip, f) then
                                (Vector.sub (idxs, 3 * f + 2), Vector.sub (idxs, 3 * f + 1))
                              else
                                (Vector.sub (idxs, 3 * f + 1), Vector.sub (idxs, 3 * f + 2))
                            val p0 = vertexPoint (pos, i0)
                            val p1 = vertexPoint (pos, i1)
                            val p2 = vertexPoint (pos, i2)
                            val ax0 = nc (#x p0, sx) val ay0 = nc (#y p0, sy) val az0 = nc (#z p0, sz)
                            val ax1 = nc (#x p1, sx) val ay1 = nc (#y p1, sy) val az1 = nc (#z p1, sz)
                            val ax2 = nc (#x p2, sx) val ay2 = nc (#y p2, sy) val az2 = nc (#z p2, sz)
                            val d = ax0 * (ay1 * az2 - az1 * ay2)
                                  + ay0 * (az1 * ax2 - ax1 * az2)
                                  + az0 * (ax1 * ay2 - ay1 * ax2)
                          in
                            sumVol (i + 1, acc6 + d)
                          end
                      val compVolNorm =
                        if compScale <= 0.0 orelse not (Real.isFinite compScale) then 0.0
                        else sumVol (0, 0.0)
                    in
                      if compVolNorm < ~1.0e~15 then true
                      else if compVolNorm > 1.0e~15 then false
                      else nFlipped > compSize - nFlipped
                    end
                val () =
                  if shouldInvert then
                    let
                      fun inv i =
                        if i >= compSize then ()
                        else
                          let val f = Array.sub (bfsQ, i)
                          in Array.update (flip, f, not (Array.sub (flip, f))); inv (i + 1) end
                    in
                      inv 0
                    end
                  else ()
              in
                orientComps (seed + 1)
              end
          val () = orientComps 0

          val anyFlipped =
            let
              fun chk f =
                if f >= tCount then false
                else if Array.sub (flip, f) then true
                else chk (f + 1)
            in
              chk 0
            end
        in
          if not anyFlipped then m
          else
            let
              val newIdxs = Array.array (3 * tCount, 0)
              val vertFlipCnt = Array.array (vCount, 0)
              val vertTotCnt = Array.array (vCount, 0)
              fun writeTris f =
                if f >= tCount then ()
                else
                  let
                    val i0 = Vector.sub (idxs, 3 * f)
                    val i1 = Vector.sub (idxs, 3 * f + 1)
                    val i2 = Vector.sub (idxs, 3 * f + 2)
                    val fl = Array.sub (flip, f)
                  in
                    Array.update (newIdxs, 3 * f, i0);
                    if fl then
                      (Array.update (newIdxs, 3 * f + 1, i2);
                       Array.update (newIdxs, 3 * f + 2, i1);
                       Array.update (vertFlipCnt, i0, Array.sub (vertFlipCnt, i0) + 1);
                       Array.update (vertFlipCnt, i1, Array.sub (vertFlipCnt, i1) + 1);
                       Array.update (vertFlipCnt, i2, Array.sub (vertFlipCnt, i2) + 1))
                    else
                      (Array.update (newIdxs, 3 * f + 1, i1);
                       Array.update (newIdxs, 3 * f + 2, i2));
                    Array.update (vertTotCnt, i0, Array.sub (vertTotCnt, i0) + 1);
                    Array.update (vertTotCnt, i1, Array.sub (vertTotCnt, i1) + 1);
                    Array.update (vertTotCnt, i2, Array.sub (vertTotCnt, i2) + 1);
                    writeTris (f + 1)
                  end
              val () = writeTris 0
              val raw = Mesh.toRaw m
              val newNormals =
                case #normals raw of
                  NONE => NONE
                | SOME ns =>
                    let
                      val arr = RealArray.array (3 * vCount, 0.0)
                      fun upd v =
                        if v >= vCount then ()
                        else
                          let
                            val s = if Array.sub (vertTotCnt, v) > 0
                                       andalso Array.sub (vertFlipCnt, v) = Array.sub (vertTotCnt, v)
                                    then ~1.0 else 1.0
                          in
                            RealArray.update (arr, 3 * v, s * RealVector.sub (ns, 3 * v));
                            RealArray.update (arr, 3 * v + 1, s * RealVector.sub (ns, 3 * v + 1));
                            RealArray.update (arr, 3 * v + 2, s * RealVector.sub (ns, 3 * v + 2));
                            upd (v + 1)
                          end
                    in
                      upd 0;
                      SOME (RealArray.vector arr)
                    end
              val newTangents =
                case #tangents raw of
                  NONE => NONE
                | SOME ts =>
                    let
                      val arr = RealArray.array (4 * vCount, 0.0)
                      fun upd v =
                        if v >= vCount then ()
                        else
                          let
                            val s = if Array.sub (vertTotCnt, v) > 0
                                       andalso Array.sub (vertFlipCnt, v) = Array.sub (vertTotCnt, v)
                                    then ~1.0 else 1.0
                          in
                            RealArray.update (arr, 4 * v, RealVector.sub (ts, 4 * v));
                            RealArray.update (arr, 4 * v + 1, RealVector.sub (ts, 4 * v + 1));
                            RealArray.update (arr, 4 * v + 2, RealVector.sub (ts, 4 * v + 2));
                            RealArray.update (arr, 4 * v + 3, s * RealVector.sub (ts, 4 * v + 3));
                            upd (v + 1)
                          end
                    in
                      upd 0;
                      SOME (RealArray.vector arr)
                    end
            in
              Mesh.fromRaw {
                name = #name raw,
                positions = #positions raw,
                indices = Array.vector newIdxs,
                normals = newNormals,
                tangents = newTangents,
                texcoords0 = #texcoords0 raw,
                texcoords1 = #texcoords1 raw,
                colors = #colors raw,
                joints = #joints raw,
                weights = #weights raw,
                materialIds = #materialIds raw,
                morphTargets = #morphTargets raw,
                customVertexAttrs = #customVertexAttrs raw,
                customFaceAttrs = #customFaceAttrs raw
              }
            end
        end
    end

  (* ---- Liepa (2003) minimum-dihedral hole filling + optional fairing ---- *)

  fun triUnitNormal (a : Geom3d.point3, b : Geom3d.point3, c : Geom3d.point3) : Geom3d.vec3 =
    let
      val e1 = Geom3d.normalize3 (Geom3d.diff3 (b, a))
      val e2 = Geom3d.normalize3 (Geom3d.diff3 (c, a))
    in
      Geom3d.normalize3 (Geom3d.cross3 (e1, e2))
    end

  fun dihedralPenalty (n1 : Geom3d.vec3, n2 : Geom3d.vec3) : real =
    if Real.== (Geom3d.normSq3 n1, 0.0) orelse Real.== (Geom3d.normSq3 n2, 0.0) then 10.0
    else Geom3d.angle3 (n1, n2)

  fun fillHoles {maxHoleEdges : int, fair : bool} (m : Mesh.t) : Mesh.t =
    let
      val tCount = Mesh.triangleCount m
      val vCount = Mesh.vertexCount m
    in
      if tCount = 0 orelse maxHoleEdges < 3 then m
      else
        let
          val pos = Mesh.positions m
          val idxs = Mesh.indices m

          (* Build undirected edge -> list of (triIdx, dir, oppVert) *)
          val edgeMap : {
            id : int,
            u : int,
            v : int,
            tris : (int * int * int) list ref
          } IntPairTable.table = IntPairTable.new (Int.max (16, 3 * tCount))
          val edgesDyn = DynArray.new (Int.max (16, 3 * tCount), {id = 0, u = 0, v = 0, tris = ref []})

          fun addCorner (f, a, b, opp) =
            if a = b then ()
            else
              let
                val (u, v, dir) = if a < b then (a, b, 1) else (b, a, ~1)
              in
                case IntPairTable.find (edgeMap, (u, v)) of
                  NONE =>
                    let
                      val eid = DynArray.length edgesDyn
                      val r = {id = eid, u = u, v = v, tris = ref [(f, dir, opp)]}
                    in
                      IntPairTable.insert (edgeMap, (u, v), r);
                      DynArray.push (edgesDyn, r)
                    end
                | SOME r => #tris r := (f, dir, opp) :: !(#tris r)
              end
          fun gatherT f =
            if f >= tCount then ()
            else
              let
                val i0 = Vector.sub (idxs, 3 * f)
                val i1 = Vector.sub (idxs, 3 * f + 1)
                val i2 = Vector.sub (idxs, 3 * f + 2)
              in
                addCorner (f, i0, i1, i2);
                addCorner (f, i1, i2, i0);
                addCorner (f, i2, i0, i1);
                gatherT (f + 1)
              end
          val () = gatherT 0

          val eCount = DynArray.length edgesDyn
          (* Boundary outgoing edges: (edgeId, dstVert, adjFaceNormal) *)
          val bndOut = Array.array (vCount, [] : (int * int * Geom3d.vec3) list)
          val bndEdges = DynArray.new (32, (0, 0, 0, Geom3d.zeroVec3))
          fun collectBnd e =
            if e >= eCount then ()
            else
              let
                val recE = DynArray.sub (edgesDyn, e)
              in
                case !(#tris recE) of
                  [(_, dir, opp)] =>
                    let
                      val (u0, v0) = if dir > 0 then (#u recE, #v recE) else (#v recE, #u recE)
                      val (bSrc, bDst) = (v0, u0)
                      val nAdj = triUnitNormal (vertexPoint (pos, u0), vertexPoint (pos, v0), vertexPoint (pos, opp))
                    in
                      Array.update (bndOut, bSrc, (e, bDst, nAdj) :: Array.sub (bndOut, bSrc));
                      DynArray.push (bndEdges, (e, bSrc, bDst, nAdj))
                    end
                | _ => ();
                collectBnd (e + 1)
              end
          val () = collectBnd 0
        in
          if DynArray.length bndEdges = 0 then m
          else
            let
              fun sortBnd v =
                Array.update (bndOut, v,
                  ListSort.sort (fn ((e1, _, _), (e2, _, _)) => Int.compare (e1, e2)) (Array.sub (bndOut, v)))
              val () =
                let fun s v = if v >= vCount then () else (sortBnd v; s (v + 1))
                in s 0 end

              val usedBnd = Array.array (eCount, false)
              val loopsDyn = DynArray.new (8, ([] : (int * Geom3d.vec3) list))

              fun traceAll i =
                if i >= DynArray.length bndEdges then ()
                else
                  let
                    val (e0, startV, nextV, n0) = DynArray.sub (bndEdges, i)
                  in
                    if Array.sub (usedBnd, e0) then traceAll (i + 1)
                    else
                      let
                        val () = Array.update (usedBnd, e0, true)
                        (* Always trace the full connected boundary cycle so oversized loops
                           mark all their edges visited instead of leaving partial stubs. *)
                        fun walk (curV, len, acc) =
                          if curV = startV then SOME (len, List.rev acc)
                          else
                            case List.find (fn (eid, _, _) => not (Array.sub (usedBnd, eid))) (Array.sub (bndOut, curV)) of
                              NONE => NONE
                            | SOME (eid, dstV, nAdj) =>
                                (Array.update (usedBnd, eid, true);
                                 walk (dstV, len + 1,
                                   if len < maxHoleEdges then (curV, nAdj) :: acc else acc))
                      in
                        (case walk (nextV, 1, [(startV, n0)]) of
                           NONE => ()
                         | SOME (len, lp) =>
                             if len >= 3 andalso len <= maxHoleEdges then
                               DynArray.push (loopsDyn, lp)
                             else ());
                        traceAll (i + 1)
                      end
                  end
              val () = traceAll 0

              val numLoops = DynArray.length loopsDyn
            in
              if numLoops = 0 then m
              else
                let
                  val extraPosDyn = DynArray.new (64, 0.0)
                  val fillTrisDyn = DynArray.new (128, (0, 0, 0))
                  val newVertOrigin = DynArray.new (32, (0, 0, 0.0, 0.0, 0.0)) (* unused; track new verts directly *)
                  val _ = newVertOrigin

                  fun getPtGlobal v =
                    if v < vCount then vertexPoint (pos, v)
                    else
                      let val off = 3 * (v - vCount)
                      in {
                        x = DynArray.sub (extraPosDyn, off),
                        y = DynArray.sub (extraPosDyn, off + 1),
                        z = DynArray.sub (extraPosDyn, off + 2)
                      }
                      end

                  fun allocNewPt (p : Geom3d.point3) : int =
                    let val id = vCount + (DynArray.length extraPosDyn div 3)
                    in
                      DynArray.push (extraPosDyn, #x p);
                      DynArray.push (extraPosDyn, #y p);
                      DynArray.push (extraPosDyn, #z p);
                      id
                    end

                  (* Build vertex 1-ring of original mesh for biharmonic fairing boundary conditions *)
                  val origNbs = Array.array (vCount, [] : int list)
                  val () =
                    if not fair then ()
                    else
                      let
                        fun addNb (u, v) =
                          let val cur = Array.sub (origNbs, u)
                          in if List.exists (fn x => x = v) cur then () else Array.update (origNbs, u, v :: cur) end
                        fun scanF f =
                          if f >= tCount then ()
                          else
                            let
                              val a = Vector.sub (idxs, 3 * f)
                              val b = Vector.sub (idxs, 3 * f + 1)
                              val c = Vector.sub (idxs, 3 * f + 2)
                            in
                              addNb (a, b); addNb (a, c);
                              addNb (b, a); addNb (b, c);
                              addNb (c, a); addNb (c, b);
                              scanF (f + 1)
                            end
                      in
                        scanF 0
                      end

                  fun triangulateLoop (lp : (int * Geom3d.vec3) list) : (int * int * int) list =
                    let
                      val n = List.length lp
                      val loopV = Vector.fromList (List.map #1 lp)
                      val adjN = Vector.fromList (List.map #2 lp)
                      val loopP = Vector.tabulate (n, fn i => vertexPoint (pos, Vector.sub (loopV, i)))
                    in
                      if n = 3 then
                        [(Vector.sub (loopV, 0), Vector.sub (loopV, 1), Vector.sub (loopV, 2))]
                      else
                        let
                          val dpAngle = Array.array (n * n, 0.0)
                          val dpArea = Array.array (n * n, 0.0)
                          val lambda = Array.array (n * n, ~1)
                          fun idx (i, j) = i * n + j
                          fun spanNormal (i, j) =
                            if j = i + 1 then Vector.sub (adjN, i)
                            else
                              let val m = Array.sub (lambda, idx (i, j))
                              in triUnitNormal (Vector.sub (loopP, i), Vector.sub (loopP, m), Vector.sub (loopP, j)) end

                          fun fillSpan d =
                            if d >= n then ()
                            else
                              let
                                fun fillI i =
                                  if i + d >= n then ()
                                  else
                                    let
                                      val j = i + d
                                      val pi = Vector.sub (loopP, i)
                                      val pj = Vector.sub (loopP, j)
                                      fun tryK (k, bestAng, bestArea, bestK) =
                                        if k >= j then (bestAng, bestArea, bestK)
                                        else
                                          let
                                            val pk = Vector.sub (loopP, k)
                                            val vi = Vector.sub (loopV, i)
                                            val vk = Vector.sub (loopV, k)
                                            val vj = Vector.sub (loopV, j)
                                            val nTri = triUnitNormal (pi, pk, pj)
                                            val areaTri = Geom3d.triangleArea3 (pi, pk, pj)
                                            val dihL = dihedralPenalty (nTri, spanNormal (i, k))
                                            val dihR = dihedralPenalty (nTri, spanNormal (k, j))
                                            val dihRoot =
                                              if i = 0 andalso j = n - 1 then
                                                dihedralPenalty (nTri, Vector.sub (adjN, n - 1))
                                              else 0.0
                                            val chordPenL =
                                              if k > i + 1 andalso IntPairTable.member (edgeMap, orderedPair (vi, vk))
                                              then 1000.0 else 0.0
                                            val chordPenR =
                                              if j > k + 1 andalso IntPairTable.member (edgeMap, orderedPair (vk, vj))
                                              then 1000.0 else 0.0
                                            val ang =
                                              Real.max (Array.sub (dpAngle, idx (i, k)),
                                                Real.max (Array.sub (dpAngle, idx (k, j)),
                                                  Real.max (dihL, Real.max (dihR, dihRoot))))
                                              + chordPenL + chordPenR
                                            val area =
                                              Array.sub (dpArea, idx (i, k))
                                              + Array.sub (dpArea, idx (k, j))
                                              + areaTri
                                            val better =
                                              bestK < 0
                                              orelse ang < bestAng - 1.0e~12
                                              orelse (Real.abs (ang - bestAng) <= 1.0e~12 andalso area < bestArea)
                                          in
                                            if better then tryK (k + 1, ang, area, k)
                                            else tryK (k + 1, bestAng, bestArea, bestK)
                                          end
                                      val (ba, barea, bk) = tryK (i + 1, Real.posInf, Real.posInf, ~1)
                                    in
                                      Array.update (dpAngle, idx (i, j), ba);
                                      Array.update (dpArea, idx (i, j), barea);
                                      Array.update (lambda, idx (i, j), bk);
                                      fillI (i + 1)
                                    end
                              in
                                fillI 0;
                                fillSpan (d + 1)
                              end
                          val () = fillSpan 2

                          fun extract (i, j, acc) =
                            if j - i <= 1 then acc
                            else
                              let
                                val k = Array.sub (lambda, idx (i, j))
                                val tri = (Vector.sub (loopV, i), Vector.sub (loopV, k), Vector.sub (loopV, j))
                                val acc1 = extract (i, k, acc)
                                val acc2 = extract (k, j, acc1)
                              in
                                tri :: acc2
                              end
                        in
                          extract (0, n - 1, [])
                        end
                    end

                  fun refineAndFairPatch (lp : (int * Geom3d.vec3) list, baseTris : (int * int * int) list) =
                    let
                      val n = List.length lp
                    in
                      if not fair orelse n <= 3 then
                        List.app (fn t => DynArray.push (fillTrisDyn, t)) baseTris
                      else
                        let
                          val loopVerts = List.map #1 lp
                          val loopVec = Vector.fromList loopVerts
                          fun loopLen (i, acc) =
                            if i >= n then acc / Real.fromInt n
                            else
                              let
                                val u = Vector.sub (loopVec, i)
                                val v = Vector.sub (loopVec, (i + 1) mod n)
                              in
                                loopLen (i + 1, acc + Geom3d.dist3 (getPtGlobal u, getPtGlobal v))
                              end
                          val meanLen = loopLen (0, 0.0)
                          val maxLen = 1.35 * meanLen

                          (* Patch triangle list as array/dynarray; only split internal edges *)
                          val patchTris = DynArray.fromList baseTris
                          val patchIntVerts = DynArray.new (16, 0)

                          fun buildInternalEdge (tris : (int * int * int) DynArray.t) =
                            let
                              val m = DynArray.length tris
                              val eMap : (int * int * int) list ref IntPairTable.table = IntPairTable.new (Int.max (16, 3 * m))
                              val keys = DynArray.new (3 * m, (0, 0))
                              fun add (f, a, b, opp) =
                                let val k = orderedPair (a, b)
                                in
                                  case IntPairTable.find (eMap, k) of
                                    NONE =>
                                      (IntPairTable.insert (eMap, k, ref [(f, a, opp)]);
                                       DynArray.push (keys, k))
                                  | SOME r => r := (f, a, opp) :: !r
                                end
                              fun scan f =
                                if f >= m then ()
                                else
                                  let val (a, b, c) = DynArray.sub (tris, f)
                                  in add (f, a, b, c); add (f, b, c, a); add (f, c, a, b); scan (f + 1) end
                              val () = scan 0
                            in
                              (eMap, keys)
                            end

                          fun splitPass round =
                            if round >= 2 then ()
                            else
                              let
                                val (eMap, keys) = buildInternalEdge patchTris
                                val nKeys = DynArray.length keys
                                (* Find longest internal edge exceeding threshold, or split first internal edge on round 0 *)
                                fun findSplit (i, best) =
                                  if i >= nKeys then best
                                  else
                                    let
                                      val k as (u, v) = DynArray.sub (keys, i)
                                      val items = !(IntPairTable.lookup (eMap, k))
                                    in
                                      if List.length items = 2 then
                                        let
                                          val len = Geom3d.dist3 (getPtGlobal u, getPtGlobal v)
                                          val eligible = len > maxLen orelse (round = 0 andalso DynArray.length patchIntVerts = 0)
                                        in
                                          if eligible then
                                            case best of
                                              NONE => findSplit (i + 1, SOME (len, u, v, items))
                                            | SOME (bl, _, _, _) =>
                                                if len > bl then findSplit (i + 1, SOME (len, u, v, items))
                                                else findSplit (i + 1, best)
                                          else findSplit (i + 1, best)
                                        end
                                      else findSplit (i + 1, best)
                                    end
                              in
                                case findSplit (0, NONE) of
                                  NONE => ()
                                | SOME (_, u, v, [(f1, a1, opp1), (f2, a2, opp2)]) =>
                                    let
                                      val pu = getPtGlobal u
                                      val pv = getPtGlobal v
                                      val mid = Geom3d.lerp3 (pu, pv, 0.5)
                                      val mv = allocNewPt mid
                                      val () = DynArray.push (patchIntVerts, mv)
                                      val (b1) = if a1 = u then v else u
                                      val (b2) = if a2 = u then v else u
                                      (* f1 has oriented edge a1 -> b1 -> opp1 *)
                                      val t1a = (a1, mv, opp1)
                                      val t1b = (mv, b1, opp1)
                                      (* f2 has oriented edge a2 -> b2 -> opp2 *)
                                      val t2a = (a2, mv, opp2)
                                      val t2b = (mv, b2, opp2)
                                    in
                                      DynArray.update (patchTris, f1, t1a);
                                      DynArray.update (patchTris, f2, t2a);
                                      DynArray.push (patchTris, t1b);
                                      DynArray.push (patchTris, t2b);
                                      splitPass (round + 1)
                                    end
                                | SOME _ => ()
                              end
                          val () = splitPass 0

                          val nInt = DynArray.length patchIntVerts
                        in
                          if nInt = 0 then
                            DynArray.app (fn t => DynArray.push (fillTrisDyn, t)) patchTris
                          else
                            let
                              (* Compact local vertex indexing so fairing is O(holeSize) per hole *)
                              val allPatchGlobal = loopVerts @ DynArray.toList patchIntVerts
                              val gToL : int IntTable.table = IntTable.new (Int.max (16, 4 * n))
                              val lToG = DynArray.new (Int.max (16, 4 * n), 0)
                              fun internV gv =
                                case IntTable.find (gToL, gv) of
                                  SOME lv => lv
                                | NONE =>
                                    let val lv = DynArray.length lToG
                                    in
                                      IntTable.insert (gToL, gv, lv);
                                      DynArray.push (lToG, gv);
                                      lv
                                    end
                              val allPatchLocal = List.map internV allPatchGlobal
                              val intLocal = Vector.tabulate (nInt, fn i => internV (DynArray.sub (patchIntVerts, i)))
                              val () =
                                List.app (fn b =>
                                  List.app (fn nb => ignore (internV nb)) (Array.sub (origNbs, b))) loopVerts
                              val localN = DynArray.length lToG
                              val patchNbs = Array.array (localN, [] : int list)
                              fun addPNb (lu, lv) =
                                let val cur = Array.sub (patchNbs, lu)
                                in if List.exists (fn x => x = lv) cur then () else Array.update (patchNbs, lu, lv :: cur) end
                              val () = DynArray.app (fn (a, b, c) =>
                                let
                                  val la = internV a
                                  val lb = internV b
                                  val lc = internV c
                                in
                                  addPNb (la, lb); addPNb (la, lc);
                                  addPNb (lb, la); addPNb (lb, lc);
                                  addPNb (lc, la); addPNb (lc, lb)
                                end) patchTris
                              val () =
                                List.app (fn b =>
                                  let val lb = internV b
                                  in List.app (fn nb => addPNb (lb, internV nb)) (Array.sub (origNbs, b)) end) loopVerts

                              (* Current mutable positions for biharmonic fairing *)
                              val curPos = Array.tabulate (localN, fn lv => getPtGlobal (DynArray.sub (lToG, lv)))
                              val lapVec = Array.array (localN, Geom3d.zeroVec3)
                              val bboxScale = Real.max (Real.minNormalPos, meanLen * Real.fromInt n)

                              fun computeLap lv =
                                let
                                  val nbs = Array.sub (patchNbs, lv)
                                  val k = List.length nbs
                                in
                                  if k = 0 then Geom3d.zeroVec3
                                  else
                                    let
                                      val pv = Array.sub (curPos, lv)
                                      val sum = List.foldl (fn (w, acc) =>
                                        Geom3d.addVec3 (acc, Geom3d.diff3 (Array.sub (curPos, w), pv)))
                                        Geom3d.zeroVec3 nbs
                                    in
                                      Geom3d.scale3 (1.0 / Real.fromInt k, sum)
                                    end
                                end

                              fun fairIter iter =
                                if iter >= 24 then ()
                                else
                                  (List.app (fn lv => Array.update (lapVec, lv, computeLap lv)) allPatchLocal;
                                   Vector.app (fn liv =>
                                     let
                                       val nbs = Array.sub (patchNbs, liv)
                                       val k = List.length nbs
                                     in
                                       if k = 0 then ()
                                       else
                                         let
                                           val invK = 1.0 / Real.fromInt k
                                           val pv = Array.sub (curPos, liv)
                                           val (sumP, sumL) = List.foldl (fn (w, (ap, al)) =>
                                             let val pw = Array.sub (curPos, w)
                                             in
                                               (Geom3d.addVec3 (ap, {dx = #x pw, dy = #y pw, dz = #z pw}),
                                                Geom3d.addVec3 (al, Array.sub (lapVec, w)))
                                             end) (Geom3d.zeroVec3, Geom3d.zeroVec3) nbs
                                           val pBar = {x = #dx sumP * invK, y = #dy sumP * invK, z = #dz sumP * invK}
                                           val lBar = Geom3d.scale3 (invK, sumL)
                                           val target = Geom3d.sub3 (pBar, lBar)
                                           val delta = Geom3d.diff3 (target, pv)
                                           val dNorm = Geom3d.norm3 delta
                                         in
                                           if Real.isFinite dNorm andalso dNorm <= bboxScale then
                                             Array.update (curPos, liv, Geom3d.lerp3 (pv, target, 0.35))
                                           else ()
                                         end
                                     end) intLocal;
                                   fairIter (iter + 1))
                              val () = fairIter 0

                              (* Write faired positions back into extraPosDyn *)
                              val () = Vector.app (fn liv =>
                                let
                                  val gv = DynArray.sub (lToG, liv)
                                  val p = Array.sub (curPos, liv)
                                  val off = 3 * (gv - vCount)
                                in
                                  DynArray.update (extraPosDyn, off, #x p);
                                  DynArray.update (extraPosDyn, off + 1, #y p);
                                  DynArray.update (extraPosDyn, off + 2, #z p)
                                end) intLocal
                            in
                              DynArray.app (fn t => DynArray.push (fillTrisDyn, t)) patchTris
                            end
                        end
                    end

                  val () =
                    let
                      fun processLoop i =
                        if i >= numLoops then ()
                        else
                          let
                            val lp = DynArray.sub (loopsDyn, i)
                            val tris = triangulateLoop lp
                          in
                            refineAndFairPatch (lp, tris);
                            processLoop (i + 1)
                          end
                    in
                      processLoop 0
                    end

                  val extraPosLen = DynArray.length extraPosDyn
                  val addV = extraPosLen div 3
                  val newV = vCount + addV
                  val addT = DynArray.length fillTrisDyn
                  val newT = tCount + addT
                  val raw = Mesh.toRaw m

                  val newPos = RealVector.tabulate (3 * newV, fn i =>
                    if i < 3 * vCount then RealVector.sub (#positions raw, i)
                    else DynArray.sub (extraPosDyn, i - 3 * vCount))
                  val newIdxs = Vector.tabulate (3 * newT, fn i =>
                    if i < 3 * tCount then Vector.sub (#indices raw, i)
                    else
                      let
                        val (a, b, c) = DynArray.sub (fillTrisDyn, (i - 3 * tCount) div 3)
                        val k = i mod 3
                      in
                        if k = 0 then a else if k = 1 then b else c
                      end)
                  fun extendRealOpt (stride, fillVal, opt) =
                    if addV = 0 then opt
                    else Option.map (fn rv =>
                      RealVector.tabulate (newV * stride, fn i =>
                        if i < vCount * stride then RealVector.sub (rv, i) else fillVal)) opt
                  fun extendIntOpt (stride, fillVal, opt) =
                    if addV = 0 then opt
                    else Option.map (fn iv =>
                      Vector.tabulate (newV * stride, fn i =>
                        if i < vCount * stride then Vector.sub (iv, i) else fillVal)) opt
                  val newMatIds =
                    Option.map (fn mids =>
                      Vector.tabulate (newT, fn i =>
                        if i < tCount then Vector.sub (mids, i) else 0)) (#materialIds raw)
                  val newMesh =
                    Mesh.fromRaw {
                      name = #name raw,
                      positions = newPos,
                      indices = newIdxs,
                      normals = if addV = 0 then #normals raw else NONE,
                      tangents = if addV = 0 then #tangents raw else NONE,
                      texcoords0 = extendRealOpt (2, 0.0, #texcoords0 raw),
                      texcoords1 = extendRealOpt (2, 0.0, #texcoords1 raw),
                      colors = extendRealOpt (4, 1.0, #colors raw),
                      joints = extendIntOpt (4, 0, #joints raw),
                      weights = extendRealOpt (4, 0.0, #weights raw),
                      materialIds = newMatIds,
                      morphTargets = if addV = 0 then #morphTargets raw else Vector.fromList [],
                      customVertexAttrs = if addV = 0 then #customVertexAttrs raw else [],
                      customFaceAttrs = if addT = 0 then #customFaceAttrs raw else []
                    }
                in
                  case (#normals raw, addV > 0) of
                    (SOME _, true) => Mesh.computeVertexNormals Mesh.AngleWeighted newMesh
                  | _ => newMesh
                end
            end
        end
    end

  (* ---- One-shot repair pipeline ---- *)

  fun repair (opts : repair_options) (m : Mesh.t) : {mesh : Mesh.t, report : mesh_report} =
    let
      val m1 =
        case #weldTolerance opts of
          NONE => m
        | SOME tol => weldVertices {tolerance = tol, preserveAttributes = false} m
      val m2 =
        if #removeDegenerates opts then removeDegenerateFaces {areaEps = 1.0e~12} m1
        else m1
      val m3 =
        if #removeDuplicates opts then removeDuplicateFaces m2
        else m2
      val m4 =
        if #removeUnreferenced opts then removeUnreferencedVertices m3
        else m3
      val m5 =
        if #fixWinding opts then fixWinding {orientOutward = #orientOutward opts} m4
        else m4
      val m6 =
        case #fillHolesMaxEdges opts of
          NONE => m5
        | SOME maxE => fillHoles {maxHoleEdges = maxE, fair = #fairFilledHoles opts} m5
      val rep = inspect {checkSelfIntersections = false} m6
    in
      {mesh = m6, report = rep}
    end
end
