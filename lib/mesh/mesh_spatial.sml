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

  fun isZeroVec3 ({dx, dy, dz} : Geom3d.vec3) : bool =
    Real.== (dx, 0.0) andalso Real.== (dy, 0.0) andalso Real.== (dz, 0.0)

  fun boxOverlaps (a : Geom3d.box3, b : Geom3d.box3) : bool =
    #minX a <= #maxX b andalso #maxX a >= #minX b
    andalso #minY a <= #maxY b andalso #maxY a >= #minY b
    andalso #minZ a <= #maxZ b andalso #maxZ a >= #minZ b

  fun boxDist ({x, y, z} : Geom3d.point3, b : Geom3d.box3) : real =
    let
      val dx = if x < #minX b then #minX b - x else if x > #maxX b then x - #maxX b else 0.0
      val dy = if y < #minY b then #minY b - y else if y > #maxY b then y - #maxY b else 0.0
      val dz = if z < #minZ b then #minZ b - z else if z > #maxZ b then z - #maxZ b else 0.0
    in
      Geom3d.norm3 {dx = dx, dy = dy, dz = dz}
    end

  fun midpoint (lo : real, hi : real) : real =
    0.5 * lo + 0.5 * hi

  datatype oct_node =
      OctLeaf of {box : Geom3d.box3, depth : int, items : int vector}
    | OctInternal of {box : Geom3d.box3, depth : int, children : oct_node vector}

  type octree = {
    root : oct_node option,
    items : (int * Geom3d.box3) vector,
    bounds : Geom3d.bbox3,
    stats : octree_stats
  }

  fun buildBoxOctree (cfg : octree_config) (items : (int * Geom3d.box3) vector) : octree =
    let
      val n = Vector.length items
      val maxDepth = Int.max (0, Int.min (24, #maxDepth cfg))
      val leafCap = Int.max (1, #leafCapacity cfg)
      val padEps = if Real.isFinite (#padEps cfg) andalso #padEps cfg > 0.0 then #padEps cfg else 0.0
    in
      if n = 0 then
        {
          root = NONE,
          items = items,
          bounds = Geom3d.EmptyBox3,
          stats = {itemCount = 0, nodeCount = 0, leafCount = 0, maxDepthReached = 0}
        }
      else
        let
          val (_, b0) = Vector.sub (items, 0)
          val () =
            if isFiniteBox3 b0 then ()
            else MeshError.fail (MeshError.Degenerate, "SPATIAL_NONFINITE",
                   "buildBoxOctree received invalid or non-finite box at index 0")
          fun unionAll (i, minX, minY, minZ, maxX, maxY, maxZ) : Geom3d.box3 =
            if i >= n then
              {minX = minX, minY = minY, minZ = minZ, maxX = maxX, maxY = maxY, maxZ = maxZ}
            else
              let val (_, b) = Vector.sub (items, i)
              in
                if not (isFiniteBox3 b) then
                  MeshError.fail (MeshError.Degenerate, "SPATIAL_NONFINITE",
                    "buildBoxOctree received invalid or non-finite box at index " ^ Int.toString i)
                else
                  unionAll (i + 1,
                    Real.min (minX, #minX b), Real.min (minY, #minY b), Real.min (minZ, #minZ b),
                    Real.max (maxX, #maxX b), Real.max (maxY, #maxY b), Real.max (maxZ, #maxZ b))
              end
          val tightRoot = unionAll (1, #minX b0, #minY b0, #minZ b0, #maxX b0, #maxY b0, #maxZ b0)
          val rootBox =
            if padEps > 0.0 then
              let val padded = Geom3d.padBox3 padEps tightRoot
              in if isFiniteBox3 padded then padded else tightRoot end
            else tightRoot

          val nodeCountRef = ref 0
          val leafCountRef = ref 0
          val maxDepthRef = ref 0

          fun makeLeaf (box : Geom3d.box3, depth : int, idxs : int list) : oct_node =
            (nodeCountRef := !nodeCountRef + 1;
             leafCountRef := !leafCountRef + 1;
             if depth > !maxDepthRef then maxDepthRef := depth else ();
             OctLeaf {box = box, depth = depth, items = Vector.fromList idxs})

          fun splitSides (lo : real, hi : real, mid : real, boxMax : real) : bool * bool =
            if Real.== (lo, hi) then
              if lo < mid orelse Real.== (mid, boxMax) then (true, false)
              else (false, true)
            else
              (lo < mid, hi > mid)

          fun buildNode (box : Geom3d.box3, depth : int, idxs : int list, cnt : int) : oct_node =
            if cnt <= leafCap orelse depth >= maxDepth
               orelse (Real.== (#minX box, #maxX box)
                       andalso Real.== (#minY box, #maxY box)
                       andalso Real.== (#minZ box, #maxZ box))
            then
              makeLeaf (box, depth, idxs)
            else
              let
                val mx = midpoint (#minX box, #maxX box)
                val my = midpoint (#minY box, #maxY box)
                val mz = midpoint (#minZ box, #maxZ box)
                val buckets = Array.array (8, [] : int list)
                val counts = Array.array (8, 0)
                fun assign idx =
                  let
                    val (_, ib) = Vector.sub (items, idx)
                    val (lx, rx) = splitSides (#minX ib, #maxX ib, mx, #maxX box)
                    val (ly, ry) = splitSides (#minY ib, #maxY ib, my, #maxY box)
                    val (lz, rz) = splitSides (#minZ ib, #maxZ ib, mz, #maxZ box)
                    fun add c =
                      (Array.update (buckets, c, idx :: Array.sub (buckets, c));
                       Array.update (counts, c, Array.sub (counts, c) + 1))
                  in
                    if lx andalso ly andalso lz then add 0 else ();
                    if rx andalso ly andalso lz then add 1 else ();
                    if lx andalso ry andalso lz then add 2 else ();
                    if rx andalso ry andalso lz then add 3 else ();
                    if lx andalso ly andalso rz then add 4 else ();
                    if rx andalso ly andalso rz then add 5 else ();
                    if lx andalso ry andalso rz then add 6 else ();
                    if rx andalso ry andalso rz then add 7 else ()
                  end
                val () = List.app assign idxs
                fun stats (c, nonEmpty, maxC, sumC) =
                  if c >= 8 then (nonEmpty, maxC, sumC)
                  else
                    let val cc = Array.sub (counts, c)
                    in
                      stats (c + 1,
                        if cc > 0 then nonEmpty + 1 else nonEmpty,
                        Int.max (maxC, cc),
                        sumC + cc)
                    end
                val (nonEmpty, maxChild, totalAssigned) = stats (0, 0, 0, 0)
                (* Stop subdividing if items duplicate excessively across children without shrinking,
                   or if all items occupy a single zero-extent cluster. *)
                val shouldStop =
                  nonEmpty = 0
                  orelse (nonEmpty > 1 andalso maxChild >= cnt)
                  orelse (totalAssigned >= 2 * cnt andalso maxChild * 4 >= cnt * 3)
                  orelse (nonEmpty = 1 andalso
                    let
                      val (_, firstB) = Vector.sub (items, hd idxs)
                      fun allZeroSpan [] = true
                        | allZeroSpan (k :: rest) =
                            let val (_, kb) = Vector.sub (items, k)
                            in
                              Real.== (#minX kb, #minX firstB)
                              andalso Real.== (#maxX kb, #maxX firstB)
                              andalso Real.== (#minY kb, #minY firstB)
                              andalso Real.== (#maxY kb, #maxY firstB)
                              andalso Real.== (#minZ kb, #minZ firstB)
                              andalso Real.== (#maxZ kb, #maxZ firstB)
                              andalso allZeroSpan rest
                            end
                    in
                      allZeroSpan (tl idxs)
                    end)
              in
                if shouldStop then
                  makeLeaf (box, depth, idxs)
                else
                  let
                    fun childBox c : Geom3d.box3 =
                      let
                        val (x0, x1) = if c mod 2 = 0 then (#minX box, mx) else (mx, #maxX box)
                        val (y0, y1) = if (c div 2) mod 2 = 0 then (#minY box, my) else (my, #maxY box)
                        val (z0, z1) = if c div 4 = 0 then (#minZ box, mz) else (mz, #maxZ box)
                      in
                        {minX = x0, minY = y0, minZ = z0, maxX = x1, maxY = y1, maxZ = z1}
                      end
                    val () = nodeCountRef := !nodeCountRef + 1
                    val () = if depth > !maxDepthRef then maxDepthRef := depth else ()
                    fun buildChildren (c, acc) =
                      if c >= 8 then Vector.fromList (List.rev acc)
                      else
                        let val cc = Array.sub (counts, c)
                        in
                          if cc = 0 then buildChildren (c + 1, acc)
                          else
                            let
                              val child = buildNode (childBox c, depth + 1, List.rev (Array.sub (buckets, c)), cc)
                            in
                              buildChildren (c + 1, child :: acc)
                            end
                        end
                    val children = buildChildren (0, [])
                  in
                    OctInternal {box = box, depth = depth, children = children}
                  end
              end

          val allIdxs = List.tabulate (n, fn i => i)
          val rootNode = buildNode (rootBox, 0, allIdxs, n)
        in
          {
            root = SOME rootNode,
            items = items,
            bounds = Geom3d.Box3 rootBox,
            stats = {
              itemCount = n,
              nodeCount = !nodeCountRef,
              leafCount = !leafCountRef,
              maxDepthReached = !maxDepthRef
            }
          }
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

  fun octreeStats (oct : octree) : octree_stats = #stats oct

  fun octreeLeafBoxes (oct : octree) : (int * Geom3d.box3) list =
    case #root oct of
      NONE => []
    | SOME rootNode =>
        let
          fun walk (OctLeaf {box, depth, ...}, acc) = (depth, box) :: acc
            | walk (OctInternal {children, ...}, acc) =
                Vector.foldl (fn (ch, a) => walk (ch, a)) acc children
        in
          List.rev (walk (rootNode, []))
        end

  fun octreeQueryBox (oct : octree, box : Geom3d.box3) : int list =
    case #root oct of
      NONE => []
    | SOME rootNode =>
        if not (isFiniteBox3 box) then []
        else
          let
            val items = #items oct
            fun walk (OctLeaf {box = nb, items = leafItems, ...}, acc) =
                  if not (boxOverlaps (nb, box)) then acc
                  else
                    Vector.foldl (fn (idx, a) =>
                      let val (id, ib) = Vector.sub (items, idx)
                      in if boxOverlaps (ib, box) then id :: a else a end) acc leafItems
              | walk (OctInternal {box = nb, children, ...}, acc) =
                  if not (boxOverlaps (nb, box)) then acc
                  else Vector.foldl (fn (ch, a) => walk (ch, a)) acc children
          in
            ListSort.sortUnique Int.compare (walk (rootNode, []))
          end

  fun octreeQuerySphere (oct : octree, center : Geom3d.point3, radius : real) : int list =
    case #root oct of
      NONE => []
    | SOME rootNode =>
        if not (isFinitePt3 center) orelse Real.isNan radius orelse radius < 0.0 then []
        else
          let
            val items = #items oct
            fun walk (OctLeaf {box = nb, items = leafItems, ...}, acc) =
                  if boxDist (center, nb) > radius then acc
                  else
                    Vector.foldl (fn (idx, a) =>
                      let val (id, ib) = Vector.sub (items, idx)
                      in if boxDist (center, ib) <= radius then id :: a else a end) acc leafItems
              | walk (OctInternal {box = nb, children, ...}, acc) =
                  if boxDist (center, nb) > radius then acc
                  else Vector.foldl (fn (ch, a) => walk (ch, a)) acc children
          in
            ListSort.sortUnique Int.compare (walk (rootNode, []))
          end

  fun octreeQueryRay (oct : octree, ray : Geom3d.ray3, (tMin : real, tMax : real)) : int list =
    case #root oct of
      NONE => []
    | SOME rootNode =>
        if Real.isNan tMin orelse Real.isNan tMax orelse tMin > tMax
           orelse not (isFinitePt3 (#origin ray))
           orelse not (isFiniteVec3 (#dir ray))
           orelse isZeroVec3 (#dir ray)
        then []
        else
          let
            val items = #items oct
            val tRange = (tMin, tMax)
            fun walk (OctLeaf {box = nb, items = leafItems, ...}, acc) =
                  (case Geom3d.rayBox3 (ray, nb, tRange) of
                     NONE => acc
                   | SOME _ =>
                       Vector.foldl (fn (idx, a) =>
                         let val (id, ib) = Vector.sub (items, idx)
                         in
                           case Geom3d.rayBox3 (ray, ib, tRange) of
                             SOME _ => id :: a
                           | NONE => a
                         end) acc leafItems)
              | walk (OctInternal {box = nb, children, ...}, acc) =
                  (case Geom3d.rayBox3 (ray, nb, tRange) of
                     NONE => acc
                   | SOME _ => Vector.foldl (fn (ch, a) => walk (ch, a)) acc children)
          in
            ListSort.sortUnique Int.compare (walk (rootNode, []))
          end
end
