(* 3D uniform spatial hash grid, 3D KD-tree k-NN, and periodic triclinic neighbor indexing. *)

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

  fun isFinitePt3 ({x, y, z} : Geom3d.point3) : bool =
    Real.isFinite x andalso Real.isFinite y andalso Real.isFinite z

  fun isFiniteVec3 ({dx, dy, dz} : Geom3d.vec3) : bool =
    Real.isFinite dx andalso Real.isFinite dy andalso Real.isFinite dz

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

  (* ---- 3D KD-tree and min-heap for exact nearestK ---- *)

  datatype kd_node =
      KdLeaf of Geom3d.box3 * int list
    | KdSplit of Geom3d.box3 * kd_node * kd_node

  fun kdNodeBox (KdLeaf (b, _)) = b
    | kdNodeBox (KdSplit (b, _, _)) = b

  fun coordAxis (p : Geom3d.point3, axis : int) : real =
    case axis of
      0 => #x p
    | 1 => #y p
    | _ => #z p

  fun computeIndicesBox (pts : Geom3d.point3 vector, idxs : int list) : Geom3d.box3 =
    case idxs of
      [] => {minX = 0.0, minY = 0.0, minZ = 0.0, maxX = 0.0, maxY = 0.0, maxZ = 0.0}
    | i0 :: rest =>
        let
          val p0 = Vector.sub (pts, i0)
          fun go ([], minX, minY, minZ, maxX, maxY, maxZ) =
                {minX = minX, minY = minY, minZ = minZ, maxX = maxX, maxY = maxY, maxZ = maxZ}
            | go (i :: is, minX, minY, minZ, maxX, maxY, maxZ) =
                let val p = Vector.sub (pts, i)
                in
                  go (is,
                    Real.min (minX, #x p), Real.min (minY, #y p), Real.min (minZ, #z p),
                    Real.max (maxX, #x p), Real.max (maxY, #y p), Real.max (maxZ, #z p))
                end
        in
          go (rest, #x p0, #y p0, #z p0, #x p0, #y p0, #z p0)
        end

  val kdLeafCap = 16

  fun buildKdTree (pts : Geom3d.point3 vector) : kd_node option =
    let
      val n = Vector.length pts
      fun splitHalf xs =
        let
          val len = List.length xs
          val half = len div 2
          fun takeDrop (0, ys, acc) = (List.rev acc, ys)
            | takeDrop (_, [], acc) = (List.rev acc, [])
            | takeDrop (k, y :: ys, acc) = takeDrop (k - 1, ys, y :: acc)
        in
          takeDrop (half, xs, [])
        end
      fun build (idxs : int list, cnt : int) : kd_node =
        let
          val box = computeIndicesBox (pts, idxs)
        in
          if cnt <= kdLeafCap then KdLeaf (box, idxs)
          else
            let
              val dx = #maxX box - #minX box
              val dy = #maxY box - #minY box
              val dz = #maxZ box - #minZ box
              val maxSpan = Real.max (dx, Real.max (dy, dz))
            in
              if maxSpan <= 0.0 then KdLeaf (box, idxs)
              else
                let
                  val axis =
                    if dx >= dy andalso dx >= dz then 0
                    else if dy >= dz then 1
                    else 2
                  val mid =
                    case axis of
                      0 => 0.5 * (#minX box + #maxX box)
                    | 1 => 0.5 * (#minY box + #maxY box)
                    | _ => 0.5 * (#minZ box + #maxZ box)
                  fun part ([], ls, rs, lc, rc) = (ls, rs, lc, rc)
                    | part (i :: is, ls, rs, lc, rc) =
                        if coordAxis (Vector.sub (pts, i), axis) <= mid then
                          part (is, i :: ls, rs, lc + 1, rc)
                        else
                          part (is, ls, i :: rs, lc, rc + 1)
                  val (ls, rs, lc, rc) = part (idxs, [], [], 0, 0)
                  val (lList, rList, lCnt, rCnt) =
                    if lc > 0 andalso rc > 0 then (ls, rs, lc, rc)
                    else
                      let
                        val sorted =
                          mergeSort (fn (a, b) =>
                            Real.compare (coordAxis (Vector.sub (pts, a), axis),
                                          coordAxis (Vector.sub (pts, b), axis))) idxs
                        val (l2, r2) = splitHalf sorted
                        val lc2 = List.length l2
                      in
                        (l2, r2, lc2, cnt - lc2)
                      end
                in
                  KdSplit (box, build (lList, lCnt), build (rList, rCnt))
                end
            end
        end
    in
      if n = 0 then NONE
      else SOME (build (List.tabulate (n, fn i => i), n))
    end

  datatype kd_item =
      KdItemNode of kd_node
    | KdItemPt of int * int (* internal index, caller id *)

  fun cmpKdHeap ((k1 : real, it1 : kd_item), (k2 : real, it2 : kd_item)) : order =
    if k1 < k2 then LESS
    else if k1 > k2 then GREATER
    else
      case (it1, it2) of
        (KdItemNode _, KdItemPt _) => LESS
      | (KdItemPt _, KdItemNode _) => GREATER
      | (KdItemPt (_, id1), KdItemPt (_, id2)) => Int.compare (id1, id2)
      | (KdItemNode _, KdItemNode _) => EQUAL

  type kd_heap = {
    keys : real array ref,
    vals : kd_item array ref,
    len : int ref
  }

  fun newKdHeap () : kd_heap = {
    keys = ref (Array.array (16, 0.0)),
    vals = ref (Array.array (16, KdItemPt (0, 0))),
    len = ref 0
  }

  fun kdHeapPush (h : kd_heap, k : real, v : kd_item) : unit =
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
              else (
                Array.update (nka, i, Array.sub (ka, i));
                Array.update (nva, i, Array.sub (va, i));
                copy (i + 1)
              )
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
            val pv = Array.sub (va', p)
          in
            case cmpKdHeap ((k, v), (pk, pv)) of
              LESS =>
                (Array.update (ka', i, pk);
                 Array.update (va', i, pv);
                 siftUp p)
            | _ =>
                (Array.update (ka', i, k);
                 Array.update (va', i, v))
          end
    in
      Array.update (ka', n, k);
      Array.update (va', n, v);
      #len h := n + 1;
      siftUp n
    end

  fun kdHeapPop (h : kd_heap) : (real * kd_item) option =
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
                      val lVal = Array.sub (va, l)
                      val (bestIdx, bestKey, bestVal) =
                        if r < last then
                          let
                            val rKey = Array.sub (ka, r)
                            val rVal = Array.sub (va, r)
                          in
                            case cmpKdHeap ((rKey, rVal), (lKey, lVal)) of
                              LESS => (r, rKey, rVal)
                            | _ => (l, lKey, lVal)
                          end
                        else (l, lKey, lVal)
                    in
                      case cmpKdHeap ((bestKey, bestVal), (lk, lv)) of
                        LESS =>
                          (Array.update (ka, i, bestKey);
                           Array.update (va, i, bestVal);
                           siftDown bestIdx)
                      | _ =>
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
    kdRoot : kd_node option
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
          kdRoot = buildKdTree pts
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

  fun nearestK (CGrid {ids, pts, kdRoot, ...}, center : Geom3d.point3, k : int) : (int * real) list =
    if k < 0 orelse not (isFinitePt3 center) then raise Domain
    else if k = 0 then []
    else
      case kdRoot of
        NONE => []
      | SOME root =>
          let
            val heap = newKdHeap ()
            val () = kdHeapPush (heap, pointToBoxDist3 (center, kdNodeBox root), KdItemNode root)
            fun loop (acc, count) =
              if count >= k then List.rev acc
              else
                case kdHeapPop heap of
                  NONE => List.rev acc
                | SOME (d, KdItemPt (_, id)) =>
                    loop ((id, d) :: acc, count + 1)
                | SOME (_, KdItemNode (KdLeaf (_, idxs))) =>
                    (List.app (fn idx =>
                       let
                         val d = Geom3d.dist3 (center, Vector.sub (pts, idx))
                         val id = Vector.sub (ids, idx)
                       in
                         kdHeapPush (heap, d, KdItemPt (idx, id))
                       end) idxs;
                     loop (acc, count))
                | SOME (_, KdItemNode (KdSplit (_, left, right))) =>
                    (kdHeapPush (heap, pointToBoxDist3 (center, kdNodeBox left), KdItemNode left);
                     kdHeapPush (heap, pointToBoxDist3 (center, kdNodeBox right), KdItemNode right);
                     loop (acc, count))
          in
            loop ([], 0)
          end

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
                  coordScale = coordScale,
                  hashGrid = hashGrid
                }
              end
          end
      end

  fun lexPos (sx : int, sy : int, sz : int) : bool =
    sx > 0 orelse (sx = 0 andalso (sy > 0 orelse (sy = 0 andalso sz > 0)))

  fun queryPeriodicPairs (PGrid {box, ra, rb, rc, origIds, origPts, wrappedPts, wraps, wrappedAABB, coordScale, hashGrid},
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
            fun axisShiftBound (isPer, rk) =
              if not isPer then 0
              else
                let val bound = Geom3d.norm3 rk * cutoff * (1.0 + 1.0e~12) + 1.0e~12
                in
                  if not (Real.isFinite bound) orelse bound > 1.0e8 then raise Domain
                  else Real.floor bound + 2
                end
            val ma = axisShiftBound (pa, ra)
            val mb = axisShiftBound (pb, rb)
            val mc = axisShiftBound (pc, rc)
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

            fun checkAndEmit (idxA, idxB, sx', sy', sz') =
              if idxB < idxA then ()
              else
                let
                  val (waA, wbA, wcA) = Vector.sub (wraps, idxA)
                  val (waB, wbB, wcB) = Vector.sub (wraps, idxB)
                  val sx = if pa then sx' + Real.round (waA - waB) else 0
                  val sy = if pb then sy' + Real.round (wbA - wbB) else 0
                  val sz = if pc then sz' + Real.round (wcA - wcB) else 0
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
