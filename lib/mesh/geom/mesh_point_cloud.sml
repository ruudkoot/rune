(* 3D point-cloud containers, PCA normal estimation with MST consistent orientation,
   voxel/outlier filtering, Ball-Pivoting and Screened Poisson surface reconstruction,
   and Point-to-Point / Point-to-Plane Iterative Closest Point (ICP) registration. *)

(* Implements: MESH_POINT_CLOUD *)
structure MeshPointCloud :> MESH_POINT_CLOUD =
struct
  type raw_cloud = {
    positions : RealVector.vector,
    normals : RealVector.vector option,
    colors : RealVector.vector option,
    intensities : RealVector.vector option,
    customAttrs : (string * Mesh.custom_attr) list
  }

  type t = raw_cloud

  datatype icp_metric =
      PointToPoint
    | PointToPlane

  type icp_options = {
    metric : icp_metric,
    maxIterations : int,
    tolerance : real,
    maxCorrespondenceDist : real option,
    trimFraction : real,
    initialTransform : Geom3d.mat4
  }

  type icp_result = {
    transform : Geom3d.mat4,
    rmse : real,
    inlierCount : int,
    iterations : int,
    converged : bool
  }

  val emptyRealVec = RealVector.fromList []

  val empty : t = {
    positions = emptyRealVec,
    normals = NONE,
    colors = NONE,
    intensities = NONE,
    customAttrs = []
  }

  (* ---- Numeric and validation helpers ---- *)

  fun checkFiniteRealVec (code, label, v : RealVector.vector) =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (v, i)) then loop (i + 1)
        else
          MeshError.fail (MeshError.Degenerate, code,
            label ^ " contains non-finite value at index " ^ Int.toString i)
    in
      loop 0
    end

  fun checkRealOpt (label, expectedLen, opt : RealVector.vector option) =
    case opt of
      NONE => ()
    | SOME v =>
        if RealVector.length v <> expectedLen then
          MeshError.fail (MeshError.InvalidAttribute, "PC_ATTR_LENGTH",
            label ^ " length " ^ Int.toString (RealVector.length v)
            ^ " does not match expected " ^ Int.toString expectedLen)
        else
          checkFiniteRealVec ("PC_NONFINITE_ATTR", label, v)

  fun checkCustomAttrs (n : int, attrs : (string * Mesh.custom_attr) list) =
    List.app (fn (k, attr) =>
      case attr of
        Mesh.CustomReal {components, data} =>
          if components < 1 then
            MeshError.fail (MeshError.InvalidAttribute, "PC_CUSTOM_COMPONENTS",
              "custom attribute '" ^ k ^ "' has components < 1")
          else if RealVector.length data <> components * n then
            MeshError.fail (MeshError.InvalidAttribute, "PC_CUSTOM_LENGTH",
              "custom attribute '" ^ k ^ "' length mismatch")
          else
            checkFiniteRealVec ("PC_NONFINITE_CUSTOM", k, data)
      | Mesh.CustomInt {components, data} =>
          if components < 1 then
            MeshError.fail (MeshError.InvalidAttribute, "PC_CUSTOM_COMPONENTS",
              "custom attribute '" ^ k ^ "' has components < 1")
          else if Vector.length data <> components * n then
            MeshError.fail (MeshError.InvalidAttribute, "PC_CUSTOM_LENGTH",
              "custom attribute '" ^ k ^ "' length mismatch")
          else ()) attrs

  fun fromRaw (raw : raw_cloud) : t =
    let
      val posLen = RealVector.length (#positions raw)
    in
      if posLen mod 3 <> 0 then
        MeshError.fail (MeshError.InvalidAttribute, "PC_POS_LEN",
          "positions length " ^ Int.toString posLen ^ " is not a multiple of 3")
      else
        let
          val n = posLen div 3
          val () = checkFiniteRealVec ("PC_NONFINITE_POS", "positions", #positions raw)
          val () = checkRealOpt ("normals", 3 * n, #normals raw)
          val () = checkRealOpt ("colors", 4 * n, #colors raw)
          val () = checkRealOpt ("intensities", n, #intensities raw)
          val () = checkCustomAttrs (n, #customAttrs raw)
        in
          raw
        end
    end

  fun toRaw (pc : t) : raw_cloud = pc

  fun pointCount (pc : t) : int = RealVector.length (#positions pc) div 3

  fun pointAt (pc : t, i : int) : Geom3d.point3 =
    let
      val n = pointCount pc
    in
      if i < 0 orelse i >= n then
        MeshError.fail (MeshError.InvalidIndex, "PC_INDEX_OOB",
          "point index " ^ Int.toString i ^ " out of bounds [0, " ^ Int.toString n ^ ")")
      else
        let val ps = #positions pc
        in {
          x = RealVector.sub (ps, 3 * i),
          y = RealVector.sub (ps, 3 * i + 1),
          z = RealVector.sub (ps, 3 * i + 2)
        } end
    end

  fun getPos (ps : RealVector.vector, i : int) : Geom3d.point3 = {
    x = RealVector.sub (ps, 3 * i),
    y = RealVector.sub (ps, 3 * i + 1),
    z = RealVector.sub (ps, 3 * i + 2)
  }

  fun getNormalVec (ns : RealVector.vector, i : int) : Geom3d.vec3 = {
    dx = RealVector.sub (ns, 3 * i),
    dy = RealVector.sub (ns, 3 * i + 1),
    dz = RealVector.sub (ns, 3 * i + 2)
  }

  fun fromPoints (pts : Geom3d.point3 vector) : t =
    let
      val n = Vector.length pts
      val arr = RealArray.array (3 * n, 0.0)
      fun fill i =
        if i >= n then ()
        else
          let val p = Vector.sub (pts, i)
          in
            if not (Real.isFinite (#x p) andalso Real.isFinite (#y p) andalso Real.isFinite (#z p)) then
              MeshError.fail (MeshError.Degenerate, "PC_NONFINITE_POS",
                "fromPoints received non-finite point at index " ^ Int.toString i)
            else (
              RealArray.update (arr, 3 * i, #x p);
              RealArray.update (arr, 3 * i + 1, #y p);
              RealArray.update (arr, 3 * i + 2, #z p);
              fill (i + 1)
            )
          end
      val () = fill 0
    in {
      positions = RealArray.vector arr,
      normals = NONE,
      colors = NONE,
      intensities = NONE,
      customAttrs = []
    } end

  fun fromMeshVertices (m : Mesh.t) : t =
    fromRaw {
      positions = Mesh.positions m,
      normals = Mesh.normals m,
      colors = Mesh.colors m,
      intensities = NONE,
      customAttrs = []
    }

  fun sampleMeshSurface {count : int, seed : Word64.word} (m : Mesh.t) : t =
    if count < 0 then
      MeshError.fail (MeshError.Degenerate, "PC_NEG_COUNT",
        "sampleMeshSurface count must be >= 0")
    else if count = 0 then empty
    else
      let
        val tCount = Mesh.triangleCount m
      in
        if tCount = 0 then
          MeshError.fail (MeshError.Degenerate, "PC_EMPTY_MESH",
            "sampleMeshSurface cannot sample from an empty mesh")
        else
          let
            val cdf = RealArray.array (tCount, 0.0)
            fun buildCdf (f, acc) =
              if f >= tCount then acc
              else
                let
                  val (p0, p1, p2) = Mesh.trianglePositions (m, f)
                  val a = Geom3d.triangleArea3 (p0, p1, p2)
                  val acc' = acc + a
                in
                  RealArray.update (cdf, f, acc');
                  buildCdf (f + 1, acc')
                end
            val totalArea = buildCdf (0, 0.0)
          in
            if not (Real.isFinite totalArea) orelse totalArea <= 0.0 then
              MeshError.fail (MeshError.Degenerate, "PC_ZERO_AREA",
                "sampleMeshSurface mesh has zero total surface area")
            else
              let
                fun findTri (target : real, lo : int, hi : int) : int =
                  if lo >= hi then lo
                  else
                    let val mid = lo + (hi - lo) div 2
                    in
                      if RealArray.sub (cdf, mid) > target then findTri (target, lo, mid)
                      else findTri (target, mid + 1, hi)
                    end
                val posArr = RealArray.array (3 * count, 0.0)
                val normArr = RealArray.array (3 * count, 0.0)
                val mNorms = Mesh.normals m
                val mCols = Mesh.colors m
                val colArr = Option.map (fn _ => RealArray.array (4 * count, 0.0)) mCols

                fun sampleLoop (s : int, g : Random.gen) =
                  if s >= count then ()
                  else
                    let
                      val (u, g1) = Random.real g
                      val (r1, g2) = Random.real g1
                      val (r2, g3) = Random.real g2
                      val f = Int.min (tCount - 1, findTri (u * totalArea, 0, tCount - 1))
                      val (i0, i1, i2) = Mesh.triangleIndices (m, f)
                      val p0 = Mesh.vertexPos (m, i0)
                      val p1 = Mesh.vertexPos (m, i1)
                      val p2 = Mesh.vertexPos (m, i2)
                      val sq = Math.sqrt r1
                      val b0 = 1.0 - sq
                      val b1 = sq * (1.0 - r2)
                      val b2 = sq * r2
                      val px = b0 * #x p0 + b1 * #x p1 + b2 * #x p2
                      val py = b0 * #y p0 + b1 * #y p1 + b2 * #y p2
                      val pz = b0 * #z p0 + b1 * #z p1 + b2 * #z p2
                      val faceN = Geom3d.normalize3 (Geom3d.triangleNormal3 (p0, p1, p2))
                      val n =
                        case mNorms of
                          NONE => faceN
                        | SOME ns =>
                            let
                              val n0 = getNormalVec (ns, i0)
                              val n1 = getNormalVec (ns, i1)
                              val n2 = getNormalVec (ns, i2)
                              val nx = b0 * #dx n0 + b1 * #dx n1 + b2 * #dx n2
                              val ny = b0 * #dy n0 + b1 * #dy n1 + b2 * #dy n2
                              val nz = b0 * #dz n0 + b1 * #dz n1 + b2 * #dz n2
                              val nv = {dx = nx, dy = ny, dz = nz}
                            in
                              if Real.== (Geom3d.normSq3 nv, 0.0) then faceN
                              else Geom3d.normalize3 nv
                            end
                    in
                      RealArray.update (posArr, 3 * s, px);
                      RealArray.update (posArr, 3 * s + 1, py);
                      RealArray.update (posArr, 3 * s + 2, pz);
                      RealArray.update (normArr, 3 * s, #dx n);
                      RealArray.update (normArr, 3 * s + 1, #dy n);
                      RealArray.update (normArr, 3 * s + 2, #dz n);
                      (case (mCols, colArr) of
                         (SOME cs, SOME ca) =>
                           let
                             fun interpC c =
                               b0 * RealVector.sub (cs, 4 * i0 + c)
                               + b1 * RealVector.sub (cs, 4 * i1 + c)
                               + b2 * RealVector.sub (cs, 4 * i2 + c)
                           in
                             RealArray.update (ca, 4 * s, interpC 0);
                             RealArray.update (ca, 4 * s + 1, interpC 1);
                             RealArray.update (ca, 4 * s + 2, interpC 2);
                             RealArray.update (ca, 4 * s + 3, interpC 3)
                           end
                       | _ => ());
                      sampleLoop (s + 1, g3)
                    end
                val () = sampleLoop (0, Random.fromSeed seed)
              in {
                positions = RealArray.vector posArr,
                normals = SOME (RealArray.vector normArr),
                colors = Option.map RealArray.vector colArr,
                intensities = NONE,
                customAttrs = []
              } end
          end
      end

  fun bounds (pc : t) : Geom3d.bbox3 =
    let
      val ps = #positions pc
      val n = RealVector.length ps
    in
      if n = 0 then Geom3d.EmptyBox3
      else
        let
          fun loop (i, minX, minY, minZ, maxX, maxY, maxZ) =
            if i >= n then
              Geom3d.Box3 {
                minX = minX, minY = minY, minZ = minZ,
                maxX = maxX, maxY = maxY, maxZ = maxZ
              }
            else
              let
                val x = RealVector.sub (ps, i)
                val y = RealVector.sub (ps, i + 1)
                val z = RealVector.sub (ps, i + 2)
              in
                loop (i + 3,
                  Real.min (minX, x), Real.min (minY, y), Real.min (minZ, z),
                  Real.max (maxX, x), Real.max (maxY, y), Real.max (maxZ, z))
              end
          val x0 = RealVector.sub (ps, 0)
          val y0 = RealVector.sub (ps, 1)
          val z0 = RealVector.sub (ps, 2)
        in
          loop (3, x0, y0, z0, x0, y0, z0)
        end
    end

  fun transform (xform : Geom3d.mat4, pc : t) : t =
    let
      val n = pointCount pc
      val ps = #positions pc
      val posArr = RealArray.array (3 * n, 0.0)
      fun fillPos i =
        if i >= n then ()
        else
          let
            val p' = Geom3d.transformPoint4 (xform, getPos (ps, i))
          in
            RealArray.update (posArr, 3 * i, #x p');
            RealArray.update (posArr, 3 * i + 1, #y p');
            RealArray.update (posArr, 3 * i + 2, #z p');
            fillPos (i + 1)
          end
      val () = fillPos 0
      val normals' =
        case #normals pc of
          NONE => NONE
        | SOME ns =>
            let
              val nmOpt = Geom3d.normalMatrix4 xform
              val arr = RealArray.array (3 * n, 0.0)
              fun fillN i =
                if i >= n then ()
                else
                  let
                    val v = getNormalVec (ns, i)
                    val v' =
                      case nmOpt of
                        NONE => Geom3d.zeroVec3
                      | SOME nm =>
                          if Real.== (Geom3d.normSq3 v, 0.0) then Geom3d.zeroVec3
                          else Geom3d.normalize3 (Geom3d.transformVec4 (nm, v))
                  in
                    RealArray.update (arr, 3 * i, #dx v');
                    RealArray.update (arr, 3 * i + 1, #dy v');
                    RealArray.update (arr, 3 * i + 2, #dz v');
                    fillN (i + 1)
                  end
              val () = fillN 0
            in
              SOME (RealArray.vector arr)
            end
    in
      fromRaw {
        positions = RealArray.vector posArr,
        normals = normals',
        colors = #colors pc,
        intensities = #intensities pc,
        customAttrs = #customAttrs pc
      }
    end

  (* ---- Subsetting and KD-tree helpers ---- *)

  fun buildCloudKd (pc : t) : MeshSpatial.kdtree =
    let
      val n = pointCount pc
      val ps = #positions pc
    in
      MeshSpatial.buildKdTree (Vector.tabulate (n, fn i => (i, getPos (ps, i))))
    end

  fun sliceRealVec (stride : int, rv : RealVector.vector, keep : int vector) : RealVector.vector =
    let
      val m = Vector.length keep
      val arr = RealArray.array (stride * m, 0.0)
      fun loop i =
        if i >= m then ()
        else
          let
            val src = Vector.sub (keep, i)
            val srcOff = stride * src
            val dstOff = stride * i
            fun copyC c =
              if c >= stride then ()
              else (
                RealArray.update (arr, dstOff + c, RealVector.sub (rv, srcOff + c));
                copyC (c + 1)
              )
          in
            copyC 0;
            loop (i + 1)
          end
      val () = loop 0
    in
      RealArray.vector arr
    end

  fun sliceIntVec (stride : int, iv : int vector, keep : int vector) : int vector =
    let
      val m = Vector.length keep
      val arr = Array.array (stride * m, 0)
      fun loop i =
        if i >= m then ()
        else
          let
            val src = Vector.sub (keep, i)
            val srcOff = stride * src
            val dstOff = stride * i
            fun copyC c =
              if c >= stride then ()
              else (
                Array.update (arr, dstOff + c, Vector.sub (iv, srcOff + c));
                copyC (c + 1)
              )
          in
            copyC 0;
            loop (i + 1)
          end
      val () = loop 0
    in
      Array.vector arr
    end

  fun subsetCloud (pc : t, keep : int vector) : t = {
    positions = sliceRealVec (3, #positions pc, keep),
    normals = Option.map (fn v => sliceRealVec (3, v, keep)) (#normals pc),
    colors = Option.map (fn v => sliceRealVec (4, v, keep)) (#colors pc),
    intensities = Option.map (fn v => sliceRealVec (1, v, keep)) (#intensities pc),
    customAttrs = List.map (fn (k, attr) =>
      case attr of
        Mesh.CustomReal {components, data} =>
          (k, Mesh.CustomReal {components = components, data = sliceRealVec (components, data, keep)})
      | Mesh.CustomInt {components, data} =>
          (k, Mesh.CustomInt {components = components, data = sliceIntVec (components, data, keep)}))
      (#customAttrs pc)
  }

  (* ---- Filtering ---- *)

  fun voxelDownsample {voxelSize : real} (pc : t) : t =
    if not (Real.isFinite voxelSize) orelse voxelSize <= 0.0 then
      MeshError.fail (MeshError.Degenerate, "PC_BAD_VOXEL_SIZE",
        "voxelDownsample voxelSize must be finite and > 0")
    else
      let
        val n = pointCount pc
      in
        if n = 0 then pc
        else
          let
            val ps = #positions pc
            fun cellCoord (coord : real) : IntInf.int =
              let val q = coord / voxelSize
              in
                if Real.isFinite q then Real.toLargeInt IEEEReal.TO_NEGINF q
                else
                  MeshError.fail (MeshError.LimitExceeded, "PC_VOXEL_OVERFLOW",
                    "voxelDownsample coordinate / voxelSize overflowed finite real range")
              end
            val keys = Array.tabulate (n, fn i =>
              let
                val x = RealVector.sub (ps, 3 * i)
                val y = RealVector.sub (ps, 3 * i + 1)
                val z = RealVector.sub (ps, 3 * i + 2)
                val ix = cellCoord x
                val iy = cellCoord y
                val iz = cellCoord z
              in
                (ix, iy, iz, i)
              end)
            fun cmpKey ((x1, y1, z1, i1), (x2, y2, z2, i2)) =
              case IntInf.compare (x1, x2) of
                EQUAL =>
                  (case IntInf.compare (y1, y2) of
                     EQUAL =>
                       (case IntInf.compare (z1, z2) of
                          EQUAL => Int.compare (i1, i2)
                        | ord => ord)
                   | ord => ord)
              | ord => ord
            val () = ArraySort.sort cmpKey keys

            (* Count unique cells *)
            fun countCells (idx, prevX, prevY, prevZ, acc) =
              if idx >= n then acc
              else
                let val (cx, cy, cz, _) = Array.sub (keys, idx)
                in
                  if cx = prevX andalso cy = prevY andalso cz = prevZ then
                    countCells (idx + 1, prevX, prevY, prevZ, acc)
                  else
                    countCells (idx + 1, cx, cy, cz, acc + 1)
                end
            val (x0, y0, z0, _) = Array.sub (keys, 0)
            val m = countCells (1, x0, y0, z0, 1)

            (* Build group ranges (start, end) in sorted keys *)
            val groupStarts = Array.array (m + 1, 0)
            fun fillGroups (idx, g, prevX, prevY, prevZ) =
              if idx >= n then Array.update (groupStarts, g, n)
              else
                let val (cx, cy, cz, _) = Array.sub (keys, idx)
                in
                  if cx = prevX andalso cy = prevY andalso cz = prevZ then
                    fillGroups (idx + 1, g, prevX, prevY, prevZ)
                  else (
                    Array.update (groupStarts, g, idx);
                    fillGroups (idx + 1, g + 1, cx, cy, cz)
                  )
                end
            val () = (
              Array.update (groupStarts, 0, 0);
              fillGroups (1, 1, x0, y0, z0)
            )

            fun avgChannel (stride : int, src : RealVector.vector, normalize3Flag : bool) : RealVector.vector =
              let
                val out = RealArray.array (stride * m, 0.0)
                fun grpLoop g =
                  if g >= m then ()
                  else
                    let
                      val s = Array.sub (groupStarts, g)
                      val e = Array.sub (groupStarts, g + 1)
                      val invCnt = 1.0 / Real.fromInt (e - s)
                      val dstOff = stride * g
                      fun clearC c =
                        if c >= stride then ()
                        else (RealArray.update (out, dstOff + c, 0.0); clearC (c + 1))
                      fun accumK k =
                        if k >= e then ()
                        else
                          let
                            val (_, _, _, origIdx) = Array.sub (keys, k)
                            val srcOff = stride * origIdx
                            fun addC c =
                              if c >= stride then ()
                              else (
                                RealArray.update (out, dstOff + c,
                                  RealArray.sub (out, dstOff + c) + RealVector.sub (src, srcOff + c));
                                addC (c + 1)
                              )
                          in
                            addC 0;
                            accumK (k + 1)
                          end
                      fun scaleC c =
                        if c >= stride then ()
                        else (
                          RealArray.update (out, dstOff + c, RealArray.sub (out, dstOff + c) * invCnt);
                          scaleC (c + 1)
                        )
                    in
                      clearC 0;
                      accumK s;
                      if normalize3Flag andalso stride = 3 then
                        let
                          val vx = RealArray.sub (out, dstOff)
                          val vy = RealArray.sub (out, dstOff + 1)
                          val vz = RealArray.sub (out, dstOff + 2)
                          val vn = Geom3d.normalize3 {dx = vx, dy = vy, dz = vz}
                        in
                          if Real.== (Geom3d.normSq3 vn, 0.0) then
                            let
                              val (_, _, _, firstIdx) = Array.sub (keys, s)
                              val fn_ = getNormalVec (src, firstIdx)
                            in
                              RealArray.update (out, dstOff, #dx fn_);
                              RealArray.update (out, dstOff + 1, #dy fn_);
                              RealArray.update (out, dstOff + 2, #dz fn_)
                            end
                          else (
                            RealArray.update (out, dstOff, #dx vn);
                            RealArray.update (out, dstOff + 1, #dy vn);
                            RealArray.update (out, dstOff + 2, #dz vn)
                          )
                        end
                      else scaleC 0;
                      grpLoop (g + 1)
                    end
                val () = grpLoop 0
              in
                RealArray.vector out
              end

            val firstReps = Vector.tabulate (m, fn g =>
              let val (_, _, _, origIdx) = Array.sub (keys, Array.sub (groupStarts, g))
              in origIdx end)
          in {
            positions = avgChannel (3, ps, false),
            normals = Option.map (fn ns => avgChannel (3, ns, true)) (#normals pc),
            colors = Option.map (fn cs => avgChannel (4, cs, false)) (#colors pc),
            intensities = Option.map (fn iv => avgChannel (1, iv, false)) (#intensities pc),
            customAttrs = List.map (fn (k, attr) =>
              case attr of
                Mesh.CustomReal {components, data} =>
                  (k, Mesh.CustomReal {components = components, data = avgChannel (components, data, false)})
              | Mesh.CustomInt {components, data} =>
                  (k, Mesh.CustomInt {components = components, data = sliceIntVec (components, data, firstReps)}))
              (#customAttrs pc)
          } end
      end

  fun statisticalOutlierRemoval {kNeighbors : int, stdRatio : real} (pc : t) : t =
    if kNeighbors < 1 then
      MeshError.fail (MeshError.Degenerate, "PC_BAD_K",
        "statisticalOutlierRemoval kNeighbors must be >= 1")
    else if not (Real.isFinite stdRatio) orelse stdRatio < 0.0 then
      MeshError.fail (MeshError.Degenerate, "PC_BAD_STDRATIO",
        "statisticalOutlierRemoval stdRatio must be finite and >= 0")
    else
      let
        val n = pointCount pc
      in
        if n <= 1 then pc
        else
          let
            val kd = buildCloudKd pc
            val ps = #positions pc
            val queryK = Int.min (n, kNeighbors + 1)
            val meanDists = RealArray.array (n, 0.0)
            fun evalPt (i, sumAll) =
              if i >= n then sumAll
              else
                let
                  val p = getPos (ps, i)
                  val nbrs = MeshSpatial.kdNearestK (kd, p, queryK)
                  fun sumNbrs ([], cnt, acc) = (cnt, acc)
                    | sumNbrs ((id, d) :: rest, cnt, acc) =
                        if id = i orelse cnt >= kNeighbors then sumNbrs (rest, cnt, acc)
                        else sumNbrs (rest, cnt + 1, acc + d)
                  val (cnt, acc) = sumNbrs (nbrs, 0, 0.0)
                  val md = if cnt > 0 then acc / Real.fromInt cnt else 0.0
                in
                  RealArray.update (meanDists, i, md);
                  evalPt (i + 1, sumAll + md)
                end
            val totalMean = evalPt (0, 0.0)
            val globalMean = totalMean / Real.fromInt n
            fun sumSq (i, acc) =
              if i >= n then acc
              else
                let val d = RealArray.sub (meanDists, i) - globalMean
                in sumSq (i + 1, acc + d * d) end
            val stddev = Math.sqrt (sumSq (0, 0.0) / Real.fromInt n)
            val thresh = globalMean + stdRatio * stddev
            val keep = DynArray.new (n, 0)
            fun filterLoop i =
              if i >= n then ()
              else (
                if RealArray.sub (meanDists, i) <= thresh then DynArray.push (keep, i)
                else ();
                filterLoop (i + 1)
              )
            val () = filterLoop 0
          in
            subsetCloud (pc, DynArray.toVector keep)
          end
      end

  fun radiusOutlierRemoval {radius : real, minNeighbors : int} (pc : t) : t =
    if not (Real.isFinite radius) orelse radius < 0.0 then
      MeshError.fail (MeshError.Degenerate, "PC_BAD_RADIUS",
        "radiusOutlierRemoval radius must be finite and >= 0")
    else if minNeighbors < 0 then
      MeshError.fail (MeshError.Degenerate, "PC_BAD_MIN_NBRS",
        "radiusOutlierRemoval minNeighbors must be >= 0")
    else
      let
        val n = pointCount pc
      in
        if n = 0 then pc
        else
          let
            val kd = buildCloudKd pc
            val ps = #positions pc
            val keep = DynArray.new (n, 0)
            fun countNonSelf ([], _, acc) = acc
              | countNonSelf ((id, _) :: rest, selfId, acc) =
                  if id = selfId then countNonSelf (rest, selfId, acc)
                  else countNonSelf (rest, selfId, acc + 1)
            fun loop i =
              if i >= n then ()
              else
                let
                  val hits = MeshSpatial.kdQueryRadius (kd, getPos (ps, i), radius)
                  val cnt = countNonSelf (hits, i, 0)
                in
                  if cnt >= minNeighbors then DynArray.push (keep, i) else ();
                  loop (i + 1)
                end
            val () = loop 0
          in
            subsetCloud (pc, DynArray.toVector keep)
          end
      end

  (* ---- Normal estimation: PCA + Hoppe Riemannian MST orientation ---- *)

  structure IntPairHashKey =
  struct
    type hash_key = int * int
    fun hash (a, b) = Hash.pair (Hash.int, Hash.int) (a, b)
    fun same ((a1 : int, b1 : int), (a2 : int, b2 : int)) = a1 = a2 andalso b1 = b2
  end

  structure PairTable = HashTableFn (IntPairHashKey)

  fun estimateNormals {kNeighbors : int, orientMst : bool} (pc : t) : t =
    if kNeighbors < 3 then
      MeshError.fail (MeshError.Degenerate, "PC_BAD_K",
        "estimateNormals kNeighbors must be >= 3")
    else
      let
        val n = pointCount pc
      in
        if n = 0 then pc
        else if n < 3 then
          let
            val arr = RealArray.array (3 * n, 0.0)
            fun fill i =
              if i >= n then ()
              else (RealArray.update (arr, 3 * i + 2, 1.0); fill (i + 1))
            val () = fill 0
          in {
            positions = #positions pc,
            normals = SOME (RealArray.vector arr),
            colors = #colors pc,
            intensities = #intensities pc,
            customAttrs = #customAttrs pc
          } end
        else
          let
            val kd = buildCloudKd pc
            val ps = #positions pc
            val k = Int.min (n, kNeighbors)
            val normArr = Array.array (n, Geom3d.unitZ)
            val nbrCache = Array.array (n, [] : int list)

            fun pcaAt i =
              let
                val p = getPos (ps, i)
                val nbrs = MeshSpatial.kdNearestK (kd, p, k)
                val nbrIds = List.map #1 nbrs
                val () = Array.update (nbrCache, i, nbrIds)
                val cnt = List.length nbrIds
                val invCnt = 1.0 / Real.fromInt cnt
                val (sx, sy, sz) =
                  List.foldl (fn (id, (ax, ay, az)) =>
                    let val q = getPos (ps, id)
                    in (ax + #x q, ay + #y q, az + #z q) end)
                    (0.0, 0.0, 0.0) nbrIds
                val cx = sx * invCnt
                val cy = sy * invCnt
                val cz = sz * invCnt
                val maxDelta =
                  List.foldl (fn (id, mx) =>
                    let
                      val q = getPos (ps, id)
                      val ad = Real.max (Real.abs (#x q - cx),
                                 Real.max (Real.abs (#y q - cy), Real.abs (#z q - cz)))
                    in Real.max (mx, ad) end) 0.0 nbrIds
                val scaleD = if maxDelta > 0.0 then maxDelta else 1.0
                val (c00, c01, c02, c11, c12, c22) =
                  List.foldl (fn (id, (a00, a01, a02, a11, a12, a22)) =>
                    let
                      val q = getPos (ps, id)
                      val dx = (#x q - cx) / scaleD
                      val dy = (#y q - cy) / scaleD
                      val dz = (#z q - cz) / scaleD
                    in (
                      a00 + dx * dx, a01 + dx * dy, a02 + dx * dz,
                      a11 + dy * dy, a12 + dy * dz, a22 + dz * dz
                    ) end)
                    (0.0, 0.0, 0.0, 0.0, 0.0, 0.0) nbrIds
                val cov = Tensor.fromList TensorDtype.f64 ([3, 3], [
                  c00, c01, c02,
                  c01, c11, c12,
                  c02, c12, c22
                ])
                val nv =
                  (let
                    val {vectors, ...} = Lapack.eigh {uplo = Lapack.Lower} cov
                    val v = {
                      dx = Tensor.get (vectors, [0, 0]),
                      dy = Tensor.get (vectors, [1, 0]),
                      dz = Tensor.get (vectors, [2, 0])
                    }
                   in
                    if Real.== (Geom3d.normSq3 v, 0.0) then Geom3d.unitZ
                    else Geom3d.normalize3 v
                   end)
                  handle TensorError.TensorError _ => Geom3d.unitZ
              in
                Array.update (normArr, i, nv)
              end
            fun runPca i =
              if i >= n then ()
              else (pcaAt i; runPca (i + 1))
            val () = runPca 0

            val () =
              if not orientMst then ()
              else
                let
                  (* Deduplicate undirected Riemannian k-NN edges *)
                  val seenEdge = PairTable.new (Int.max (16, n * k))
                  val edgeList = ref ([] : {src : int, dst : int, weight : real, directed : bool} list)
                  fun addGraphEdges i =
                    if i >= n then ()
                    else
                      let
                        val ni = Array.sub (normArr, i)
                        fun loopNbr [] = ()
                          | loopNbr (j :: rest) =
                              (if i <> j then
                                 let
                                   val (u, v) = if i < j then (i, j) else (j, i)
                                 in
                                   if PairTable.member (seenEdge, (u, v)) then ()
                                   else
                                     let
                                       val nj = Array.sub (normArr, j)
                                       val w = Real.max (0.0, 1.0 - Real.abs (Geom3d.dot3 (ni, nj)))
                                     in
                                       PairTable.insert (seenEdge, (u, v), ());
                                       edgeList := {src = u, dst = v, weight = w, directed = false} :: !edgeList
                                     end
                                 end
                               else ();
                               loopNbr rest)
                      in
                        loopNbr (Array.sub (nbrCache, i));
                        addGraphEdges (i + 1)
                      end
                  val () = addGraphEdges 0
                  val g = GraphCsr.fromEdges {
                    direction = GraphCsr.Undirected,
                    nodeCount = n,
                    edges = List.rev (!edgeList)
                  }
                  val mst = GraphPath.mstKruskal (GraphCsr.fullView g)

                  (* Build MST adjacency list *)
                  val mstAdj = Array.array (n, [] : int list)
                  val () =
                    List.app (fn eid =>
                      let val (u, v) = GraphCsr.edgeEndpoints (g, eid)
                      in
                        Array.update (mstAdj, u, v :: Array.sub (mstAdj, u));
                        Array.update (mstAdj, v, u :: Array.sub (mstAdj, v))
                      end) (#edges mst)

                  (* Orient each connected MST component starting at its farthest point from component centroid *)
                  val visited = Array.array (n, false)
                  val q = Array.array (n, 0)

                  fun orientComponent seed =
                    let
                      val head = ref 0
                      val tail = ref 1
                      val () = Array.update (visited, seed, true)
                      val () = Array.update (q, 0, seed)
                      val sx = ref 0.0 val sy = ref 0.0 val sz = ref 0.0
                      fun collectBfs () =
                        if !head >= !tail then ()
                        else
                          let
                            val u = Array.sub (q, !head)
                            val p = getPos (ps, u)
                          in
                            head := !head + 1;
                            sx := !sx + #x p;
                            sy := !sy + #y p;
                            sz := !sz + #z p;
                            List.app (fn v =>
                              if not (Array.sub (visited, v)) then
                                (Array.update (visited, v, true);
                                 Array.update (q, !tail, v);
                                 tail := !tail + 1)
                              else ()) (Array.sub (mstAdj, u));
                            collectBfs ()
                          end
                      val () = collectBfs ()
                      val compCnt = !tail
                      val invC = 1.0 / Real.fromInt compCnt
                      val cx = !sx * invC val cy = !sy * invC val cz = !sz * invC
                      val compCent = {x = cx, y = cy, z = cz}

                      (* Find vertex maximizing ||p - compCent|| (supporting sphere point) *)
                      fun findRoot (idx, bestU, bestD2) =
                        if idx >= compCnt then bestU
                        else
                          let
                            val u = Array.sub (q, idx)
                            val p = getPos (ps, u)
                            val d = Geom3d.diff3 (p, compCent)
                            val d2 = Geom3d.normSq3 d
                          in
                            if d2 > bestD2 then findRoot (idx + 1, u, d2)
                            else findRoot (idx + 1, bestU, bestD2)
                          end
                      val root = findRoot (0, seed, ~1.0)
                      val rPos = getPos (ps, root)
                      val outHint = Geom3d.diff3 (rPos, compCent)
                      val outLen = Geom3d.norm3 outHint
                      val rn = Array.sub (normArr, root)
                      val dOut = Geom3d.dot3 (rn, outHint)
                      val flipRoot =
                        if outLen > 0.0 andalso Real.abs dOut > 1.0e~9 * outLen then dOut < 0.0
                        else if Real.abs (#dz rn) > 1.0e~6 then #dz rn < 0.0
                        else if Real.abs (#dy rn) > 1.0e~6 then #dy rn < 0.0
                        else #dx rn < 0.0
                      val () =
                        if flipRoot then Array.update (normArr, root, Geom3d.negVec3 rn)
                        else ()

                      (* Propagate consistent orientation along MST edges *)
                      fun bfsOrient q0 =
                        case Queue.dequeue q0 of
                          NONE => ()
                        | SOME ((u, parent), q1) =>
                            let
                              val nu = Array.sub (normArr, u)
                              val q2 =
                                List.foldl (fn (v, accQ) =>
                                  if v <> parent then (
                                    let val nv = Array.sub (normArr, v)
                                    in
                                      if Geom3d.dot3 (nu, nv) < 0.0 then
                                        Array.update (normArr, v, Geom3d.negVec3 nv)
                                      else ()
                                    end;
                                    Queue.enqueue (accQ, (v, u))
                                  ) else accQ) q1 (Array.sub (mstAdj, u))
                            in
                              bfsOrient q2
                            end
                    in
                      bfsOrient (Queue.enqueue (Queue.empty, (root, ~1)))
                    end

                  fun scanComps i =
                    if i >= n then ()
                    else (
                      if not (Array.sub (visited, i)) then orientComponent i else ();
                      scanComps (i + 1)
                    )
                in
                  scanComps 0
                end

            val outNorms = RealArray.array (3 * n, 0.0)
            fun writeN i =
              if i >= n then ()
              else
                let val v = Array.sub (normArr, i)
                in
                  RealArray.update (outNorms, 3 * i, #dx v);
                  RealArray.update (outNorms, 3 * i + 1, #dy v);
                  RealArray.update (outNorms, 3 * i + 2, #dz v);
                  writeN (i + 1)
                end
            val () = writeN 0
          in {
            positions = #positions pc,
            normals = SOME (RealArray.vector outNorms),
            colors = #colors pc,
            intensities = #intensities pc,
            customAttrs = #customAttrs pc
          } end
      end

  (* ---- Ball-Pivoting Algorithm (Bernardini et al., 1999) ---- *)

  structure IntTripleHashKey =
  struct
    type hash_key = int * int * int
    fun hash (a, b, c) = Hash.triple (Hash.int, Hash.int, Hash.int) (a, b, c)
    fun same ((a1 : int, b1 : int, c1 : int), (a2 : int, b2 : int, c2 : int)) =
      a1 = a2 andalso b1 = b2 andalso c1 = c2
  end

  structure TripleTable = HashTableFn (IntTripleHashKey)

  fun sortTriple (a : int, b : int, c : int) : int * int * int =
    let
      val (x, y) = if a <= b then (a, b) else (b, a)
      val (y', z) = if y <= c then (y, c) else (c, y)
      val (x', y'') = if x <= y' then (x, y') else (y', x)
    in
      (x', y'', z)
    end

  fun ballPivoting {radii : real list, maxAngleRad : real} (pc : t) : Mesh.t =
    let
      val ns =
        case #normals pc of
          SOME v => v
        | NONE =>
            MeshError.fail (MeshError.InvalidAttribute, "PC_MISSING_NORMALS",
              "ballPivoting requires point normals")
      val () =
        if not (Real.isFinite maxAngleRad) orelse maxAngleRad <= 0.0 then
          MeshError.fail (MeshError.Degenerate, "PC_BAD_ANGLE",
            "ballPivoting maxAngleRad must be finite and > 0")
        else ()
      val () =
        List.app (fn r =>
          if not (Real.isFinite r) orelse r <= 0.0 then
            MeshError.fail (MeshError.Degenerate, "PC_BAD_RADIUS",
              "ballPivoting radius must be finite and > 0")
          else ()) radii
      val n = pointCount pc
    in
      if n < 3 orelse List.null radii then Mesh.empty
      else
        let
          val ps = #positions pc
          val kd = buildCloudKd pc
          val cosMaxAngle = Math.cos (Real.min (Math.pi, maxAngleRad))

          (* Vertex status: 0 = Unused, 1 = Used (on front or interior) *)
          val vertUsed = Array.array (n, false)
          val dirEdgeTri = PairTable.new (Int.max (64, n * 6))
          val triSeen = TripleTable.new (Int.max (64, n * 3))
          val tris = DynArray.new (Int.max (64, n * 2), (0, 0, 0))

          fun circumSphereCenter (pa : Geom3d.point3, pb : Geom3d.point3, pc_ : Geom3d.point3,
                                  r : real, nHint : Geom3d.vec3)
              : (Geom3d.point3 * Geom3d.vec3) option =
            let
              val a = Geom3d.diff3 (pb, pa)
              val b = Geom3d.diff3 (pc_, pa)
              val a2 = Geom3d.normSq3 a
              val b2 = Geom3d.normSq3 b
              val axb = Geom3d.cross3 (a, b)
              val areaSq4 = Geom3d.normSq3 axb
            in
              if a2 <= 0.0 orelse b2 <= 0.0 orelse areaSq4 <= 1.0e~24 * a2 * b2 then NONE
              else
                let
                  val nTri0 = Geom3d.normalize3 axb
                  val nTri =
                    if Geom3d.dot3 (nTri0, nHint) >= 0.0 then nTri0
                    else Geom3d.negVec3 nTri0
                  val term1 = Geom3d.scale3 (a2, Geom3d.cross3 (b, axb))
                  val term2 = Geom3d.scale3 (b2, Geom3d.cross3 (axb, a))
                  val rel = Geom3d.scale3 (0.5 / areaSq4, Geom3d.addVec3 (term1, term2))
                  val rhoSq = Geom3d.normSq3 rel
                  val rSq = r * r
                in
                  if rhoSq > rSq + 1.0e~9 * rSq then NONE
                  else
                    let
                      val h = Math.sqrt (Real.max (0.0, rSq - rhoSq))
                      val q = Geom3d.add3 (pa, rel)
                      val center = Geom3d.add3 (q, Geom3d.scale3 (h, nTri))
                    in
                      SOME (center, nTri)
                    end
                end
            end

          fun isBallEmpty (center : Geom3d.point3, r : real, i : int, j : int, k : int) : bool =
            let
              val tolR = r * (1.0 - 1.0e~5)
              val hits = MeshSpatial.kdQueryRadius (kd, center, tolR)
              fun check [] = true
                | check ((id, _) :: rest) =
                    if id = i orelse id = j orelse id = k then check rest
                    else false
            in
              check hits
            end

          fun canAddTri (a : int, b : int, c : int) : bool =
            a <> b andalso b <> c andalso a <> c
            andalso not (TripleTable.member (triSeen, sortTriple (a, b, c)))
            andalso not (PairTable.member (dirEdgeTri, (a, b)))
            andalso not (PairTable.member (dirEdgeTri, (b, c)))
            andalso not (PairTable.member (dirEdgeTri, (c, a)))

          (* Active front edge queue: (u, v, opp, ballCenter, triNormal) *)
          val frontEdges = ref ([] : (int * int * int) list)
          val activeQ = ref (Queue.empty : (int * int * int * Geom3d.point3 * Geom3d.vec3) Queue.t)

          fun pushActive item = activeQ := Queue.enqueue (!activeQ, item)

          fun emitTriangle (a : int, b : int, c : int, center : Geom3d.point3, triN : Geom3d.vec3) =
            (
              TripleTable.insert (triSeen, sortTriple (a, b, c), ());
              PairTable.insert (dirEdgeTri, (a, b), c);
              PairTable.insert (dirEdgeTri, (b, c), a);
              PairTable.insert (dirEdgeTri, (c, a), b);
              DynArray.push (tris, (a, b, c));
              Array.update (vertUsed, a, true);
              Array.update (vertUsed, b, true);
              Array.update (vertUsed, c, true);
              pushActive (a, b, c, center, triN);
              pushActive (b, c, a, center, triN);
              pushActive (c, a, b, center, triN);
              frontEdges := (a, b, c) :: (b, c, a) :: (c, a, b) :: !frontEdges
            )

          fun expandFront (r : real) =
            case Queue.dequeue (!activeQ) of
              NONE => ()
            | SOME ((u, v, w, cOld, nOld), restQ) =>
                (
                  activeQ := restQ;
                  (* Edge (u, v) is still boundary iff (v, u) has no triangle yet *)
                  if PairTable.member (dirEdgeTri, (v, u)) then ()
                  else
                    let
                      val pu = getPos (ps, u)
                      val pv = getPos (ps, v)
                      val edgeVec = Geom3d.diff3 (pv, pu)
                      val edgeLen = Geom3d.norm3 edgeVec
                    in
                      if edgeLen <= 1.0e~12 * r orelse edgeLen >= 2.0 * r * (1.0 - 1.0e~7) then ()
                      else
                        let
                          val e = Geom3d.scale3 (1.0 / edgeLen, edgeVec)
                          val mUv = Geom3d.lerp3 (pu, pv, 0.5)
                          val rEdge = Math.sqrt (Real.max (0.0, r * r - 0.25 * edgeLen * edgeLen))
                        in
                          if rEdge <= 1.0e~12 * r then ()
                          else
                            let
                              val cRel = Geom3d.diff3 (cOld, mUv)
                              val cPerp = Geom3d.subVec3 (cRel, Geom3d.scale3 (Geom3d.dot3 (cRel, e), e))
                              val v0 =
                                if Real.== (Geom3d.normSq3 cPerp, 0.0) then nOld
                                else Geom3d.normalize3 cPerp
                              val v1 = Geom3d.cross3 (e, v0)
                              val nu = getNormalVec (ns, u)
                              val nv = getNormalVec (ns, v)

                              (* Candidates within 2*r of edge midpoint *)
                              val cands = MeshSpatial.kdQueryRadius (kd, mUv, 2.0 * r)
                              fun pickBest ([], best) = best
                                | pickBest ((x, _) :: rest, best) =
                                    if x = u orelse x = v orelse x = w then pickBest (rest, best)
                                    else if not (canAddTri (v, u, x)) then pickBest (rest, best)
                                    else
                                      let
                                        val px = getPos (ps, x)
                                        val nx = getNormalVec (ns, x)
                                        val avgN = Geom3d.normalize3 (
                                          Geom3d.addVec3 (nu, Geom3d.addVec3 (nv, nx)))
                                        (* Expected outward normal of triangle (v, u, x) *)
                                        val rawTriN = Geom3d.cross3 (
                                          Geom3d.diff3 (pu, pv), Geom3d.diff3 (px, pv))
                                        val triLen = Geom3d.norm3 rawTriN
                                      in
                                        if triLen <= 1.0e~12 * r * r then pickBest (rest, best)
                                        else
                                          let
                                            val triN = Geom3d.scale3 (1.0 / triLen, rawTriN)
                                            val dotAvg = Geom3d.dot3 (triN, avgN)
                                            val dotPrev = Geom3d.dot3 (triN, nOld)
                                          in
                                            if dotAvg <= 0.0 orelse dotAvg < cosMaxAngle orelse dotPrev < cosMaxAngle then
                                              pickBest (rest, best)
                                            else
                                              case circumSphereCenter (pv, pu, px, r, triN) of
                                                NONE => pickBest (rest, best)
                                              | SOME (cx, _) =>
                                                  let
                                                    val dRel = Geom3d.diff3 (cx, mUv)
                                                    val cosT = Geom3d.dot3 (dRel, v0) / rEdge
                                                    val sinT = Geom3d.dot3 (dRel, v1) / rEdge
                                                    val rawAng = Math.atan2 (sinT, cosT)
                                                    val ang =
                                                      if rawAng <= 1.0e~9 then rawAng + 2.0 * Math.pi
                                                      else rawAng
                                                    val better =
                                                      case best of
                                                        NONE => true
                                                      | SOME (bestAng, _, _, _) => ang < bestAng
                                                  in
                                                    if not better then pickBest (rest, best)
                                                    else if isBallEmpty (cx, r, v, u, x) then
                                                      pickBest (rest, SOME (ang, x, cx, triN))
                                                    else pickBest (rest, best)
                                                  end
                                          end
                                      end
                            in
                              case pickBest (cands, NONE) of
                                NONE => ()
                              | SOME (_, x, cx, triN) => emitTriangle (v, u, x, cx, triN)
                            end
                        end
                    end;
                  expandFront r
                )

          fun findSeedForVertex (i : int, r : real) : unit =
            if Array.sub (vertUsed, i) then ()
            else
              let
                val pi = getPos (ps, i)
                val ni = getNormalVec (ns, i)
                val nbrs = MeshSpatial.kdQueryRadius (kd, pi, 2.0 * r)
                val nbrVec = Vector.fromList (List.map #1 nbrs)
                val m = Vector.length nbrVec
                exception FoundSeed
                fun tryJ aIdx =
                  if aIdx >= m then ()
                  else
                    let
                      val j = Vector.sub (nbrVec, aIdx)
                    in
                      if j = i orelse Array.sub (vertUsed, j) then tryJ (aIdx + 1)
                      else
                        let
                          val pj = getPos (ps, j)
                          val nj = getNormalVec (ns, j)
                          fun tryK bIdx =
                            if bIdx >= m then ()
                            else
                              let val k = Vector.sub (nbrVec, bIdx)
                              in
                                if k = i orelse k = j orelse Array.sub (vertUsed, k) then tryK (bIdx + 1)
                                else
                                  let
                                    val pk = getPos (ps, k)
                                    val nk = getNormalVec (ns, k)
                                    val avgN = Geom3d.normalize3 (
                                      Geom3d.addVec3 (ni, Geom3d.addVec3 (nj, nk)))
                                    val rawN = Geom3d.cross3 (
                                      Geom3d.diff3 (pj, pi), Geom3d.diff3 (pk, pi))
                                    val rawLen = Geom3d.norm3 rawN
                                  in
                                    if rawLen <= 1.0e~12 * r * r then tryK (bIdx + 1)
                                    else
                                      let
                                        val triN0 = Geom3d.scale3 (1.0 / rawLen, rawN)
                                        val (b, c, triN) =
                                          if Geom3d.dot3 (triN0, avgN) >= 0.0 then (j, k, triN0)
                                          else (k, j, Geom3d.negVec3 triN0)
                                      in
                                        if Geom3d.dot3 (triN, avgN) < cosMaxAngle
                                           orelse not (canAddTri (i, b, c))
                                        then tryK (bIdx + 1)
                                        else
                                          case circumSphereCenter (pi, pj, pk, r, triN) of
                                            NONE => tryK (bIdx + 1)
                                          | SOME (center, _) =>
                                              if isBallEmpty (center, r, i, b, c) then (
                                                emitTriangle (i, b, c, center, triN);
                                                raise FoundSeed
                                              ) else tryK (bIdx + 1)
                                      end
                                  end
                              end
                        in
                          tryK (aIdx + 1);
                          tryJ (aIdx + 1)
                        end
                    end
              in
                (tryJ 0) handle FoundSeed => ()
              end

          fun runRadius (r : real) =
            let
              (* Re-enqueue remaining boundary edges from previous smaller radius *)
              val () =
                List.app (fn (u, v, w) =>
                  if PairTable.member (dirEdgeTri, (v, u)) then ()
                  else
                    let
                      val pu = getPos (ps, u)
                      val pv = getPos (ps, v)
                      val pw = getPos (ps, w)
                      val triN = Geom3d.normalize3 (Geom3d.triangleNormal3 (pu, pv, pw))
                    in
                      case circumSphereCenter (pu, pv, pw, r, triN) of
                        SOME (c, _) =>
                          if isBallEmpty (c, r, u, v, w) then
                            pushActive (u, v, w, c, triN)
                          else ()
                      | NONE => ()
                    end) (!frontEdges)
              val () = expandFront r
              fun seedLoop i =
                if i >= n then ()
                else (
                  if not (Array.sub (vertUsed, i)) then (
                    findSeedForVertex (i, r);
                    expandFront r
                  ) else ();
                  seedLoop (i + 1)
                )
            in
              seedLoop 0
            end

          val () = List.app runRadius radii
          val tCount = DynArray.length tris
        in
          if tCount = 0 then Mesh.empty
          else
            let
              val idxArr = Array.array (3 * tCount, 0)
              fun fillIdx f =
                if f >= tCount then ()
                else
                  let val (a, b, c) = DynArray.sub (tris, f)
                  in
                    Array.update (idxArr, 3 * f, a);
                    Array.update (idxArr, 3 * f + 1, b);
                    Array.update (idxArr, 3 * f + 2, c);
                    fillIdx (f + 1)
                  end
              val () = fillIdx 0
              val rawMesh = Mesh.fromRaw {
                name = SOME "ball_pivoting",
                positions = #positions pc,
                indices = Array.vector idxArr,
                normals = #normals pc,
                tangents = NONE,
                texcoords0 = NONE,
                texcoords1 = NONE,
                colors = #colors pc,
                joints = NONE,
                weights = NONE,
                materialIds = NONE,
                morphTargets = Vector.fromList [],
                customVertexAttrs = [],
                customFaceAttrs = []
              }
            in
              Mesh.extractSubmesh (rawMesh, Vector.tabulate (tCount, fn i => i))
            end
        end
    end

  (* ---- Screened Poisson Surface Reconstruction (Kazhdan & Hoppe, 2013) ---- *)

  fun pow2Checked (limits : MeshLimits.limits, depth : int) : int =
    if depth < 1 then
      MeshError.fail (MeshError.Degenerate, "PC_BAD_DEPTH",
        "screenedPoisson depth must be >= 1")
    else if depth > 20 then
      MeshError.fail (MeshError.LimitExceeded, "PC_DEPTH_LIMIT",
        "screenedPoisson depth (" ^ Int.toString depth ^ ") exceeds safe limit")
    else
      let
        val n = IntInf.toInt (IntInf.pow (2, depth))
        val () = MeshLimits.checkVoxelCells (limits, n, n, n)
      in
        n
      end

  fun clampReal (lo : real, hi : real, x : real) : real =
    Real.max (lo, Real.min (hi, x))

  fun screenedPoisson {
        limits : MeshLimits.limits,
        depth : int,
        pointWeight : real,
        samplesPerNode : real,
        isoTrimDensity : real option
      } (pc : t) : Mesh.t =
    let
      val () = MeshLimits.validate limits
      val ns =
        case #normals pc of
          SOME v => v
        | NONE =>
            MeshError.fail (MeshError.InvalidAttribute, "PC_MISSING_NORMALS",
              "screenedPoisson requires point normals")
      val () =
        if not (Real.isFinite pointWeight) orelse pointWeight < 0.0 then
          MeshError.fail (MeshError.Degenerate, "PC_BAD_POINT_WEIGHT",
            "screenedPoisson pointWeight must be finite and >= 0")
        else if not (Real.isFinite samplesPerNode) orelse samplesPerNode <= 0.0 then
          MeshError.fail (MeshError.Degenerate, "PC_BAD_SAMPLES_PER_NODE",
            "screenedPoisson samplesPerNode must be finite and > 0")
        else
          case isoTrimDensity of
            NONE => ()
          | SOME d =>
              if not (Real.isFinite d) orelse d < 0.0 then
                MeshError.fail (MeshError.Degenerate, "PC_BAD_TRIM_DENSITY",
                  "screenedPoisson isoTrimDensity must be finite and >= 0")
              else ()
      val nx = pow2Checked (limits, depth)
      val ny = nx
      val nz = nx
      val n = pointCount pc
    in
      if n = 0 then Mesh.empty
      else
        let
          val ps = #positions pc
          val rawBox =
            case bounds pc of
              Geom3d.EmptyBox3 => {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 1.0, maxY = 1.0, maxZ = 1.0}
            | Geom3d.Box3 b => b
          val spanX = #maxX rawBox - #minX rawBox
          val spanY = #maxY rawBox - #minY rawBox
          val spanZ = #maxZ rawBox - #minZ rawBox
          val rawSpan = Real.max (spanX, Real.max (spanY, spanZ))
          val maxSpan = if rawSpan > 0.0 then rawSpan else 1.0
          val pad = 0.2 * maxSpan
          val box : Geom3d.box3 = {
            minX = #minX rawBox - pad,
            minY = #minY rawBox - pad,
            minZ = #minZ rawBox - pad,
            maxX = #maxX rawBox + pad,
            maxY = #maxY rawBox + pad,
            maxZ = #maxZ rawBox + pad
          }
          val hx = (#maxX box - #minX box) / Real.fromInt (nx - 1)
          val hy = (#maxY box - #minY box) / Real.fromInt (ny - 1)
          val hz = (#maxZ box - #minZ box) / Real.fromInt (nz - 1)
          val invHx = 1.0 / hx
          val invHy = 1.0 / hy
          val invHz = 1.0 / hz
          val hAvg = (hx + hy + hz) / 3.0

          (* Estimate local surface area weight w_p per sample via k-NN spacing *)
          val kd = buildCloudKd pc
          val kLocal =
            if samplesPerNode >= Real.fromInt n then Int.max (4, n)
            else Int.max (4, Int.min (n, Real.round samplesPerNode + 3))
          val areaWeights = RealArray.array (n, hAvg * hAvg)
          val () =
            if n >= 2 then
              let
                fun fillW i =
                  if i >= n then ()
                  else
                    let
                      val nbrs = MeshSpatial.kdNearestK (kd, getPos (ps, i), kLocal)
                      val maxD = List.foldl (fn ((_, d), acc) => Real.max (acc, d)) 0.0 nbrs
                      val cnt = Int.max (1, List.length nbrs - 1)
                      val w =
                        if maxD > 1.0e~12 * hAvg then
                          (Math.pi * maxD * maxD) / Real.fromInt cnt
                        else hAvg * hAvg
                    in
                      RealArray.update (areaWeights, i, w);
                      fillW (i + 1)
                    end
              in
                fillW 0
              end
            else ()

          val totalNodes = nx * ny * nz
          val rhsArr = RealArray.array (totalNodes, 0.0)
          val mPtsDiag = RealArray.array (totalNodes, 0.0)
          val densArr = RealArray.array (totalNodes, 0.0)

          fun nodeIdx (ix, iy, iz) = ix + nx * (iy + ny * iz)

          val alphaScale = if hAvg > 0.0 then pointWeight / hAvg else pointWeight

          fun splatPoint i =
            if i >= n then ()
            else
              let
                val p = getPos (ps, i)
                val nv = getNormalVec (ns, i)
                val wp = RealArray.sub (areaWeights, i)
                val tx = clampReal (0.0, Real.fromInt (nx - 1), (#x p - #minX box) * invHx)
                val ty = clampReal (0.0, Real.fromInt (ny - 1), (#y p - #minY box) * invHy)
                val tz = clampReal (0.0, Real.fromInt (nz - 1), (#z p - #minZ box) * invHz)
                val ix0 = Int.min (Real.floor tx, nx - 2)
                val iy0 = Int.min (Real.floor ty, ny - 2)
                val iz0 = Int.min (Real.floor tz, nz - 2)
                val fx = tx - Real.fromInt ix0
                val fy = ty - Real.fromInt iy0
                val fz = tz - Real.fromInt iz0
                val ox = 1.0 - fx
                val oy = 1.0 - fy
                val oz = 1.0 - fz
                val nxd = #dx nv
                val nyd = #dy nv
                val nzd = #dz nv

                fun addCorner (dx, dy, dz, wx, wy, wz, dWx, dWy, dWz) =
                  let
                    val idx = nodeIdx (ix0 + dx, iy0 + dy, iz0 + dz)
                    val phi = wx * wy * wz
                    val gx = dWx * wy * wz * invHx
                    val gy = wx * dWy * wz * invHy
                    val gz = wx * wy * dWz * invHz
                    val divContrib = wp * (gx * nxd + gy * nyd + gz * nzd)
                  in
                    RealArray.update (rhsArr, idx, RealArray.sub (rhsArr, idx) + divContrib);
                    RealArray.update (mPtsDiag, idx, RealArray.sub (mPtsDiag, idx) + alphaScale * wp * phi);
                    RealArray.update (densArr, idx, RealArray.sub (densArr, idx) + phi)
                  end
              in
                addCorner (0, 0, 0, ox, oy, oz, ~1.0, ~1.0, ~1.0);
                addCorner (1, 0, 0, fx, oy, oz,  1.0, ~1.0, ~1.0);
                addCorner (0, 1, 0, ox, fy, oz, ~1.0,  1.0, ~1.0);
                addCorner (1, 1, 0, fx, fy, oz,  1.0,  1.0, ~1.0);
                addCorner (0, 0, 1, ox, oy, fz, ~1.0, ~1.0,  1.0);
                addCorner (1, 0, 1, fx, oy, fz,  1.0, ~1.0,  1.0);
                addCorner (0, 1, 1, ox, fy, fz, ~1.0,  1.0,  1.0);
                addCorner (1, 1, 1, fx, fy, fz,  1.0,  1.0,  1.0);
                splatPoint (i + 1)
              end
          val () = splatPoint 0

          (* Assemble exact symmetric 7-point Laplacian + lumped M_pts in canonical CSR *)
          val kx = (hy * hz) * invHx
          val ky = (hx * hz) * invHy
          val kz = (hx * hy) * invHz
          val regEps = if pointWeight <= 1.0e~12 then 1.0e~8 * hAvg else 0.0

          val rowPtr = Array.array (totalNodes + 1, 0)
          val nnzEst = 7 * totalNodes
          val colIdxArr = Array.array (nnzEst, 0)
          val valArr = RealArray.array (nnzEst, 0.0)

          fun assembleGrid (iz, iy, ix, r, dst) =
            if iz >= nz then (Array.update (rowPtr, r, dst); dst)
            else if iy >= ny then assembleGrid (iz + 1, 0, 0, r, dst)
            else if ix >= nx then assembleGrid (iz, iy + 1, 0, r, dst)
            else
              let
                val d = ref (RealArray.sub (mPtsDiag, r) + regEps)
                val cur = ref dst
                fun pushOff (c, w) = (
                  Array.update (colIdxArr, !cur, c);
                  RealArray.update (valArr, !cur, ~w);
                  cur := !cur + 1;
                  d := !d + w
                )
                val () = (
                  Array.update (rowPtr, r, dst);
                  (* Columns in strictly ascending order: -Z, -Y, -X, diag, +X, +Y, +Z *)
                  if iz > 0 then pushOff (r - nx * ny, kz) else ();
                  if iy > 0 then pushOff (r - nx, ky) else ();
                  if ix > 0 then pushOff (r - 1, kx) else ()
                )
                val diagSlot = !cur
                val () = (
                  Array.update (colIdxArr, diagSlot, r);
                  RealArray.update (valArr, diagSlot, 0.0);
                  cur := diagSlot + 1;
                  if ix + 1 < nx then pushOff (r + 1, kx) else ();
                  if iy + 1 < ny then pushOff (r + nx, ky) else ();
                  if iz + 1 < nz then pushOff (r + nx * ny, kz) else ();
                  RealArray.update (valArr, diagSlot, !d)
                )
              in
                assembleGrid (iz, iy, ix + 1, r + 1, !cur)
              end
          val actualNnz = assembleGrid (0, 0, 0, 0, 0)
          val colIdx = Vector.tabulate (actualNnz, fn i => Array.sub (colIdxArr, i))
          val values = RealVector.tabulate (actualNnz, fn i => RealArray.sub (valArr, i))
          val matA = SparseMat.fromCsrReal {
            rows = totalNodes,
            cols = totalNodes,
            rowPtr = Array.vector rowPtr,
            colIdx = colIdx,
            values = values
          }
          val rhsTen = Tensor.fromRealVector ([totalNodes], RealArray.vector rhsArr)
          val maxCgIter = Int.max (500, 8 * nx)
          val cgOpts : SparseKrylov.options = {
            rtol = 1.0e~6,
            atol = 0.0,
            maxIter = maxCgIter,
            restart = #restart SparseKrylov.defaultOptions,
            outerK = #outerK SparseKrylov.defaultOptions,
            s = #s SparseKrylov.defaultOptions,
            ell = #ell SparseKrylov.defaultOptions,
            damp = #damp SparseKrylov.defaultOptions,
            btol = #btol SparseKrylov.defaultOptions,
            conlim = #conlim SparseKrylov.defaultOptions,
            precondSide = #precondSide SparseKrylov.defaultOptions,
            callback = NONE
          }
          val opA = LinearOp.fromSparse matA
          val precondOp =
            SparsePrecond.build SparsePrecond.PrecondIc0 matA
            handle SparseError.SparseError _ =>
              SparsePrecond.build SparsePrecond.PrecondJacobi matA
          val cgRes = SparseKrylov.cg cgOpts {a = opA, b = rhsTen, x0 = NONE, precond = SOME precondOp}
          val chiVec = Tensor.toRealVector (#solution cgRes)
          val chiGrid : MeshImplicit.sdf_grid = {
            bounds = box,
            nx = nx,
            ny = ny,
            nz = nz,
            values = chiVec
          }

          (* Compute weighted mean isovalue at sample points *)
          fun accumIso (i, num, den) =
            if i >= n then (if den > 0.0 then num / den else 0.0)
            else
              let
                val wp = RealArray.sub (areaWeights, i)
                val v = MeshImplicit.evalGrid (chiGrid, getPos (ps, i))
              in
                accumIso (i + 1, num + wp * v, den + wp)
              end
          val isoVal = accumIso (0, 0.0, 0.0)
          val rawMesh = MeshImplicit.marchingCubes {isoLevel = isoVal} chiGrid
        in
          case isoTrimDensity of
            NONE => Mesh.withName (rawMesh, SOME "screened_poisson")
          | SOME minDens =>
              let
                (* Smooth density grid slightly across 1 neighbor so surface vertices have positive support *)
                val smoothDens = RealArray.array (totalNodes, 0.0)
                fun smoothLoop (iz, iy, ix, r) =
                  if iz >= nz then ()
                  else if iy >= ny then smoothLoop (iz + 1, 0, 0, r)
                  else if ix >= nx then smoothLoop (iz, iy + 1, 0, r)
                  else
                    let
                      val c = RealArray.sub (densArr, r)
                      val sx =
                        (if ix > 0 then RealArray.sub (densArr, r - 1) else 0.0)
                        + (if ix + 1 < nx then RealArray.sub (densArr, r + 1) else 0.0)
                      val sy =
                        (if iy > 0 then RealArray.sub (densArr, r - nx) else 0.0)
                        + (if iy + 1 < ny then RealArray.sub (densArr, r + nx) else 0.0)
                      val sz =
                        (if iz > 0 then RealArray.sub (densArr, r - nx * ny) else 0.0)
                        + (if iz + 1 < nz then RealArray.sub (densArr, r + nx * ny) else 0.0)
                    in
                      RealArray.update (smoothDens, r, 0.5 * c + (sx + sy + sz) / 12.0);
                      smoothLoop (iz, iy, ix + 1, r + 1)
                    end
                val () = smoothLoop (0, 0, 0, 0)
                val densGrid : MeshImplicit.sdf_grid = {
                  bounds = box,
                  nx = nx,
                  ny = ny,
                  nz = nz,
                  values = RealArray.vector smoothDens
                }
                val tCount = Mesh.triangleCount rawMesh
                val keepTris = DynArray.new (tCount, 0)
                fun filterTris f =
                  if f >= tCount then ()
                  else
                    let
                      val (p0, p1, p2) = Mesh.trianglePositions (rawMesh, f)
                      val cent = {
                        x = (#x p0 + #x p1 + #x p2) / 3.0,
                        y = (#y p0 + #y p1 + #y p2) / 3.0,
                        z = (#z p0 + #z p1 + #z p2) / 3.0
                      }
                      val d = MeshImplicit.evalGrid (densGrid, cent)
                    in
                      if d >= minDens then DynArray.push (keepTris, f) else ();
                      filterTris (f + 1)
                    end
                val () = filterTris 0
                val trimmed = Mesh.extractSubmesh (rawMesh, DynArray.toVector keepTris)
              in
                Mesh.withName (trimmed, SOME "screened_poisson")
              end
        end
    end

  (* ---- Rigid ICP registration (Point-to-Point and Point-to-Plane) ---- *)

  fun solvePointToPlaneStep (inliers : (Geom3d.point3 * Geom3d.point3 * Geom3d.vec3) vector)
      : Geom3d.mat4 * real =
    let
      val m = Vector.length inliers
      val invM = 1.0 / Real.fromInt (Int.max (1, m))
      (* Center and scale coordinates so rotation and translation rows are both O(1)
         across micro-scale, macro-scale, and far-from-origin point clouds. *)
      val (sx, sy, sz) =
        Vector.foldl (fn ((q, _, _), (ax, ay, az)) => (ax + #x q, ay + #y q, az + #z q))
          (0.0, 0.0, 0.0) inliers
      val centX = sx * invM
      val centY = sy * invM
      val centZ = sz * invM
      val rmsSq =
        Vector.foldl (fn ((q, _, _), acc) =>
          let
            val dx = #x q - centX
            val dy = #y q - centY
            val dz = #z q - centZ
          in acc + dx * dx + dy * dy + dz * dz end) 0.0 inliers
      val scaleRaw = Math.sqrt (rmsSq * invM)
      val scale = if scaleRaw > 0.0 andalso Real.isFinite scaleRaw then scaleRaw else 1.0

      val ata = Array.array (36, 0.0)
      val atb = Array.array (6, 0.0)
      fun addAtA (r, c, v) = Array.update (ata, 6 * r + c, Array.sub (ata, 6 * r + c) + v)
      fun addAtB (r, v) = Array.update (atb, r, Array.sub (atb, r) + v)
      val jRow = Array.array (6, 0.0)

      fun accumIdx k =
        if k >= m then ()
        else
          let
            val (q, y, n) = Vector.sub (inliers, k)
            val qx = (#x q - centX) / scale
            val qy = (#y q - centY) / scale
            val qz = (#z q - centZ) / scale
            val yx = (#x y - centX) / scale
            val yy = (#y y - centY) / scale
            val yz = (#z y - centZ) / scale
            val cx = qy * #dz n - qz * #dy n
            val cy = qz * #dx n - qx * #dz n
            val cz = qx * #dy n - qy * #dx n
            val res = (qx - yx) * #dx n + (qy - yy) * #dy n + (qz - yz) * #dz n
            val () = (
              Array.update (jRow, 0, cx);
              Array.update (jRow, 1, cy);
              Array.update (jRow, 2, cz);
              Array.update (jRow, 3, #dx n);
              Array.update (jRow, 4, #dy n);
              Array.update (jRow, 5, #dz n)
            )
            fun rowLoop r =
              if r >= 6 then ()
              else
                let val jr = Array.sub (jRow, r)
                in
                  addAtB (r, ~(jr * res));
                  let
                    fun colLoop c =
                      if c >= 6 then ()
                      else (
                        addAtA (r, c, jr * Array.sub (jRow, c));
                        colLoop (c + 1)
                      )
                  in
                    colLoop r
                  end;
                  rowLoop (r + 1)
                end
          in
            rowLoop 0;
            accumIdx (k + 1)
          end
      val () = accumIdx 0

      (* Symmetrize upper triangle to lower triangle *)
      fun symLoop (r, c) =
        if r >= 6 then ()
        else if c >= r then symLoop (r + 1, 0)
        else (
          Array.update (ata, 6 * r + c, Array.sub (ata, 6 * c + r));
          symLoop (r, c + 1)
        )
      val () = symLoop (0, 0)

      val trace =
        Array.sub (ata, 0) + Array.sub (ata, 7) + Array.sub (ata, 14)
        + Array.sub (ata, 21) + Array.sub (ata, 28) + Array.sub (ata, 35)
      val baseDiag = Real.max (1.0, trace / 6.0)
      val dampTight = 1.0e~12 * baseDiag
      val dampSafe = 1.0e~8 * baseDiag

      fun solveWithDamp eps =
        let
          val mat = Tensor.tabulate TensorDtype.f64 ([6, 6], fn [r, c] =>
            Array.sub (ata, 6 * r + c) + (if r = c then eps else 0.0) | _ => 0.0)
          val rhs = Tensor.fromList TensorDtype.f64 ([6], List.tabulate (6, fn r => Array.sub (atb, r)))
          val v = Tensor.toVector (Lapack.solve (mat, rhs))
          val ok = Vector.all Real.isFinite v
        in
          if ok then SOME v else NONE
        end
        handle TensorError.TensorError _ => NONE

      val delta =
        case solveWithDamp dampTight of
          SOME v => v
        | NONE =>
            (case solveWithDamp dampSafe of
               SOME v => v
             | NONE => Vector.tabulate (6, fn _ => 0.0))

      val rx = Vector.sub (delta, 0)
      val ry = Vector.sub (delta, 1)
      val rz = Vector.sub (delta, 2)
      val tx = Vector.sub (delta, 3)
      val ty = Vector.sub (delta, 4)
      val tz = Vector.sub (delta, 5)
      val rotVec = {dx = rx, dy = ry, dz = rz}
      val ang = Geom3d.norm3 rotVec
      val rotQ =
        if ang <= 1.0e~15 then Geom3d.quatIdentity
        else Geom3d.quatFromAxisAngle (rotVec, ang)
      val rotCent = Geom3d.quatRotateVec (rotQ, {dx = centX, dy = centY, dz = centZ})
      val scaledShift = {dx = scale * tx, dy = scale * ty, dz = scale * tz}
      val worldTrans : Geom3d.vec3 = {
        dx = (centX - #dx rotCent) + #dx scaledShift,
        dy = (centY - #dy rotCent) + #dy scaledShift,
        dz = (centZ - #dz rotCent) + #dz scaledShift
      }
      val dXform = Geom3d.mat4Compose {
        translation = worldTrans,
        rotation = rotQ,
        scale = {dx = 1.0, dy = 1.0, dz = 1.0}
      }
      val stepMag = ang + Geom3d.norm3 scaledShift
    in
      (dXform, stepMag)
    end

  fun icp (opts : icp_options) {source : t, target : t} : icp_result =
    let
      val () =
        if #maxIterations opts < 0 then
          MeshError.fail (MeshError.Degenerate, "PC_BAD_ITERS",
            "icp maxIterations must be >= 0")
        else if not (Real.isFinite (#tolerance opts)) orelse #tolerance opts < 0.0 then
          MeshError.fail (MeshError.Degenerate, "PC_BAD_TOL",
            "icp tolerance must be finite and >= 0")
        else if not (Real.isFinite (#trimFraction opts))
                orelse #trimFraction opts <= 0.0
                orelse #trimFraction opts > 1.0
        then
          MeshError.fail (MeshError.Degenerate, "PC_BAD_TRIM",
            "icp trimFraction must be in (0, 1]")
        else
          case #maxCorrespondenceDist opts of
            NONE => ()
          | SOME d =>
              if not (Real.isFinite d) orelse d <= 0.0 then
                MeshError.fail (MeshError.Degenerate, "PC_BAD_MAX_DIST",
                  "icp maxCorrespondenceDist must be finite and > 0")
              else ()
      val targetNormsOpt =
        case #metric opts of
          PointToPoint => NONE
        | PointToPlane =>
            case #normals target of
              NONE =>
                MeshError.fail (MeshError.InvalidAttribute, "PC_MISSING_NORMALS",
                  "icp PointToPlane requires normals on target point cloud")
            | SOME ns => SOME ns

      val srcCount = pointCount source
      val dstCount = pointCount target
    in
      if srcCount = 0 orelse dstCount = 0 then {
        transform = #initialTransform opts,
        rmse = 0.0,
        inlierCount = 0,
        iterations = 0,
        converged = false
      } else
        let
          val targetKd = buildCloudKd target
          val srcPos = #positions source
          val dstPos = #positions target

          fun gatherCorrespondences (xform : Geom3d.mat4) : (int * int * real * Geom3d.point3) vector * real =
            let
              val pairs = DynArray.new (srcCount, (0, 0, 0.0, Geom3d.origin3))
              fun loop i =
                if i >= srcCount then ()
                else
                  let
                    val q = Geom3d.transformPoint4 (xform, getPos (srcPos, i))
                  in
                    (case MeshSpatial.kdNearest (targetKd, q) of
                       NONE => ()
                     | SOME (tIdx, d) =>
                         let
                           val ok =
                             case #maxCorrespondenceDist opts of
                               NONE => true
                             | SOME maxD => d <= maxD
                         in
                           if ok then DynArray.push (pairs, (i, tIdx, d, q)) else ()
                         end);
                    loop (i + 1)
                  end
              val () = loop 0
              val mAll = DynArray.length pairs
            in
              if mAll = 0 then (Vector.fromList [], 0.0)
              else
                let
                  val arr = Array.tabulate (mAll, fn k => DynArray.sub (pairs, k))
                  val keepCnt =
                    if #trimFraction opts >= 1.0 then mAll
                    else (
                      ArraySort.sort (fn ((_, _, d1, _), (_, _, d2, _)) => Real.compare (d1, d2)) arr;
                      Int.max (1, Real.floor (#trimFraction opts * Real.fromInt mAll))
                    )
                  fun sumD2 (k, acc) =
                    if k >= keepCnt then acc
                    else
                      let val (_, _, d, _) = Array.sub (arr, k)
                      in sumD2 (k + 1, acc + d * d) end
                  val rmse = Math.sqrt (sumD2 (0, 0.0) / Real.fromInt keepCnt)
                in
                  (Vector.tabulate (keepCnt, fn k => Array.sub (arr, k)), rmse)
                end
            end

          val tol = #tolerance opts
          val maxIters = #maxIterations opts

          fun iterate (iter : int, xform : Geom3d.mat4,
                       (corrs, rmse) : (int * int * real * Geom3d.point3) vector * real,
                       prevRmse : real option) : icp_result =
            let
              val k = Vector.length corrs
              val minRequired =
                case #metric opts of
                  PointToPoint => 3
                | PointToPlane => 6
            in
              if k < minRequired then {
                transform = xform,
                rmse = rmse,
                inlierCount = k,
                iterations = iter,
                converged = false
              } else if iter >= maxIters then {
                transform = xform,
                rmse = rmse,
                inlierCount = k,
                iterations = iter,
                converged =
                  case prevRmse of
                    NONE => rmse <= tol
                  | SOME pr => Real.abs (pr - rmse) <= tol
              } else
                let
                  val (dXform, stepMag) =
                    case #metric opts of
                      PointToPoint =>
                        let
                          val mob = Vector.tabulate (k, fn j => #4 (Vector.sub (corrs, j)))
                          val tgt = Vector.tabulate (k, fn j =>
                            getPos (dstPos, #2 (Vector.sub (corrs, j))))
                          val {rotation, translation, ...} = Geom3d.kabschAlign (mob, tgt)
                          val dx = Geom3d.mul4 (
                            Geom3d.translate4 (#dx translation, #dy translation, #dz translation),
                            rotation)
                          val ang =
                            let
                              val q = Geom3d.quatFromMat4 rotation
                              val s = Math.sqrt (#x q * #x q + #y q * #y q + #z q * #z q)
                            in
                              2.0 * Math.atan2 (s, Real.abs (#w q))
                            end
                          val step = Geom3d.norm3 translation + ang
                        in
                          (dx, step)
                        end
                    | PointToPlane =>
                        let
                          val ns = valOf targetNormsOpt
                          val pairs = Vector.tabulate (k, fn j =>
                            let val (_, tIdx, _, q) = Vector.sub (corrs, j)
                            in (q, getPos (dstPos, tIdx), getNormalVec (ns, tIdx)) end)
                        in
                          solvePointToPlaneStep pairs
                        end
                  val nextXform = Geom3d.mul4 (dXform, xform)
                  val nextPair as (nextCorrs, nextRmse) = gatherCorrespondences nextXform
                  val nextK = Vector.length nextCorrs
                  val rmseDelta = Real.abs (rmse - nextRmse)
                in
                  if stepMag <= tol orelse rmseDelta <= tol then {
                    transform = nextXform,
                    rmse = nextRmse,
                    inlierCount = nextK,
                    iterations = iter + 1,
                    converged = true
                  } else if iter + 1 >= maxIters then {
                    transform = nextXform,
                    rmse = nextRmse,
                    inlierCount = nextK,
                    iterations = iter + 1,
                    converged = rmseDelta <= tol
                  } else
                    iterate (iter + 1, nextXform, nextPair, SOME rmse)
                end
            end
          val initPair = gatherCorrespondences (#initialTransform opts)
        in
          iterate (0, #initialTransform opts, initPair, NONE)
        end
    end
end
