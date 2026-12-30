(* Volumetric signed-distance grids, analytical SDF combinators, mesh-to-SDF
   voxelization, topologically consistent Chernyaev/Lewiner Marching Cubes 33,
   sharp-feature QEF Dual Contouring, and greedy binary voxel meshing. *)

(* Implements: MESH_IMPLICIT *)
structure MeshImplicit :> MESH_IMPLICIT =
struct
  type sdf_grid = {
    bounds : Geom3d.box3,
    nx : int,
    ny : int,
    nz : int,
    values : RealVector.vector
  }

  type voxel_grid = {
    bounds : Geom3d.box3,
    nx : int,
    ny : int,
    nz : int,
    occupied : Word8Vector.vector
  }

  type affine_sdf_grid = {
    counts : int * int * int,
    origin : Geom3d.vec3,
    axes : Geom3d.vec3 * Geom3d.vec3 * Geom3d.vec3,
    values : RealVector.vector,
    limits : MeshLimits.limits
  }

  (* ---- Numeric and validation helpers ---- *)

  fun clamp (lo : real, hi : real, x : real) : real =
    Real.max (lo, Real.min (hi, x))

  fun isFinitePt3 ({x, y, z} : Geom3d.point3) : bool =
    Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z

  fun isFiniteVec3 ({dx, dy, dz} : Geom3d.vec3) : bool =
    Real.isFinite dx andalso Real.isFinite dy andalso Real.isFinite dz

  fun isFiniteBox3 ({minX, minY, minZ, maxX, maxY, maxZ} : Geom3d.box3) : bool =
    Real.isFinite minX andalso Real.isFinite minY andalso Real.isFinite minZ
    andalso Real.isFinite maxX andalso Real.isFinite maxY andalso Real.isFinite maxZ
    andalso minX <= maxX andalso minY <= maxY andalso minZ <= maxZ

  fun checkBox3 (code : string, b : Geom3d.box3) : unit =
    if isFiniteBox3 b then ()
    else MeshError.fail (MeshError.Degenerate, code, "invalid or non-finite bounding box")

  fun checkGridDims (code : string, nx : int, ny : int, nz : int) : unit =
    if nx < 1 orelse ny < 1 orelse nz < 1 then
      MeshError.fail (MeshError.Degenerate, code, "grid dimensions must be >= 1")
    else ()

  fun checkSdfGrid (g : sdf_grid) : unit =
    let
      val nx = #nx g
      val ny = #ny g
      val nz = #nz g
      val () = checkGridDims ("IMPLICIT_GRID_DIM", nx, ny, nz)
      val () = checkBox3 ("IMPLICIT_GRID_BOUNDS", #bounds g)
      val total = IntInf.* (IntInf.fromInt nx, IntInf.* (IntInf.fromInt ny, IntInf.fromInt nz))
      val vLen = IntInf.fromInt (RealVector.length (#values g))
    in
      if total <> vLen then
        MeshError.fail (MeshError.InvalidAttribute, "IMPLICIT_GRID_LENGTH",
          "sdf_grid values length does not match nx * ny * nz")
      else ()
    end

  fun checkVoxelGrid (vg : voxel_grid) : unit =
    let
      val nx = #nx vg
      val ny = #ny vg
      val nz = #nz vg
      val () = checkGridDims ("IMPLICIT_VOXEL_DIM", nx, ny, nz)
      val () = checkBox3 ("IMPLICIT_VOXEL_BOUNDS", #bounds vg)
      val total = IntInf.* (IntInf.fromInt nx, IntInf.* (IntInf.fromInt ny, IntInf.fromInt nz))
      val oLen = IntInf.fromInt (Word8Vector.length (#occupied vg))
    in
      if total <> oLen then
        MeshError.fail (MeshError.InvalidAttribute, "IMPLICIT_VOXEL_LENGTH",
          "voxel_grid occupied length does not match nx * ny * nz")
      else ()
    end

  fun gridIndex (nx : int, ny : int, ix : int, iy : int, iz : int) : int =
    ix + nx * (iy + ny * iz)

  fun hypot2 (a : real, b : real) : real =
    let
      val aa = Real.abs a
      val bb = Real.abs b
      val (hi, lo) = if aa >= bb then (aa, bb) else (bb, aa)
    in
      if Real.== (hi, 0.0) then 0.0
      else
        let val r = lo / hi
        in hi * Math.sqrt (1.0 + r * r) end
    end

  (* ---- Analytical SDF primitives and CSG combinators ---- *)

  fun sdfSphere {center : Geom3d.point3, radius : real} (p : Geom3d.point3) : real =
    Geom3d.dist3 (p, center) - radius

  fun sdfBox {center : Geom3d.point3, halfExtents : Geom3d.vec3} (p : Geom3d.point3) : real =
    let
      val qx = Real.abs (#x p - #x center) - #dx halfExtents
      val qy = Real.abs (#y p - #y center) - #dy halfExtents
      val qz = Real.abs (#z p - #z center) - #dz halfExtents
      val ox = Real.max (qx, 0.0)
      val oy = Real.max (qy, 0.0)
      val oz = Real.max (qz, 0.0)
      val outDist = Geom3d.norm3 {dx = ox, dy = oy, dz = oz}
      val inDist = Real.min (Real.max (qx, Real.max (qy, qz)), 0.0)
    in
      outDist + inDist
    end

  fun sdfTorus {center : Geom3d.point3, majorRadius : real, minorRadius : real} (p : Geom3d.point3) : real =
    let
      val dx = #x p - #x center
      val dy = #y p - #y center
      val dz = #z p - #z center
      val qx = hypot2 (dx, dz) - majorRadius
    in
      hypot2 (qx, dy) - minorRadius
    end

  fun sdfCapsule {a : Geom3d.point3, b : Geom3d.point3, radius : real} (p : Geom3d.point3) : real =
    let
      val pa = Geom3d.diff3 (p, a)
      val ba = Geom3d.diff3 (b, a)
      val len = Geom3d.norm3 ba
      val h =
        if len <= 0.0 orelse not (Real.isFinite len) then 0.0
        else
          let val u = Geom3d.normalize3 ba
          in clamp (0.0, 1.0, Geom3d.dot3 (pa, u) / len) end
      val d = Geom3d.subVec3 (pa, Geom3d.scale3 (h, ba))
    in
      Geom3d.norm3 d - radius
    end

  fun sdfUnion (f, g) p = Real.min (f p, g p)

  fun sdfIntersect (f, g) p = Real.max (f p, g p)

  fun sdfDiff (f, g) p = Real.max (f p, ~(g p))

  fun checkBlendK (k : real) : unit =
    if not (Real.isFinite k) orelse k < 0.0 then
      MeshError.fail (MeshError.Degenerate, "IMPLICIT_INVALID_K",
        "smooth CSG blend radius k must be finite and >= 0")
    else ()

  fun smoothMinVal (k : real, a : real, b : real) : real =
    if k <= 0.0 then Real.min (a, b)
    else
      let
        val h = Real.max (k - Real.abs (a - b), 0.0) / k
      in
        Real.min (a, b) - h * h * k * 0.25
      end

  fun smoothMaxVal (k : real, a : real, b : real) : real =
    if k <= 0.0 then Real.max (a, b)
    else
      let
        val h = Real.max (k - Real.abs (a - b), 0.0) / k
      in
        Real.max (a, b) + h * h * k * 0.25
      end

  fun sdfSmoothUnion k (f, g) p =
    (checkBlendK k; smoothMinVal (k, f p, g p))

  fun sdfSmoothIntersect k (f, g) p =
    (checkBlendK k; smoothMaxVal (k, f p, g p))

  fun sdfSmoothDiff k (f, g) p =
    (checkBlendK k; smoothMaxVal (k, f p, ~(g p)))

  (* ---- Grid sampling, interpolation, and mesh voxelization ---- *)

  fun samplePosAt (b : Geom3d.box3, nx : int, ny : int, nz : int,
                   ix : int, iy : int, iz : int) : Geom3d.point3 =
    let
      val fx = if nx <= 1 then 0.0 else Real.fromInt ix / Real.fromInt (nx - 1)
      val fy = if ny <= 1 then 0.0 else Real.fromInt iy / Real.fromInt (ny - 1)
      val fz = if nz <= 1 then 0.0 else Real.fromInt iz / Real.fromInt (nz - 1)
    in {
      x = #minX b + fx * (#maxX b - #minX b),
      y = #minY b + fy * (#maxY b - #minY b),
      z = #minZ b + fz * (#maxZ b - #minZ b)
    } end

  fun sampleSdf {limits, bounds, nx, ny, nz} (f : Geom3d.point3 -> real) : sdf_grid =
    let
      val () = MeshLimits.validate limits
      val () = MeshLimits.checkVoxelCells (limits, nx, ny, nz)
      val () = checkGridDims ("IMPLICIT_GRID_DIM", nx, ny, nz)
      val () = checkBox3 ("IMPLICIT_GRID_BOUNDS", bounds)
      val total = nx * ny * nz
      val arr = RealArray.array (total, 0.0)
      val dx = if nx <= 1 then 0.0 else (#maxX bounds - #minX bounds) / Real.fromInt (nx - 1)
      val dy = if ny <= 1 then 0.0 else (#maxY bounds - #minY bounds) / Real.fromInt (ny - 1)
      val dz = if nz <= 1 then 0.0 else (#maxZ bounds - #minZ bounds) / Real.fromInt (nz - 1)
      val minX = #minX bounds
      val minY = #minY bounds
      val minZ = #minZ bounds
      fun loopZ (iz, offZ) =
        if iz >= nz then ()
        else
          let
            val z = minZ + Real.fromInt iz * dz
            fun loopY (iy, offY) =
              if iy >= ny then ()
              else
                let
                  val y = minY + Real.fromInt iy * dy
                  fun loopX ix =
                    if ix >= nx then ()
                    else
                      let
                        val x = minX + Real.fromInt ix * dx
                        val v = f {x = x, y = y, z = z}
                      in
                        if not (Real.isFinite v) then
                          MeshError.fail (MeshError.Degenerate, "IMPLICIT_NONFINITE_SDF",
                            "sampleSdf received non-finite scalar value")
                        else
                          (RealArray.update (arr, offY + ix, v); loopX (ix + 1))
                      end
                in
                  loopX 0;
                  loopY (iy + 1, offY + nx)
                end
          in
            loopY (0, offZ);
            loopZ (iz + 1, offZ + nx * ny)
          end
      val () = loopZ (0, 0)
    in {
      bounds = bounds,
      nx = nx,
      ny = ny,
      nz = nz,
      values = RealArray.vector arr
    } end

  fun evalGrid (g : sdf_grid, p : Geom3d.point3) : real =
    let
      val () = checkSdfGrid g
      val () =
        if isFinitePt3 p then ()
        else MeshError.fail (MeshError.Degenerate, "IMPLICIT_NONFINITE_PT",
          "evalGrid query point is non-finite")
      val b = #bounds g
      val nx = #nx g
      val ny = #ny g
      val nz = #nz g
      val vals = #values g

      fun axisCoord (v, lo, hi, n) =
        if n <= 1 orelse hi <= lo then (0, 0, 0.0)
        else
          let
            val span = hi - lo
            val u =
              if Real.isFinite span then clamp (0.0, 1.0, (v - lo) / span)
              else
                let val hs = hi * 0.5 - lo * 0.5
                in
                  if hs > 0.0 andalso Real.isFinite hs then
                    clamp (0.0, 1.0, (v * 0.5 - lo * 0.5) / hs)
                  else 0.0
                end
            val t = u * Real.fromInt (n - 1)
            val i0 =
              if not (Real.isFinite t) orelse t <= 0.0 then 0
              else if t >= Real.fromInt (n - 2) then n - 2
              else Int.min (Real.floor t, n - 2)
            val i1 = i0 + 1
            val frac = clamp (0.0, 1.0, t - Real.fromInt i0)
          in
            (i0, i1, frac)
          end

      val (ix0, ix1, fx) = axisCoord (#x p, #minX b, #maxX b, nx)
      val (iy0, iy1, fy) = axisCoord (#y p, #minY b, #maxY b, ny)
      val (iz0, iz1, fz) = axisCoord (#z p, #minZ b, #maxZ b, nz)

      fun at (x, y, z) = RealVector.sub (vals, gridIndex (nx, ny, x, y, z))
      val c000 = at (ix0, iy0, iz0)
      val c100 = at (ix1, iy0, iz0)
      val c010 = at (ix0, iy1, iz0)
      val c110 = at (ix1, iy1, iz0)
      val c001 = at (ix0, iy0, iz1)
      val c101 = at (ix1, iy0, iz1)
      val c011 = at (ix0, iy1, iz1)
      val c111 = at (ix1, iy1, iz1)

      val c00 = c000 + fx * (c100 - c000)
      val c10 = c010 + fx * (c110 - c010)
      val c01 = c001 + fx * (c101 - c001)
      val c11 = c011 + fx * (c111 - c011)

      val c0 = c00 + fy * (c10 - c00)
      val c1 = c01 + fy * (c11 - c01)
    in
      c0 + fz * (c1 - c0)
    end

  fun gradGrid (g : sdf_grid, p : Geom3d.point3) : Geom3d.vec3 =
    let
      val () = checkSdfGrid g
      val () =
        if isFinitePt3 p then ()
        else MeshError.fail (MeshError.Degenerate, "IMPLICIT_NONFINITE_PT",
          "gradGrid query point is non-finite")
      val b = #bounds g
      val nx = #nx g
      val ny = #ny g
      val nz = #nz g
      val cx = clamp (#minX b, #maxX b, #x p)
      val cy = clamp (#minY b, #maxY b, #y p)
      val cz = clamp (#minZ b, #maxZ b, #z p)
      val ex = if nx > 1 andalso #maxX b > #minX b then 0.5 * (#maxX b - #minX b) / Real.fromInt (nx - 1) else 0.0
      val ey = if ny > 1 andalso #maxY b > #minY b then 0.5 * (#maxY b - #minY b) / Real.fromInt (ny - 1) else 0.0
      val ez = if nz > 1 andalso #maxZ b > #minZ b then 0.5 * (#maxZ b - #minZ b) / Real.fromInt (nz - 1) else 0.0

      val xHi = Real.min (#maxX b, cx + ex)
      val xLo = Real.max (#minX b, cx - ex)
      val gx =
        if xHi > xLo then
          (evalGrid (g, {x = xHi, y = cy, z = cz}) - evalGrid (g, {x = xLo, y = cy, z = cz})) / (xHi - xLo)
        else 0.0

      val yHi = Real.min (#maxY b, cy + ey)
      val yLo = Real.max (#minY b, cy - ey)
      val gy =
        if yHi > yLo then
          (evalGrid (g, {x = cx, y = yHi, z = cz}) - evalGrid (g, {x = cx, y = yLo, z = cz})) / (yHi - yLo)
        else 0.0

      val zHi = Real.min (#maxZ b, cz + ez)
      val zLo = Real.max (#minZ b, cz - ez)
      val gz =
        if zHi > zLo then
          (evalGrid (g, {x = cx, y = cy, z = zHi}) - evalGrid (g, {x = cx, y = cy, z = zLo})) / (zHi - zLo)
        else 0.0
    in
      {dx = gx, dy = gy, dz = gz}
    end

  fun meshToSdf {limits, resolution, padding, bounds} (bvh : MeshBvh.t) : sdf_grid =
    let
      val () = MeshLimits.validate limits
      val () = MeshLimits.checkVoxelCells (limits, resolution, resolution, resolution)
      val () =
        if resolution < 2 then
          MeshError.fail (MeshError.Degenerate, "IMPLICIT_BAD_RESOLUTION",
            "meshToSdf resolution must be >= 2")
        else ()
      val () =
        if not (Real.isFinite padding) orelse padding < 0.0 then
          MeshError.fail (MeshError.Degenerate, "IMPLICIT_BAD_PADDING",
            "meshToSdf padding must be finite and >= 0")
        else ()
      val box =
        case bounds of
          SOME b => (checkBox3 ("IMPLICIT_GRID_BOUNDS", b); b)
        | NONE =>
            case MeshBvh.bounds bvh of
              Geom3d.EmptyBox3 =>
                MeshError.fail (MeshError.Degenerate, "IMPLICIT_EMPTY_MESH",
                  "meshToSdf called on empty BVH with bounds = NONE")
            | Geom3d.Box3 b =>
                let
                  val pb = Geom3d.padBox3 padding b
                  val eps = 1.0e~5
                  fun fixSpan (lo, hi) =
                    if hi - lo <= eps then
                      let val mid = 0.5 * (lo + hi)
                      in (mid - 0.5, mid + 0.5) end
                    else (lo, hi)
                  val (x0, x1) = fixSpan (#minX pb, #maxX pb)
                  val (y0, y1) = fixSpan (#minY pb, #maxY pb)
                  val (z0, z1) = fixSpan (#minZ pb, #maxZ pb)
                in
                  {minX = x0, minY = y0, minZ = z0, maxX = x1, maxY = y1, maxZ = z1}
                end
    in
      sampleSdf {
        limits = limits,
        bounds = box,
        nx = resolution,
        ny = resolution,
        nz = resolution
      } (fn p => MeshBvh.signedDistance (bvh, p))
    end

  (* ---- Triangle-AABB intersection (Akenine-Moller SAT) ---- *)

  fun triBoxOverlap (center : Geom3d.point3, half : Geom3d.vec3,
                     p0 : Geom3d.point3, p1 : Geom3d.point3, p2 : Geom3d.point3) : bool =
    let
      val v0x = #x p0 - #x center val v0y = #y p0 - #y center val v0z = #z p0 - #z center
      val v1x = #x p1 - #x center val v1y = #y p1 - #y center val v1z = #z p1 - #z center
      val v2x = #x p2 - #x center val v2y = #y p2 - #y center val v2z = #z p2 - #z center
      val hx = #dx half val hy = #dy half val hz = #dz half

      (* 3 AABB face-normal axes *)
      val minX = Real.min (v0x, Real.min (v1x, v2x))
      val maxX = Real.max (v0x, Real.max (v1x, v2x))
      val minY = Real.min (v0y, Real.min (v1y, v2y))
      val maxY = Real.max (v0y, Real.max (v1y, v2y))
      val minZ = Real.min (v0z, Real.min (v1z, v2z))
      val maxZ = Real.max (v0z, Real.max (v1z, v2z))
    in
      if minX > hx orelse maxX < ~hx orelse
         minY > hy orelse maxY < ~hy orelse
         minZ > hz orelse maxZ < ~hz
      then false
      else
        let
          val e0x = v1x - v0x val e0y = v1y - v0y val e0z = v1z - v0z
          val e1x = v2x - v1x val e1y = v2y - v1y val e1z = v2z - v1z
          val e2x = v0x - v2x val e2y = v0y - v2y val e2z = v0z - v2z

          fun axisTest (ax : real, ay : real, az : real) : bool =
            let
              val p0v = ax * v0x + ay * v0y + az * v0z
              val p1v = ax * v1x + ay * v1y + az * v1z
              val p2v = ax * v2x + ay * v2y + az * v2z
              val r = hx * Real.abs ax + hy * Real.abs ay + hz * Real.abs az
              val pMin = Real.min (p0v, Real.min (p1v, p2v))
              val pMax = Real.max (p0v, Real.max (p1v, p2v))
            in
              not (pMin > r orelse pMax < ~r)
            end

          (* Triangle normal plane *)
          val nx = e0y * e1z - e0z * e1y
          val ny = e0z * e1x - e0x * e1z
          val nz = e0x * e1y - e0y * e1x
          val d = nx * v0x + ny * v0y + nz * v0z
          val rn = hx * Real.abs nx + hy * Real.abs ny + hz * Real.abs nz
        in
          Real.abs d <= rn
          andalso axisTest (0.0, ~e0z, e0y) andalso axisTest (e0z, 0.0, ~e0x) andalso axisTest (~e0y, e0x, 0.0)
          andalso axisTest (0.0, ~e1z, e1y) andalso axisTest (e1z, 0.0, ~e1x) andalso axisTest (~e1y, e1x, 0.0)
          andalso axisTest (0.0, ~e2z, e2y) andalso axisTest (e2z, 0.0, ~e2x) andalso axisTest (~e2y, e2x, 0.0)
        end
    end

  (* ---- Mesh voxelization and greedy voxel meshing ---- *)

  fun voxelize {limits, resolution, solid} (m : Mesh.t) : voxel_grid =
    let
      val () = MeshLimits.validate limits
      val () = MeshLimits.checkVoxelCells (limits, resolution, resolution, resolution)
      val () =
        if resolution < 1 then
          MeshError.fail (MeshError.Degenerate, "IMPLICIT_BAD_RESOLUTION",
            "voxelize resolution must be >= 1")
        else ()
    in
      case Mesh.bounds m of
        Geom3d.EmptyBox3 =>
          {
            bounds = {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 0.0, maxY = 0.0, maxZ = 0.0},
            nx = 1,
            ny = 1,
            nz = 1,
            occupied = Word8Vector.fromList [0w0]
          }
      | Geom3d.Box3 b =>
          let
            val spanX = #maxX b - #minX b
            val spanY = #maxY b - #minY b
            val spanZ = #maxZ b - #minZ b
            val maxSpan = Real.max (spanX, Real.max (spanY, spanZ))
            val h = if maxSpan <= 0.0 then 1.0 else maxSpan / Real.fromInt resolution
            fun dimFor span =
              if span <= 0.0 then 1
              else Int.min (resolution, Int.max (1, Real.ceil (span / h)))
            val nx = dimFor spanX
            val ny = dimFor spanY
            val nz = dimFor spanZ
            val () = MeshLimits.checkVoxelCells (limits, nx, ny, nz)

            fun centeredRange (lo, hi, n) =
              let
                val mid = 0.5 * (lo + hi)
                val halfLen = 0.5 * Real.fromInt n * h
              in
                (mid - halfLen, mid + halfLen)
              end
            val (minX, maxX) = centeredRange (#minX b, #maxX b, nx)
            val (minY, maxY) = centeredRange (#minY b, #maxY b, ny)
            val (minZ, maxZ) = centeredRange (#minZ b, #maxZ b, nz)
            val gridBox = {minX = minX, minY = minY, minZ = minZ, maxX = maxX, maxY = maxY, maxZ = maxZ}

            val occ = Word8Array.array (nx * ny * nz, 0w0)
            val half = {dx = 0.5 * h, dy = 0.5 * h, dz = 0.5 * h}
            val invH = 1.0 / h
            fun safeCellIdx (v : real, lo : real, lim : int) : int =
              let
                val t =
                  if Real.isFinite invH then (v - lo) * invH
                  else (v - lo) / h
              in
                if not (Real.isFinite t) orelse t <= 0.0 then 0
                else if t >= Real.fromInt (lim - 1) then lim - 1
                else Int.max (0, Int.min (lim - 1, Real.floor t))
              end

            (* Surface voxelization via triangle AABB overlap *)
            val tCount = Mesh.triangleCount m
            fun markTri t =
              if t >= tCount then ()
              else
                let
                  val (p0, p1, p2) = Mesh.trianglePositions (m, t)
                  val tMinX = Real.min (#x p0, Real.min (#x p1, #x p2))
                  val tMaxX = Real.max (#x p0, Real.max (#x p1, #x p2))
                  val tMinY = Real.min (#y p0, Real.min (#y p1, #y p2))
                  val tMaxY = Real.max (#y p0, Real.max (#y p1, #y p2))
                  val tMinZ = Real.min (#z p0, Real.min (#z p1, #z p2))
                  val tMaxZ = Real.max (#z p0, Real.max (#z p1, #z p2))
                  val ix0 = safeCellIdx (tMinX, minX, nx)
                  val ix1 = safeCellIdx (tMaxX, minX, nx)
                  val iy0 = safeCellIdx (tMinY, minY, ny)
                  val iy1 = safeCellIdx (tMaxY, minY, ny)
                  val iz0 = safeCellIdx (tMinZ, minZ, nz)
                  val iz1 = safeCellIdx (tMaxZ, minZ, nz)
                  fun loopZ iz =
                    if iz > iz1 then ()
                    else
                      let
                        val cz = minZ + (Real.fromInt iz + 0.5) * h
                        fun loopY iy =
                          if iy > iy1 then ()
                          else
                            let
                              val cy = minY + (Real.fromInt iy + 0.5) * h
                              fun loopX ix =
                                if ix > ix1 then ()
                                else
                                  let
                                    val cx = minX + (Real.fromInt ix + 0.5) * h
                                  in
                                    if triBoxOverlap ({x = cx, y = cy, z = cz}, half, p0, p1, p2) then
                                      Word8Array.update (occ, gridIndex (nx, ny, ix, iy, iz), 0w1)
                                    else ();
                                    loopX (ix + 1)
                                  end
                            in
                              loopX ix0;
                              loopY (iy + 1)
                            end
                      in
                        loopY iy0;
                        loopZ (iz + 1)
                      end
                in
                  loopZ iz0;
                  markTri (t + 1)
                end
            val () = markTri 0

            (* Solid fill via Z-column BVH ray parity + pointInMesh fallback *)
            val () =
              if not solid then ()
              else
                let
                  val bvh = MeshBvh.build MeshBvh.defaultMode m
                  val rayZStart = minZ - h
                  val rayZEnd = maxZ + h
                  val maxT = rayZEnd - rayZStart
                  fun fillCol (ix, iy) =
                    let
                      val cx = minX + (Real.fromInt ix + 0.5) * h
                      val cy = minY + (Real.fromInt iy + 0.5) * h
                      val ray : Geom3d.ray3 = {
                        origin = {x = cx, y = cy, z = rayZStart},
                        dir = Geom3d.unitZ
                      }
                      val hits = MeshBvh.rayAllHits {
                        ray = ray, tMin = 0.0, tMax = maxT, cullBackface = false
                      } bvh
                      fun countParity (hList, n) =
                        case hList of
                          [] => n
                        | _ :: rest => countParity (rest, n + 1)
                      val nHits = countParity (hits, 0)
                      val hitEps = 1.0e~7 * Real.max (h, maxT)
                      fun hasCoincidentHits (hs : MeshBvh.ray_hit list) : bool =
                        case hs of
                          [] => false
                        | [_] => false
                        | h1 :: (rest as h2 :: _) =>
                            if #t h2 - #t h1 <= hitEps then true
                            else hasCoincidentHits rest
                    in
                      if nHits = 0 then ()
                      else if nHits mod 2 = 0 andalso not (hasCoincidentHits hits) then
                        let
                          fun walkZ (iz, inside, remHits : MeshBvh.ray_hit list) =
                            if iz >= nz then ()
                            else
                              let
                                val cz = minZ + (Real.fromInt iz + 0.5) * h
                                fun advanceHits (hs, curIn) =
                                  case hs of
                                    [] => ([], curIn)
                                  | hit :: rest =>
                                      if #z (#point hit) <= cz then advanceHits (rest, not curIn)
                                      else (hs, curIn)
                                val (nextHits, nowIn) = advanceHits (remHits, inside)
                              in
                                if nowIn then
                                  Word8Array.update (occ, gridIndex (nx, ny, ix, iy, iz), 0w1)
                                else ();
                                walkZ (iz + 1, nowIn, nextHits)
                              end
                        in
                          walkZ (0, false, hits)
                        end
                      else
                        let
                          fun walkPointIn iz =
                            if iz >= nz then ()
                            else
                              let
                                val cz = minZ + (Real.fromInt iz + 0.5) * h
                              in
                                if Word8Array.sub (occ, gridIndex (nx, ny, ix, iy, iz)) = 0w0
                                   andalso MeshBvh.pointInMesh (bvh, {x = cx, y = cy, z = cz})
                                then Word8Array.update (occ, gridIndex (nx, ny, ix, iy, iz), 0w1)
                                else ();
                                walkPointIn (iz + 1)
                              end
                        in
                          walkPointIn 0
                        end
                    end
                  fun colY iy =
                    if iy >= ny then ()
                    else
                      let
                        fun colX ix =
                          if ix >= nx then ()
                          else (fillCol (ix, iy); colX (ix + 1))
                      in
                        colX 0;
                        colY (iy + 1)
                      end
                in
                  colY 0
                end
          in
            {
              bounds = gridBox,
              nx = nx,
              ny = ny,
              nz = nz,
              occupied = Word8Array.vector occ
            }
          end
    end

  fun voxelGridToMesh (vg : voxel_grid) : Mesh.t =
    let
      val () = checkVoxelGrid vg
      val nx = #nx vg
      val ny = #ny vg
      val nz = #nz vg
      val b = #bounds vg
      val occ = #occupied vg
      val dx = (#maxX b - #minX b) / Real.fromInt nx
      val dy = (#maxY b - #minY b) / Real.fromInt ny
      val dz = (#maxZ b - #minZ b) / Real.fromInt nz

      fun isOcc (ix, iy, iz) =
        if ix < 0 orelse ix >= nx orelse iy < 0 orelse iy >= ny orelse iz < 0 orelse iz >= nz then
          false
        else
          Word8Vector.sub (occ, gridIndex (nx, ny, ix, iy, iz)) <> 0w0

      val builder = Mesh.newBuilder ()
      val cnx = nx + 1
      val cny = ny + 1
      val cornerIds = Array.array ((nx + 1) * (ny + 1) * (nz + 1), ~1)

      fun getCorner (cx, cy, cz) =
        let
          val cid = cx + cnx * (cy + cny * cz)
          val existing = Array.sub (cornerIds, cid)
        in
          if existing >= 0 then existing
          else
            let
              val pt : Geom3d.point3 = {
                x = #minX b + Real.fromInt cx * dx,
                y = #minY b + Real.fromInt cy * dy,
                z = #minZ b + Real.fromInt cz * dz
              }
              val vid = Mesh.addVertex (builder, pt)
            in
              Array.update (cornerIds, cid, vid);
              vid
            end
        end

      (* Axis d: 0 = X, 1 = Y, 2 = Z; dir: +1 or -1 *)
      fun sweepAxis (d : int, dir : int) =
        let
          val (nD, nU, nV) =
            case d of
              0 => (nx, ny, nz)
            | 1 => (ny, nz, nx)
            | _ => (nz, nx, ny)
          val mask = Array.array (nU * nV, false)
          fun mapCoord (k, u, v) =
            case d of
              0 => (k, u, v)
            | 1 => (v, k, u)
            | _ => (u, v, k)
          fun sweepSlice k =
            if k >= nD then ()
            else
              let
                fun fillMask (iv, iu) =
                  if iv >= nV then ()
                  else if iu >= nU then fillMask (iv + 1, 0)
                  else
                    let
                      val (x0, y0, z0) = mapCoord (k, iu, iv)
                      val (x1, y1, z1) = mapCoord (k + dir, iu, iv)
                      val exposed = isOcc (x0, y0, z0) andalso not (isOcc (x1, y1, z1))
                    in
                      Array.update (mask, iv * nU + iu, exposed);
                      fillMask (iv, iu + 1)
                    end
                val () = fillMask (0, 0)
                val slicePos = if dir > 0 then k + 1 else k

                fun greedy (iv, iu) =
                  if iv >= nV then ()
                  else if iu >= nU then greedy (iv + 1, 0)
                  else if not (Array.sub (mask, iv * nU + iu)) then greedy (iv, iu + 1)
                  else
                    let
                      fun findW w =
                        if iu + w < nU andalso Array.sub (mask, iv * nU + iu + w) then findW (w + 1)
                        else w
                      val w = findW 1
                      fun rowOk j =
                        let
                          fun chk i =
                            if i >= iu + w then true
                            else if Array.sub (mask, j * nU + i) then chk (i + 1)
                            else false
                        in
                          chk iu
                        end
                      fun findH h =
                        if iv + h < nV andalso rowOk (iv + h) then findH (h + 1)
                        else h
                      val h = findH 1
                      fun clearRect (j, i) =
                        if j >= iv + h then ()
                        else if i >= iu + w then clearRect (j + 1, iu)
                        else (Array.update (mask, j * nU + i, false); clearRect (j, i + 1))
                      val () = clearRect (iv, iu)

                      val (ax0, ay0, az0) = mapCoord (slicePos, iu, iv)
                      val (ax1, ay1, az1) = mapCoord (slicePos, iu + w, iv)
                      val (ax2, ay2, az2) = mapCoord (slicePos, iu + w, iv + h)
                      val (ax3, ay3, az3) = mapCoord (slicePos, iu, iv + h)
                      val q0 = getCorner (ax0, ay0, az0)
                      val q1 = getCorner (ax1, ay1, az1)
                      val q2 = getCorner (ax2, ay2, az2)
                      val q3 = getCorner (ax3, ay3, az3)
                    in
                      (* Note: (u -> v) matches (+Y x +Z = +X), (+Z x +X = +Y), (+X x +Y = +Z) *)
                      if dir > 0 then (
                        Mesh.addTriangle (builder, q0, q1, q2);
                        Mesh.addTriangle (builder, q0, q2, q3)
                      ) else (
                        Mesh.addTriangle (builder, q0, q2, q1);
                        Mesh.addTriangle (builder, q0, q3, q2)
                      );
                      greedy (iv, iu + w)
                    end
              in
                greedy (0, 0);
                sweepSlice (k + 1)
              end
        in
          sweepSlice 0
        end
      val () = (
        sweepAxis (0, 1); sweepAxis (0, ~1);
        sweepAxis (1, 1); sweepAxis (1, ~1);
        sweepAxis (2, 1); sweepAxis (2, ~1)
      )
    in
      Mesh.finishBuilder (SOME "voxel_grid") builder
    end

  (* ---- Chernyaev / Lewiner Marching Cubes 33 ---- *)

  (* Cube vertex coordinates in {0, 1}^3:
       0:(0,0,0), 1:(1,0,0), 2:(1,1,0), 3:(0,1,0),
       4:(0,0,1), 5:(1,0,1), 6:(1,1,1), 7:(0,1,1) *)

  val mcEdgeVerts : (int * int) vector = Vector.fromList [
    (0, 1), (1, 2), (2, 3), (3, 0),
    (4, 5), (5, 6), (6, 7), (7, 4),
    (0, 4), (1, 5), (2, 6), (3, 7)
  ]

  (* 6 outward CCW faces: (c0, c1, c2, c3, fe0, fe1, fe2, fe3)
     where fe_k connects c_k -> c_{(k+1) mod 4} *)
  val mcFaces : (int * int * int * int * int * int * int * int) vector = Vector.fromList [
    (0, 3, 2, 1,  3, 2, 1, 0),   (* 0: z = 0, normal -Z *)
    (4, 5, 6, 7,  4, 5, 6, 7),   (* 1: z = 1, normal +Z *)
    (0, 1, 5, 4,  0, 9, 4, 8),   (* 2: y = 0, normal -Y *)
    (3, 7, 6, 2, 11, 6, 10, 2),  (* 3: y = 1, normal +Y *)
    (0, 4, 7, 3,  8, 7, 11, 3),  (* 4: x = 0, normal -X *)
    (1, 2, 6, 5,  1, 10, 5, 9)   (* 5: x = 1, normal +X *)
  ]

  (* Proper rotations of the cube to test interior cases against canonical configurations.
     For simplicity and exact symmetry, we evaluate Chernyaev's trilinear saddle directly
     for any separated pair of '-' components inside the cube. *)

  fun trilinearTunnelAxis (vals : real array, find : int -> int,
                           (i0, i1, i2, i3, i4, i5, i6, i7) : int * int * int * int * int * int * int * int,
                           diag02 : bool) : bool =
    (* Tests if a '-' tunnel connects two DISTINCT '-' components across the local Z axis *)
    let
      val (ia0, ib0, ic0, id0, ia1, ib1, ic1, id1) =
        if diag02 then (i0, i1, i2, i3, i4, i5, i6, i7)
        else (i1, i2, i3, i0, i5, i6, i7, i4)
      val a0 = Array.sub (vals, ia0) val b0 = Array.sub (vals, ib0)
      val c0 = Array.sub (vals, ic0) val d0 = Array.sub (vals, id0)
      val a1 = Array.sub (vals, ia1) val b1 = Array.sub (vals, ib1)
      val c1 = Array.sub (vals, ic1) val d1 = Array.sub (vals, id1)
    in
      if not ((a0 < 0.0 orelse a1 < 0.0) andalso (c0 < 0.0 orelse c1 < 0.0)) then false
      else
        let
          val va = if a0 < 0.0 then ia0 else ia1
          val vc = if c0 < 0.0 then ic0 else ic1
        in
          if find va = find vc then false
          else
            let
              fun rootZ (u0, u1) =
                let val denom = u1 - u0
                in if Real.abs denom <= 1.0e~30 then 0.5 else ~u0 / denom end
              fun negInterval (u0, u1) =
                if u0 < 0.0 andalso u1 < 0.0 then SOME (0.0, 1.0)
                else if u0 >= 0.0 andalso u1 >= 0.0 then NONE
                else if u0 < 0.0 then SOME (0.0, rootZ (u0, u1))
                else SOME (rootZ (u0, u1), 1.0)
              fun posInterval (u0, u1) = negInterval (~u0, ~u1)
              fun isect (NONE, _) = NONE
                | isect (_, NONE) = NONE
                | isect (SOME (l1, r1), SOME (l2, r2)) =
                    let val lo = Real.max (l1, l2) val hi = Real.min (r1, r2)
                    in if lo < hi then SOME (lo, hi) else NONE end
              val iv = isect (isect (negInterval (a0, a1), negInterval (c0, c1)),
                              isect (posInterval (b0, b1), posInterval (d0, d1)))
            in
              case iv of
                NONE => false
              | SOME (lo, hi) =>
                  let
                    val da = a1 - a0 val db = b1 - b0 val dc = c1 - c0 val dd = d1 - d0
                    val qa = da * dc - db * dd
                    val qb = a0 * dc + c0 * da - b0 * dd - d0 * db
                    val qc = a0 * c0 - b0 * d0
                    fun evalQ z = qa * z * z + qb * z + qc
                    val mid = 0.5 * (lo + hi)
                  in
                    if evalQ lo > 0.0 orelse evalQ hi > 0.0 orelse evalQ mid > 0.0 then true
                    else if qa < 0.0 then
                      let val zStar = ~qb / (2.0 * qa)
                      in zStar > lo andalso zStar < hi andalso evalQ zStar > 0.0 end
                    else false
                  end
            end
        end
    end

  fun testInteriorTunnel (vals : real array, find : int -> int) : bool =
    trilinearTunnelAxis (vals, find, (0, 1, 2, 3, 4, 5, 6, 7), true)
    orelse trilinearTunnelAxis (vals, find, (0, 1, 2, 3, 4, 5, 6, 7), false)
    orelse trilinearTunnelAxis (vals, find, (0, 4, 5, 1, 3, 7, 6, 2), true)
    orelse trilinearTunnelAxis (vals, find, (0, 4, 5, 1, 3, 7, 6, 2), false)
    orelse trilinearTunnelAxis (vals, find, (0, 3, 7, 4, 1, 2, 6, 5), true)
    orelse trilinearTunnelAxis (vals, find, (0, 3, 7, 4, 1, 2, 6, 5), false)

  val cubeAdjacency : (int * int) list = [
    (0, 1), (1, 2), (2, 3), (3, 0),
    (4, 5), (5, 6), (6, 7), (7, 4),
    (0, 4), (1, 5), (2, 6), (3, 7)
  ]

  fun mcExtractCell (cornerVals : real array,
                     edgePos : Geom3d.point3 array,
                     edgeVertId : int array,
                     flipWinding : bool,
                     builder : Mesh.builder) : unit =
    let
      (* Build bitmask of strictly negative vertices (< 0.0) *)
      fun countNeg (i, mask, cnt) =
        if i >= 8 then (mask, cnt)
        else if Array.sub (cornerVals, i) < 0.0 then
          countNeg (i + 1, mask + Word.toInt (Word.<< (0w1, Word.fromInt i)), cnt + 1)
        else countNeg (i + 1, mask, cnt)
      val (_, negCount) = countNeg (0, 0, 0)
    in
      if negCount = 0 orelse negCount = 8 then ()
      else
        let
          (* Normalize cell corner values by maxAbs so saddle products never overflow/underflow *)
          val maxAbsVal =
            let
              fun findMax (i, m) =
                if i >= 8 then m
                else findMax (i + 1, Real.max (m, Real.abs (Array.sub (cornerVals, i))))
            in
              findMax (0, 0.0)
            end
          val invScale = if maxAbsVal > 0.0 then 1.0 / maxAbsVal else 1.0
          val useInvScale = Real.isFinite invScale andalso invScale > 0.0
          val scaledVals = Array.tabulate (8, fn i =>
            let val v = Array.sub (cornerVals, i)
            in
              if maxAbsVal <= 0.0 then v
              else if useInvScale then v * invScale
              else v / maxAbsVal
            end)

          (* Count ambiguous faces to determine if Case 13 needs flip *)
          val negVals = Array.array (8, 0.0)
          val ambigNegCount = ref 0
          val ambigFaceCount = ref 0
          val () =
            Vector.app (fn (c0, c1, c2, c3, _, _, _, _) =>
              let
                val s0 = Array.sub (scaledVals, c0) < 0.0
                val s1 = Array.sub (scaledVals, c1) < 0.0
                val s2 = Array.sub (scaledVals, c2) < 0.0
                val s3 = Array.sub (scaledVals, c3) < 0.0
              in
                if s0 = s2 andalso s1 = s3 andalso s0 <> s1 then
                  let
                    val v0 = Array.sub (scaledVals, c0)
                    val v1 = Array.sub (scaledVals, c1)
                    val v2 = Array.sub (scaledVals, c2)
                    val v3 = Array.sub (scaledVals, c3)
                    val negProd = if s0 then v0 * v2 else v1 * v3
                    val posProd = if s0 then v1 * v3 else v0 * v2
                  in
                    ambigFaceCount := !ambigFaceCount + 1;
                    if negProd - posProd > 0.0 then
                      ambigNegCount := !ambigNegCount + 1
                    else ()
                  end
                else ()
              end
            ) mcFaces

          val complement =
            negCount > 4 orelse (negCount = 4 andalso !ambigFaceCount = 6 andalso !ambigNegCount > 3)

          val () =
            let
              fun fill i =
                if i >= 8 then ()
                else
                  let val v = Array.sub (scaledVals, i)
                  in
                    Array.update (negVals, i, if complement then ~v else v);
                    fill (i + 1)
                  end
            in
              fill 0
            end

          (* When complemented, tie-break S=0 flips from > to >= so the exact same face topology results *)
          fun faceNegConnected (fIdx : int) : bool =
            let
              val (c0, c1, c2, c3, _, _, _, _) = Vector.sub (mcFaces, fIdx)
              val v0 = Array.sub (negVals, c0)
              val v1 = Array.sub (negVals, c1)
              val v2 = Array.sub (negVals, c2)
              val v3 = Array.sub (negVals, c3)
              val s0 = v0 < 0.0
              val negP = if s0 then v0 * v2 else v1 * v3
              val posP = if s0 then v1 * v3 else v0 * v2
            in
              if complement then negP - posP >= 0.0
              else negP - posP > 0.0
            end

          (* Union-Find on 8 corners for '-' components *)
          val uf = Array.tabulate (8, fn i => i)
          fun find i =
            let val p = Array.sub (uf, i)
            in if p = i then i else let val r = find p in Array.update (uf, i, r); r end end
          fun union (a, b) =
            let val ra = find a val rb = find b
            in if ra <> rb then Array.update (uf, rb, ra) else () end

          val () =
            List.app (fn (a, b) =>
              if Array.sub (negVals, a) < 0.0 andalso Array.sub (negVals, b) < 0.0 then
                union (a, b)
              else ()
            ) cubeAdjacency

          (* Directed edge segments on all 6 faces, plus which '-' corner each segment borders *)
          val nextEdge = Array.array (12, ~1)
          val segNegCorner = Array.array (12, ~1)

          fun addSeg (eIn, eOut, negCorner) =
            (Array.update (nextEdge, eIn, eOut);
             Array.update (segNegCorner, eIn, negCorner))

          fun processFace fIdx =
            let
              val (c0, c1, c2, c3, fe0, fe1, fe2, fe3) = Vector.sub (mcFaces, fIdx)
              val s0 = Array.sub (negVals, c0) < 0.0
              val s1 = Array.sub (negVals, c1) < 0.0
              val s2 = Array.sub (negVals, c2) < 0.0
              val s3 = Array.sub (negVals, c3) < 0.0
              val m =
                (if s0 then 1 else 0) + (if s1 then 2 else 0)
                + (if s2 then 4 else 0) + (if s3 then 8 else 0)
            in
              case m of
                0 => ()
              | 15 => ()
              | 1  => addSeg (fe3, fe0, c0)
              | 2  => addSeg (fe0, fe1, c1)
              | 4  => addSeg (fe1, fe2, c2)
              | 8  => addSeg (fe2, fe3, c3)
              | 14 => addSeg (fe0, fe3, c1)
              | 13 => addSeg (fe1, fe0, c2)
              | 11 => addSeg (fe2, fe1, c3)
              | 7  => addSeg (fe3, fe2, c0)
              | 3  => addSeg (fe3, fe1, c0)
              | 6  => addSeg (fe0, fe2, c1)
              | 12 => addSeg (fe1, fe3, c2)
              | 9  => addSeg (fe2, fe0, c3)
              | 5  =>
                  if faceNegConnected fIdx then (
                    union (c0, c2);
                    addSeg (fe1, fe0, c0);
                    addSeg (fe3, fe2, c2)
                  ) else (
                    addSeg (fe3, fe0, c0);
                    addSeg (fe1, fe2, c2)
                  )
              | 10 =>
                  if faceNegConnected fIdx then (
                    union (c1, c3);
                    addSeg (fe0, fe3, c1);
                    addSeg (fe2, fe1, c3)
                  ) else (
                    addSeg (fe0, fe1, c1);
                    addSeg (fe2, fe3, c3)
                  )
              | _ => ()
            end

          val () =
            (processFace 0; processFace 1; processFace 2;
             processFace 3; processFace 4; processFace 5)

          (* Extract closed edge cycles and associate each cycle with its '-' component root *)
          val visited = Array.array (12, false)
          fun extractCycles (e, acc) =
            if e >= 12 then List.rev acc
            else if Array.sub (visited, e) orelse Array.sub (nextEdge, e) < 0 then
              extractCycles (e + 1, acc)
            else
              let
                val compRoot = find (Array.sub (segNegCorner, e))
                fun walk (cur, cyc) =
                  if Array.sub (visited, cur) then List.rev cyc
                  else (
                    Array.update (visited, cur, true);
                    walk (Array.sub (nextEdge, cur), cur :: cyc)
                  )
                val cyc = walk (e, [])
              in
                extractCycles (e + 1, (compRoot, Vector.fromList cyc) :: acc)
              end

          val cycles = extractCycles (0, [])

          fun emitTri (eA, eB, eC) =
            if complement <> flipWinding then Mesh.addTriangle (builder, eA, eC, eB)
            else Mesh.addTriangle (builder, eA, eB, eC)

          fun vid e = Array.sub (edgeVertId, e)
          fun pos e = Array.sub (edgePos, e)

          fun emitEdgeLoop (cyc : int vector) =
            let
              val m = Vector.length cyc
              fun v k = vid (Vector.sub (cyc, k))
              fun p k = pos (Vector.sub (cyc, k))
            in
              if m < 3 then ()
              else if m = 3 then
                emitTri (v 0, v 1, v 2)
              else if m = 4 then
                let
                  val d02 = Geom3d.dist3 (p 0, p 2)
                  val d13 = Geom3d.dist3 (p 1, p 3)
                in
                  if d02 <= d13 then (
                    emitTri (v 0, v 1, v 2);
                    emitTri (v 0, v 2, v 3)
                  ) else (
                    emitTri (v 1, v 2, v 3);
                    emitTri (v 1, v 3, v 0)
                  )
                end
              else if m <= 6 andalso !ambigFaceCount = 0 then
                (* Minimum-area DP triangulation for planar/convex 5-gon and 6-gon *)
                let
                  val cost = Array.array (m * m, 0.0)
                  val split = Array.array (m * m, 0)
                  fun triAreaIdx (i, j, k) =
                    Geom3d.triangleArea3 (p i, p j, p k)
                  fun solveLen len =
                    if len >= m then ()
                    else
                      let
                        fun loopI i =
                          if i + len >= m then ()
                          else
                            let
                              val j = i + len
                              fun bestK (k, bestC, bestIdx) =
                                if k >= j then (bestC, bestIdx)
                                else
                                  let
                                    val c = Array.sub (cost, i * m + k)
                                          + Array.sub (cost, k * m + j)
                                          + triAreaIdx (i, k, j)
                                  in
                                    if c < bestC then bestK (k + 1, c, k)
                                    else bestK (k + 1, bestC, bestIdx)
                                  end
                              val cInit = Array.sub (cost, i * m + (i + 1))
                                        + Array.sub (cost, (i + 1) * m + j)
                                        + triAreaIdx (i, i + 1, j)
                              val (bc, bk) = bestK (i + 2, cInit, i + 1)
                            in
                              Array.update (cost, i * m + j, bc);
                              Array.update (split, i * m + j, bk);
                              loopI (i + 1)
                            end
                      in
                        loopI 0;
                        solveLen (len + 1)
                      end
                  val () = solveLen 2
                  fun emitSpan (i, j) =
                    if j - i < 2 then ()
                    else
                      let val k = Array.sub (split, i * m + j)
                      in
                        emitTri (v i, v k, v j);
                        emitSpan (i, k);
                        emitSpan (k, j)
                      end
                in
                  emitSpan (0, m - 1)
                end
              else
                (* Non-planar saddle or large loop (m >= 6 with ambiguity or m >= 7):
                   fan around interior centroid vertex v12 *)
                let
                  val invM = 1.0 / Real.fromInt m
                  fun sumPts (k, sx, sy, sz) =
                    if k >= m then {x = sx * invM, y = sy * invM, z = sz * invM}
                    else
                      let val pt = p k
                      in sumPts (k + 1, sx + #x pt, sy + #y pt, sz + #z pt) end
                  val cPt = sumPts (0, 0.0, 0.0, 0.0)
                  val vc = Mesh.addVertex (builder, cPt)
                  fun fan k =
                    if k >= m then ()
                    else
                      let val kNext = if k + 1 = m then 0 else k + 1
                      in
                        emitTri (vc, v k, v kNext);
                        fan (k + 1)
                      end
                in
                  fan 0
                end
            end

          fun loopCentroid (cyc : int vector) : Geom3d.point3 =
            let
              val m = Vector.length cyc
              val invM = 1.0 / Real.fromInt m
              fun sum (k, sx, sy, sz) =
                if k >= m then {x = sx * invM, y = sy * invM, z = sz * invM}
                else
                  let val pt = pos (Vector.sub (cyc, k))
                  in sum (k + 1, sx + #x pt, sy + #y pt, sz + #z pt) end
            in
              sum (0, 0.0, 0.0, 0.0)
            end

          fun bridgeDirect (l1 : int vector, l2 : int vector,
                            posFn1 : int -> Geom3d.point3, posFn2 : int -> Geom3d.point3,
                            vidFn1 : int -> int, vidFn2 : int -> int) : unit =
            let
              val pLen = Vector.length l1
              val qLen = Vector.length l2
              val r2 = Vector.tabulate (qLen, fn j => Vector.sub (l2, qLen - 1 - j))
              fun meanLoop (len, getP) =
                let
                  val inv = 1.0 / Real.fromInt len
                  fun s (k, sx, sy, sz) =
                    if k >= len then {x = sx * inv, y = sy * inv, z = sz * inv}
                    else
                      let val pt = getP k
                      in s (k + 1, sx + #x pt, sy + #y pt, sz + #z pt) end
                in
                  s (0, 0.0, 0.0, 0.0)
                end
              val c1 = meanLoop (pLen, fn i => posFn1 (Vector.sub (l1, i)))
              val c2 = meanLoop (qLen, fn j => posFn2 (Vector.sub (r2, j)))
              val axis = Geom3d.normalize3 (Geom3d.diff3 (c2, c1))
              val pA0 = posFn1 (Vector.sub (l1, 0))
              val radA0 =
                let
                  val d = Geom3d.diff3 (pA0, c1)
                  val proj = Geom3d.subVec3 (d, Geom3d.scale3 (Geom3d.dot3 (d, axis), axis))
                in
                  Geom3d.normalize3 proj
                end
              fun findBestJ (j, bestJ, bestScore) =
                if j >= qLen then bestJ
                else
                  let
                    val pBj = posFn2 (Vector.sub (r2, j))
                    val d = Geom3d.diff3 (pBj, c2)
                    val proj = Geom3d.normalize3 (Geom3d.subVec3 (d, Geom3d.scale3 (Geom3d.dot3 (d, axis), axis)))
                    val angScore = Geom3d.dot3 (radA0, proj)
                    val dist = Geom3d.dist3 (pA0, pBj)
                    val score = angScore - 1.0e~4 * dist
                  in
                    if score > bestScore then findBestJ (j + 1, j, score)
                    else findBestJ (j + 1, bestJ, bestScore)
                  end
              val j0 = findBestJ (0, 0, Real.negInf)
              fun aAt i = vidFn1 (Vector.sub (l1, i mod pLen))
              fun aPos i = posFn1 (Vector.sub (l1, i mod pLen))
              fun bAt j = vidFn2 (Vector.sub (r2, (j0 + j) mod qLen))
              fun bPos j = posFn2 (Vector.sub (r2, (j0 + j) mod qLen))
              fun walk (i, j, maxIatJ0, maxJatI0) =
                if i >= pLen andalso j >= qLen then ()
                else
                  let
                    val canI = i < pLen andalso (i < pLen - 1 orelse j > maxJatI0)
                    val canJ = j < qLen andalso (j < qLen - 1 orelse i > maxIatJ0)
                    val stepI =
                      if canI andalso canJ then
                        let
                          val d1 = Geom3d.dist3 (aPos (i + 1), bPos j)
                          val d2 = Geom3d.dist3 (aPos i, bPos (j + 1))
                        in
                          d1 <= d2
                        end
                      else canI
                  in
                    if stepI then (
                      emitTri (aAt i, aAt (i + 1), bAt j);
                      walk (i + 1, j, if j = 0 then Int.max (maxIatJ0, i + 1) else maxIatJ0, maxJatI0)
                    ) else (
                      emitTri (aAt i, bAt (j + 1), bAt j);
                      walk (i, j + 1, maxIatJ0, if i = 0 then Int.max (maxJatI0, j + 1) else maxJatI0)
                    )
                  end
            in
              walk (0, 0, 0, 0)
            end

          fun bridgeLoops (l1 : int vector, l2 : int vector) : unit =
            (* Route through an interior ring M strictly inside (0,1)^3 so no triangle
               or chord ever lies flat on a shared cube face *)
            let
              val pLen = Vector.length l1
              val c1 = loopCentroid l1
              val c2 = loopCentroid l2
              val cMid = Geom3d.lerp3 (c1, c2, 0.5)
              val mPos = Array.tabulate (pLen, fn i =>
                Geom3d.lerp3 (cMid, pos (Vector.sub (l1, i)), 0.5))
              val mVid = Array.tabulate (pLen, fn i =>
                Mesh.addVertex (builder, Array.sub (mPos, i)))
              val mIdx = Vector.tabulate (pLen, fn i => i)
              (* l1 -> M: (l1[i], l1[i+1], M[i+1]) and (l1[i], M[i+1], M[i]) *)
              fun emitRing i =
                if i >= pLen then ()
                else
                  let
                    val i1 = (i + 1) mod pLen
                    val a0 = vid (Vector.sub (l1, i))
                    val a1 = vid (Vector.sub (l1, i1))
                    val m0 = Array.sub (mVid, i)
                    val m1 = Array.sub (mVid, i1)
                  in
                    emitTri (a0, a1, m1);
                    emitTri (a0, m1, m0);
                    emitRing (i + 1)
                  end
              val () = emitRing 0
            in
              (* M's outward-matching boundary is M[0] -> M[1] -> ... -> M[p-1] -> M[0],
                 so bridge M to l2 directly *)
              bridgeDirect (mIdx, l2,
                fn k => Array.sub (mPos, k), pos,
                fn k => Array.sub (mVid, k), vid)
            end

          fun bridgeThreeLoops (l1 : int vector, l2 : int vector, l3 : int vector) : unit =
            (* Pair-of-pants bridge of 3 loops using interior quad center vMid so no triangle lies on a face *)
            let
              val pLen = Vector.length l2
              val qLen = Vector.length l3
              fun bestEdgePair (i, j, bestI, bestJ, bestD) =
                if i >= pLen then (bestI, bestJ)
                else if j >= qLen then bestEdgePair (i + 1, 0, bestI, bestJ, bestD)
                else
                  let
                    val m2 = Geom3d.lerp3 (pos (Vector.sub (l2, i)), pos (Vector.sub (l2, (i + 1) mod pLen)), 0.5)
                    val m3 = Geom3d.lerp3 (pos (Vector.sub (l3, j)), pos (Vector.sub (l3, (j + 1) mod qLen)), 0.5)
                    val d = Geom3d.dist3 (m2, m3)
                  in
                    if d < bestD then bestEdgePair (i, j + 1, i, j, d)
                    else bestEdgePair (i, j + 1, bestI, bestJ, bestD)
                  end
              val (i0, j0) = bestEdgePair (0, 0, 0, 0, Real.posInf)
              fun rot (v, k) =
                let val n = Vector.length v
                in Vector.tabulate (n, fn idx => Vector.sub (v, (idx + k) mod n)) end
              val rb = rot (l2, i0)
              val rc = rot (l3, j0)
              val b0 = Vector.sub (rb, 0) val b1 = Vector.sub (rb, 1)
              val c0 = Vector.sub (rc, 0) val c1 = Vector.sub (rc, 1)
              val cMid = Geom3d.lerp3 (loopCentroid l1, Geom3d.lerp3 (loopCentroid l2, loopCentroid l3, 0.5), 0.5)
              val qAvg = {
                x = 0.25 * (#x (pos b0) + #x (pos b1) + #x (pos c0) + #x (pos c1)),
                y = 0.25 * (#y (pos b0) + #y (pos b1) + #y (pos c0) + #y (pos c1)),
                z = 0.25 * (#z (pos b0) + #z (pos b1) + #z (pos c0) + #z (pos c1))
              }
              val vMid = Mesh.addVertex (builder, Geom3d.lerp3 (cMid, qAvg, 0.5))
              val () = (
                emitTri (vMid, vid b0, vid b1);
                emitTri (vMid, vid b1, vid c0);
                emitTri (vMid, vid c0, vid c1);
                emitTri (vMid, vid c1, vid b0)
              )
              val dList =
                [b0]
                @ List.tabulate (qLen - 1, fn k => Vector.sub (rc, k + 1))
                @ [c0]
                @ List.tabulate (pLen - 1, fn k => Vector.sub (rb, k + 1))
            in
              bridgeLoops (l1, Vector.fromList dList)
            end

          (* Group cycles by '-' component root *)
          val grouped : (int * int vector list) list =
            List.foldl (fn ((root, cyc), acc) =>
              let
                fun insert [] = [(root, [cyc])]
                  | insert ((r, ls) :: rest) =
                      if r = root then (r, cyc :: ls) :: rest
                      else (r, ls) :: insert rest
              in
                insert acc
              end
            ) [] cycles

          val numComps = List.length grouped
          val totalCycles = List.length cycles
          val useInterior =
            numComps >= 2 andalso totalCycles <= 3 andalso testInteriorTunnel (negVals, find)
        in
          if useInterior then
            case cycles of
              [(_, l1), (_, l2)] => bridgeLoops (l1, l2)
            | [(_, l1), (_, l2), (_, l3)] => bridgeThreeLoops (l1, l2, l3)
            | _ =>
                List.app (fn (_, ls) =>
                  case ls of
                    [l1] => emitEdgeLoop l1
                  | [l1, l2] => bridgeLoops (l1, l2)
                  | _ => List.app emitEdgeLoop ls
                ) grouped
          else
            List.app (fn (_, ls) =>
              case ls of
                [l1] => emitEdgeLoop l1
              | [l1, l2] => bridgeLoops (l1, l2)
              | _ => List.app emitEdgeLoop ls
            ) grouped
        end
    end

  fun safeIsoFrac (f0 : real, f1 : real) : real =
    let
      val diff = f0 - f1
      val t =
        if Real.isFinite diff andalso not (Real.== (diff, 0.0)) then f0 / diff
        else
          let val halfDiff = f0 * 0.5 - f1 * 0.5
          in
            if Real.isFinite halfDiff andalso not (Real.== (halfDiff, 0.0)) then
              (f0 * 0.5) / halfDiff
            else 0.5
          end
    in
      if Real.isFinite t then clamp (1.0e~7, 1.0 - 1.0e~7, t) else 0.5
    end

  fun marchScalarField (nx : int, ny : int, nz : int,
                        vPos : int * int * int -> Geom3d.point3,
                        vals : RealVector.vector,
                        isoLevel : real,
                        flipWinding : bool) : Mesh.t =
    let
      val totalVerts = nx * ny * nz
      val shifted = Array.array (totalVerts, 0.0)
      fun initShifted i =
        if i >= totalVerts then ()
        else
          let
            val d = RealVector.sub (vals, i) - isoLevel
          in
            if not (Real.isFinite d) then
              MeshError.fail (MeshError.Degenerate, "IMPLICIT_NONFINITE_SDF",
                "sdf_grid contains non-finite scalar value")
            else
              let val s = if Real.== (d, 0.0) then Real.minNormalPos else d
              in Array.update (shifted, i, s); initShifted (i + 1) end
          end
      val () = initShifted 0

      val builder = Mesh.newBuilder ()

      (* Exact edge-ID vertex caches along X, Y, Z grid edges *)
      val edgeCacheX = Array.array ((nx - 1) * ny * nz, ~1)
      val edgeCacheY = Array.array (nx * (ny - 1) * nz, ~1)
      val edgeCacheZ = Array.array (nx * ny * (nz - 1), ~1)

      fun getEdgeVertex (axis : int, ix : int, iy : int, iz : int,
                         p0 : Geom3d.point3, p1 : Geom3d.point3,
                         f0 : real, f1 : real) : int * Geom3d.point3 =
        let
          val (cache, idx) =
            case axis of
              0 => (edgeCacheX, ix + (nx - 1) * (iy + ny * iz))
            | 1 => (edgeCacheY, ix + nx * (iy + (ny - 1) * iz))
            | _ => (edgeCacheZ, ix + nx * (iy + ny * iz))
          val t = safeIsoFrac (f0, f1)
          val pt = Geom3d.lerp3 (p0, p1, t)
          val existing = Array.sub (cache, idx)
        in
          if existing >= 0 then (existing, pt)
          else
            let val vid = Mesh.addVertex (builder, pt)
            in Array.update (cache, idx, vid); (vid, pt) end
        end

      val cornerVals = Array.array (8, 0.0)
      val cornerPts = Array.array (8, Geom3d.origin3)
      val edgePos = Array.array (12, Geom3d.origin3)
      val edgeVertId = Array.array (12, ~1)

      fun cellEdgeCoord (ix, iy, iz, e) =
        case e of
          0  => (0, ix,     iy,     iz)
        | 1  => (1, ix + 1, iy,     iz)
        | 2  => (0, ix,     iy + 1, iz)
        | 3  => (1, ix,     iy,     iz)
        | 4  => (0, ix,     iy,     iz + 1)
        | 5  => (1, ix + 1, iy,     iz + 1)
        | 6  => (0, ix,     iy + 1, iz + 1)
        | 7  => (1, ix,     iy,     iz + 1)
        | 8  => (2, ix,     iy,     iz)
        | 9  => (2, ix + 1, iy,     iz)
        | 10 => (2, ix + 1, iy + 1, iz)
        | _  => (2, ix,     iy + 1, iz)

      fun marchCells (iz, iy, ix) =
        if iz >= nz - 1 then ()
        else if iy >= ny - 1 then marchCells (iz + 1, 0, 0)
        else if ix >= nx - 1 then marchCells (iz, iy + 1, 0)
        else
          let
            fun loadCorner (c, cx, cy, cz) =
              let val idx = gridIndex (nx, ny, cx, cy, cz)
              in
                Array.update (cornerVals, c, Array.sub (shifted, idx));
                Array.update (cornerPts, c, vPos (cx, cy, cz))
              end
            val () = (
              loadCorner (0, ix,     iy,     iz);
              loadCorner (1, ix + 1, iy,     iz);
              loadCorner (2, ix + 1, iy + 1, iz);
              loadCorner (3, ix,     iy + 1, iz);
              loadCorner (4, ix,     iy,     iz + 1);
              loadCorner (5, ix + 1, iy,     iz + 1);
              loadCorner (6, ix + 1, iy + 1, iz + 1);
              loadCorner (7, ix,     iy + 1, iz + 1)
            )
            fun anyPosNeg (i, hasPos, hasNeg) =
              if i >= 8 then hasPos andalso hasNeg
              else
                let val v = Array.sub (cornerVals, i)
                in anyPosNeg (i + 1, hasPos orelse v >= 0.0, hasNeg orelse v < 0.0) end
          in
            if anyPosNeg (0, false, false) then
              let
                fun resolveEdge e =
                  if e >= 12 then ()
                  else
                    let
                      val (c0, c1) = Vector.sub (mcEdgeVerts, e)
                      val f0 = Array.sub (cornerVals, c0)
                      val f1 = Array.sub (cornerVals, c1)
                    in
                      if (f0 < 0.0) <> (f1 < 0.0) then
                        let
                          val (axis, ex, ey, ez) = cellEdgeCoord (ix, iy, iz, e)
                          val (vid, pt) = getEdgeVertex (
                            axis, ex, ey, ez,
                            Array.sub (cornerPts, c0), Array.sub (cornerPts, c1),
                            f0, f1)
                        in
                          Array.update (edgeVertId, e, vid);
                          Array.update (edgePos, e, pt)
                        end
                      else Array.update (edgeVertId, e, ~1);
                      resolveEdge (e + 1)
                    end
              in
                resolveEdge 0;
                mcExtractCell (cornerVals, edgePos, edgeVertId, flipWinding, builder)
              end
            else ();
            marchCells (iz, iy, ix + 1)
          end
      val () = marchCells (0, 0, 0)
    in
      Mesh.finishBuilder (SOME "marching_cubes") builder
    end

  fun marchingCubesAffine {isoLevel : real} (grid : affine_sdf_grid) : Mesh.t =
    let
      val limits = #limits grid
      val () = MeshLimits.validate limits
      val (nx, ny, nz) = #counts grid
      val () = checkGridDims ("IMPLICIT_GRID_DIM", nx, ny, nz)
      val () = MeshLimits.checkVoxelCells (limits, nx, ny, nz)
      val total = IntInf.* (IntInf.fromInt nx, IntInf.* (IntInf.fromInt ny, IntInf.fromInt nz))
      val vLen = IntInf.fromInt (RealVector.length (#values grid))
      val () =
        if total = vLen then ()
        else MeshError.fail (MeshError.InvalidAttribute, "IMPLICIT_GRID_LENGTH",
               "affine_sdf_grid values length does not match nx * ny * nz")
      val origin = #origin grid
      val (ax, ay, az) = #axes grid
      val () =
        if isFiniteVec3 origin andalso isFiniteVec3 ax andalso isFiniteVec3 ay andalso isFiniteVec3 az then ()
        else MeshError.fail (MeshError.Degenerate, "IMPLICIT_NONFINITE_AXES",
               "affine_sdf_grid origin and axes must be finite")
      val lx = Geom3d.norm3 ax
      val ly = Geom3d.norm3 ay
      val lz = Geom3d.norm3 az
      val ux = Geom3d.normalize3 ax
      val uy = Geom3d.normalize3 ay
      val uz = Geom3d.normalize3 az
      val unitDet = Geom3d.det3x3 (
        (#dx ux, #dx uy, #dx uz),
        (#dy ux, #dy uy, #dy uz),
        (#dz ux, #dz uy, #dz uz)
      )
      val () =
        if lx > 0.0 andalso ly > 0.0 andalso lz > 0.0
           andalso Real.isFinite lx andalso Real.isFinite ly andalso Real.isFinite lz
           andalso Real.isFinite unitDet andalso Real.abs unitDet > 1.0e~12
        then ()
        else MeshError.fail (MeshError.Degenerate, "IMPLICIT_SINGULAR_AXES",
               "affine_sdf_grid axes are singular or degenerate")
      val () =
        if Real.isFinite isoLevel then ()
        else MeshError.fail (MeshError.Degenerate, "IMPLICIT_NONFINITE_ISO",
               "marchingCubesAffine isoLevel must be finite")
    in
      if nx < 2 orelse ny < 2 orelse nz < 2 then Mesh.empty
      else
        let
          fun vPos (ix, iy, iz) : Geom3d.point3 =
            let
              val fx = Real.fromInt ix
              val fy = Real.fromInt iy
              val fz = Real.fromInt iz
            in {
              x = #dx origin + fx * #dx ax + fy * #dx ay + fz * #dx az,
              y = #dy origin + fx * #dy ax + fy * #dy ay + fz * #dy az,
              z = #dz origin + fx * #dz ax + fy * #dz ay + fz * #dz az
            } end
        in
          marchScalarField (nx, ny, nz, vPos, #values grid, isoLevel, unitDet < 0.0)
        end
    end

  fun marchingCubes {isoLevel : real} (grid : sdf_grid) : Mesh.t =
    let
      val () = checkSdfGrid grid
      val () =
        if Real.isFinite isoLevel then ()
        else MeshError.fail (MeshError.Degenerate, "IMPLICIT_NONFINITE_ISO",
          "marchingCubes isoLevel must be finite")
      val nx = #nx grid
      val ny = #ny grid
      val nz = #nz grid
    in
      if nx < 2 orelse ny < 2 orelse nz < 2 then Mesh.empty
      else
        let
          val b = #bounds grid
          val minX = #minX b val minY = #minY b val minZ = #minZ b
          val dx = (#maxX b - minX) / Real.fromInt (nx - 1)
          val dy = (#maxY b - minY) / Real.fromInt (ny - 1)
          val dz = (#maxZ b - minZ) / Real.fromInt (nz - 1)
          fun vPos (ix, iy, iz) : Geom3d.point3 = {
            x = minX + Real.fromInt ix * dx,
            y = minY + Real.fromInt iy * dy,
            z = minZ + Real.fromInt iz * dz
          }
        in
          marchScalarField (nx, ny, nz, vPos, #values grid, isoLevel, false)
        end
    end

  (* ---- Ju et al. (2002) QEF Dual Contouring ---- *)

  fun dualContouringImpl (bounds : Geom3d.box3,
                          nx : int, ny : int, nz : int,
                          isoLevel : real,
                          svdThreshold : real,
                          shifted : real array,
                          refineCrossing : Geom3d.point3 * Geom3d.point3 * real * real -> Geom3d.point3,
                          evalNormal : Geom3d.point3 -> Geom3d.vec3) : Mesh.t =
    if nx < 2 orelse ny < 2 orelse nz < 2 then Mesh.empty
    else
      let
        val minX = #minX bounds val minY = #minY bounds val minZ = #minZ bounds
        val dx = (#maxX bounds - minX) / Real.fromInt (nx - 1)
        val dy = (#maxY bounds - minY) / Real.fromInt (ny - 1)
        val dz = (#maxZ bounds - minZ) / Real.fromInt (nz - 1)

        fun vPos (ix, iy, iz) : Geom3d.point3 = {
          x = minX + Real.fromInt ix * dx,
          y = minY + Real.fromInt iy * dy,
          z = minZ + Real.fromInt iz * dz
        }

        val cnx = nx - 1
        val cny = ny - 1
        val cnz = nz - 1
        val totalCells = cnx * cny * cnz
        val cellHasVert = Array.array (totalCells, false)
        val cellVertId = Array.array (totalCells, ~1)
        val cellVertPos = Array.array (totalCells, Geom3d.origin3)
        val builder = Mesh.newBuilder ()

        fun cellIndex (cx, cy, cz) = cx + cnx * (cy + cny * cz)

        fun getCellVert (cid : int) : int =
          let val vid = Array.sub (cellVertId, cid)
          in
            if vid >= 0 then vid
            else
              let val newId = Mesh.addVertex (builder, Array.sub (cellVertPos, cid))
              in Array.update (cellVertId, cid, newId); newId end
          end

        (* Solve 3x3 QEF around mass point via Geom3d.svd3x3 *)
        fun solveQef (crossings : (Geom3d.point3 * Geom3d.vec3) list,
                      cellMin : Geom3d.point3, cellMax : Geom3d.point3) : Geom3d.point3 =
          let
            val k = List.length crossings
            val invK = 1.0 / Real.fromInt k
            val (mx, my, mz) =
              List.foldl (fn ((p, _), (sx, sy, sz)) =>
                (sx + #x p, sy + #y p, sz + #z p)
              ) (0.0, 0.0, 0.0) crossings
            val mass : Geom3d.point3 = {x = mx * invK, y = my * invK, z = mz * invK}

            val a00 = ref 0.0 val a01 = ref 0.0 val a02 = ref 0.0
            val a11 = ref 0.0 val a12 = ref 0.0 val a22 = ref 0.0
            val b0 = ref 0.0 val b1 = ref 0.0 val b2 = ref 0.0
            val nCount = ref 0

            val () =
              List.app (fn (p, nRaw) =>
                let
                  val n = Geom3d.normalize3 nRaw
                  val nLenSq = Geom3d.normSq3 n
                in
                  if nLenSq > 1.0e~24 andalso Real.isFinite nLenSq then
                    let
                      val nxx = #dx n val nyy = #dy n val nzz = #dz n
                      val rx = #x p - #x mass
                      val ry = #y p - #y mass
                      val rz = #z p - #z mass
                      val rhs = nxx * rx + nyy * ry + nzz * rz
                    in
                      nCount := !nCount + 1;
                      a00 := !a00 + nxx * nxx;
                      a01 := !a01 + nxx * nyy;
                      a02 := !a02 + nxx * nzz;
                      a11 := !a11 + nyy * nyy;
                      a12 := !a12 + nyy * nzz;
                      a22 := !a22 + nzz * nzz;
                      b0 := !b0 + nxx * rhs;
                      b1 := !b1 + nyy * rhs;
                      b2 := !b2 + nzz * rhs
                    end
                  else ()
                end
              ) crossings
          in
            if !nCount = 0 then mass
            else
              let
                val ata : Geom3d.mat3 =
                  ((!a00, !a01, !a02),
                   (!a01, !a11, !a12),
                   (!a02, !a12, !a22))
                val (bx, by, bz) = (!b0, !b1, !b2)
                val sol =
                  (let
                    val {u = ((u00, u01, u02), (u10, u11, u12), (u20, u21, u22)),
                         s = (s1, s2, s3),
                         vt = ((v00, v01, v02), (v10, v11, v12), (v20, v21, v22))} =
                      Geom3d.svd3x3 ata
                   in
                    if not (Real.isFinite s1) orelse s1 <= 1.0e~12 then mass
                    else
                      let
                        val cut = Real.max (Real.max (svdThreshold, 0.0) * s1, 1.0e~12)
                        val y0 = u00 * bx + u10 * by + u20 * bz
                        val y1 = u01 * bx + u11 * by + u21 * bz
                        val y2 = u02 * bx + u12 * by + u22 * bz
                        fun invTerm (si, yi) = if si > cut then yi / si else 0.0
                        val z0 = invTerm (s1, y0)
                        val z1 = invTerm (s2, y1)
                        val z2 = invTerm (s3, y2)
                        val d0 = v00 * z0 + v10 * z1 + v20 * z2
                        val d1 = v01 * z0 + v11 * z1 + v21 * z2
                        val d2 = v02 * z0 + v12 * z1 + v22 * z2
                        val px = #x mass + d0
                        val py = #y mass + d1
                        val pz = #z mass + d2
                      in
                        if Real.isFinite px andalso Real.isFinite py andalso Real.isFinite pz then
                          {
                            x = clamp (#x cellMin, #x cellMax, px),
                            y = clamp (#y cellMin, #y cellMax, py),
                            z = clamp (#z cellMin, #z cellMax, pz)
                          }
                        else mass
                      end
                   end)
                  handle Domain => mass
              in
                sol
              end
          end

        val cornerVals = Array.array (8, 0.0)
        val cornerPts = Array.array (8, Geom3d.origin3)

        fun buildCellVertices (cz, cy, cx) =
          if cz >= cnz then ()
          else if cy >= cny then buildCellVertices (cz + 1, 0, 0)
          else if cx >= cnx then buildCellVertices (cz, cy + 1, 0)
          else
            let
              fun loadC (c, ix, iy, iz) =
                (Array.update (cornerVals, c, Array.sub (shifted, gridIndex (nx, ny, ix, iy, iz)));
                 Array.update (cornerPts, c, vPos (ix, iy, iz)))
              val () = (
                loadC (0, cx,     cy,     cz);
                loadC (1, cx + 1, cy,     cz);
                loadC (2, cx + 1, cy + 1, cz);
                loadC (3, cx,     cy + 1, cz);
                loadC (4, cx,     cy,     cz + 1);
                loadC (5, cx + 1, cy,     cz + 1);
                loadC (6, cx + 1, cy + 1, cz + 1);
                loadC (7, cx,     cy + 1, cz + 1)
              )
              fun gatherCrossings (e, acc) =
                if e >= 12 then acc
                else
                  let
                    val (c0, c1) = Vector.sub (mcEdgeVerts, e)
                    val f0 = Array.sub (cornerVals, c0)
                    val f1 = Array.sub (cornerVals, c1)
                  in
                    if (f0 < 0.0) <> (f1 < 0.0) then
                      let
                        val p = refineCrossing (
                          Array.sub (cornerPts, c0),
                          Array.sub (cornerPts, c1),
                          f0, f1)
                        val n = evalNormal p
                      in
                        gatherCrossings (e + 1, (p, n) :: acc)
                      end
                    else gatherCrossings (e + 1, acc)
                  end
              val crossings = gatherCrossings (0, [])
            in
              case crossings of
                [] => ()
              | _ =>
                  let
                    val cMin = Array.sub (cornerPts, 0)
                    val cMax = Array.sub (cornerPts, 6)
                    val vPosQef = solveQef (crossings, cMin, cMax)
                    val cid = cellIndex (cx, cy, cz)
                  in
                    Array.update (cellHasVert, cid, true);
                    Array.update (cellVertPos, cid, vPosQef)
                  end;
              buildCellVertices (cz, cy, cx + 1)
            end

        val () = buildCellVertices (0, 0, 0)

        fun emitQuad (c0, c1, c2, c3, flip : bool) =
          if not (Array.sub (cellHasVert, c0)) orelse not (Array.sub (cellHasVert, c1))
             orelse not (Array.sub (cellHasVert, c2)) orelse not (Array.sub (cellHasVert, c3))
          then ()
          else
            let
              val v0 = getCellVert c0
              val v1 = getCellVert c1
              val v2 = getCellVert c2
              val v3 = getCellVert c3
              val d02 = Geom3d.dist3 (Array.sub (cellVertPos, c0), Array.sub (cellVertPos, c2))
              val d13 = Geom3d.dist3 (Array.sub (cellVertPos, c1), Array.sub (cellVertPos, c3))
            in
              if d02 <= d13 then (
                if flip then (
                  Mesh.addTriangle (builder, v0, v2, v1);
                  Mesh.addTriangle (builder, v0, v3, v2)
                ) else (
                  Mesh.addTriangle (builder, v0, v1, v2);
                  Mesh.addTriangle (builder, v0, v2, v3)
                )
              ) else (
                if flip then (
                  Mesh.addTriangle (builder, v1, v3, v2);
                  Mesh.addTriangle (builder, v1, v0, v3)
                ) else (
                  Mesh.addTriangle (builder, v1, v2, v3);
                  Mesh.addTriangle (builder, v1, v3, v0)
                )
              )
            end

        (* Emit quads around every interior sign-changing X, Y, Z grid edge *)
        fun emitEdgesX (iz, iy, ix) =
          if iz >= nz - 1 then ()
          else if iy >= ny - 1 then emitEdgesX (iz + 1, 1, 0)
          else if ix >= nx - 1 then emitEdgesX (iz, iy + 1, 0)
          else
            let
              val f0 = Array.sub (shifted, gridIndex (nx, ny, ix, iy, iz))
              val f1 = Array.sub (shifted, gridIndex (nx, ny, ix + 1, iy, iz))
            in
              if (f0 < 0.0) <> (f1 < 0.0) then
                emitQuad (
                  cellIndex (ix, iy - 1, iz - 1),
                  cellIndex (ix, iy,     iz - 1),
                  cellIndex (ix, iy,     iz),
                  cellIndex (ix, iy - 1, iz),
                  f0 >= 0.0
                )
              else ();
              emitEdgesX (iz, iy, ix + 1)
            end

        fun emitEdgesY (iz, iy, ix) =
          if iz >= nz - 1 then ()
          else if iy >= ny - 1 then emitEdgesY (iz + 1, 0, 1)
          else if ix >= nx - 1 then emitEdgesY (iz, iy + 1, 1)
          else
            let
              val f0 = Array.sub (shifted, gridIndex (nx, ny, ix, iy, iz))
              val f1 = Array.sub (shifted, gridIndex (nx, ny, ix, iy + 1, iz))
            in
              if (f0 < 0.0) <> (f1 < 0.0) then
                emitQuad (
                  cellIndex (ix - 1, iy, iz - 1),
                  cellIndex (ix - 1, iy, iz),
                  cellIndex (ix,     iy, iz),
                  cellIndex (ix,     iy, iz - 1),
                  f0 >= 0.0
                )
              else ();
              emitEdgesY (iz, iy, ix + 1)
            end

        fun emitEdgesZ (iz, iy, ix) =
          if iz >= nz - 1 then ()
          else if iy >= ny - 1 then emitEdgesZ (iz + 1, 1, 1)
          else if ix >= nx - 1 then emitEdgesZ (iz, iy + 1, 1)
          else
            let
              val f0 = Array.sub (shifted, gridIndex (nx, ny, ix, iy, iz))
              val f1 = Array.sub (shifted, gridIndex (nx, ny, ix, iy, iz + 1))
            in
              if (f0 < 0.0) <> (f1 < 0.0) then
                emitQuad (
                  cellIndex (ix - 1, iy - 1, iz),
                  cellIndex (ix,     iy - 1, iz),
                  cellIndex (ix,     iy,     iz),
                  cellIndex (ix - 1, iy,     iz),
                  f0 >= 0.0
                )
              else ();
              emitEdgesZ (iz, iy, ix + 1)
            end
        val () = (
          emitEdgesX (1, 1, 0);
          emitEdgesY (1, 0, 1);
          emitEdgesZ (0, 1, 1)
        )
      in
        Mesh.finishBuilder (SOME "dual_contouring") builder
      end

  fun dualContouring {
    limits, bounds, nx, ny, nz, isoLevel, svdThreshold, evalValue, evalNormal
  } : Mesh.t =
    let
      val () =
        if Real.isFinite isoLevel andalso Real.isFinite svdThreshold then ()
        else MeshError.fail (MeshError.Degenerate, "IMPLICIT_NONFINITE_PARAM",
          "dualContouring isoLevel and svdThreshold must be finite")
      val grid = sampleSdf {
        limits = limits,
        bounds = bounds,
        nx = nx,
        ny = ny,
        nz = nz
      } evalValue
      val vals = #values grid
      val total = nx * ny * nz
      val shifted = Array.tabulate (total, fn i =>
        let val d = RealVector.sub (vals, i) - isoLevel
        in if Real.== (d, 0.0) then Real.minNormalPos else d end)
      fun refineEdge (p0, p1, f0, f1) =
        let
          fun bisect (lo, hi, sLo, iter) =
            if iter >= 8 then
              Geom3d.lerp3 (p0, p1, clamp (1.0e~7, 1.0 - 1.0e~7, 0.5 * (lo + hi)))
            else
              let
                val mid = 0.5 * (lo + hi)
                val pm = Geom3d.lerp3 (p0, p1, mid)
                val fm = evalValue pm - isoLevel
              in
                if not (Real.isFinite fm) orelse Real.== (fm, 0.0) then pm
                else if (fm < 0.0) = sLo then bisect (mid, hi, sLo, iter + 1)
                else bisect (lo, mid, sLo, iter + 1)
              end
          val t0 = safeIsoFrac (f0, f1)
          val af0 = Real.abs f0
          val af1 = Real.abs f1
        in
          if af0 <= 1.0e~12 * af1 orelse af1 <= 1.0e~12 * af0 then
            Geom3d.lerp3 (p0, p1, t0)
          else
            bisect (0.0, 1.0, f0 < 0.0, 0)
        end
    in
      dualContouringImpl (bounds, nx, ny, nz, isoLevel, svdThreshold, shifted, refineEdge, evalNormal)
    end

  fun dualContouringGrid {isoLevel : real, svdThreshold : real} (grid : sdf_grid) : Mesh.t =
    let
      val () = checkSdfGrid grid
      val () =
        if Real.isFinite isoLevel andalso Real.isFinite svdThreshold then ()
        else MeshError.fail (MeshError.Degenerate, "IMPLICIT_NONFINITE_PARAM",
          "dualContouringGrid isoLevel and svdThreshold must be finite")
      val nx = #nx grid
      val ny = #ny grid
      val nz = #nz grid
      val vals = #values grid
      val total = nx * ny * nz
      val shifted = Array.tabulate (total, fn i =>
        let val d = RealVector.sub (vals, i) - isoLevel
        in
          if not (Real.isFinite d) then
            MeshError.fail (MeshError.Degenerate, "IMPLICIT_NONFINITE_SDF",
              "sdf_grid contains non-finite scalar value")
          else if Real.== (d, 0.0) then Real.minNormalPos else d
        end)
      fun linearEdge (p0, p1, f0, f1) =
        Geom3d.lerp3 (p0, p1, safeIsoFrac (f0, f1))
      fun normalAt p = Geom3d.normalize3 (gradGrid (grid, p))
    in
      dualContouringImpl (#bounds grid, nx, ny, nz, isoLevel, svdThreshold, shifted, linearEdge, normalAt)
    end
end
