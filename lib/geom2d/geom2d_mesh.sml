(* 2D computational geometry meshes, adaptive-exact predicates, clipping,
   visibility graphs, funnel shortest paths, and active-set VPSC. *)

(* Implements: GEOM2D_MESH *)
structure Geom2dMesh :> GEOM2D_MESH =
struct
  (* ---- Internal helpers & exact dyadic IntInf predicates ---- *)

  fun isFiniteBox ({minX, minY, maxX, maxY} : Geom2d.box) : bool =
    Real.isFinite minX andalso Real.isFinite minY
    andalso Real.isFinite maxX andalso Real.isFinite maxY

  fun normBox ({minX, minY, maxX, maxY} : Geom2d.box) : Geom2d.box =
    {minX = Real.min (minX, maxX), minY = Real.min (minY, maxY),
     maxX = Real.max (minX, maxX), maxY = Real.max (minY, maxY)}

  fun samePt (a : Geom2d.point, b : Geom2d.point) : bool =
    Real.== (#x a, #x b) andalso Real.== (#y a, #y b)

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

  type dyadic = IntInf.int * int

  val zeroI = IntInf.fromInt 0

  fun realToDyadic (x : real) : dyadic =
    if Real.== (x, 0.0) then (zeroI, 0)
    else
      let
        val {man, exp} = Real.toManExp x
        val scaled = Real.fromManExp {man = man, exp = 53}
        val m = IntInf.fromLarge (Real.toLargeInt IEEEReal.TO_NEAREST scaled)
      in
        (m, exp - 53)
      end

  fun dAdd ((m1, e1) : dyadic, (m2, e2) : dyadic) : dyadic =
    if m1 = zeroI then (m2, e2)
    else if m2 = zeroI then (m1, e1)
    else if e1 >= e2 then (IntInf.+ (IntInf.<< (m1, Word.fromInt (e1 - e2)), m2), e2)
    else (IntInf.+ (m1, IntInf.<< (m2, Word.fromInt (e2 - e1))), e1)

  fun dSub (a : dyadic, (m2, e2) : dyadic) : dyadic =
    dAdd (a, (IntInf.~ m2, e2))

  fun dMul ((m1, e1) : dyadic, (m2, e2) : dyadic) : dyadic =
    if m1 = zeroI orelse m2 = zeroI then (zeroI, 0)
    else (IntInf.* (m1, m2), e1 + e2)

  fun dyadicToReal ((m, e) : dyadic) : real =
    if m = zeroI then 0.0
    else
      let
        val pos = m > zeroI
        val absM = IntInf.abs m
        val bits = IntInf.log2 absM + 1
        val rAbs =
          if bits <= 60 then
            Real.fromManExp {man = Real.fromLargeInt (IntInf.toLarge absM), exp = e}
          else
            let
              val shift = bits - 60
              val top = IntInf.~>> (absM, Word.fromInt shift)
            in
              Real.fromManExp {man = Real.fromLargeInt (IntInf.toLarge top), exp = e + shift}
            end
        val mag =
          if not (Real.isFinite rAbs) then Real.maxFinite
          else if Real.== (rAbs, 0.0) then Real.minPos
          else rAbs
      in
        if pos then mag else ~mag
      end

  fun orient2dExact (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : real =
    let
      val ax = realToDyadic (#x a)
      val ay = realToDyadic (#y a)
      val bx = realToDyadic (#x b)
      val by = realToDyadic (#y b)
      val cx = realToDyadic (#x c)
      val cy = realToDyadic (#y c)
      val det = dSub (dMul (dSub (ax, cx), dSub (by, cy)),
                      dMul (dSub (ay, cy), dSub (bx, cx)))
    in
      dyadicToReal det
    end

  fun orient2d (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : real =
    if not (Geom2d.isFinitePoint a andalso Geom2d.isFinitePoint b andalso Geom2d.isFinitePoint c) then
      0.0
    else
      let
        val detLeft = (#x a - #x c) * (#y b - #y c)
        val detRight = (#y a - #y c) * (#x b - #x c)
        val det = detLeft - detRight
        val detSum = Real.abs detLeft + Real.abs detRight
        val errBound = 5.0e~16 * detSum + 1.0e~300
      in
        if Real.isFinite detSum andalso Real.abs det > errBound then det
        else orient2dExact (a, b, c)
      end

  fun incircleExact (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point, d : Geom2d.point) : real =
    let
      val adx = dSub (realToDyadic (#x a), realToDyadic (#x d))
      val ady = dSub (realToDyadic (#y a), realToDyadic (#y d))
      val bdx = dSub (realToDyadic (#x b), realToDyadic (#x d))
      val bdy = dSub (realToDyadic (#y b), realToDyadic (#y d))
      val cdx = dSub (realToDyadic (#x c), realToDyadic (#x d))
      val cdy = dSub (realToDyadic (#y c), realToDyadic (#y d))
      val abdet = dSub (dMul (adx, bdy), dMul (bdx, ady))
      val bcdet = dSub (dMul (bdx, cdy), dMul (cdx, bdy))
      val cadet = dSub (dMul (cdx, ady), dMul (adx, cdy))
      val alift = dAdd (dMul (adx, adx), dMul (ady, ady))
      val blift = dAdd (dMul (bdx, bdx), dMul (bdy, bdy))
      val clift = dAdd (dMul (cdx, cdx), dMul (cdy, cdy))
      val det = dAdd (dAdd (dMul (alift, bcdet), dMul (blift, cadet)), dMul (clift, abdet))
    in
      dyadicToReal det
    end

  fun incircle (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point, d : Geom2d.point) : real =
    if not (Geom2d.isFinitePoint a andalso Geom2d.isFinitePoint b
            andalso Geom2d.isFinitePoint c andalso Geom2d.isFinitePoint d) then
      0.0
    else
      let
        val adx = #x a - #x d
        val ady = #y a - #y d
        val bdx = #x b - #x d
        val bdy = #y b - #y d
        val cdx = #x c - #x d
        val cdy = #y c - #y d
        val bdxc = bdx * cdy
        val cdxb = cdx * bdy
        val bcdet = bdxc - cdxb
        val cdxa = cdx * ady
        val adxc = adx * cdy
        val cadet = cdxa - adxc
        val adxb = adx * bdy
        val bdxa = bdx * ady
        val abdet = adxb - bdxa
        val alift = adx * adx + ady * ady
        val blift = bdx * bdx + bdy * bdy
        val clift = cdx * cdx + cdy * cdy
        val det = alift * bcdet + blift * cadet + clift * abdet
        val permanent =
          (Real.abs bdxc + Real.abs cdxb) * alift
          + (Real.abs cdxa + Real.abs adxc) * blift
          + (Real.abs adxb + Real.abs bdxa) * clift
        val errBound = 1.5e~14 * permanent + 1.0e~300
      in
        if Real.isFinite permanent andalso Real.abs det > errBound then det
        else incircleExact (a, b, c, d)
      end

  (* ---- Convex hull (Andrew monotone chain) ---- *)

  fun cmpPtLex (a : Geom2d.point, b : Geom2d.point) : order =
    case Real.compare (#x a, #x b) of
      EQUAL => Real.compare (#y a, #y b)
    | ord => ord

  fun dedupSortedPts ([] : Geom2d.point list) = []
    | dedupSortedPts [p] = [p]
    | dedupSortedPts (p :: (rest as (q :: _))) =
        if samePt (p, q) then dedupSortedPts rest
        else p :: dedupSortedPts rest

  fun convexHull (pts : Geom2d.point vector) : Geom2d.point vector =
    let
      val n = Vector.length pts
      fun collect (i, acc) =
        if i >= n then acc
        else
          let val p = Vector.sub (pts, i)
          in if Geom2d.isFinitePoint p then collect (i + 1, p :: acc) else collect (i + 1, acc) end
      val sorted = dedupSortedPts (mergeSort cmpPtLex (collect (0, [])))
    in
      case sorted of
        [] => Vector.fromList []
      | [p] => Vector.fromList [p]
      | [p, q] => Vector.fromList [p, q]
      | _ =>
          let
            fun addPoint (p, stack) =
              case stack of
                b :: (rest as (a :: _)) =>
                  if orient2d (a, b, p) <= 0.0 then addPoint (p, rest)
                  else p :: stack
              | _ => p :: stack
            val lower = List.foldl addPoint [] sorted
            val upper = List.foldl addPoint [] (List.rev sorted)
            val lowerTrim = List.rev (tl lower)
            val upperTrim = List.rev (tl upper)
          in
            Vector.fromList (lowerTrim @ upperTrim)
          end
    end

  (* ---- Bowyer-Watson Delaunay triangulation ---- *)

  fun dedupPointsKeepFirst (pts : Geom2d.point vector) : Geom2d.point vector =
    let
      val n = Vector.length pts
      fun collect (i, acc) =
        if i >= n then acc
        else
          let val p = Vector.sub (pts, i)
          in if Geom2d.isFinitePoint p then collect (i + 1, (i, p) :: acc) else collect (i + 1, acc) end
      val sorted = mergeSort (fn ((i1, p1), (i2, p2)) =>
        case cmpPtLex (p1, p2) of
          EQUAL => Int.compare (i1, i2)
        | ord => ord) (collect (0, []))
      fun dropDups ([], acc) = acc
        | dropDups ([x], acc) = x :: acc
        | dropDups ((i1, p1) :: (rest as ((_, p2) :: _)), acc) =
            if samePt (p1, p2) then dropDups (rest, acc)
            else dropDups (rest, (i1, p1) :: acc)
      val uniqueByOrig = mergeSort (fn ((i1, _), (i2, _)) => Int.compare (i1, i2)) (dropDups (sorted, []))
    in
      Vector.fromList (List.map #2 uniqueByOrig)
    end

  fun allCollinear (pts : Geom2d.point vector) : bool =
    let
      val n = Vector.length pts
    in
      if n < 3 then true
      else
        let
          val p0 = Vector.sub (pts, 0)
          val p1 = Vector.sub (pts, 1)
          fun loop i =
            if i >= n then true
            else if Real.== (orient2d (p0, p1, Vector.sub (pts, i)), 0.0) then loop (i + 1)
            else false
        in
          loop 2
        end
    end

  fun delaunay (rawPts : Geom2d.point vector) =
    let
      val pts = dedupPointsKeepFirst rawPts
      val n = Vector.length pts
    in
      if n < 2 then
        {points = pts, triangles = Vector.fromList [], edges = Vector.fromList []}
      else if allCollinear pts then
        let
          val sortedIdx = mergeSort (fn (i, j) => cmpPtLex (Vector.sub (pts, i), Vector.sub (pts, j)))
                                    (List.tabulate (n, fn i => i))
          fun mkEdges ([], acc) = List.rev acc
            | mkEdges ([_], acc) = List.rev acc
            | mkEdges (u :: (rest as (v :: _)), acc) =
                mkEdges (rest, (Int.min (u, v), Int.max (u, v)) :: acc)
          val edges = mergeSort (fn ((a1, b1), (a2, b2)) =>
            case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord) (mkEdges (sortedIdx, []))
        in
          {points = pts, triangles = Vector.fromList [], edges = Vector.fromList edges}
        end
      else
        let
          (* Exact power-of-2 coordinate normalization prevents intermediate overflow. *)
          val p0 = Vector.sub (pts, 0)
          fun boundsLoop (i, minX, minY, maxX, maxY) =
            if i >= n then (minX, minY, maxX, maxY)
            else
              let val p = Vector.sub (pts, i)
              in
                boundsLoop (i + 1,
                            Real.min (minX, #x p), Real.min (minY, #y p),
                            Real.max (maxX, #x p), Real.max (maxY, #y p))
              end
          val (minX, minY, maxX, maxY) = boundsLoop (1, #x p0, #y p0, #x p0, #y p0)
          val dx = maxX - minX
          val dy = maxY - minY
          val span = Real.max (dx, dy)
          val {exp = spanExp, ...} = Real.toManExp span
          val normShift = ~spanExp
          fun normPt (p : Geom2d.point) : Geom2d.point =
            {x = Real.fromManExp {man = #x p, exp = normShift},
             y = Real.fromManExp {man = #y p, exp = normShift}}
          val midX = Real.fromManExp {man = 0.5 * (minX + maxX), exp = normShift}
          val midY = Real.fromManExp {man = 0.5 * (minY + maxY), exp = normShift}
          val r = 1.0e7
          val s0 = Geom2d.pt (midX - 2.137 * r, midY - 1.073 * r)
          val s1 = Geom2d.pt (midX + 2.311 * r, midY - 1.019 * r)
          val s2 = Geom2d.pt (midX + 0.141 * r, midY + 2.571 * r)
          val allPts = Vector.tabulate (n + 3, fn i =>
            if i < n then normPt (Vector.sub (pts, i))
            else if i = n then s0
            else if i = n + 1 then s1
            else s2)
          fun pAt i = Vector.sub (allPts, i)

          val insertOrder = mergeSort (fn (i, j) => cmpPtLex (pAt i, pAt j))
                                      (List.tabulate (n, fn i => i))

          fun mkTri (a, b, c) =
            if orient2d (pAt a, pAt b, pAt c) >= 0.0 then (a, b, c) else (a, c, b)

          fun stepVertex (pIdx : int, tris : (int * int * int) list) : (int * int * int) list =
            let
              val p = pAt pIdx
              fun splitBad ([], bad, good) = (bad, good)
                | splitBad ((t as (a, b, c)) :: rest, bad, good) =
                    if incircle (pAt a, pAt b, pAt c, p) > 0.0 then
                      splitBad (rest, t :: bad, good)
                    else
                      splitBad (rest, bad, t :: good)
              val (bad, good) = splitBad (tris, [], [])
              val rawEdges =
                List.foldl (fn ((a, b, c), acc) => (a, b) :: (b, c) :: (c, a) :: acc) [] bad
              (* An undirected edge shared by 2 bad triangles appears once as (u,v) and once as (v,u). *)
              fun canonEdge (u, v) = (Int.min (u, v), Int.max (u, v), u, v)
              val sortedEdges = mergeSort (fn ((a1, b1, _, _), (a2, b2, _, _)) =>
                case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord)
                (List.map canonEdge rawEdges)
              fun uniqueBoundary ([], acc) = acc
                | uniqueBoundary ([(_, _, u, v)], acc) = (u, v) :: acc
                | uniqueBoundary ((e1 as (a1, b1, u1, v1)) :: (rest as ((a2, b2, _, _) :: tail)), acc) =
                    if a1 = a2 andalso b1 = b2 then uniqueBoundary (tail, acc)
                    else uniqueBoundary (rest, (u1, v1) :: acc)
              val boundary = uniqueBoundary (sortedEdges, [])
              val newTris =
                List.foldl (fn ((u, v), acc) =>
                  if Real.== (orient2d (pAt u, pAt v, p), 0.0) then acc
                  else mkTri (u, v, pIdx) :: acc) good boundary
            in
              newTris
            end

          val finalTrisWithSuper = List.foldl stepVertex [(n, n + 1, n + 2)] insertOrder
          val cleanTris =
            List.filter (fn (a, b, c) =>
              a < n andalso b < n andalso c < n
              andalso orient2d (pAt a, pAt b, pAt c) > 0.0) finalTrisWithSuper

          (* Lawson edge-flip verification pass on interior edges to guarantee Delaunay property. *)
          val triArr = Array.fromList cleanTris
          val m = Array.length triArr

          fun findOpposite (tIdx, u, v) =
            let val (a, b, c) = Array.sub (triArr, tIdx)
            in
              if (a = u andalso b = v) orelse (a = v andalso b = u) then c
              else if (b = u andalso c = v) orelse (b = v andalso c = u) then a
              else b
            end

          fun lawsonPass (changed, iter) =
            if not changed orelse iter >= m * 4 + 16 then ()
            else
              let
                (* Build edge -> triangle indices map via sorting. *)
                val edgeRefs = ref ([] : (int * int * int) list)
                fun collect i =
                  if i >= m then ()
                  else
                    let
                      val (a, b, c) = Array.sub (triArr, i)
                      fun addE (x, y) = edgeRefs := (Int.min (x, y), Int.max (x, y), i) :: !edgeRefs
                    in
                      addE (a, b); addE (b, c); addE (c, a);
                      collect (i + 1)
                    end
                val () = collect 0
                val sorted = mergeSort (fn ((a1, b1, t1), (a2, b2, t2)) =>
                  case Int.compare (a1, a2) of
                    EQUAL => (case Int.compare (b1, b2) of EQUAL => Int.compare (t1, t2) | ord => ord)
                  | ord => ord) (!edgeRefs)
                val flipped = ref false
                fun scanPairs [] = ()
                  | scanPairs [_] = ()
                  | scanPairs ((u1, v1, t1) :: (rest as ((u2, v2, t2) :: tail))) =
                      if u1 = u2 andalso v1 = v2 andalso t1 <> t2 then
                        let
                          val (a1, b1, c1) = Array.sub (triArr, t1)
                          val d = findOpposite (t2, u1, v1)
                          val opp1 = findOpposite (t1, u1, v1)
                        in
                          if incircle (pAt a1, pAt b1, pAt c1, pAt d) > 0.0 then
                            let
                              (* Orient (opp1, d) diagonal cleanly as two CCW triangles. *)
                              val nt1 = mkTri (opp1, d, u1)
                              val nt2 = mkTri (d, opp1, v1)
                              val (_, _, _) = nt1
                            in
                              if orient2d (pAt (#1 nt1), pAt (#2 nt1), pAt (#3 nt1)) > 0.0
                                 andalso orient2d (pAt (#1 nt2), pAt (#2 nt2), pAt (#3 nt2)) > 0.0 then
                                (Array.update (triArr, t1, nt1);
                                 Array.update (triArr, t2, nt2);
                                 flipped := true)
                              else scanPairs tail
                            end
                          else scanPairs tail
                        end
                      else scanPairs rest
                val () = scanPairs sorted
              in
                if !flipped then lawsonPass (true, iter + 1) else ()
              end

          val () = if m >= 2 then lawsonPass (true, 0) else ()

          val trisList = List.tabulate (m, fn i => Array.sub (triArr, i))
          val rawEdges =
            List.foldl (fn ((a, b, c), acc) =>
              (Int.min (a, b), Int.max (a, b))
              :: (Int.min (b, c), Int.max (b, c))
              :: (Int.min (c, a), Int.max (c, a)) :: acc) [] trisList
          val sortedEdges = mergeSort (fn ((a1, b1), (a2, b2)) =>
            case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord) rawEdges
          fun dedupEdges ([], acc) = List.rev acc
            | dedupEdges ([e], acc) = List.rev (e :: acc)
            | dedupEdges (e1 :: (rest as (e2 :: _)), acc) =
                if e1 = e2 then dedupEdges (rest, acc)
                else dedupEdges (rest, e1 :: acc)
          val uniqueEdges = dedupEdges (sortedEdges, [])
        in
          {points = pts,
           triangles = Vector.fromList trisList,
           edges = Vector.fromList uniqueEdges}
        end
    end

  (* ---- Polygon clipping & half-plane clipping ---- *)

  fun clipPolygonHalfPlane (poly : Geom2d.point list,
                            inside : Geom2d.point -> bool,
                            intersect : Geom2d.point * Geom2d.point -> Geom2d.point) : Geom2d.point list =
    case poly of
      [] => []
    | first :: _ =>
        let
          fun step (prev, prevIn, curr, acc) =
            let val currIn = inside curr
            in
              if currIn then
                if prevIn then curr :: acc
                else curr :: intersect (prev, curr) :: acc
              else
                if prevIn then intersect (prev, curr) :: acc
                else acc
            end
          fun loop (prev, prevIn, [], acc) =
                let val res = List.rev (step (prev, prevIn, first, acc))
                in res end
            | loop (prev, prevIn, c :: cs, acc) =
                loop (c, inside c, cs, step (prev, prevIn, c, acc))
          val last = List.last poly
        in
          loop (last, inside last, poly, [])
        end

  fun dedupPolyAdj ([] : Geom2d.point list) = []
    | dedupPolyAdj (pts as (first :: _)) =
        let
          fun go [] = []
            | go [p] = if samePt (p, first) then [] else [p]
            | go (p :: (rest as (q :: _))) =
                if samePt (p, q) then go rest else p :: go rest
        in
          go pts
        end

  fun clipPolygonBox (rawBox : Geom2d.box, polyVec : Geom2d.point vector) : Geom2d.point vector =
    if not (isFiniteBox rawBox) orelse #minX rawBox > #maxX rawBox orelse #minY rawBox > #maxY rawBox then
      Vector.fromList []
    else
      let
        val n = Vector.length polyVec
      in
        if n < 3 then Vector.fromList []
        else
          let
            val poly = List.tabulate (n, fn i => Vector.sub (polyVec, i))
            val {minX, minY, maxX, maxY} = rawBox
            fun lerpX (xLim, a : Geom2d.point, b : Geom2d.point) =
              let
                val dx = #x b - #x a
                val t = if Real.abs dx < 1.0e~30 then 0.5 else (xLim - #x a) / dx
              in
                Geom2d.pt (xLim, #y a + t * (#y b - #y a))
              end
            fun lerpY (yLim, a : Geom2d.point, b : Geom2d.point) =
              let
                val dy = #y b - #y a
                val t = if Real.abs dy < 1.0e~30 then 0.5 else (yLim - #y a) / dy
              in
                Geom2d.pt (#x a + t * (#x b - #x a), yLim)
              end
            val c1 = clipPolygonHalfPlane (poly, fn p => #x p >= minX, fn (a, b) => lerpX (minX, a, b))
            val c2 = clipPolygonHalfPlane (c1, fn p => #x p <= maxX, fn (a, b) => lerpX (maxX, a, b))
            val c3 = clipPolygonHalfPlane (c2, fn p => #y p >= minY, fn (a, b) => lerpY (minY, a, b))
            val c4 = clipPolygonHalfPlane (c3, fn p => #y p <= maxY, fn (a, b) => lerpY (maxY, a, b))
            val clean = dedupPolyAdj c4
          in
            if List.length clean < 3 then Vector.fromList []
            else Vector.fromList clean
          end
      end

  (* ---- Clipped Voronoi dual ---- *)

  fun circumcenter (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : Geom2d.point =
    let
      val ax = #x a
      val ay = #y a
      val bx = #x b - ax
      val by = #y b - ay
      val cx = #x c - ax
      val cy = #y c - ay
      val d = 2.0 * (bx * cy - by * cx)
    in
      if Real.abs d < 1.0e~30 then
        Geom2d.pt (ax + (bx + cx) / 3.0, ay + (by + cy) / 3.0)
      else
        let
          val b2 = bx * bx + by * by
          val c2 = cx * cx + cy * cy
          val ux = (cy * b2 - by * c2) / d
          val uy = (bx * c2 - cx * b2) / d
        in
          Geom2d.pt (ax + ux, ay + uy)
        end
    end

  fun clipSegBox (b : Geom2d.box, p0 : Geom2d.point, p1 : Geom2d.point) : (Geom2d.point * Geom2d.point) option =
    let
      val dx = #x p1 - #x p0
      val dy = #y p1 - #y p0
      fun clipTest (p, q, t0, t1) =
        if Real.== (p, 0.0) then
          if q < 0.0 then NONE else SOME (t0, t1)
        else
          let val r = q / p
          in
            if p < 0.0 then
              if r > t1 then NONE else SOME (Real.max (t0, r), t1)
            else
              if r < t0 then NONE else SOME (t0, Real.min (t1, r))
          end
      val res =
        case clipTest (~dx, #x p0 - #minX b, 0.0, 1.0) of
          NONE => NONE
        | SOME (t0, t1) =>
            case clipTest (dx, #maxX b - #x p0, t0, t1) of
              NONE => NONE
            | SOME (t0, t1) =>
                case clipTest (~dy, #y p0 - #minY b, t0, t1) of
                  NONE => NONE
                | SOME (t0, t1) => clipTest (dy, #maxY b - #y p0, t0, t1)
    in
      case res of
        NONE => NONE
      | SOME (t0, t1) =>
          if t1 - t0 <= 1.0e~12 then NONE
          else SOME (Geom2d.lerpPt t0 (p0, p1), Geom2d.lerpPt t1 (p0, p1))
    end

  fun clipRayBox (b : Geom2d.box, origin : Geom2d.point, dir : Geom2d.vec) : (Geom2d.point * Geom2d.point) option =
    let
      val dx = #dx dir
      val dy = #dy dir
      fun clipTest (p, q, t0, t1) =
        if Real.== (p, 0.0) then
          if q < 0.0 then NONE else SOME (t0, t1)
        else
          let val r = q / p
          in
            if p < 0.0 then
              if r > t1 then NONE else SOME (Real.max (t0, r), t1)
            else
              if r < t0 then NONE else SOME (t0, Real.min (t1, r))
          end
      val big = 1.0e30
      val res =
        case clipTest (~dx, #x origin - #minX b, 0.0, big) of
          NONE => NONE
        | SOME (t0, t1) =>
            case clipTest (dx, #maxX b - #x origin, t0, t1) of
              NONE => NONE
            | SOME (t0, t1) =>
                case clipTest (~dy, #y origin - #minY b, t0, t1) of
                  NONE => NONE
                | SOME (t0, t1) => clipTest (dy, #maxY b - #y origin, t0, t1)
    in
      case res of
        NONE => NONE
      | SOME (t0, t1) =>
          if t1 - t0 <= 1.0e~12 then NONE
          else SOME (Geom2d.addVec (origin, Geom2d.scaleVec (t0, dir)),
                     Geom2d.addVec (origin, Geom2d.scaleVec (t1, dir)))
    end

  fun clipPolyBisector (poly : Geom2d.point list, site : Geom2d.point, other : Geom2d.point) : Geom2d.point list =
    let
      val mx = 0.5 * (#x site + #x other)
      val my = 0.5 * (#y site + #y other)
      val nx = #x other - #x site
      val ny = #y other - #y site
      (* Inside iff dot(p - mid, other - site) <= 0. *)
      fun signedVal (p : Geom2d.point) = (#x p - mx) * nx + (#y p - my) * ny
      fun inside p = signedVal p <= 1.0e~12
      fun intersect (a, b) =
        let
          val va = signedVal a
          val vb = signedVal b
          val denom = va - vb
          val t = if Real.abs denom < 1.0e~30 then 0.5 else va / denom
        in
          Geom2d.lerpPt (Real.max (0.0, Real.min (1.0, t))) (a, b)
        end
    in
      dedupPolyAdj (clipPolygonHalfPlane (poly, inside, intersect))
    end

  fun voronoi (rawBounds : Geom2d.box) (rawSites : Geom2d.point vector) =
    let
      val n = Vector.length rawSites
    in
      if not (isFiniteBox rawBounds) then
        {cells = Vector.tabulate (n, fn _ => Vector.fromList []), edges = Vector.fromList []}
      else
        let
          val bounds = normBox rawBounds
          val boxPoly = [
            Geom2d.pt (#minX bounds, #minY bounds),
            Geom2d.pt (#maxX bounds, #minY bounds),
            Geom2d.pt (#maxX bounds, #maxY bounds),
            Geom2d.pt (#minX bounds, #maxY bounds)
          ]
          val del = delaunay rawSites
          val uPts = #points del
          val m = Vector.length uPts
        in
          if m = 0 then
            {cells = Vector.tabulate (n, fn _ => Vector.fromList []), edges = Vector.fromList []}
          else if m = 1 then
            let
              val cellVec = Vector.fromList boxPoly
              val cells = Vector.tabulate (n, fn i =>
                if Geom2d.isFinitePoint (Vector.sub (rawSites, i)) then cellVec
                else Vector.fromList [])
            in
              {cells = cells, edges = Vector.fromList []}
            end
          else
            let
              val tris = #triangles del
              val delEdges = #edges del
              val numTris = Vector.length tris

              (* Build neighbor lists from Delaunay edges for half-plane clipping. *)
              val nbrs = Array.array (m, [] : int list)
              val () = Vector.app (fn (u, v) =>
                (Array.update (nbrs, u, v :: Array.sub (nbrs, u));
                 Array.update (nbrs, v, u :: Array.sub (nbrs, v)))) delEdges

              val uniqueCells = Array.tabulate (m, fn u =>
                let
                  val su = Vector.sub (uPts, u)
                  val poly = List.foldl (fn (v, p) =>
                    clipPolyBisector (p, su, Vector.sub (uPts, v))) boxPoly (Array.sub (nbrs, u))
                in
                  if List.length poly < 3 then Vector.fromList []
                  else Vector.fromList poly
                end)

              (* Map each input site back to its deduplicated site index. *)
              val sortedU = mergeSort (fn ((i1, p1), (i2, p2)) =>
                case cmpPtLex (p1, p2) of EQUAL => Int.compare (i1, i2) | ord => ord)
                (List.tabulate (m, fn i => (i, Vector.sub (uPts, i))))
              val uArr = Vector.fromList sortedU
              fun findUniqueIdx p =
                let
                  fun bsearch (lo, hi) =
                    if lo > hi then ~1
                    else
                      let
                        val mid = lo + (hi - lo) div 2
                        val (idx, mp) = Vector.sub (uArr, mid)
                      in
                        case cmpPtLex (p, mp) of
                          EQUAL => idx
                        | LESS => bsearch (lo, mid - 1)
                        | GREATER => bsearch (mid + 1, hi)
                      end
                in
                  bsearch (0, Vector.length uArr - 1)
                end

              val cells = Vector.tabulate (n, fn i =>
                let val p = Vector.sub (rawSites, i)
                in
                  if not (Geom2d.isFinitePoint p) then Vector.fromList []
                  else
                    let val uid = findUniqueIdx p
                    in if uid >= 0 then Array.sub (uniqueCells, uid) else Vector.fromList [] end
                end)

              (* Build Voronoi edges from Delaunay duals (or bisectors when collinear). *)
              val vEdges =
                if numTris = 0 then
                  let
                    val segList = Vector.foldl (fn ((u, v), acc) =>
                      let
                        val pu = Vector.sub (uPts, u)
                        val pv = Vector.sub (uPts, v)
                        val mid = Geom2d.pt (0.5 * (#x pu + #x pv), 0.5 * (#y pu + #y pv))
                        val dir = Geom2d.normalize (Geom2d.vec (#y pu - #y pv, #x pv - #x pu))
                        val span = (#maxX bounds - #minX bounds) + (#maxY bounds - #minY bounds) + 1.0
                        val a = Geom2d.addVec (mid, Geom2d.scaleVec (~span, dir))
                        val b = Geom2d.addVec (mid, Geom2d.scaleVec (span, dir))
                      in
                        case clipSegBox (bounds, a, b) of
                          SOME seg => seg :: acc
                        | NONE => acc
                      end) [] delEdges
                  in
                    Vector.fromList (List.rev segList)
                  end
                else
                  let
                    val ccs = Vector.tabulate (numTris, fn t =>
                      let val (a, b, c) = Vector.sub (tris, t)
                      in circumcenter (Vector.sub (uPts, a), Vector.sub (uPts, b), Vector.sub (uPts, c)) end)
                    val edgeTris = ref ([] : (int * int * int * int * int) list)
                    val () = Vector.appi (fn (tIdx, (a, b, c)) =>
                      let
                        fun addE (u, v) =
                          edgeTris := (Int.min (u, v), Int.max (u, v), u, v, tIdx) :: !edgeTris
                      in
                        addE (a, b); addE (b, c); addE (c, a)
                      end) tris
                    val sortedET = mergeSort (fn ((a1, b1, _, _, t1), (a2, b2, _, _, t2)) =>
                      case Int.compare (a1, a2) of
                        EQUAL => (case Int.compare (b1, b2) of EQUAL => Int.compare (t1, t2) | ord => ord)
                      | ord => ord) (!edgeTris)
                    fun walk ([], acc) = List.rev acc
                      | walk ([(ca, cb, u, v, t1)], acc) =
                          let
                            val pu = Vector.sub (uPts, u)
                            val pv = Vector.sub (uPts, v)
                            val dir = Geom2d.normalize (Geom2d.vec (#y pv - #y pu, #x pu - #x pv))
                            val _ = (ca, cb)
                          in
                            case clipRayBox (bounds, Vector.sub (ccs, t1), dir) of
                              SOME seg => List.rev (seg :: acc)
                            | NONE => List.rev acc
                          end
                      | walk ((ca1, cb1, u, v, t1) :: (rest as ((ca2, cb2, _, _, t2) :: tail)), acc) =
                          if ca1 = ca2 andalso cb1 = cb2 then
                            let
                              val c1 = Vector.sub (ccs, t1)
                              val c2 = Vector.sub (ccs, t2)
                            in
                              case clipSegBox (bounds, c1, c2) of
                                SOME seg => walk (tail, seg :: acc)
                              | NONE => walk (tail, acc)
                            end
                          else
                            let
                              val pu = Vector.sub (uPts, u)
                              val pv = Vector.sub (uPts, v)
                              val dir = Geom2d.normalize (Geom2d.vec (#y pv - #y pu, #x pu - #x pv))
                            in
                              case clipRayBox (bounds, Vector.sub (ccs, t1), dir) of
                                SOME seg => walk (rest, seg :: acc)
                              | NONE => walk (rest, acc)
                            end
                  in
                    Vector.fromList (walk (sortedET, []))
                  end
            in
              {cells = cells, edges = vEdges}
            end
        end
    end

  (* ---- Polygon offsetting ---- *)

  fun polygonSignedArea (pts : Geom2d.point list) : real =
    case pts of
      [] => 0.0
    | first :: _ =>
        let
          fun go ([], _) = 0.0
            | go ([p], acc) = acc + (#x p * #y first - #x first * #y p)
            | go (p :: (rest as (q :: _)), acc) =
                go (rest, acc + (#x p * #y q - #x q * #y p))
        in
          0.5 * go (pts, 0.0)
        end

  fun offsetPolygon (dist : real, polyVec : Geom2d.point vector) : Geom2d.point vector =
    if not (Real.isFinite dist) then Vector.fromList []
    else if Real.== (dist, 0.0) then polyVec
    else
      let
        val n0 = Vector.length polyVec
        val raw = List.tabulate (n0, fn i => Vector.sub (polyVec, i))
        val pts = dedupPolyAdj raw
        val n = List.length pts
      in
        if n < 3 then polyVec
        else
          let
            val arr = Vector.fromList pts
            val area = polygonSignedArea pts
            (* Positive signed area = CCW; outward normal of edge (dx, dy) is (dy, -dx)/len. *)
            val windSign = if area >= 0.0 then 1.0 else ~1.0
            val signedD = dist * windSign
            val miterLimit = 4.0 * Real.abs dist

            fun edgeNormal i =
              let
                val a = Vector.sub (arr, i)
                val b = Vector.sub (arr, (i + 1) mod n)
                val dx = #x b - #x a
                val dy = #y b - #y a
                val len = Math.sqrt (dx * dx + dy * dy)
              in
                if len < 1.0e~30 then Geom2d.zeroVec
                else Geom2d.vec (dy / len, ~dx / len)
              end

            fun buildVert (i, acc) =
              if i >= n then List.rev acc
              else
                let
                  val p = Vector.sub (arr, i)
                  val prevIdx = (i + n - 1) mod n
                  val n1 = edgeNormal prevIdx
                  val n2 = edgeNormal i
                  val sumN = Geom2d.addVecs (n1, n2)
                  val denom = 1.0 + Geom2d.dot (n1, n2)
                in
                  if denom > 0.125 then
                    let
                      val miterVec = Geom2d.scaleVec (signedD / denom, sumN)
                    in
                      if Geom2d.norm miterVec <= miterLimit orelse miterLimit <= 0.0 then
                        buildVert (i + 1, Geom2d.addVec (p, miterVec) :: acc)
                      else
                        let
                          val p1 = Geom2d.addVec (p, Geom2d.scaleVec (signedD, n1))
                          val p2 = Geom2d.addVec (p, Geom2d.scaleVec (signedD, n2))
                        in
                          buildVert (i + 1, p2 :: p1 :: acc)
                        end
                    end
                  else
                    (* Sharp spike: bevel cleanly. *)
                    let
                      val p1 = Geom2d.addVec (p, Geom2d.scaleVec (signedD, n1))
                      val p2 = Geom2d.addVec (p, Geom2d.scaleVec (signedD, n2))
                    in
                      buildVert (i + 1, p2 :: p1 :: acc)
                    end
                end
            val outPts = dedupPolyAdj (buildVert (0, []))
          in
            if List.length outPts < 3 then Vector.fromList []
            else Vector.fromList outPts
          end
      end

  (* ---- Ray-shape intersection ---- *)

  fun rayIntersectShape {origin, dir, contours} : Geom2d.point option =
    if not (Geom2d.isFinitePoint origin)
       orelse not (Real.isFinite (#dx dir) andalso Real.isFinite (#dy dir)) then
      NONE
    else
      let
        val dirLen = Geom2d.norm dir
      in
        if dirLen <= 1.0e~30 then NONE
        else
          let
            val u = Geom2d.scaleVec (1.0 / dirLen, dir)
            val ux = #dx u
            val uy = #dy u
            val ox = #x origin
            val oy = #y origin
            val tMin = 1.0e~9

            fun considerT (t : real, best : (real * Geom2d.point) option) =
              if not (Real.isFinite t) orelse t <= tMin then best
              else
                let val hit = Geom2d.pt (ox + t * ux, oy + t * uy)
                in
                  case best of
                    NONE => SOME (t, hit)
                  | SOME (bt, _) => if t < bt then SOME (t, hit) else best
                end

            fun hitLine (a : Geom2d.point, b : Geom2d.point, best) =
              let
                val sx = #x b - #x a
                val sy = #y b - #y a
                val denom = ux * sy - uy * sx
                val qx = #x a - ox
                val qy = #y a - oy
              in
                if Real.abs denom < 1.0e~14 then
                  (* Parallel or collinear: check endpoints if collinear. *)
                  if Real.abs (qx * uy - qy * ux) < 1.0e~9 then
                    let
                      val ta = qx * ux + qy * uy
                      val tb = (#x b - ox) * ux + (#y b - oy) * uy
                    in
                      considerT (tb, considerT (ta, best))
                    end
                  else best
                else
                  let
                    val t = (qx * sy - qy * sx) / denom
                    val s = (qx * uy - qy * ux) / denom
                  in
                    if s >= ~1.0e~11 andalso s <= 1.0 + 1.0e~11 then considerT (t, best)
                    else best
                  end
              end

            (* Signed perpendicular distance of p from ray line: cross(u, p - origin). *)
            fun perpSigned (p : Geom2d.point) = ux * (#y p - oy) - uy * (#x p - ox)
            fun rayProj (p : Geom2d.point) = ux * (#x p - ox) + uy * (#y p - oy)

            fun hitQuad (p0, p1, p2, best) =
              let
                val f0 = perpSigned p0
                val f1 = perpSigned p1
                val f2 = perpSigned p2
                (* f(s) = a*s^2 + b*s + c where a = f0 - 2*f1 + f2, b = 2*(f1 - f0), c = f0 *)
                val a = f0 - 2.0 * f1 + f2
                val b = 2.0 * (f1 - f0)
                val c = f0
                fun checkS (s, acc) =
                  if s < ~1.0e~11 orelse s > 1.0 + 1.0e~11 then acc
                  else
                    let
                      val sc = Real.max (0.0, Real.min (1.0, s))
                      val pt = Geom2d.evalSegment (Geom2d.SegQuad (p0, p1, p2), sc)
                    in
                      considerT (rayProj pt, acc)
                    end
              in
                if Real.abs a < 1.0e~14 then
                  if Real.abs b < 1.0e~14 then best else checkS (~c / b, best)
                else
                  let val disc = b * b - 4.0 * a * c
                  in
                    if disc < ~1.0e~12 then best
                    else
                      let
                        val sd = Math.sqrt (Real.max (0.0, disc))
                        val s1 = (~b - sd) / (2.0 * a)
                        val s2 = (~b + sd) / (2.0 * a)
                      in
                        checkS (s2, checkS (s1, best))
                      end
                  end
              end

            (* Recursive De Casteljau cubic root finder on signed perp distance f(s). *)
            fun hitCubic (p0, p1, p2, p3, depth, best) =
              let
                val f0 = perpSigned p0
                val f1 = perpSigned p1
                val f2 = perpSigned p2
                val f3 = perpSigned p3
                val fMin = Real.min (Real.min (f0, f1), Real.min (f2, f3))
                val fMax = Real.max (Real.max (f0, f1), Real.max (f2, f3))
              in
                if fMin > 1.0e~11 orelse fMax < ~1.0e~11 then best
                else
                  let
                    val segBox = Geom2d.segmentBounds (Geom2d.SegCubic (p0, p1, p2, p3))
                    val span = (#maxX segBox - #minX segBox) + (#maxY segBox - #minY segBox)
                  in
                    if depth >= 36 orelse span < 1.0e~10 then
                      let
                        val mid = Geom2d.evalSegment (Geom2d.SegCubic (p0, p1, p2, p3), 0.5)
                      in
                        considerT (rayProj mid, best)
                      end
                    else
                      let
                        val (sL, sR) = Geom2d.splitSegment (Geom2d.SegCubic (p0, p1, p2, p3), 0.5)
                      in
                        case (sL, sR) of
                          (Geom2d.SegCubic (a0, a1, a2, a3), Geom2d.SegCubic (b0, b1, b2, b3)) =>
                            let
                              val b1Res = hitCubic (a0, a1, a2, a3, depth + 1, best)
                            in
                              hitCubic (b0, b1, b2, b3, depth + 1, b1Res)
                            end
                        | _ => best
                      end
                  end
              end

            fun hitArc (arc : Geom2d.arc_endpoint, best) =
              case Geom2d.arcToCenter arc of
                NONE => hitLine (#from arc, #to arc, best)
              | SOME {cx, cy, rx, ry, phiRad, theta1Rad, deltaThetaRad} =>
                  let
                    val c = Math.cos phiRad
                    val s = Math.sin phiRad
                    (* Transform ray origin and direction into unrotated unit-circle space. *)
                    val dx0 = ox - cx
                    val dy0 = oy - cy
                    val lx = (c * dx0 + s * dy0) / rx
                    val ly = (~s * dx0 + c * dy0) / ry
                    val ldx = (c * ux + s * uy) / rx
                    val ldy = (~s * ux + c * uy) / ry
                    val a = ldx * ldx + ldy * ldy
                    val b = 2.0 * (lx * ldx + ly * ldy)
                    val cc = lx * lx + ly * ly - 1.0
                    val twoPi = 2.0 * Math.pi
                    fun angleInSweep theta =
                      let
                        fun norm2Pi x =
                          let val r = x - twoPi * Real.fromInt (Real.floor (x / twoPi))
                          in if r < 0.0 then r + twoPi else r end
                      in
                        if deltaThetaRad >= 0.0 then
                          let val d = norm2Pi (theta - theta1Rad)
                          in d <= deltaThetaRad + 1.0e~9 orelse twoPi - d <= 1.0e~9 end
                        else
                          let val d = norm2Pi (theta1Rad - theta)
                          in d <= (~deltaThetaRad) + 1.0e~9 orelse twoPi - d <= 1.0e~9 end
                      end
                    fun tryT (t, acc) =
                      if t <= tMin then acc
                      else
                        let
                          val th = Math.atan2 (ly + t * ldy, lx + t * ldx)
                        in
                          if angleInSweep th then considerT (t, acc) else acc
                        end
                  in
                    if a <= 1.0e~30 then best
                    else
                      let val disc = b * b - 4.0 * a * cc
                      in
                        if disc < ~1.0e~12 then best
                        else
                          let
                            val sd = Math.sqrt (Real.max (0.0, disc))
                            val t1 = (~b - sd) / (2.0 * a)
                            val t2 = (~b + sd) / (2.0 * a)
                          in
                            tryT (t2, tryT (t1, best))
                          end
                      end
                  end

            fun hitSeg (seg, best) =
              if not (Geom2d.isFiniteSegment seg) then best
              else
                case seg of
                  Geom2d.SegLine (a, b) => hitLine (a, b, best)
                | Geom2d.SegQuad (p0, p1, p2) => hitQuad (p0, p1, p2, best)
                | Geom2d.SegCubic (p0, p1, p2, p3) => hitCubic (p0, p1, p2, p3, 0, best)
                | Geom2d.SegArc arc => hitArc (arc, best)

            val best = List.foldl (fn (segs, acc) => List.foldl hitSeg acc segs) NONE contours
          in
            Option.map #2 best
          end
      end

  (* ---- Visibility graph ---- *)

  fun segBoxesOverlap (a : Geom2d.box, b : Geom2d.box) : bool =
    #maxX a >= #minX b - 1.0e~12 andalso #minX a <= #maxX b + 1.0e~12
    andalso #maxY a >= #minY b - 1.0e~12 andalso #minY a <= #maxY b + 1.0e~12

  fun visibilityGraph {obstacles, terminals} =
    let
      val termCount = Vector.length terminals
      val obsCount = Vector.length obstacles
      (* Build node list: terminals [0..termCount-1], then obstacle vertices. *)
      val nodeList = ref (List.tabulate (termCount, fn i => Vector.sub (terminals, i)))
      val obsData = ref ([] : {poly : Geom2d.point vector, box : Geom2d.box, edges : (Geom2d.point * Geom2d.point) list} list)

      fun addObstacles i =
        if i >= obsCount then ()
        else
          let
            val poly = Vector.sub (obstacles, i)
            val m = Vector.length poly
          in
            if m >= 3 then
              let
                val pts = List.tabulate (m, fn j => Vector.sub (poly, j))
                val () = nodeList := (!nodeList) @ pts
                val p0 = Vector.sub (poly, 0)
                fun mkB (j, minX, minY, maxX, maxY) =
                  if j >= m then {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
                  else
                    let val p = Vector.sub (poly, j)
                    in mkB (j + 1, Real.min (minX, #x p), Real.min (minY, #y p),
                                   Real.max (maxX, #x p), Real.max (maxY, #y p)) end
                val box = mkB (1, #x p0, #y p0, #x p0, #y p0)
                val edges = List.tabulate (m, fn j => (Vector.sub (poly, j), Vector.sub (poly, (j + 1) mod m)))
              in
                obsData := {poly = poly, box = box, edges = edges} :: !obsData
              end
            else if m > 0 then
              nodeList := (!nodeList) @ (List.tabulate (m, fn j => Vector.sub (poly, j)))
            else ();
            addObstacles (i + 1)
          end
      val () = addObstacles 0

      val nodes = Vector.fromList (!nodeList)
      val n = Vector.length nodes
      val obsList = List.rev (!obsData)

      fun pointStrictlyInsideObs (p : Geom2d.point, obsEdges : (Geom2d.point * Geom2d.point) list) : bool =
        let
          val onEdge = List.exists (fn (a, b) =>
            Geom2d.pointToSegDistSq (p, a, b) <= 1.0e~20) obsEdges
        in
          if onEdge then false
          else Geom2d.windingNumber (p, obsEdges) <> 0
        end

      fun properCross (p, q, a, b) : bool =
        let
          val o1 = orient2d (p, q, a)
          val o2 = orient2d (p, q, b)
          val o3 = orient2d (a, b, p)
          val o4 = orient2d (a, b, q)
        in
          ((o1 > 0.0 andalso o2 < 0.0) orelse (o1 < 0.0 andalso o2 > 0.0))
          andalso ((o3 > 0.0 andalso o4 < 0.0) orelse (o3 < 0.0 andalso o4 > 0.0))
        end

      fun collectParams (p : Geom2d.point, q : Geom2d.point, obsEdges, acc) =
        let
          val dx = #x q - #x p
          val dy = #y q - #y p
          val lenSq = dx * dx + dy * dy
          fun step ((a, b), ts) =
            if not (Real.== (orient2d (p, q, a), 0.0)) andalso not (Real.== (orient2d (p, q, b), 0.0)) then ts
            else
              let
                fun addT (pt : Geom2d.point, l) =
                  if Real.== (orient2d (p, q, pt), 0.0) andalso lenSq > 1.0e~30 then
                    let val t = ((#x pt - #x p) * dx + (#y pt - #y p) * dy) / lenSq
                    in if t > 1.0e~9 andalso t < 1.0 - 1.0e~9 then t :: l else l end
                  else l
              in
                addT (b, addT (a, ts))
              end
        in
          List.foldl step acc obsEdges
        end

      fun isVisible (p : Geom2d.point, q : Geom2d.point) : bool =
        if not (Geom2d.isFinitePoint p andalso Geom2d.isFinitePoint q) then false
        else if samePt (p, q) then false
        else
          let
            val sBox = {
              minX = Real.min (#x p, #x q),
              minY = Real.min (#y p, #y q),
              maxX = Real.max (#x p, #x q),
              maxY = Real.max (#y p, #y q)
            }
            val relevantObs = List.filter (fn ob => segBoxesOverlap (sBox, #box ob)) obsList
            val hasCrossing =
              List.exists (fn ob =>
                List.exists (fn (a, b) => properCross (p, q, a, b)) (#edges ob)) relevantObs
          in
            if hasCrossing then false
            else
              let
                val rawTs = List.foldl (fn (ob, acc) => collectParams (p, q, #edges ob, acc)) [0.0, 1.0] relevantObs
                val sortedTs = mergeSort Real.compare rawTs
                fun checkIntervals [] = true
                  | checkIntervals [_] = true
                  | checkIntervals (t0 :: (rest as (t1 :: _))) =
                      if t1 - t0 <= 1.0e~12 then checkIntervals rest
                      else
                        let
                          val mid = Geom2d.lerpPt (0.5 * (t0 + t1)) (p, q)
                          val blocked = List.exists (fn ob => pointStrictlyInsideObs (mid, #edges ob)) relevantObs
                        in
                          if blocked then false else checkIntervals rest
                        end
              in
                checkIntervals sortedTs
              end
          end

      val edges = ref ([] : (int * int * real) list)
      fun outer i =
        if i >= n then ()
        else
          let
            val pi = Vector.sub (nodes, i)
            fun inner j =
              if j >= n then ()
              else
                let val pj = Vector.sub (nodes, j)
                in
                  if isVisible (pi, pj) then
                    edges := (i, j, Geom2d.dist (pi, pj)) :: !edges
                  else ();
                  inner (j + 1)
                end
          in
            inner (i + 1);
            outer (i + 1)
          end
      val () = outer 0
    in
      {nodes = nodes, edges = Vector.fromList (List.rev (!edges))}
    end

  (* ---- Funnel shortest path ---- *)

  fun funnelShortestPath {corridor, start, goal} : Geom2d.point vector =
    if not (Geom2d.isFinitePoint start andalso Geom2d.isFinitePoint goal) then
      Vector.fromList []
    else
      let
        val m = Vector.length corridor
      in
        if m = 0 then
          if samePt (start, goal) then Vector.fromList [start]
          else Vector.fromList [start, goal]
        else
          let
            val portals = Array.tabulate (m + 1, fn i =>
              if i < m then Vector.sub (corridor, i) else (goal, goal))
            val out = ref [start]
            fun pushOut pt =
              case !out of
                [] => out := [pt]
              | last :: _ => if samePt (last, pt) then () else out := pt :: !out

            fun step (i, apex, apexIdx, left, leftIdx, right, rightIdx) =
              if i > m then ()
              else
                let val (newLeft, newRight) = Array.sub (portals, i)
                in
                  (* Try advancing right boundary. *)
                  if not (samePt (newRight, apex)) andalso orient2d (apex, right, newRight) >= 0.0 then
                    if samePt (apex, left) orelse orient2d (apex, left, newRight) <= 0.0 then
                      let
                        val right' = newRight
                        val rightIdx' = i
                      in
                        (* Now try advancing left boundary in the same iteration. *)
                        if not (samePt (newLeft, apex)) andalso orient2d (apex, left, newLeft) <= 0.0 then
                          if samePt (apex, right') orelse orient2d (apex, right', newLeft) >= 0.0 then
                            step (i + 1, apex, apexIdx, newLeft, i, right', rightIdx')
                          else
                            (pushOut right';
                             step (rightIdx' + 1, right', rightIdx', right', rightIdx', right', rightIdx'))
                        else
                          step (i + 1, apex, apexIdx, left, leftIdx, right', rightIdx')
                      end
                    else
                      (pushOut left;
                       step (leftIdx + 1, left, leftIdx, left, leftIdx, left, leftIdx))
                  else
                    (* Right did not narrow; still try advancing left. *)
                    if not (samePt (newLeft, apex)) andalso orient2d (apex, left, newLeft) <= 0.0 then
                      if samePt (apex, right) orelse orient2d (apex, right, newLeft) >= 0.0 then
                        step (i + 1, apex, apexIdx, newLeft, i, right, rightIdx)
                      else
                        (pushOut right;
                         step (rightIdx + 1, right, rightIdx, right, rightIdx, right, rightIdx))
                    else
                      step (i + 1, apex, apexIdx, left, leftIdx, right, rightIdx)
                end
          in
            step (0, start, ~1, start, ~1, start, ~1);
            pushOut goal;
            Vector.fromList (List.rev (!out))
          end
      end

  (* ---- Active-set VPSC solver (Dwyer-Marriott-Stuckey) ---- *)

  fun vpscSolve {vars, sepConstraints} : real vector =
    let
      val n = Vector.length vars
      (* Validate variables. *)
      val () = Vector.app (fn {desired, weight} =>
        if not (Real.isFinite desired andalso Real.isFinite weight) orelse weight <= 0.0 then
          raise Domain
        else ()) vars

      (* Validate constraints & build Kahn topological order to detect cycles/infeasibility. *)
      val outAdj = Array.array (n, [] : (int * real) list)
      val inDeg = Array.array (n, 0)
      val validConstraints = ref ([] : {id : int, left : int, right : int, gap : real} list)
      val cidRef = ref 0
      val () = List.app (fn {left, right, gap} =>
        if left < 0 orelse left >= n orelse right < 0 orelse right >= n
           orelse not (Real.isFinite gap) then
          raise Domain
        else if left = right then
          if gap > 0.0 then raise Domain else ()
        else
          let val cid = !cidRef
          in
            cidRef := cid + 1;
            validConstraints := {id = cid, left = left, right = right, gap = gap} :: !validConstraints;
            Array.update (outAdj, left, (right, gap) :: Array.sub (outAdj, left));
            Array.update (inDeg, right, Array.sub (inDeg, right) + 1)
          end) sepConstraints

      val cs = Vector.fromList (List.rev (!validConstraints))
      val m = Vector.length cs
    in
      if n = 0 then Vector.fromList []
      else
        let
          (* Kahn topological sort. *)
          val q = ref ([] : int list)
          val () =
            let fun init i = if i < 0 then () else (if Array.sub (inDeg, i) = 0 then q := i :: !q else (); init (i - 1))
            in init (n - 1) end
          val topo = ref ([] : int list)
          fun kahn () =
            case !q of
              [] => ()
            | u :: rest =>
                (q := rest;
                 topo := u :: !topo;
                 List.app (fn (v, _) =>
                   let val d = Array.sub (inDeg, v) - 1
                   in
                     Array.update (inDeg, v, d);
                     if d = 0 then q := v :: !q else ()
                   end) (Array.sub (outAdj, u));
                 kahn ())
          val () = kahn ()
          val topoOrder = List.rev (!topo)
          val () = if List.length topoOrder < n then raise Domain else ()
        in
          if m = 0 then
            Vector.tabulate (n, fn i => #desired (Vector.sub (vars, i)))
          else
            let
              (* Per-variable block state. *)
              val blockOf = Array.tabulate (n, fn i => i)
              val offset = Array.array (n, 0.0)
              val blockVars = Array.tabulate (n, fn i => [i])
              val blockW = Array.tabulate (n, fn i => #weight (Vector.sub (vars, i)))
              val blockPos = Array.tabulate (n, fn i => #desired (Vector.sub (vars, i)))
              (* Active tree edges per variable: (neighbor, constraintId, isOutgoing). *)
              val activeAdj = Array.array (n, [] : (int * int * bool) list)
              val activeFlag = Array.array (m, false)

              fun posOf v = Array.sub (blockPos, Array.sub (blockOf, v)) + Array.sub (offset, v)

              fun recomputeBlockPos (bid : int) : unit =
                let
                  val vs = Array.sub (blockVars, bid)
                  val (num, den) = List.foldl (fn (v, (sN, sD)) =>
                    let
                      val w = #weight (Vector.sub (vars, v))
                      val d = #desired (Vector.sub (vars, v))
                      val off = Array.sub (offset, v)
                    in
                      (sN + w * (d - off), sD + w)
                    end) (0.0, 0.0) vs
                in
                  Array.update (blockW, bid, den);
                  Array.update (blockPos, bid, num / den)
                end

              (* Merge block(u) and block(v) via constraint cid: pos(u) + gap = pos(v). *)
              fun mergeBlocks (cid : int) : unit =
                let
                  val {left = u, right = v, gap, ...} = Vector.sub (cs, cid)
                  val bu = Array.sub (blockOf, u)
                  val bv = Array.sub (blockOf, v)
                in
                  if bu = bv then ()
                  else
                    let
                      val uList = Array.sub (blockVars, bu)
                      val vList = Array.sub (blockVars, bv)
                      val (keepB, dropB, dropList, shiftDrop) =
                        if List.length uList >= List.length vList then
                          (* Move bv so pos(v) = pos(u) + gap -> newOff(w) = off(w) + off(u) + gap - off(v). *)
                          (bu, bv, vList, Array.sub (offset, u) + gap - Array.sub (offset, v))
                        else
                          (* Move bu so pos(u) = pos(v) - gap -> newOff(w) = off(w) + off(v) - gap - off(u). *)
                          (bv, bu, uList, Array.sub (offset, v) - gap - Array.sub (offset, u))
                    in
                      List.app (fn w =>
                        (Array.update (blockOf, w, keepB);
                         Array.update (offset, w, Array.sub (offset, w) + shiftDrop))) dropList;
                      Array.update (blockVars, keepB, dropList @ Array.sub (blockVars, keepB));
                      Array.update (blockVars, dropB, []);
                      Array.update (activeFlag, cid, true);
                      Array.update (activeAdj, u, (v, cid, true) :: Array.sub (activeAdj, u));
                      Array.update (activeAdj, v, (u, cid, false) :: Array.sub (activeAdj, v));
                      recomputeBlockPos keepB
                    end
                end

              (* Remove active constraint cid from its block, splitting into two sub-blocks. *)
              fun splitBlock (cid : int) : unit =
                let
                  val {left = u, right = v, ...} = Vector.sub (cs, cid)
                  val oldB = Array.sub (blockOf, u)
                  val oldPos = Array.sub (blockPos, oldB)
                in
                  Array.update (activeFlag, cid, false);
                  Array.update (activeAdj, u, List.filter (fn (_, c, _) => c <> cid) (Array.sub (activeAdj, u)));
                  Array.update (activeAdj, v, List.filter (fn (_, c, _) => c <> cid) (Array.sub (activeAdj, v)));
                  let
                    fun collectComp (start : int) : int list =
                      let
                        val acc = ref []
                        fun dfs (curr, parent) =
                          (acc := curr :: !acc;
                           List.app (fn (nb, _, _) => if nb <> parent then dfs (nb, curr) else ())
                                    (Array.sub (activeAdj, curr)))
                      in
                        dfs (start, ~1);
                        !acc
                      end
                    val compU = collectComp u
                    val compV = collectComp v
                    val bu = hd compU
                    val bv = hd compV
                  in
                    Array.update (blockVars, oldB, []);
                    List.app (fn x =>
                      (Array.update (blockOf, x, bu);
                       Array.update (offset, x, oldPos + Array.sub (offset, x)))) compU;
                    Array.update (blockVars, bu, compU);
                    recomputeBlockPos bu;
                    List.app (fn x =>
                      (Array.update (blockOf, x, bv);
                       Array.update (offset, x, oldPos + Array.sub (offset, x)))) compV;
                    Array.update (blockVars, bv, compV);
                    recomputeBlockPos bv
                  end
                end

              (* Compute Lagrange multipliers on active tree of block bid, returning (minLm, minCid). *)
              fun minLagrangeInBlock (bid : int) : real * int =
                case Array.sub (blockVars, bid) of
                  [] => (0.0, ~1)
                | [ _ ] => (0.0, ~1)
                | root :: _ =>
                    let
                      val bestLm = ref 0.0
                      val bestCid = ref ~1
                      fun dfs (u : int, parent : int) : real =
                        let
                          val {desired, weight} = Vector.sub (vars, u)
                          val dfU = weight * (posOf u - desired)
                          fun step ((v, cid, isOut), sumDf) =
                            if v = parent then sumDf
                            else
                              let
                                val subSum = dfs (v, u)
                                (* KKT: if edge is u -> v (v is right), lm = +subSum; if v -> u (v is left), lm = -subSum. *)
                                val lm = if isOut then subSum else ~subSum
                              in
                                if lm < !bestLm then (bestLm := lm; bestCid := cid) else ();
                                sumDf + subSum
                              end
                        in
                          List.foldl step dfU (Array.sub (activeAdj, u))
                        end
                      val _ = dfs (root, ~1)
                    in
                      (!bestLm, !bestCid)
                    end

              fun findMostViolated () : real * int =
                let
                  fun loop (i, bestV, bestC) =
                    if i >= m then (bestV, bestC)
                    else if Array.sub (activeFlag, i) then loop (i + 1, bestV, bestC)
                    else
                      let
                        val {left, right, gap, ...} = Vector.sub (cs, i)
                        val viol = (posOf left + gap) - posOf right
                      in
                        if viol > bestV then loop (i + 1, viol, i)
                        else loop (i + 1, bestV, bestC)
                      end
                in
                  loop (0, 0.0, ~1)
                end

              (* Find the minimum-Lagrange-multiplier forward active edge on the u..v tree path. *)
              fun findBestForwardOnPath (u : int, v : int) : int =
                let
                  fun dfs (curr : int, parent : int) : bool * real * (real * int) option =
                    let
                      val {desired, weight} = Vector.sub (vars, curr)
                      val dfCurr = weight * (posOf curr - desired)
                      val foundHere = (curr = v)
                      fun step ((nb, cid, isOut), (found, sumDf, bestOpt)) =
                        if nb = parent then (found, sumDf, bestOpt)
                        else
                          let
                            val (nbFound, nbSubDf, nbBest) = dfs (nb, curr)
                            val sumDf' = sumDf + nbSubDf
                          in
                            if not nbFound then (found, sumDf', bestOpt)
                            else
                              let
                                val edgeOpt =
                                  if isOut then
                                    let val lm = nbSubDf
                                    in
                                      case nbBest of
                                        NONE => SOME (lm, cid)
                                      | SOME (blm, bcid) => if lm < blm then SOME (lm, cid) else SOME (blm, bcid)
                                    end
                                  else nbBest
                              in
                                (true, sumDf', edgeOpt)
                              end
                          end
                    in
                      List.foldl step (foundHere, dfCurr, NONE) (Array.sub (activeAdj, curr))
                    end
                  val (_, _, bestOpt) = dfs (u, ~1)
                in
                  case bestOpt of NONE => ~1 | SOME (_, cid) => cid
                end

              (* Merge block(u) and block(v) via constraint cid: pos(u) + gap = pos(v).
                 If already in the same block, expand by splitting the weakest forward
                 edge on the u..v active tree path (Dwyer-Marriott-Stuckey) first. *)
              fun mergeOrExpandBlock (cid : int) : bool =
                let
                  val {left = u, right = v, ...} = Vector.sub (cs, cid)
                  val bu = Array.sub (blockOf, u)
                  val bv = Array.sub (blockOf, v)
                in
                  if bu <> bv then (mergeBlocks cid; true)
                  else
                    let val splitCid = findBestForwardOnPath (u, v)
                    in
                      if splitCid >= 0 then
                        (splitBlock splitCid;
                         mergeBlocks cid;
                         true)
                      else false
                    end
                end

              (* Phase 1: satisfy all constraints in topological order with violation healing. *)
              val inC = Array.array (n, [] : int list)
              val () = Vector.appi (fn (cid, {right, ...}) =>
                Array.update (inC, right, cid :: Array.sub (inC, right))) cs

              fun satisfyAll () =
                let
                  fun pass (changed, iter) =
                    if not changed orelse iter >= m * 2 + 20 then ()
                    else
                      let
                        val merged = ref false
                        val () = List.app (fn v =>
                          List.app (fn cid =>
                            if Array.sub (activeFlag, cid) then ()
                            else
                              let val {left, right, gap, ...} = Vector.sub (cs, cid)
                              in
                                if (posOf left + gap) - posOf right > 1.0e~11 then
                                  (if mergeOrExpandBlock cid then merged := true else ())
                                else ()
                              end) (Array.sub (inC, v))) topoOrder
                      in
                        if !merged then pass (true, iter + 1) else ()
                      end
                in
                  pass (true, 0)
                end

              (* Phase 2: active-set split/merge loop until KKT conditions hold. *)
              val maxIters = 10 * (n + m) + 100
              fun activeSetLoop iter =
                if iter >= maxIters then satisfyAll ()
                else
                  let
                    val (viol, vCid) = findMostViolated ()
                  in
                    if viol > 1.0e~11 andalso vCid >= 0 then
                      (if mergeOrExpandBlock vCid then activeSetLoop (iter + 1) else ())
                    else
                      let
                        fun findMinLm (i, minL, minC) =
                          if i >= n then (minL, minC)
                          else
                            case Array.sub (blockVars, i) of
                              [] => findMinLm (i + 1, minL, minC)
                            | _ =>
                                let val (l, c) = minLagrangeInBlock i
                                in
                                  if c >= 0 andalso l < minL then findMinLm (i + 1, l, c)
                                  else findMinLm (i + 1, minL, minC)
                                end
                        val (minLm, splitCid) = findMinLm (0, 0.0, ~1)
                      in
                        if minLm < ~1.0e~9 andalso splitCid >= 0 then
                          (splitBlock splitCid;
                           satisfyAll ();
                           activeSetLoop (iter + 1))
                        else ()
                      end
                  end

              val () = satisfyAll ()
              val () = activeSetLoop 0
              val () = satisfyAll ()
            in
              Vector.tabulate (n, posOf)
            end
        end
    end
end
