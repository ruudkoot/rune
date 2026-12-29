(* 2D spatial indexing: Barnes-Hut quadtree, STR/dynamic 2D R-tree,
   and 31-bit-safe uniform spatial hash grid. *)

(* Implements: GEOM2D_SPATIAL *)
structure Geom2dSpatial :> GEOM2D_SPATIAL =
struct
  type body = {id : int, pos : Geom2d.point, mass : real}
  type quad_moment = {qxx : real, qxy : real, qyy : real}
  type force_node = {
    pos : Geom2d.point,
    mass : real,
    distSq : real,
    quadrupole : quad_moment option
  }

  (* ---- Internal helpers ---- *)

  fun isFiniteBox ({minX, minY, maxX, maxY} : Geom2d.box) : bool =
    Real.isFinite minX andalso Real.isFinite minY
    andalso Real.isFinite maxX andalso Real.isFinite maxY

  fun normBox ({minX, minY, maxX, maxY} : Geom2d.box) : Geom2d.box =
    {minX = Real.min (minX, maxX), minY = Real.min (minY, maxY),
     maxX = Real.max (minX, maxX), maxY = Real.max (minY, maxY)}

  fun boxesOverlap (a : Geom2d.box, b : Geom2d.box) : bool =
    #maxX a >= #minX b andalso #minX a <= #maxX b
    andalso #maxY a >= #minY b andalso #minY a <= #maxY b

  fun boxArea (b : Geom2d.box) : real =
    Real.max (0.0, #maxX b - #minX b) * Real.max (0.0, #maxY b - #minY b)

  fun boxDist ({x, y} : Geom2d.point, {minX, minY, maxX, maxY} : Geom2d.box) : real =
    let
      val dx = if x < minX then minX - x else if x > maxX then x - maxX else 0.0
      val dy = if y < minY then minY - y else if y > maxY then y - maxY else 0.0
    in
      if Real.== (dx, 0.0) then dy
      else if Real.== (dy, 0.0) then dx
      else Geom2d.norm (Geom2d.vec (dx, dy))
    end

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

  (* Dynamic min-heap ordered by a real key. *)
  type 'a min_heap = {
    keys : real array ref,
    vals : 'a array ref,
    len : int ref
  }

  fun newHeap (dummy : 'a) : 'a min_heap =
    {keys = ref (Array.array (16, 0.0)),
     vals = ref (Array.array (16, dummy)),
     len = ref 0}

  fun heapIsEmpty (h : 'a min_heap) : bool = !(#len h) = 0

  fun heapPush (h : 'a min_heap, k : real, v : 'a) : unit =
    let
      val n = !(#len h)
      val ka = !(#keys h)
      val va = !(#vals h)
      val cap = Array.length ka
      val (ka', va') =
        if n < cap then (ka, va)
        else
          let
            val newCap = cap * 2
            val nka = Array.array (newCap, 0.0)
            val nva = Array.array (newCap, v)
            fun copy i =
              if i >= n then ()
              else (Array.update (nka, i, Array.sub (ka, i));
                    Array.update (nva, i, Array.sub (va, i));
                    copy (i + 1))
          in
            copy 0;
            #keys h := nka;
            #vals h := nva;
            (nka, nva)
          end
      fun siftUp i =
        if i <= 0 then
          (Array.update (ka', 0, k); Array.update (va', 0, v))
        else
          let
            val p = (i - 1) div 2
            val pk = Array.sub (ka', p)
          in
            if k < pk then
              (Array.update (ka', i, pk);
               Array.update (va', i, Array.sub (va', p));
               siftUp p)
            else
              (Array.update (ka', i, k);
               Array.update (va', i, v))
          end
    in
      Array.update (ka', n, k);
      Array.update (va', n, v);
      #len h := n + 1;
      siftUp n
    end

  fun heapPop (h : 'a min_heap) : (real * 'a) option =
    let val n = !(#len h)
    in
      if n = 0 then NONE
      else
        let
          val ka = !(#keys h)
          val va = !(#vals h)
          val topK = Array.sub (ka, 0)
          val topV = Array.sub (va, 0)
          val last = n - 1
          val () = #len h := last
        in
          if last > 0 then
            let
              val lk = Array.sub (ka, last)
              val lv = Array.sub (va, last)
              fun siftDown i =
                let
                  val l = 2 * i + 1
                  val r = l + 1
                in
                  if l >= last then
                    (Array.update (ka, i, lk); Array.update (va, i, lv))
                  else
                    let
                      val lKey = Array.sub (ka, l)
                      val (bestIdx, bestKey) =
                        if r < last then
                          let val rKey = Array.sub (ka, r)
                          in if rKey < lKey then (r, rKey) else (l, lKey) end
                        else (l, lKey)
                    in
                      if bestKey < lk then
                        (Array.update (ka, i, bestKey);
                         Array.update (va, i, Array.sub (va, bestIdx));
                         siftDown bestIdx)
                      else
                        (Array.update (ka, i, lk); Array.update (va, i, lv))
                    end
                end
            in
              siftDown 0
            end
          else ();
          SOME (topK, topV)
        end
    end

  (* ---- Barnes-Hut 2D Quadtree ---- *)

  val maxQuadDepth = 32

  datatype qnode =
      QLeaf of {
        cell : Geom2d.box,
        bodies : body list,
        com : Geom2d.point,
        mass : real,
        quad : quad_moment option
      }
    | QInternal of {
        cell : Geom2d.box,
        size : real,
        com : Geom2d.point,
        mass : real,
        quad : quad_moment option,
        sw : qnode option,
        se : qnode option,
        nw : qnode option,
        ne : qnode option
      }

  datatype quadtree = QTree of {
    root : qnode option,
    bounds : Geom2d.bbox,
    count : int
  }

  fun isFiniteBody ({pos, mass, ...} : body) : bool =
    Geom2d.isFinitePoint pos andalso Real.isFinite mass

  fun computeMoments (quadFlag : bool, bs : body list) : Geom2d.point * real * quad_moment option =
    let
      fun sumPass ([], tm, wx, wy, cx, cy, n) = (tm, wx, wy, cx, cy, n)
        | sumPass ((b : body) :: rest, tm, wx, wy, cx, cy, n) =
            let
              val m = #mass b
              val px = #x (#pos b)
              val py = #y (#pos b)
            in
              sumPass (rest, tm + m, wx + m * px, wy + m * py, cx + px, cy + py, n + 1)
            end
      val (totalMass, wx, wy, sx, sy, n) = sumPass (bs, 0.0, 0.0, 0.0, 0.0, 0.0, 0)
      val com =
        if Real.abs totalMass > 1.0e~30 then
          Geom2d.pt (wx / totalMass, wy / totalMass)
        else
          let val fn_ = Real.fromInt (Int.max (1, n))
          in Geom2d.pt (sx / fn_, sy / fn_) end
      val quadOpt =
        if not quadFlag then NONE
        else
          let
            val cx = #x com
            val cy = #y com
            fun accQ ([], qxx, qxy, qyy) = {qxx = qxx, qxy = qxy, qyy = qyy}
              | accQ ((b : body) :: rest, qxx, qxy, qyy) =
                  let
                    val dx = #x (#pos b) - cx
                    val dy = #y (#pos b) - cy
                    val m = #mass b
                  in
                    accQ (rest, qxx + m * dx * dx, qxy + m * dx * dy, qyy + m * dy * dy)
                  end
          in
            SOME (accQ (bs, 0.0, 0.0, 0.0))
          end
    in
      (com, totalMass, quadOpt)
    end

  fun nodeSummary (QLeaf {com, mass, quad, ...}) = (com, mass, quad)
    | nodeSummary (QInternal {com, mass, quad, ...}) = (com, mass, quad)

  fun combineChildMoments (quadFlag : bool, children : qnode option list)
      : (Geom2d.point * real * quad_moment option) option =
    let
      fun gather ([], acc) = acc
        | gather (NONE :: rest, acc) = gather (rest, acc)
        | gather (SOME n :: rest, acc) = gather (rest, nodeSummary n :: acc)
      val summaries = gather (children, [])
      val allSubstantial =
        List.all (fn (_, m, _) => Real.abs m > 1.0e~30) summaries
    in
      if not allSubstantial then NONE
      else
        let
          val (tm, wx, wy) =
            List.foldl (fn ((p, m, _), (sm, sx, sy)) =>
              (sm + m, sx + m * #x p, sy + m * #y p)) (0.0, 0.0, 0.0) summaries
        in
          if not (Real.isFinite tm andalso Real.isFinite wx andalso Real.isFinite wy)
             orelse Real.abs tm <= 1.0e~30 then
            NONE
          else
            let
              val cx = wx / tm
              val cy = wy / tm
              val com = Geom2d.pt (cx, cy)
            in
              if not quadFlag then SOME (com, tm, NONE)
              else
                let
                  val (qxx, qxy, qyy) =
                    List.foldl (fn ((p, m, qOpt), (ax, axy, ay)) =>
                      let
                        val dx = #x p - cx
                        val dy = #y p - cy
                        val (cqx, cqxy, cqy) =
                          case qOpt of
                            SOME {qxx = a, qxy = b, qyy = c} => (a, b, c)
                          | NONE => (0.0, 0.0, 0.0)
                      in
                        (ax + cqx + m * dx * dx,
                         axy + cqxy + m * dx * dy,
                         ay + cqy + m * dy * dy)
                      end) (0.0, 0.0, 0.0) summaries
                in
                  if Real.isFinite qxx andalso Real.isFinite qxy andalso Real.isFinite qyy then
                    SOME (com, tm, SOME {qxx = qxx, qxy = qxy, qyy = qyy})
                  else NONE
                end
            end
        end
    end

  fun buildQNode (quadFlag : bool, cell : Geom2d.box, bs : body list, depth : int) : qnode option =
    case bs of
      [] => NONE
    | [b] =>
        let
          val qOpt = if quadFlag then SOME {qxx = 0.0, qxy = 0.0, qyy = 0.0} else NONE
        in
          SOME (QLeaf {cell = cell, bodies = [b], com = #pos b, mass = #mass b, quad = qOpt})
        end
    | _ =>
        if depth >= maxQuadDepth then
          let val (com, mass, qOpt) = computeMoments (quadFlag, bs)
          in SOME (QLeaf {cell = cell, bodies = bs, com = com, mass = mass, quad = qOpt}) end
        else
          let
            val midX = 0.5 * #minX cell + 0.5 * #maxX cell
            val midY = 0.5 * #minY cell + 0.5 * #maxY cell
            val swBox = {minX = #minX cell, minY = #minY cell, maxX = midX, maxY = midY}
            val seBox = {minX = midX, minY = #minY cell, maxX = #maxX cell, maxY = midY}
            val nwBox = {minX = #minX cell, minY = midY, maxX = midX, maxY = #maxY cell}
            val neBox = {minX = midX, minY = midY, maxX = #maxX cell, maxY = #maxY cell}
            fun part ([], sw, se, nw, ne) = (sw, se, nw, ne)
              | part ((b : body) :: rest, sw, se, nw, ne) =
                  let
                    val px = #x (#pos b)
                    val py = #y (#pos b)
                  in
                    if px <= midX then
                      if py <= midY then part (rest, b :: sw, se, nw, ne)
                      else part (rest, sw, se, b :: nw, ne)
                    else
                      if py <= midY then part (rest, sw, b :: se, nw, ne)
                      else part (rest, sw, se, nw, b :: ne)
                  end
            val (swBs, seBs, nwBs, neBs) = part (bs, [], [], [], [])
            val swN = buildQNode (quadFlag, swBox, swBs, depth + 1)
            val seN = buildQNode (quadFlag, seBox, seBs, depth + 1)
            val nwN = buildQNode (quadFlag, nwBox, nwBs, depth + 1)
            val neN = buildQNode (quadFlag, neBox, neBs, depth + 1)
            val (com, mass, qOpt) =
              case combineChildMoments (quadFlag, [swN, seN, nwN, neN]) of
                SOME res => res
              | NONE => computeMoments (quadFlag, bs)
            val size = Real.max (#maxX cell - #minX cell, #maxY cell - #minY cell)
          in
            SOME (QInternal {
              cell = cell,
              size = size,
              com = com,
              mass = mass,
              quad = qOpt,
              sw = swN,
              se = seN,
              nw = nwN,
              ne = neN
            })
          end

  fun buildQuadtree {quadrupole} (bodies : body vector) : quadtree =
    let
      val n = Vector.length bodies
      fun collect (i, acc, bb) =
        if i >= n then (acc, bb)
        else
          let val b = Vector.sub (bodies, i)
          in
            if isFiniteBody b then collect (i + 1, b :: acc, Geom2d.expandBBox (bb, #pos b))
            else collect (i + 1, acc, bb)
          end
      val (bs, bb) = collect (0, [], Geom2d.EmptyBox)
    in
      case bb of
        Geom2d.EmptyBox => QTree {root = NONE, bounds = Geom2d.EmptyBox, count = 0}
      | Geom2d.Box b =>
          let
            val halfX = 0.5 * #maxX b - 0.5 * #minX b
            val halfY = 0.5 * #maxY b - 0.5 * #minY b
            val half0 = Real.max (halfX, halfY)
            val half =
              if half0 <= 0.0 then 0.5
              else
                let val h = half0 * (1.0 + 1.0e~9)
                in if Real.isFinite h then h else half0 end
            val cx = 0.5 * #minX b + 0.5 * #maxX b
            val cy = 0.5 * #minY b + 0.5 * #maxY b
            fun clampFinite x =
              if Real.isFinite x then x
              else if x > 0.0 then Real.maxFinite
              else ~Real.maxFinite
            val rootCell = {
              minX = clampFinite (cx - half),
              minY = clampFinite (cy - half),
              maxX = clampFinite (cx + half),
              maxY = clampFinite (cy + half)
            }
            val root = buildQNode (quadrupole, rootCell, bs, 0)
          in
            QTree {root = root, bounds = bb, count = List.length bs}
          end
    end

  fun foldForces {theta, softening} (QTree {root, ...}) target f init =
    if not (Geom2d.isFinitePoint target) then init
    else
      let
        val theta' = if Real.isFinite theta then Real.max (0.0, theta) else 0.0
        val thetaSq = theta' * theta'
        val soft' = if Real.isFinite softening then Real.max (0.0, softening) else 0.0
        val softSq = soft' * soft'
        val tx = #x target
        val ty = #y target

        fun visitOpt (NONE, acc) = acc
          | visitOpt (SOME node, acc) = visit (node, acc)

        and visit (QLeaf {bodies, ...}, acc) =
              let
                fun step (b : body, a) =
                  let
                    val dx = tx - #x (#pos b)
                    val dy = ty - #y (#pos b)
                    val d2 = dx * dx + dy * dy + softSq
                  in
                    f ({pos = #pos b, mass = #mass b, distSq = d2, quadrupole = NONE}, a)
                  end
              in
                List.foldl step acc bodies
              end
          | visit (QInternal {size, com, mass, quad, sw, se, nw, ne, ...}, acc) =
              let
                val dx = tx - #x com
                val dy = ty - #y com
                val d2 = dx * dx + dy * dy
                val accept =
                  if theta' <= 0.0 then false
                  else if Real.isFinite d2 andalso d2 > 0.0 andalso Real.isFinite (size * size) then
                    size * size < thetaSq * d2
                  else
                    let val d = Geom2d.dist (target, com)
                    in d > 0.0 andalso Real.isFinite size andalso size < theta' * d end
              in
                if accept then
                  f ({pos = com, mass = mass, distSq = d2 + softSq, quadrupole = quad}, acc)
                else
                  let
                    val a1 = visitOpt (sw, acc)
                    val a2 = visitOpt (se, a1)
                    val a3 = visitOpt (nw, a2)
                  in
                    visitOpt (ne, a3)
                  end
              end
      in
        visitOpt (root, init)
      end

  fun queryQuadBox (QTree {root, ...}, rawBox) =
    if not (isFiniteBox rawBox) then []
    else
      let
        val qbox = normBox rawBox
        fun visitOpt (NONE, acc) = acc
          | visitOpt (SOME (QLeaf {cell, bodies, ...}), acc) =
              if not (boxesOverlap (cell, qbox)) then acc
              else
                List.foldl (fn (b : body, a) =>
                  if Geom2d.containsPoint (qbox, #pos b) then b :: a else a) acc bodies
          | visitOpt (SOME (QInternal {cell, sw, se, nw, ne, ...}), acc) =
              if not (boxesOverlap (cell, qbox)) then acc
              else
                visitOpt (ne, visitOpt (nw, visitOpt (se, visitOpt (sw, acc))))
      in
        List.rev (visitOpt (root, []))
      end

  datatype quad_item = QItemNode of qnode | QItemBody of body

  fun nearestKQuad (QTree {root, ...}, p, k) =
    if k <= 0 orelse not (Geom2d.isFinitePoint p) then []
    else
      case root of
        NONE => []
      | SOME r =>
          let
            val dummyBody : body = {id = 0, pos = Geom2d.origin, mass = 0.0}
            val heap : quad_item min_heap = newHeap (QItemBody dummyBody)
            fun qcellDist (QLeaf {cell, ...}) = boxDist (p, cell)
              | qcellDist (QInternal {cell, ...}) = boxDist (p, cell)
            val () = heapPush (heap, qcellDist r, QItemNode r)

            fun pushOpt NONE = ()
              | pushOpt (SOME n) = heapPush (heap, qcellDist n, QItemNode n)

            fun loop (acc, count) =
              if count >= k then List.rev acc
              else
                case heapPop heap of
                  NONE => List.rev acc
                | SOME (d, QItemBody b) =>
                    loop ((b, d) :: acc, count + 1)
                | SOME (_, QItemNode (QLeaf {bodies, ...})) =>
                    (List.app (fn (b : body) =>
                       heapPush (heap, Geom2d.dist (p, #pos b), QItemBody b)) bodies;
                     loop (acc, count))
                | SOME (_, QItemNode (QInternal {sw, se, nw, ne, ...})) =>
                    (pushOpt sw; pushOpt se; pushOpt nw; pushOpt ne;
                     loop (acc, count))
          in
            loop ([], 0)
          end

  fun quadBounds (QTree {bounds, ...}) = bounds
  fun quadSize (QTree {count, ...}) = count

  (* ---- 2D R-tree (STR bulk-load + dynamic insert/delete) ---- *)

  val rtreeMaxCap = 12
  val rtreeMinCap = 4

  datatype rnode =
      RLeaf of Geom2d.box * (int * Geom2d.box) list
    | RBranch of Geom2d.box * rnode list

  datatype rtree = RTree of {
    root : rnode option,
    count : int
  }

  val emptyRtree = RTree {root = NONE, count = 0}

  fun rnodeBox (RLeaf (b, _)) = b
    | rnodeBox (RBranch (b, _)) = b

  fun unionBoxes ([]) : Geom2d.box = {minX = 0.0, minY = 0.0, maxX = 0.0, maxY = 0.0}
    | unionBoxes (b :: rest) = List.foldl Geom2d.unionBox b rest

  fun rnodeBoundsList nodes = unionBoxes (List.map rnodeBox nodes)
  fun entryBoundsList entries = unionBoxes (List.map #2 entries)

  fun chunksOf (n : int, xs : 'a list) : 'a list list =
    let
      fun go ([], cur, k, acc) =
            (case cur of [] => List.rev acc | _ => List.rev (List.rev cur :: acc))
        | go (y :: ys, cur, k, acc) =
            if k >= n then go (ys, [y], 1, List.rev cur :: acc)
            else go (ys, y :: cur, k + 1, acc)
    in
      go (xs, [], 0, [])
    end

  fun strPack (getBox : 'a -> Geom2d.box, mkNode : Geom2d.box * 'a list -> rnode, items : 'a list) : rnode list =
    let
      val n = List.length items
      val leafCount = (n + rtreeMaxCap - 1) div rtreeMaxCap
      val slices = Int.max (1, Real.ceil (Math.sqrt (Real.fromInt leafCount)))
      val sliceCap = slices * rtreeMaxCap
      fun cmpX (a, b) =
        let
          val ba = getBox a
          val bb = getBox b
        in
          Real.compare (0.5 * #minX ba + 0.5 * #maxX ba, 0.5 * #minX bb + 0.5 * #maxX bb)
        end
      fun cmpY (a, b) =
        let
          val ba = getBox a
          val bb = getBox b
        in
          Real.compare (0.5 * #minY ba + 0.5 * #maxY ba, 0.5 * #minY bb + 0.5 * #maxY bb)
        end
      val sortedX = mergeSort cmpX items
      val vSlices = chunksOf (sliceCap, sortedX)
      val packedGroups =
        List.concat (List.map (fn s => chunksOf (rtreeMaxCap, mergeSort cmpY s)) vSlices)
    in
      List.map (fn grp => mkNode (unionBoxes (List.map getBox grp), grp)) packedGroups
    end

  fun bulkLoadRtree (entries : (int * Geom2d.box) vector) : rtree =
    let
      val n = Vector.length entries
      fun collect (i, acc, cnt) =
        if i >= n then (acc, cnt)
        else
          let val (id, b) = Vector.sub (entries, i)
          in
            if isFiniteBox b then collect (i + 1, (id, normBox b) :: acc, cnt + 1)
            else collect (i + 1, acc, cnt)
          end
      val (valid, count) = collect (0, [], 0)
    in
      case valid of
        [] => emptyRtree
      | _ =>
          let
            val leaves = strPack (#2, RLeaf, List.rev valid)
            fun buildLevels [single] = single
              | buildLevels nodes =
                  let val parents = strPack (rnodeBox, RBranch, nodes)
                  in buildLevels parents end
          in
            RTree {root = SOME (buildLevels leaves), count = count}
          end
    end

  (* Quadratic split for R-tree nodes with > rtreeMaxCap items. *)
  fun splitGroup (getBox : 'a -> Geom2d.box, items : 'a list) : 'a list * 'a list =
    let
      val arr = Vector.fromList items
      val n = Vector.length arr
      fun findSeeds (i, bestW, bi, bj) =
        if i >= n then (bi, bj)
        else
          let
            val biBox = getBox (Vector.sub (arr, i))
            val biArea = boxArea biBox
            fun inner (j, bw, wi, wj) =
              if j >= n then findSeeds (i + 1, bw, wi, wj)
              else
                let
                  val bjBox = getBox (Vector.sub (arr, j))
                  val d = boxArea (Geom2d.unionBox (biBox, bjBox)) - biArea - boxArea bjBox
                in
                  if not (Real.isNan d) andalso d > bw then inner (j + 1, d, i, j)
                  else inner (j + 1, bw, wi, wj)
                end
          in
            inner (i + 1, bestW, bi, bj)
          end
      val (s1, s2) = findSeeds (0, Real.negInf, 0, 1)
      val item1 = Vector.sub (arr, s1)
      val item2 = Vector.sub (arr, s2)
      val rest =
        let
          fun loop (i, acc) =
            if i < 0 then acc
            else if i = s1 orelse i = s2 then loop (i - 1, acc)
            else loop (i - 1, Vector.sub (arr, i) :: acc)
        in
          loop (n - 1, [])
        end

      fun assign ([], g1, _, _, g2, _, _) = (g1, g2)
        | assign (rem, g1, b1, c1, g2, b2, c2) =
            let val remCount = List.length rem
            in
              if c1 + remCount = rtreeMinCap then (rem @ g1, g2)
              else if c2 + remCount = rtreeMinCap then (g1, rem @ g2)
              else
                let
                  val a1 = boxArea b1
                  val a2 = boxArea b2
                  fun pickBest ([], _, _, bestX, bestRest) = (bestX, bestRest)
                    | pickBest (x :: xs, seen, bestD, bestX, bestRest) =
                        let
                          val bx = getBox x
                          val d1 = boxArea (Geom2d.unionBox (b1, bx)) - a1
                          val d2 = boxArea (Geom2d.unionBox (b2, bx)) - a2
                          val diff = Real.abs (d1 - d2)
                        in
                          if diff > bestD then
                            pickBest (xs, x :: seen, diff, x, List.revAppend (seen, xs))
                          else
                            pickBest (xs, x :: seen, bestD, bestX, bestRest)
                        end
                  val first = hd rem
                  val bf = getBox first
                  val d1f = boxArea (Geom2d.unionBox (b1, bf)) - a1
                  val d2f = boxArea (Geom2d.unionBox (b2, bf)) - a2
                  val (chosen, rem') = pickBest (tl rem, [first], Real.abs (d1f - d2f), first, tl rem)
                  val bc = getBox chosen
                  val e1 = boxArea (Geom2d.unionBox (b1, bc)) - a1
                  val e2 = boxArea (Geom2d.unionBox (b2, bc)) - a2
                  val goLeft =
                    if Real.< (e1, e2) then true
                    else if Real.> (e1, e2) then false
                    else if Real.< (a1, a2) then true
                    else if Real.> (a1, a2) then false
                    else c1 <= c2
                in
                  if goLeft then
                    assign (rem', chosen :: g1, Geom2d.unionBox (b1, bc), c1 + 1, g2, b2, c2)
                  else
                    assign (rem', g1, b1, c1, chosen :: g2, Geom2d.unionBox (b2, bc), c2 + 1)
                end
            end
    in
      assign (rest, [item1], getBox item1, 1, [item2], getBox item2, 1)
    end

  fun insertIntoNode (node : rnode, id : int, eb : Geom2d.box) : rnode list =
    case node of
      RLeaf (b, entries) =>
        let val entries' = (id, eb) :: entries
        in
          if List.length entries' <= rtreeMaxCap then
            [RLeaf (Geom2d.unionBox (b, eb), entries')]
          else
            let val (g1, g2) = splitGroup (#2, entries')
            in [RLeaf (entryBoundsList g1, g1), RLeaf (entryBoundsList g2, g2)] end
        end
    | RBranch (b, children) =>
        let
          fun choose ([], bestIdx, _, _, _) = bestIdx
            | choose (c :: cs, bestIdx, idx, bestEnl, bestArea) =
                let
                  val cb = rnodeBox c
                  val ca = boxArea cb
                  val enl = boxArea (Geom2d.unionBox (cb, eb)) - ca
                in
                  if enl < bestEnl orelse (Real.== (enl, bestEnl) andalso ca < bestArea) then
                    choose (cs, idx, idx + 1, enl, ca)
                  else
                    choose (cs, bestIdx, idx + 1, bestEnl, bestArea)
                end
          val firstB = rnodeBox (hd children)
          val firstA = boxArea firstB
          val firstE = boxArea (Geom2d.unionBox (firstB, eb)) - firstA
          val targetIdx = choose (tl children, 0, 1, firstE, firstA)
          fun rebuild (_, []) = []
            | rebuild (i, c :: cs) =
                if i = targetIdx then insertIntoNode (c, id, eb) @ cs
                else c :: rebuild (i + 1, cs)
          val children' = rebuild (0, children)
        in
          if List.length children' <= rtreeMaxCap then
            [RBranch (rnodeBoundsList children', children')]
          else
            let val (g1, g2) = splitGroup (rnodeBox, children')
            in [RBranch (rnodeBoundsList g1, g1), RBranch (rnodeBoundsList g2, g2)] end
        end

  fun insertRtree (RTree {root, count}, id, rawBox) =
    if not (isFiniteBox rawBox) then RTree {root = root, count = count}
    else
      let val eb = normBox rawBox
      in
        case root of
          NONE => RTree {root = SOME (RLeaf (eb, [(id, eb)])), count = 1}
        | SOME r =>
            (case insertIntoNode (r, id, eb) of
               [r'] => RTree {root = SOME r', count = count + 1}
             | nodes => RTree {root = SOME (RBranch (rnodeBoundsList nodes, nodes)), count = count + 1})
      end

  fun collectLeafEntries (RLeaf (_, es), acc) = es @ acc
    | collectLeafEntries (RBranch (_, cs), acc) = List.foldl collectLeafEntries acc cs

  fun deleteRtree (tree as RTree {root, count}, targetId, rawBox) =
    if not (isFiniteBox rawBox) then tree
    else
      case root of
        NONE => tree
      | SOME r =>
          let
            val qbox = normBox rawBox
            fun delNode (node, orphans) =
              case node of
                RLeaf (b, entries) =>
                  if not (boxesOverlap (b, qbox)) then (false, SOME node, orphans)
                  else
                    let
                      fun removeOne ([], _) = (false, [])
                        | removeOne ((e as (eid, eb)) :: es, acc) =
                            if eid = targetId andalso boxesOverlap (eb, qbox) then
                              (true, List.revAppend (acc, es))
                            else
                              removeOne (es, e :: acc)
                      val (found, entries') = removeOne (entries, [])
                    in
                      if not found then (false, SOME node, orphans)
                      else
                        case entries' of
                          [] => (true, NONE, orphans)
                        | _ =>
                            if List.length entries' < rtreeMinCap then
                              (true, NONE, entries' @ orphans)
                            else
                              (true, SOME (RLeaf (entryBoundsList entries', entries')), orphans)
                    end
              | RBranch (b, children) =>
                  if not (boxesOverlap (b, qbox)) then (false, SOME node, orphans)
                  else
                    let
                      fun step ([], done, orph) = (false, List.rev done, orph)
                        | step (c :: cs, done, orph) =
                            let val (found, cOpt, orph') = delNode (c, orph)
                            in
                              if not found then step (cs, c :: done, orph')
                              else
                                let
                                  val rest = case cOpt of NONE => cs | SOME c' => c' :: cs
                                in
                                  (true, List.revAppend (done, rest), orph')
                                end
                            end
                      val (found, children', orphans') = step (children, [], orphans)
                    in
                      if not found then (false, SOME node, orphans)
                      else
                        case children' of
                          [] => (true, NONE, orphans')
                        | _ =>
                            if List.length children' < rtreeMinCap then
                              let val allOrphans = List.foldl collectLeafEntries orphans' children'
                              in (true, NONE, allOrphans) end
                            else
                              (true, SOME (RBranch (rnodeBoundsList children', children')), orphans')
                    end
            (* Root is allowed to have fewer than rtreeMinCap entries; handle root specially. *)
            fun delRoot (RLeaf (_, entries)) =
                  let
                    fun removeOne ([], _) = (false, [])
                      | removeOne ((e as (eid, eb)) :: es, acc) =
                          if eid = targetId andalso boxesOverlap (eb, qbox) then
                            (true, List.revAppend (acc, es))
                          else
                            removeOne (es, e :: acc)
                    val (found, entries') = removeOne (entries, [])
                  in
                    if not found then (false, SOME (RLeaf (entryBoundsList entries, entries)), [])
                    else
                      case entries' of
                        [] => (true, NONE, [])
                      | _ => (true, SOME (RLeaf (entryBoundsList entries', entries')), [])
                  end
              | delRoot (RBranch (_, children)) =
                  let
                    fun step ([], done, orph) = (false, List.rev done, orph)
                      | step (c :: cs, done, orph) =
                          let val (found, cOpt, orph') = delNode (c, orph)
                          in
                            if not found then step (cs, c :: done, orph')
                            else
                              let val rest = case cOpt of NONE => cs | SOME c' => c' :: cs
                              in (true, List.revAppend (done, rest), orph') end
                          end
                    val (found, children', orphans') = step (children, [], [])
                  in
                    if not found then (false, SOME (RBranch (rnodeBoundsList children, children)), [])
                    else
                      case children' of
                        [] => (true, NONE, orphans')
                      | [only] => (true, SOME only, orphans')
                      | _ => (true, SOME (RBranch (rnodeBoundsList children', children')), orphans')
                  end
            val (found, root', orphans) = delRoot r
          in
            if not found then tree
            else
              let
                val base = RTree {root = root', count = count - 1 - List.length orphans}
              in
                List.foldl (fn ((eid, eb), acc) => insertRtree (acc, eid, eb)) base orphans
              end
          end

  fun queryRtreeBox (RTree {root, ...}, rawBox) =
    if not (isFiniteBox rawBox) then []
    else
      case root of
        NONE => []
      | SOME r =>
          let
            val qbox = normBox rawBox
            fun visit (RLeaf (b, entries), acc) =
                  if not (boxesOverlap (b, qbox)) then acc
                  else
                    List.foldl (fn ((eid, eb), a) =>
                      if boxesOverlap (eb, qbox) then eid :: a else a) acc entries
              | visit (RBranch (b, children), acc) =
                  if not (boxesOverlap (b, qbox)) then acc
                  else List.foldl visit acc children
          in
            List.rev (visit (r, []))
          end

  fun queryRtreePoint (RTree {root, ...}, p, radius) =
    if not (Geom2d.isFinitePoint p) orelse not (Real.isFinite radius) orelse radius < 0.0 then []
    else
      case root of
        NONE => []
      | SOME r =>
          let
            fun visit (RLeaf (b, entries), acc) =
                  if boxDist (p, b) > radius then acc
                  else
                    List.foldl (fn ((eid, eb), a) =>
                      if boxDist (p, eb) <= radius then eid :: a else a) acc entries
              | visit (RBranch (b, children), acc) =
                  if boxDist (p, b) > radius then acc
                  else List.foldl visit acc children
          in
            List.rev (visit (r, []))
          end

  datatype rtree_item = RItemNode of rnode | RItemEntry of int

  fun nearestKRtree (RTree {root, ...}, p, k) =
    if k <= 0 orelse not (Geom2d.isFinitePoint p) then []
    else
      case root of
        NONE => []
      | SOME r =>
          let
            val heap : rtree_item min_heap = newHeap (RItemEntry 0)
            val () = heapPush (heap, boxDist (p, rnodeBox r), RItemNode r)
            fun loop (acc, cnt) =
              if cnt >= k then List.rev acc
              else
                case heapPop heap of
                  NONE => List.rev acc
                | SOME (d, RItemEntry eid) =>
                    loop ((eid, d) :: acc, cnt + 1)
                | SOME (_, RItemNode (RLeaf (_, entries))) =>
                    (List.app (fn (eid, eb) =>
                       heapPush (heap, boxDist (p, eb), RItemEntry eid)) entries;
                     loop (acc, cnt))
                | SOME (_, RItemNode (RBranch (_, children))) =>
                    (List.app (fn c =>
                       heapPush (heap, boxDist (p, rnodeBox c), RItemNode c)) children;
                     loop (acc, cnt))
          in
            loop ([], 0)
          end

  fun rtreeSize (RTree {count, ...}) = count

  fun rtreeBounds (RTree {root = NONE, ...}) = Geom2d.EmptyBox
    | rtreeBounds (RTree {root = SOME r, ...}) = Geom2d.Box (rnodeBox r)

  (* ---- 31-bit-safe Uniform Spatial Hash ---- *)

  datatype spatial_hash = SHash of {
    cellSize : real,
    invCell : real,
    mask : Word32.word,
    buckets : (int * int * Geom2d.box) list array,
    overflow : (int * int * Geom2d.box) list,
    count : int,
    seenStamp : int array,
    epoch : int ref
  }

  val maxHashSpanCells = 1024
  val maxHashEpoch = 1073741820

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
            if c1 - c0 > maxHashSpanCells then NONE
            else SOME (c0, c1)
          end
      end

  fun hashCell (ix : int, iy : int, mask : Word32.word) : int =
    let
      val wx = Word32.fromInt ix
      val wy = Word32.fromInt iy
      val h = Word32.xorb (Word32.* (wx, 0wx9e3779b1), Word32.* (wy, 0wx85ebca77))
      val h2 = Word32.xorb (h, Word32.>> (h, 0w16))
    in
      Word32.toInt (Word32.andb (h2, mask))
    end

  fun nextPow2 (n : int, cap : int) : int =
    let
      fun go p = if p >= n orelse p >= cap then p else go (p * 2)
    in
      go 16
    end

  fun buildHash (cellSize : real) (entries : (int * Geom2d.box) vector) : spatial_hash =
    if not (Real.isFinite cellSize) orelse cellSize <= 0.0 then raise Domain
    else
      let
        val n = Vector.length entries
        val invCell = 1.0 / cellSize
        val numBuckets = nextPow2 (Int.max (16, Int.min (n, 32768) * 2), 65536)
        val mask = Word32.fromInt (numBuckets - 1)
        val buckets = Array.array (numBuckets, [] : (int * int * Geom2d.box) list)
        val overflow = ref ([] : (int * int * Geom2d.box) list)
        val count = ref 0

        fun insertIdx i =
          if i >= n then ()
          else
            let val (eid, rawBox) = Vector.sub (entries, i)
            in
              if not (isFiniteBox rawBox) then insertIdx (i + 1)
              else
                let
                  val b = normBox rawBox
                  val seq = !count
                  val entry = (seq, eid, b)
                  val () = count := seq + 1
                in
                  case (cellRange (invCell, #minX b, #maxX b),
                        cellRange (invCell, #minY b, #maxY b)) of
                    (SOME (x0, x1), SOME (y0, y1)) =>
                      if (x1 - x0 + 1) * (y1 - y0 + 1) > maxHashSpanCells then
                        overflow := entry :: !overflow
                      else
                        let
                          fun loopX ix =
                            if ix > x1 then ()
                            else
                              let
                                fun loopY iy =
                                  if iy > y1 then ()
                                  else
                                    let val idx = hashCell (ix, iy, mask)
                                    in
                                      Array.update (buckets, idx, entry :: Array.sub (buckets, idx));
                                      loopY (iy + 1)
                                    end
                              in
                                loopY y0;
                                loopX (ix + 1)
                              end
                        in
                          loopX x0
                        end
                  | _ => overflow := entry :: !overflow;
                  insertIdx (i + 1)
                end
            end
        val () = insertIdx 0
      in
        SHash {
          cellSize = cellSize,
          invCell = invCell,
          mask = mask,
          buckets = buckets,
          overflow = List.rev (!overflow),
          count = !count,
          seenStamp = Array.array (!count, 0),
          epoch = ref 0
        }
      end

  fun queryHashBox (SHash {invCell, mask, buckets, overflow, count, seenStamp, epoch, ...}, rawBox) =
    if count = 0 orelse not (isFiniteBox rawBox) then []
    else
      let
        val ep =
          if !epoch >= maxHashEpoch then
            let
              fun clear i =
                if i >= count then ()
                else (Array.update (seenStamp, i, 0); clear (i + 1))
            in
              clear 0;
              epoch := 1;
              1
            end
          else
            let val next = !epoch + 1
            in epoch := next; next end
        val qbox = normBox rawBox
        val out = ref ([] : int list)

        fun visitList [] = ()
          | visitList ((seq, eid, b) :: rest) =
              (if Array.sub (seenStamp, seq) <> ep andalso boxesOverlap (b, qbox) then
                 (Array.update (seenStamp, seq, ep);
                  out := eid :: !out)
               else ();
               visitList rest)

        val () = visitList overflow
        val () =
          case (cellRange (invCell, #minX qbox, #maxX qbox),
                cellRange (invCell, #minY qbox, #maxY qbox)) of
            (SOME (x0, x1), SOME (y0, y1)) =>
              if (x1 - x0 + 1) * (y1 - y0 + 1) > maxHashSpanCells * 4 then
                (* Large query box: scan all buckets directly once. *)
                let
                  val nb = Array.length buckets
                  fun scan b =
                    if b >= nb then ()
                    else (visitList (Array.sub (buckets, b)); scan (b + 1))
                in
                  scan 0
                end
              else
                let
                  fun loopX ix =
                    if ix > x1 then ()
                    else
                      let
                        fun loopY iy =
                          if iy > y1 then ()
                          else
                            (visitList (Array.sub (buckets, hashCell (ix, iy, mask)));
                             loopY (iy + 1))
                      in
                        loopY y0;
                        loopX (ix + 1)
                      end
                in
                  loopX x0
                end
          | _ =>
              let
                val nb = Array.length buckets
                fun scan b =
                  if b >= nb then ()
                  else (visitList (Array.sub (buckets, b)); scan (b + 1))
              in
                scan 0
              end
      in
        List.rev (!out)
      end

  fun hashSize (SHash {count, ...}) = count
end
