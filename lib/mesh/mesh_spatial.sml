(* 3D balanced KD-tree for point-cloud k-NN/radius search and adaptive 3D
   octree for hierarchical spatial partitioning of points and triangles. *)

(* Implements: MESH_SPATIAL *)
structure MeshSpatial :> MESH_SPATIAL =
struct
  (* ---- Shared numeric and box helpers ---- *)

  fun isFinitePt3 ({x, y, z} : Geom3d.point3) : bool =
    Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z

  fun isFiniteBox3 ({minX, minY, minZ, maxX, maxY, maxZ} : Geom3d.box3) : bool =
    Real.isFinite minX andalso Real.isFinite minY andalso Real.isFinite minZ
    andalso Real.isFinite maxX andalso Real.isFinite maxY andalso Real.isFinite maxZ
    andalso minX <= maxX andalso minY <= maxY andalso minZ <= maxZ

  fun boxOverlaps (a : Geom3d.box3, b : Geom3d.box3) : bool =
    #minX a <= #maxX b andalso #maxX a >= #minX b
    andalso #minY a <= #maxY b andalso #maxY a >= #minY b
    andalso #minZ a <= #maxZ b andalso #maxZ a >= #minZ b

  fun boxDistSq ({x, y, z} : Geom3d.point3, b : Geom3d.box3) : real =
    let
      val dx = if x < #minX b then #minX b - x else if x > #maxX b then x - #maxX b else 0.0
      val dy = if y < #minY b then #minY b - y else if y > #maxY b then y - #maxY b else 0.0
      val dz = if z < #minZ b then #minZ b - z else if z > #maxZ b then z - #maxZ b else 0.0
    in
      dx * dx + dy * dy + dz * dz
    end

  fun boxToBoxDistSq (a : Geom3d.box3, b : Geom3d.box3) : real =
    let
      val dx =
        if #maxX a < #minX b then #minX b - #maxX a
        else if #maxX b < #minX a then #minX a - #maxX b
        else 0.0
      val dy =
        if #maxY a < #minY b then #minY b - #maxY a
        else if #maxY b < #minY a then #minY a - #maxY b
        else 0.0
      val dz =
        if #maxZ a < #minZ b then #minZ b - #maxZ a
        else if #maxZ b < #minZ a then #minZ a - #maxZ b
        else 0.0
    in
      dx * dx + dy * dy + dz * dz
    end

  fun distSqPt (a : Geom3d.point3, b : Geom3d.point3) : real =
    let
      val dx = #x a - #x b
      val dy = #y a - #y b
      val dz = #z a - #z b
    in
      dx * dx + dy * dy + dz * dz
    end

  fun coordPt (p : Geom3d.point3, axis : int) : real =
    case axis of
      0 => #x p
    | 1 => #y p
    | _ => #z p

  (* ---- Balanced 3D KD-Tree ---- *)

  datatype kd_node =
      KdEmpty
    | KdNode of {
        id : int,
        pt : Geom3d.point3,
        axis : int,
        box : Geom3d.box3,
        left : kd_node,
        right : kd_node
      }

  type kdtree = {
    size : int,
    bounds : Geom3d.bbox3,
    root : kd_node
  }

  fun kdNodeBox (KdEmpty) : Geom3d.box3 option = NONE
    | kdNodeBox (KdNode {box, ...}) = SOME box

  fun buildKdTree (pts : (int * Geom3d.point3) vector) : kdtree =
    let
      val n = Vector.length pts
    in
      if n = 0 then
        {size = 0, bounds = Geom3d.EmptyBox3, root = KdEmpty}
      else
        let
          val arr = Array.tabulate (n, fn i =>
            let val (id, p) = Vector.sub (pts, i)
            in
              if not (isFinitePt3 p) then
                MeshError.fail (MeshError.Degenerate, "SPATIAL_NONFINITE",
                  "buildKdTree received non-finite point at index " ^ Int.toString i)
              else (id, p)
            end)

          fun sliceBounds (lo : int, hi : int) : Geom3d.box3 =
            let
              val (_, p0) = Array.sub (arr, lo)
              fun loop (i, minX, minY, minZ, maxX, maxY, maxZ) =
                if i >= hi then
                  {minX = minX, minY = minY, minZ = minZ,
                   maxX = maxX, maxY = maxY, maxZ = maxZ}
                else
                  let val (_, p) = Array.sub (arr, i)
                  in
                    loop (i + 1,
                      Real.min (minX, #x p), Real.min (minY, #y p), Real.min (minZ, #z p),
                      Real.max (maxX, #x p), Real.max (maxY, #y p), Real.max (maxZ, #z p))
                  end
            in
              loop (lo + 1, #x p0, #y p0, #z p0, #x p0, #y p0, #z p0)
            end

          fun build (lo : int, hi : int) : kd_node =
            if lo >= hi then KdEmpty
            else if hi - lo = 1 then
              let
                val (id, p) = Array.sub (arr, lo)
                val b : Geom3d.box3 = {
                  minX = #x p, minY = #y p, minZ = #z p,
                  maxX = #x p, maxY = #y p, maxZ = #z p
                }
              in
                KdNode {id = id, pt = p, axis = 0, box = b, left = KdEmpty, right = KdEmpty}
              end
            else
              let
                val box = sliceBounds (lo, hi)
                val dx = #maxX box - #minX box
                val dy = #maxY box - #minY box
                val dz = #maxZ box - #minZ box
                val axis =
                  if dx >= dy andalso dx >= dz then 0
                  else if dy >= dz then 1
                  else 2
                val cnt = hi - lo
                val () =
                  ArraySort.sortSlice (fn ((id1, p1), (id2, p2)) =>
                    case Real.compare (coordPt (p1, axis), coordPt (p2, axis)) of
                      EQUAL => Int.compare (id1, id2)
                    | ord => ord) (arr, lo, cnt)
                val mid = lo + cnt div 2
                val (id, p) = Array.sub (arr, mid)
                val left = build (lo, mid)
                val right = build (mid + 1, hi)
              in
                KdNode {
                  id = id,
                  pt = p,
                  axis = axis,
                  box = box,
                  left = left,
                  right = right
                }
              end

          val root = build (0, n)
          val rootBbox =
            case kdNodeBox root of
              NONE => Geom3d.EmptyBox3
            | SOME b => Geom3d.Box3 b
        in
          {size = n, bounds = rootBbox, root = root}
        end
    end

  fun kdSize (tree : kdtree) : int = #size tree
  fun kdBounds (tree : kdtree) : Geom3d.bbox3 = #bounds tree

  fun kdNearest (tree : kdtree, p : Geom3d.point3) : (int * real) option =
    if #size tree = 0 orelse not (isFinitePt3 p) then NONE
    else
      let
        fun visit (KdEmpty, best) = best
          | visit (KdNode {id, pt, axis, box, left, right}, best) =
              let
                val shouldPrune =
                  case best of
                    NONE => false
                  | SOME (_, bd2) => boxDistSq (p, box) > bd2
              in
                if shouldPrune then best
                else
                  let
                    val d2 = distSqPt (p, pt)
                    val best1 =
                      case best of
                        NONE => SOME (id, d2)
                      | SOME (bid, bd2) =>
                          if d2 < bd2 orelse (Real.== (d2, bd2) andalso id < bid) then
                            SOME (id, d2)
                          else best
                    val qv = coordPt (p, axis)
                    val sv = coordPt (pt, axis)
                    val (first, second) = if qv <= sv then (left, right) else (right, left)
                    val best2 = visit (first, best1)
                  in
                    visit (second, best2)
                  end
              end
      in
        case visit (#root tree, NONE) of
          NONE => NONE
        | SOME (id, d2) => SOME (id, Math.sqrt d2)
      end

  (* Bounded max-heap for k-nearest neighbors *)
  fun betterPair ((id1 : int, d1 : real), (id2 : int, d2 : real)) : bool =
    d1 < d2 orelse (Real.== (d1, d2) andalso id1 < id2)

  fun worsePair (a, b) = betterPair (b, a)

  fun kdNearestK (tree : kdtree, p : Geom3d.point3, k : int) : (int * real) list =
    if #size tree = 0 orelse k <= 0 orelse not (isFinitePt3 p) then []
    else
      let
        val cap = Int.min (k, #size tree)
        val heap = Array.array (cap, (0, 0.0))
        val lenRef = ref 0

        fun siftUp i =
          if i <= 0 then ()
          else
            let
              val parent = (i - 1) div 2
              val cur = Array.sub (heap, i)
              val par = Array.sub (heap, parent)
            in
              if worsePair (cur, par) then (
                Array.update (heap, i, par);
                Array.update (heap, parent, cur);
                siftUp parent
              ) else ()
            end

        fun siftDown (i, n) =
          let
            val l = 2 * i + 1
            val r = l + 1
          in
            if l >= n then ()
            else
              let
                val cur = Array.sub (heap, i)
                val lv = Array.sub (heap, l)
                val (bestIdx, bestVal) =
                  if r < n andalso worsePair (Array.sub (heap, r), lv) then
                    (r, Array.sub (heap, r))
                  else (l, lv)
              in
                if worsePair (bestVal, cur) then (
                  Array.update (heap, i, bestVal);
                  Array.update (heap, bestIdx, cur);
                  siftDown (bestIdx, n)
                ) else ()
              end
          end

        fun offer (id : int, d2 : real) : unit =
          let
            val n = !lenRef
          in
            if n < cap then (
              Array.update (heap, n, (id, d2));
              lenRef := n + 1;
              siftUp n
            ) else if betterPair ((id, d2), Array.sub (heap, 0)) then (
              Array.update (heap, 0, (id, d2));
              siftDown (0, cap)
            ) else ()
          end

        fun visit (KdEmpty) : unit = ()
          | visit (KdNode {id, pt, axis, box, left, right}) =
              let
                val n = !lenRef
                val prune =
                  if n < cap then false
                  else
                    let val (_, worstD2) = Array.sub (heap, 0)
                    in boxDistSq (p, box) > worstD2 end
              in
                if prune then ()
                else
                  let
                    val () = offer (id, distSqPt (p, pt))
                    val qv = coordPt (p, axis)
                    val sv = coordPt (pt, axis)
                    val (first, second) = if qv <= sv then (left, right) else (right, left)
                  in
                    visit first;
                    visit second
                  end
              end

        val () = visit (#root tree)
        val count = !lenRef
        val raw = List.tabulate (count, fn i =>
          let val (id, d2) = Array.sub (heap, i)
          in (id, Math.sqrt d2) end)
      in
        ListSort.sort (fn ((id1, d1), (id2, d2)) =>
          case Real.compare (d1, d2) of
            EQUAL => Int.compare (id1, id2)
          | ord => ord) raw
      end

  fun kdQueryRadius (tree : kdtree, center : Geom3d.point3, radius : real) : (int * real) list =
    if #size tree = 0 orelse not (isFinitePt3 center)
       orelse Real.isNan radius orelse radius < 0.0
    then []
    else
      let
        val r2 = radius * radius
        fun visit (KdEmpty, acc) = acc
          | visit (KdNode {id, pt, box, left, right, ...}, acc) =
              if boxDistSq (center, box) > r2 then acc
              else
                let
                  val d2 = distSqPt (center, pt)
                  val acc1 = if d2 <= r2 then (id, Math.sqrt d2) :: acc else acc
                in
                  visit (right, visit (left, acc1))
                end
      in
        ListSort.sort (fn ((id1, d1), (id2, d2)) =>
          case Real.compare (d1, d2) of
            EQUAL => Int.compare (id1, id2)
          | ord => ord) (visit (#root tree, []))
      end

  fun kdQueryBox (tree : kdtree, box : Geom3d.box3) : int list =
    if #size tree = 0 orelse not (isFiniteBox3 box) then []
    else
      let
        fun visit (KdEmpty, acc) = acc
          | visit (KdNode {id, pt, box = nBox, left, right, ...}, acc) =
              if not (boxOverlaps (nBox, box)) then acc
              else
                let
                  val acc1 = if Geom3d.containsPoint3 (box, pt) then id :: acc else acc
                in
                  visit (right, visit (left, acc1))
                end
      in
        ListSort.sort Int.compare (visit (#root tree, []))
      end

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

  datatype oct_node =
      OctLeaf of {
        box : Geom3d.box3,
        depth : int,
        items : (int * Geom3d.box3) vector
      }
    | OctInternal of {
        box : Geom3d.box3,
        depth : int,
        children : oct_node list
      }

  type octree = {
    bounds : Geom3d.bbox3,
    stats : octree_stats,
    root : oct_node option
  }

  fun childOctantBoxes (b : Geom3d.box3) : Geom3d.box3 list =
    let
      val mx = 0.5 * (#minX b + #maxX b)
      val my = 0.5 * (#minY b + #maxY b)
      val mz = 0.5 * (#minZ b + #maxZ b)
      fun mk (x0, x1, y0, y1, z0, z1) : Geom3d.box3 = {
        minX = x0, minY = y0, minZ = z0,
        maxX = x1, maxY = y1, maxZ = z1
      }
    in
      [
        mk (#minX b, mx, #minY b, my, #minZ b, mz),
        mk (mx, #maxX b, #minY b, my, #minZ b, mz),
        mk (#minX b, mx, my, #maxY b, #minZ b, mz),
        mk (mx, #maxX b, my, #maxY b, #minZ b, mz),
        mk (#minX b, mx, #minY b, my, mz, #maxZ b),
        mk (mx, #maxX b, #minY b, my, mz, #maxZ b),
        mk (#minX b, mx, my, #maxY b, mz, #maxZ b),
        mk (mx, #maxX b, my, #maxY b, mz, #maxZ b)
      ]
    end

  fun buildBoxOctree (cfg : octree_config) (items : (int * Geom3d.box3) vector) : octree =
    let
      val n = Vector.length items
      val maxDepth = Int.max (0, #maxDepth cfg)
      val leafCap = Int.max (1, #leafCapacity cfg)
      val padEps = if Real.isFinite (#padEps cfg) andalso #padEps cfg > 0.0 then #padEps cfg else 0.0
    in
      if n = 0 then
        {
          bounds = Geom3d.EmptyBox3,
          stats = {itemCount = 0, nodeCount = 0, leafCount = 0, maxDepthReached = 0},
          root = NONE
        }
      else
        let
          val itemList = List.tabulate (n, fn i =>
            let val (id, b) = Vector.sub (items, i)
            in
              if not (isFiniteBox3 b) then
                MeshError.fail (MeshError.Degenerate, "SPATIAL_NONFINITE",
                  "buildBoxOctree received invalid or non-finite box at index " ^ Int.toString i)
              else (id, b)
            end)
          val (_, firstB) = hd itemList
          val tightBox = List.foldl (fn ((_, b), acc : Geom3d.box3) => {
            minX = Real.min (#minX acc, #minX b),
            minY = Real.min (#minY acc, #minY b),
            minZ = Real.min (#minZ acc, #minZ b),
            maxX = Real.max (#maxX acc, #maxX b),
            maxY = Real.max (#maxY acc, #maxY b),
            maxZ = Real.max (#maxZ acc, #maxZ b)
          }) firstB (tl itemList)
          val rootBox = Geom3d.padBox3 padEps tightBox

          val nodeCountRef = ref 0
          val leafCountRef = ref 0
          val maxDepthRef = ref 0

          fun buildNode (box : Geom3d.box3, depth : int, elems : (int * Geom3d.box3) list, cnt : int) : oct_node =
            let
              val () = nodeCountRef := !nodeCountRef + 1
              val () = if depth > !maxDepthRef then maxDepthRef := depth else ()
              val dx = #maxX box - #minX box
              val dy = #maxY box - #minY box
              val dz = #maxZ box - #minZ box
              val canSplit =
                cnt > leafCap andalso depth < maxDepth
                andalso dx > 0.0 andalso dy > 0.0 andalso dz > 0.0
            in
              if not canSplit then (
                leafCountRef := !leafCountRef + 1;
                OctLeaf {box = box, depth = depth, items = Vector.fromList elems}
              ) else
                let
                  val octBoxes = childOctantBoxes box
                  val buckets = List.map (fn ob =>
                    let
                      fun collect ([], acc, c) = (ob, List.rev acc, c)
                        | collect ((it as (_, ib)) :: rest, acc, c) =
                            if boxOverlaps (ib, ob) then collect (rest, it :: acc, c + 1)
                            else collect (rest, acc, c)
                    in
                      collect (elems, [], 0)
                    end) octBoxes
                  val nonEmpty = List.filter (fn (_, _, c) => c > 0) buckets
                  val totalRefs = List.foldl (fn ((_, _, c), s) => s + c) 0 nonEmpty
                in
                  if totalRefs > 4 * cnt orelse List.length nonEmpty = 0 then (
                    leafCountRef := !leafCountRef + 1;
                    OctLeaf {box = box, depth = depth, items = Vector.fromList elems}
                  ) else
                    let
                      val children = List.map (fn (ob, es, c) =>
                        buildNode (ob, depth + 1, es, c)) nonEmpty
                    in
                      OctInternal {box = box, depth = depth, children = children}
                    end
                end
            end

          val root = buildNode (rootBox, 0, itemList, n)
        in
          {
            bounds = Geom3d.Box3 rootBox,
            stats = {
              itemCount = n,
              nodeCount = !nodeCountRef,
              leafCount = !leafCountRef,
              maxDepthReached = !maxDepthRef
            },
            root = SOME root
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
    | SOME r =>
        let
          fun go (OctLeaf {box, depth, ...}, acc) = (depth, box) :: acc
            | go (OctInternal {children, ...}, acc) = List.foldl go acc children
        in
          List.rev (go (r, []))
        end

  fun octreeQueryBox (oct : octree, box : Geom3d.box3) : int list =
    if not (isFiniteBox3 box) then []
    else
      case #root oct of
        NONE => []
      | SOME r =>
          let
            fun go (OctLeaf {box = nBox, items, ...}, acc) =
                  if not (boxOverlaps (nBox, box)) then acc
                  else
                    Vector.foldl (fn ((id, ib), cur) =>
                      if boxOverlaps (ib, box) then id :: cur else cur) acc items
              | go (OctInternal {box = nBox, children, ...}, acc) =
                  if not (boxOverlaps (nBox, box)) then acc
                  else List.foldl go acc children
          in
            ListSort.sortUnique Int.compare (go (r, []))
          end

  fun octreeQuerySphere (oct : octree, center : Geom3d.point3, radius : real) : int list =
    if not (isFinitePt3 center) orelse Real.isNan radius orelse radius < 0.0 then []
    else
      case #root oct of
        NONE => []
      | SOME r =>
          let
            val r2 = radius * radius
            fun go (OctLeaf {box = nBox, items, ...}, acc) =
                  if boxDistSq (center, nBox) > r2 then acc
                  else
                    Vector.foldl (fn ((id, ib), cur) =>
                      if boxDistSq (center, ib) <= r2 then id :: cur else cur) acc items
              | go (OctInternal {box = nBox, children, ...}, acc) =
                  if boxDistSq (center, nBox) > r2 then acc
                  else List.foldl go acc children
          in
            ListSort.sortUnique Int.compare (go (r, []))
          end

  fun octreeQueryRay (oct : octree, ray : Geom3d.ray3, (tMin : real, tMax : real)) : int list =
    if Real.isNan tMin orelse Real.isNan tMax orelse tMin > tMax then []
    else
      case #root oct of
        NONE => []
      | SOME r =>
          let
            fun go (OctLeaf {box = nBox, items, ...}, acc) =
                  (case Geom3d.rayBox3 (ray, nBox, (tMin, tMax)) of
                     NONE => acc
                   | SOME _ => Vector.foldl (fn ((id, _), cur) => id :: cur) acc items)
              | go (OctInternal {box = nBox, children, ...}, acc) =
                  (case Geom3d.rayBox3 (ray, nBox, (tMin, tMax)) of
                     NONE => acc
                   | SOME _ => List.foldl go acc children)
          in
            ListSort.sortUnique Int.compare (go (r, []))
          end
end
