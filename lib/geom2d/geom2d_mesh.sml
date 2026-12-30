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
  val oneI = IntInf.fromInt 1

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

  fun dyadicSplit ((m, e) : dyadic) : bool * real * int =
    let
      val pos = m > zeroI
      val absM = IntInf.abs m
      val bits = IntInf.log2 absM + 1
    in
      if bits <= 60 then
        (pos, Real.fromLargeInt (IntInf.toLarge absM), e)
      else
        let
          val shift = bits - 60
          val top = IntInf.~>> (absM, Word.fromInt shift)
        in
          (pos, Real.fromLargeInt (IntInf.toLarge top), e + shift)
        end
    end

  fun dyadicToReal ((m, e) : dyadic) : real =
    if m = zeroI then 0.0
    else
      let
        val (pos, f, ex) = dyadicSplit (m, e)
        val rAbs = Real.fromManExp {man = f, exp = ex}
        val mag =
          if not (Real.isFinite rAbs) then Real.maxFinite
          else if Real.== (rAbs, 0.0) then Real.minPos
          else rAbs
      in
        if pos then mag else ~mag
      end

  fun dyadicDiv ((m1, e1) : dyadic, (m2, e2) : dyadic) : real =
    if m1 = zeroI orelse m2 = zeroI then 0.0
    else
      let
        val (p1, f1, ex1) = dyadicSplit (m1, e1)
        val (p2, f2, ex2) = dyadicSplit (m2, e2)
        val mag = Real.fromManExp {man = f1 / f2, exp = ex1 - ex2}
        val r = if not (Real.isFinite mag) then Real.maxFinite else mag
      in
        if p1 = p2 then r else ~r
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
        val errBound = 1.5e~14 * permanent + 1.0e~300 * (1.0 + alift + blift + clift)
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

  (* ---- Exact sweep-hull + half-edge Lawson Delaunay triangulation ---- *)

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

  fun delaunay (rawPts : Geom2d.point vector) =
    let
      val pts = dedupPointsKeepFirst rawPts
      val n = Vector.length pts
    in
      if n < 2 then
        {points = pts, triangles = Vector.fromList [], edges = Vector.fromList []}
      else
        let
          fun pAt i = Vector.sub (pts, i)
          val sortedIdx = mergeSort (fn (i, j) => cmpPtLex (pAt i, pAt j))
                                    (List.tabulate (n, fn i => i))
          val orderArr = Vector.fromList sortedIdx
          val p0 = pAt (Vector.sub (orderArr, 0))
          val p1 = pAt (Vector.sub (orderArr, 1))
          fun findFirstNonCol i =
            if i >= n then n
            else if Real.== (orient2d (p0, p1, pAt (Vector.sub (orderArr, i))), 0.0) then
              findFirstNonCol (i + 1)
            else i
          val k = findFirstNonCol 2
        in
          if k >= n then
            let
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
              (* Euler bound: F <= 2*n - 5, so 3*F < 6*n half-edges always suffices. *)
              val maxHe = 6 * n
              val origin = Array.array (maxHe, ~1)
              val twin = Array.array (maxHe, ~1)
              val heCount = ref 0
              val hullNext = Array.array (n, ~1)
              val hullPrev = Array.array (n, ~1)
              val hullHe = Array.array (n, ~1)

              fun nextE e =
                let val r = e mod 3
                in if r = 2 then e - 2 else e + 1 end

              fun prevE e =
                let val r = e mod 3
                in if r = 0 then e + 2 else e - 1 end

              fun link (e1, e2) =
                (Array.update (twin, e1, e2);
                 if e2 >= 0 then Array.update (twin, e2, e1) else ())

              fun addTri (a, b, c) =
                let val e0 = !heCount
                in
                  heCount := e0 + 3;
                  Array.update (origin, e0, a);
                  Array.update (origin, e0 + 1, b);
                  Array.update (origin, e0 + 2, c);
                  Array.update (twin, e0, ~1);
                  Array.update (twin, e0 + 1, ~1);
                  Array.update (twin, e0 + 2, ~1);
                  e0
                end

              val flipStack = ref ([] : int list)

              fun legalizeAll () =
                case !flipStack of
                  [] => ()
                | a :: rest =>
                    let
                      val () = flipStack := rest
                      val b = Array.sub (twin, a)
                    in
                      if b < 0 then legalizeAll ()
                      else
                        let
                          val aNext = nextE a
                          val aPrev = prevE a
                          val bNext = nextE b
                          val bPrev = prevE b
                          val pa = Array.sub (origin, a)
                          val pb = Array.sub (origin, b)
                          val pc = Array.sub (origin, aPrev)
                          val pd = Array.sub (origin, bPrev)
                        in
                          if incircle (pAt pa, pAt pb, pAt pc, pAt pd) > 0.0 then
                            let
                              val tAn = Array.sub (twin, aNext)
                              val tAp = Array.sub (twin, aPrev)
                              val tBn = Array.sub (twin, bNext)
                              val tBp = Array.sub (twin, bPrev)
                            in
                              Array.update (origin, a, pd);
                              Array.update (origin, aNext, pc);
                              Array.update (origin, aPrev, pa);
                              Array.update (origin, b, pc);
                              Array.update (origin, bNext, pd);
                              Array.update (origin, bPrev, pb);
                              Array.update (twin, a, b);
                              Array.update (twin, b, a);
                              link (aNext, tAp);
                              link (aPrev, tBn);
                              link (bNext, tBp);
                              link (bPrev, tAn);
                              if tAp < 0 then Array.update (hullHe, pc, aNext) else ();
                              if tBn < 0 then Array.update (hullHe, pa, aPrev) else ();
                              if tBp < 0 then Array.update (hullHe, pd, bNext) else ();
                              if tAn < 0 then Array.update (hullHe, pb, bPrev) else ();
                              flipStack := aPrev :: bNext :: !flipStack;
                              legalizeAll ()
                            end
                          else legalizeAll ()
                        end
                    end

              (* Build initial CCW fan from collinear prefix order[0..k-1] and first off-line point order[k]. *)
              val vk = Vector.sub (orderArr, k)
              val () =
                if orient2d (p0, p1, pAt vk) > 0.0 then
                  let
                    fun initPos (j, prevSpoke) =
                      if j >= k - 1 then
                        let val lastU = Vector.sub (orderArr, k - 1)
                        in
                          Array.update (hullNext, lastU, vk);
                          Array.update (hullPrev, vk, lastU);
                          Array.update (hullHe, lastU, prevSpoke)
                        end
                      else
                        let
                          val u = Vector.sub (orderArr, j)
                          val v = Vector.sub (orderArr, j + 1)
                          val e0 = addTri (u, v, vk)
                        in
                          Array.update (hullNext, u, v);
                          Array.update (hullPrev, v, u);
                          Array.update (hullHe, u, e0);
                          if prevSpoke >= 0 then link (e0 + 2, prevSpoke)
                          else
                            (Array.update (hullNext, vk, u);
                             Array.update (hullPrev, u, vk);
                             Array.update (hullHe, vk, e0 + 2));
                          initPos (j + 1, e0 + 1)
                        end
                  in
                    initPos (0, ~1)
                  end
                else
                  let
                    fun initNeg (j, prevSpoke) =
                      if j >= k - 1 then
                        let val lastV = Vector.sub (orderArr, k - 1)
                        in
                          Array.update (hullNext, vk, lastV);
                          Array.update (hullPrev, lastV, vk);
                          Array.update (hullHe, vk, prevSpoke)
                        end
                      else
                        let
                          val u = Vector.sub (orderArr, j)
                          val v = Vector.sub (orderArr, j + 1)
                          val e0 = addTri (v, u, vk)
                        in
                          Array.update (hullNext, v, u);
                          Array.update (hullPrev, u, v);
                          Array.update (hullHe, v, e0);
                          if prevSpoke >= 0 then link (e0 + 1, prevSpoke)
                          else
                            (Array.update (hullNext, u, vk);
                             Array.update (hullPrev, vk, u);
                             Array.update (hullHe, u, e0 + 1));
                          initNeg (j + 1, e0 + 2)
                        end
                  in
                    initNeg (0, ~1)
                  end

              (* Incrementally insert remaining lex-sorted points and legalize via half-edge flips. *)
              fun insertLoop idx =
                if idx >= n then ()
                else
                  let
                    val p = Vector.sub (orderArr, idx)
                    val pt = pAt p
                    val prevV = Vector.sub (orderArr, idx - 1)
                    fun walkBack u =
                      let val pu = Array.sub (hullPrev, u)
                      in
                        if orient2d (pAt pu, pAt u, pt) < 0.0 then walkBack pu else u
                      end
                    val startU =
                      if orient2d (pAt prevV, pAt (Array.sub (hullNext, prevV)), pt) < 0.0 then
                        walkBack prevV
                      else
                        walkBack (Array.sub (hullPrev, prevV))
                    fun addFan (u, firstLeft, prevRight) =
                      let val v = Array.sub (hullNext, u)
                      in
                        if orient2d (pAt u, pAt v, pt) < 0.0 then
                          let
                            val oldHe = Array.sub (hullHe, u)
                            val e0 = addTri (v, u, p)
                            val () = link (e0, oldHe)
                            val fl =
                              if prevRight >= 0 then (link (e0 + 1, prevRight); firstLeft)
                              else e0 + 1
                          in
                            flipStack := e0 :: !flipStack;
                            addFan (v, fl, e0 + 2)
                          end
                        else (u, firstLeft, prevRight)
                      end
                    val (endU, firstLeftHe, lastRightHe) = addFan (startU, ~1, ~1)
                  in
                    Array.update (hullNext, startU, p);
                    Array.update (hullPrev, p, startU);
                    Array.update (hullHe, startU, firstLeftHe);
                    Array.update (hullNext, p, endU);
                    Array.update (hullPrev, endU, p);
                    Array.update (hullHe, p, lastRightHe);
                    legalizeAll ();
                    insertLoop (idx + 1)
                  end

              val () = insertLoop (k + 1)
              val numHe = !heCount
              val numTris = numHe div 3
              val triangles = Vector.tabulate (numTris, fn t =>
                (Array.sub (origin, 3 * t),
                 Array.sub (origin, 3 * t + 1),
                 Array.sub (origin, 3 * t + 2)))
              fun collectEdges (e, acc) =
                if e >= numHe then acc
                else if Array.sub (twin, e) < e then
                  let
                    val u = Array.sub (origin, e)
                    val v = Array.sub (origin, nextE e)
                  in
                    collectEdges (e + 1, (Int.min (u, v), Int.max (u, v)) :: acc)
                  end
                else collectEdges (e + 1, acc)
              val uniqueEdges = mergeSort (fn ((a1, b1), (a2, b2)) =>
                case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord)
                (collectEdges (0, []))
            in
              {points = pts,
               triangles = triangles,
               edges = Vector.fromList uniqueEdges}
            end
        end
    end

  (* ---- Polygon signed area, clipping & half-plane clipping ---- *)

  fun polygonSignedArea (pts : Geom2d.point list) : real =
    case pts of
      p0 :: p1 :: p2 :: rest =>
        let
          fun go (_, [], acc, absAcc) = (acc, absAcc)
            | go (a, b :: bs, acc, absAcc) =
                let val o2 = orient2d (p0, a, b)
                in go (b, bs, acc + o2, absAcc + Real.abs o2) end
          val (sum, absSum) = go (p1, p2 :: rest, 0.0, 0.0)
        in
          if Real.isFinite absSum andalso (Real.== (absSum, 0.0) orelse Real.abs sum > 1.0e~12 * absSum) then
            0.5 * sum
          else
            let
              val x0 = realToDyadic (#x p0)
              val y0 = realToDyadic (#y p0)
              fun goExact (_, [], acc) = acc
                | goExact (a, b :: bs, acc) =
                    let
                      val ax = dSub (realToDyadic (#x a), x0)
                      val ay = dSub (realToDyadic (#y a), y0)
                      val bx = dSub (realToDyadic (#x b), x0)
                      val by = dSub (realToDyadic (#y b), y0)
                    in
                      goExact (b, bs, dAdd (acc, dSub (dMul (ax, by), dMul (ay, bx))))
                    end
              val (m, e) = goExact (p1, p2 :: rest, (zeroI, 0))
            in
              dyadicToReal (m, e - 1)
            end
        end
    | _ => 0.0

  fun clipPolygonHalfPlane (poly : Geom2d.point list,
                            inside : Geom2d.point -> bool,
                            intersect : Geom2d.point * Geom2d.point -> Geom2d.point) : Geom2d.point list =
    case poly of
      [] => []
    | _ =>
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
          fun loop (_, _, [], acc) = List.rev acc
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
    if not (isFiniteBox rawBox) orelse #minX rawBox > #maxX rawBox orelse #minY rawBox > #maxY rawBox
       orelse not (Vector.all Geom2d.isFinitePoint polyVec) then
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
            if List.length clean < 3 orelse Real.== (polygonSignedArea clean, 0.0) then Vector.fromList []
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
      val s = Real.max (Real.max (Real.abs bx, Real.abs by), Real.max (Real.abs cx, Real.abs cy))
    in
      if not (Real.isFinite s) orelse Real.== (s, 0.0) then a
      else
        let
          val sbx = bx / s
          val sby = by / s
          val scx = cx / s
          val scy = cy / s
          val d = 2.0 * (sbx * scy - sby * scx)
        in
          if Real.abs d < 1.0e~30 then
            Geom2d.pt (ax + (bx + cx) / 3.0, ay + (by + cy) / 3.0)
          else
            let
              val b2 = sbx * sbx + sby * sby
              val c2 = scx * scx + scy * scy
              val ux = s * ((scy * b2 - sby * c2) / d)
              val uy = s * ((sbx * c2 - scx * b2) / d)
            in
              Geom2d.pt (ax + ux, ay + uy)
            end
        end
    end

  fun clipSegBox (b : Geom2d.box, p0 : Geom2d.point, p1 : Geom2d.point) : (Geom2d.point * Geom2d.point) option =
    if samePt (p0, p1) then NONE
    else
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
            else
              let
                val q0 = Geom2d.lerpPt t0 (p0, p1)
                val q1 = Geom2d.lerpPt t1 (p0, p1)
              in
                if samePt (q0, q1) then NONE else SOME (q0, q1)
              end
      end

  fun clipParamLineBox (b : Geom2d.box, origin : Geom2d.point, dir : Geom2d.vec, tMin0 : real, tMax0 : real)
      : (Geom2d.point * Geom2d.point) option =
    let
      val dx = #dx dir
      val dy = #dy dir
    in
      if Real.== (dx, 0.0) andalso Real.== (dy, 0.0) then NONE
      else
        let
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
            case clipTest (~dx, #x origin - #minX b, tMin0, tMax0) of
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
              if not (Real.isFinite t0 andalso Real.isFinite t1) orelse t1 - t0 <= 1.0e~12 then NONE
              else
                let
                  val q0 = Geom2d.addVec (origin, Geom2d.scaleVec (t0, dir))
                  val q1 = Geom2d.addVec (origin, Geom2d.scaleVec (t1, dir))
                in
                  if samePt (q0, q1) then NONE else SOME (q0, q1)
                end
        end
    end

  fun clipRayBox (b : Geom2d.box, origin : Geom2d.point, dir : Geom2d.vec) =
    clipParamLineBox (b, origin, dir, 0.0, Real.posInf)

  fun clipLineBox (b : Geom2d.box, origin : Geom2d.point, dir : Geom2d.vec) =
    clipParamLineBox (b, origin, dir, Real.negInf, Real.posInf)

  fun clipPolyBisector (poly : Geom2d.point list, site : Geom2d.point, other : Geom2d.point) : Geom2d.point list =
    let
      val mx = 0.5 * #x site + 0.5 * #x other
      val my = 0.5 * #y site + 0.5 * #y other
      val nx = #x other - #x site
      val ny = #y other - #y site
      (* Inside iff dot(p - mid, other - site) <= 0. *)
      fun signedVal (p : Geom2d.point) = (#x p - mx) * nx + (#y p - my) * ny
      fun inside p = signedVal p <= 0.0
      fun intersect (a, b) =
        let
          val va = signedVal a
          val vb = signedVal b
          val denom = va - vb
          val t = if Real.abs denom < 1.0e~300 then 0.5 else va / denom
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
        in
          if #maxX bounds <= #minX bounds orelse #maxY bounds <= #minY bounds then
            {cells = Vector.tabulate (n, fn _ => Vector.fromList []), edges = Vector.fromList []}
          else
            let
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
                            val mid = Geom2d.pt (0.5 * #x pu + 0.5 * #x pv, 0.5 * #y pu + 0.5 * #y pv)
                            val dir = Geom2d.normalize (Geom2d.vec (#y pu - #y pv, #x pv - #x pu))
                          in
                            case clipLineBox (bounds, mid, dir) of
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
    end

  (* ---- Polygon offsetting ---- *)

  fun offsetPolygon (dist : real, polyVec : Geom2d.point vector) : Geom2d.point vector =
    if not (Real.isFinite dist) orelse not (Vector.all Geom2d.isFinitePoint polyVec) then
      Vector.fromList []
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
          in
            if Real.== (area, 0.0) then Vector.fromList []
            else
              let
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
                  in
                    Geom2d.normalize (Geom2d.vec (dy, ~dx))
                  end

                val inEnd = Array.array (n, Geom2d.origin)
                val outStart = Array.array (n, Geom2d.origin)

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
                            let val q = Geom2d.addVec (p, miterVec)
                            in
                              Array.update (inEnd, i, q);
                              Array.update (outStart, i, q);
                              buildVert (i + 1, q :: acc)
                            end
                          else
                            let
                              val p1 = Geom2d.addVec (p, Geom2d.scaleVec (signedD, n1))
                              val p2 = Geom2d.addVec (p, Geom2d.scaleVec (signedD, n2))
                            in
                              Array.update (inEnd, i, p1);
                              Array.update (outStart, i, p2);
                              buildVert (i + 1, p2 :: p1 :: acc)
                            end
                        end
                      else
                        (* Sharp spike: bevel cleanly. *)
                        let
                          val p1 = Geom2d.addVec (p, Geom2d.scaleVec (signedD, n1))
                          val p2 = Geom2d.addVec (p, Geom2d.scaleVec (signedD, n2))
                        in
                          Array.update (inEnd, i, p1);
                          Array.update (outStart, i, p2);
                          buildVert (i + 1, p2 :: p1 :: acc)
                        end
                    end
                val outPts = dedupPolyAdj (buildVert (0, []))
                fun anyEdgeForward i =
                  if i >= n then false
                  else
                    let
                      val a = Vector.sub (arr, i)
                      val b = Vector.sub (arr, (i + 1) mod n)
                      val ex = #x b - #x a
                      val ey = #y b - #y a
                      val q0 = Array.sub (outStart, i)
                      val q1 = Array.sub (inEnd, (i + 1) mod n)
                      val dx = #x q1 - #x q0
                      val dy = #y q1 - #y q0
                      val fwd =
                        if Real.abs ex >= Real.abs ey then
                          (ex > 0.0 andalso dx > 0.0) orelse (ex < 0.0 andalso dx < 0.0)
                        else
                          (ey > 0.0 andalso dy > 0.0) orelse (ey < 0.0 andalso dy < 0.0)
                    in
                      fwd orelse anyEdgeForward (i + 1)
                    end
              in
                if List.length outPts < 3 then Vector.fromList []
                else
                  let val outArea = polygonSignedArea outPts
                  in
                    if dist < 0.0
                       andalso (not (anyEdgeForward 0)
                                orelse Real.== (outArea, 0.0)
                                orelse (area > 0.0) <> (outArea > 0.0)) then
                      Vector.fromList []
                    else Vector.fromList outPts
                  end
              end
          end
      end

  (* ---- Ray-shape intersection ---- *)

  fun rayIntersectShape {origin, dir, contours} : Geom2d.point option =
    if not (Geom2d.isFinitePoint origin)
       orelse not (Real.isFinite (#dx dir) andalso Real.isFinite (#dy dir)) then
      NONE
    else
      let
        val u = Geom2d.normalize dir
        val ux = #dx u
        val uy = #dy u
      in
        if Real.== (ux, 0.0) andalso Real.== (uy, 0.0) then NONE
        else
          let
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
                val segLen = Geom2d.norm (Geom2d.vec (sx, sy))
                val denom = ux * sy - uy * sx
                val qx = #x a - ox
                val qy = #y a - oy
              in
                if Real.== (segLen, 0.0) orelse Real.abs denom < 1.0e~14 * segLen then
                  (* Parallel or collinear: check endpoints if collinear. *)
                  if Real.abs (qx * uy - qy * ux) < 1.0e~9 * Real.max (1.0, segLen) then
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
                val a0 = (f0 - f1) + (f2 - f1)
                val b0 = 2.0 * (f1 - f0)
                val c0 = f0
                val sc = Real.max (Real.abs a0, Real.max (Real.abs b0, Real.abs c0))
                fun checkS (s, acc) =
                  if not (Real.isFinite s) orelse s < ~1.0e~11 orelse s > 1.0 + 1.0e~11 then acc
                  else
                    let
                      val sc' = Real.max (0.0, Real.min (1.0, s))
                      val pt = Geom2d.evalSegment (Geom2d.SegQuad (p0, p1, p2), sc')
                    in
                      considerT (rayProj pt, acc)
                    end
              in
                if not (sc > 1.0e~14) then
                  (* Entire quadratic is collinear with ray line: check endpoints. *)
                  if Real.abs f0 < 1.0e~9 then
                    considerT (rayProj p2, considerT (rayProj p0, best))
                  else best
                else
                  let
                    val a = a0 / sc
                    val b = b0 / sc
                    val c = c0 / sc
                  in
                    if Real.abs a < 1.0e~12 then
                      if Real.abs b < 1.0e~12 then best else checkS (~c / b, best)
                    else
                      let val disc = b * b - 4.0 * a * c
                      in
                        if disc < ~1.0e~12 then best
                        else
                          let
                            val sd = Math.sqrt (Real.max (0.0, disc))
                            val q = if b >= 0.0 then ~0.5 * (b + sd) else ~0.5 * (b - sd)
                            val s1 = q / a
                            val s2 = if Real.== (q, 0.0) then 0.0 else c / q
                          in
                            checkS (s2, checkS (s1, best))
                          end
                      end
                  end
              end

            (* Recursive De Casteljau cubic root finder on signed perp distance f(s). *)
            fun hitCubic (p0 : Geom2d.point, p1 : Geom2d.point, p2 : Geom2d.point, p3 : Geom2d.point, depth, best) =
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
                    val t0 = rayProj p0
                    val t1 = rayProj p1
                    val t2 = rayProj p2
                    val t3 = rayProj p3
                    val tMaxSeg = Real.max (Real.max (t0, t1), Real.max (t2, t3))
                    val tMinSeg = Real.min (Real.min (t0, t1), Real.min (t2, t3))
                    val prunedByBest =
                      case best of
                        NONE => false
                      | SOME (bt, _) => tMinSeg >= bt
                  in
                    if tMaxSeg <= tMin orelse prunedByBest then best
                    else
                      let
                        val minX = Real.min (Real.min (#x p0, #x p1), Real.min (#x p2, #x p3))
                        val maxX = Real.max (Real.max (#x p0, #x p1), Real.max (#x p2, #x p3))
                        val minY = Real.min (Real.min (#y p0, #y p1), Real.min (#y p2, #y p3))
                        val maxY = Real.max (Real.max (#y p0, #y p1), Real.max (#y p2, #y p3))
                        val span = (maxX - minX) + (maxY - minY)
                      in
                        if depth >= 44 orelse span < 1.0e~10 then
                          let
                            val q0 = Geom2d.lerpPt 0.5 (p0, p1)
                            val q1 = Geom2d.lerpPt 0.5 (p1, p2)
                            val q2 = Geom2d.lerpPt 0.5 (p2, p3)
                            val r0 = Geom2d.lerpPt 0.5 (q0, q1)
                            val r1 = Geom2d.lerpPt 0.5 (q1, q2)
                            val mid = Geom2d.lerpPt 0.5 (r0, r1)
                          in
                            if Real.abs (perpSigned mid) <= 1.0e~7 * Real.max (1.0, span) then
                              considerT (rayProj mid, best)
                            else best
                          end
                        else
                          let
                            val q0 = Geom2d.lerpPt 0.5 (p0, p1)
                            val q1 = Geom2d.lerpPt 0.5 (p1, p2)
                            val q2 = Geom2d.lerpPt 0.5 (p2, p3)
                            val r0 = Geom2d.lerpPt 0.5 (q0, q1)
                            val r1 = Geom2d.lerpPt 0.5 (q1, q2)
                            val s = Geom2d.lerpPt 0.5 (r0, r1)
                            val b1Res = hitCubic (p0, q0, r0, s, depth + 1, best)
                          in
                            hitCubic (s, r1, q2, p3, depth + 1, b1Res)
                          end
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
                    val lNorm = Geom2d.norm (Geom2d.vec (ldx, ldy))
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
                      if not (Real.isFinite t) orelse t <= tMin then acc
                      else
                        let
                          val th = Math.atan2 (ly + t * ldy, lx + t * ldx)
                        in
                          if angleInSweep th then considerT (t, acc) else acc
                        end
                  in
                    if not (Real.isFinite lNorm) orelse Real.== (lNorm, 0.0) then best
                    else
                      let
                        val ndx = ldx / lNorm
                        val ndy = ldy / lNorm
                        val bHalf = lx * ndx + ly * ndy
                        val cc = lx * lx + ly * ly - 1.0
                        val disc = bHalf * bHalf - cc
                      in
                        if not (Real.isFinite disc) orelse disc < ~1.0e~12 then best
                        else
                          let
                            val sd = Math.sqrt (Real.max (0.0, disc))
                            val s1 = ~bHalf - sd
                            val s2 = ~bHalf + sd
                          in
                            tryT (s2 / lNorm, tryT (s1 / lNorm, best))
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
      val nodeListRev = ref (List.rev (List.tabulate (termCount, fn i => Vector.sub (terminals, i))))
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
                val () = nodeListRev := List.revAppend (pts, !nodeListRev)
              in
                if Vector.all Geom2d.isFinitePoint poly then
                  let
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
                else ()
              end
            else if m > 0 then
              nodeListRev := List.revAppend (List.tabulate (m, fn j => Vector.sub (poly, j)), !nodeListRev)
            else ();
            addObstacles (i + 1)
          end
      val () = addObstacles 0

      val nodes = Vector.fromList (List.rev (!nodeListRev))
      val n = Vector.length nodes
      val obsList = List.rev (!obsData)

      fun pointStrictlyInsideObs (p : Geom2d.point, q : Geom2d.point, mid : Geom2d.point,
                                  obsEdges : (Geom2d.point * Geom2d.point) list) : bool =
        let
          val onEdge = List.exists (fn (a, b) =>
            Real.== (orient2d (a, b, p), 0.0)
            andalso Real.== (orient2d (a, b, q), 0.0)
            andalso #x mid >= Real.min (#x a, #x b) andalso #x mid <= Real.max (#x a, #x b)
            andalso #y mid >= Real.min (#y a, #y b) andalso #y mid <= Real.max (#y a, #y b)) obsEdges
        in
          if onEdge then false
          else Geom2d.windingNumber (mid, obsEdges) <> 0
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
          val useX = Real.abs dx >= Real.abs dy
          val span = if useX then dx else dy
          fun step ((a, b), ts) =
            if not (Real.== (orient2d (p, q, a), 0.0)) andalso not (Real.== (orient2d (p, q, b), 0.0)) then ts
            else
              let
                fun addT (pt : Geom2d.point, l) =
                  if Real.== (orient2d (p, q, pt), 0.0) andalso not (Real.== (span, 0.0)) then
                    let
                      val t = if useX then (#x pt - #x p) / dx else (#y pt - #y p) / dy
                    in
                      if t > 1.0e~9 andalso t < 1.0 - 1.0e~9 then t :: l else l
                    end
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
                          val blocked = List.exists (fn ob => pointStrictlyInsideObs (p, q, mid, #edges ob)) relevantObs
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
    if not (Geom2d.isFinitePoint start andalso Geom2d.isFinitePoint goal)
       orelse not (Vector.all (fn (l, r) => Geom2d.isFinitePoint l andalso Geom2d.isFinitePoint r) corridor) then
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
        if not (Real.isFinite desired andalso Real.isFinite weight) then
          Geom2dError.fail (Geom2dError.NonFiniteInput,
            "vpscSolve: variable desired position and weight must be finite")
        else if weight <= 0.0 then
          Geom2dError.fail (Geom2dError.InvalidInput,
            "vpscSolve: variable weight must be strictly positive")
        else ()) vars

      (* Validate constraints & build Kahn topological order to detect cycles/infeasibility. *)
      val outAdj = Array.array (n, [] : (int * real) list)
      val inDeg = Array.array (n, 0)
      val validConstraints = ref ([] : {id : int, left : int, right : int, gap : real} list)
      val cidRef = ref 0
      val () = List.app (fn {left, right, gap} =>
        if left < 0 orelse left >= n orelse right < 0 orelse right >= n then
          Geom2dError.fail (Geom2dError.InvalidInput,
            "vpscSolve: constraint variable index out of range")
        else if not (Real.isFinite gap) then
          Geom2dError.fail (Geom2dError.NonFiniteInput,
            "vpscSolve: constraint gap must be finite")
        else if left = right then
          if gap > 0.0 then
            Geom2dError.fail (Geom2dError.InvalidInput,
              "vpscSolve: infeasible positive self-separation constraint")
          else ()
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
          val () =
            if List.length topoOrder < n then
              Geom2dError.fail (Geom2dError.InvalidInput,
                "vpscSolve: separation constraints contain a cycle")
            else ()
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
                    val baseU = Array.sub (offset, bu)
                    val baseV = Array.sub (offset, bv)
                  in
                    Array.update (blockVars, oldB, []);
                    List.app (fn x =>
                      (Array.update (blockOf, x, bu);
                       Array.update (offset, x, Array.sub (offset, x) - baseU))) compU;
                    Array.update (blockVars, bu, compU);
                    recomputeBlockPos bu;
                    List.app (fn x =>
                      (Array.update (blockOf, x, bv);
                       Array.update (offset, x, Array.sub (offset, x) - baseV))) compV;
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

              (* Scale-relative tolerances so both tiny-gap and large-weight instances converge cleanly. *)
              val posScale =
                let
                  val maxD = Vector.foldl (fn ({desired, ...}, acc) => Real.max (acc, Real.abs desired)) 0.0 vars
                  val maxG = Vector.foldl (fn ({gap, ...}, acc) => Real.max (acc, Real.abs gap)) 0.0 cs
                in
                  Real.max (maxD, maxG)
                end
              val violEps = if posScale > 0.0 then 1.0e~12 * posScale else 1.0e~12
              val maxW = Vector.foldl (fn ({weight, ...}, acc) => Real.max (acc, weight)) 0.0 vars
              val lmScale = maxW * Real.max (posScale, 1.0e~30)
              val lmEps = if Real.isFinite lmScale andalso lmScale > 0.0 then 1.0e~10 * lmScale else 1.0e~9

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
                                if (posOf left + gap) - posOf right > violEps then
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
                    if viol > violEps andalso vCid >= 0 then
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
                        if minLm < ~lmEps andalso splitCid >= 0 then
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

  (* ---- Types for planar polygons, intersections, simplification, and bounding shapes ---- *)

  type polygon_with_holes = {
    exterior : Geom2d.point vector,
    holes : Geom2d.point vector vector
  }

  datatype pip_result = Inside | Boundary | Outside

  type segment = Geom2d.point * Geom2d.point

  type seg_intersection = {
    point : Geom2d.point,
    segA : int,
    segB : int,
    proper : bool
  }

  (* ---- Exact point-on-segment and point-in-polygon with holes ---- *)

  fun pointOnSeg (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point) : bool =
    if not (Geom2d.isFinitePoint p andalso Geom2d.isFinitePoint a andalso Geom2d.isFinitePoint b) then
      false
    else if samePt (p, a) orelse samePt (p, b) then true
    else
      #x p >= Real.min (#x a, #x b) andalso #x p <= Real.max (#x a, #x b)
      andalso #y p >= Real.min (#y a, #y b) andalso #y p <= Real.max (#y a, #y b)
      andalso Real.== (orient2d (a, b, p), 0.0)

  fun ringPip (ring : Geom2d.point vector, q : Geom2d.point) : pip_result =
    let
      val n = Vector.length ring
    in
      if n = 0 orelse not (Geom2d.isFinitePoint q) then Outside
      else if n = 1 then
        if samePt (q, Vector.sub (ring, 0)) then Boundary else Outside
      else if n = 2 then
        if pointOnSeg (q, Vector.sub (ring, 0), Vector.sub (ring, 1)) then Boundary else Outside
      else
        let
          val qy = #y q
          fun loop (i, wn) =
            if i >= n then
              if wn <> 0 then Inside else Outside
            else
              let
                val a = Vector.sub (ring, i)
                val b = Vector.sub (ring, (i + 1) mod n)
              in
                if not (Geom2d.isFinitePoint a andalso Geom2d.isFinitePoint b) then
                  loop (i + 1, wn)
                else if pointOnSeg (q, a, b) then Boundary
                else if #y a <= qy then
                  if #y b > qy andalso orient2d (a, b, q) > 0.0 then
                    loop (i + 1, wn + 1)
                  else loop (i + 1, wn)
                else
                  if #y b <= qy andalso orient2d (a, b, q) < 0.0 then
                    loop (i + 1, wn - 1)
                  else loop (i + 1, wn)
              end
        in
          loop (0, 0)
        end
    end

  fun pointInPolygonWithHoles ({exterior, holes} : polygon_with_holes, q : Geom2d.point) : pip_result =
    case ringPip (exterior, q) of
      Outside => Outside
    | Boundary => Boundary
    | Inside =>
        let
          val nh = Vector.length holes
          fun checkHoles i =
            if i >= nh then Inside
            else
              case ringPip (Vector.sub (holes, i), q) of
                Boundary => Boundary
              | Inside => Outside
              | Outside => checkHoles (i + 1)
        in
          checkHoles 0
        end

  (* ---- Polyline simplification (Douglas-Peucker & Visvalingam-Whyatt) ---- *)

  fun pointToSegDist (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point) : real =
    let
      val dx = #x b - #x a
      val dy = #y b - #y a
    in
      if Real.== (dx, 0.0) andalso Real.== (dy, 0.0) then Geom2d.dist (p, a)
      else
        let
          val hi = Real.max (Real.abs dx, Real.abs dy)
        in
          if not (Real.isFinite hi) orelse Real.== (hi, 0.0) then Geom2d.dist (p, a)
          else
            let
              val sdx = dx / hi
              val sdy = dy / hi
              val sLenSq = sdx * sdx + sdy * sdy
              val tRaw = (((#x p - #x a) / hi) * sdx + ((#y p - #y a) / hi) * sdy) / sLenSq
              val t = if tRaw <= 0.0 then 0.0 else if tRaw >= 1.0 then 1.0 else tRaw
            in
              Geom2d.dist (p, Geom2d.pt (#x a + t * dx, #y a + t * dy))
            end
        end
    end

  fun simplifyDouglasPeucker (tol : real, pts : Geom2d.point vector) : Geom2d.point vector =
    if not (Real.isFinite tol) then
      Geom2dError.fail (Geom2dError.NonFiniteInput,
        "simplifyDouglasPeucker: tolerance must be finite")
    else if tol < 0.0 then
      Geom2dError.fail (Geom2dError.InvalidInput,
        "simplifyDouglasPeucker: tolerance must be non-negative")
    else
      let
        val n = Vector.length pts
      in
        if n <= 2 then pts
        else
          let
            val tolSq = tol * tol
            val useSq = Real.isFinite tolSq andalso (Real.== (tol, 0.0) orelse tolSq > 0.0)
            val keep = Array.array (n, false)
            val () = Array.update (keep, 0, true)
            val () = Array.update (keep, n - 1, true)
            fun work [] = ()
              | work ((lo, hi) :: rest) =
                  if hi - lo <= 1 then work rest
                  else
                    let
                      val a = Vector.sub (pts, lo)
                      val b = Vector.sub (pts, hi)
                      fun scanSq (i, bestIdx, bestDSq) =
                        if i >= hi then (bestIdx, bestDSq)
                        else
                          let val dSq = Geom2d.pointToSegDistSq (Vector.sub (pts, i), a, b)
                          in
                            if not (Real.isFinite dSq) then (i, Real.posInf)
                            else if dSq > bestDSq then scanSq (i + 1, i, dSq)
                            else scanSq (i + 1, bestIdx, bestDSq)
                          end
                      fun scanDist (i, bestIdx, bestD) =
                        if i >= hi then (bestIdx, bestD)
                        else
                          let val d = pointToSegDist (Vector.sub (pts, i), a, b)
                          in
                            if d > bestD then scanDist (i + 1, i, d)
                            else scanDist (i + 1, bestIdx, bestD)
                          end
                      val splitIdx =
                        if useSq then
                          let val (bi, bDSq) = scanSq (lo + 1, ~1, ~1.0)
                          in
                            if not (Real.isFinite bDSq) then
                              let val (bi2, bD2) = scanDist (lo + 1, ~1, ~1.0)
                              in if bi2 >= 0 andalso bD2 > tol then bi2 else ~1 end
                            else if bi >= 0 andalso bDSq > tolSq then bi
                            else ~1
                          end
                        else
                          let val (bi, bD) = scanDist (lo + 1, ~1, ~1.0)
                          in if bi >= 0 andalso bD > tol then bi else ~1 end
                    in
                      if splitIdx >= 0 then
                        (Array.update (keep, splitIdx, true);
                         work ((lo, splitIdx) :: (splitIdx, hi) :: rest))
                      else work rest
                    end
            val () = work [(0, n - 1)]
            fun collect (i, acc) =
              if i < 0 then Vector.fromList acc
              else if Array.sub (keep, i) then collect (i - 1, Vector.sub (pts, i) :: acc)
              else collect (i - 1, acc)
          in
            collect (n - 1, [])
          end
      end

  fun simplifyVisvalingam (minArea : real, pts : Geom2d.point vector) : Geom2d.point vector =
    if not (Real.isFinite minArea) then
      Geom2dError.fail (Geom2dError.NonFiniteInput,
        "simplifyVisvalingam: minArea must be finite")
    else if minArea < 0.0 then
      Geom2dError.fail (Geom2dError.InvalidInput,
        "simplifyVisvalingam: minArea must be non-negative")
    else
      let
        val n = Vector.length pts
      in
        if n <= 2 then pts
        else
          let
            val prev = Array.tabulate (n, fn i => i - 1)
            val next = Array.tabulate (n, fn i => if i + 1 < n then i + 1 else ~1)
            val alive = Array.array (n, true)
            val version = Array.array (n, 0)

            fun triArea i =
              let
                val p = Array.sub (prev, i)
                val q = Array.sub (next, i)
              in
                if p < 0 orelse q < 0 then 0.0
                else
                  0.5 * Real.abs (orient2d (Vector.sub (pts, p), Vector.sub (pts, i), Vector.sub (pts, q)))
              end

            (* Binary min-heap storing (area, ver, idx). *)
            val hCap = ref (Int.max (16, 4 * n))
            val hArea = ref (Array.array (!hCap, 0.0))
            val hVer = ref (Array.array (!hCap, 0))
            val hIdx = ref (Array.array (!hCap, 0))
            val hSize = ref 0

            fun ensureCap () =
              if !hSize < !hCap then ()
              else
                let
                  val oldCap = !hCap
                  val newCap = oldCap * 2
                  val na = Array.array (newCap, 0.0)
                  val nv = Array.array (newCap, 0)
                  val ni = Array.array (newCap, 0)
                  fun cp j =
                    if j >= oldCap then ()
                    else
                      (Array.update (na, j, Array.sub (!hArea, j));
                       Array.update (nv, j, Array.sub (!hVer, j));
                       Array.update (ni, j, Array.sub (!hIdx, j));
                       cp (j + 1))
                in
                  cp 0;
                  hCap := newCap;
                  hArea := na;
                  hVer := nv;
                  hIdx := ni
                end

            fun heapSwap (i, j) =
              let
                val a = Array.sub (!hArea, i)
                val v = Array.sub (!hVer, i)
                val idx = Array.sub (!hIdx, i)
              in
                Array.update (!hArea, i, Array.sub (!hArea, j));
                Array.update (!hVer, i, Array.sub (!hVer, j));
                Array.update (!hIdx, i, Array.sub (!hIdx, j));
                Array.update (!hArea, j, a);
                Array.update (!hVer, j, v);
                Array.update (!hIdx, j, idx)
              end

            fun siftUp i =
              if i <= 0 then ()
              else
                let val p = (i - 1) div 2
                in
                  if Array.sub (!hArea, i) < Array.sub (!hArea, p) then
                    (heapSwap (i, p); siftUp p)
                  else ()
                end

            fun siftDown i =
              let
                val sz = !hSize
                val l = 2 * i + 1
                val r = l + 1
                val sm1 =
                  if l < sz andalso Array.sub (!hArea, l) < Array.sub (!hArea, i) then l else i
                val sm =
                  if r < sz andalso Array.sub (!hArea, r) < Array.sub (!hArea, sm1) then r else sm1
              in
                if sm <> i then (heapSwap (i, sm); siftDown sm) else ()
              end

            fun push (a, idx) =
              let
                val () = ensureCap ()
                val v = Array.sub (version, idx) + 1
                val pos = !hSize
              in
                Array.update (version, idx, v);
                Array.update (!hArea, pos, a);
                Array.update (!hVer, pos, v);
                Array.update (!hIdx, pos, idx);
                hSize := pos + 1;
                siftUp pos
              end

            fun initPush i =
              if i >= n - 1 then ()
              else (push (triArea i, i); initPush (i + 1))
            val () = initPush 1

            val maxAreaSeen = ref 0.0
            val remaining = ref n

            fun popLoop () =
              if !hSize = 0 orelse !remaining <= 2 then ()
              else
                let
                  val a = Array.sub (!hArea, 0)
                  val v = Array.sub (!hVer, 0)
                  val idx = Array.sub (!hIdx, 0)
                  val last = !hSize - 1
                in
                  hSize := last;
                  if last > 0 then (heapSwap (0, last); siftDown 0) else ();
                  if not (Array.sub (alive, idx)) orelse v <> Array.sub (version, idx) then
                    popLoop ()
                  else
                    let
                      val effA = Real.max (a, !maxAreaSeen)
                    in
                      if effA > minArea then ()
                      else
                        let
                          val p = Array.sub (prev, idx)
                          val q = Array.sub (next, idx)
                        in
                          maxAreaSeen := effA;
                          Array.update (alive, idx, false);
                          remaining := !remaining - 1;
                          if p >= 0 then Array.update (next, p, q) else ();
                          if q >= 0 then Array.update (prev, q, p) else ();
                          if p > 0 andalso Array.sub (alive, p) then push (triArea p, p) else ();
                          if q < n - 1 andalso q >= 0 andalso Array.sub (alive, q) then push (triArea q, q) else ();
                          popLoop ()
                        end
                    end
                end

            val () = popLoop ()
            fun collect (i, acc) =
              if i < 0 then Vector.fromList acc
              else if Array.sub (alive, i) then collect (i - 1, Vector.sub (pts, i) :: acc)
              else collect (i - 1, acc)
          in
            collect (n - 1, [])
          end
      end

  (* ---- Welzl minimum bounding circle (deterministic) ---- *)

  fun minBoundingCircle (rawPts : Geom2d.point vector) : {center : Geom2d.point, radius : real} option =
    let
      val ptsVec = dedupPointsKeepFirst rawPts
      val n = Vector.length ptsVec
    in
      if n = 0 then NONE
      else if n = 1 then SOME {center = Vector.sub (ptsVec, 0), radius = 0.0}
      else
        let
          val arr = Array.tabulate (n, fn i => Vector.sub (ptsVec, i))
          val st : Word32.word ref = ref 0wx9E3779B9
          fun shuffle i =
            if i <= 0 then ()
            else
              let
                val s = Word32.+ (Word32.* (!st, 0wx1664525), 0wx3C6EF35F)
                val () = st := s
                val j = Word32.toInt (Word32.mod (Word32.>> (s, 0w8), Word32.fromInt (i + 1)))
                val tmp = Array.sub (arr, i)
              in
                Array.update (arr, i, Array.sub (arr, j));
                Array.update (arr, j, tmp);
                shuffle (i - 1)
              end
          val () = shuffle (n - 1)

          fun circle1 p = {center = p, radius = 0.0}
          fun circle2 (a : Geom2d.point, b : Geom2d.point) =
            let
              val c = Geom2d.pt (0.5 * #x a + 0.5 * #x b, 0.5 * #y a + 0.5 * #y b)
              val r = 0.5 * Geom2d.dist (a, b)
            in
              {center = c, radius = r}
            end
          fun inCircleTol ({center, radius}, p) =
            Geom2d.dist (p, center) <= radius * (1.0 + 1.0e~12)
          fun circle3 (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) =
            let
              val c12 = circle2 (a, b)
              val c23 = circle2 (b, c)
              val c13 = circle2 (a, c)
              val best2 = ref (NONE : {center : Geom2d.point, radius : real} option)
              fun try2 (circ, pt) =
                if inCircleTol (circ, pt) then
                  case !best2 of
                    NONE => best2 := SOME circ
                  | SOME cur => if #radius circ < #radius cur then best2 := SOME circ else ()
                else ()
              val () = (try2 (c12, c); try2 (c23, a); try2 (c13, b))
            in
              case !best2 of
                SOME circ => circ
              | NONE =>
                  let
                    val cc = circumcenter (a, b, c)
                    val r = Real.max (Geom2d.dist (cc, a),
                              Real.max (Geom2d.dist (cc, b), Geom2d.dist (cc, c)))
                  in
                    {center = cc, radius = r}
                  end
            end

          val circ = ref (circle1 (Array.sub (arr, 0)))
          fun loopI i =
            if i >= n then ()
            else
              let val pi = Array.sub (arr, i)
              in
                if not (inCircleTol (!circ, pi)) then
                  (circ := circle1 pi;
                   let
                     fun loopJ j =
                       if j >= i then ()
                       else
                         let val pj = Array.sub (arr, j)
                         in
                           if not (inCircleTol (!circ, pj)) then
                             (circ := circle2 (pi, pj);
                              let
                                fun loopK k =
                                  if k >= j then ()
                                  else
                                    let val pk = Array.sub (arr, k)
                                    in
                                      if not (inCircleTol (!circ, pk)) then
                                        circ := circle3 (pi, pj, pk)
                                      else ();
                                      loopK (k + 1)
                                    end
                              in
                                loopK 0
                              end)
                           else ();
                           loopJ (j + 1)
                         end
                   in
                     loopJ 0
                   end)
                else ();
                loopI (i + 1)
              end
          val () = loopI 1
          val center = #center (!circ)
          val radius = Array.foldl (fn (p, r) => Real.max (r, Geom2d.dist (p, center))) (#radius (!circ)) arr
        in
          SOME {center = center, radius = radius}
        end
    end

  (* ---- Rotating-calipers minimum oriented bounding box ---- *)

  fun minOrientedBox (rawPts : Geom2d.point vector) =
    let
      val hull = convexHull rawPts
      val m = Vector.length hull
    in
      if m = 0 then NONE
      else if m = 1 then
        let val p = Vector.sub (hull, 0)
        in
          SOME {
            corners = Vector.fromList [p, p, p, p],
            center = p,
            width = 0.0,
            height = 0.0,
            angleRad = 0.0,
            area = 0.0
          }
        end
      else if m = 2 then
        let
          val p0 = Vector.sub (hull, 0)
          val p1 = Vector.sub (hull, 1)
          val dx = #x p1 - #x p0
          val dy = #y p1 - #y p0
          val len = Geom2d.dist (p0, p1)
          val ang = Math.atan2 (dy, dx)
          val c = Geom2d.pt (0.5 * #x p0 + 0.5 * #x p1, 0.5 * #y p0 + 0.5 * #y p1)
        in
          SOME {
            corners = Vector.fromList [p0, p1, p1, p0],
            center = c,
            width = len,
            height = 0.0,
            angleRad = ang,
            area = 0.0
          }
        end
      else
        let
          fun proj (idx, ux, uy) =
            let val p = Vector.sub (hull, idx)
            in #x p * ux + #y p * uy end

          fun scanMax (ux, uy) =
            let
              fun go (i, bestI, bestV) =
                if i >= m then bestI
                else
                  let val v = proj (i, ux, uy)
                  in if v > bestV then go (i + 1, i, v) else go (i + 1, bestI, bestV) end
            in
              go (1, 0, proj (0, ux, uy))
            end

          fun advanceMax (j, ux, uy, steps) =
            if steps >= m then j
            else
              let
                val jNext = (j + 1) mod m
                val cur = proj (j, ux, uy)
                val nxt = proj (jNext, ux, uy)
              in
                if nxt >= cur then advanceMax (jNext, ux, uy, steps + 1)
                else j
              end

          fun edgeAxes i =
            let
              val a = Vector.sub (hull, i)
              val b = Vector.sub (hull, (i + 1) mod m)
              val u = Geom2d.normalize (Geom2d.subPt (b, a))
              val ux = if Real.== (#dx u, 0.0) andalso Real.== (#dy u, 0.0) then 1.0 else #dx u
              val uy = #dy u
            in
              (ux, uy, ~uy, ux)
            end

          val (u0x, u0y, v0x, v0y) = edgeAxes 0
          val jMaxU0 = scanMax (u0x, u0y)
          val jMinU0 = scanMax (~u0x, ~u0y)
          val jMaxV0 = scanMax (v0x, v0y)

          fun buildBox (ux, uy, vx, vy, minU, maxU, minV, maxV) =
            let
              val w = Real.max (0.0, maxU - minU)
              val h = Real.max (0.0, maxV - minV)
              val area = w * h
              fun fromUV (pu, pv) = Geom2d.pt (pu * ux + pv * vx, pu * uy + pv * vy)
              val c0 = fromUV (minU, minV)
              val c1 = fromUV (maxU, minV)
              val c2 = fromUV (maxU, maxV)
              val c3 = fromUV (minU, maxV)
              val center = fromUV (0.5 * minU + 0.5 * maxU, 0.5 * minV + 0.5 * maxV)
            in
              {
                corners = Vector.fromList [c0, c1, c2, c3],
                center = center,
                width = w,
                height = h,
                angleRad = Math.atan2 (uy, ux),
                area = area
              }
            end

          val minU0 = proj (jMinU0, u0x, u0y)
          val maxU0 = proj (jMaxU0, u0x, u0y)
          val minV0 = Real.min (proj (0, v0x, v0y), proj (1 mod m, v0x, v0y))
          val maxV0 = proj (jMaxV0, v0x, v0y)
          val best0 = buildBox (u0x, u0y, v0x, v0y, minU0, maxU0, minV0, maxV0)

          fun loop (i, jMaxU, jMinU, jMaxV, best) =
            if i >= m then best
            else
              let
                val (ux, uy, vx, vy) = edgeAxes i
                val jMaxU' = advanceMax (jMaxU, ux, uy, 0)
                val jMinU' = advanceMax (jMinU, ~ux, ~uy, 0)
                val jMaxV' = advanceMax (jMaxV, vx, vy, 0)
                val minU = proj (jMinU', ux, uy)
                val maxU = proj (jMaxU', ux, uy)
                val minV = Real.min (proj (i, vx, vy), proj ((i + 1) mod m, vx, vy))
                val maxV = proj (jMaxV', vx, vy)
                val cand = buildBox (ux, uy, vx, vy, minU, maxU, minV, maxV)
                val best' = if #area cand < #area best then cand else best
              in
                loop (i + 1, jMaxU', jMinU', jMaxV', best')
              end
        in
          SOME (loop (1, jMaxU0, jMinU0, jMaxV0, best0))
        end
    end

  (* ---- Bentley-Ottmann O((n + k) log n) segment-intersection sweep ---- *)

  fun pairSegIntersections (idxA : int, (a0, a1) : segment, idxB : int, (b0, b1) : segment) : seg_intersection list =
    if not (Geom2d.isFinitePoint a0 andalso Geom2d.isFinitePoint a1
            andalso Geom2d.isFinitePoint b0 andalso Geom2d.isFinitePoint b1) then
      []
    else
      let
        val minXa = Real.min (#x a0, #x a1)
        val maxXa = Real.max (#x a0, #x a1)
        val minYa = Real.min (#y a0, #y a1)
        val maxYa = Real.max (#y a0, #y a1)
        val minXb = Real.min (#x b0, #x b1)
        val maxXb = Real.max (#x b0, #x b1)
        val minYb = Real.min (#y b0, #y b1)
        val maxYb = Real.max (#y b0, #y b1)
      in
        if maxXa < minXb orelse maxXb < minXa orelse maxYa < minYb orelse maxYb < minYa then
          []
        else
          let
            val degA = samePt (a0, a1)
            val degB = samePt (b0, b1)
          in
            if degA andalso degB then
              if samePt (a0, b0) then [{point = a0, segA = idxA, segB = idxB, proper = false}] else []
            else if degA then
              if pointOnSeg (a0, b0, b1) then [{point = a0, segA = idxA, segB = idxB, proper = false}] else []
            else if degB then
              if pointOnSeg (b0, a0, a1) then [{point = b0, segA = idxA, segB = idxB, proper = false}] else []
            else
              let
                val o1 = orient2d (a0, a1, b0)
                val o2 = orient2d (a0, a1, b1)
                val o3 = orient2d (b0, b1, a0)
                val o4 = orient2d (b0, b1, a1)
                val opp12 = (o1 > 0.0 andalso o2 < 0.0) orelse (o1 < 0.0 andalso o2 > 0.0)
                val opp34 = (o3 > 0.0 andalso o4 < 0.0) orelse (o3 < 0.0 andalso o4 > 0.0)
              in
                if opp12 andalso opp34 then
                  let
                    val dxA = #x a1 - #x a0
                    val dyA = #y a1 - #y a0
                    val dxB = #x b1 - #x b0
                    val dyB = #y b1 - #y b0
                    val denom = dxA * dyB - dyA * dxB
                    val denomSum = Real.abs (dxA * dyB) + Real.abs (dyA * dxB)
                    val numF = (#x b0 - #x a0) * dyB - (#y b0 - #y a0) * dxB
                    val numSum = Real.abs ((#x b0 - #x a0) * dyB) + Real.abs ((#y b0 - #y a0) * dxB)
                    val (px, py) =
                      if Real.isFinite denomSum andalso Real.isFinite numSum
                         andalso Real.abs denom > 1.0e~3 * denomSum + 1.0e~300
                         andalso (Real.abs numF > 1.0e~3 * numSum orelse Real.== (numSum, 0.0)) then
                        let
                          val t = numF / denom
                          val tc = Real.max (0.0, Real.min (1.0, t))
                        in
                          ((1.0 - tc) * #x a0 + tc * #x a1, (1.0 - tc) * #y a0 + tc * #y a1)
                        end
                      else
                        let
                          val dxa = dSub (realToDyadic (#x a1), realToDyadic (#x a0))
                          val dya = dSub (realToDyadic (#y a1), realToDyadic (#y a0))
                          val dxb = dSub (realToDyadic (#x b1), realToDyadic (#x b0))
                          val dyb = dSub (realToDyadic (#y b1), realToDyadic (#y b0))
                          val den = dSub (dMul (dxa, dyb), dMul (dya, dxb))
                          val num = dSub (dMul (dSub (realToDyadic (#x b0), realToDyadic (#x a0)), dyb),
                                          dMul (dSub (realToDyadic (#y b0), realToDyadic (#y a0)), dxb))
                          val t = Real.max (0.0, Real.min (1.0, dyadicDiv (num, den)))
                        in
                          ((1.0 - t) * #x a0 + t * #x a1, (1.0 - t) * #y a0 + t * #y a1)
                        end
                    val cx = Real.max (Real.max (minXa, minXb), Real.min (Real.min (maxXa, maxXb), px))
                    val cy = Real.max (Real.max (minYa, minYb), Real.min (Real.min (maxYa, maxYb), py))
                  in
                    [{point = Geom2d.pt (cx, cy), segA = idxA, segB = idxB, proper = true}]
                  end
                else if Real.== (o1, 0.0) andalso Real.== (o2, 0.0)
                        andalso Real.== (o3, 0.0) andalso Real.== (o4, 0.0) then
                  let
                    val (al, ar) = if cmpPtLex (a0, a1) <> GREATER then (a0, a1) else (a1, a0)
                    val (bl, br) = if cmpPtLex (b0, b1) <> GREATER then (b0, b1) else (b1, b0)
                    val lo = if cmpPtLex (al, bl) = GREATER then al else bl
                    val hi = if cmpPtLex (ar, br) = LESS then ar else br
                  in
                    case cmpPtLex (lo, hi) of
                      GREATER => []
                    | EQUAL => [{point = lo, segA = idxA, segB = idxB, proper = false}]
                    | LESS => [
                        {point = lo, segA = idxA, segB = idxB, proper = false},
                        {point = hi, segA = idxA, segB = idxB, proper = false}
                      ]
                  end
                else
                  let
                    fun addTouch (cond, pt, acc) =
                      if cond andalso not (List.exists (fn p => samePt (p, pt)) acc) then pt :: acc
                      else acc
                    val pts =
                      addTouch (Real.== (o4, 0.0) andalso pointOnSeg (a1, b0, b1), a1,
                        addTouch (Real.== (o3, 0.0) andalso pointOnSeg (a0, b0, b1), a0,
                          addTouch (Real.== (o2, 0.0) andalso pointOnSeg (b1, a0, a1), b1,
                            addTouch (Real.== (o1, 0.0) andalso pointOnSeg (b0, a0, a1), b0, []))))
                  in
                    List.map (fn p => {point = p, segA = idxA, segB = idxB, proper = false}) pts
                  end
              end
          end
      end

  (* Exact rational point `(xNum / den * 2^exp, yNum / den * 2^exp)` with `den > 0`. *)
  type rat_pt = {xNum : IntInf.int, yNum : IntInf.int, den : IntInf.int, exp : int}

  datatype exact_pt =
      FloatPt of Geom2d.point
    | CrossPt of {fx : real, fy : real, rat : rat_pt}

  fun ptToRat ({x, y} : Geom2d.point) : rat_pt =
    let
      val (mx, ex) = realToDyadic x
      val (my, ey) = realToDyadic y
    in
      if mx = zeroI andalso my = zeroI then
        {xNum = zeroI, yNum = zeroI, den = oneI, exp = 0}
      else if mx = zeroI then
        {xNum = zeroI, yNum = my, den = oneI, exp = ey}
      else if my = zeroI then
        {xNum = mx, yNum = zeroI, den = oneI, exp = ex}
      else if ex >= ey then
        {xNum = IntInf.<< (mx, Word.fromInt (ex - ey)), yNum = my, den = oneI, exp = ey}
      else
        {xNum = mx, yNum = IntInf.<< (my, Word.fromInt (ey - ex)), den = oneI, exp = ex}
    end

  fun cmpRatCoord (n1 : IntInf.int, d1 : IntInf.int, e1 : int,
                   n2 : IntInf.int, d2 : IntInf.int, e2 : int) : order =
    if n1 = zeroI andalso n2 = zeroI then EQUAL
    else if n1 = zeroI then if n2 > zeroI then LESS else GREATER
    else if n2 = zeroI then if n1 > zeroI then GREATER else LESS
    else
      let
        val p1 = IntInf.* (n1, d2)
        val p2 = IntInf.* (n2, d1)
      in
        if e1 >= e2 then IntInf.compare (IntInf.<< (p1, Word.fromInt (e1 - e2)), p2)
        else IntInf.compare (p1, IntInf.<< (p2, Word.fromInt (e2 - e1)))
      end

  fun cmpRatPt ({xNum = x1, yNum = y1, den = d1, exp = e1} : rat_pt,
                {xNum = x2, yNum = y2, den = d2, exp = e2} : rat_pt) : order =
    case cmpRatCoord (x1, d1, e1, x2, d2, e2) of
      EQUAL => cmpRatCoord (y1, d1, e1, y2, d2, e2)
    | ord => ord

  fun exactPtFloat (FloatPt p) = p
    | exactPtFloat (CrossPt {fx, fy, ...}) = Geom2d.pt (fx, fy)

  fun cmpExactPt (FloatPt p1, FloatPt p2) = cmpPtLex (p1, p2)
    | cmpExactPt (ep1, ep2) =
        let
          val p1 = exactPtFloat ep1
          val p2 = exactPtFloat ep2
          val epsX = 1.0e~12 * Real.max (Real.abs (#x p1), Real.abs (#x p2)) + 1.0e~300
        in
          if #x p1 + epsX < #x p2 then LESS
          else if #x p1 - epsX > #x p2 then GREATER
          else
            let
              val r1 = case ep1 of FloatPt p => ptToRat p | CrossPt {rat, ...} => rat
              val r2 = case ep2 of FloatPt p => ptToRat p | CrossPt {rat, ...} => rat
            in
              cmpRatPt (r1, r2)
            end
        end

  fun sameExactPt (ep1, ep2) = cmpExactPt (ep1, ep2) = EQUAL

  fun exactCrossPt (a0 : Geom2d.point, a1 : Geom2d.point, b0 : Geom2d.point, b1 : Geom2d.point) : exact_pt =
    let
      val (ax0, ex0) = realToDyadic (#x a0)
      val (ay0, ey0) = realToDyadic (#y a0)
      val (ax1, ex1) = realToDyadic (#x a1)
      val (ay1, ey1) = realToDyadic (#y a1)
      val (bx0, fx0) = realToDyadic (#x b0)
      val (by0, fy0) = realToDyadic (#y b0)
      val (bx1, fx1) = realToDyadic (#x b1)
      val (by1, fy1) = realToDyadic (#y b1)
      fun minExp ((m, e), acc) =
        if m = zeroI then acc
        else case acc of NONE => SOME e | SOME e0 => SOME (Int.min (e0, e))
      val eMin =
        case List.foldl minExp NONE [(ax0, ex0), (ay0, ey0), (ax1, ex1), (ay1, ey1),
                                     (bx0, fx0), (by0, fy0), (bx1, fx1), (by1, fy1)] of
          NONE => 0
        | SOME e => e
      fun scale (m, e) = if m = zeroI then zeroI else IntInf.<< (m, Word.fromInt (e - eMin))
      val iax0 = scale (ax0, ex0)
      val iay0 = scale (ay0, ey0)
      val iax1 = scale (ax1, ex1)
      val iay1 = scale (ay1, ey1)
      val ibx0 = scale (bx0, fx0)
      val iby0 = scale (by0, fy0)
      val ibx1 = scale (bx1, fx1)
      val iby1 = scale (by1, fy1)
      val dxa = IntInf.- (iax1, iax0)
      val dya = IntInf.- (iay1, iay0)
      val dxb = IntInf.- (ibx1, ibx0)
      val dyb = IntInf.- (iby1, iby0)
      val denRaw = IntInf.- (IntInf.* (dxa, dyb), IntInf.* (dya, dxb))
      val tNumRaw = IntInf.- (IntInf.* (IntInf.- (ibx0, iax0), dyb),
                              IntInf.* (IntInf.- (iby0, iay0), dxb))
      val (den, tNum) =
        if denRaw < zeroI then (IntInf.~ denRaw, IntInf.~ tNumRaw)
        else (denRaw, tNumRaw)
      val xNum = IntInf.+ (IntInf.* (iax0, den), IntInf.* (tNum, dxa))
      val yNum = IntInf.+ (IntInf.* (iay0, den), IntInf.* (tNum, dya))
      val fx = dyadicDiv ((xNum, eMin), (den, 0))
      val fy = dyadicDiv ((yNum, eMin), (den, 0))
    in
      CrossPt {fx = fx, fy = fy, rat = {xNum = xNum, yNum = yNum, den = den, exp = eMin}}
    end

  fun cmpSegIx (a : seg_intersection, b : seg_intersection) : order =
    case Int.compare (#segA a, #segA b) of
      EQUAL =>
        (case Int.compare (#segB a, #segB b) of
           EQUAL => cmpPtLex (#point a, #point b)
         | ord => ord)
    | ord => ord

  (* Core sweep-line engine: when `selfMode = true`, treats `segsA` as one set
     and emits pairs with `segA < segB`; when `selfMode = false`, emits pairs
     `(a, b)` between `segsA` and `segsB`. *)
  fun runSegmentSweep (selfMode : bool, segsA : segment vector, segsB : segment vector) : seg_intersection list =
    let
      val lenA = Vector.length segsA
      val lenB = if selfMode then 0 else Vector.length segsB
      val totalRaw = lenA + lenB
    in
      if lenA = 0 orelse (not selfMode andalso lenB = 0) then []
      else
        let
          (* Normalize each finite segment so sL <= sR in lexicographic order. *)
          val valid = Array.array (totalRaw, false)
          val sLeft = Array.array (totalRaw, Geom2d.origin)
          val sRight = Array.array (totalRaw, Geom2d.origin)
          val sZero = Array.array (totalRaw, false)

          fun initSegs (idx, (p0, p1)) =
            if Geom2d.isFinitePoint p0 andalso Geom2d.isFinitePoint p1 then
              let
                val (l, r) = if cmpPtLex (p0, p1) <> GREATER then (p0, p1) else (p1, p0)
              in
                Array.update (valid, idx, true);
                Array.update (sLeft, idx, l);
                Array.update (sRight, idx, r);
                Array.update (sZero, idx, samePt (l, r))
              end
            else ()
          val () = Vector.appi (fn (i, s) => initSegs (i, s)) segsA
          val () = if selfMode then () else Vector.appi (fn (j, s) => initSegs (lenA + j, s)) segsB

          fun segOf id = (Array.sub (sLeft, id), Array.sub (sRight, id))
          fun isVert id = Real.== (#x (Array.sub (sLeft, id)), #x (Array.sub (sRight, id)))

          fun cmpSlope (id1 : int, id2 : int) : order =
            let
              val v1 = isVert id1
              val v2 = isVert id2
            in
              if v1 andalso v2 then Int.compare (id1, id2)
              else if v1 then GREATER
              else if v2 then LESS
              else
                let
                  val l1 = Array.sub (sLeft, id1)
                  val r1 = Array.sub (sRight, id1)
                  val l2 = Array.sub (sLeft, id2)
                  val r2 = Array.sub (sRight, id2)
                  val dx1 = #x r1 - #x l1
                  val dy1 = #y r1 - #y l1
                  val dx2 = #x r2 - #x l2
                  val dy2 = #y r2 - #y l2
                  val lhs = dy1 * dx2
                  val rhs = dy2 * dx1
                  val sum = Real.abs lhs + Real.abs rhs
                  val err = 5.0e~16 * sum + 1.0e~300
                in
                  if Real.isFinite sum andalso Real.abs (lhs - rhs) > err then
                    Real.compare (lhs, rhs)
                  else
                    let
                      val d = dSub (dMul (dSub (realToDyadic (#y r1), realToDyadic (#y l1)),
                                          dSub (realToDyadic (#x r2), realToDyadic (#x l2))),
                                    dMul (dSub (realToDyadic (#y r2), realToDyadic (#y l2)),
                                          dSub (realToDyadic (#x r1), realToDyadic (#x l1))))
                    in
                      if #1 d = zeroI then Int.compare (id1, id2)
                      else if #1 d > zeroI then GREATER
                      else LESS
                    end
                end
            end

          (* Open-addressing hash set for integer pairs (a <= b or (a in A, b in B)). *)
          fun mkPairSet initCap =
            let
              val cap = ref initCap
              val cnt = ref 0
              val ka = ref (Array.array (initCap, ~1))
              val kb = ref (Array.array (initCap, ~1))
              fun hash (a, b, mask) =
                Word32.toInt
                  (Word32.andb
                    (Word32.+ (Word32.* (Word32.fromInt a, 0wx9E3779B1),
                               Word32.* (Word32.fromInt b, 0wx85EBCA6B)),
                     Word32.fromInt mask))
              fun insertNoResize (arrA, arrB, mask, a, b) =
                let
                  fun probe i =
                    let val x = Array.sub (arrA, i)
                    in
                      if x < 0 then (Array.update (arrA, i, a); Array.update (arrB, i, b); true)
                      else if x = a andalso Array.sub (arrB, i) = b then false
                      else probe (Word32.toInt (Word32.andb (Word32.fromInt (i + 1), Word32.fromInt mask)))
                    end
                in
                  probe (hash (a, b, mask))
                end
              fun rehash () =
                let
                  val oldCap = !cap
                  val newCap = oldCap * 2
                  val mask = newCap - 1
                  val na = Array.array (newCap, ~1)
                  val nb = Array.array (newCap, ~1)
                  val oldA = !ka
                  val oldB = !kb
                  fun cp i =
                    if i >= oldCap then ()
                    else
                      let val a = Array.sub (oldA, i)
                      in
                        if a >= 0 then ignore (insertNoResize (na, nb, mask, a, Array.sub (oldB, i))) else ();
                        cp (i + 1)
                      end
                in
                  cp 0;
                  cap := newCap;
                  ka := na;
                  kb := nb
                end
              fun add (a, b) =
                let
                  val () = if !cnt * 2 >= !cap then rehash () else ()
                  val added = insertNoResize (!ka, !kb, !cap - 1, a, b)
                in
                  if added then cnt := !cnt + 1 else ();
                  added
                end
            in
              add
            end

          val pairSetCap =
            let
              fun nextPow2 k = if k >= totalRaw * 2 + 16 then k else nextPow2 (k * 2)
            in
              nextPow2 32
            end
          val addEmitted = mkPairSet pairSetCap
          val addScheduled = mkPairSet pairSetCap
          val out = ref ([] : seg_intersection list)

          fun emitPair (u, v) =
            let
              val (ia, ib, okPair) =
                if selfMode then
                  if u < v then (u, v, true)
                  else if v < u then (v, u, true)
                  else (0, 0, false)
                else
                  if u < lenA andalso v >= lenA then (u, v - lenA, true)
                  else if v < lenA andalso u >= lenA then (v, u - lenA, true)
                  else (0, 0, false)
            in
              if okPair andalso addEmitted (ia, ib) then
                let
                  val sa = Vector.sub (segsA, ia)
                  val sb = if selfMode then Vector.sub (segsA, ib) else Vector.sub (segsB, ib)
                  val ixs = pairSegIntersections (ia, sa, ib, sb)
                in
                  out := ixs @ !out
                end
              else ()
            end

          (* Array-backed AVL tree with parent pointers & payload swap. *)
          val tParent = Array.array (totalRaw, ~1)
          val tLeft = Array.array (totalRaw, ~1)
          val tRight = Array.array (totalRaw, ~1)
          val tHeight = Array.array (totalRaw, 1)
          val segOfNode = Array.array (totalRaw, ~1)
          val nodeOfSeg = Array.array (totalRaw, ~1)
          val freeList = ref (List.tabulate (totalRaw, fn i => i))
          val root = ref ~1

          fun allocNode seg =
            case !freeList of
              n :: rest =>
                (freeList := rest;
                 Array.update (tParent, n, ~1);
                 Array.update (tLeft, n, ~1);
                 Array.update (tRight, n, ~1);
                 Array.update (tHeight, n, 1);
                 Array.update (segOfNode, n, seg);
                 Array.update (nodeOfSeg, seg, n);
                 n)
            | [] => raise Fail "Geom2dMesh: AVL pool exhausted"

          fun freeNode (n, seg) =
            (Array.update (nodeOfSeg, seg, ~1);
             Array.update (segOfNode, n, ~1);
             freeList := n :: !freeList)

          fun nodeH n = if n < 0 then 0 else Array.sub (tHeight, n)
          fun updateH n =
            if n < 0 then ()
            else Array.update (tHeight, n, 1 + Int.max (nodeH (Array.sub (tLeft, n)), nodeH (Array.sub (tRight, n))))

          fun bf n = if n < 0 then 0 else nodeH (Array.sub (tLeft, n)) - nodeH (Array.sub (tRight, n))

          fun replaceChild (p, oldC, newC) =
            (if p < 0 then root := newC
             else if Array.sub (tLeft, p) = oldC then Array.update (tLeft, p, newC)
             else Array.update (tRight, p, newC);
             if newC >= 0 then Array.update (tParent, newC, p) else ())

          fun rotRight y =
            let
              val x = Array.sub (tLeft, y)
              val t2 = Array.sub (tRight, x)
              val p = Array.sub (tParent, y)
            in
              replaceChild (p, y, x);
              Array.update (tRight, x, y);
              Array.update (tParent, y, x);
              Array.update (tLeft, y, t2);
              if t2 >= 0 then Array.update (tParent, t2, y) else ();
              updateH y;
              updateH x;
              x
            end

          fun rotLeft x =
            let
              val y = Array.sub (tRight, x)
              val t2 = Array.sub (tLeft, y)
              val p = Array.sub (tParent, x)
            in
              replaceChild (p, x, y);
              Array.update (tLeft, y, x);
              Array.update (tParent, x, y);
              Array.update (tRight, x, t2);
              if t2 >= 0 then Array.update (tParent, t2, x) else ();
              updateH x;
              updateH y;
              y
            end

          fun rebalanceUp n =
            if n < 0 then ()
            else
              let
                val () = updateH n
                val b = bf n
              in
                if b > 1 then
                  let
                    val l = Array.sub (tLeft, n)
                    val _ = if bf l < 0 then ignore (rotLeft l) else ()
                    val top = rotRight n
                  in
                    rebalanceUp (Array.sub (tParent, top))
                  end
                else if b < ~1 then
                  let
                    val r = Array.sub (tRight, n)
                    val _ = if bf r > 0 then ignore (rotRight r) else ()
                    val top = rotLeft n
                  in
                    rebalanceUp (Array.sub (tParent, top))
                  end
                else rebalanceUp (Array.sub (tParent, n))
              end

          fun treeMin n =
            if n < 0 then ~1
            else
              let val l = Array.sub (tLeft, n)
              in if l < 0 then n else treeMin l end

          fun treeMax n =
            if n < 0 then ~1
            else
              let val r = Array.sub (tRight, n)
              in if r < 0 then n else treeMax r end

          fun nextNode n =
            if n < 0 then ~1
            else
              let val r = Array.sub (tRight, n)
              in
                if r >= 0 then treeMin r
                else
                  let
                    fun up (c, p) =
                      if p < 0 then ~1
                      else if Array.sub (tLeft, p) = c then p
                      else up (p, Array.sub (tParent, p))
                  in
                    up (n, Array.sub (tParent, n))
                  end
              end

          fun prevNode n =
            if n < 0 then ~1
            else
              let val l = Array.sub (tLeft, n)
              in
                if l >= 0 then treeMax l
                else
                  let
                    fun up (c, p) =
                      if p < 0 then ~1
                      else if Array.sub (tRight, p) = c then p
                      else up (p, Array.sub (tParent, p))
                  in
                    up (n, Array.sub (tParent, n))
                  end
              end

          fun avlDeleteSeg s =
            let val n = Array.sub (nodeOfSeg, s)
            in
              if n < 0 then ()
              else
                let
                  val l = Array.sub (tLeft, n)
                  val r = Array.sub (tRight, n)
                  val target =
                    if l >= 0 andalso r >= 0 then
                      let
                        val succ = treeMin r
                        val sSucc = Array.sub (segOfNode, succ)
                      in
                        Array.update (segOfNode, n, sSucc);
                        Array.update (nodeOfSeg, sSucc, n);
                        Array.update (nodeOfSeg, s, succ);
                        Array.update (segOfNode, succ, s);
                        succ
                      end
                    else n
                  val child =
                    let val cl = Array.sub (tLeft, target)
                    in if cl >= 0 then cl else Array.sub (tRight, target) end
                  val p = Array.sub (tParent, target)
                in
                  replaceChild (p, target, child);
                  freeNode (target, s);
                  rebalanceUp p
                end
            end

          (* Epoch stamp array marking segments currently passing through `curPt`. *)
          val atPtStamp = Array.array (totalRaw, 0)
          val curStamp = ref 0

          fun posRelToSegExact (curPt : exact_pt, t : int) : order =
            let
              val tl = Array.sub (sLeft, t)
              val tr = Array.sub (sRight, t)
            in
              case curPt of
                FloatPt p =>
                  if isVert t then
                    if #y p < #y tl then LESS
                    else if #y p > #y tr then GREATER
                    else EQUAL
                  else
                    let val oVal = orient2d (tl, tr, p)
                    in
                      if oVal > 0.0 then GREATER
                      else if oVal < 0.0 then LESS
                      else EQUAL
                    end
              | CrossPt {fx, fy, rat = {xNum, yNum, den, exp}} =>
                  if isVert t then
                    let
                      val epsY = 1.0e~12 * Real.max (Real.abs fy, Real.max (Real.abs (#y tl), Real.abs (#y tr))) + 1.0e~300
                    in
                      if fy + epsY < #y tl then LESS
                      else if fy - epsY > #y tr then GREATER
                      else
                        let
                          val (mlY, elY) = realToDyadic (#y tl)
                          val (mrY, erY) = realToDyadic (#y tr)
                        in
                          case cmpRatCoord (yNum, den, exp, mlY, oneI, elY) of
                            LESS => LESS
                          | _ =>
                              (case cmpRatCoord (yNum, den, exp, mrY, oneI, erY) of
                                 GREATER => GREATER
                               | _ => EQUAL)
                        end
                    end
                  else
                    let
                      val dx = #x tr - #x tl
                      val dy = #y tr - #y tl
                      val detL = dx * (fy - #y tl)
                      val detR = dy * (fx - #x tl)
                      val det = detL - detR
                      val sc = Real.abs dx * (Real.abs fy + Real.abs (#y tl))
                             + Real.abs dy * (Real.abs fx + Real.abs (#x tl))
                    in
                      if Real.isFinite sc andalso Real.abs det > 1.0e~11 * sc + 1.0e~300 then
                        if det > 0.0 then GREATER else LESS
                      else
                        let
                          val ddx = dSub (realToDyadic (#x tr), realToDyadic (#x tl))
                          val ddy = dSub (realToDyadic (#y tr), realToDyadic (#y tl))
                          val denD = (den, 0)
                          val ry = dSub ((yNum, exp), dMul (realToDyadic (#y tl), denD))
                          val rx = dSub ((xNum, exp), dMul (realToDyadic (#x tl), denD))
                          val (m, _) = dSub (dMul (ddx, ry), dMul (ddy, rx))
                        in
                          if m > zeroI then GREATER
                          else if m < zeroI then LESS
                          else EQUAL
                        end
                    end
            end

          fun cmpInsertAt (curPt : exact_pt, s : int, t : int) : order =
            if Array.sub (atPtStamp, t) = !curStamp then cmpSlope (s, t)
            else
              case posRelToSegExact (curPt, t) of
                EQUAL => cmpSlope (s, t)
              | ord => ord

          fun avlInsertSeg (curPt, s) =
            let
              val n = allocNode s
            in
              if !root < 0 then root := n
              else
                let
                  fun descend curr =
                    let val t = Array.sub (segOfNode, curr)
                    in
                      case cmpInsertAt (curPt, s, t) of
                        LESS =>
                          let val l = Array.sub (tLeft, curr)
                          in
                            if l < 0 then
                              (Array.update (tLeft, curr, n);
                               Array.update (tParent, n, curr))
                            else descend l
                          end
                      | _ =>
                          let val r = Array.sub (tRight, curr)
                          in
                            if r < 0 then
                              (Array.update (tRight, curr, n);
                               Array.update (tParent, n, curr))
                            else descend r
                          end
                    end
                in
                  descend (!root);
                  rebalanceUp n
                end
            end

          (* Binary search in T at exact `curPt` returning `(predNode, hitNodeOpt, succNode)`. *)
          fun findAtPoint (curPt : exact_pt) =
            let
              fun descend (curr, bestPred, bestSucc) =
                if curr < 0 then (bestPred, NONE, bestSucc)
                else
                  let val t = Array.sub (segOfNode, curr)
                  in
                    case posRelToSegExact (curPt, t) of
                      LESS => descend (Array.sub (tLeft, curr), bestPred, curr)
                    | GREATER => descend (Array.sub (tRight, curr), curr, bestSucc)
                    | EQUAL => (prevNode curr, SOME curr, nextNode curr)
                  end
            in
              descend (!root, ~1, ~1)
            end

          (* Min-heap of EvCross (exact_pt, s1, s2). *)
          val qCap = ref (Int.max (32, totalRaw))
          val qPt = ref (Array.array (!qCap, FloatPt Geom2d.origin))
          val qS1 = ref (Array.array (!qCap, 0))
          val qS2 = ref (Array.array (!qCap, 0))
          val qSize = ref 0

          fun qEnsureCap () =
            if !qSize < !qCap then ()
            else
              let
                val oldCap = !qCap
                val newCap = oldCap * 2
                val np = Array.array (newCap, FloatPt Geom2d.origin)
                val ns1 = Array.array (newCap, 0)
                val ns2 = Array.array (newCap, 0)
                fun cp i =
                  if i >= oldCap then ()
                  else
                    (Array.update (np, i, Array.sub (!qPt, i));
                     Array.update (ns1, i, Array.sub (!qS1, i));
                     Array.update (ns2, i, Array.sub (!qS2, i));
                     cp (i + 1))
              in
                cp 0;
                qCap := newCap;
                qPt := np;
                qS1 := ns1;
                qS2 := ns2
              end

          fun qSwap (i, j) =
            let
              val p = Array.sub (!qPt, i)
              val s1 = Array.sub (!qS1, i)
              val s2 = Array.sub (!qS2, i)
            in
              Array.update (!qPt, i, Array.sub (!qPt, j));
              Array.update (!qS1, i, Array.sub (!qS1, j));
              Array.update (!qS2, i, Array.sub (!qS2, j));
              Array.update (!qPt, j, p);
              Array.update (!qS1, j, s1);
              Array.update (!qS2, j, s2)
            end

          fun qSiftUp i =
            if i <= 0 then ()
            else
              let val p = (i - 1) div 2
              in
                if cmpExactPt (Array.sub (!qPt, i), Array.sub (!qPt, p)) = LESS then
                  (qSwap (i, p); qSiftUp p)
                else ()
              end

          fun qSiftDown i =
            let
              val sz = !qSize
              val l = 2 * i + 1
              val r = l + 1
              val sm1 =
                if l < sz andalso cmpExactPt (Array.sub (!qPt, l), Array.sub (!qPt, i)) = LESS then l else i
              val sm =
                if r < sz andalso cmpExactPt (Array.sub (!qPt, r), Array.sub (!qPt, sm1)) = LESS then r else sm1
            in
              if sm <> i then (qSwap (i, sm); qSiftDown sm) else ()
            end

          fun qPush (pt, s1, s2) =
            let
              val () = qEnsureCap ()
              val pos = !qSize
            in
              Array.update (!qPt, pos, pt);
              Array.update (!qS1, pos, s1);
              Array.update (!qS2, pos, s2);
              qSize := pos + 1;
              qSiftUp pos
            end

          fun qPop () =
            let
              val pt = Array.sub (!qPt, 0)
              val s1 = Array.sub (!qS1, 0)
              val s2 = Array.sub (!qS2, 0)
              val last = !qSize - 1
            in
              qSize := last;
              if last > 0 then (qSwap (0, last); qSiftDown 0) else ();
              (pt, s1, s2)
            end

          fun maybeScheduleCross (curPt, n1, n2) =
            if n1 < 0 orelse n2 < 0 then ()
            else
              let
                val u = Array.sub (segOfNode, n1)
                val v = Array.sub (segOfNode, n2)
                val (a, b) = if u < v then (u, v) else (v, u)
              in
                if a = b then ()
                else
                  let
                    val (a0, a1) = segOf a
                    val (b0, b1) = segOf b
                    val o1 = orient2d (a0, a1, b0)
                    val o2 = orient2d (a0, a1, b1)
                    val o3 = orient2d (b0, b1, a0)
                    val o4 = orient2d (b0, b1, a1)
                    val opp12 = (o1 > 0.0 andalso o2 < 0.0) orelse (o1 < 0.0 andalso o2 > 0.0)
                    val opp34 = (o3 > 0.0 andalso o4 < 0.0) orelse (o3 < 0.0 andalso o4 > 0.0)
                  in
                    if opp12 andalso opp34 then
                      let val ep = exactCrossPt (a0, a1, b0, b1)
                      in
                        if cmpExactPt (ep, curPt) = GREATER then
                          if addScheduled (a, b) then qPush (ep, a, b) else ()
                        else ()
                      end
                    else if Real.== (o1, 0.0) andalso Real.== (o2, 0.0)
                            andalso Real.== (o3, 0.0) andalso Real.== (o4, 0.0) then
                      emitPair (a, b)
                    else ()
                  end
              end

          (* Static sorted list of endpoint events: (pt, kind, segId). *)
          val epEvents =
            let
              fun collect (i, acc) =
                if i >= totalRaw then acc
                else if not (Array.sub (valid, i)) then collect (i + 1, acc)
                else if Array.sub (sZero, i) then
                  collect (i + 1, (Array.sub (sLeft, i), 2, i) :: acc)
                else
                  collect (i + 1, (Array.sub (sRight, i), 0, i) :: (Array.sub (sLeft, i), 1, i) :: acc)
              val raw = collect (0, [])
            in
              mergeSort (fn ((p1, k1, i1), (p2, k2, i2)) =>
                case cmpPtLex (p1, p2) of
                  EQUAL => (case Int.compare (k1, k2) of EQUAL => Int.compare (i1, i2) | ord => ord)
                | ord => ord) raw
            end

          val seenStamp = Array.array (totalRaw, 0)
          val seenEpoch = ref 0

          fun sweepLoop epRest =
            let
              val nextPtOpt =
                case (epRest, !qSize > 0) of
                  ([], false) => NONE
                | ((p, _, _) :: _, false) => SOME (FloatPt p)
                | ([], true) => SOME (Array.sub (!qPt, 0))
                | ((p, _, _) :: _, true) =>
                    let
                      val fp = FloatPt p
                      val qp = Array.sub (!qPt, 0)
                    in
                      SOME (if cmpExactPt (fp, qp) <> GREATER then fp else qp)
                    end
            in
              case nextPtOpt of
                NONE => ()
              | SOME curPt =>
                  let
                    fun takeEps ([], ends, starts, pts) = ([], ends, starts, pts)
                      | takeEps (all as ((p, k, id) :: rest), ends, starts, pts) =
                          if sameExactPt (FloatPt p, curPt) then
                            if k = 0 then takeEps (rest, id :: ends, starts, pts)
                            else if k = 1 then takeEps (rest, ends, id :: starts, pts)
                            else takeEps (rest, ends, starts, id :: pts)
                          else (all, ends, starts, pts)
                    val (epNext, ends, starts, pointSegs) = takeEps (epRest, [], [], [])

                    fun takeHeap acc =
                      if !qSize > 0 andalso sameExactPt (Array.sub (!qPt, 0), curPt) then
                        let val (_, s1, s2) = qPop ()
                        in takeHeap ((s1, s2) :: acc) end
                      else acc
                    val crossPairs = takeHeap []

                    val () = seenEpoch := !seenEpoch + 1
                    val ep = !seenEpoch
                    val () = curStamp := ep

                    val () = List.app (fn s => Array.update (seenStamp, s, ep)) ends

                    val throughAndEnds = ref ([] : int list)
                    fun addActive s =
                      if Array.sub (nodeOfSeg, s) >= 0 andalso Array.sub (atPtStamp, s) <> ep then
                        (Array.update (atPtStamp, s, ep);
                         throughAndEnds := s :: !throughAndEnds)
                      else ()

                    val () = List.app addActive ends
                    val () = List.app (fn (s1, s2) =>
                      if Array.sub (nodeOfSeg, s1) >= 0 andalso Array.sub (nodeOfSeg, s2) >= 0 then
                        (addActive s1; addActive s2)
                      else ()) crossPairs

                    (* Walk outward in T collecting all active segments passing exactly through `curPt`. *)
                    fun walkExact (stepFn, startN) =
                      let
                        fun go n =
                          if n < 0 then ()
                          else
                            let val t = Array.sub (segOfNode, n)
                            in
                              if posRelToSegExact (curPt, t) = EQUAL then
                                (addActive t; go (stepFn n))
                              else ()
                            end
                      in
                        go startN
                      end

                    val () =
                      List.app (fn s =>
                        let val n = Array.sub (nodeOfSeg, s)
                        in
                          if n >= 0 then (walkExact (prevNode, prevNode n); walkExact (nextNode, nextNode n))
                          else ()
                        end) (!throughAndEnds)

                    (* If starts or pointSegs exist, also probe T at exact `curPt`. *)
                    val () =
                      if not (List.null starts) orelse not (List.null pointSegs) then
                        let val (_, hitOpt, _) = findAtPoint curPt
                        in
                          case hitOpt of
                            SOME h =>
                              let val hs = Array.sub (segOfNode, h)
                              in
                                addActive hs;
                                walkExact (prevNode, prevNode h);
                                walkExact (nextNode, nextNode h)
                              end
                          | NONE => ()
                        end
                      else ()

                    val activeAll = !throughAndEnds
                    val throughOnly = List.filter (fn s => Array.sub (seenStamp, s) <> ep) activeAll
                    val reInsert = mergeSort (fn (a, b) => cmpSlope (a, b)) (throughOnly @ starts)
                    val allAtP = activeAll @ starts @ pointSegs

                    (* Emit all intersections at curPt. *)
                    val () =
                      if selfMode then
                        let
                          val arr = Array.fromList allAtP
                          val k = Array.length arr
                          fun outer i =
                            if i >= k then ()
                            else
                              let
                                val u = Array.sub (arr, i)
                                fun inner j =
                                  if j >= k then ()
                                  else (emitPair (u, Array.sub (arr, j)); inner (j + 1))
                              in
                                inner (i + 1); outer (i + 1)
                              end
                        in
                          outer 0
                        end
                      else
                        let
                          val inA = List.filter (fn s => s < lenA) allAtP
                          val inB = List.filter (fn s => s >= lenA) allAtP
                        in
                          List.app (fn a => List.app (fn b => emitPair (a, b)) inB) inA
                        end

                    (* Remove activeAll from T, then re-insert reInsert in post-curPt order. *)
                    val () = List.app avlDeleteSeg activeAll
                    val () = List.app (fn s => Array.update (atPtStamp, s, ep)) reInsert
                    val () = List.app (fn s => avlInsertSeg (curPt, s)) reInsert

                    (* Check newly adjacent neighbors in T. *)
                    val () =
                      case reInsert of
                        [] =>
                          let val (pN, _, sN) = findAtPoint curPt
                          in
                            if pN >= 0 andalso sN >= 0 then maybeScheduleCross (curPt, pN, sN) else ()
                          end
                      | low :: _ =>
                          let
                            val high = List.last reInsert
                            val lowN = Array.sub (nodeOfSeg, low)
                            val highN = Array.sub (nodeOfSeg, high)
                            val pred = prevNode lowN
                            val succ = nextNode highN
                          in
                            if pred >= 0 then maybeScheduleCross (curPt, pred, lowN) else ();
                            if succ >= 0 then maybeScheduleCross (curPt, highN, succ) else ()
                          end
                  in
                    sweepLoop epNext
                  end
            end

          val () = sweepLoop epEvents
        in
          mergeSort cmpSegIx (!out)
        end
    end

  fun segmentIntersections (segsA : segment vector, segsB : segment vector) : seg_intersection list =
    runSegmentSweep (false, segsA, segsB)

  (* ---- Planar polygon boolean operations ---- *)

  fun cleanInputRing (wantCCW : bool, ring : Geom2d.point vector) : Geom2d.point list =
    let
      val n = Vector.length ring
      fun collect (i, acc) =
        if i >= n then List.rev acc
        else
          let val p = Vector.sub (ring, i)
          in if Geom2d.isFinitePoint p then collect (i + 1, p :: acc) else collect (i + 1, acc) end
      val pts = dedupPolyAdj (collect (0, []))
    in
      if List.length pts < 3 then []
      else
        let val area = polygonSignedArea pts
        in
          if Real.== (area, 0.0) then []
          else if (wantCCW andalso area < 0.0) orelse ((not wantCCW) andalso area > 0.0) then
            List.rev pts
          else pts
        end
    end

  fun cleanOutputRing (pts : Geom2d.point list) : Geom2d.point list =
    let
      val deduped = dedupPolyAdj pts
      val n = List.length deduped
    in
      if n < 3 then []
      else
        let
          val arr = Vector.fromList deduped
          fun keepVert i =
            let
              val a = Vector.sub (arr, (i + n - 1) mod n)
              val b = Vector.sub (arr, i)
              val c = Vector.sub (arr, (i + 1) mod n)
            in
              if Real.== (orient2d (a, b, c), 0.0) then
                (* Keep b only if it is a strict 180-deg spike, drop if collinear between a and c. *)
                let
                  val d1 = (#x b - #x a) * (#x c - #x b) + (#y b - #y a) * (#y c - #y b)
                in
                  d1 <= 0.0
                end
              else true
            end
          fun filterIdx (i, acc) =
            if i < 0 then acc
            else if keepVert i then filterIdx (i - 1, Vector.sub (arr, i) :: acc)
            else filterIdx (i - 1, acc)
          val out = filterIdx (n - 1, [])
        in
          if List.length out < 3 orelse Real.== (polygonSignedArea out, 0.0) then []
          else out
        end
    end

  fun ringBox (pts : Geom2d.point vector) : Geom2d.box =
    let
      val p0 = Vector.sub (pts, 0)
      fun loop (i, minX, minY, maxX, maxY) =
        if i >= Vector.length pts then
          {minX = minX, minY = minY, maxX = maxX, maxY = maxY}
        else
          let val p = Vector.sub (pts, i)
          in
            loop (i + 1, Real.min (minX, #x p), Real.min (minY, #y p),
                         Real.max (maxX, #x p), Real.max (maxY, #y p))
          end
    in
      loop (1, #x p0, #y p0, #x p0, #y p0)
    end

  datatype bool_op = OpUnion | OpIntersect | OpDiff | OpXor

  fun runPolygonBool (opKind : bool_op, polysA : polygon_with_holes list, polysB : polygon_with_holes list)
      : polygon_with_holes list =
    let
      fun collectPolyEdges (isA : bool, polys : polygon_with_holes list, acc) =
        List.foldl (fn ({exterior, holes}, a0) =>
          let
            val ext = cleanInputRing (true, exterior)
          in
            if List.null ext then a0
            else
              let
                fun addRing ([], acc1) = acc1
                  | addRing (pts as (first :: _), acc1) =
                      let
                        fun step ([], _) = acc1
                          | step ([p], a) = (p, first, isA) :: a
                          | step (p :: (rest as (q :: _)), a) = step (rest, (p, q, isA) :: a)
                      in
                        step (pts, acc1)
                      end
                val a1 = addRing (ext, a0)
                val nh = Vector.length holes
                fun addHoles (i, a) =
                  if i >= nh then a
                  else addHoles (i + 1, addRing (cleanInputRing (false, Vector.sub (holes, i)), a))
              in
                addHoles (0, a1)
              end
          end) acc polys

      val edgesA = collectPolyEdges (true, polysA, [])
      val edgesB = collectPolyEdges (false, polysB, [])
    in
      case (opKind, edgesA, edgesB) of
        (OpIntersect, [], _) => []
      | (OpIntersect, _, []) => []
      | (OpDiff, [], _) => []
      | (OpUnion, [], []) => []
      | (OpXor, [], []) => []
      | _ =>
          let
            val allEdges = Vector.fromList (edgesA @ edgesB)
            val m = Vector.length allEdges
            val allSegs = Vector.tabulate (m, fn i =>
              let val (p, q, _) = Vector.sub (allEdges, i) in (p, q) end)
            val (minX, minY, maxX, maxY) =
              let
                val (p0, _, _) = Vector.sub (allEdges, 0)
                fun go (i, lx, ly, hx, hy) =
                  if i >= m then (lx, ly, hx, hy)
                  else
                    let val (p, q, _) = Vector.sub (allEdges, i)
                    in
                      go (i + 1,
                          Real.min (lx, Real.min (#x p, #x q)),
                          Real.min (ly, Real.min (#y p, #y q)),
                          Real.max (hx, Real.max (#x p, #x q)),
                          Real.max (hy, Real.max (#y p, #y q)))
                    end
              in
                go (0, #x p0, #y p0, #x p0, #y p0)
              end
            val span = Real.max (maxX - minX, maxY - minY)
          in
            if span <= 0.0 then []
            else
              let
                val ixs = runSegmentSweep (true, allSegs, Vector.fromList [])
                val perEdgeSplits = Array.array (m, [] : Geom2d.point list)
                val () = List.app (fn {point, segA, segB, ...} =>
                  (Array.update (perEdgeSplits, segA, point :: Array.sub (perEdgeSplits, segA));
                   Array.update (perEdgeSplits, segB, point :: Array.sub (perEdgeSplits, segB)))) ixs

                (* Canonicalize all endpoints and intersection points via exact/snap clustering. *)
                val maxCoord = Real.max (Real.max (Real.abs minX, Real.abs maxX),
                                         Real.max (Real.abs minY, Real.abs maxY))
                val snapEps = Real.min (1.0e~6 * span,
                                        Real.max (1.0e~12 * span, 1.0e~14 * maxCoord))

                (* Collect all points: original endpoints (priority=0) then split points (priority=1). *)
                val rawPts = ref ([] : (Geom2d.point * int) list)
                val () = Vector.appi (fn (_, (p, q, _)) =>
                  rawPts := (p, 0) :: (q, 0) :: !rawPts) allEdges
                val () = Array.app (fn ps =>
                  List.app (fn p => rawPts := (p, 1) :: !rawPts) ps) perEdgeSplits

                (* Cluster points within snapEps via sorted-by-x sweep. *)
                val sortedRaw = mergeSort (fn ((p1, pr1), (p2, pr2)) =>
                  case Real.compare (#x p1, #x p2) of
                    EQUAL => (case Real.compare (#y p1, #y p2) of EQUAL => Int.compare (pr1, pr2) | o2 => o2)
                  | o1 => o1) (!rawPts)

                val canonPtsList = ref ([] : Geom2d.point list)
                val numCanon = ref 0
                (* Active cluster window ordered by x within snapEps. *)
                val window = ref ([] : (Geom2d.point * int) list)

                fun findOrAddCanon (p : Geom2d.point) : int =
                  let
                    val px = #x p
                    val py = #y p
                    fun prune ([], acc) = List.rev acc
                      | prune ((item as (cp, _)) :: rest, acc) =
                          if px - #x cp > snapEps then prune (rest, acc)
                          else prune (rest, item :: acc)
                    val win = prune (!window, [])
                    fun findMatch [] = NONE
                      | findMatch ((cp, cid) :: rest) =
                          if Real.abs (px - #x cp) <= snapEps andalso Real.abs (py - #y cp) <= snapEps then
                            SOME cid
                          else findMatch rest
                  in
                    case findMatch win of
                      SOME cid => (window := win; cid)
                    | NONE =>
                        let val cid = !numCanon
                        in
                          numCanon := cid + 1;
                          canonPtsList := p :: !canonPtsList;
                          window := (p, cid) :: win;
                          cid
                        end
                  end

                val () = List.app (fn (p, _) => ignore (findOrAddCanon p)) sortedRaw
                val canonPts = Vector.fromList (List.rev (!canonPtsList))

                (* Lookup canonical vertex ID of any point using binary search + local scan on sorted window. *)
                val sortedCanon = Vector.fromList (mergeSort (fn ((p1, _), (p2, _)) => cmpPtLex (p1, p2))
                  (List.tabulate (Vector.length canonPts, fn i => (Vector.sub (canonPts, i), i))))
                val nCanon = Vector.length sortedCanon

                fun canonIdOf (p : Geom2d.point) : int =
                  let
                    val px = #x p
                    val py = #y p
                    fun bsearch (lo, hi) =
                      if lo > hi then lo
                      else
                        let
                          val mid = lo + (hi - lo) div 2
                          val (mp, _) = Vector.sub (sortedCanon, mid)
                        in
                          case cmpPtLex (mp, p) of
                            LESS => bsearch (mid + 1, hi)
                          | _ => bsearch (lo, mid - 1)
                        end
                    val idx0 = bsearch (0, nCanon - 1)
                    fun scanRight i =
                      if i >= nCanon then NONE
                      else
                        let val (cp, cid) = Vector.sub (sortedCanon, i)
                        in
                          if #x cp - px > snapEps then NONE
                          else if Real.abs (#y cp - py) <= snapEps then SOME cid
                          else scanRight (i + 1)
                        end
                    fun scanLeft i =
                      if i < 0 then NONE
                      else
                        let val (cp, cid) = Vector.sub (sortedCanon, i)
                        in
                          if px - #x cp > snapEps then NONE
                          else if Real.abs (#y cp - py) <= snapEps then SOME cid
                          else scanLeft (i - 1)
                        end
                  in
                    case scanRight idx0 of
                      SOME cid => cid
                    | NONE =>
                        (case scanLeft (idx0 - 1) of
                           SOME cid => cid
                         | NONE =>
                             let
                               fun nearest (i, bestId, bestD) =
                                 if i >= nCanon then bestId
                                 else
                                   let
                                     val (cp, cid) = Vector.sub (sortedCanon, i)
                                     val d = Geom2d.dist (p, cp)
                                   in
                                     if d < bestD then nearest (i + 1, cid, d)
                                     else nearest (i + 1, bestId, bestD)
                                   end
                             in
                               nearest (0, 0, Real.posInf)
                             end)
                  end

                (* Build noded canonical directed sub-edges (u, v, isA) with u <> v. *)
                val subEdges = ref ([] : (int * int * bool) list)
                val () = Vector.appi (fn (i, (p0, p1, isA)) =>
                  let
                    val dx = #x p1 - #x p0
                    val dy = #y p1 - #y p0
                    fun projT (p : Geom2d.point) = (#x p - #x p0) * dx + (#y p - #y p0) * dy
                    val allPtsOnEdge = p0 :: p1 :: Array.sub (perEdgeSplits, i)
                    val sortedPts = mergeSort (fn (a, b) => Real.compare (projT a, projT b)) allPtsOnEdge
                    val ids = List.map canonIdOf sortedPts
                    fun emitAdj [] = ()
                      | emitAdj [_] = ()
                      | emitAdj (u :: (rest as (v :: _))) =
                          (if u <> v then subEdges := (u, v, isA) :: !subEdges else ();
                           emitAdj rest)
                  in
                    emitAdj ids
                  end) allEdges

                (* Group undirected sub-edges (lo, hi) with lo < hi in canonPts lex order. *)
                fun lexLtId (u, v) =
                  cmpPtLex (Vector.sub (canonPts, u), Vector.sub (canonPts, v)) = LESS

                val keyedSubs =
                  List.map (fn (u, v, isA) =>
                    if lexLtId (u, v) then
                      (u, v, if isA then 1 else 0, if isA then 0 else 1)
                    else
                      (v, u, if isA then ~1 else 0, if isA then 0 else ~1)) (!subEdges)

                val sortedSubs = mergeSort (fn ((u1, v1, _, _), (u2, v2, _, _)) =>
                  case Int.compare (u1, u2) of EQUAL => Int.compare (v1, v2) | ord => ord) keyedSubs

                fun combine ([], acc) = List.rev acc
                  | combine ((u, v, da, db) :: rest, acc) =
                      let
                        fun foldSame ([], a, b) = ([], a, b)
                          | foldSame (all as ((u2, v2, da2, db2) :: tail), a, b) =
                              if u = u2 andalso v = v2 then foldSame (tail, a + da2, b + db2)
                              else (all, a, b)
                        val (rem, totA, totB) = foldSame (rest, da, db)
                      in
                        if totA = 0 andalso totB = 0 then combine (rem, acc)
                        else combine (rem, (u, v, totA, totB) :: acc)
                      end

                val uniqueEdges = Vector.fromList (combine (sortedSubs, []))
                val ne = Vector.length uniqueEdges
              in
                if ne = 0 then []
                else
                  let
                    (* Sweep uniqueEdges to compute exact (wA1, wB1) and (wA2, wB2) on each side. *)
                    val wA1 = Array.array (ne, 0)
                    val wB1 = Array.array (ne, 0)
                    val wA2 = Array.array (ne, 0)
                    val wB2 = Array.array (ne, 0)

                    fun edgePts eid =
                      let val (u, v, _, _) = Vector.sub (uniqueEdges, eid)
                      in (Vector.sub (canonPts, u), Vector.sub (canonPts, v)) end

                    fun edgeIsVert eid =
                      let val (p, q) = edgePts eid in Real.== (#x p, #x q) end

                    fun cmpEdgeSlope (e1, e2) =
                      let
                        val (l1, r1) = edgePts e1
                        val (l2, r2) = edgePts e2
                        val dx1 = #x r1 - #x l1
                        val dy1 = #y r1 - #y l1
                        val dx2 = #x r2 - #x l2
                        val dy2 = #y r2 - #y l2
                        val lhs = dy1 * dx2
                        val rhs = dy2 * dx1
                        val sum = Real.abs lhs + Real.abs rhs
                        val err = 5.0e~16 * sum + 1.0e~300
                      in
                        if Real.isFinite sum andalso Real.abs (lhs - rhs) > err then
                          Real.compare (lhs, rhs)
                        else
                          let
                            val d = dSub (dMul (dSub (realToDyadic (#y r1), realToDyadic (#y l1)),
                                                dSub (realToDyadic (#x r2), realToDyadic (#x l2))),
                                          dMul (dSub (realToDyadic (#y r2), realToDyadic (#y l2)),
                                                dSub (realToDyadic (#x r1), realToDyadic (#x l1))))
                          in
                            if #1 d = zeroI then Int.compare (e1, e2)
                            else if #1 d > zeroI then GREATER
                            else LESS
                          end
                      end

                    (* AVL tree over active non-vertical edges eid in 0..ne-1. *)
                    val eParent = Array.array (ne, ~1)
                    val eLeft = Array.array (ne, ~1)
                    val eRight = Array.array (ne, ~1)
                    val eHeight = Array.array (ne, 1)
                    val eRoot = ref ~1

                    fun eH n = if n < 0 then 0 else Array.sub (eHeight, n)
                    fun eUpdH n =
                      if n < 0 then ()
                      else Array.update (eHeight, n, 1 + Int.max (eH (Array.sub (eLeft, n)), eH (Array.sub (eRight, n))))
                    fun eBf n = if n < 0 then 0 else eH (Array.sub (eLeft, n)) - eH (Array.sub (eRight, n))
                    fun eRepl (p, oldC, newC) =
                      (if p < 0 then eRoot := newC
                       else if Array.sub (eLeft, p) = oldC then Array.update (eLeft, p, newC)
                       else Array.update (eRight, p, newC);
                       if newC >= 0 then Array.update (eParent, newC, p) else ())
                    fun eRotR y =
                      let
                        val x = Array.sub (eLeft, y)
                        val t2 = Array.sub (eRight, x)
                        val p = Array.sub (eParent, y)
                      in
                        eRepl (p, y, x);
                        Array.update (eRight, x, y);
                        Array.update (eParent, y, x);
                        Array.update (eLeft, y, t2);
                        if t2 >= 0 then Array.update (eParent, t2, y) else ();
                        eUpdH y; eUpdH x; x
                      end
                    fun eRotL x =
                      let
                        val y = Array.sub (eRight, x)
                        val t2 = Array.sub (eLeft, y)
                        val p = Array.sub (eParent, x)
                      in
                        eRepl (p, x, y);
                        Array.update (eLeft, y, x);
                        Array.update (eParent, x, y);
                        Array.update (eRight, x, t2);
                        if t2 >= 0 then Array.update (eParent, t2, x) else ();
                        eUpdH x; eUpdH y; y
                      end
                    fun eRebal n =
                      if n < 0 then ()
                      else
                        let val () = eUpdH n val b = eBf n
                        in
                          if b > 1 then
                            (if eBf (Array.sub (eLeft, n)) < 0 then ignore (eRotL (Array.sub (eLeft, n))) else ();
                             eRebal (Array.sub (eParent, eRotR n)))
                          else if b < ~1 then
                            (if eBf (Array.sub (eRight, n)) > 0 then ignore (eRotR (Array.sub (eRight, n))) else ();
                             eRebal (Array.sub (eParent, eRotL n)))
                          else eRebal (Array.sub (eParent, n))
                        end
                    fun eMin n = if n < 0 then ~1 else let val l = Array.sub (eLeft, n) in if l < 0 then n else eMin l end
                    fun eMax n = if n < 0 then ~1 else let val r = Array.sub (eRight, n) in if r < 0 then n else eMax r end
                    fun ePrev n =
                      if n < 0 then ~1
                      else
                        let val l = Array.sub (eLeft, n)
                        in
                          if l >= 0 then eMax l
                          else
                            let fun up (c, p) = if p < 0 then ~1 else if Array.sub (eRight, p) = c then p else up (p, Array.sub (eParent, p))
                            in up (n, Array.sub (eParent, n)) end
                        end
                    fun eDelete eid =
                      let
                        val l = Array.sub (eLeft, eid)
                        val r = Array.sub (eRight, eid)
                      in
                        if l >= 0 andalso r >= 0 then
                          let
                            val succ = eMin r
                            val pSucc = Array.sub (eParent, succ)
                            val pEid = Array.sub (eParent, eid)
                            val cSucc = Array.sub (eRight, succ)
                          in
                            if pSucc = eid then
                              (eRepl (pEid, eid, succ);
                               Array.update (eLeft, succ, l);
                               Array.update (eParent, l, succ);
                               Array.update (eHeight, succ, Array.sub (eHeight, eid));
                               eRebal succ)
                            else
                              (eRepl (pSucc, succ, cSucc);
                               eRepl (pEid, eid, succ);
                               Array.update (eLeft, succ, l);
                               Array.update (eParent, l, succ);
                               Array.update (eRight, succ, r);
                               Array.update (eParent, r, succ);
                               Array.update (eHeight, succ, Array.sub (eHeight, eid));
                               eRebal pSucc)
                          end
                        else
                          let
                            val ch = if l >= 0 then l else r
                            val p = Array.sub (eParent, eid)
                          in
                            eRepl (p, eid, ch);
                            eRebal p
                          end
                      end

                    fun cmpEdgeAt (p0 : Geom2d.point, e1 : int, e2 : int) : order =
                      let
                        val (l2, r2) = edgePts e2
                        val oVal = orient2d (l2, r2, p0)
                      in
                        if oVal > 0.0 then GREATER
                        else if oVal < 0.0 then LESS
                        else cmpEdgeSlope (e1, e2)
                      end

                    fun eInsert (p0, eid) =
                      (Array.update (eParent, eid, ~1);
                       Array.update (eLeft, eid, ~1);
                       Array.update (eRight, eid, ~1);
                       Array.update (eHeight, eid, 1);
                       if !eRoot < 0 then eRoot := eid
                       else
                         let
                           fun go curr =
                             case cmpEdgeAt (p0, eid, curr) of
                               LESS =>
                                 let val l = Array.sub (eLeft, curr)
                                 in
                                   if l < 0 then (Array.update (eLeft, curr, eid); Array.update (eParent, eid, curr))
                                   else go l
                                 end
                             | _ =>
                                 let val r = Array.sub (eRight, curr)
                                 in
                                   if r < 0 then (Array.update (eRight, curr, eid); Array.update (eParent, eid, curr))
                                   else go r
                                 end
                         in
                           go (!eRoot);
                           eRebal eid
                         end)

                    fun ePredOfPoint (pt : Geom2d.point) : int =
                      let
                        fun go (curr, bestPred) =
                          if curr < 0 then bestPred
                          else
                            let
                              val (l, r) = edgePts curr
                              val oVal = orient2d (l, r, pt)
                            in
                              if oVal > 0.0 then go (Array.sub (eRight, curr), curr)
                              else go (Array.sub (eLeft, curr), bestPred)
                            end
                      in
                        go (!eRoot, ~1)
                      end

                    (* Group sweep events by x coordinate:
                       kind 0 = End non-vert, kind 1 = Start non-vert, kind 2 = Vert edge. *)
                    val sweepEvs =
                      let
                        fun collect (eid, acc) =
                          if eid >= ne then acc
                          else
                            let val (pl, pr) = edgePts eid
                            in
                              if edgeIsVert eid then
                                collect (eid + 1, (#x pl, 2, #y pl, eid) :: acc)
                              else
                                collect (eid + 1, (#x pr, 0, #y pr, eid) :: (#x pl, 1, #y pl, eid) :: acc)
                            end
                      in
                        mergeSort (fn ((x1, k1, y1, e1), (x2, k2, y2, e2)) =>
                          case Real.compare (x1, x2) of
                            EQUAL =>
                              (case Int.compare (k1, k2) of
                                 EQUAL =>
                                   (case Real.compare (y1, y2) of
                                      EQUAL =>
                                        if k1 = 1 andalso k2 = 1 then cmpEdgeSlope (e1, e2)
                                        else Int.compare (e1, e2)
                                    | oy => oy)
                               | ok => ok)
                          | ox => ox) (collect (0, []))
                      end

                    fun runSweepX [] = ()
                      | runSweepX (all as ((curX, _, _, _) :: _)) =
                          let
                            fun takeX ([], ends, starts, verts) = ([], ends, starts, verts)
                              | takeX (xs as ((x, k, _, eid) :: rest), ends, starts, verts) =
                                  if Real.== (x, curX) then
                                    if k = 0 then takeX (rest, eid :: ends, starts, verts)
                                    else if k = 1 then takeX (rest, ends, eid :: starts, verts)
                                    else takeX (rest, ends, starts, eid :: verts)
                                  else (xs, ends, starts, verts)
                            val (restEvs, endsRev, startsRev, vertsRev) = takeX (all, [], [], [])
                            val () = List.app eDelete endsRev
                            val () = List.app (fn eid =>
                              let
                                val (pl, _) = edgePts eid
                                val (_, _, da, db) = Vector.sub (uniqueEdges, eid)
                                val () = eInsert (pl, eid)
                                val pred = ePrev eid
                                val (ba, bb) =
                                  if pred < 0 then (0, 0)
                                  else (Array.sub (wA1, pred), Array.sub (wB1, pred))
                              in
                                Array.update (wA2, eid, ba);
                                Array.update (wB2, eid, bb);
                                Array.update (wA1, eid, ba + da);
                                Array.update (wB1, eid, bb + db)
                              end) (List.rev startsRev)
                            val () = List.app (fn eid =>
                              let
                                val (pl, pr) = edgePts eid
                                val (_, _, da, db) = Vector.sub (uniqueEdges, eid)
                                val mid = Geom2d.pt (#x pl, 0.5 * #y pl + 0.5 * #y pr)
                                val pred = ePredOfPoint mid
                                val (ra, rb) =
                                  if pred < 0 then (0, 0)
                                  else (Array.sub (wA1, pred), Array.sub (wB1, pred))
                              in
                                Array.update (wA2, eid, ra);
                                Array.update (wB2, eid, rb);
                                Array.update (wA1, eid, ra + da);
                                Array.update (wB1, eid, rb + db)
                              end) (List.rev vertsRev)
                          in
                            runSweepX restEvs
                          end
                    val () = runSweepX sweepEvs

                    fun opPred (inA, inB) =
                      case opKind of
                        OpUnion => inA orelse inB
                      | OpIntersect => inA andalso inB
                      | OpDiff => inA andalso (not inB)
                      | OpXor => inA <> inB

                    (* Collect surviving directed edges (u -> v). *)
                    val outEdges = ref ([] : (int * int) list)
                    fun filterEdges i =
                      if i >= ne then ()
                      else
                        let
                          val (u, v, _, _) = Vector.sub (uniqueEdges, i)
                          val res1 = opPred (Array.sub (wA1, i) > 0, Array.sub (wB1, i) > 0)
                          val res2 = opPred (Array.sub (wA2, i) > 0, Array.sub (wB2, i) > 0)
                        in
                          if res1 <> res2 then
                            if res1 then outEdges := (u, v) :: !outEdges
                            else outEdges := (v, u) :: !outEdges
                          else ();
                          filterEdges (i + 1)
                        end
                    val () = filterEdges 0
                  in
                    case !outEdges of
                      [] => []
                    | dirEdges =>
                        let
                          val nV = Vector.length canonPts
                          val outArr = Array.array (nV, [] : (int * int) list)
                          val dirVec = Vector.fromList dirEdges
                          val nDir = Vector.length dirVec
                          val edgeUsed = Array.array (nDir, false)
                          val () = Vector.appi (fn (eid, (u, v)) =>
                            Array.update (outArr, u, (v, eid) :: Array.sub (outArr, u))) dirVec

                          (* Sort outgoing edges at each vertex by CCW angle around vertex for clean lookup. *)
                          fun cwAngleFromBack (prevPt : Geom2d.point, curPt : Geom2d.point, nextPt : Geom2d.point) : real =
                            let
                              val bx = #x prevPt - #x curPt
                              val by = #y prevPt - #y curPt
                              val fx = #x nextPt - #x curPt
                              val fy = #y nextPt - #y curPt
                              val crossV = bx * fy - by * fx
                              val dotV = bx * fx + by * fy
                              (* CCW angle from back to fwd in [0, 2pi), so CW angle = 2pi - ccw. *)
                              val ang = Math.atan2 (crossV, dotV)
                              val ccw = if ang <= 0.0 then ang + 2.0 * Math.pi else ang
                            in
                              2.0 * Math.pi - ccw
                            end

                          val rawCycles = ref ([] : int list list)
                          fun traceFrom (startEid, startU, startV) =
                            let
                              val () = Array.update (edgeUsed, startEid, true)
                              fun step (prevU, curV, acc) =
                                if curV = startU then List.rev acc
                                else
                                  let
                                    val cands = List.filter (fn (_, eid) => not (Array.sub (edgeUsed, eid)))
                                                            (Array.sub (outArr, curV))
                                  in
                                    case cands of
                                      [] => []
                                    | _ =>
                                        let
                                          val pPrev = Vector.sub (canonPts, prevU)
                                          val pCur = Vector.sub (canonPts, curV)
                                          fun pickBest ([], best) = best
                                            | pickBest ((w, eid) :: rest, best as (_, _, bestAng)) =
                                                let val ang = cwAngleFromBack (pPrev, pCur, Vector.sub (canonPts, w))
                                                in if ang < bestAng then pickBest (rest, (w, eid, ang)) else pickBest (rest, best) end
                                          val (w0, eid0) = hd cands
                                          val ang0 = cwAngleFromBack (pPrev, pCur, Vector.sub (canonPts, w0))
                                          val (bestW, bestEid, _) = pickBest (tl cands, (w0, eid0, ang0))
                                        in
                                          Array.update (edgeUsed, bestEid, true);
                                          step (curV, bestW, curV :: acc)
                                        end
                                  end
                              val cyc = step (startU, startV, [startU])
                            in
                              if List.length cyc >= 3 then rawCycles := cyc :: !rawCycles else ()
                            end

                          fun traceAll eid =
                            if eid >= nDir then ()
                            else
                              (if not (Array.sub (edgeUsed, eid)) then
                                 let val (u, v) = Vector.sub (dirVec, eid)
                                 in traceFrom (eid, u, v) end
                               else ();
                               traceAll (eid + 1))
                          val () = traceAll 0

                          (* Split any pinched cycle with repeated vertices into simple sub-cycles. *)
                          val stackPos = Array.array (nV, ~1)
                          val simpleCycles = ref ([] : int list list)

                          fun splitPinched (cyc : int list) : unit =
                            let
                              val stk = ref ([] : int list)
                              val depth = ref 0
                              fun clearArr [] = ()
                                | clearArr (v :: vs) = (Array.update (stackPos, v, ~1); clearArr vs)
                              fun popUntil (targetPos, acc) =
                                if !depth <= targetPos then acc
                                else
                                  let
                                    val top = hd (!stk)
                                  in
                                    stk := tl (!stk);
                                    depth := !depth - 1;
                                    Array.update (stackPos, top, ~1);
                                    popUntil (targetPos, top :: acc)
                                  end
                              fun walk [] =
                                    let val rem = List.rev (!stk)
                                    in
                                      clearArr rem;
                                      if List.length rem >= 3 then simpleCycles := rem :: !simpleCycles else ()
                                    end
                                | walk (v :: vs) =
                                    let val p = Array.sub (stackPos, v)
                                    in
                                      if p >= 0 then
                                        let
                                          val popped = popUntil (p + 1, [])
                                          val subCyc = v :: popped
                                        in
                                          if List.length subCyc >= 3 then simpleCycles := subCyc :: !simpleCycles else ();
                                          walk vs
                                        end
                                      else
                                        (Array.update (stackPos, v, !depth);
                                         stk := v :: !stk;
                                         depth := !depth + 1;
                                         walk vs)
                                    end
                            in
                              walk cyc
                            end

                          val () = List.app splitPinched (!rawCycles)

                          (* Classify simple cycles into CCW exteriors and CW holes. *)
                          val exts = ref ([] : (Geom2d.point vector * real * Geom2d.box) list)
                          val holeRings = ref ([] : (Geom2d.point vector * real * Geom2d.box) list)
                          val () = List.app (fn idCyc =>
                            let
                              val pts = cleanOutputRing (List.map (fn id => Vector.sub (canonPts, id)) idCyc)
                            in
                              if List.length pts < 3 then ()
                              else
                                let
                                  val area = polygonSignedArea pts
                                  val vec = Vector.fromList pts
                                  val bx = ringBox vec
                                in
                                  if area > 0.0 then exts := (vec, area, bx) :: !exts
                                  else if area < 0.0 then holeRings := (vec, Real.abs area, bx) :: !holeRings
                                  else ()
                                end
                            end) (!simpleCycles)

                          val extVec = Vector.fromList (!exts)
                          val nExt = Vector.length extVec
                        in
                          if nExt = 0 then []
                          else
                            let
                              val extRtree =
                                Geom2dSpatial.bulkLoadRtree (Vector.tabulate (nExt, fn i => (i, #3 (Vector.sub (extVec, i)))))
                              val holesForExt = Array.array (nExt, [] : Geom2d.point vector list)

                              fun pickTestPt (ring : Geom2d.point vector) : Geom2d.point =
                                let
                                  val a = Vector.sub (ring, 0)
                                  val b = Vector.sub (ring, 1)
                                in
                                  Geom2d.pt (0.5 * #x a + 0.5 * #x b, 0.5 * #y a + 0.5 * #y b)
                                end

                              fun assignHole (hVec, hArea, hBox) =
                                let
                                  val cands = Geom2dSpatial.queryRtreeBox (extRtree, hBox)
                                  val testPt = pickTestPt hVec
                                  fun findBest ([], bestOpt) = bestOpt
                                    | findBest (ei :: rest, bestOpt) =
                                        let
                                          val (eVec, eArea, _) = Vector.sub (extVec, ei)
                                        in
                                          if eArea <= hArea then findBest (rest, bestOpt)
                                          else
                                            case ringPip (eVec, testPt) of
                                              Outside => findBest (rest, bestOpt)
                                            | _ =>
                                                (* Verify interior or boundary doesn't reject: check another edge midpoint if Boundary *)
                                                let
                                                  val insideOk =
                                                    case ringPip (eVec, testPt) of
                                                      Inside => true
                                                    | Outside => false
                                                    | Boundary =>
                                                        (* If edge midpoint is on boundary, check a third vertex/midpoint *)
                                                        let
                                                          val k = Vector.length hVec
                                                          fun anyIn i =
                                                            if i >= k then true
                                                            else
                                                              let
                                                                val p = Vector.sub (hVec, i)
                                                                val q = Vector.sub (hVec, (i + 1) mod k)
                                                                val m = Geom2d.pt (0.5 * #x p + 0.5 * #x q, 0.5 * #y p + 0.5 * #y q)
                                                              in
                                                                case ringPip (eVec, m) of
                                                                  Inside => true
                                                                | Outside => false
                                                                | Boundary => anyIn (i + 1)
                                                              end
                                                        in
                                                          anyIn 1
                                                        end
                                                in
                                                  if not insideOk then findBest (rest, bestOpt)
                                                  else
                                                    case bestOpt of
                                                      NONE => findBest (rest, SOME (ei, eArea))
                                                    | SOME (_, bArea) =>
                                                        if eArea < bArea then findBest (rest, SOME (ei, eArea))
                                                        else findBest (rest, bestOpt)
                                                end
                                        end
                                in
                                  case findBest (cands, NONE) of
                                    SOME (ei, _) => Array.update (holesForExt, ei, hVec :: Array.sub (holesForExt, ei))
                                  | NONE => ()
                                end

                              val () = List.app assignHole (!holeRings)
                            in
                              List.tabulate (nExt, fn i => {
                                exterior = #1 (Vector.sub (extVec, i)),
                                holes = Vector.fromList (List.rev (Array.sub (holesForExt, i)))
                              })
                            end
                        end
                  end
              end
          end
    end

  fun polygonUnion (a, b) = runPolygonBool (OpUnion, a, b)
  fun polygonIntersect (a, b) = runPolygonBool (OpIntersect, a, b)
  fun polygonDiff (a, b) = runPolygonBool (OpDiff, a, b)
  fun polygonXor (a, b) = runPolygonBool (OpXor, a, b)

  (* ---- Constrained earcut triangulation with holes ---- *)

  fun triangulatePolygon ({exterior, holes} : polygon_with_holes) : {
    points : Geom2d.point vector,
    triangles : (int * int * int) vector
  } =
    let
      fun ringSignedArea2 (pts : Geom2d.point list) : real =
        case pts of
          p0 :: p1 :: p2 :: rest =>
            let
              fun go (_, [], acc) = acc
                | go (a, b :: bs, acc) = go (b, bs, acc + orient2d (p0, a, b))
            in
              go (p1, p2 :: rest, 0.0)
            end
        | _ => 0.0

      fun cleanRing (wantCCW : bool, ring : Geom2d.point vector) : Geom2d.point list =
        let
          val n = Vector.length ring
          fun collect (i, acc) =
            if i >= n then List.rev acc
            else
              let val p = Vector.sub (ring, i)
              in if Geom2d.isFinitePoint p then collect (i + 1, p :: acc) else collect (i + 1, acc) end
          val pts = dedupPolyAdj (collect (0, []))
        in
          if List.length pts < 3 then []
          else
            let val a2 = ringSignedArea2 pts
            in
              if Real.== (a2, 0.0) then []
              else if (wantCCW andalso a2 < 0.0) orelse ((not wantCCW) andalso a2 > 0.0) then
                List.rev pts
              else pts
            end
        end

      val extPts = cleanRing (true, exterior)
    in
      if List.length extPts < 3 then
        {points = Vector.fromList [], triangles = Vector.fromList []}
      else
        let
          val numRawHoles = Vector.length holes
          fun collectHoles (i, acc) =
            if i >= numRawHoles then List.rev acc
            else
              let val hPts = cleanRing (false, Vector.sub (holes, i))
              in
                if List.length hPts < 3 then collectHoles (i + 1, acc)
                else collectHoles (i + 1, hPts :: acc)
              end
          val cleanHoles = collectHoles (0, [])

          fun gatherPts ([], idx, accPts, accRings) =
                (Vector.fromList (List.rev accPts), List.rev accRings)
            | gatherPts (ring :: rest, idx, accPts, accRings) =
                let
                  fun step ([], k, ap, ai) = (k, ap, List.rev ai)
                    | step (p :: ps, k, ap, ai) = step (ps, k + 1, p :: ap, k :: ai)
                  val (nextIdx, accPts', ringIdxs) = step (ring, idx, accPts, [])
                in
                  gatherPts (rest, nextIdx, accPts', ringIdxs :: accRings)
                end

          val (points, allRingIdxs) = gatherPts (extPts :: cleanHoles, 0, [], [])
          val extIdxs = hd allRingIdxs
          val holeIdxLists = tl allRingIdxs
          val initCount = Vector.length points + 2 * List.length holeIdxLists + 32

          val nCap = ref (Int.max (64, initCount))
          val nPt = ref (Array.array (!nCap, 0))
          val nPrev = ref (Array.array (!nCap, ~1))
          val nNext = ref (Array.array (!nCap, ~1))
          val nAlive = ref (Array.array (!nCap, false))
          val nSize = ref 0

          fun ensureNodeCap () =
            if !nSize < !nCap then ()
            else
              let
                val oldCap = !nCap
                val newCap = oldCap * 2
                val np = Array.array (newCap, 0)
                val npr = Array.array (newCap, ~1)
                val nnx = Array.array (newCap, ~1)
                val nal = Array.array (newCap, false)
                fun cp i =
                  if i >= oldCap then ()
                  else
                    (Array.update (np, i, Array.sub (!nPt, i));
                     Array.update (npr, i, Array.sub (!nPrev, i));
                     Array.update (nnx, i, Array.sub (!nNext, i));
                     Array.update (nal, i, Array.sub (!nAlive, i));
                     cp (i + 1))
              in
                cp 0;
                nCap := newCap;
                nPt := np;
                nPrev := npr;
                nNext := nnx;
                nAlive := nal
              end

          fun newNode (ptIdx : int) : int =
            let
              val () = ensureNodeCap ()
              val id = !nSize
            in
              nSize := id + 1;
              Array.update (!nPt, id, ptIdx);
              Array.update (!nPrev, id, id);
              Array.update (!nNext, id, id);
              Array.update (!nAlive, id, true);
              id
            end

          fun ptIdxOf u = Array.sub (!nPt, u)
          fun ptOf u = Vector.sub (points, Array.sub (!nPt, u))
          fun prevOf u = Array.sub (!nPrev, u)
          fun nextOf u = Array.sub (!nNext, u)
          fun setPrev (u, p) = Array.update (!nPrev, u, p)
          fun setNext (u, n) = Array.update (!nNext, u, n)

          fun removeNode u =
            let
              val p = prevOf u
              val n = nextOf u
            in
              setNext (p, n);
              setPrev (n, p);
              Array.update (!nAlive, u, false)
            end

          fun buildCycle (idxs : int list) : int =
            case idxs of
              [] => ~1
            | firstIdx :: rest =>
                let
                  val head = newNode firstIdx
                  fun link (prevNode, []) = (setNext (prevNode, head); setPrev (head, prevNode); head)
                    | link (prevNode, i :: is) =
                        let val cur = newNode i
                        in
                          setNext (prevNode, cur);
                          setPrev (cur, prevNode);
                          link (cur, is)
                        end
                in
                  link (head, rest)
                end

          fun sameDirCollinear (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : bool =
            let
              val dx1 = #x b - #x a
              val dy1 = #y b - #y a
              val dx2 = #x c - #x b
              val dy2 = #y c - #y b
            in
              if Real.abs dx1 >= Real.abs dy1 then
                (dx1 > 0.0 andalso dx2 > 0.0) orelse (dx1 < 0.0 andalso dx2 < 0.0)
              else
                (dy1 > 0.0 andalso dy2 > 0.0) orelse (dy1 < 0.0 andalso dy2 < 0.0)
            end

          fun inConeStrict (prevP : Geom2d.point, p : Geom2d.point, nextP : Geom2d.point, q : Geom2d.point) : bool =
            let val turn = orient2d (prevP, p, nextP)
            in
              if turn > 0.0 then
                orient2d (prevP, p, q) > 0.0 andalso orient2d (p, nextP, q) > 0.0
              else if turn < 0.0 then
                orient2d (prevP, p, q) > 0.0 orelse orient2d (p, nextP, q) > 0.0
              else if sameDirCollinear (prevP, p, nextP) then
                orient2d (prevP, p, q) > 0.0
              else false
            end

          fun inConeClosed (prevP : Geom2d.point, p : Geom2d.point, nextP : Geom2d.point, q : Geom2d.point) : bool =
            let val turn = orient2d (prevP, p, nextP)
            in
              if turn > 0.0 then
                orient2d (prevP, p, q) >= 0.0 andalso orient2d (p, nextP, q) >= 0.0
              else if turn < 0.0 then
                orient2d (prevP, p, q) >= 0.0 orelse orient2d (p, nextP, q) >= 0.0
              else if sameDirCollinear (prevP, p, nextP) then
                orient2d (prevP, p, q) >= 0.0
              else
                let
                  val bx = #x prevP - #x p
                  val by = #y prevP - #y p
                  val qx = #x q - #x p
                  val qy = #y q - #y p
                  val sameRay =
                    if Real.abs bx >= Real.abs by then
                      (bx > 0.0 andalso qx >= 0.0) orelse (bx < 0.0 andalso qx <= 0.0)
                    else
                      (by > 0.0 andalso qy >= 0.0) orelse (by < 0.0 andalso qy <= 0.0)
                in
                  Real.== (orient2d (prevP, p, q), 0.0) andalso sameRay
                end
            end

          fun pointInClosedTri (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : bool =
            let
              val (t0, t1, t2) = if orient2d (a, b, c) >= 0.0 then (a, b, c) else (a, c, b)
            in
              orient2d (t0, t1, p) >= 0.0
              andalso orient2d (t1, t2, p) >= 0.0
              andalso orient2d (t2, t0, p) >= 0.0
            end

          val extHead = buildCycle extIdxs

          (* Locate rightmost vertex of each hole and sort descending by (x, y). *)
          fun rightmostInHole (hHead : int) : int * Geom2d.point =
            let
              fun scan (cur, bestN, bestP : Geom2d.point) =
                let
                  val p = ptOf cur
                  val better =
                    #x p > #x bestP orelse (Real.== (#x p, #x bestP) andalso #y p > #y bestP)
                  val (bestN', bestP') = if better then (cur, p) else (bestN, bestP)
                  val nxt = nextOf cur
                in
                  if nxt = hHead then (bestN', bestP')
                  else scan (nxt, bestN', bestP')
                end
            in
              scan (nextOf hHead, hHead, ptOf hHead)
            end

          val holeNodes =
            mergeSort (fn ((_, p1 : Geom2d.point), (_, p2 : Geom2d.point)) =>
              case Real.compare (#x p2, #x p1) of
                EQUAL => Real.compare (#y p2, #y p1)
              | ord => ord)
              (List.map (fn hIdxs => rightmostInHole (buildCycle hIdxs)) holeIdxLists)

          fun disambiguateNode (head : int, fallbackNode : int, towardsPt : Geom2d.point) : int =
            let
              val targetPt = ptOf fallbackNode
              fun scan (cur, strictOpt, closedOpt) =
                let
                  val (strictOpt', closedOpt') =
                    if samePt (ptOf cur, targetPt) then
                      let
                        val pp = ptOf (prevOf cur)
                        val np = ptOf (nextOf cur)
                        val s =
                          case strictOpt of
                            SOME _ => strictOpt
                          | NONE => if inConeStrict (pp, targetPt, np, towardsPt) then SOME cur else NONE
                        val c =
                          case closedOpt of
                            SOME _ => closedOpt
                          | NONE => if inConeClosed (pp, targetPt, np, towardsPt) then SOME cur else NONE
                      in
                        (s, c)
                      end
                    else (strictOpt, closedOpt)
                  val nxt = nextOf cur
                in
                  if nxt = head then (strictOpt', closedOpt')
                  else scan (nxt, strictOpt', closedOpt')
                end
              val (strictOpt, closedOpt) = scan (head, NONE, NONE)
            in
              case strictOpt of
                SOME w => w
              | NONE => (case closedOpt of SOME w => w | NONE => fallbackNode)
            end

          datatype bridge_target =
              BridgeVertex of int
            | BridgeSplitEdge of int * int

          fun findBridgeTarget (head : int, nodeM : int, ptM : Geom2d.point) : bridge_target =
            let
              val mx = #x ptM
              val my = #y ptM

              (* Check exact vertex coincidence first. *)
              fun findSame cur =
                if samePt (ptOf cur, ptM) then SOME cur
                else
                  let val nxt = nextOf cur
                  in if nxt = head then NONE else findSame nxt end

              (* Otherwise check if ptM lies strictly inside an existing edge (u, v). *)
              fun findOnEdge (cur, fallbackOpt) =
                let
                  val nxt = nextOf cur
                  val pu = ptOf cur
                  val pv = ptOf nxt
                in
                  if not (samePt (ptM, pu)) andalso not (samePt (ptM, pv))
                     andalso pointOnSeg (ptM, pu, pv) then
                    let
                      val mNextP = ptOf (nextOf nodeM)
                      val mPrevP = ptOf (prevOf nodeM)
                      val goodSide =
                        orient2d (pu, pv, mNextP) >= 0.0
                        andalso orient2d (pu, pv, mPrevP) >= 0.0
                    in
                      if goodSide then SOME (cur, nxt)
                      else
                        let val fb = case fallbackOpt of NONE => SOME (cur, nxt) | _ => fallbackOpt
                        in if nxt = head then fb else findOnEdge (nxt, fb) end
                    end
                  else if nxt = head then fallbackOpt
                  else findOnEdge (nxt, fallbackOpt)
                end

              fun scanUpwardEdges (cur, bestOpt) =
                let
                  val nxt = nextOf cur
                  val pu = ptOf cur
                  val pv = ptOf nxt
                  val bestOpt' =
                    if #y pu <= my andalso my <= #y pv andalso #y pu < #y pv
                       andalso orient2d (pu, pv, ptM) >= 0.0 then
                      let
                        val ix =
                          if Real.== (#y pu, my) then #x pu
                          else if Real.== (#y pv, my) then #x pv
                          else #x pu + (my - #y pu) * (#x pv - #x pu) / (#y pv - #y pu)
                        val isVtxHit = Real.== (#y pu, my) orelse Real.== (#y pv, my)
                      in
                        case bestOpt of
                          NONE => SOME (cur, nxt, ix, isVtxHit)
                        | SOME (_, _, bIx, bVtx) =>
                            if ix < bIx orelse (Real.== (ix, bIx) andalso isVtxHit andalso not bVtx) then
                              SOME (cur, nxt, ix, isVtxHit)
                            else bestOpt
                      end
                    else bestOpt
                in
                  if nxt = head then bestOpt'
                  else scanUpwardEdges (nxt, bestOpt')
                end
            in
              case findSame head of
                SOME w =>
                  let
                    val w1 = disambiguateNode (head, w, ptOf (nextOf nodeM))
                  in
                    if inConeStrict (ptOf (prevOf w1), ptOf w1, ptOf (nextOf w1), ptOf (nextOf nodeM)) then
                      BridgeVertex w1
                    else
                      BridgeVertex (disambiguateNode (head, w1, ptOf (prevOf nodeM)))
                  end
              | NONE =>
                  (case findOnEdge (head, NONE) of
                     SOME (u, v) => BridgeSplitEdge (u, v)
                   | NONE =>
                       (case scanUpwardEdges (head, NONE) of
                          SOME (u, v, ix, _) =>
                            let
                              val pu = ptOf u
                              val pv = ptOf v
                              val (ptI, candP) =
                                if Real.== (#y pu, my) then (pu, u)
                                else if Real.== (#y pv, my) then (pv, v)
                                else (Geom2d.pt (ix, my), if #x pu >= #x pv then u else v)
                              val ptP = ptOf candP
                            in
                              if samePt (ptI, ptP) then
                                BridgeVertex (disambiguateNode (head, candP, ptM))
                              else
                                let
                                  val upperSide = #y ptP > my
                                  fun betterReflex (rNode, bestR) =
                                    let
                                      val pr = ptOf rNode
                                      val pb = ptOf bestR
                                      val oAngle = orient2d (ptM, pr, pb)
                                    in
                                      if Real.== (oAngle, 0.0) then
                                        Geom2d.dist (ptM, pr) < Geom2d.dist (ptM, pb)
                                      else if upperSide then oAngle > 0.0
                                      else oAngle < 0.0
                                    end
                                  fun scanReflex (cur, bestOpt) =
                                    let
                                      val pr = ptOf cur
                                      val bestOpt' =
                                        if cur <> u andalso cur <> v
                                           andalso not (samePt (pr, ptI))
                                           andalso not (samePt (pr, ptP))
                                           andalso not (samePt (pr, ptM)) then
                                          let
                                            val pp = ptOf (prevOf cur)
                                            val np = ptOf (nextOf cur)
                                          in
                                            if orient2d (pp, pr, np) <= 0.0
                                               andalso pointInClosedTri (pr, ptM, ptI, ptP) then
                                              case bestOpt of
                                                NONE => SOME cur
                                              | SOME b => if betterReflex (cur, b) then SOME cur else bestOpt
                                            else bestOpt
                                          end
                                        else bestOpt
                                      val nxt = nextOf cur
                                    in
                                      if nxt = head then bestOpt'
                                      else scanReflex (nxt, bestOpt')
                                    end
                                  val chosen =
                                    case scanReflex (head, NONE) of
                                      SOME r => r
                                    | NONE => candP
                                in
                                  BridgeVertex (disambiguateNode (head, chosen, ptM))
                                end
                            end
                        | NONE =>
                            (* Fallback for malformed holes outside exterior: nearest vertex. *)
                            let
                              fun scanNearest (cur, bestN, bestD) =
                                let
                                  val d = Geom2d.dist (ptOf cur, ptM)
                                  val (bn, bd) = if d < bestD then (cur, d) else (bestN, bestD)
                                  val nxt = nextOf cur
                                in
                                  if nxt = head then bn else scanNearest (nxt, bn, bd)
                                end
                            in
                              BridgeVertex (disambiguateNode (head, scanNearest (nextOf head, head, Geom2d.dist (ptOf head, ptM)), ptM))
                            end))
            end

          fun bridgeHole (nodeM : int, ptM : Geom2d.point) : unit =
            case findBridgeTarget (extHead, nodeM, ptM) of
              BridgeSplitEdge (u, v) =>
                let
                  val mPrev = prevOf nodeM
                  val mCopy = newNode (ptIdxOf nodeM)
                in
                  setNext (u, nodeM);
                  setPrev (nodeM, u);
                  setNext (mPrev, mCopy);
                  setPrev (mCopy, mPrev);
                  setNext (mCopy, v);
                  setPrev (v, mCopy)
                end
            | BridgeVertex nodeP =>
                let
                  val pNext = nextOf nodeP
                  val mPrev = prevOf nodeM
                  val pCopy = newNode (ptIdxOf nodeP)
                  val mCopy = newNode (ptIdxOf nodeM)
                in
                  setNext (nodeP, nodeM);
                  setPrev (nodeM, nodeP);
                  setNext (mPrev, mCopy);
                  setPrev (mCopy, mPrev);
                  setNext (mCopy, pCopy);
                  setPrev (pCopy, mCopy);
                  setNext (pCopy, pNext);
                  setPrev (pNext, pCopy)
                end

          val () = List.app bridgeHole holeNodes

          (* ---- Earcut triangulation with exact orient2d and multi-pass fallback ---- *)

          val tris = ref ([] : (int * int * int) list)

          fun emitTri (a, b, c) =
            let
              val ia = ptIdxOf a
              val ib = ptIdxOf b
              val ic = ptIdxOf c
            in
              if ia <> ib andalso ib <> ic andalso ic <> ia
                 andalso orient2d (Vector.sub (points, ia), Vector.sub (points, ib), Vector.sub (points, ic)) > 0.0 then
                tris := (ia, ib, ic) :: !tris
              else ()
            end

          fun segsProperlyCross (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point, d : Geom2d.point) : bool =
            let
              val o1 = orient2d (a, b, c)
              val o2 = orient2d (a, b, d)
              val o3 = orient2d (c, d, a)
              val o4 = orient2d (c, d, b)
            in
              ((o1 > 0.0 andalso o2 < 0.0) orelse (o1 < 0.0 andalso o2 > 0.0))
              andalso ((o3 > 0.0 andalso o4 < 0.0) orelse (o3 < 0.0 andalso o4 > 0.0))
            end

          fun isEar (ear : int) : bool =
            let
              val a = prevOf ear
              val b = ear
              val c = nextOf ear
              val pa = ptOf a
              val pb = ptOf b
              val pc = ptOf c
            in
              if orient2d (pa, pb, pc) <= 0.0 then false
              else
                let
                  val minX = Real.min (#x pa, Real.min (#x pb, #x pc))
                  val maxX = Real.max (#x pa, Real.max (#x pb, #x pc))
                  val minY = Real.min (#y pa, Real.min (#y pb, #y pc))
                  val maxY = Real.max (#y pa, Real.max (#y pb, #y pc))
                  val g = Geom2d.pt ((#x pa + #x pb + #x pc) / 3.0,
                                   (#y pa + #y pb + #y pc) / 3.0)
                  val g2 = Geom2d.pt ((#x pa + #x pb + 2.0 * #x pc) / 4.0,
                                    (#y pa + #y pb + 2.0 * #y pc) / 4.0)
                  val g3 = Geom2d.pt ((2.0 * #x pa + #x pb + #x pc) / 4.0,
                                    (2.0 * #y pa + #y pb + #y pc) / 4.0)

                  fun strictlyInTri (q : Geom2d.point) : bool =
                    orient2d (pa, pb, q) > 0.0
                    andalso orient2d (pb, pc, q) > 0.0
                    andalso orient2d (pc, pa, q) > 0.0

                  fun segEntersTri (pp : Geom2d.point, q : Geom2d.point) : bool =
                    if samePt (pp, q) then false
                    else if pointInClosedTri (q, pa, pb, pc) then
                      strictlyInTri (Geom2d.pt (0.5 * (#x pp + #x q), 0.5 * (#y pp + #y q)))
                    else
                      segsProperlyCross (pp, q, pa, pb)
                      orelse segsProperlyCross (pp, q, pb, pc)
                      orelse segsProperlyCross (pp, q, pc, pa)
                      orelse (not (samePt (pp, pa)) andalso pointOnSeg (pa, pp, q)
                              andalso strictlyInTri (Geom2d.pt (0.5 * (#x pp + #x pa), 0.5 * (#y pp + #y pa))))
                      orelse (not (samePt (pp, pb)) andalso pointOnSeg (pb, pp, q)
                              andalso strictlyInTri (Geom2d.pt (0.5 * (#x pp + #x pb), 0.5 * (#y pp + #y pb))))
                      orelse (not (samePt (pp, pc)) andalso pointOnSeg (pc, pp, q)
                              andalso strictlyInTri (Geom2d.pt (0.5 * (#x pp + #x pc), 0.5 * (#y pp + #y pc))))

                  fun checkRest p =
                    if p = a then true
                    else
                      let val pp = ptOf p
                      in
                        if #x pp >= minX andalso #x pp <= maxX
                           andalso #y pp >= minY andalso #y pp <= maxY then
                          let
                            val o1 = orient2d (pa, pb, pp)
                            val o2 = orient2d (pb, pc, pp)
                            val o3 = orient2d (pc, pa, pp)
                          in
                            if o1 >= 0.0 andalso o2 >= 0.0 andalso o3 >= 0.0 then
                              if o1 > 0.0 andalso o2 > 0.0 andalso o3 > 0.0 then false
                              else if Real.== (o3, 0.0)
                                      andalso not (samePt (pp, pc) orelse samePt (pp, pa)) then false
                              else
                                let
                                  val pPrev = ptOf (prevOf p)
                                  val pNext = ptOf (nextOf p)
                                  val hitsInside =
                                    inConeStrict (pPrev, pp, pNext, g)
                                    orelse inConeStrict (pPrev, pp, pNext, g2)
                                    orelse inConeStrict (pPrev, pp, pNext, g3)
                                    orelse segEntersTri (pp, pPrev)
                                    orelse segEntersTri (pp, pNext)
                                in
                                  if hitsInside then false
                                  else checkRest (nextOf p)
                                end
                            else checkRest (nextOf p)
                          end
                        else checkRest (nextOf p)
                      end
                in
                  checkRest (nextOf c)
                end
            end

          fun cleanDups (startNode : int) : int =
            let
              fun loop (cur, stop) =
                if cur = nextOf cur orelse nextOf cur = prevOf cur then cur
                else
                  let val nxt = nextOf cur
                  in
                    if samePt (ptOf cur, ptOf nxt) then
                      (removeNode cur;
                       loop (nxt, nxt))
                    else if nxt = stop then stop
                    else loop (nxt, stop)
                  end
            in
              loop (startNode, startNode)
            end

          fun cleanSpikes (startNode : int) : int =
            let
              fun loop (cur, stop) =
                if cur = nextOf cur orelse nextOf cur = prevOf cur then cur
                else
                  let
                    val p = prevOf cur
                    val nxt = nextOf cur
                    val pp = ptOf p
                    val pc = ptOf cur
                    val pn = ptOf nxt
                  in
                    if samePt (pc, pn) then
                      (removeNode cur; loop (nxt, nxt))
                    else if Real.== (orient2d (pp, pc, pn), 0.0) andalso not (sameDirCollinear (pp, pc, pn)) then
                      (removeNode cur; loop (nxt, nxt))
                    else if nxt = stop then stop
                    else loop (nxt, stop)
                  end
            in
              loop (startNode, startNode)
            end

          fun cureLocalIntersections (startNode : int) : int =
            let
              fun loop (cur, stop) =
                let
                  val a = cur
                  val b = nextOf a
                  val c = nextOf b
                  val d = nextOf c
                in
                  if a = c orelse a = d then cur
                  else if not (samePt (ptOf a, ptOf d))
                          andalso segsProperlyCross (ptOf a, ptOf b, ptOf c, ptOf d) then
                    (if orient2d (ptOf a, ptOf b, ptOf d) > 0.0 then emitTri (a, b, d)
                     else emitTri (a, c, d);
                     removeNode b;
                     removeNode c;
                     loop (a, a))
                  else if b = stop then stop
                  else loop (b, stop)
                end
            in
              loop (startNode, startNode)
            end

          fun diagonalValid (a : int, b : int) : bool =
            let
              val pa = ptOf a
              val pb = ptOf b
            in
              if samePt (pa, pb) then false
              else if not (inConeStrict (ptOf (prevOf a), pa, ptOf (nextOf a), pb)) then false
              else if not (inConeStrict (ptOf (prevOf b), pb, ptOf (nextOf b), pa)) then false
              else
                let
                  val minAx = Real.min (#x pa, #x pb)
                  val maxAx = Real.max (#x pa, #x pb)
                  val minAy = Real.min (#y pa, #y pb)
                  val maxAy = Real.max (#y pa, #y pb)
                  fun scanEdges cur =
                    let
                      val nxt = nextOf cur
                      val ok =
                        if cur = a orelse cur = b orelse nxt = a orelse nxt = b then true
                        else
                          let
                            val pc = ptOf cur
                            val pd = ptOf nxt
                          in
                            if samePt (pc, pa) orelse samePt (pc, pb) then
                              not (pointOnSeg (pd, pa, pb) orelse (Real.== (orient2d (pa, pb, pd), 0.0) andalso pointOnSeg (pb, pa, pd)))
                            else if samePt (pd, pa) orelse samePt (pd, pb) then
                              not (pointOnSeg (pc, pa, pb) orelse (Real.== (orient2d (pa, pb, pc), 0.0) andalso pointOnSeg (pb, pa, pc)))
                            else if Real.max (#x pc, #x pd) < minAx orelse Real.min (#x pc, #x pd) > maxAx
                                    orelse Real.max (#y pc, #y pd) < minAy orelse Real.min (#y pc, #y pd) > maxAy then
                              true
                            else
                              let
                                val o1 = orient2d (pa, pb, pc)
                                val o2 = orient2d (pa, pb, pd)
                                val o3 = orient2d (pc, pd, pa)
                                val o4 = orient2d (pc, pd, pb)
                              in
                                if Real.== (o1, 0.0) andalso Real.== (o2, 0.0)
                                   andalso Real.== (o3, 0.0) andalso Real.== (o4, 0.0) then
                                  false
                                else
                                  not (((o1 >= 0.0 andalso o2 <= 0.0) orelse (o1 <= 0.0 andalso o2 >= 0.0))
                                       andalso ((o3 >= 0.0 andalso o4 <= 0.0) orelse (o3 <= 0.0 andalso o4 >= 0.0)))
                              end
                          end
                    in
                      if not ok then false
                      else if nxt = a then true
                      else scanEdges nxt
                    end
                in
                  scanEdges a
                end
            end

          fun findSplitPair (startNode : int) : (int * int) option =
            let
              fun outer a =
                let
                  fun inner b =
                    if b = prevOf a then NONE
                    else if diagonalValid (a, b) then SOME (a, b)
                    else inner (nextOf b)
                in
                  case inner (nextOf (nextOf a)) of
                    SOME pair => SOME pair
                  | NONE =>
                      let val na = nextOf a
                      in if na = startNode then NONE else outer na end
                end
            in
              if nextOf startNode = startNode orelse nextOf (nextOf startNode) = startNode then NONE
              else outer startNode
            end

          fun loopAllCollinear (startNode : int) : bool =
            let
              fun scan cur =
                let val nxt = nextOf cur
                in
                  if not (Real.== (orient2d (ptOf (prevOf cur), ptOf cur, ptOf nxt), 0.0)) then false
                  else if nxt = startNode then true
                  else scan nxt
                end
            in
              scan startNode
            end

          fun forceBestConvexEar (startNode : int) : int =
            let
              fun scan (cur, bestOpt) =
                let
                  val a = prevOf cur
                  val c = nextOf cur
                  val area2 = orient2d (ptOf a, ptOf cur, ptOf c)
                  val bestOpt' =
                    if area2 > 0.0 then
                      case bestOpt of
                        NONE => SOME (cur, area2)
                      | SOME (_, bArea) => if area2 < bArea then SOME (cur, area2) else bestOpt
                    else bestOpt
                  val nxt = nextOf cur
                in
                  if nxt = startNode then bestOpt'
                  else scan (nxt, bestOpt')
                end
            in
              case scan (startNode, NONE) of
                SOME (ear, _) =>
                  let val nxt = nextOf ear
                  in
                    emitTri (prevOf ear, ear, nxt);
                    removeNode ear;
                    nxt
                  end
              | NONE =>
                  let val nxt = nextOf startNode
                  in
                    removeNode startNode;
                    nxt
                  end
            end

          fun earcutLoop (headNode : int, pass : int) : unit =
            let
              val start = cleanDups headNode
            in
              if start < 0 orelse nextOf start = start orelse nextOf (nextOf start) = start then ()
              else if nextOf (nextOf (nextOf start)) = start then
                emitTri (prevOf start, start, nextOf start)
              else
                let
                  fun step (ear, stop) =
                    let
                      val prev = prevOf ear
                      val nxt = nextOf ear
                    in
                      if prev = nxt then ()
                      else if isEar ear then
                        (emitTri (prev, ear, nxt);
                         removeNode ear;
                         earcutLoop (nxt, 0))
                      else if nxt = stop then
                        (* No strict ear found in full cycle: escalate passes. *)
                        if pass = 0 then
                          earcutLoop (cleanSpikes ear, 1)
                        else if pass = 1 then
                          earcutLoop (cureLocalIntersections ear, 2)
                        else if pass = 2 then
                          case findSplitPair ear of
                            SOME (a, b) =>
                              let
                                val aPrev = prevOf a
                                val bPrev = prevOf b
                                val aCopy = newNode (ptIdxOf a)
                                val bCopy = newNode (ptIdxOf b)
                              in
                                setNext (bPrev, bCopy);
                                setPrev (bCopy, bPrev);
                                setNext (bCopy, a);
                                setPrev (a, bCopy);
                                setNext (aPrev, aCopy);
                                setPrev (aCopy, aPrev);
                                setNext (aCopy, b);
                                setPrev (b, aCopy);
                                earcutLoop (a, 0);
                                earcutLoop (b, 0)
                              end
                          | NONE =>
                              if loopAllCollinear ear then ()
                              else earcutLoop (forceBestConvexEar ear, 0)
                        else
                          if loopAllCollinear ear then ()
                          else earcutLoop (forceBestConvexEar ear, 0)
                      else
                        step (nxt, stop)
                    end
                in
                  step (start, start)
                end
            end

          val () = earcutLoop (extHead, 0)
        in
          {points = points, triangles = Vector.fromList (List.rev (!tris))}
        end
    end
end
