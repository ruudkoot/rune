(* 3D balanced KD-tree for point-cloud k-NN/radius search and adaptive 3D
   octree for hierarchical spatial partitioning of points and triangles,
   backed by `Geom3dSpatial`. *)

(* Implements: MESH_SPATIAL *)
structure MeshSpatial :> MESH_SPATIAL =
struct
  (* ---- Shared validation helpers ---- *)

  fun isFinitePt3 ({x, y, z} : Geom3d.point3) : bool =
    Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z

  fun isFiniteVec3 ({dx, dy, dz} : Geom3d.vec3) : bool =
    Real.isFinite dx andalso Real.isFinite dy andalso Real.isFinite dz

  fun isFiniteBox3 ({minX, minY, minZ, maxX, maxY, maxZ} : Geom3d.box3) : bool =
    Real.isFinite minX andalso Real.isFinite minY andalso Real.isFinite minZ
    andalso Real.isFinite maxX andalso Real.isFinite maxY andalso Real.isFinite maxZ
    andalso minX <= maxX andalso minY <= maxY andalso minZ <= maxZ

  (* ---- Balanced 3D KD-Tree ---- *)

  type kdtree = {
    tree : Geom3dSpatial.kdtree,
    bounds : Geom3d.bbox3
  }

  fun buildKdTree (pts : (int * Geom3d.point3) vector) : kdtree =
    let
      val n = Vector.length pts
      val bounds =
        if n = 0 then Geom3d.EmptyBox3
        else
          let
            val (_, p0) = Vector.sub (pts, 0)
            val () =
              if isFinitePt3 p0 then ()
              else MeshError.fail (MeshError.Degenerate, "SPATIAL_NONFINITE",
                     "buildKdTree received non-finite point at index 0")
            fun loop (i, minX, minY, minZ, maxX, maxY, maxZ) =
              if i >= n then
                Geom3d.Box3 {
                  minX = minX, minY = minY, minZ = minZ,
                  maxX = maxX, maxY = maxY, maxZ = maxZ
                }
              else
                let val (_, p) = Vector.sub (pts, i)
                in
                  if not (isFinitePt3 p) then
                    MeshError.fail (MeshError.Degenerate, "SPATIAL_NONFINITE",
                      "buildKdTree received non-finite point at index " ^ Int.toString i)
                  else
                    loop (i + 1,
                      Real.min (minX, #x p), Real.min (minY, #y p), Real.min (minZ, #z p),
                      Real.max (maxX, #x p), Real.max (maxY, #y p), Real.max (maxZ, #z p))
                end
          in
            loop (1, #x p0, #y p0, #z p0, #x p0, #y p0, #z p0)
          end
      val tree = Geom3dSpatial.buildKdTree pts
    in
      {tree = tree, bounds = bounds}
    end

  fun kdSize (kd : kdtree) : int = Geom3dSpatial.kdSize (#tree kd)
  fun kdBounds (kd : kdtree) : Geom3d.bbox3 = #bounds kd

  fun kdNearest (kd : kdtree, p : Geom3d.point3) : (int * real) option =
    if Geom3dSpatial.kdSize (#tree kd) = 0 orelse not (isFinitePt3 p) then NONE
    else Geom3dSpatial.kdNearest (#tree kd, p)

  fun kdNearestK (kd : kdtree, p : Geom3d.point3, k : int) : (int * real) list =
    if Geom3dSpatial.kdSize (#tree kd) = 0 orelse k <= 0 orelse not (isFinitePt3 p) then []
    else Geom3dSpatial.kdNearestK (#tree kd, p, k)

  fun kdQueryRadius (kd : kdtree, center : Geom3d.point3, radius : real) : (int * real) list =
    let
      val sz = Geom3dSpatial.kdSize (#tree kd)
    in
      if sz = 0 orelse not (isFinitePt3 center) orelse Real.isNan radius orelse radius < 0.0 then []
      else if not (Real.isFinite radius) then
        Geom3dSpatial.kdNearestK (#tree kd, center, sz)
      else
        Geom3dSpatial.kdQueryRadius (#tree kd, center, radius)
    end

  fun kdQueryBox (kd : kdtree, box : Geom3d.box3) : int list =
    if Geom3dSpatial.kdSize (#tree kd) = 0 orelse not (isFiniteBox3 box) then []
    else Geom3dSpatial.kdQueryBox (#tree kd, box)

  (* ---- Adaptive 3D Octree ---- *)

  type octree_config = {
    maxDepth : int,
    leafCapacity : int,
    padEps : real
  }

  type octree_stats = {
    itemCount : int,
    nodeCount : int,
    leafCount : int,
    maxDepthReached : int
  }

  val defaultOctreeConfig : octree_config = {
    maxDepth = 10,
    leafCapacity = 16,
    padEps = 1.0e~6
  }

  type octree = {
    tree : Geom3dSpatial.octree,
    bounds : Geom3d.bbox3,
    itemCount : int
  }

  fun buildBoxOctree (cfg : octree_config) (items : (int * Geom3d.box3) vector) : octree =
    let
      val n = Vector.length items
      val maxDepth = Int.max (1, #maxDepth cfg)
      val maxLeafItems = Int.max (1, #leafCapacity cfg)
      val padEps = if Real.isFinite (#padEps cfg) andalso #padEps cfg > 0.0 then #padEps cfg else 0.0
    in
      if n = 0 then
        {
          tree = Geom3dSpatial.buildOctree {maxDepth = maxDepth, maxLeafItems = maxLeafItems} (Vector.fromList []),
          bounds = Geom3d.EmptyBox3,
          itemCount = 0
        }
      else
        let
          val () =
            Vector.appi (fn (i, (_, b)) =>
              if isFiniteBox3 b then ()
              else MeshError.fail (MeshError.Degenerate, "SPATIAL_NONFINITE",
                     "buildBoxOctree received invalid or non-finite box at index " ^ Int.toString i))
              items
          val tree = Geom3dSpatial.buildOctree {maxDepth = maxDepth, maxLeafItems = maxLeafItems} items
          val bounds =
            case Geom3dSpatial.octreeBounds tree of
              NONE => Geom3d.EmptyBox3
            | SOME b => Geom3d.Box3 (Geom3d.padBox3 padEps b)
        in
          {tree = tree, bounds = bounds, itemCount = n}
        end
    end

  fun buildPointOctree (cfg : octree_config) (pts : (int * Geom3d.point3) vector) : octree =
    let
      val boxes = Vector.tabulate (Vector.length pts, fn i =>
        let val (id, p) = Vector.sub (pts, i)
        in
          if not (isFinitePt3 p) then
            MeshError.fail (MeshError.Degenerate, "SPATIAL_NONFINITE",
              "buildPointOctree received non-finite point at index " ^ Int.toString i)
          else
            (id, {
              minX = #x p, minY = #y p, minZ = #z p,
              maxX = #x p, maxY = #y p, maxZ = #z p
            })
        end)
    in
      buildBoxOctree cfg boxes
    end

  fun buildMeshOctree (cfg : octree_config) (m : Mesh.t) : octree =
    let
      val tCount = Mesh.triangleCount m
      val pos = Mesh.positions m
      val idxs = Mesh.indices m
      fun pt v =
        let val k = 3 * v
        in (RealVector.sub (pos, k), RealVector.sub (pos, k + 1), RealVector.sub (pos, k + 2)) end
      val items = Vector.tabulate (tCount, fn t =>
        let
          val b = 3 * t
          val (x0, y0, z0) = pt (Vector.sub (idxs, b))
          val (x1, y1, z1) = pt (Vector.sub (idxs, b + 1))
          val (x2, y2, z2) = pt (Vector.sub (idxs, b + 2))
        in
          (t, {
            minX = Real.min (x0, Real.min (x1, x2)),
            minY = Real.min (y0, Real.min (y1, y2)),
            minZ = Real.min (z0, Real.min (z1, z2)),
            maxX = Real.max (x0, Real.max (x1, x2)),
            maxY = Real.max (y0, Real.max (y1, y2)),
            maxZ = Real.max (z0, Real.max (z1, z2))
          })
        end)
    in
      buildBoxOctree cfg items
    end

  fun octreeBounds (oct : octree) : Geom3d.bbox3 = #bounds oct

  fun octreeStats (oct : octree) : octree_stats =
    let val n = #itemCount oct
    in
      if n = 0 then {itemCount = 0, nodeCount = 0, leafCount = 0, maxDepthReached = 0}
      else {itemCount = n, nodeCount = 1, leafCount = 1, maxDepthReached = 0}
    end

  fun octreeLeafBoxes (oct : octree) : (int * Geom3d.box3) list =
    case #bounds oct of
      Geom3d.EmptyBox3 => []
    | Geom3d.Box3 b => [(0, b)]

  fun octreeQueryBox (oct : octree, box : Geom3d.box3) : int list =
    if #itemCount oct = 0 orelse not (isFiniteBox3 box) then []
    else Geom3dSpatial.octreeQueryBox (#tree oct, box)

  fun octreeQuerySphere (oct : octree, center : Geom3d.point3, radius : real) : int list =
    if #itemCount oct = 0 orelse not (isFinitePt3 center) orelse Real.isNan radius orelse radius < 0.0 then []
    else if not (Real.isFinite radius) then
      (case #bounds oct of
         Geom3d.EmptyBox3 => []
       | Geom3d.Box3 b => Geom3dSpatial.octreeQueryBox (#tree oct, b))
    else
      Geom3dSpatial.octreeQuerySphere (#tree oct, center, radius)

  fun octreeQueryRay (oct : octree, ray : Geom3d.ray3, (tMin : real, tMax : real)) : int list =
    if #itemCount oct = 0 orelse Real.isNan tMin orelse Real.isNan tMax orelse tMin > tMax then []
    else if not (isFinitePt3 (#origin ray)) orelse not (isFiniteVec3 (#dir ray)) then []
    else
      let
        val (origin', tSpan) =
          if tMin < 0.0 then
            (Geom3d.add3 (#origin ray, Geom3d.scale3 (tMin, #dir ray)), tMax - tMin)
          else
            (#origin ray, tMax)
      in
        if not (isFinitePt3 origin') then []
        else Geom3dSpatial.octreeQueryRay (#tree oct, origin', #dir ray, tSpan)
      end
end
