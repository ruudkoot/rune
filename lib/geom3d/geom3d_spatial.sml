(* 3D uniform spatial hash grid, balanced 3D KD-tree, adaptive 3D Octree,
   and periodic triclinic neighbor indexing. *)

(* Implements: GEOM3D_SPATIAL *)
structure Geom3dSpatial :> GEOM3D_SPATIAL =
struct
  type cell_box = {
    a : Geom3d.vec3,
    b : Geom3d.vec3,
    c : Geom3d.vec3,
    periodic : bool * bool * bool
  }

  (* ---- Internal numeric & sorting helpers ---- *)

  fun midpoint1 (lo : real, hi : real) : real =
    let val s = lo + hi
    in if Real.isFinite s then 0.5 * s else 0.5 * lo + 0.5 * hi end

  fun isFinitePt3 ({x, y, z} : Geom3d.point3) : bool =
    Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z

  fun isFiniteVec3 ({dx, dy, dz} : Geom3d.vec3) : bool =
    Real.isFinite dx andalso Real.isFinite dy andalso Real.isFinite dz

  fun isFiniteBox3 ({minX, minY, minZ, maxX, maxY, maxZ} : Geom3d.box3) : bool =
    Real.isFinite minX andalso Real.isFinite minY andalso Real.isFinite minZ
    andalso Real.isFinite maxX andalso Real.isFinite maxY andalso Real.isFinite maxZ
    andalso minX <= maxX andalso minY <= maxY andalso minZ <= maxZ

  fun isNanBox3 ({minX, minY, minZ, maxX, maxY, maxZ} : Geom3d.box3) : bool =
    Real.isNan minX orelse Real.isNan minY orelse Real.isNan minZ
    orelse Real.isNan maxX orelse Real.isNan maxY orelse Real.isNan maxZ

  fun isEmptyOrderBox3 ({minX, minY, minZ, maxX, maxY, maxZ} : Geom3d.box3) : bool =
    minX > maxX orelse minY > maxY orelse minZ > maxZ

  fun boxOverlaps3 (a : Geom3d.box3, b : Geom3d.box3) : bool =
    #minX a <= #maxX b andalso #maxX a >= #minX b
    andalso #minY a <= #maxY b andalso #maxY a >= #minY b
    andalso #minZ a <= #maxZ b andalso #maxZ a >= #minZ b

  fun sameBox3 (a : Geom3d.box3, b : Geom3d.box3) : bool =
    Real.== (#minX a, #minX b) andalso Real.== (#minY a, #minY b) andalso Real.== (#minZ a, #minZ b)
    andalso Real.== (#maxX a, #maxX b) andalso Real.== (#maxY a, #maxY b) andalso Real.== (#maxZ a, #maxZ b)

  fun vecFromPt ({x, y, z} : Geom3d.point3) : Geom3d.vec3 =
    {dx = x, dy = y, dz = z}

  fun pointToBoxDist3 ({x, y, z} : Geom3d.point3,
                       {minX, minY, minZ, maxX, maxY, maxZ} : Geom3d.box3) : real =
    let
      val dx = if x < minX then minX - x else if x > maxX then x - maxX else 0.0
      val dy = if y < minY then minY - y else if y > maxY then y - maxY else 0.0
      val dz = if z < minZ then minZ - z else if z > maxZ then z - maxZ else 0.0
    in
      Geom3d.norm3 {dx = dx, dy = dy, dz = dz}
    end

  fun boxToBoxDist3 (a : Geom3d.box3, b : Geom3d.box3) : real =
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
      Geom3d.norm3 {dx = dx, dy = dy, dz = dz}
    end

  fun shiftBox3 (b : Geom3d.box3, v : Geom3d.vec3) : Geom3d.box3 = {
    minX = #minX b + #dx v,
    minY = #minY b + #dy v,
    minZ = #minZ b + #dz v,
    maxX = #maxX b + #dx v,
    maxY = #maxY b + #dy v,
    maxZ = #maxZ b + #dz v
  }

  fun mergeSort (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun merge ([], ys, acc) = List.revAppend (acc, ys)
        | merge (xs, [], acc) = List.revAppend (acc, xs)
        | merge (x :: xs', y :: ys', acc) =
            case cmp (x, y) of
              GREATER => merge (x :: xs', ys', y :: acc)
            | _ => merge (xs', y :: ys', x :: acc)
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let val (l, r) = split (ys, [], [])
            in merge (sort l, sort r, []) end
    in
      sort xs
    end

  fun sortUniqueInt (xs : int list) : int list =
    let
      val sorted = mergeSort Int.compare xs
      fun dedup ([], acc) = List.rev acc
        | dedup (x :: rest, []) = dedup (rest, [x])
        | dedup (x :: rest, acc as prev :: _) =
            if x = prev then dedup (rest, acc)
            else dedup (rest, x :: acc)
    in
      dedup (sorted, [])
    end

  (* ---- Spatial hash helpers (31-bit safe) ---- *)

  val maxHashSpanAxis = 128
  val maxHashCellsTotal = 4096

  fun nextPow2 (n : int, cap : int) : int =
    let
      fun go p = if p >= n orelse p >= cap then p else go (p * 2)
    in
      go 16
    end

  fun hashCell3 (ix : int, iy : int, iz : int, mask : Word32.word) : int =
    let
      val wx = Word32.fromInt ix
      val wy = Word32.fromInt iy
      val wz = Word32.fromInt iz
      val h1 = Word32.xorb (Word32.* (wx, 0wx9e3779b1), Word32.* (wy, 0wx85ebca77))
      val h2 = Word32.xorb (h1, Word32.* (wz, 0wxc2b2ae3d))
      val h3 = Word32.xorb (h2, Word32.>> (h2, 0w16))
    in
      Word32.toInt (Word32.andb (h3, mask))
    end

  fun cellCoord (invCell : real, x : real) : int option =
    let
      val f = x * invCell
    in
      if not (Real.isFinite f) orelse f < ~1.0e8 orelse f > 1.0e8 then NONE
      else SOME (Real.floor f)
    end

  fun cellRange (invCell : real, lo : real, hi : real) : (int * int) option =
    if not (Real.isFinite invCell) then NONE
    else
      let
        val fl = lo * invCell
        val fh = hi * invCell
      in
        if not (Real.isFinite fl) orelse not (Real.isFinite fh)
           orelse fl < ~1.0e8 orelse fh > 1.0e8 then NONE
        else
          let
            val c0 = Real.floor fl
            val c1 = Real.floor fh
          in
            if c1 - c0 > maxHashSpanAxis then NONE
            else SOME (c0, c1)
          end
      end

  (* ---- Balanced 3D KD-tree ---- *)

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

  datatype kdtree = KdTree of {
    size : int,
    root : kd_node
  }

  fun coordAxis (p : Geom3d.point3, axis : int) : real =
    case axis of
      0 => #x p
    | 1 => #y p
    | _ => #z p

  fun buildKdTree (entries : (int * Geom3d.point3) vector) : kdtree =
    let
      val n = Vector.length entries
    in
      if n = 0 then
        KdTree {size = 0, root = KdEmpty}
      else
        let
          val arr = Array.tabulate (n, fn i =>
            let val (id, p) = Vector.sub (entries, i)
            in
              if isFinitePt3 p then (id, p) else raise Domain
            end)
          val tmp = Array.array (n, Array.sub (arr, 0))

          fun sortSlice (lo : int, hi : int, axis : int) : unit =
            let
              fun cmp ((id1, p1), (id2, p2)) =
                case Real.compare (coordAxis (p1, axis), coordAxis (p2, axis)) of
                  EQUAL => Int.compare (id1, id2)
                | ord => ord
              fun insertionSort (i : int) =
                if i >= hi then ()
                else
                  let
                    val v = Array.sub (arr, i)
                    fun shift j =
                      if j <= lo then Array.update (arr, lo, v)
                      else
                        let val prev = Array.sub (arr, j - 1)
                        in
                          case cmp (v, prev) of
                            LESS => (Array.update (arr, j, prev); shift (j - 1))
                          | _ => Array.update (arr, j, v)
                        end
                  in
                    shift i;
                    insertionSort (i + 1)
                  end
              fun go (l : int, r : int) : unit =
                if r - l <= 16 then
                  let
                    fun ins i =
                      if i >= r then ()
                      else
                        let
                          val v = Array.sub (arr, i)
                          fun sh j =
                            if j <= l then Array.update (arr, l, v)
                            else
                              let val prev = Array.sub (arr, j - 1)
                              in
                                case cmp (v, prev) of
                                  LESS => (Array.update (arr, j, prev); sh (j - 1))
                                | _ => Array.update (arr, j, v)
                              end
                        in
                          sh i;
                          ins (i + 1)
                        end
                  in
                    ins (l + 1)
                  end
                else
                  let
                    val m = l + (r - l) div 2
                    val () = go (l, m)
                    val () = go (m, r)
                    fun mergeOut (i, a, b) =
                      if a < m andalso b < r then
                        let
                          val av = Array.sub (arr, a)
                          val bv = Array.sub (arr, b)
                        in
                          case cmp (av, bv) of
                            GREATER => (Array.update (tmp, i, bv); mergeOut (i + 1, a, b + 1))
                          | _ => (Array.update (tmp, i, av); mergeOut (i + 1, a + 1, b))
                        end
                      else if a < m then
                        (Array.update (tmp, i, Array.sub (arr, a)); mergeOut (i + 1, a + 1, b))
                      else if b < r then
                        (Array.update (tmp, i, Array.sub (arr, b)); mergeOut (i + 1, a, b + 1))
                      else ()
                    fun copyBack i =
                      if i >= r then ()
                      else (Array.update (arr, i, Array.sub (tmp, i)); copyBack (i + 1))
                  in
                    mergeOut (l, l, m);
                    copyBack l
                  end
            in
              if hi - lo <= 16 then insertionSort (lo + 1)
              else go (lo, hi)
            end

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

          fun selectMedian (lo : int, hi : int, target : int, axis : int) : unit =
            let
              fun cmp ((id1, p1), (id2, p2)) =
                case Real.compare (coordAxis (p1, axis), coordAxis (p2, axis)) of
                  EQUAL => Int.compare (id1, id2)
                | ord => ord
              fun swap (i, j) =
                if i = j then ()
                else
                  let val t = Array.sub (arr, i)
                  in
                    Array.update (arr, i, Array.sub (arr, j));
                    Array.update (arr, j, t)
                  end
              fun medianOf3 (a, b, c) =
                let
                  val va = Array.sub (arr, a)
                  val vb = Array.sub (arr, b)
                  val vc = Array.sub (arr, c)
                in
                  case cmp (va, vb) of
                    LESS =>
                      (case cmp (vb, vc) of
                         LESS => vb
                       | _ => (case cmp (va, vc) of LESS => vc | _ => va))
                  | _ =>
                      (case cmp (va, vc) of
                         LESS => va
                       | _ => (case cmp (vb, vc) of LESS => vc | _ => vb))
                end
              fun log2Floor (m, acc) =
                if m <= 1 then acc else log2Floor (m div 2, acc + 1)
              fun intro (l : int, r : int, depthLim : int) : unit =
                if r - l <= 16 orelse depthLim <= 0 then
                  sortSlice (l, r, axis)
                else
                  let
                    val m = l + (r - l) div 2
                    val piv = medianOf3 (l, m, r - 1)
                    fun part (lt, i, gt) =
                      if i >= gt then (lt, gt)
                      else
                        case cmp (Array.sub (arr, i), piv) of
                          LESS => (swap (lt, i); part (lt + 1, i + 1, gt))
                        | GREATER => (swap (i, gt - 1); part (lt, i, gt - 1))
                        | EQUAL => part (lt, i + 1, gt)
                    val (lt, gt) = part (l, l, r)
                  in
                    if target < lt then intro (l, lt, depthLim - 1)
                    else if target >= gt then intro (gt, r, depthLim - 1)
                    else ()
                  end
            in
              intro (lo, hi, 2 * log2Floor (hi - lo, 0) + 2)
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
                val mid = lo + (hi - lo) div 2
                val () = selectMedian (lo, hi, mid, axis)
                val (id, p) = Array.sub (arr, mid)
              in
                KdNode {
                  id = id,
                  pt = p,
                  axis = axis,
                  box = box,
                  left = build (lo, mid),
                  right = build (mid + 1, hi)
                }
              end
        in
          KdTree {size = n, root = build (0, n)}
        end
    end

  fun kdSize (KdTree {size, ...}) : int = size

  fun kdNearest (KdTree {size, root}, query : Geom3d.point3) : (int * real) option =
    if not (isFinitePt3 query) then raise Domain
    else if size = 0 then NONE
    else
      let
        fun visit (KdEmpty, best) = best
          | visit (KdNode {id, pt, axis, box, left, right}, best) =
              let
                val prune =
                  case best of
                    NONE => false
                  | SOME (_, bd) => pointToBoxDist3 (query, box) > bd * (1.0 + 1.0e~13)
              in
                if prune then best
                else
                  let
                    val d = Geom3d.dist3 (query, pt)
                    val best1 =
                      case best of
                        NONE => SOME (id, d)
                      | SOME (bid, bd) =>
                          if d < bd orelse (Real.== (d, bd) andalso id < bid) then SOME (id, d)
                          else best
                    val qv = coordAxis (query, axis)
                    val sv = coordAxis (pt, axis)
                    val (first, second) = if qv <= sv then (left, right) else (right, left)
                    val best2 = visit (first, best1)
                  in
                    visit (second, best2)
                  end
              end
      in
        visit (root, NONE)
      end

  fun betterPair ((id1 : int, d1 : real), (id2 : int, d2 : real)) : bool =
    d1 < d2 orelse (Real.== (d1, d2) andalso id1 < id2)

  fun worsePair (a, b) = betterPair (b, a)

  fun kdNearestK (KdTree {size, root}, query : Geom3d.point3, k : int) : (int * real) list =
    if k < 0 orelse not (isFinitePt3 query) then raise Domain
    else if k = 0 orelse size = 0 then []
    else
      let
        val cap = Int.min (k, size)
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

        fun offer (id : int, d : real) : unit =
          let val n = !lenRef
          in
            if n < cap then (
              Array.update (heap, n, (id, d));
              lenRef := n + 1;
              siftUp n
            ) else if betterPair ((id, d), Array.sub (heap, 0)) then (
              Array.update (heap, 0, (id, d));
              siftDown (0, cap)
            ) else ()
          end

        fun visit KdEmpty : unit = ()
          | visit (KdNode {id, pt, axis, box, left, right}) =
              let
                val n = !lenRef
                val prune =
                  if n < cap then false
                  else
                    let val (_, worstD) = Array.sub (heap, 0)
                    in pointToBoxDist3 (query, box) > worstD * (1.0 + 1.0e~13) end
              in
                if prune then ()
                else
                  let
                    val () = offer (id, Geom3d.dist3 (query, pt))
                    val qv = coordAxis (query, axis)
                    val sv = coordAxis (pt, axis)
                    val (first, second) = if qv <= sv then (left, right) else (right, left)
                  in
                    visit first;
                    visit second
                  end
              end

        val () = visit root
        val count = !lenRef
        val raw = List.tabulate (count, fn i => Array.sub (heap, i))
      in
        mergeSort (fn ((id1, d1), (id2, d2)) =>
          case Real.compare (d1, d2) of
            EQUAL => Int.compare (id1, id2)
          | ord => ord) raw
      end

  fun kdQueryRadius (KdTree {size, root}, center : Geom3d.point3, radius : real) : (int * real) list =
    if not (isFinitePt3 center) orelse not (Real.isFinite radius) orelse radius < 0.0 then
      raise Domain
    else if size = 0 then []
    else
      let
        val limit = radius * (1.0 + 1.0e~13)
        fun visit (KdEmpty, acc) = acc
          | visit (KdNode {id, pt, box, left, right, ...}, acc) =
              if pointToBoxDist3 (center, box) > limit then acc
              else
                let
                  val d = Geom3d.dist3 (center, pt)
                  val acc1 = if d <= radius then (id, d) :: acc else acc
                in
                  visit (right, visit (left, acc1))
                end
      in
        mergeSort (fn ((id1, d1), (id2, d2)) =>
          case Real.compare (d1, d2) of
            EQUAL => Int.compare (id1, id2)
          | ord => ord) (visit (root, []))
      end

  fun kdQueryBox (KdTree {size, root}, box : Geom3d.box3) : int list =
    if isNanBox3 box then raise Domain
    else if size = 0 orelse isEmptyOrderBox3 box then []
    else
      let
        fun visit (KdEmpty, acc) = acc
          | visit (KdNode {id, pt, box = nBox, left, right, ...}, acc) =
              if not (boxOverlaps3 (nBox, box)) then acc
              else
                let
                  val acc1 = if Geom3d.containsPoint3 (box, pt) then id :: acc else acc
                in
                  visit (right, visit (left, acc1))
                end
      in
        mergeSort Int.compare (visit (root, []))
      end

  (* ---- Adaptive 3D Octree ---- *)

  datatype oct_node =
      OctLeaf of {
        box : Geom3d.box3,
        items : (int * Geom3d.box3) vector
      }
    | OctInternal of {
        box : Geom3d.box3,
        children : oct_node list
      }

  datatype octree = Octree of {
    bounds : Geom3d.box3 option,
    root : oct_node option
  }

  fun childOctBoxes (b : Geom3d.box3) : Geom3d.box3 list =
    let
      fun splitAxis (lo : real, hi : real) : (real * real) list =
        if hi <= lo then [(lo, hi)]
        else
          let val mid = midpoint1 (lo, hi)
          in
            if lo < mid andalso mid < hi then [(lo, mid), (mid, hi)]
            else [(lo, hi)]
          end
      val xs = splitAxis (#minX b, #maxX b)
      val ys = splitAxis (#minY b, #maxY b)
      val zs = splitAxis (#minZ b, #maxZ b)
    in
      List.concat (List.map (fn (x0, x1) =>
        List.concat (List.map (fn (y0, y1) =>
          List.map (fn (z0, z1) =>
            {minX = x0, minY = y0, minZ = z0, maxX = x1, maxY = y1, maxZ = z1}) zs) ys)) xs)
    end

  fun unionItemBoxes (firstB : Geom3d.box3, rest : (int * Geom3d.box3) list) : Geom3d.box3 =
    List.foldl (fn ((_, b), acc : Geom3d.box3) => {
      minX = Real.min (#minX acc, #minX b),
      minY = Real.min (#minY acc, #minY b),
      minZ = Real.min (#minZ acc, #minZ b),
      maxX = Real.max (#maxX acc, #maxX b),
      maxY = Real.max (#maxY acc, #maxY b),
      maxZ = Real.max (#maxZ acc, #maxZ b)
    }) firstB rest

  fun buildOctree {maxDepth : int, maxLeafItems : int}
                  (items : (int * Geom3d.box3) vector) : octree =
    if maxDepth <= 0 orelse maxLeafItems <= 0 then raise Domain
    else
      let
        val n = Vector.length items
      in
        if n = 0 then
          Octree {bounds = NONE, root = NONE}
        else
          let
            val itemList = List.tabulate (n, fn i =>
              let val (id, b) = Vector.sub (items, i)
              in
                if isFiniteBox3 b then (id, b) else raise Domain
              end)
            val (_, firstB) = hd itemList
            val rootBox = unionItemBoxes (firstB, tl itemList)

            fun buildNode (box : Geom3d.box3, depth : int, elems : (int * Geom3d.box3) list, cnt : int) : oct_node =
              if cnt <= maxLeafItems orelse depth >= maxDepth then
                OctLeaf {box = box, items = Vector.fromList elems}
              else
                let
                  val octBoxes = childOctBoxes box
                in
                  if List.length octBoxes <= 1 then
                    OctLeaf {box = box, items = Vector.fromList elems}
                  else
                    let
                      val buckets = List.map (fn ob =>
                        let
                          fun collect ([], acc, c) = (ob, List.rev acc, c)
                            | collect ((it as (_, ib)) :: rest, acc, c) =
                                if boxOverlaps3 (ib, ob) then collect (rest, it :: acc, c + 1)
                                else collect (rest, acc, c)
                        in
                          collect (elems, [], 0)
                        end) octBoxes
                      val nonEmpty = List.filter (fn (_, _, c) => c > 0) buckets
                      val totalRefs = List.foldl (fn ((_, _, c), s) => s + c) 0 nonEmpty
                    in
                      if List.null nonEmpty orelse totalRefs > 4 * cnt then
                        OctLeaf {box = box, items = Vector.fromList elems}
                      else
                        case nonEmpty of
                          [(ob, es, c)] =>
                            let
                              val tight = unionItemBoxes (#2 (hd es), tl es)
                            in
                              if sameBox3 (ob, box) orelse sameBox3 (tight, box)
                                 orelse List.length (childOctBoxes tight) <= 1 then
                                OctLeaf {box = tight, items = Vector.fromList es}
                              else
                                buildNode (tight, depth + 1, es, c)
                            end
                        | _ =>
                            OctInternal {
                              box = box,
                              children = List.map (fn (ob, es, c) =>
                                buildNode (ob, depth + 1, es, c)) nonEmpty
                            }
                    end
                end

            val root = buildNode (rootBox, 0, itemList, n)
          in
            Octree {bounds = SOME rootBox, root = SOME root}
          end
      end

  fun octreeBounds (Octree {bounds, ...}) : Geom3d.box3 option = bounds

  fun octreeQueryBox (Octree {root, ...}, box : Geom3d.box3) : int list =
    if isNanBox3 box then raise Domain
    else if isEmptyOrderBox3 box then []
    else
      case root of
        NONE => []
      | SOME r =>
          let
            fun go (OctLeaf {box = nBox, items}, acc) =
                  if not (boxOverlaps3 (nBox, box)) then acc
                  else
                    Vector.foldl (fn ((id, ib), cur) =>
                      if boxOverlaps3 (ib, box) then id :: cur else cur) acc items
              | go (OctInternal {box = nBox, children}, acc) =
                  if not (boxOverlaps3 (nBox, box)) then acc
                  else List.foldl go acc children
          in
            sortUniqueInt (go (r, []))
          end

  fun octreeQuerySphere (Octree {root, ...}, center : Geom3d.point3, radius : real) : int list =
    if not (isFinitePt3 center) orelse not (Real.isFinite radius) orelse radius < 0.0 then
      raise Domain
    else
      case root of
        NONE => []
      | SOME r =>
          let
            val limit = radius * (1.0 + 1.0e~13)
            fun go (OctLeaf {box = nBox, items}, acc) =
                  if pointToBoxDist3 (center, nBox) > limit then acc
                  else
                    Vector.foldl (fn ((id, ib), cur) =>
                      if pointToBoxDist3 (center, ib) <= radius then id :: cur else cur) acc items
              | go (OctInternal {box = nBox, children}, acc) =
                  if pointToBoxDist3 (center, nBox) > limit then acc
                  else List.foldl go acc children
          in
            sortUniqueInt (go (r, []))
          end

  fun octreeQueryRay (Octree {root, ...}, origin : Geom3d.point3, dir : Geom3d.vec3, tMax : real) : int list =
    case root of
      NONE => []
    | SOME r =>
        let
          val ray : Geom3d.ray3 = {origin = origin, dir = dir}
          fun go (OctLeaf {box = nBox, items}, acc) =
                (case Geom3d.rayBox3 (ray, nBox, (0.0, tMax)) of
                   NONE => acc
                 | SOME _ =>
                     Vector.foldl (fn ((id, ib), cur) =>
                       case Geom3d.rayBox3 (ray, ib, (0.0, tMax)) of
                         NONE => cur
                       | SOME _ => id :: cur) acc items)
            | go (OctInternal {box = nBox, children}, acc) =
                (case Geom3d.rayBox3 (ray, nBox, (0.0, tMax)) of
                   NONE => acc
                 | SOME _ => List.foldl go acc children)
        in
          sortUniqueInt (go (r, []))
        end

  (* ---- Cell grid ---- *)

  datatype cell_grid = CGrid of {
    cellSize : real,
    invCell : real,
    ids : int vector,
    pts : Geom3d.point3 vector,
    ixs : int vector,
    iys : int vector,
    izs : int vector,
    inHash : bool vector,
    mask : Word32.word,
    buckets : int list array,
    overflow : int list,
    kd : kdtree
  }

  fun buildCellGrid (cellSize : real) (entries : (int * Geom3d.point3) vector) : cell_grid =
    if not (Real.isFinite cellSize) orelse cellSize <= 0.0 then raise Domain
    else
      let
        val n = Vector.length entries
        val () =
          Vector.app (fn (_, p) =>
            if isFinitePt3 p then () else raise Domain) entries
        val invCell = 1.0 / cellSize
        val ids = Vector.tabulate (n, fn i => #1 (Vector.sub (entries, i)))
        val pts = Vector.tabulate (n, fn i => #2 (Vector.sub (entries, i)))
        val numBuckets = nextPow2 (Int.max (16, n * 2), 65536)
        val mask = Word32.fromInt (numBuckets - 1)
        val buckets = Array.array (numBuckets, [] : int list)
        val ixArr = Array.array (n, 0)
        val iyArr = Array.array (n, 0)
        val izArr = Array.array (n, 0)
        val inHashArr = Array.array (n, false)
        val overflow = ref ([] : int list)

        fun insertIdx idx =
          if idx >= n then ()
          else
            let
              val {x, y, z} = Vector.sub (pts, idx)
            in
              case (cellCoord (invCell, x), cellCoord (invCell, y), cellCoord (invCell, z)) of
                (SOME ix, SOME iy, SOME iz) =>
                  let val h = hashCell3 (ix, iy, iz, mask)
                  in
                    Array.update (ixArr, idx, ix);
                    Array.update (iyArr, idx, iy);
                    Array.update (izArr, idx, iz);
                    Array.update (inHashArr, idx, true);
                    Array.update (buckets, h, idx :: Array.sub (buckets, h))
                  end
              | _ => overflow := idx :: !overflow;
              insertIdx (idx + 1)
            end
        val () = insertIdx 0
      in
        CGrid {
          cellSize = cellSize,
          invCell = invCell,
          ids = ids,
          pts = pts,
          ixs = Array.vector ixArr,
          iys = Array.vector iyArr,
          izs = Array.vector izArr,
          inHash = Array.vector inHashArr,
          mask = mask,
          buckets = buckets,
          overflow = List.rev (!overflow),
          kd = buildKdTree entries
        }
      end

  fun spanCellsCount (x0, x1, y0, y1, z0, z1) : int =
    (x1 - x0 + 1) * (y1 - y0 + 1) * (z1 - z0 + 1)

  fun queryRadiusIndices (CGrid {invCell, pts, ixs, iys, izs, mask, buckets, overflow, ...},
                          center : Geom3d.point3, radius : real) : (int * real) list =
    let
      val n = Vector.length pts
    in
      if n = 0 then []
      else
        let
          val pad = radius * (1.0 + 1.0e~12) + 1.0e~15 * Real.max (1.0, Geom3d.norm3 (vecFromPt center))
          fun linearScan () =
            let
              fun loop (idx, acc) =
                if idx >= n then acc
                else
                  let val d = Geom3d.dist3 (center, Vector.sub (pts, idx))
                  in
                    if d <= radius then loop (idx + 1, (idx, d) :: acc)
                    else loop (idx + 1, acc)
                  end
            in
              loop (0, [])
            end
        in
          if not (Real.isFinite pad) then linearScan ()
          else
            case (cellRange (invCell, #x center - pad, #x center + pad),
                  cellRange (invCell, #y center - pad, #y center + pad),
                  cellRange (invCell, #z center - pad, #z center + pad)) of
              (SOME (x0, x1), SOME (y0, y1), SOME (z0, z1)) =>
                if spanCellsCount (x0, x1, y0, y1, z0, z1) > Int.min (maxHashCellsTotal, 4 * n + 27) then
                  linearScan ()
                else
                  let
                    val out = ref ([] : (int * real) list)
                    fun checkCandidate idx =
                      let val d = Geom3d.dist3 (center, Vector.sub (pts, idx))
                      in if d <= radius then out := (idx, d) :: !out else () end
                    val () = List.app checkCandidate overflow
                    fun scanCell (ix, iy, iz, []) = ()
                      | scanCell (ix, iy, iz, idx :: rest) =
                          (if Vector.sub (ixs, idx) = ix
                              andalso Vector.sub (iys, idx) = iy
                              andalso Vector.sub (izs, idx) = iz
                           then checkCandidate idx
                           else ();
                           scanCell (ix, iy, iz, rest))
                    fun loopX ix =
                      if ix > x1 then ()
                      else
                        let
                          fun loopY iy =
                            if iy > y1 then ()
                            else
                              let
                                fun loopZ iz =
                                  if iz > z1 then ()
                                  else (
                                    scanCell (ix, iy, iz, Array.sub (buckets, hashCell3 (ix, iy, iz, mask)));
                                    loopZ (iz + 1)
                                  )
                              in
                                loopZ z0;
                                loopY (iy + 1)
                              end
                        in
                          loopY y0;
                          loopX (ix + 1)
                        end
                    val () = loopX x0
                  in
                    !out
                  end
            | _ => linearScan ()
        end
    end

  fun queryRadius (g as CGrid {ids, ...}, center : Geom3d.point3, radius : real) : (int * real) list =
    if not (isFinitePt3 center) orelse not (Real.isFinite radius) orelse radius < 0.0 then
      raise Domain
    else
      let
        val raw = queryRadiusIndices (g, center, radius)
        val mapped = List.map (fn (idx, d) => (Vector.sub (ids, idx), d)) raw
      in
        mergeSort (fn ((id1, d1), (id2, d2)) =>
          case Real.compare (d1, d2) of
            EQUAL => Int.compare (id1, id2)
          | ord => ord) mapped
      end

  fun queryBox (CGrid {invCell, ids, pts, ixs, iys, izs, mask, buckets, overflow, ...},
                box : Geom3d.box3) : int list =
    if Real.isNan (#minX box) orelse Real.isNan (#minY box) orelse Real.isNan (#minZ box)
       orelse Real.isNan (#maxX box) orelse Real.isNan (#maxY box) orelse Real.isNan (#maxZ box)
    then raise Domain
    else if #minX box > #maxX box orelse #minY box > #maxY box orelse #minZ box > #maxZ box then
      []
    else
      let
        val n = Vector.length pts
      in
        if n = 0 then []
        else
          let
            fun linearScan () =
              let
                fun loop (idx, acc) =
                  if idx >= n then acc
                  else
                    if Geom3d.containsPoint3 (box, Vector.sub (pts, idx)) then
                      loop (idx + 1, Vector.sub (ids, idx) :: acc)
                    else
                      loop (idx + 1, acc)
              in
                loop (0, [])
              end
            val rawIds =
              case (cellRange (invCell, #minX box, #maxX box),
                    cellRange (invCell, #minY box, #maxY box),
                    cellRange (invCell, #minZ box, #maxZ box)) of
                (SOME (x0, x1), SOME (y0, y1), SOME (z0, z1)) =>
                  if spanCellsCount (x0, x1, y0, y1, z0, z1) > Int.min (maxHashCellsTotal, 4 * n + 27) then
                    linearScan ()
                  else
                    let
                      val out = ref ([] : int list)
                      fun checkIdx idx =
                        if Geom3d.containsPoint3 (box, Vector.sub (pts, idx)) then
                          out := Vector.sub (ids, idx) :: !out
                        else ()
                      val () = List.app checkIdx overflow
                      fun scanCell (ix, iy, iz, []) = ()
                        | scanCell (ix, iy, iz, idx :: rest) =
                            (if Vector.sub (ixs, idx) = ix
                                andalso Vector.sub (iys, idx) = iy
                                andalso Vector.sub (izs, idx) = iz
                             then checkIdx idx
                             else ();
                             scanCell (ix, iy, iz, rest))
                      fun loopX ix =
                        if ix > x1 then ()
                        else
                          let
                            fun loopY iy =
                              if iy > y1 then ()
                              else
                                let
                                  fun loopZ iz =
                                    if iz > z1 then ()
                                    else (
                                      scanCell (ix, iy, iz, Array.sub (buckets, hashCell3 (ix, iy, iz, mask)));
                                      loopZ (iz + 1)
                                    )
                                in
                                  loopZ z0;
                                  loopY (iy + 1)
                                end
                          in
                            loopY y0;
                            loopX (ix + 1)
                          end
                      val () = loopX x0
                    in
                      !out
                    end
              | _ => linearScan ()
          in
            mergeSort Int.compare rawIds
          end
      end

  fun queryPairsWithin (CGrid {invCell, ids, pts, ixs, iys, izs, inHash, mask, buckets, overflow, ...},
                        cutoff : real) : (int * int * real) list =
    if not (Real.isFinite cutoff) orelse cutoff < 0.0 then raise Domain
    else
      let
        val n = Vector.length pts
      in
        if n < 2 then []
        else
          let
            val spanEst = cutoff * invCell
            fun linearPairs () =
              let
                fun outer (a, acc) =
                  if a >= n - 1 then acc
                  else
                    let
                      val pa = Vector.sub (pts, a)
                      val idA = Vector.sub (ids, a)
                      fun inner (b, acc2) =
                        if b >= n then outer (a + 1, acc2)
                        else
                          let val d = Geom3d.dist3 (pa, Vector.sub (pts, b))
                          in
                            if d <= cutoff then inner (b + 1, (idA, Vector.sub (ids, b), d) :: acc2)
                            else inner (b + 1, acc2)
                          end
                    in
                      inner (a + 1, acc)
                    end
              in
                outer (0, [])
              end
            val useLinear =
              not (Real.isFinite spanEst) orelse spanEst > 8.0
              orelse not (List.null overflow)
              orelse (let val s = Real.ceil spanEst in (2 * s + 1) * (2 * s + 1) * (2 * s + 1) > 2 * n + 27 end)
            val raw =
              if useLinear then linearPairs ()
              else
                let
                  val out = ref ([] : (int * int * real) list)
                  fun loopA a =
                    if a >= n - 1 then ()
                    else
                      let
                        val pa = Vector.sub (pts, a)
                        val idA = Vector.sub (ids, a)
                        val maxAbsC = Real.max (Real.abs (#x pa), Real.max (Real.abs (#y pa), Real.abs (#z pa)))
                        val pad = cutoff * (1.0 + 1.0e~12) + 1.0e~15 * Real.max (1.0, maxAbsC)
                      in
                        if not (Vector.sub (inHash, a)) then loopA (a + 1)
                        else
                          case (cellRange (invCell, #x pa - pad, #x pa + pad),
                                cellRange (invCell, #y pa - pad, #y pa + pad),
                                cellRange (invCell, #z pa - pad, #z pa + pad)) of
                            (SOME (x0, x1), SOME (y0, y1), SOME (z0, z1)) =>
                              let
                                fun scanCell (ix, iy, iz, []) = ()
                                  | scanCell (ix, iy, iz, b :: rest) =
                                      (if b > a
                                          andalso Vector.sub (ixs, b) = ix
                                          andalso Vector.sub (iys, b) = iy
                                          andalso Vector.sub (izs, b) = iz
                                       then
                                         let val d = Geom3d.dist3 (pa, Vector.sub (pts, b))
                                         in if d <= cutoff then out := (idA, Vector.sub (ids, b), d) :: !out else () end
                                       else ();
                                       scanCell (ix, iy, iz, rest))
                                fun loopX ix =
                                  if ix > x1 then ()
                                  else
                                    let
                                      fun loopY iy =
                                        if iy > y1 then ()
                                        else
                                          let
                                            fun loopZ iz =
                                              if iz > z1 then ()
                                              else (
                                                scanCell (ix, iy, iz, Array.sub (buckets, hashCell3 (ix, iy, iz, mask)));
                                                loopZ (iz + 1)
                                              )
                                          in
                                            loopZ z0;
                                            loopY (iy + 1)
                                          end
                                    in
                                      loopY y0;
                                      loopX (ix + 1)
                                    end
                              in
                                loopX x0;
                                loopA (a + 1)
                              end
                          | _ =>
                              let
                                fun inner b =
                                  if b >= n then ()
                                  else
                                    let val d = Geom3d.dist3 (pa, Vector.sub (pts, b))
                                    in
                                      if d <= cutoff then out := (idA, Vector.sub (ids, b), d) :: !out else ();
                                      inner (b + 1)
                                    end
                              in
                                inner (a + 1);
                                loopA (a + 1)
                              end
                      end
                  val () = loopA 0
                in
                  !out
                end
          in
            mergeSort (fn ((i1, j1, d1), (i2, j2, d2)) =>
              case Int.compare (i1, i2) of
                EQUAL => (case Int.compare (j1, j2) of EQUAL => Real.compare (d1, d2) | o2 => o2)
              | o1 => o1) raw
          end
      end

  fun nearestK (CGrid {kd, ...}, center : Geom3d.point3, k : int) : (int * real) list =
    kdNearestK (kd, center, k)

  (* ---- Periodic triclinic grid ---- *)

  datatype periodic_grid = PGrid of {
    box : cell_box,
    ra : Geom3d.vec3,
    rb : Geom3d.vec3,
    rc : Geom3d.vec3,
    origIds : int vector,
    origPts : Geom3d.point3 vector,
    wrappedPts : Geom3d.point3 vector,
    wraps : (real * real * real) vector,
    wrappedAABB : Geom3d.box3 option,
    fracSpan : real * real * real,
    coordScale : real,
    hashGrid : cell_grid
  }

  val singularVolEps = 1.0e~12

  fun buildPeriodicGrid (box : cell_box, cellSize : real)
                        (entries : (int * Geom3d.point3) vector) : periodic_grid =
    if not (Real.isFinite cellSize) orelse cellSize <= 0.0 then raise Domain
    else if not (isFiniteVec3 (#a box) andalso isFiniteVec3 (#b box) andalso isFiniteVec3 (#c box)) then
      raise Domain
    else
      let
        val a = #a box
        val b = #b box
        val c = #c box
        val (pa, pb, pc) = #periodic box
        val bxc = Geom3d.cross3 (b, c)
        val cxa = Geom3d.cross3 (c, a)
        val axb = Geom3d.cross3 (a, b)
        val vol = Geom3d.dot3 (a, bxc)
      in
        if not (Real.isFinite vol) orelse Real.abs vol <= singularVolEps then raise Domain
        else
          let
            val invVol = 1.0 / vol
            val ra = Geom3d.scale3 (invVol, bxc)
            val rb = Geom3d.scale3 (invVol, cxa)
            val rc = Geom3d.scale3 (invVol, axb)
          in
            if not (isFiniteVec3 ra andalso isFiniteVec3 rb andalso isFiniteVec3 rc) then raise Domain
            else
              let
                val n = Vector.length entries
                val () =
                  Vector.app (fn (_, p) =>
                    if isFinitePt3 p then () else raise Domain) entries
                val origIds = Vector.tabulate (n, fn i => #1 (Vector.sub (entries, i)))
                val origPts = Vector.tabulate (n, fn i => #2 (Vector.sub (entries, i)))
                val wrapsArr = Array.array (n, (0.0, 0.0, 0.0))
                val wrappedArr = Array.array (n, Geom3d.origin3)
                fun computeWrap i =
                  if i >= n then ()
                  else
                    let
                      val p = Vector.sub (origPts, i)
                      val pv = vecFromPt p
                      val fa = Geom3d.dot3 (ra, pv)
                      val fb = Geom3d.dot3 (rb, pv)
                      val fc = Geom3d.dot3 (rc, pv)
                      val wa = if pa then Real.realFloor fa else 0.0
                      val wb = if pb then Real.realFloor fb else 0.0
                      val wc = if pc then Real.realFloor fc else 0.0
                    in
                      if not (Real.isFinite wa andalso Real.isFinite wb andalso Real.isFinite wc) then
                        raise Domain
                      else
                        let
                          val shift =
                            Geom3d.addVec3 (
                              Geom3d.scale3 (wa, a),
                              Geom3d.addVec3 (Geom3d.scale3 (wb, b), Geom3d.scale3 (wc, c)))
                          val wp = Geom3d.sub3 (p, shift)
                        in
                          if not (isFinitePt3 wp) then raise Domain
                          else (
                            Array.update (wrapsArr, i, (wa, wb, wc));
                            Array.update (wrappedArr, i, wp);
                            computeWrap (i + 1)
                          )
                        end
                    end
                val () = computeWrap 0
                val wraps = Array.vector wrapsArr
                val wrappedPts = Array.vector wrappedArr
                val wrappedAABB =
                  if n = 0 then NONE
                  else
                    let
                      val p0 = Vector.sub (wrappedPts, 0)
                      fun loop (i, minX, minY, minZ, maxX, maxY, maxZ) =
                        if i >= n then
                          SOME {minX = minX, minY = minY, minZ = minZ,
                                maxX = maxX, maxY = maxY, maxZ = maxZ}
                        else
                          let val p = Vector.sub (wrappedPts, i)
                          in
                            loop (i + 1,
                              Real.min (minX, #x p), Real.min (minY, #y p), Real.min (minZ, #z p),
                              Real.max (maxX, #x p), Real.max (maxY, #y p), Real.max (maxZ, #z p))
                          end
                    in
                      loop (1, #x p0, #y p0, #z p0, #x p0, #y p0, #z p0)
                    end
                val fracSpan =
                  if n = 0 then (1.0, 1.0, 1.0)
                  else
                    let
                      val v0 = vecFromPt (Vector.sub (wrappedPts, 0))
                      val f0a = Geom3d.dot3 (ra, v0)
                      val f0b = Geom3d.dot3 (rb, v0)
                      val f0c = Geom3d.dot3 (rc, v0)
                      fun loop (i, minA, maxA, minB, maxB, minC, maxC) =
                        if i >= n then
                          (Real.max (1.0, maxA - minA),
                           Real.max (1.0, maxB - minB),
                           Real.max (1.0, maxC - minC))
                        else
                          let
                            val vi = vecFromPt (Vector.sub (wrappedPts, i))
                            val fa = Geom3d.dot3 (ra, vi)
                            val fb = Geom3d.dot3 (rb, vi)
                            val fc = Geom3d.dot3 (rc, vi)
                          in
                            loop (i + 1,
                              Real.min (minA, fa), Real.max (maxA, fa),
                              Real.min (minB, fb), Real.max (maxB, fb),
                              Real.min (minC, fc), Real.max (maxC, fc))
                          end
                    in
                      loop (1, f0a, f0a, f0b, f0b, f0c, f0c)
                    end
                val coordScale =
                  Vector.foldl (fn (p, acc) =>
                    Real.max (acc,
                      Real.max (Real.abs (#x p), Real.max (Real.abs (#y p), Real.abs (#z p)))))
                    1.0 origPts
                val hashGrid =
                  buildCellGrid cellSize (Vector.tabulate (n, fn idx => (idx, Vector.sub (wrappedPts, idx))))
              in
                PGrid {
                  box = box,
                  ra = ra,
                  rb = rb,
                  rc = rc,
                  origIds = origIds,
                  origPts = origPts,
                  wrappedPts = wrappedPts,
                  wraps = wraps,
                  wrappedAABB = wrappedAABB,
                  fracSpan = fracSpan,
                  coordScale = coordScale,
                  hashGrid = hashGrid
                }
              end
          end
      end

  fun lexPos (sx : int, sy : int, sz : int) : bool =
    sx > 0 orelse (sx = 0 andalso (sy > 0 orelse (sy = 0 andalso sz > 0)))

  fun queryPeriodicPairs (PGrid {box, ra, rb, rc, origIds, origPts, wrappedPts, wraps, wrappedAABB, fracSpan, coordScale, hashGrid},
                          cutoff : real)
      : {i : int, j : int, shift : int * int * int, dist : real} list =
    if not (Real.isFinite cutoff) orelse cutoff < 0.0 then raise Domain
    else
      case wrappedAABB of
        NONE => []
      | SOME aabb =>
          let
            val n = Vector.length origPts
            val a = #a box
            val b = #b box
            val c = #c box
            val (pa, pb, pc) = #periodic box
            val (spanA, spanB, spanC) = fracSpan
            fun axisShiftBound (isPer, rk, spK) =
              if not isPer then 0
              else
                let val bound = Geom3d.norm3 rk * cutoff * (1.0 + 1.0e~12) + spK + 1.0e~12
                in
                  if not (Real.isFinite bound) orelse bound > 1.0e8 then raise Domain
                  else Real.floor bound + 1
                end
            val ma = axisShiftBound (pa, ra, spanA)
            val mb = axisShiftBound (pb, rb, spanB)
            val mc = axisShiftBound (pc, rc, spanC)
            val aabbScale =
              Real.max (coordScale,
                Real.max (Real.max (Real.abs (#minX aabb), Real.abs (#maxX aabb)),
                          Real.max (Real.max (Real.abs (#minY aabb), Real.abs (#maxY aabb)),
                                    Real.max (Real.abs (#minZ aabb), Real.abs (#maxZ aabb)))))
            val cutoffPad = cutoff * (1.0 + 1.0e~12) + 1.0e~11 * aabbScale
            val CGrid {invCell, overflow, ...} = hashGrid
            val spanEst = cutoffPad * invCell
            val useLinearScan =
              not (Real.isFinite spanEst) orelse spanEst > 8.0
              orelse not (List.null overflow)
              orelse (let val s = Real.ceil spanEst in (2 * s + 1) * (2 * s + 1) * (2 * s + 1) > 2 * n + 27 end)

            val out = ref ([] : {i : int, j : int, shift : int * int * int, dist : real} list)

            fun safeShift (isPer, s', wA, wB) =
              if not isPer then 0
              else
                let val dw = wA - wB
                in
                  if not (Real.isFinite dw) then raise Domain
                  else (s' + Real.round dw) handle Overflow => raise Domain
                end

            fun checkAndEmit (idxA, idxB, sx', sy', sz') =
              if idxB < idxA then ()
              else
                let
                  val (waA, wbA, wcA) = Vector.sub (wraps, idxA)
                  val (waB, wbB, wcB) = Vector.sub (wraps, idxB)
                  val sx = safeShift (pa, sx', waA, waB)
                  val sy = safeShift (pb, sy', wbA, wbB)
                  val sz = safeShift (pc, sz', wcA, wcB)
                in
                  if idxA < idxB orelse (idxA = idxB andalso lexPos (sx, sy, sz)) then
                    let
                      val shiftVec =
                        Geom3d.addVec3 (
                          Geom3d.scale3 (Real.fromInt sx, a),
                          Geom3d.addVec3 (
                            Geom3d.scale3 (Real.fromInt sy, b),
                            Geom3d.scale3 (Real.fromInt sz, c)))
                      val shiftedB = Geom3d.add3 (Vector.sub (origPts, idxB), shiftVec)
                      val d = Geom3d.dist3 (shiftedB, Vector.sub (origPts, idxA))
                    in
                      if d <= cutoff then
                        out := {
                          i = Vector.sub (origIds, idxA),
                          j = Vector.sub (origIds, idxB),
                          shift = (sx, sy, sz),
                          dist = d
                        } :: !out
                      else ()
                    end
                  else ()
                end

            fun processShift (sx', sy', sz') =
              let
                val shiftVec' =
                  Geom3d.addVec3 (
                    Geom3d.scale3 (Real.fromInt sx', a),
                    Geom3d.addVec3 (
                      Geom3d.scale3 (Real.fromInt sy', b),
                      Geom3d.scale3 (Real.fromInt sz', c)))
              in
                if boxToBoxDist3 (aabb, shiftBox3 (aabb, shiftVec')) > cutoffPad then ()
                else
                  let
                    fun loopA idxA =
                      if idxA >= n then ()
                      else
                        let
                          val pa' = Vector.sub (wrappedPts, idxA)
                          val q = Geom3d.sub3 (pa', shiftVec')
                        in
                          if pointToBoxDist3 (q, aabb) > cutoffPad then
                            loopA (idxA + 1)
                          else if useLinearScan then
                            let
                              fun loopB idxB =
                                if idxB >= n then ()
                                else (
                                  if Geom3d.dist3 (q, Vector.sub (wrappedPts, idxB)) <= cutoffPad then
                                    checkAndEmit (idxA, idxB, sx', sy', sz')
                                  else ();
                                  loopB (idxB + 1)
                                )
                            in
                              loopB idxA;
                              loopA (idxA + 1)
                            end
                          else
                            let
                              val cands = queryRadiusIndices (hashGrid, q, cutoffPad)
                            in
                              List.app (fn (idxB, _) =>
                                checkAndEmit (idxA, idxB, sx', sy', sz')) cands;
                              loopA (idxA + 1)
                            end
                        end
                  in
                    loopA 0
                  end
              end

            fun loopSx sx' =
              if sx' > ma then ()
              else
                let
                  fun loopSy sy' =
                    if sy' > mb then ()
                    else
                      let
                        fun loopSz sz' =
                          if sz' > mc then ()
                          else (processShift (sx', sy', sz'); loopSz (sz' + 1))
                      in
                        loopSz (~mc);
                        loopSy (sy' + 1)
                      end
                in
                  loopSy (~mb);
                  loopSx (sx' + 1)
                end
            val () = loopSx (~ma)
          in
            mergeSort (fn (p1, p2) =>
              case Int.compare (#i p1, #i p2) of
                EQUAL =>
                  (case Int.compare (#j p1, #j p2) of
                     EQUAL =>
                       let
                         val (x1, y1, z1) = #shift p1
                         val (x2, y2, z2) = #shift p2
                       in
                         case Int.compare (x1, x2) of
                           EQUAL =>
                             (case Int.compare (y1, y2) of
                                EQUAL =>
                                  (case Int.compare (z1, z2) of
                                     EQUAL => Real.compare (#dist p1, #dist p2)
                                   | o3 => o3)
                              | o2 => o2)
                         | o1 => o1
                       end
                   | oj => oj)
              | oi => oi) (!out)
          end
end
