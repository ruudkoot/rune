(* 2D FEM-quality mesh generation, Constrained Delaunay Triangulation (CDT),
   Ruppert/Chew refinement, Advancing-Front triangulation, smoothing,
   Riemannian anisotropic metric adaptation, P1/P2 CSR sparsity extraction,
   mesh joining/transforms, and quality inspection. *)

(* Implements: GEOM2D_FEM_MESH *)
structure Geom2dFemMesh :> GEOM2D_FEM_MESH =
struct
  type sizing_fn = Geom2d.point -> real
  type metric2 = {m11 : real, m12 : real, m22 : real}
  type metric_fn = Geom2d.point -> metric2

  datatype curve_boundary =
      PolyLoop of Geom2d.point vector
    | SegmentLoop of Geom2d.segment vector
    | ParametricLoop of {eval : real -> Geom2d.point, t0 : real, t1 : real}

  type boundary_config = {
    exterior : curve_boundary,
    holes : curve_boundary list,
    sizing : sizing_fn,
    minEdgeLength : real option,
    maxEdgeLength : real option,
    exteriorMarker : int,
    holeMarkers : int list,
    maxVertices : int
  }

  type pslg = {
    points : Geom2d.point vector,
    segments : (int * int) vector,
    segmentMarkers : int vector,
    pointMarkers : int vector,
    holes : Geom2d.point vector
  }

  type fem_mesh = {
    points : Geom2d.point vector,
    triangles : (int * int * int) vector,
    boundaryEdges : (int * int * int) vector,
    pointMarkers : int vector
  }

  type refine_options = {
    minAngleDeg : real,
    maxArea : real option,
    sizing : sizing_fn option,
    maxVertices : int,
    maxTriangles : int,
    allowBoundarySplit : bool
  }

  type advancing_front_options = {
    sizing : sizing_fn,
    maxVertices : int,
    maxTriangles : int,
    smoothIterations : int,
    minQualityRatio : real
  }

  datatype smooth_method =
      Barycentric
    | SmartLaplacian
    | AngleOpt

  type smooth_options = {
    method : smooth_method,
    iterations : int,
    relaxation : real,
    freezeBoundary : bool
  }

  type adapt_options = {
    metric : metric_fn,
    iterations : int,
    minEdgeMetricLen : real,
    maxEdgeMetricLen : real,
    maxVertices : int,
    maxTriangles : int,
    allowBoundarySplit : bool
  }

  datatype fem_element_order =
      P1
    | P2

  type sparsity_pattern = {
    numNodes : int,
    rowPtr : int vector,
    colInd : int vector,
    nnz : int
  }

  type quality_report = {
    numVertices : int,
    numEdges : int,
    numTriangles : int,
    numBoundaryEdges : int,
    eulerCharacteristic : int,
    totalArea : real,
    minArea : real,
    maxArea : real,
    minAngleDeg : real,
    maxAngleDeg : real,
    minAspectRatio : real,
    maxAspectRatio : real,
    meanQuality : real,
    invertedTriangles : int,
    delaunayViolations : int,
    allPositiveOrientation : bool,
    isConstrainedDelaunay : bool
  }

  val pi = Math.pi
  val radToDeg = 180.0 / pi
  val degToRad = pi / 180.0
  val sqrt3 = Math.sqrt 3.0
  val fourSqrt3 = 4.0 * sqrt3

  (* ---- Defaults ---- *)

  val defaultRefineOptions : refine_options = {
    minAngleDeg = 28.0,
    maxArea = NONE,
    sizing = NONE,
    maxVertices = 50000,
    maxTriangles = 100000,
    allowBoundarySplit = true
  }

  fun defaultAdvancingFrontOptions (sizing : sizing_fn) : advancing_front_options = {
    sizing = sizing,
    maxVertices = 50000,
    maxTriangles = 100000,
    smoothIterations = 3,
    minQualityRatio = 0.25
  }

  val defaultSmoothOptions : smooth_options = {
    method = SmartLaplacian,
    iterations = 5,
    relaxation = 0.5,
    freezeBoundary = true
  }

  fun defaultAdaptOptions (metric : metric_fn) : adapt_options = {
    metric = metric,
    iterations = 5,
    minEdgeMetricLen = 0.7071067811865476,
    maxEdgeMetricLen = 1.4142135623730951,
    maxVertices = 50000,
    maxTriangles = 100000,
    allowBoundarySplit = true
  }

  (* ---- Internal growable array, pair hash table, binary min-heap, mergeSort ---- *)

  type 'a grow = {arr : 'a array ref, len : int ref, def : 'a}

  fun gNew (cap : int, def : 'a) : 'a grow =
    {arr = ref (Array.array (Int.max (8, cap), def)), len = ref 0, def = def}

  fun gLen (g : 'a grow) : int = !(#len g)

  fun gSub (g : 'a grow, i : int) : 'a = Array.sub (!(#arr g), i)

  fun gUpd (g : 'a grow, i : int, v : 'a) : unit = Array.update (!(#arr g), i, v)

  fun gEnsure (g : 'a grow, need : int) : unit =
    let
      val a = !(#arr g)
      val cap = Array.length a
    in
      if need <= cap then ()
      else
        let
          fun nextCap c = if c >= need then c else nextCap (c * 2)
          val nCap = nextCap (Int.max (8, cap))
          val a' = Array.array (nCap, #def g)
          val n = !(#len g)
          fun copy i =
            if i >= n then ()
            else (Array.update (a', i, Array.sub (a, i)); copy (i + 1))
        in
          copy 0;
          #arr g := a'
        end
    end

  fun gPush (g : 'a grow, v : 'a) : int =
    let
      val i = !(#len g)
    in
      gEnsure (g, i + 1);
      Array.update (!(#arr g), i, v);
      #len g := i + 1;
      i
    end

  fun gPop (g : 'a grow) : 'a option =
    let val n = !(#len g)
    in
      if n <= 0 then NONE
      else (
        #len g := n - 1;
        SOME (Array.sub (!(#arr g), n - 1))
      )
    end

  fun gToVector (g : 'a grow) : 'a vector =
    let
      val a = !(#arr g)
      val n = !(#len g)
    in
      Vector.tabulate (n, fn i => Array.sub (a, i))
    end

  (* Chained hash table keyed by (int * int) *)
  type 'a pair_ht = {
    buckets : ((int * int) * 'a) list array ref,
    count : int ref
  }

  fun htHash (a : int, b : int, m : int) : int =
    let
      val wa = Word32.fromInt a
      val wb = Word32.fromInt b
      val h = Word32.xorb (Word32.* (wa, 0wx9E3779B1), Word32.+ (wb, 0wx85EBCA77))
    in
      Word32.toInt (Word32.mod (h, Word32.fromInt m))
    end

  fun htNew (cap : int) : 'a pair_ht =
    let
      fun pow2 k = if k >= cap then k else pow2 (k * 2)
      val m = pow2 (Int.max (16, cap))
    in
      {buckets = ref (Array.array (m, [])), count = ref 0}
    end

  fun htRehash (ht : 'a pair_ht) : unit =
    let
      val oldB = !(#buckets ht)
      val oldM = Array.length oldB
      val newM = oldM * 2
      val newB = Array.array (newM, [])
      fun move i =
        if i >= oldM then ()
        else (
          List.app (fn (k, v) =>
            let val idx = htHash (#1 k, #2 k, newM)
            in Array.update (newB, idx, (k, v) :: Array.sub (newB, idx)) end)
            (Array.sub (oldB, i));
          move (i + 1)
        )
    in
      move 0;
      #buckets ht := newB
    end

  fun htFind (ht : 'a pair_ht, k as (a, b) : int * int) : 'a option =
    let
      val bs = !(#buckets ht)
      val idx = htHash (a, b, Array.length bs)
      fun scan [] = NONE
        | scan (((x, y), v) :: rest) =
            if x = a andalso y = b then SOME v else scan rest
    in
      scan (Array.sub (bs, idx))
    end

  fun htInsert (ht : 'a pair_ht, k as (a, b) : int * int, v : 'a) : unit =
    let
      val () =
        if !(#count ht) >= 2 * Array.length (!(#buckets ht)) then htRehash ht
        else ()
      val bs = !(#buckets ht)
      val idx = htHash (a, b, Array.length bs)
      fun upd ([], acc) = (true, (k, v) :: acc)
        | upd (((x, y), old) :: rest, acc) =
            if x = a andalso y = b then (false, List.revAppend (acc, (k, v) :: rest))
            else upd (rest, ((x, y), old) :: acc)
      val (added, b') = upd (Array.sub (bs, idx), [])
    in
      Array.update (bs, idx, b');
      if added then #count ht := !(#count ht) + 1 else ()
    end

  fun htRemove (ht : 'a pair_ht, (a, b) : int * int) : 'a option =
    let
      val bs = !(#buckets ht)
      val idx = htHash (a, b, Array.length bs)
      fun rem ([], _) = (NONE, Array.sub (bs, idx))
        | rem (((x, y), v) :: rest, acc) =
            if x = a andalso y = b then (SOME v, List.revAppend (acc, rest))
            else rem (rest, ((x, y), v) :: acc)
      val (found, b') = rem (Array.sub (bs, idx), [])
    in
      case found of
        NONE => NONE
      | SOME v => (
          Array.update (bs, idx, b');
          #count ht := !(#count ht) - 1;
          SOME v
        )
    end

  fun htFold (f : (int * int) * 'a * 'b -> 'b) (init : 'b) (ht : 'a pair_ht) : 'b =
    let
      val bs = !(#buckets ht)
      val m = Array.length bs
      fun loop (i, acc) =
        if i >= m then acc
        else
          let
            val acc' = List.foldl (fn ((k, v), a) => f (k, v, a)) acc (Array.sub (bs, i))
          in
            loop (i + 1, acc')
          end
    in
      loop (0, init)
    end

  fun htCount (ht : 'a pair_ht) : int = !(#count ht)

  fun canonPair (a : int, b : int) : int * int =
    if a <= b then (a, b) else (b, a)

  (* Binary min-heap keyed by real priority *)
  type 'a min_heap = (real * 'a) grow

  fun heapNew (cap : int, def : 'a) : 'a min_heap = gNew (cap, (0.0, def))

  fun heapPush (h : 'a min_heap, key : real, v : 'a) : unit =
    let
      val idx = gPush (h, (key, v))
      fun siftUp i =
        if i <= 0 then ()
        else
          let
            val p = (i - 1) div 2
            val pv = gSub (h, p)
            val cv = gSub (h, i)
          in
            if #1 cv < #1 pv then (
              gUpd (h, p, cv);
              gUpd (h, i, pv);
              siftUp p
            ) else ()
          end
    in
      siftUp idx
    end

  fun heapPop (h : 'a min_heap) : (real * 'a) option =
    let val n = gLen h
    in
      if n <= 0 then NONE
      else
        let
          val top = gSub (h, 0)
          val last = gSub (h, n - 1)
          val n' = n - 1
          val () = #len h := n'
          fun siftDown i =
            let
              val l = 2 * i + 1
              val r = l + 1
            in
              if l >= n' then ()
              else
                let
                  val smallest =
                    if r < n' andalso #1 (gSub (h, r)) < #1 (gSub (h, l)) then r
                    else l
                in
                  if #1 (gSub (h, smallest)) < #1 (gSub (h, i)) then (
                    let val tmp = gSub (h, i)
                    in
                      gUpd (h, i, gSub (h, smallest));
                      gUpd (h, smallest, tmp);
                      siftDown smallest
                    end
                  ) else ()
                end
            end
        in
          if n' > 0 then (gUpd (h, 0, last); siftDown 0) else ();
          SOME top
        end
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

  (* ---- Geometry helpers ---- *)

  fun checkFinite (label : string, r : real) : unit =
    if Real.isFinite r then ()
    else Geom2dError.fail (Geom2dError.NonFiniteInput, label ^ " must be finite")

  fun checkFinitePt (label : string, p : Geom2d.point) : unit =
    if Geom2d.isFinitePoint p then ()
    else Geom2dError.fail (Geom2dError.NonFiniteInput, label ^ " contains non-finite coordinates")

  fun checkPosFinite (label : string, r : real) : unit =
    if not (Real.isFinite r) then
      Geom2dError.fail (Geom2dError.NonFiniteInput, label ^ " must be finite")
    else if r <= 0.0 then
      Geom2dError.fail (Geom2dError.InvalidInput, label ^ " must be positive")
    else ()

  fun samePt (a : Geom2d.point, b : Geom2d.point) : bool =
    Real.== (#x a, #x b) andalso Real.== (#y a, #y b)

  fun distSq (a : Geom2d.point, b : Geom2d.point) : real =
    let
      val dx = #x b - #x a
      val dy = #y b - #y a
    in
      dx * dx + dy * dy
    end

  fun midpoint (a : Geom2d.point, b : Geom2d.point) : Geom2d.point =
    Geom2d.pt (0.5 * (#x a + #x b), 0.5 * (#y a + #y b))

  fun triCentroid (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : Geom2d.point =
    Geom2d.pt ((#x a + #x b + #x c) / 3.0, (#y a + #y b + #y c) / 3.0)

  fun dotPt (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : real =
    (* (a - c) . (b - c) *)
    (#x a - #x c) * (#x b - #x c) + (#y a - #y c) * (#y b - #y c)

  fun onSegmentBox (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point) : bool =
    #x p >= Real.min (#x a, #x b) andalso #x p <= Real.max (#x a, #x b)
    andalso #y p >= Real.min (#y a, #y b) andalso #y p <= Real.max (#y a, #y b)

  fun pointOnSegmentInclusive (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point) : bool =
    Real.== (Geom2dMesh.orient2d (a, b, p), 0.0) andalso onSegmentBox (p, a, b)

  fun pointOnSegmentStrict (p : Geom2d.point, a : Geom2d.point, b : Geom2d.point) : bool =
    Real.== (Geom2dMesh.orient2d (a, b, p), 0.0) andalso dotPt (a, b, p) < 0.0

  (* Exact intersection test between segments (a, b) and (c, d) sharing no endpoints. *)
  fun segsDisjointIntersect (a : Geom2d.point, b : Geom2d.point,
                             c : Geom2d.point, d : Geom2d.point) : bool =
    let
      val ax0 = Real.min (#x a, #x b)
      val ax1 = Real.max (#x a, #x b)
      val cx0 = Real.min (#x c, #x d)
      val cx1 = Real.max (#x c, #x d)
      val ay0 = Real.min (#y a, #y b)
      val ay1 = Real.max (#y a, #y b)
      val cy0 = Real.min (#y c, #y d)
      val cy1 = Real.max (#y c, #y d)
    in
      if ax1 < cx0 orelse cx1 < ax0 orelse ay1 < cy0 orelse cy1 < ay0 then false
      else
        let
          val o1 = Geom2dMesh.orient2d (a, b, c)
          val o2 = Geom2dMesh.orient2d (a, b, d)
          val o3 = Geom2dMesh.orient2d (c, d, a)
          val o4 = Geom2dMesh.orient2d (c, d, b)
          val proper =
            ((o1 > 0.0 andalso o2 < 0.0) orelse (o1 < 0.0 andalso o2 > 0.0))
            andalso
            ((o3 > 0.0 andalso o4 < 0.0) orelse (o3 < 0.0 andalso o4 > 0.0))
        in
          proper
          orelse (Real.== (o1, 0.0) andalso onSegmentBox (c, a, b))
          orelse (Real.== (o2, 0.0) andalso onSegmentBox (d, a, b))
          orelse (Real.== (o3, 0.0) andalso onSegmentBox (a, c, d))
          orelse (Real.== (o4, 0.0) andalso onSegmentBox (b, c, d))
        end
    end

  (* Overlap test for two segments sharing endpoint `shared`. *)
  fun segsAdjacentOverlap (shared : Geom2d.point, o1 : Geom2d.point, o2 : Geom2d.point) : bool =
    Real.== (Geom2dMesh.orient2d (shared, o1, o2), 0.0)
    andalso dotPt (o1, o2, shared) > 0.0

  fun triSignedArea2 (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : real =
    Geom2dMesh.orient2d (a, b, c)

  fun triAnglesRad (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : real * real * real =
    let
      fun ang (p, q, r) =
        let
          val ux = #x q - #x p
          val uy = #y q - #y p
          val vx = #x r - #x p
          val vy = #y r - #y p
          val cr = Real.abs (ux * vy - uy * vx)
          val dt = ux * vx + uy * vy
        in
          if Real.== (cr, 0.0) andalso Real.== (dt, 0.0) then 0.0
          else Math.atan2 (cr, dt)
        end
    in
      (ang (a, b, c), ang (b, c, a), ang (c, a, b))
    end

  fun triMinAngleRad (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : real =
    let val (a0, a1, a2) = triAnglesRad (a, b, c)
    in Real.min (a0, Real.min (a1, a2)) end

  fun triShapeQuality (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : real =
    let
      val area = 0.5 * Geom2dMesh.orient2d (a, b, c)
      val denom = distSq (a, b) + distSq (b, c) + distSq (c, a)
    in
      if area <= 0.0 orelse denom <= 0.0 then 0.0
      else Real.min (1.0, fourSqrt3 * area / denom)
    end

  fun circumcenter2d (a : Geom2d.point, b : Geom2d.point, c : Geom2d.point)
      : (Geom2d.point * real) option =
    let
      val bx = #x b - #x a
      val by = #y b - #y a
      val cx = #x c - #x a
      val cy = #y c - #y a
      val d = 2.0 * (bx * cy - by * cx)
    in
      if not (Real.isFinite d) orelse Real.abs d <= 1.0e~30 then NONE
      else
        let
          val b2 = bx * bx + by * by
          val c2 = cx * cx + cy * cy
          val ux = (cy * b2 - by * c2) / d
          val uy = (bx * c2 - cx * b2) / d
          val pt = Geom2d.pt (#x a + ux, #y a + uy)
          val rSq = ux * ux + uy * uy
        in
          if Geom2d.isFinitePoint pt andalso Real.isFinite rSq then SOME (pt, rSq)
          else NONE
        end
    end

  fun loopSignedArea (pts : Geom2d.point vector) : real =
    let
      val n = Vector.length pts
    in
      if n < 3 then 0.0
      else
        let
          val p0 = Vector.sub (pts, 0)
          fun go (i, acc) =
            if i + 1 >= n then 0.5 * acc
            else
              go (i + 1, acc + Geom2dMesh.orient2d (p0, Vector.sub (pts, i), Vector.sub (pts, i + 1)))
        in
          go (1, 0.0)
        end
    end

  fun reverseVec (v : 'a vector) : 'a vector =
    let val n = Vector.length v
    in Vector.tabulate (n, fn i => Vector.sub (v, n - 1 - i)) end

  fun pointInTriangleInclusive (p : Geom2d.point, a : Geom2d.point,
                                b : Geom2d.point, c : Geom2d.point) : bool =
    Geom2dMesh.orient2d (a, b, p) >= 0.0
    andalso Geom2dMesh.orient2d (b, c, p) >= 0.0
    andalso Geom2dMesh.orient2d (c, a, p) >= 0.0

  (* Exact strictly-interior point for a simple closed polygon (either CCW or CW). *)
  fun computeLoopInteriorPoint (rawPts : Geom2d.point vector) : Geom2d.point =
    let
      val n = Vector.length rawPts
      val area = loopSignedArea rawPts
      val pts =
        if Real.== (area, 0.0) then
          Geom2dError.fail (Geom2dError.DegenerateGeometry, "boundary loop has zero enclosed area")
        else if area < 0.0 then reverseVec rawPts
        else rawPts
      fun findConvex i =
        if i >= n then
          Geom2dError.fail (Geom2dError.DegenerateGeometry, "could not find convex vertex in loop")
        else
          let
            val ip = (i + n - 1) mod n
            val inext = (i + 1) mod n
            val prev = Vector.sub (pts, ip)
            val curr = Vector.sub (pts, i)
            val next = Vector.sub (pts, inext)
          in
            if Geom2dMesh.orient2d (prev, curr, next) > 0.0 then (ip, i, inext, prev, curr, next)
            else findConvex (i + 1)
          end
      val (ip, ic, inext, prev, curr, next) = findConvex 0
      (* Find any vertex inside/on (prev, curr, next) maximizing orient2d(next, prev, k) *)
      fun findReflex (k, best : (int * real) option) =
        if k >= n then best
        else if k = ip orelse k = ic orelse k = inext then findReflex (k + 1, best)
        else
          let val pk = Vector.sub (pts, k)
          in
            if pointInTriangleInclusive (pk, prev, curr, next) then
              let val sc = Geom2dMesh.orient2d (next, prev, pk)
              in
                case best of
                  NONE => findReflex (k + 1, SOME (k, sc))
                | SOME (_, bsc) =>
                    if sc > bsc then findReflex (k + 1, SOME (k, sc))
                    else findReflex (k + 1, best)
              end
            else findReflex (k + 1, best)
          end
    in
      case findReflex (0, NONE) of
        NONE => triCentroid (prev, curr, next)
      | SOME (k, _) => midpoint (curr, Vector.sub (pts, k))
    end

  (* Exact even-odd point-in-closed-segments test using half-open horizontal ray + orient2d. *)
  fun pointInSegmentsEvenOdd (p : Geom2d.point, pts : Geom2d.point vector,
                              segs : (int * int) vector) : bool =
    let
      val m = Vector.length segs
      val py = #y p
      fun go (i, inside) =
        if i >= m then inside
        else
          let
            val (u, v) = Vector.sub (segs, i)
            val a = Vector.sub (pts, u)
            val b = Vector.sub (pts, v)
            val ay = #y a
            val by = #y b
            val cross =
              if ay <= py andalso py < by then Geom2dMesh.orient2d (a, b, p) > 0.0
              else if by <= py andalso py < ay then Geom2dMesh.orient2d (b, a, p) > 0.0
              else false
          in
            go (i + 1, if cross then not inside else inside)
          end
    in
      go (0, false)
    end

  (* ---- PSLG validation ---- *)

  fun validatePslg (pslg : pslg) : unit =
    let
      val pts = #points pslg
      val segs = #segments pslg
      val segMk = #segmentMarkers pslg
      val ptMk = #pointMarkers pslg
      val holes = #holes pslg
      val np = Vector.length pts
      val ns = Vector.length segs
      val nh = Vector.length holes
      val () =
        if np < 3 then
          Geom2dError.fail (Geom2dError.InvalidInput, "PSLG requires at least 3 points")
        else ()
      val () =
        if Vector.length segMk <> 0 andalso Vector.length segMk <> ns then
          Geom2dError.fail (Geom2dError.InvalidInput, "segmentMarkers length must match segments")
        else ()
      val () =
        if Vector.length ptMk <> 0 andalso Vector.length ptMk <> np then
          Geom2dError.fail (Geom2dError.InvalidInput, "pointMarkers length must match points")
        else ()
      val () = Vector.appi (fn (i, p) => checkFinitePt ("PSLG point " ^ Int.toString i, p)) pts
      val () = Vector.appi (fn (i, p) => checkFinitePt ("PSLG hole " ^ Int.toString i, p)) holes

      (* Check duplicate points via x-sorted scan *)
      val taggedPts = List.tabulate (np, fn i => (Vector.sub (pts, i), i))
      val sortedPts = mergeSort (fn ((a, ia), (b, ib)) =>
        case Real.compare (#x a, #x b) of
          EQUAL => (case Real.compare (#y a, #y b) of EQUAL => Int.compare (ia, ib) | o2 => o2)
        | o1 => o1) taggedPts
      fun checkDupPts [] = ()
        | checkDupPts [_] = ()
        | checkDupPts ((p1, _) :: (rest as ((p2, _) :: _))) =
            if samePt (p1, p2) then
              Geom2dError.fail (Geom2dError.DegenerateGeometry, "PSLG contains duplicate vertex coordinates")
            else checkDupPts rest
      val () = checkDupPts sortedPts

      (* Check segment indices & zero length *)
      val () = Vector.appi (fn (i, (u, v)) =>
        if u < 0 orelse u >= np orelse v < 0 orelse v >= np then
          Geom2dError.fail (Geom2dError.InvalidInput, "PSLG segment " ^ Int.toString i ^ " has out-of-range vertex index")
        else if u = v orelse samePt (Vector.sub (pts, u), Vector.sub (pts, v)) then
          Geom2dError.fail (Geom2dError.DegenerateGeometry, "PSLG segment " ^ Int.toString i ^ " has zero length")
        else ()) segs

      (* Sweep-sorted segment intersection check (O(ns log ns + k)) *)
      val segBoxes = List.tabulate (ns, fn i =>
        let
          val (u, v) = Vector.sub (segs, i)
          val a = Vector.sub (pts, u)
          val b = Vector.sub (pts, v)
        in
          (Real.min (#x a, #x b), Real.max (#x a, #x b), i, u, v, a, b)
        end)
      val sortedSegs = Array.fromList (mergeSort (fn ((x0, _, i, _, _, _, _), (x1, _, j, _, _, _, _)) =>
        case Real.compare (x0, x1) of EQUAL => Int.compare (i, j) | ord => ord) segBoxes)

      fun checkSegPairs i =
        if i >= ns then ()
        else
          let
            val (_, maxXi, _, ui, vi, ai, bi) = Array.sub (sortedSegs, i)
            fun inner j =
              if j >= ns then ()
              else
                let val (minXj, _, _, uj, vj, aj, bj) = Array.sub (sortedSegs, j)
                in
                  if minXj > maxXi then ()
                  else
                    let
                      val sameBoth = (ui = uj andalso vi = vj) orelse (ui = vj andalso vi = uj)
                    in
                      if sameBoth then
                        Geom2dError.fail (Geom2dError.NonSimplePolygon, "duplicate constrained segment in PSLG")
                      else if ui = uj then
                        if segsAdjacentOverlap (ai, bi, bj) then
                          Geom2dError.fail (Geom2dError.NonSimplePolygon, "overlapping adjacent segments in PSLG")
                        else inner (j + 1)
                      else if ui = vj then
                        if segsAdjacentOverlap (ai, bi, aj) then
                          Geom2dError.fail (Geom2dError.NonSimplePolygon, "overlapping adjacent segments in PSLG")
                        else inner (j + 1)
                      else if vi = uj then
                        if segsAdjacentOverlap (bi, ai, bj) then
                          Geom2dError.fail (Geom2dError.NonSimplePolygon, "overlapping adjacent segments in PSLG")
                        else inner (j + 1)
                      else if vi = vj then
                        if segsAdjacentOverlap (bi, ai, aj) then
                          Geom2dError.fail (Geom2dError.NonSimplePolygon, "overlapping adjacent segments in PSLG")
                        else inner (j + 1)
                      else if segsDisjointIntersect (ai, bi, aj, bj) then
                        Geom2dError.fail (Geom2dError.NonSimplePolygon, "self-intersecting or touching boundary segments in PSLG")
                      else inner (j + 1)
                    end
                end
          in
            inner (i + 1);
            checkSegPairs (i + 1)
          end
      val () = checkSegPairs 0

      (* Also check no segment endpoint or vertex lies strictly on any non-incident segment *)
      val segVertFlags = Array.array (np, false)
      val () = Vector.app (fn (u, v) => (Array.update (segVertFlags, u, true); Array.update (segVertFlags, v, true))) segs
      fun checkVertOnSeg i =
        if i >= ns then ()
        else
          let
            val (minXi, maxXi, _, ui, vi, ai, bi) = Array.sub (sortedSegs, i)
            val minYi = Real.min (#y ai, #y bi)
            val maxYi = Real.max (#y ai, #y bi)
            fun scanV k =
              if k >= np then ()
              else if k = ui orelse k = vi then scanV (k + 1)
              else
                let val pk = Vector.sub (pts, k)
                in
                  if #x pk >= minXi andalso #x pk <= maxXi
                     andalso #y pk >= minYi andalso #y pk <= maxYi
                     andalso pointOnSegmentInclusive (pk, ai, bi) then
                    Geom2dError.fail (Geom2dError.NonSimplePolygon, "PSLG vertex touches non-incident constrained segment")
                  else scanV (k + 1)
                end
          in
            scanV 0;
            checkVertOnSeg (i + 1)
          end
      val () = checkVertOnSeg 0
    in
      ()
    end

  (* ---- pslgFromPolygon & discretizeBoundary (d06ba) ---- *)

  fun cleanPolyLoop (raw : Geom2d.point vector) : Geom2d.point vector =
    let
      val n0 = Vector.length raw
      val () = Vector.appi (fn (i, p) => checkFinitePt ("polygon vertex " ^ Int.toString i, p)) raw
      val n =
        if n0 >= 2 andalso samePt (Vector.sub (raw, 0), Vector.sub (raw, n0 - 1)) then n0 - 1
        else n0
    in
      if n < 3 then
        Geom2dError.fail (Geom2dError.DegenerateGeometry, "boundary loop requires at least 3 distinct vertices")
      else
        let
          val out = gNew (n, Geom2d.origin)
          fun go i =
            if i >= n then ()
            else
              let
                val p = Vector.sub (raw, i)
                val keep =
                  if gLen out = 0 then true
                  else not (samePt (p, gSub (out, gLen out - 1)))
              in
                if keep then ignore (gPush (out, p)) else ();
                go (i + 1)
              end
          val () = go 0
          val m = gLen out
        in
          if m < 3 then
            Geom2dError.fail (Geom2dError.DegenerateGeometry, "boundary loop collapsed to fewer than 3 distinct vertices")
          else gToVector out
        end
    end

  fun buildPslgFromLoops (extLoop : Geom2d.point vector, extMarker : int,
                          holeLoops : (Geom2d.point vector * int) list,
                          maxVerts : int option) : pslg =
    let
      val ext0 = cleanPolyLoop extLoop
      val extArea = loopSignedArea ext0
      val ext =
        if Real.== (extArea, 0.0) then
          Geom2dError.fail (Geom2dError.DegenerateGeometry, "exterior loop has zero area")
        else if extArea < 0.0 then reverseVec ext0
        else ext0

      val ptsG = gNew (Vector.length ext + 32, Geom2d.origin)
      val segsG = gNew (Vector.length ext + 32, (0, 0))
      val segMkG = gNew (Vector.length ext + 32, 0)
      val ptMkG = gNew (Vector.length ext + 32, 0)
      val holesG = gNew (List.length holeLoops, Geom2d.origin)

      fun checkCap () =
        case maxVerts of
          NONE => ()
        | SOME lim =>
            if gLen ptsG > lim then
              Geom2dError.fail (Geom2dError.LimitExceeded, "boundary discretization exceeded maxVertices")
            else ()

      fun addLoop (loopPts : Geom2d.point vector, mk : int) =
        let
          val base = gLen ptsG
          val k = Vector.length loopPts
          fun addV i =
            if i >= k then ()
            else (
              ignore (gPush (ptsG, Vector.sub (loopPts, i)));
              ignore (gPush (ptMkG, mk));
              checkCap ();
              addV (i + 1)
            )
          fun addE i =
            if i >= k then ()
            else (
              ignore (gPush (segsG, (base + i, base + ((i + 1) mod k))));
              ignore (gPush (segMkG, mk));
              addE (i + 1)
            )
        in
          addV 0;
          addE 0
        end

      val () = addLoop (ext, extMarker)
      val () = List.app (fn (hRaw, hMk) =>
        let
          val h0 = cleanPolyLoop hRaw
          val hArea = loopSignedArea h0
          val hCW =
            if Real.== (hArea, 0.0) then
              Geom2dError.fail (Geom2dError.DegenerateGeometry, "hole loop has zero area")
            else if hArea > 0.0 then reverseVec h0
            else h0
          val seed = computeLoopInteriorPoint hCW
        in
          ignore (gPush (holesG, seed));
          addLoop (hCW, hMk)
        end) holeLoops

      val res : pslg = {
        points = gToVector ptsG,
        segments = gToVector segsG,
        segmentMarkers = gToVector segMkG,
        pointMarkers = gToVector ptMkG,
        holes = gToVector holesG
      }
      val () = validatePslg res
    in
      res
    end

  fun pslgFromPolygon ({exterior, holes} : Geom2dMesh.polygon_with_holes) : pslg =
    let
      val nh = Vector.length holes
      val hList = List.tabulate (nh, fn i => (Vector.sub (holes, i), i + 2))
    in
      buildPslgFromLoops (exterior, 1, hList, NONE)
    end

  fun evalSizingClamped (sizing : sizing_fn, minH : real option, maxH : real option, p : Geom2d.point) : real =
    let
      val h0 = sizing p
      val () = checkPosFinite ("sizing function value", h0)
      val h1 = case minH of NONE => h0 | SOME lo => Real.max (lo, h0)
      val h2 = case maxH of NONE => h1 | SOME hi => Real.min (hi, h1)
    in
      h2
    end

  (* Sample an open/closed curve interval eval(t) for t in [t0, t1] into `k` subsegments
     proportional to integral(ds / h(p(t))) so chord lengths adapt smoothly to `h(x, y)`. *)
  fun sampleParametricSpan (eval : real -> Geom2d.point, t0 : real, t1 : real,
                            minSub : int, sizing : sizing_fn,
                            minH : real option, maxH : real option,
                            maxPts : int, includeEnd : bool) : Geom2d.point list =
    let
      val nFine = 64
      val ts = Array.tabulate (nFine + 1, fn i =>
        t0 + (t1 - t0) * (Real.fromInt i / Real.fromInt nFine))
      val ps = Array.tabulate (nFine + 1, fn i =>
        let val p = eval (Array.sub (ts, i))
        in checkFinitePt ("boundary curve sample", p); p end)
      val cum = Array.array (nFine + 1, 0.0)
      fun integrate i =
        if i >= nFine then ()
        else
          let
            val p0 = Array.sub (ps, i)
            val p1 = Array.sub (ps, i + 1)
            val ds = Geom2d.dist (p0, p1)
            val pm = midpoint (p0, p1)
            val hm = evalSizingClamped (sizing, minH, maxH, pm)
          in
            Array.update (cum, i + 1, Array.sub (cum, i) + ds / hm);
            integrate (i + 1)
          end
      val () = integrate 0
      val totalWeight = Array.sub (cum, nFine)
      val kRaw =
        if totalWeight <= 0.0 then minSub
        else Int.max (minSub, Real.round totalWeight)
      val k =
        if kRaw > maxPts then
          Geom2dError.fail (Geom2dError.LimitExceeded, "boundary curve discretization exceeded maxVertices")
        else kRaw
      fun invertWeight (target : real, j : int) : real =
        if j >= nFine then t1
        else
          let
            val c0 = Array.sub (cum, j)
            val c1 = Array.sub (cum, j + 1)
          in
            if target <= c1 orelse j + 1 = nFine then
              let
                val dc = c1 - c0
                val frac = if dc <= 1.0e~30 then 0.0 else Real.max (0.0, Real.min (1.0, (target - c0) / dc))
                val ta = Array.sub (ts, j)
                val tb = Array.sub (ts, j + 1)
              in
                ta + frac * (tb - ta)
              end
            else invertWeight (target, j + 1)
          end
      val count = if includeEnd then k + 1 else k
      fun build (i, acc) =
        if i >= count then List.rev acc
        else
          let
            val t =
              if i = 0 then t0
              else if i = k then t1
              else invertWeight (totalWeight * (Real.fromInt i / Real.fromInt k), 0)
            val p = eval t
            val () = checkFinitePt ("discretized boundary point", p)
          in
            build (i + 1, p :: acc)
          end
    in
      build (0, [])
    end

  fun discretizeCurveLoop (cb : curve_boundary, sizing : sizing_fn,
                           minH : real option, maxH : real option,
                           maxVerts : int) : Geom2d.point vector =
    case cb of
      PolyLoop raw =>
        let
          val poly = cleanPolyLoop raw
          val n = Vector.length poly
          val accG = gNew (n * 2, Geom2d.origin)
          fun doEdge i =
            if i >= n then ()
            else
              let
                val a = Vector.sub (poly, i)
                val b = Vector.sub (poly, (i + 1) mod n)
                val rem = maxVerts - gLen accG
                val () =
                  if rem <= 0 then
                    Geom2dError.fail (Geom2dError.LimitExceeded, "boundary discretization exceeded maxVertices")
                  else ()
                val pts = sampleParametricSpan (
                  fn t => Geom2d.lerpPt t (a, b),
                  0.0, 1.0, 1, sizing, minH, maxH, rem + 1, false)
              in
                List.app (fn p => ignore (gPush (accG, p))) pts;
                if gLen accG > maxVerts then
                  Geom2dError.fail (Geom2dError.LimitExceeded, "boundary discretization exceeded maxVertices")
                else ();
                doEdge (i + 1)
              end
        in
          doEdge 0;
          gToVector accG
        end
    | SegmentLoop segs =>
        let
          val n = Vector.length segs
          val () =
            if n < 1 then
              Geom2dError.fail (Geom2dError.InvalidInput, "SegmentLoop must contain at least 1 segment")
            else ()
          val () = Vector.appi (fn (i, s) =>
            if not (Geom2d.isFiniteSegment s) then
              Geom2dError.fail (Geom2dError.NonFiniteInput, "non-finite segment at index " ^ Int.toString i)
            else ()) segs
          val accG = gNew (n * 4, Geom2d.origin)
          fun doSeg i =
            if i >= n then ()
            else
              let
                val seg = Vector.sub (segs, i)
                val nextSeg = Vector.sub (segs, (i + 1) mod n)
                val gap = Geom2d.dist (Geom2d.segmentEnd seg, Geom2d.segmentStart nextSeg)
                val () =
                  if gap > 1.0e~7 then
                    Geom2dError.fail (Geom2dError.InvalidInput, "SegmentLoop is not closed at segment " ^ Int.toString i)
                  else ()
                val minSub =
                  case seg of
                    Geom2d.SegLine _ => 1
                  | _ => 2
                val rem = maxVerts - gLen accG
                val () =
                  if rem <= 0 then
                    Geom2dError.fail (Geom2dError.LimitExceeded, "boundary discretization exceeded maxVertices")
                  else ()
                val pts = sampleParametricSpan (
                  fn t => Geom2d.evalSegment (seg, t),
                  0.0, 1.0, minSub, sizing, minH, maxH, rem + 1, false)
              in
                List.app (fn p => ignore (gPush (accG, p))) pts;
                if gLen accG > maxVerts then
                  Geom2dError.fail (Geom2dError.LimitExceeded, "boundary discretization exceeded maxVertices")
                else ();
                doSeg (i + 1)
              end
        in
          doSeg 0;
          gToVector accG
        end
    | ParametricLoop {eval, t0, t1} =>
        let
          val () = checkFinite ("ParametricLoop t0", t0)
          val () = checkFinite ("ParametricLoop t1", t1)
          val () =
            if t1 <= t0 then
              Geom2dError.fail (Geom2dError.InvalidInput, "ParametricLoop requires t1 > t0")
            else ()
          val pts = sampleParametricSpan (eval, t0, t1, 4, sizing, minH, maxH, maxVerts, false)
        in
          Vector.fromList pts
        end

  fun discretizeBoundary (cfg : boundary_config) : pslg =
    let
      val () =
        if #maxVertices cfg < 3 then
          Geom2dError.fail (Geom2dError.InvalidInput, "maxVertices must be at least 3")
        else ()
      val () =
        case #minEdgeLength cfg of
          NONE => ()
        | SOME lo => checkPosFinite ("minEdgeLength", lo)
      val () =
        case #maxEdgeLength cfg of
          NONE => ()
        | SOME hi => checkPosFinite ("maxEdgeLength", hi)
      val () =
        case (#minEdgeLength cfg, #maxEdgeLength cfg) of
          (SOME lo, SOME hi) =>
            if lo > hi then
              Geom2dError.fail (Geom2dError.InvalidInput, "minEdgeLength must not exceed maxEdgeLength")
            else ()
        | _ => ()
      val extPts = discretizeCurveLoop (#exterior cfg, #sizing cfg,
                                        #minEdgeLength cfg, #maxEdgeLength cfg,
                                        #maxVertices cfg)
      fun doHoles ([], _, _, acc) = List.rev acc
        | doHoles (h :: hs, mks, idx, acc) =
            let
              val (mk, mks') =
                case mks of
                  m :: rest => (m, rest)
                | [] => (idx, [])
              val hPts = discretizeCurveLoop (h, #sizing cfg,
                                              #minEdgeLength cfg, #maxEdgeLength cfg,
                                              #maxVertices cfg)
            in
              doHoles (hs, mks', idx + 1, (hPts, mk) :: acc)
            end
      val holeLoops = doHoles (#holes cfg, #holeMarkers cfg, 2, [])
    in
      buildPslgFromLoops (extPts, #exteriorMarker cfg, holeLoops, SOME (#maxVertices cfg))
    end

  (* ---- Mutable 2D Tri-Adjacency Engine (CDT + Ruppert/Chew Refinement) ---- *)

  type tri_mesh_mut = {
    px : real grow,
    py : real grow,
    pMk : int grow,
    vTri : int grow,
    v0 : int grow,
    v1 : int grow,
    v2 : int grow,
    n0 : int grow,
    n1 : int grow,
    n2 : int grow,
    c0 : bool grow,
    c1 : bool grow,
    c2 : bool grow,
    m0 : int grow,
    m1 : int grow,
    m2 : int grow,
    alive : bool grow,
    aliveCount : int ref,
    lastTri : int ref
  }

  fun tmNew (estV : int, estT : int) : tri_mesh_mut = {
    px = gNew (estV, 0.0),
    py = gNew (estV, 0.0),
    pMk = gNew (estV, 0),
    vTri = gNew (estV, ~1),
    v0 = gNew (estT, 0),
    v1 = gNew (estT, 0),
    v2 = gNew (estT, 0),
    n0 = gNew (estT, ~1),
    n1 = gNew (estT, ~1),
    n2 = gNew (estT, ~1),
    c0 = gNew (estT, false),
    c1 = gNew (estT, false),
    c2 = gNew (estT, false),
    m0 = gNew (estT, 0),
    m1 = gNew (estT, 0),
    m2 = gNew (estT, 0),
    alive = gNew (estT, false),
    aliveCount = ref 0,
    lastTri = ref 0
  }

  fun tmAddVert (m : tri_mesh_mut, p : Geom2d.point, mk : int) : int =
    let
      val id = gPush (#px m, #x p)
      val _ = gPush (#py m, #y p)
      val _ = gPush (#pMk m, mk)
      val _ = gPush (#vTri m, ~1)
    in
      id
    end

  fun tmPt (m : tri_mesh_mut, v : int) : Geom2d.point =
    Geom2d.pt (gSub (#px m, v), gSub (#py m, v))

  fun tmNumVerts (m : tri_mesh_mut) : int = gLen (#px m)

  fun tmNumSlots (m : tri_mesh_mut) : int = gLen (#v0 m)

  fun tmAlive (m : tri_mesh_mut, t : int) : bool =
    t >= 0 andalso t < gLen (#alive m) andalso gSub (#alive m, t)

  fun tmVert (m : tri_mesh_mut, t : int, i : int) : int =
    case i of 0 => gSub (#v0 m, t) | 1 => gSub (#v1 m, t) | _ => gSub (#v2 m, t)

  fun tmSetVert (m : tri_mesh_mut, t : int, i : int, v : int) : unit =
    case i of 0 => gUpd (#v0 m, t, v) | 1 => gUpd (#v1 m, t, v) | _ => gUpd (#v2 m, t, v)

  fun tmNbr (m : tri_mesh_mut, t : int, i : int) : int =
    case i of 0 => gSub (#n0 m, t) | 1 => gSub (#n1 m, t) | _ => gSub (#n2 m, t)

  fun tmSetNbr (m : tri_mesh_mut, t : int, i : int, nb : int) : unit =
    case i of 0 => gUpd (#n0 m, t, nb) | 1 => gUpd (#n1 m, t, nb) | _ => gUpd (#n2 m, t, nb)

  fun tmConstr (m : tri_mesh_mut, t : int, i : int) : bool =
    case i of 0 => gSub (#c0 m, t) | 1 => gSub (#c1 m, t) | _ => gSub (#c2 m, t)

  fun tmSetConstr (m : tri_mesh_mut, t : int, i : int, c : bool) : unit =
    case i of 0 => gUpd (#c0 m, t, c) | 1 => gUpd (#c1 m, t, c) | _ => gUpd (#c2 m, t, c)

  fun tmMarker (m : tri_mesh_mut, t : int, i : int) : int =
    case i of 0 => gSub (#m0 m, t) | 1 => gSub (#m1 m, t) | _ => gSub (#m2 m, t)

  fun tmSetMarker (m : tri_mesh_mut, t : int, i : int, mk : int) : unit =
    case i of 0 => gUpd (#m0 m, t, mk) | 1 => gUpd (#m1 m, t, mk) | _ => gUpd (#m2 m, t, mk)

  (* Edge e of triangle t is opposite vertex e: (v_{e+1}, v_{e+2}). *)
  fun tmEdgeVerts (m : tri_mesh_mut, t : int, e : int) : int * int =
    case e of
      0 => (gSub (#v1 m, t), gSub (#v2 m, t))
    | 1 => (gSub (#v2 m, t), gSub (#v0 m, t))
    | _ => (gSub (#v0 m, t), gSub (#v1 m, t))

  fun tmAddTri (m : tri_mesh_mut, a : int, b : int, c : int) : int =
    let
      val id = gPush (#v0 m, a)
      val _ = gPush (#v1 m, b)
      val _ = gPush (#v2 m, c)
      val _ = gPush (#n0 m, ~1)
      val _ = gPush (#n1 m, ~1)
      val _ = gPush (#n2 m, ~1)
      val _ = gPush (#c0 m, false)
      val _ = gPush (#c1 m, false)
      val _ = gPush (#c2 m, false)
      val _ = gPush (#m0 m, 0)
      val _ = gPush (#m1 m, 0)
      val _ = gPush (#m2 m, 0)
      val _ = gPush (#alive m, true)
    in
      #aliveCount m := !(#aliveCount m) + 1;
      gUpd (#vTri m, a, id);
      gUpd (#vTri m, b, id);
      gUpd (#vTri m, c, id);
      #lastTri m := id;
      id
    end

  fun tmKillTri (m : tri_mesh_mut, t : int) : unit =
    if tmAlive (m, t) then (
      gUpd (#alive m, t, false);
      #aliveCount m := !(#aliveCount m) - 1
    ) else ()

  (* Find edge slot in t whose directed edge is (b, a) (twin of (a, b)). *)
  fun tmFindOppEdge (m : tri_mesh_mut, t : int, a : int, b : int) : int =
    let
      val u0 = gSub (#v0 m, t)
      val u1 = gSub (#v1 m, t)
      val u2 = gSub (#v2 m, t)
    in
      if u1 = b andalso u2 = a then 0
      else if u2 = b andalso u0 = a then 1
      else if u0 = b andalso u1 = a then 2
      else Geom2dError.fail (Geom2dError.DegenerateGeometry, "broken triangle adjacency in CDT")
    end

  fun tmFindVertSlot (m : tri_mesh_mut, t : int, v : int) : int =
    if gSub (#v0 m, t) = v then 0
    else if gSub (#v1 m, t) = v then 1
    else if gSub (#v2 m, t) = v then 2
    else ~1

  fun tmSetEdgeFull (m : tri_mesh_mut, t : int, e : int, nb : int, c : bool, mk : int) : unit =
    (tmSetNbr (m, t, e, nb); tmSetConstr (m, t, e, c); tmSetMarker (m, t, e, mk))

  fun tmLinkPair (m : tri_mesh_mut, t1 : int, e1 : int, t2 : int, e2 : int, c : bool, mk : int) : unit =
    (tmSetEdgeFull (m, t1, e1, t2, c, mk);
     if t2 >= 0 then tmSetEdgeFull (m, t2, e2, t1, c, mk) else ())

  fun tmRelinkNbr (m : tri_mesh_mut, nb : int, newT : int, a : int, b : int) : unit =
    if nb >= 0 andalso tmAlive (m, nb) then
      let val eNb = tmFindOppEdge (m, nb, a, b)
      in tmSetNbr (m, nb, eNb, newT) end
    else ()

  fun tmSetTriVerts (m : tri_mesh_mut, t : int, a : int, b : int, c : int) : unit =
    (gUpd (#v0 m, t, a);
     gUpd (#v1 m, t, b);
     gUpd (#v2 m, t, c);
     gUpd (#vTri m, a, t);
     gUpd (#vTri m, b, t);
     gUpd (#vTri m, c, t))

  (* Locate triangle containing point p via visibility walk with exact orient2d.
     Returns SOME (triId, onEdgeSlotOpt) or NONE if outside alive domain. *)
  fun tmLocate (m : tri_mesh_mut, startT : int, p : Geom2d.point) : (int * int option) option =
    let
      val nSlots = tmNumSlots m
      fun pickAlive s =
        if s >= 0 andalso tmAlive (m, s) then s
        else
          let
            fun scan i =
              if i >= nSlots then ~1
              else if tmAlive (m, i) then i
              else scan (i + 1)
          in scan 0 end

      fun scanAll i =
        if i >= nSlots then NONE
        else if not (tmAlive (m, i)) then scanAll (i + 1)
        else
          let
            val a = tmPt (m, gSub (#v0 m, i))
            val b = tmPt (m, gSub (#v1 m, i))
            val c = tmPt (m, gSub (#v2 m, i))
            val o0 = Geom2dMesh.orient2d (b, c, p)
            val o1 = Geom2dMesh.orient2d (c, a, p)
            val o2 = Geom2dMesh.orient2d (a, b, p)
          in
            if o0 >= 0.0 andalso o1 >= 0.0 andalso o2 >= 0.0 then
              if Real.== (o0, 0.0) then SOME (i, SOME 0)
              else if Real.== (o1, 0.0) then SOME (i, SOME 1)
              else if Real.== (o2, 0.0) then SOME (i, SOME 2)
              else SOME (i, NONE)
            else scanAll (i + 1)
          end

      val seed = pickAlive startT
      val maxSteps = Int.max (32, !(#aliveCount m) + 8)
      fun walk (cur, steps) =
        if cur < 0 orelse steps > maxSteps orelse not (tmAlive (m, cur)) then scanAll 0
        else
          let
            val a = tmPt (m, gSub (#v0 m, cur))
            val b = tmPt (m, gSub (#v1 m, cur))
            val c = tmPt (m, gSub (#v2 m, cur))
            val o0 = Geom2dMesh.orient2d (b, c, p)
            val o1 = Geom2dMesh.orient2d (c, a, p)
            val o2 = Geom2dMesh.orient2d (a, b, p)
          in
            if o0 < 0.0 then
              let val nb = tmNbr (m, cur, 0)
              in if nb >= 0 then walk (nb, steps + 1) else scanAll 0 end
            else if o1 < 0.0 then
              let val nb = tmNbr (m, cur, 1)
              in if nb >= 0 then walk (nb, steps + 1) else scanAll 0 end
            else if o2 < 0.0 then
              let val nb = tmNbr (m, cur, 2)
              in if nb >= 0 then walk (nb, steps + 1) else scanAll 0 end
            else
              ( #lastTri m := cur;
                if Real.== (o0, 0.0) then SOME (cur, SOME 0)
                else if Real.== (o1, 0.0) then SOME (cur, SOME 1)
                else if Real.== (o2, 0.0) then SOME (cur, SOME 2)
                else SOME (cur, NONE) )
          end
    in
      if seed < 0 then NONE else walk (seed, 0)
    end

  (* Perform 2-to-2 Lawson flip on unconstrained edge `e` of `t1` if illegal.
     Returns SOME ((t1, 0), (t2, 0)) of the two outer opposite edges if flipped, else NONE. *)
  fun tmTryFlip (m : tri_mesh_mut, t1 : int, e1 : int) : ((int * int) * (int * int)) option =
    if not (tmAlive (m, t1)) orelse tmConstr (m, t1, e1) then NONE
    else
      let val t2 = tmNbr (m, t1, e1)
      in
        if t2 < 0 orelse not (tmAlive (m, t2)) then NONE
        else
          let
            val p = tmVert (m, t1, e1)
            val (a, b) = tmEdgeVerts (m, t1, e1)
            val e2 = tmFindOppEdge (m, t2, a, b)
            val d = tmVert (m, t2, e2)
            val pp = tmPt (m, p)
            val pa = tmPt (m, a)
            val pb = tmPt (m, b)
            val pd = tmPt (m, d)
          in
            if Geom2dMesh.incircle (pp, pa, pb, pd) > 0.0
               andalso Geom2dMesh.orient2d (pp, pa, pd) > 0.0
               andalso Geom2dMesh.orient2d (pp, pd, pb) > 0.0 then
              let
                val sPA = (e1 + 2) mod 3
                val sBP = (e1 + 1) mod 3
                val sAD = (e2 + 1) mod 3
                val sDB = (e2 + 2) mod 3
                val (nPA, cPA, mPA) = (tmNbr (m, t1, sPA), tmConstr (m, t1, sPA), tmMarker (m, t1, sPA))
                val (nBP, cBP, mBP) = (tmNbr (m, t1, sBP), tmConstr (m, t1, sBP), tmMarker (m, t1, sBP))
                val (nAD, cAD, mAD) = (tmNbr (m, t2, sAD), tmConstr (m, t2, sAD), tmMarker (m, t2, sAD))
                val (nDB, cDB, mDB) = (tmNbr (m, t2, sDB), tmConstr (m, t2, sDB), tmMarker (m, t2, sDB))
              in
                (* t1 -> (p, a, d), t2 -> (p, d, b) *)
                tmSetTriVerts (m, t1, p, a, d);
                tmSetTriVerts (m, t2, p, d, b);
                tmSetEdgeFull (m, t1, 0, nAD, cAD, mAD);
                tmSetEdgeFull (m, t1, 1, t2, false, 0);
                tmSetEdgeFull (m, t1, 2, nPA, cPA, mPA);
                tmSetEdgeFull (m, t2, 0, nDB, cDB, mDB);
                tmSetEdgeFull (m, t2, 1, nBP, cBP, mBP);
                tmSetEdgeFull (m, t2, 2, t1, false, 0);
                tmRelinkNbr (m, nAD, t1, a, d);
                tmRelinkNbr (m, nBP, t2, b, p);
                SOME ((t1, 0), (t2, 0))
              end
            else NONE
          end
      end

  fun tmLegalizeStack (m : tri_mesh_mut, init : (int * int) list) : int list =
    let
      val touched = ref ([] : int list)
      fun loop [] = !touched
        | loop ((t, e) :: rest) =
            case tmTryFlip (m, t, e) of
              NONE => loop rest
            | SOME (p1 as (t1, _), p2 as (t2, _)) => (
                touched := t1 :: t2 :: !touched;
                loop (p1 :: p2 :: rest)
              )
    in
      loop init
    end

  (* Insert vertex `vid` strictly inside triangle `t` (1-to-3 split) and legalize. *)
  fun tmSplitTri1to3 (m : tri_mesh_mut, t : int, vid : int) : int list =
    let
      val v0 = gSub (#v0 m, t)
      val v1 = gSub (#v1 m, t)
      val v2 = gSub (#v2 m, t)
      val (n0, c0, m0) = (gSub (#n0 m, t), gSub (#c0 m, t), gSub (#m0 m, t))
      val (n1, c1, m1) = (gSub (#n1 m, t), gSub (#c1 m, t), gSub (#m1 m, t))
      val (n2, c2, m2) = (gSub (#n2 m, t), gSub (#c2 m, t), gSub (#m2 m, t))
      val t0 = t
      val t1 = tmAddTri (m, vid, v2, v0)
      val t2 = tmAddTri (m, vid, v0, v1)
    in
      tmSetTriVerts (m, t0, vid, v1, v2);
      tmSetEdgeFull (m, t0, 0, n0, c0, m0);
      tmSetEdgeFull (m, t0, 1, t1, false, 0);
      tmSetEdgeFull (m, t0, 2, t2, false, 0);
      tmSetEdgeFull (m, t1, 0, n1, c1, m1);
      tmSetEdgeFull (m, t1, 1, t2, false, 0);
      tmSetEdgeFull (m, t1, 2, t0, false, 0);
      tmSetEdgeFull (m, t2, 0, n2, c2, m2);
      tmSetEdgeFull (m, t2, 1, t0, false, 0);
      tmSetEdgeFull (m, t2, 2, t1, false, 0);
      tmRelinkNbr (m, n1, t1, v2, v0);
      tmRelinkNbr (m, n2, t2, v0, v1);
      let val flipped = tmLegalizeStack (m, [(t0, 0), (t1, 0), (t2, 0)])
      in t0 :: t1 :: t2 :: flipped end
    end

  (* Insert vertex `vid` on edge `e` of triangle `t1` (1-to-2 or 2-to-4 split) and legalize. *)
  fun tmSplitEdge (m : tri_mesh_mut, t1 : int, e1 : int, vid : int) : int list =
    let
      val c = tmVert (m, t1, e1)
      val (a, b) = tmEdgeVerts (m, t1, e1)
      val cE = tmConstr (m, t1, e1)
      val mE = tmMarker (m, t1, e1)
      val sCA = (e1 + 2) mod 3
      val sBC = (e1 + 1) mod 3
      val (nCA, cCA, mCA) = (tmNbr (m, t1, sCA), tmConstr (m, t1, sCA), tmMarker (m, t1, sCA))
      val (nBC, cBC, mBC) = (tmNbr (m, t1, sBC), tmConstr (m, t1, sBC), tmMarker (m, t1, sBC))
      val t2 = tmNbr (m, t1, e1)
    in
      if t2 < 0 orelse not (tmAlive (m, t2)) then
        let
          val ta = t1
          val tb = tmAddTri (m, vid, b, c)
        in
          tmSetTriVerts (m, ta, vid, c, a);
          tmSetEdgeFull (m, ta, 0, nCA, cCA, mCA);
          tmSetEdgeFull (m, ta, 1, ~1, cE, mE);
          tmSetEdgeFull (m, ta, 2, tb, false, 0);
          tmSetEdgeFull (m, tb, 0, nBC, cBC, mBC);
          tmSetEdgeFull (m, tb, 1, ta, false, 0);
          tmSetEdgeFull (m, tb, 2, ~1, cE, mE);
          tmRelinkNbr (m, nBC, tb, b, c);
          let val flipped = tmLegalizeStack (m, [(ta, 0), (tb, 0)])
          in ta :: tb :: flipped end
        end
      else
        let
          val e2 = tmFindOppEdge (m, t2, a, b)
          val d = tmVert (m, t2, e2)
          val sDB = (e2 + 2) mod 3
          val sAD = (e2 + 1) mod 3
          val (nDB, cDB, mDB) = (tmNbr (m, t2, sDB), tmConstr (m, t2, sDB), tmMarker (m, t2, sDB))
          val (nAD, cAD, mAD) = (tmNbr (m, t2, sAD), tmConstr (m, t2, sAD), tmMarker (m, t2, sAD))
          val ta = t1
          val tb = tmAddTri (m, vid, b, c)
          val tc = t2
          val td = tmAddTri (m, vid, a, d)
        in
          tmSetTriVerts (m, ta, vid, c, a);
          tmSetTriVerts (m, tc, vid, d, b);
          tmSetEdgeFull (m, ta, 0, nCA, cCA, mCA);
          tmSetEdgeFull (m, ta, 1, td, cE, mE);
          tmSetEdgeFull (m, ta, 2, tb, false, 0);
          tmSetEdgeFull (m, tb, 0, nBC, cBC, mBC);
          tmSetEdgeFull (m, tb, 1, ta, false, 0);
          tmSetEdgeFull (m, tb, 2, tc, cE, mE);
          tmSetEdgeFull (m, tc, 0, nDB, cDB, mDB);
          tmSetEdgeFull (m, tc, 1, tb, cE, mE);
          tmSetEdgeFull (m, tc, 2, td, false, 0);
          tmSetEdgeFull (m, td, 0, nAD, cAD, mAD);
          tmSetEdgeFull (m, td, 1, tc, false, 0);
          tmSetEdgeFull (m, td, 2, ta, cE, mE);
          tmRelinkNbr (m, nBC, tb, b, c);
          tmRelinkNbr (m, nAD, td, a, d);
          let val flipped = tmLegalizeStack (m, [(ta, 0), (tb, 0), (tc, 0), (td, 0)])
          in ta :: tb :: tc :: td :: flipped end
        end
    end

  (* Collect all alive triangles incident to vertex v (walking fan if possible, else scan). *)
  fun tmVertexStar (m : tri_mesh_mut, v : int) : int list =
    let
      val start = gSub (#vTri m, v)
      fun scanAll (i, acc) =
        if i >= tmNumSlots m then acc
        else if tmAlive (m, i) andalso tmFindVertSlot (m, i, v) >= 0 then
          (gUpd (#vTri m, v, i); scanAll (i + 1, i :: acc))
        else scanAll (i + 1, acc)
    in
      if not (tmAlive (m, start)) orelse tmFindVertSlot (m, start, v) < 0 then
        scanAll (0, [])
      else
        let
          (* Walk CCW around v: in triangle (v, a, b), edge (b, v) is slot (slot + 1) mod 3 *)
          fun walkCCW (cur, acc, steps) =
            if steps > 10000 then NONE
            else
              let
                val s = tmFindVertSlot (m, cur, v)
                val nb = tmNbr (m, cur, (s + 1) mod 3)
              in
                if nb = start then SOME (cur :: acc)
                else if nb < 0 orelse not (tmAlive (m, nb)) then NONE
                else walkCCW (nb, cur :: acc, steps + 1)
              end
          (* Walk CW if we hit a boundary *)
          fun walkCW (cur, acc, steps) =
            if steps > 10000 then acc
            else
              let
                val s = tmFindVertSlot (m, cur, v)
                val nb = tmNbr (m, cur, (s + 2) mod 3)
              in
                if nb < 0 orelse not (tmAlive (m, nb)) orelse nb = start then acc
                else walkCW (nb, nb :: acc, steps + 1)
              end
        in
          case walkCCW (start, [], 0) of
            SOME full => full
          | NONE =>
              let
                fun walkCCWOpen (cur, acc, steps) =
                  if steps > 10000 then acc
                  else
                    let
                      val s = tmFindVertSlot (m, cur, v)
                      val nb = tmNbr (m, cur, (s + 1) mod 3)
                    in
                      if nb < 0 orelse not (tmAlive (m, nb)) then acc
                      else walkCCWOpen (nb, nb :: acc, steps + 1)
                    end
                val left = walkCCWOpen (start, [start], 0)
              in
                walkCW (start, left, 0)
              end
        end
    end

  (* Ear-clip a simple CCW cavity polygon represented by vertex IDs. *)
  fun earClipCavity (m : tri_mesh_mut, polyIds : int list) : (int * int * int) list =
    let
      fun loop (vs : int list, acc : (int * int * int) list) : (int * int * int) list =
        case vs of
          [] => acc
        | [_] => acc
        | [_, _] => acc
        | [a, b, c] => (a, b, c) :: acc
        | _ =>
            let
              val arr = Array.fromList vs
              val k = Array.length arr
              fun isEar i =
                let
                  val va = Array.sub (arr, (i + k - 1) mod k)
                  val vb = Array.sub (arr, i)
                  val vc = Array.sub (arr, (i + 1) mod k)
                  val pa = tmPt (m, va)
                  val pb = tmPt (m, vb)
                  val pc = tmPt (m, vc)
                in
                  if Geom2dMesh.orient2d (pa, pb, pc) <= 0.0 then NONE
                  else
                    let
                      fun clear j =
                        if j >= k then true
                        else
                          let val vj = Array.sub (arr, j)
                          in
                            if vj = va orelse vj = vb orelse vj = vc then clear (j + 1)
                            else if pointInTriangleInclusive (tmPt (m, vj), pa, pb, pc) then false
                            else clear (j + 1)
                          end
                    in
                      if clear 0 then SOME (i, va, vb, vc, triMinAngleRad (pa, pb, pc))
                      else NONE
                    end
                end
              (* Pick best-angle valid ear for numerical conditioning *)
              fun findBest (i, best) =
                if i >= k then best
                else
                  case isEar i of
                    NONE => findBest (i + 1, best)
                  | SOME cand =>
                      (case best of
                         NONE => findBest (i + 1, SOME cand)
                       | SOME b =>
                           if #5 cand > #5 b then findBest (i + 1, SOME cand)
                           else findBest (i + 1, best))
              fun removeAt idx =
                List.tabulate (k - 1, fn j => Array.sub (arr, if j < idx then j else j + 1))
            in
              case findBest (0, NONE) of
                SOME (idx, va, vb, vc, _) => loop (removeAt idx, (va, vb, vc) :: acc)
              | NONE =>
                  (* Fallback for collinear vertices on cavity chain: pick any non-negative orient ear *)
                  let
                    fun findFallback i =
                      if i >= k then
                        Geom2dError.fail (Geom2dError.DegenerateGeometry, "ear clipping failed on CDT cavity")
                      else
                        let
                          val va = Array.sub (arr, (i + k - 1) mod k)
                          val vb = Array.sub (arr, i)
                          val vc = Array.sub (arr, (i + 1) mod k)
                        in
                          if Geom2dMesh.orient2d (tmPt (m, va), tmPt (m, vb), tmPt (m, vc)) > 0.0 then
                            (i, va, vb, vc)
                          else findFallback (i + 1)
                        end
                    val (idx, va, vb, vc) = findFallback 0
                  in
                    loop (removeAt idx, (va, vb, vc) :: acc)
                  end
            end
    in
      loop (polyIds, [])
    end

  (* Recover constrained segment (u, v) with marker mk via exact cavity re-triangulation. *)
  fun tmRecoverSegment (m : tri_mesh_mut, u : int, v : int, mk : int) : unit =
    if u = v then ()
    else
      let
        val pu = tmPt (m, u)
        val pv = tmPt (m, v)
        val star = tmVertexStar (m, u)

        (* Check if edge (u, v) already exists in u's star *)
        fun findExisting [] = NONE
          | findExisting (t :: ts) =
              let
                val s = tmFindVertSlot (m, t, u)
                val (a, b) = tmEdgeVerts (m, t, s)
              in
                if a = v then SOME (t, (s + 2) mod 3) (* edge (u, a) *)
                else if b = v then SOME (t, (s + 1) mod 3) (* edge (b, u) *)
                else findExisting ts
              end
      in
        case findExisting star of
          SOME (t, e) =>
            let
              val nb = tmNbr (m, t, e)
              val (ea, eb) = tmEdgeVerts (m, t, e)
            in
              tmSetConstr (m, t, e, true);
              tmSetMarker (m, t, e, mk);
              if nb >= 0 andalso tmAlive (m, nb) then
                let val eNb = tmFindOppEdge (m, nb, ea, eb)
                in
                  tmSetConstr (m, nb, eNb, true);
                  tmSetMarker (m, nb, eNb, mk)
                end
              else ()
            end
        | NONE =>
            let
              (* Find triangle in u's star crossed by ray u -> v, or collinear intermediate vertex *)
              datatype start_res =
                  Collinear of int
                | CrossTri of int * int * int (* triId, rightVert, leftVert *)

              fun findStart [] =
                    Geom2dError.fail (Geom2dError.DegenerateGeometry, "could not locate ray for constrained segment")
                | findStart (t :: ts) =
                    let
                      val s = tmFindVertSlot (m, t, u)
                      val (a, b) = tmEdgeVerts (m, t, s)
                      val pa = tmPt (m, a)
                      val pb = tmPt (m, b)
                      val oa = Geom2dMesh.orient2d (pu, pv, pa)
                      val ob = Geom2dMesh.orient2d (pu, pv, pb)
                    in
                      if Real.== (oa, 0.0) andalso dotPt (pa, pv, pu) > 0.0 then Collinear a
                      else if Real.== (ob, 0.0) andalso dotPt (pb, pv, pu) > 0.0 then Collinear b
                      else if oa < 0.0 andalso ob > 0.0 then CrossTri (t, a, b)
                      else findStart ts
                    end
            in
              case findStart star of
                Collinear w =>
                  (tmRecoverSegment (m, u, w, mk); tmRecoverSegment (m, w, v, mk))
              | CrossTri (t0, a0, b0) =>
                  let
                    val extEdges : (int * bool * int) pair_ht = htNew 32
                    fun recordExt (t, e) =
                      let val (x, y) = tmEdgeVerts (m, t, e)
                      in htInsert (extEdges, (x, y), (tmNbr (m, t, e), tmConstr (m, t, e), tmMarker (m, t, e))) end

                    val s0 = tmFindVertSlot (m, t0, u)
                    val () = recordExt (t0, (s0 + 2) mod 3) (* (u, a0) *)
                    val () = recordExt (t0, (s0 + 1) mod 3) (* (b0, u) *)
                    val () =
                      if tmConstr (m, t0, s0) then
                        Geom2dError.fail (Geom2dError.NonSimplePolygon, "constrained segments intersect during CDT recovery")
                      else ()

                    datatype walk_res =
                        HitCollinear of int
                      | ReachedV of int list * int list * int list

                    fun walk (curT, a, b, crossed, upperAcc, lowerAcc) =
                      let
                        val eCross = tmFindOppEdge (m, curT, b, a) (* edge (a, b) in curT *)
                        val () =
                          if tmConstr (m, curT, eCross) then
                            Geom2dError.fail (Geom2dError.NonSimplePolygon, "constrained segments intersect during CDT recovery")
                          else ()
                        val nxt = tmNbr (m, curT, eCross)
                      in
                        if nxt < 0 orelse not (tmAlive (m, nxt)) then
                          Geom2dError.fail (Geom2dError.DegenerateGeometry, "segment recovery walked off super-box")
                        else
                          let
                            val eIn = tmFindOppEdge (m, nxt, a, b)
                            val w = tmVert (m, nxt, eIn)
                            val crossed' = nxt :: crossed
                          in
                            if w = v then (
                              recordExt (nxt, (eIn + 1) mod 3); (* (a, w) = (a, v) *)
                              recordExt (nxt, (eIn + 2) mod 3); (* (w, b) = (v, b) *)
                              ReachedV (crossed', upperAcc, lowerAcc)
                            ) else
                              let val ow = Geom2dMesh.orient2d (pu, pv, tmPt (m, w))
                              in
                                if Real.== (ow, 0.0) then HitCollinear w
                                else if ow > 0.0 then (
                                  recordExt (nxt, (eIn + 2) mod 3); (* (w, b) on upper chain *)
                                  walk (nxt, a, w, crossed', w :: upperAcc, lowerAcc)
                                ) else (
                                  recordExt (nxt, (eIn + 1) mod 3); (* (a, w) on lower chain *)
                                  walk (nxt, w, b, crossed', upperAcc, w :: lowerAcc)
                                )
                              end
                          end
                      end
                  in
                    case walk (t0, a0, b0, [t0], [b0], [a0]) of
                      HitCollinear w =>
                        (tmRecoverSegment (m, u, w, mk); tmRecoverSegment (m, w, v, mk))
                    | ReachedV (crossed, upperRev, lowerRev) =>
                        let
                          val upperPoly = u :: v :: upperRev
                          val lowerPoly = u :: List.revAppend (lowerRev, [v])
                          val upperTris = earClipCavity (m, upperPoly)
                          val lowerTris = earClipCavity (m, lowerPoly)
                          val () = List.app (fn t => tmKillTri (m, t)) crossed

                          val newEdgeMap : (int * int) pair_ht = htNew 64
                          val newTriIds = ref ([] : int list)
                          val internalEdges = ref ([] : (int * int) list)

                          fun installTri (x, y, z) =
                            let
                              val tid = tmAddTri (m, x, y, z)
                              val () = newTriIds := tid :: !newTriIds
                              fun wireEdge (eSlot, pA, pB) =
                                let
                                  val isMainSeg =
                                    (pA = u andalso pB = v) orelse (pA = v andalso pB = u)
                                in
                                  case htFind (extEdges, (pA, pB)) of
                                    SOME (nb, isC, mkE) => (
                                      tmSetEdgeFull (m, tid, eSlot, nb, isC, mkE);
                                      tmRelinkNbr (m, nb, tid, pA, pB)
                                    )
                                  | NONE =>
                                      (case htRemove (newEdgeMap, (pB, pA)) of
                                         SOME (oTid, oSlot) =>
                                           if isMainSeg then
                                             tmLinkPair (m, tid, eSlot, oTid, oSlot, true, mk)
                                           else (
                                             tmLinkPair (m, tid, eSlot, oTid, oSlot, false, 0);
                                             internalEdges := (tid, eSlot) :: !internalEdges
                                           )
                                       | NONE =>
                                           htInsert (newEdgeMap, (pA, pB), (tid, eSlot)))
                                end
                            in
                              wireEdge (0, y, z);
                              wireEdge (1, z, x);
                              wireEdge (2, x, y)
                            end

                          val () = List.app installTri upperTris
                          val () = List.app installTri lowerTris

                          (* Iterative Lawson legalization of all unconstrained edges inside the cavity *)
                          fun legalizeCavity pass =
                            if pass > 64 then ()
                            else
                              let
                                val changed = ref false
                                fun checkTri tid =
                                  if not (tmAlive (m, tid)) then ()
                                  else
                                    let
                                      fun tryE e =
                                        if e >= 3 then ()
                                        else
                                          case tmTryFlip (m, tid, e) of
                                            NONE => tryE (e + 1)
                                          | SOME _ => (changed := true; tryE (e + 1))
                                    in tryE 0 end
                              in
                                List.app checkTri (!newTriIds);
                                if !changed then legalizeCavity (pass + 1) else ()
                              end
                        in
                          legalizeCavity 0
                        end
                  end
            end
      end

  (* Build the carved in-domain mutable CDT from a validated PSLG.
     All outside / super-box / hole triangles are deleted (`alive = false`),
     and boundary edges have `nbr = ~1, constr = true`. *)
  fun buildDomainCdtMut (pslg : pslg) : tri_mesh_mut =
    let
      val () = validatePslg pslg
      val pts = #points pslg
      val segs = #segments pslg
      val segMk = #segmentMarkers pslg
      val ptMk = #pointMarkers pslg
      val holes = #holes pslg
      val np = Vector.length pts
      val ns = Vector.length segs

      (* Compute bounding box *)
      val p0 = Vector.sub (pts, 0)
      val (minX, maxX, minY, maxY) =
        Vector.foldl (fn (p, (x0, x1, y0, y1)) =>
          (Real.min (x0, #x p), Real.max (x1, #x p),
           Real.min (y0, #y p), Real.max (y1, #y p)))
          (#x p0, #x p0, #y p0, #y p0) pts
      val span = Real.max (maxX - minX, maxY - minY)
      val () =
        if span <= 0.0 then
          Geom2dError.fail (Geom2dError.DegenerateGeometry, "PSLG points are collinear or coincident")
        else ()
      val pad = 10.0 * span

      val m = tmNew (np + 16, np * 3 + 16)
      (* Super-box corners: indices 0, 1, 2, 3 *)
      val _ = tmAddVert (m, Geom2d.pt (minX - pad, minY - pad), 0)
      val _ = tmAddVert (m, Geom2d.pt (maxX + pad, minY - pad), 0)
      val _ = tmAddVert (m, Geom2d.pt (maxX + pad, maxY + pad), 0)
      val _ = tmAddVert (m, Geom2d.pt (minX - pad, maxY + pad), 0)

      val tA = tmAddTri (m, 0, 1, 2)
      val tB = tmAddTri (m, 0, 2, 3)
      val () = tmLinkPair (m, tA, 1, tB, 2, false, 0)

      (* Add all PSLG vertices (shifted by +4) *)
      val () =
        let
          fun addPts i =
            if i >= np then ()
            else
              let val mk = if Vector.length ptMk > 0 then Vector.sub (ptMk, i) else 0
              in
                ignore (tmAddVert (m, Vector.sub (pts, i), mk));
                addPts (i + 1)
              end
        in addPts 0 end

      (* Insert vertices in x-sorted spatial locality order *)
      val insOrder = mergeSort (fn (i, j) =>
        let val pi = Vector.sub (pts, i) val pj = Vector.sub (pts, j)
        in
          case Real.compare (#x pi, #x pj) of
            EQUAL => Real.compare (#y pi, #y pj)
          | ord => ord
        end) (List.tabulate (np, fn i => i))

      val () = List.app (fn idx =>
        let
          val vid = idx + 4
          val p = tmPt (m, vid)
        in
          case tmLocate (m, !(#lastTri m), p) of
            NONE => Geom2dError.fail (Geom2dError.DegenerateGeometry, "failed to locate PSLG vertex in super-box")
          | SOME (t, NONE) => ignore (tmSplitTri1to3 (m, t, vid))
          | SOME (t, SOME e) => ignore (tmSplitEdge (m, t, e, vid))
        end) insOrder

      (* Recover all constrained segments *)
      val () = Vector.appi (fn (i, (u, v)) =>
        let val mk = if Vector.length segMk > 0 then Vector.sub (segMk, i) else 1
        in tmRecoverSegment (m, u + 4, v + 4, mk) end) segs

      (* Classify inside vs outside triangles *)
      val nSlots = tmNumSlots m
      val isOutside = Array.array (nSlots, false)
      fun touchesSuper t =
        gSub (#v0 m, t) < 4 orelse gSub (#v1 m, t) < 4 orelse gSub (#v2 m, t) < 4

      fun markSuper i =
        if i >= nSlots then ()
        else (
          if tmAlive (m, i) andalso touchesSuper i then Array.update (isOutside, i, true) else ();
          markSuper (i + 1)
        )
      val () = markSuper 0

      (* BFS flood fill outside across UNCONSTRAINED edges *)
      fun floodOutside (seeds : int list) =
        let
          val q = gNew (Int.max (32, List.length seeds * 2), 0)
          val head = ref 0
          val () = List.app (fn t =>
            if t >= 0 andalso tmAlive (m, t) andalso not (Array.sub (isOutside, t)) then (
              Array.update (isOutside, t, true);
              ignore (gPush (q, t))
            ) else ()) seeds
          fun step () =
            if !head >= gLen q then ()
            else
              let
                val cur = gSub (q, !head)
                val () = head := !head + 1
                fun pushNbr e =
                  if e >= 3 then ()
                  else (
                    if not (tmConstr (m, cur, e)) then
                      let val nb = tmNbr (m, cur, e)
                      in
                        if nb >= 0 andalso tmAlive (m, nb) andalso not (Array.sub (isOutside, nb)) then (
                          Array.update (isOutside, nb, true);
                          ignore (gPush (q, nb))
                        ) else ()
                      end
                    else ();
                    pushNbr (e + 1)
                  )
              in
                pushNbr 0;
                step ()
              end
        in
          step ()
        end

      (* Determine whether constrained segments form pure closed loops (all even constrained degrees) *)
      val cDeg = Array.array (np, 0)
      val () = Vector.app (fn (u, v) => (
        Array.update (cDeg, u, Array.sub (cDeg, u) + 1);
        Array.update (cDeg, v, Array.sub (cDeg, v) + 1)
      )) segs
      val allClosedLoops =
        ns > 0 andalso
        let
          fun check i =
            if i >= np then true
            else if (Array.sub (cDeg, i) mod 2) <> 0 then false
            else check (i + 1)
        in check 0 end

      val () =
        if Vector.length holes > 0 then
          let
            (* Flood from all finite triangles adjacent to super-box across unconstrained edges *)
            val superAdj = ref ([] : int list)
            fun gatherSuperAdj t =
              if t >= nSlots then ()
              else (
                if tmAlive (m, t) andalso touchesSuper t then
                  let
                    fun ck e =
                      if e >= 3 then ()
                      else (
                        if not (tmConstr (m, t, e)) then
                          let val nb = tmNbr (m, t, e)
                          in
                            if nb >= 0 andalso tmAlive (m, nb) andalso not (touchesSuper nb) then
                              superAdj := nb :: !superAdj
                            else ()
                          end
                        else ();
                        ck (e + 1)
                      )
                  in ck 0 end
                else ();
                gatherSuperAdj (t + 1)
              )
            val () = gatherSuperAdj 0
            val () = floodOutside (!superAdj)
            val holeTris =
              Vector.foldl (fn (hp, acc) =>
                case tmLocate (m, !(#lastTri m), hp) of
                  SOME (t, _) => if not (touchesSuper t) then t :: acc else acc
                | NONE => acc) [] holes
          in
            floodOutside holeTris
          end
        else if allClosedLoops then
          (* Group finite triangles into connected components separated by constrained edges,
             then test exact even-odd parity once per component! *)
          let
            val visited = Array.array (nSlots, false)
            fun scanComp t =
              if t >= nSlots then ()
              else if not (tmAlive (m, t)) orelse Array.sub (isOutside, t) orelse Array.sub (visited, t) then
                scanComp (t + 1)
              else
                let
                  val comp = gNew (32, 0)
                  val head = ref 0
                  val () = Array.update (visited, t, true)
                  val () = ignore (gPush (comp, t))
                  fun bfs () =
                    if !head >= gLen comp then ()
                    else
                      let
                        val cur = gSub (comp, !head)
                        val () = head := !head + 1
                        fun ck e =
                          if e >= 3 then ()
                          else (
                            if not (tmConstr (m, cur, e)) then
                              let val nb = tmNbr (m, cur, e)
                              in
                                if nb >= 0 andalso tmAlive (m, nb)
                                   andalso not (Array.sub (isOutside, nb))
                                   andalso not (Array.sub (visited, nb)) then (
                                  Array.update (visited, nb, true);
                                  ignore (gPush (comp, nb))
                                ) else ()
                              end
                            else ();
                            ck (e + 1)
                          )
                      in ck 0; bfs () end
                  val () = bfs ()
                  val c = triCentroid (tmPt (m, gSub (#v0 m, t)),
                                       tmPt (m, gSub (#v1 m, t)),
                                       tmPt (m, gSub (#v2 m, t)))
                  val inside = pointInSegmentsEvenOdd (c, pts, segs)
                  val () =
                    if not inside then
                      let
                        val nComp = gLen comp
                        fun mark i =
                          if i >= nComp then ()
                          else (Array.update (isOutside, gSub (comp, i), true); mark (i + 1))
                      in mark 0 end
                    else ()
                in
                  scanComp (t + 1)
                end
          in
            scanComp 0
          end
        else
          (* Open internal constraints without hole seeds: carve exterior concavities only *)
          let
            val superAdj = ref ([] : int list)
            fun gatherSuperAdj t =
              if t >= nSlots then ()
              else (
                if tmAlive (m, t) andalso touchesSuper t then
                  let
                    fun ck e =
                      if e >= 3 then ()
                      else (
                        if not (tmConstr (m, t, e)) then
                          let val nb = tmNbr (m, t, e)
                          in
                            if nb >= 0 andalso tmAlive (m, nb) andalso not (touchesSuper nb) then
                              superAdj := nb :: !superAdj
                            else ()
                          end
                        else ();
                        ck (e + 1)
                      )
                  in ck 0 end
                else ();
                gatherSuperAdj (t + 1)
              )
          in
            gatherSuperAdj 0;
            floodOutside (!superAdj)
          end

      (* Delete outside triangles and unlink neighbors across domain boundary *)
      fun prune i =
        if i >= nSlots then ()
        else (
          if tmAlive (m, i) then
            if Array.sub (isOutside, i) then tmKillTri (m, i)
            else
              let
                fun ck e =
                  if e >= 3 then ()
                  else (
                    let val nb = tmNbr (m, i, e)
                    in
                      if nb >= 0 andalso (not (tmAlive (m, nb)) orelse Array.sub (isOutside, nb)) then (
                        tmSetNbr (m, i, e, ~1);
                        tmSetConstr (m, i, e, true);
                        if tmMarker (m, i, e) = 0 then tmSetMarker (m, i, e, 1) else ()
                      ) else ()
                    end;
                    ck (e + 1)
                  )
              in ck 0 end
          else ();
          prune (i + 1)
        )
      val () = prune 0

      (* Refresh vTri to point only to surviving triangles *)
      val nvAll = tmNumVerts m
      fun clearVTri v =
        if v >= nvAll then ()
        else (gUpd (#vTri m, v, ~1); clearVTri (v + 1))
      val () = clearVTri 0
      fun setVTri t =
        if t >= nSlots then ()
        else (
          if tmAlive (m, t) then (
            gUpd (#vTri m, gSub (#v0 m, t), t);
            gUpd (#vTri m, gSub (#v1 m, t), t);
            gUpd (#vTri m, gSub (#v2 m, t), t);
            #lastTri m := t
          ) else ();
          setVTri (t + 1)
        )
      val () = setVTri 0
    in
      if !(#aliveCount m) <= 0 then
        Geom2dError.fail (Geom2dError.DegenerateGeometry, "CDT produced no triangles inside domain")
      else m
    end

  (* Export mutable tri_mesh_mut to immutable compact fem_mesh. *)
  fun tmExport (m : tri_mesh_mut) : fem_mesh =
    let
      val nvAll = tmNumVerts m
      val nSlots = tmNumSlots m
      val remap = Array.array (nvAll, ~1)
      val ptsG = gNew (nvAll, Geom2d.origin)
      val pMkG = gNew (nvAll, 0)
      val trisG = gNew (!(#aliveCount m), (0, 0, 0))
      val bndG = gNew (64, (0, 0, 0))
      val seenBnd : unit pair_ht = htNew 128

      fun mapV v =
        let val r = Array.sub (remap, v)
        in
          if r >= 0 then r
          else
            let val id = gPush (ptsG, tmPt (m, v))
            in
              ignore (gPush (pMkG, gSub (#pMk m, v)));
              Array.update (remap, v, id);
              id
            end
        end

      fun scanT t =
        if t >= nSlots then ()
        else (
          if tmAlive (m, t) then
            let
              val a = mapV (gSub (#v0 m, t))
              val b = mapV (gSub (#v1 m, t))
              val c = mapV (gSub (#v2 m, t))
              val _ = gPush (trisG, (a, b, c))
              fun checkE e =
                if e >= 3 then ()
                else (
                  if tmConstr (m, t, e) then
                    let
                      val (u0, v0) = tmEdgeVerts (m, t, e)
                      val u = mapV u0
                      val v = mapV v0
                      val mk = tmMarker (m, t, e)
                      val key = canonPair (u, v)
                    in
                      case htFind (seenBnd, key) of
                        SOME () => ()
                      | NONE => (
                          htInsert (seenBnd, key, ());
                          ignore (gPush (bndG, (u, v, mk)));
                          if gSub (pMkG, u) = 0 andalso mk <> 0 then gUpd (pMkG, u, mk) else ();
                          if gSub (pMkG, v) = 0 andalso mk <> 0 then gUpd (pMkG, v, mk) else ()
                        )
                    end
                  else ();
                  checkE (e + 1)
                )
            in
              checkE 0
            end
          else ();
          scanT (t + 1)
        )
      val () = scanT 0
    in
      {
        points = gToVector ptsG,
        triangles = gToVector trisG,
        boundaryEdges = gToVector bndG,
        pointMarkers = gToVector pMkG
      }
    end

  fun constrainedDelaunay (pslg : pslg) : fem_mesh =
    tmExport (buildDomainCdtMut pslg)

  (* ---- Ruppert / Chew 2D Delaunay Refinement (d06ab) ---- *)

  fun validateRefineOptions (opts : refine_options) : real =
    let
      val () = checkFinite ("minAngleDeg", #minAngleDeg opts)
      val () =
        if #minAngleDeg opts < 0.0 orelse #minAngleDeg opts > 34.0 then
          Geom2dError.fail (Geom2dError.InvalidInput,
            "minAngleDeg must lie in [0.0, 34.0] for Ruppert/Chew termination")
        else ()
      val () =
        case #maxArea opts of
          NONE => ()
        | SOME a => checkPosFinite ("maxArea", a)
      val () =
        if #maxVertices opts < 3 then
          Geom2dError.fail (Geom2dError.InvalidInput, "maxVertices must be at least 3")
        else if #maxTriangles opts < 1 then
          Geom2dError.fail (Geom2dError.InvalidInput, "maxTriangles must be at least 1")
        else ()
    in
      Real.min (#minAngleDeg opts, 33.0)
    end

  (* Detect vertices where two constrained segments meet at an acute angle (< 60 deg),
     used for Shewchuk concentric-shell splitting and small-angle corner protection. *)
  fun computeSharpConstrainedVertices (m : tri_mesh_mut, thetaMinRad : real)
      : bool array * bool array =
    let
      val nv = tmNumVerts m
      val nSlots = tmNumSlots m
      val isAcute = Array.array (nv, false)
      val isBelowMin = Array.array (nv, false)
      val adj = Array.array (nv, [] : int list)
      val seen : unit pair_ht = htNew 128

      fun gather t =
        if t >= nSlots then ()
        else (
          if tmAlive (m, t) then
            let
              fun ck e =
                if e >= 3 then ()
                else (
                  if tmConstr (m, t, e) then
                    let
                      val (u, v) = tmEdgeVerts (m, t, e)
                      val key = canonPair (u, v)
                    in
                      case htFind (seen, key) of
                        SOME () => ()
                      | NONE => (
                          htInsert (seen, key, ());
                          Array.update (adj, u, v :: Array.sub (adj, u));
                          Array.update (adj, v, u :: Array.sub (adj, v))
                        )
                    end
                  else ();
                  ck (e + 1)
                )
            in ck 0 end
          else ();
          gather (t + 1)
        )
      val () = gather 0

      val acuteRad = 60.0 * degToRad
      fun checkV v =
        if v >= nv then ()
        else
          let
            val nbs = Array.sub (adj, v)
            val pv = tmPt (m, v)
            fun pairs [] = ()
              | pairs (u :: us) = (
                  List.app (fn w =>
                    let
                      val ux = #x (tmPt (m, u)) - #x pv
                      val uy = #y (tmPt (m, u)) - #y pv
                      val wx = #x (tmPt (m, w)) - #x pv
                      val wy = #y (tmPt (m, w)) - #y pv
                      val ang = Math.atan2 (Real.abs (ux * wy - uy * wx), ux * wx + uy * wy)
                    in
                      if ang < acuteRad - 1.0e~6 then Array.update (isAcute, v, true) else ();
                      if ang < thetaMinRad - 1.0e~6 then Array.update (isBelowMin, v, true) else ()
                    end) us;
                  pairs us
                )
          in
            pairs nbs;
            checkV (v + 1)
          end
      val () = checkV 0
    in
      (isAcute, isBelowMin)
    end

  fun refineMutRuppert (opts : refine_options, m : tri_mesh_mut) : fem_mesh =
    let
      val effMinDeg = validateRefineOptions opts
      val thetaMinRad = effMinDeg * degToRad
      val maxVerts = #maxVertices opts
      val maxTris = #maxTriangles opts
      val allowBndSplit = #allowBoundarySplit opts
      val maxAreaOpt = #maxArea opts
      val sizingOpt = #sizing opts

      (* Count initial alive vertices *)
      val usedVertCount = ref 0
      val () =
        let
          val nv0 = tmNumVerts m
          fun countV i =
            if i >= nv0 then ()
            else (
              if gSub (#vTri m, i) >= 0 then usedVertCount := !usedVertCount + 1 else ();
              countV (i + 1)
            )
        in countV 0 end
      val () =
        if !usedVertCount > maxVerts then
          Geom2dError.fail (Geom2dError.LimitExceeded, "initial mesh vertex count exceeds maxVertices")
        else if !(#aliveCount m) > maxTris then
          Geom2dError.fail (Geom2dError.LimitExceeded, "initial mesh triangle count exceeds maxTriangles")
        else ()

      (* Compute domain diameter for underflow safety guard *)
      val (domMinX, domMaxX, domMinY, domMaxY) =
        let
          val nv0 = tmNumVerts m
          fun go (i, init, x0, x1, y0, y1) =
            if i >= nv0 then (x0, x1, y0, y1)
            else if gSub (#vTri m, i) < 0 then go (i + 1, init, x0, x1, y0, y1)
            else
              let val p = tmPt (m, i)
              in
                if not init then go (i + 1, true, #x p, #x p, #y p, #y p)
                else go (i + 1, true,
                         Real.min (x0, #x p), Real.max (x1, #x p),
                         Real.min (y0, #y p), Real.max (y1, #y p))
              end
        in go (0, false, 0.0, 0.0, 0.0, 0.0) end
      val domDiam = Math.sqrt ((domMaxX - domMinX) * (domMaxX - domMinX)
                               + (domMaxY - domMinY) * (domMaxY - domMinY))
      val minEdgeEpsSq = (1.0e~10 * domDiam) * (1.0e~10 * domDiam)

      val (origAcute, origBelowMin) = computeSharpConstrainedVertices (m, thetaMinRad)
      val origNv = Array.length origAcute
      fun isAcuteOrig v = v < origNv andalso Array.sub (origAcute, v)
      fun isSharpCorner v = v < origNv andalso Array.sub (origBelowMin, v)

      (* Check if constrained edge (t, e) is encroached by opposite vertex of t (or its twin). *)
      fun isSubsegEncroachedByPt (a : Geom2d.point, b : Geom2d.point, p : Geom2d.point) : bool =
        let val l2 = distSq (a, b)
        in l2 > minEdgeEpsSq andalso dotPt (a, b, p) < ~1.0e~11 * l2 end

      fun isEdgeEncroached (t : int, e : int) : bool =
        if not (tmAlive (m, t)) orelse not (tmConstr (m, t, e)) then false
        else
          let
            val (u, v) = tmEdgeVerts (m, t, e)
            val pu = tmPt (m, u)
            val pv = tmPt (m, v)
            val opp1 = tmPt (m, tmVert (m, t, e))
          in
            if isSubsegEncroachedByPt (pu, pv, opp1) then true
            else
              let val nb = tmNbr (m, t, e)
              in
                if nb >= 0 andalso tmAlive (m, nb) then
                  let
                    val eNb = tmFindOppEdge (m, nb, u, v)
                    val opp2 = tmPt (m, tmVert (m, nb, eNb))
                  in isSubsegEncroachedByPt (pu, pv, opp2) end
                else false
              end
          end

      (* Evaluate whether triangle t is bad and its priority (larger = worse). *)
      val betaTarget =
        if thetaMinRad > 1.0e~6 then 1.0 / (2.0 * Math.sin thetaMinRad)
        else 1.0e30

      fun triBadScore (t : int) : (real * bool) option =
        if not (tmAlive (m, t)) then NONE
        else
          let
            val v0 = gSub (#v0 m, t)
            val v1 = gSub (#v1 m, t)
            val v2 = gSub (#v2 m, t)
            val p0 = tmPt (m, v0)
            val p1 = tmPt (m, v1)
            val p2 = tmPt (m, v2)
            val area = 0.5 * Geom2dMesh.orient2d (p0, p1, p2)
            val l01Sq = distSq (p0, p1)
            val l12Sq = distSq (p1, p2)
            val l20Sq = distSq (p2, p0)
            val maxLSq = Real.max (l01Sq, Real.max (l12Sq, l20Sq))
            val minLSq = Real.min (l01Sq, Real.min (l12Sq, l20Sq))
          in
            if area <= 0.0 orelse maxLSq <= minEdgeEpsSq then NONE
            else
              let
                val (a0, a1, a2) = triAnglesRad (p0, p1, p2)
                val minA = Real.min (a0, Real.min (a1, a2))
                (* Skip angle-refinement on angles strictly pinned at a sharp input corner *)
                val pinnedSharp =
                  (Real.== (minA, a0) andalso isSharpCorner v0)
                  orelse (Real.== (minA, a1) andalso isSharpCorner v1)
                  orelse (Real.== (minA, a2) andalso isSharpCorner v2)
                val skinny =
                  thetaMinRad > 0.0 andalso not pinnedSharp
                  andalso minA < thetaMinRad - 1.0e~7
                  andalso minLSq > 16.0 * minEdgeEpsSq
                val overArea =
                  case maxAreaOpt of
                    NONE => false
                  | SOME aMax => area > aMax * (1.0 + 1.0e~9)
                val overSize =
                  case sizingOpt of
                    NONE => false
                  | SOME hFn =>
                      let
                        val h = hFn (triCentroid (p0, p1, p2))
                        val () = checkPosFinite ("sizing function value", h)
                      in
                        Math.sqrt maxLSq > h * 1.05
                      end
              in
                if not skinny andalso not overArea andalso not overSize then NONE
                else
                  let
                    val score =
                      if skinny then 100.0 + (thetaMinRad - minA) * radToDeg + Math.sqrt maxLSq
                      else if overArea then
                        (case maxAreaOpt of SOME aMax => 10.0 + area / aMax | NONE => 10.0)
                      else 5.0 + Math.sqrt maxLSq
                  in
                    SOME (score, skinny)
                  end
              end
          end

      (* Priority queues: encroached subsegments (max-length first), bad triangles (worst first) *)
      val encHeap : (int * int * int * int) min_heap = heapNew (128, (0, 0, 0, 0))
      val badHeap : (int * bool) min_heap = heapNew (256, (0, false))

      fun enqueueIfEnc (t : int, e : int) : unit =
        if allowBndSplit andalso isEdgeEncroached (t, e) then
          let
            val (u, v) = tmEdgeVerts (m, t, e)
            val l2 = distSq (tmPt (m, u), tmPt (m, v))
          in
            heapPush (encHeap, ~l2, (t, e, u, v))
          end
        else ()

      fun enqueueIfBad (t : int) : unit =
        case triBadScore t of
          NONE => ()
        | SOME (sc, isSkinny) => heapPush (badHeap, ~sc, (t, isSkinny))

      fun inspectTriangles (ts : int list) : unit =
        List.app (fn t =>
          if tmAlive (m, t) then (
            enqueueIfEnc (t, 0);
            enqueueIfEnc (t, 1);
            enqueueIfEnc (t, 2);
            enqueueIfBad t
          ) else ()) ts

      (* Initial scan *)
      val () =
        let
          val n0 = tmNumSlots m
          fun scan i =
            if i >= n0 then ()
            else (
              if tmAlive (m, i) then (
                enqueueIfEnc (i, 0);
                enqueueIfEnc (i, 1);
                enqueueIfEnc (i, 2);
                enqueueIfBad i
              ) else ();
              scan (i + 1)
            )
        in scan 0 end

      (* Split an encroached constrained edge using concentric-shell placement near acute corners *)
      fun computeSubsegSplitPt (u : int, v : int) : Geom2d.point =
        let
          val pu = tmPt (m, u)
          val pv = tmPt (m, v)
          val acU = isAcuteOrig u
          val acV = isAcuteOrig v
        in
          if acU = acV then midpoint (pu, pv)
          else
            let
              val len = Geom2d.dist (pu, pv)
              val half = 0.5 * len
              (* Nearest power of two to half *)
              val p2 =
                let
                  val k = Real.round (Math.ln half / Math.ln 2.0)
                  val r = Math.pow (2.0, Real.fromInt k)
                in
                  if r > 0.25 * len andalso r < 0.75 * len then r else half
                end
              val frac = p2 / len
            in
              if acU then Geom2d.lerpPt frac (pu, pv)
              else Geom2d.lerpPt (1.0 - frac) (pu, pv)
            end
        end

      fun checkBudgets () : unit =
        if !usedVertCount >= maxVerts then
          Geom2dError.fail (Geom2dError.LimitExceeded, "Ruppert refinement exceeded maxVertices")
        else if !(#aliveCount m) >= maxTris then
          Geom2dError.fail (Geom2dError.LimitExceeded, "Ruppert refinement exceeded maxTriangles")
        else ()

      (* Find live (t, e) corresponding to constrained vertices (u, v). *)
      fun findLiveEdge (tHint : int, eHint : int, u : int, v : int) : (int * int) option =
        if tmAlive (m, tHint) andalso tmConstr (m, tHint, eHint) then
          let val (a, b) = tmEdgeVerts (m, tHint, eHint)
          in
            if (a = u andalso b = v) orelse (a = v andalso b = u) then SOME (tHint, eHint)
            else NONE
          end
        else NONE

      fun splitSubseg (t : int, e : int) : unit =
        let
          val () = checkBudgets ()
          val (u, v) = tmEdgeVerts (m, t, e)
          val mk = tmMarker (m, t, e)
          val sp = computeSubsegSplitPt (u, v)
          val vid = tmAddVert (m, sp, mk)
          val () = usedVertCount := !usedVertCount + 1
          val touched = tmSplitEdge (m, t, e, vid)
        in
          inspectTriangles touched
        end

      (* Compute circumcenter or Ungor off-center for bad triangle t *)
      fun computeSteinerPoint (t : int, isSkinny : bool) : Geom2d.point option =
        let
          val a = tmPt (m, gSub (#v0 m, t))
          val b = tmPt (m, gSub (#v1 m, t))
          val c = tmPt (m, gSub (#v2 m, t))
        in
          case circumcenter2d (a, b, c) of
            NONE => NONE
          | SOME (cc, _) =>
              if not isSkinny orelse betaTarget > 5.0 orelse betaTarget <= 0.55 then SOME cc
              else
                let
                  val l01 = distSq (a, b)
                  val l12 = distSq (b, c)
                  val l20 = distSq (c, a)
                  val (p, q) =
                    if l01 <= l12 andalso l01 <= l20 then (a, b)
                    else if l12 <= l20 then (b, c)
                    else (c, a)
                  val l = Geom2d.dist (p, q)
                  val mid = midpoint (p, q)
                  val ux = ~(#y q - #y p) / l
                  val uy = (#x q - #x p) / l
                  val dcc = (#x cc - #x mid) * ux + (#y cc - #y mid) * uy
                  val disc = Real.max (0.0, betaTarget * betaTarget - 0.25)
                  val hoff = l * (betaTarget + Math.sqrt disc) * 0.99
                in
                  if dcc > hoff andalso hoff > 0.5 * l then
                    SOME (Geom2d.pt (#x mid + hoff * ux, #y mid + hoff * uy))
                  else SOME cc
                end
        end

      (* Walk from triangle tStart toward target point p inside the alive domain.
         If walk hits a constrained boundary edge, returns EncBoundary (t, e);
         if p lies inside domain, returns Inside (tLoc, edgeOpt). *)
      datatype walk_target =
          Inside of int * int option
        | HitConstr of int * int
        | WalkFailed

      fun walkToTarget (tStart : int, p : Geom2d.point) : walk_target =
        let
          val maxSteps = Int.max (64, !(#aliveCount m) + 8)
          fun step (cur, prev, steps) =
            if steps > maxSteps orelse not (tmAlive (m, cur)) then
              (case tmLocate (m, cur, p) of
                 SOME (tl, eo) => Inside (tl, eo)
               | NONE => WalkFailed)
            else
              let
                val a = tmPt (m, gSub (#v0 m, cur))
                val b = tmPt (m, gSub (#v1 m, cur))
                val c = tmPt (m, gSub (#v2 m, cur))
                val o0 = Geom2dMesh.orient2d (b, c, p)
                val o1 = Geom2dMesh.orient2d (c, a, p)
                val o2 = Geom2dMesh.orient2d (a, b, p)
              in
                if o0 >= 0.0 andalso o1 >= 0.0 andalso o2 >= 0.0 then
                  if Real.== (o0, 0.0) then Inside (cur, SOME 0)
                  else if Real.== (o1, 0.0) then Inside (cur, SOME 1)
                  else if Real.== (o2, 0.0) then Inside (cur, SOME 2)
                  else Inside (cur, NONE)
                else
                  (* Pick most negative edge to cross *)
                  let
                    val e =
                      if o0 <= o1 andalso o0 <= o2 then 0
                      else if o1 <= o2 then 1
                      else 2
                    val nb = tmNbr (m, cur, e)
                  in
                    if tmConstr (m, cur, e) then HitConstr (cur, e)
                    else if nb < 0 orelse not (tmAlive (m, nb)) then HitConstr (cur, e)
                    else if nb = prev then
                      (case tmLocate (m, cur, p) of
                         SOME (tl, eo) => Inside (tl, eo)
                       | NONE => WalkFailed)
                    else step (nb, cur, steps + 1)
                  end
              end
        in
          step (tStart, ~1, 0)
        end

      (* Bowyer-Watson cavity BFS from tLoc to find all visible constrained edges encroached by p. *)
      val cavStamp = gNew (tmNumSlots m + 64, 0)
      val curStamp = ref 0
      fun nextStamp () =
        let
          val s = !curStamp + 1
          val need = tmNumSlots m
          fun grow () =
            if gLen cavStamp >= need then ()
            else (ignore (gPush (cavStamp, 0)); grow ())
        in
          curStamp := s;
          grow ();
          s
        end

      fun findEncroachedOnCavity (tLoc : int, p : Geom2d.point) : (int * int) list =
        let
          val st = nextStamp ()
          val q = gNew (32, 0)
          val head = ref 0
          val enc = ref ([] : (int * int) list)
          val () = gUpd (cavStamp, tLoc, st)
          val () = ignore (gPush (q, tLoc))

          fun bfs () =
            if !head >= gLen q then ()
            else
              let
                val cur = gSub (q, !head)
                val () = head := !head + 1
                fun ck e =
                  if e >= 3 then ()
                  else (
                    if tmConstr (m, cur, e) then
                      let val (u, v) = tmEdgeVerts (m, cur, e)
                      in
                        if isSubsegEncroachedByPt (tmPt (m, u), tmPt (m, v), p) then
                          enc := (cur, e) :: !enc
                        else ()
                      end
                    else
                      let val nb = tmNbr (m, cur, e)
                      in
                        if nb >= 0 andalso tmAlive (m, nb) andalso gSub (cavStamp, nb) <> st then
                          let
                            val a = tmPt (m, gSub (#v0 m, nb))
                            val b = tmPt (m, gSub (#v1 m, nb))
                            val c = tmPt (m, gSub (#v2 m, nb))
                          in
                            if Geom2dMesh.incircle (a, b, c, p) > 0.0 then (
                              gUpd (cavStamp, nb, st);
                              ignore (gPush (q, nb))
                            ) else ()
                          end
                        else ()
                      end;
                    ck (e + 1)
                  )
              in ck 0; bfs () end
        in
          bfs ();
          !enc
        end

      (* Main Ruppert loop *)
      fun refineLoop () : unit =
        case heapPop encHeap of
          SOME (_, (t, e, u, v)) =>
            (case findLiveEdge (t, e, u, v) of
               SOME (tl, el) =>
                 if allowBndSplit then (splitSubseg (tl, el); refineLoop ())
                 else refineLoop ()
             | NONE => refineLoop ())
        | NONE =>
            (case heapPop badHeap of
               NONE => ()
             | SOME (_, (t, isSkinny)) =>
                 (case triBadScore t of
                    NONE => refineLoop ()
                  | SOME _ =>
                      (case computeSteinerPoint (t, isSkinny) of
                         NONE => refineLoop ()
                       | SOME sp =>
                           (case walkToTarget (t, sp) of
                              WalkFailed => refineLoop ()
                            | HitConstr (tc, ec) =>
                                if allowBndSplit then (
                                  let
                                    val (u, v) = tmEdgeVerts (m, tc, ec)
                                    val l2 = distSq (tmPt (m, u), tmPt (m, v))
                                  in
                                    if l2 > minEdgeEpsSq then
                                      heapPush (encHeap, ~l2, (tc, ec, u, v))
                                    else ();
                                    refineLoop ()
                                  end
                                ) else refineLoop ()
                            | Inside (tLoc, edgeOpt) =>
                                let
                                  (* Check if sp coincides with a vertex of tLoc *)
                                  val v0 = gSub (#v0 m, tLoc)
                                  val v1 = gSub (#v1 m, tLoc)
                                  val v2 = gSub (#v2 m, tLoc)
                                  val tooClose =
                                    distSq (sp, tmPt (m, v0)) <= minEdgeEpsSq
                                    orelse distSq (sp, tmPt (m, v1)) <= minEdgeEpsSq
                                    orelse distSq (sp, tmPt (m, v2)) <= minEdgeEpsSq
                                in
                                  if tooClose then refineLoop ()
                                  else
                                    let val encList = findEncroachedOnCavity (tLoc, sp)
                                    in
                                      if not (List.null encList) then
                                        if allowBndSplit then (
                                          List.app (fn (te, ee) =>
                                            let
                                              val (u, v) = tmEdgeVerts (m, te, ee)
                                              val l2 = distSq (tmPt (m, u), tmPt (m, v))
                                            in
                                              if l2 > minEdgeEpsSq then
                                                heapPush (encHeap, ~l2, (te, ee, u, v))
                                              else ()
                                            end) encList;
                                          refineLoop ()
                                        ) else refineLoop ()
                                      else
                                        case edgeOpt of
                                          SOME ec =>
                                            if tmConstr (m, tLoc, ec) then
                                              if allowBndSplit then (
                                                let
                                                  val (u, v) = tmEdgeVerts (m, tLoc, ec)
                                                  val l2 = distSq (tmPt (m, u), tmPt (m, v))
                                                in
                                                  if l2 > minEdgeEpsSq then
                                                    heapPush (encHeap, ~l2, (tLoc, ec, u, v))
                                                  else ();
                                                  refineLoop ()
                                                end
                                              ) else refineLoop ()
                                            else (
                                              checkBudgets ();
                                              let
                                                val vid = tmAddVert (m, sp, 0)
                                                val () = usedVertCount := !usedVertCount + 1
                                                val touched = tmSplitEdge (m, tLoc, ec, vid)
                                              in
                                                inspectTriangles touched;
                                                refineLoop ()
                                              end
                                            )
                                        | NONE => (
                                            checkBudgets ();
                                            let
                                              val vid = tmAddVert (m, sp, 0)
                                              val () = usedVertCount := !usedVertCount + 1
                                              val touched = tmSplitTri1to3 (m, tLoc, vid)
                                            in
                                              inspectTriangles touched;
                                              refineLoop ()
                                            end
                                          )
                                    end
                                end))))
      val () = refineLoop ()
    in
      tmExport m
    end

  fun refineRuppert (opts : refine_options) (pslg : pslg) : fem_mesh =
    let
      val _ = validateRefineOptions opts
      val m = buildDomainCdtMut pslg
    in
      refineMutRuppert (opts, m)
    end

  (* Lift an existing valid fem_mesh into a mutable tri_mesh_mut *)
  fun femMeshToMut (mesh : fem_mesh) : tri_mesh_mut =
    let
      val pts = #points mesh
      val tris = #triangles mesh
      val bnds = #boundaryEdges mesh
      val pMks = #pointMarkers mesh
      val nv = Vector.length pts
      val nt = Vector.length tris
      val () =
        if nv < 3 orelse nt < 1 then
          Geom2dError.fail (Geom2dError.InvalidInput, "mesh must contain at least 3 vertices and 1 triangle")
        else ()
      val () = Vector.appi (fn (i, p) => checkFinitePt ("mesh vertex " ^ Int.toString i, p)) pts
      val () =
        if Vector.length pMks <> 0 andalso Vector.length pMks <> nv then
          Geom2dError.fail (Geom2dError.InvalidInput, "pointMarkers length must match points")
        else ()

      val bndTable : int pair_ht = htNew (Int.max (32, Vector.length bnds * 2))
      val () = Vector.app (fn (u, v, mk) =>
        if u < 0 orelse u >= nv orelse v < 0 orelse v >= nv then
          Geom2dError.fail (Geom2dError.InvalidInput, "boundary edge has out-of-range vertex index")
        else htInsert (bndTable, canonPair (u, v), mk)) bnds

      val m = tmNew (nv + 16, nt + 32)
      val () = Vector.appi (fn (i, p) =>
        let val mk = if Vector.length pMks > 0 then Vector.sub (pMks, i) else 0
        in ignore (tmAddVert (m, p, mk)) end) pts

      val edgeTable : (int * int) pair_ht = htNew (nt * 3 + 16)
      val () = Vector.appi (fn (i, (a, b, c)) =>
        if a < 0 orelse a >= nv orelse b < 0 orelse b >= nv orelse c < 0 orelse c >= nv then
          Geom2dError.fail (Geom2dError.InvalidInput, "triangle " ^ Int.toString i ^ " has out-of-range vertex index")
        else if Geom2dMesh.orient2d (Vector.sub (pts, a), Vector.sub (pts, b), Vector.sub (pts, c)) <= 0.0 then
          Geom2dError.fail (Geom2dError.DegenerateGeometry, "triangle " ^ Int.toString i ^ " is inverted or degenerate")
        else
          let
            val tid = tmAddTri (m, a, b, c)
            fun linkE (eSlot, u, v) =
              let
                val (isC, mk) =
                  case htFind (bndTable, canonPair (u, v)) of
                    SOME mkV => (true, mkV)
                  | NONE => (false, 0)
              in
                case htRemove (edgeTable, (v, u)) of
                  SOME (oTid, oSlot) => tmLinkPair (m, tid, eSlot, oTid, oSlot, isC, mk)
                | NONE => (
                    tmSetEdgeFull (m, tid, eSlot, ~1, isC, mk);
                    htInsert (edgeTable, (u, v), (tid, eSlot))
                  )
              end
          in
            linkE (0, b, c);
            linkE (1, c, a);
            linkE (2, a, b)
          end) tris

      (* Mark any open topological boundary edges as constrained *)
      val () = htFold (fn ((_, _), (tid, eSlot), ()) =>
        if not (tmConstr (m, tid, eSlot)) then (
          tmSetConstr (m, tid, eSlot, true);
          tmSetMarker (m, tid, eSlot, 1)
        ) else ()) () edgeTable
    in
      m
    end

  fun refineExistingRuppert (opts : refine_options) (mesh : fem_mesh) : fem_mesh =
    let
      val _ = validateRefineOptions opts
      val m = femMeshToMut mesh
    in
      refineMutRuppert (opts, m)
    end

  (* ---- Inversion-free 2D Interior Vertex Smoothing (d06ca) ---- *)

  fun smoothMesh (opts : smooth_options) (mesh : fem_mesh) : fem_mesh =
    let
      val iters = #iterations opts
      val omega = #relaxation opts
      val () =
        if iters < 0 then
          Geom2dError.fail (Geom2dError.InvalidInput, "smoothing iterations must be non-negative")
        else ()
      val () = checkPosFinite ("relaxation", omega)
      val () =
        if omega > 1.0 then
          Geom2dError.fail (Geom2dError.InvalidInput, "relaxation must lie in (0.0, 1.0]")
        else ()

      val pts = #points mesh
      val tris = #triangles mesh
      val bnds = #boundaryEdges mesh
      val pMks = #pointMarkers mesh
      val nv = Vector.length pts
      val nt = Vector.length tris
      val () = Vector.appi (fn (i, p) => checkFinitePt ("mesh vertex " ^ Int.toString i, p)) pts
    in
      if iters = 0 orelse nv = 0 orelse nt = 0 then mesh
      else
        let
          val posArr = Array.tabulate (nv, fn i => Vector.sub (pts, i))
          val isFixed = Array.array (nv, false)
          val () =
            if #freezeBoundary opts then (
              Vector.app (fn (u, v, _) => (
                if u >= 0 andalso u < nv then Array.update (isFixed, u, true) else ();
                if v >= 0 andalso v < nv then Array.update (isFixed, v, true) else ()
              )) bnds;
              Vector.appi (fn (i, mk) =>
                if i < nv andalso mk <> 0 then Array.update (isFixed, i, true) else ()) pMks
            ) else ()

          (* Build vertex -> incident oriented pairs (a, b) where (v, a, b) is a CCW triangle,
             and also mark topological boundary vertices (edges with count = 1) as fixed. *)
          val starPairs = Array.array (nv, [] : (int * int) list)
          val edgeCount : int pair_ht = htNew (nt * 3 + 16)
          val () = Vector.appi (fn (i, (a, b, c)) =>
            if a < 0 orelse a >= nv orelse b < 0 orelse b >= nv orelse c < 0 orelse c >= nv then
              Geom2dError.fail (Geom2dError.InvalidInput, "triangle " ^ Int.toString i ^ " has out-of-range index")
            else (
              Array.update (starPairs, a, (b, c) :: Array.sub (starPairs, a));
              Array.update (starPairs, b, (c, a) :: Array.sub (starPairs, b));
              Array.update (starPairs, c, (a, b) :: Array.sub (starPairs, c));
              List.app (fn (u, v) =>
                let
                  val k = canonPair (u, v)
                  val cnt = case htFind (edgeCount, k) of NONE => 0 | SOME x => x
                in htInsert (edgeCount, k, cnt + 1) end) [(a, b), (b, c), (c, a)]
            )) tris

          val () =
            if #freezeBoundary opts then
              htFold (fn ((u, v), cnt, ()) =>
                if cnt = 1 then (
                  Array.update (isFixed, u, true);
                  Array.update (isFixed, v, true)
                ) else ()) () edgeCount
            else ()

          fun starValidAndMinAngle (cand : Geom2d.point, pairs : (int * int) list) : real option =
            let
              fun go ([], minA) = SOME minA
                | go ((a, b) :: rest, minA) =
                    let
                      val pa = Array.sub (posArr, a)
                      val pb = Array.sub (posArr, b)
                      val o2 = Geom2dMesh.orient2d (cand, pa, pb)
                    in
                      if o2 <= 0.0 then NONE
                      else
                        let val ma = triMinAngleRad (cand, pa, pb)
                        in go (rest, Real.min (minA, ma)) end
                    end
            in
              go (pairs, pi)
            end

          fun barycenterTarget (v : int, pairs : (int * int) list) : Geom2d.point =
            let
              (* Deduplicate neighbor ids from (a, b) pairs *)
              val seen = ref ([] : int list)
              fun addUniq u =
                if List.exists (fn x => x = u) (!seen) then ()
                else seen := u :: !seen
              val () = List.app (fn (a, b) => (addUniq a; addUniq b)) pairs
              val nbs = !seen
              val k = List.length nbs
            in
              if k = 0 then Array.sub (posArr, v)
              else
                let
                  val (sx, sy) =
                    List.foldl (fn (u, (ax, ay)) =>
                      let val p = Array.sub (posArr, u)
                      in (ax + #x p, ay + #y p) end) (0.0, 0.0) nbs
                in
                  Geom2d.pt (sx / Real.fromInt k, sy / Real.fromInt k)
                end
            end

          fun areaWeightedTarget (v : int, pairs : (int * int) list) : Geom2d.point =
            let
              val pv = Array.sub (posArr, v)
              val (wx, wy, wSum) =
                List.foldl (fn ((a, b), (sx, sy, sw)) =>
                  let
                    val pa = Array.sub (posArr, a)
                    val pb = Array.sub (posArr, b)
                    val w = Real.max (1.0e~14, 0.5 * Geom2dMesh.orient2d (pv, pa, pb))
                    val c = triCentroid (pv, pa, pb)
                  in
                    (sx + w * #x c, sy + w * #y c, sw + w)
                  end) (0.0, 0.0, 0.0) pairs
            in
              if wSum <= 0.0 then pv
              else Geom2d.pt (wx / wSum, wy / wSum)
            end

          (* Backtracking line search from oldP toward tgtP guaranteeing positive orientation *)
          fun backtrackMove (oldP : Geom2d.point, tgtP : Geom2d.point,
                             pairs : (int * int) list, requireAngleImprove : bool,
                             oldMinA : real) : Geom2d.point =
            let
              fun tryStep (alpha, depth) =
                if depth > 12 then oldP
                else
                  let val cand = Geom2d.lerpPt alpha (oldP, tgtP)
                  in
                    case starValidAndMinAngle (cand, pairs) of
                      NONE => tryStep (0.5 * alpha, depth + 1)
                    | SOME newMinA =>
                        if not requireAngleImprove orelse newMinA >= oldMinA - 1.0e~12 then cand
                        else tryStep (0.5 * alpha, depth + 1)
                  end
            in
              tryStep (omega, 0)
            end

          (* Direct-search local min-angle maximization (AngleOpt) *)
          fun angleOptVertex (v : int, pairs : (int * int) list) : Geom2d.point =
            let
              val p0 = Array.sub (posArr, v)
              val baseMin =
                case starValidAndMinAngle (p0, pairs) of
                  NONE => 0.0
                | SOME a => a
              val bary = barycenterTarget (v, pairs)
              val step0 = 0.25 * Real.max (Geom2d.dist (p0, bary),
                List.foldl (fn ((a, _), acc) => Real.max (acc, Geom2d.dist (p0, Array.sub (posArr, a)))) 0.0 pairs * 0.25)
              val dirs = [
                (1.0, 0.0), (~1.0, 0.0), (0.0, 1.0), (0.0, ~1.0),
                (0.70710678, 0.70710678), (~0.70710678, 0.70710678),
                (0.70710678, ~0.70710678), (~0.70710678, ~0.70710678)
              ]
              (* Try smart barycentric first *)
              val pStart = backtrackMove (p0, bary, pairs, true, baseMin)
              val startMin =
                case starValidAndMinAngle (pStart, pairs) of
                  NONE => baseMin
                | SOME a => a

              fun search (curP, curA, step, rounds) =
                if rounds <= 0 orelse step <= 1.0e~12 then curP
                else
                  let
                    val (bestP, bestA, improved) =
                      List.foldl (fn ((dx, dy), (bp, ba, imp)) =>
                        let val c = Geom2d.pt (#x curP + step * dx, #y curP + step * dy)
                        in
                          case starValidAndMinAngle (c, pairs) of
                            SOME ca =>
                              if ca > ba + 1.0e~12 then (c, ca, true)
                              else (bp, ba, imp)
                          | NONE => (bp, ba, imp)
                        end) (curP, curA, false) dirs
                  in
                    if improved then search (bestP, bestA, step, rounds - 1)
                    else search (curP, curA, 0.5 * step, rounds - 1)
                  end
            in
              search (pStart, startMin, step0, 10)
            end

          fun smoothPass iter =
            if iter >= iters then ()
            else
              let
                fun visitV v =
                  if v >= nv then ()
                  else (
                    if not (Array.sub (isFixed, v)) then
                      let val pairs = Array.sub (starPairs, v)
                      in
                        if List.null pairs then ()
                        else
                          let
                            val oldP = Array.sub (posArr, v)
                            val oldMin =
                              case starValidAndMinAngle (oldP, pairs) of
                                NONE => 0.0
                              | SOME a => a
                            val newP =
                              case #method opts of
                                Barycentric =>
                                  backtrackMove (oldP, barycenterTarget (v, pairs), pairs, false, oldMin)
                              | SmartLaplacian =>
                                  let
                                    val t1 = barycenterTarget (v, pairs)
                                    val p1 = backtrackMove (oldP, t1, pairs, true, oldMin)
                                    val m1 = case starValidAndMinAngle (p1, pairs) of SOME a => a | NONE => oldMin
                                    val t2 = areaWeightedTarget (v, pairs)
                                    val p2 = backtrackMove (oldP, t2, pairs, true, oldMin)
                                    val m2 = case starValidAndMinAngle (p2, pairs) of SOME a => a | NONE => oldMin
                                  in
                                    if m2 > m1 then p2 else p1
                                  end
                              | AngleOpt => angleOptVertex (v, pairs)
                          in
                            Array.update (posArr, v, newP)
                          end
                      end
                    else ();
                    visitV (v + 1)
                  )
              in
                visitV 0;
                smoothPass (iter + 1)
              end
          val () = smoothPass 0
        in
          {
            points = Array.vector posArr,
            triangles = tris,
            boundaryEdges = bnds,
            pointMarkers = pMks
          }
        end
    end

  (* ---- Advancing-Front 2D Triangular Mesh Generator (d06ac) ---- *)

  fun advancingFront (opts : advancing_front_options) (pslg : pslg) : fem_mesh =
    let
      val () = validatePslg pslg
      val () =
        if #maxVertices opts < 3 then
          Geom2dError.fail (Geom2dError.InvalidInput, "maxVertices must be at least 3")
        else if #maxTriangles opts < 1 then
          Geom2dError.fail (Geom2dError.InvalidInput, "maxTriangles must be at least 1")
        else if #smoothIterations opts < 0 then
          Geom2dError.fail (Geom2dError.InvalidInput, "smoothIterations must be non-negative")
        else ()
      val () = checkFinite ("minQualityRatio", #minQualityRatio opts)
      val () =
        if #minQualityRatio opts < 0.0 orelse #minQualityRatio opts > 1.0 then
          Geom2dError.fail (Geom2dError.InvalidInput, "minQualityRatio must lie in [0.0, 1.0]")
        else ()

      val inPts = #points pslg
      val inSegs = #segments pslg
      val inSegMk = #segmentMarkers pslg
      val inPtMk = #pointMarkers pslg
      val np0 = Vector.length inPts
      val ns0 = Vector.length inSegs

      val () =
        if ns0 < 3 then
          Geom2dError.fail (Geom2dError.InvalidInput, "advancingFront requires closed boundary segments")
        else if np0 > #maxVertices opts then
          Geom2dError.fail (Geom2dError.LimitExceeded, "PSLG vertex count exceeds maxVertices")
        else ()

      (* Check that constrained segments form closed loops (every active boundary vertex has degree 2)
         and orient every directed front edge so domain interior is strictly on the LEFT. *)
      val deg = Array.array (np0, 0)
      val adjVerts = Array.array (np0, [] : (int * int) list) (* (neighbor, segIdx) *)
      val () = Vector.appi (fn (i, (u, v)) => (
        Array.update (deg, u, Array.sub (deg, u) + 1);
        Array.update (deg, v, Array.sub (deg, v) + 1);
        Array.update (adjVerts, u, (v, i) :: Array.sub (adjVerts, u));
        Array.update (adjVerts, v, (u, i) :: Array.sub (adjVerts, v))
      )) inSegs

      val () =
        let
          fun ck i =
            if i >= np0 then ()
            else
              let val d = Array.sub (deg, i)
              in
                if d <> 0 andalso d <> 2 then
                  Geom2dError.fail (Geom2dError.InvalidInput,
                    "advancingFront requires closed simple boundary loops (degree 2 at every boundary vertex)")
                else ck (i + 1)
              end
        in ck 0 end

      (* Trace closed loops and orient them: outer loops (even nesting depth) CCW, holes (odd depth) CW *)
      val visitedSeg = Array.array (ns0, false)
      fun traceLoop (startV, firstNbr, firstSeg) =
        let
          val () = Array.update (visitedSeg, firstSeg, true)
          fun go (cur, prev, acc) =
            if cur = startV then List.rev acc
            else
              case List.find (fn (nb, sIdx) => nb <> prev andalso not (Array.sub (visitedSeg, sIdx)))
                     (Array.sub (adjVerts, cur)) of
                NONE =>
                  (* Closing segment back to startV *)
                  (case List.find (fn (nb, sIdx) => nb = startV andalso not (Array.sub (visitedSeg, sIdx)))
                          (Array.sub (adjVerts, cur)) of
                     SOME (_, sIdx) => (Array.update (visitedSeg, sIdx, true); List.rev ((cur, startV, sIdx) :: acc))
                   | NONE => List.rev acc)
              | SOME (nxt, sIdx) => (
                  Array.update (visitedSeg, sIdx, true);
                  go (nxt, cur, (cur, nxt, sIdx) :: acc)
                )
        in
          go (firstNbr, startV, [(startV, firstNbr, firstSeg)])
        end

      val rawLoops =
        let
          fun scan (s, acc) =
            if s >= ns0 then List.rev acc
            else if Array.sub (visitedSeg, s) then scan (s + 1, acc)
            else
              let val (u, v) = Vector.sub (inSegs, s)
              in scan (s + 1, traceLoop (u, v, s) :: acc) end
        in scan (0, []) end

      (* Orient each loop using exact even-odd containment depth of one interior point / vertex *)
      fun orientLoop (edges : (int * int * int) list) : (int * int * int) list =
        let
          val vVec = Vector.fromList (List.map #1 edges)
          val ptsVec = Vector.tabulate (Vector.length vVec, fn i => Vector.sub (inPts, Vector.sub (vVec, i)))
          val area = loopSignedArea ptsVec
          val () =
            if Real.== (area, 0.0) then
              Geom2dError.fail (Geom2dError.DegenerateGeometry, "zero-area loop in advancingFront")
            else ()
          (* Determine whether this loop is an outer loop or a hole by testing containment
             of a vertex in all OTHER loops *)
          val testPt = Vector.sub (ptsVec, 0)
          val loopSegSet = Array.array (ns0, false)
          val () = List.app (fn (_, _, sIdx) => Array.update (loopSegSet, sIdx, true)) edges
          val otherSegs =
            Vector.fromList (List.filter (fn (sIdx, _) => not (Array.sub (loopSegSet, sIdx)))
              (List.tabulate (ns0, fn i => (i, Vector.sub (inSegs, i)))))
          val isHole =
            pointInSegmentsEvenOdd (testPt, inPts, Vector.map #2 otherSegs)
          val wantCCW = not isHole
          val isCCW = area > 0.0
        in
          if isCCW = wantCCW then edges
          else List.rev (List.map (fn (u, v, s) => (v, u, s)) edges)
        end

      val orientedEdges = List.concat (List.map orientLoop rawLoops)

      (* Mutable vertex & front storage *)
      val ptsG = gNew (Int.max (np0 * 4, 64), Geom2d.origin)
      val pMkG = gNew (Int.max (np0 * 4, 64), 0)
      val () = Vector.appi (fn (i, p) => (
        ignore (gPush (ptsG, p));
        ignore (gPush (pMkG, if Vector.length inPtMk > 0 then Vector.sub (inPtMk, i) else 1))
      )) inPts

      (* Active front edges stored in growable arrays + hash map (u, v) -> eid *)
      val feU = gNew (ns0 * 4, 0)
      val feV = gNew (ns0 * 4, 0)
      val feAlive = gNew (ns0 * 4, false)
      val activeCount = ref 0
      val edgeMap : int pair_ht = htNew (ns0 * 4 + 32)
      val frontHeap : int min_heap = heapNew (ns0 * 4, 0)
      (* Per-vertex active front lists: out-neighbors and in-neighbors *)
      val vOut : int list grow = gNew (Int.max (np0 * 4, 64), [])
      val vIn : int list grow = gNew (Int.max (np0 * 4, 64), [])
      val () =
        let
          fun initV i =
            if i >= np0 then ()
            else (ignore (gPush (vOut, [])); ignore (gPush (vIn, [])); initV (i + 1))
        in initV 0 end

      fun ptAt i = gSub (ptsG, i)

      fun addFrontVertex (p : Geom2d.point) : int =
        let
          val () =
            if gLen ptsG >= #maxVertices opts then
              Geom2dError.fail (Geom2dError.LimitExceeded, "advancingFront exceeded maxVertices")
            else ()
          val id = gPush (ptsG, p)
          val _ = gPush (pMkG, 0)
          val _ = gPush (vOut, [])
          val _ = gPush (vIn, [])
        in id end

      fun removeFromList (x : int, xs : int list) : int list =
        List.filter (fn y => y <> x) xs

      fun addFrontEdge (u : int, v : int) : unit =
        case htRemove (edgeMap, (v, u)) of
          SOME revId => (
            (* Cancel opposite front edge! *)
            gUpd (feAlive, revId, false);
            activeCount := !activeCount - 1;
            gUpd (vOut, v, removeFromList (u, gSub (vOut, v)));
            gUpd (vIn, u, removeFromList (v, gSub (vIn, u)))
          )
        | NONE =>
            let
              val eid = gPush (feU, u)
              val _ = gPush (feV, v)
              val _ = gPush (feAlive, true)
              val len = Geom2d.dist (ptAt u, ptAt v)
            in
              activeCount := !activeCount + 1;
              htInsert (edgeMap, (u, v), eid);
              gUpd (vOut, u, v :: gSub (vOut, u));
              gUpd (vIn, v, u :: gSub (vIn, v));
              heapPush (frontHeap, len, eid)
            end

      fun deleteFrontEdge (eid : int) : unit =
        if gSub (feAlive, eid) then
          let
            val u = gSub (feU, eid)
            val v = gSub (feV, eid)
          in
            gUpd (feAlive, eid, false);
            activeCount := !activeCount - 1;
            ignore (htRemove (edgeMap, (u, v)));
            gUpd (vOut, u, removeFromList (v, gSub (vOut, u)));
            gUpd (vIn, v, removeFromList (u, gSub (vIn, v)))
          end
        else ()

      val initBndG = gNew (ns0, (0, 0, 0))
      val () = List.app (fn (u, v, sIdx) =>
        let val mk = if Vector.length inSegMk > 0 then Vector.sub (inSegMk, sIdx) else 1
        in
          ignore (gPush (initBndG, (u, v, mk)));
          addFrontEdge (u, v)
        end) orientedEdges

      (* Exact polar angular sector check at vertex x using orient2d (handles pinch vertices cleanly).
         Returns true iff ray x -> target enters an UNMESHED INTERIOR sector at x. *)
      fun rayEntersInterior (x : int, target : Geom2d.point, targetIdOpt : int option) : bool =
        let
          val outs = gSub (vOut, x)
          val ins = gSub (vIn, x)
        in
          if List.null outs andalso List.null ins then true
          else
            (* If target matches an existing active front neighbor of x, allow it only if
               it matches an In-neighbor or Out-neighbor directly (handled separately for closing). *)
            let
              val px = ptAt x
              val tx = #x target - #x px
              val ty = #y target - #y px
              fun halfPlane (dx, dy) = if dy > 0.0 orelse (Real.== (dy, 0.0) andalso dx >= 0.0) then 0 else 1
              fun cmpDir ((dx1, dy1), (dx2, dy2)) =
                let
                  val h1 = halfPlane (dx1, dy1)
                  val h2 = halfPlane (dx2, dy2)
                in
                  if h1 <> h2 then Int.compare (h1, h2)
                  else
                    let val cr = dx1 * dy2 - dy1 * dx2
                    in
                      if cr > 0.0 then LESS
                      else if cr < 0.0 then GREATER
                      else EQUAL
                    end
                end
              val rays =
                List.map (fn y =>
                  let val py = ptAt y
                  in ((#x py - #x px, #y py - #y px), true, y) end) outs
                @
                List.map (fn y =>
                  let val py = ptAt y
                  in ((#x py - #x px, #y py - #y px), false, y) end) ins
              val sorted = mergeSort (fn ((d1, _, _), (d2, _, _)) => cmpDir (d1, d2)) rays
              val k = List.length sorted
            in
              if k = 0 then true
              else
                let
                  (* Check if target matches an existing ray *)
                  val arr = Array.fromList sorted
                  fun checkMatch i =
                    if i >= k then NONE
                    else
                      let val ((dx, dy), isOut, nbId) = Array.sub (arr, i)
                      in
                        if cmpDir ((tx, ty), (dx, dy)) = EQUAL then
                          SOME (isOut, nbId)
                        else checkMatch (i + 1)
                      end
                in
                  case checkMatch 0 of
                    SOME (_, nbId) =>
                      (case targetIdOpt of SOME tid => tid = nbId | NONE => false)
                  | NONE =>
                      (* Find last ray strictly CW of (tx, ty) in circular order *)
                      let
                        fun findPos i =
                          if i >= k then k - 1
                          else
                            case cmpDir (#1 (Array.sub (arr, i)), (tx, ty)) of
                              LESS => findPos (i + 1)
                            | _ => if i = 0 then k - 1 else i - 1
                        val prevIdx = findPos 0
                        val (_, prevIsOut, _) = Array.sub (arr, prevIdx)
                      in
                        prevIsOut
                      end
                end
            end
        end

      (* Collect all currently alive front edges into a list for validity tests *)
      fun aliveFrontEdges () : (int * int * int) list =
        let
          val n = gLen feU
          fun go (i, acc) =
            if i >= n then acc
            else if gSub (feAlive, i) then go (i + 1, (i, gSub (feU, i), gSub (feV, i)) :: acc)
            else go (i + 1, acc)
        in go (0, []) end

      (* Test whether candidate triangle (a, b, pC) is completely free of front crossings,
         contains no other active front vertex, and enters valid interior sectors. *)
      fun candidateValid (a : int, b : int, pC : Geom2d.point, cIdOpt : int option,
                          frontList : (int * int * int) list) : bool =
        let
          val pa = ptAt a
          val pb = ptAt b
        in
          if Geom2dMesh.orient2d (pa, pb, pC) <= 0.0 then false
          else if not (rayEntersInterior (a, pC, cIdOpt)) then false
          else if not (rayEntersInterior (b, pC, cIdOpt)) then false
          else
            let
              val cSectorOk =
                case cIdOpt of
                  NONE => true
                | SOME cId =>
                    rayEntersInterior (cId, pa, SOME a)
                    andalso rayEntersInterior (cId, pb, SOME b)
            in
              if not cSectorOk then false
              else
                let
                  val cid = case cIdOpt of NONE => ~1 | SOME k => k
                  fun checkEdge (_, u, v) =
                    let
                      val pu = ptAt u
                      val pv = ptAt v
                      (* Edge (a, b) itself is the base *)
                      val isBase = u = a andalso v = b
                      val isAC = cid >= 0 andalso ((u = a andalso v = cid) orelse (u = cid andalso v = a))
                      val isBC = cid >= 0 andalso ((u = b andalso v = cid) orelse (u = cid andalso v = b))
                    in
                      if isBase orelse isAC orelse isBC then true
                      else
                        let
                          (* Check neither endpoint u nor v lies inside/on triangle (a, b, pC) *)
                          val uIn = u <> a andalso u <> b andalso u <> cid
                                    andalso pointInTriangleInclusive (pu, pa, pb, pC)
                          val vIn = v <> a andalso v <> b andalso v <> cid
                                    andalso pointInTriangleInclusive (pv, pa, pb, pC)
                        in
                          if uIn orelse vIn then false
                          else
                            let
                              (* Check segment (a, pC) vs (u, v) *)
                              val hitAC =
                                if u = a then segsAdjacentOverlap (pa, pC, pv)
                                else if v = a then segsAdjacentOverlap (pa, pC, pu)
                                else if u = cid then segsAdjacentOverlap (pC, pa, pv)
                                else if v = cid then segsAdjacentOverlap (pC, pa, pu)
                                else segsDisjointIntersect (pa, pC, pu, pv)
                              (* Check segment (pC, b) vs (u, v) *)
                              val hitBC =
                                if u = b then segsAdjacentOverlap (pb, pC, pv)
                                else if v = b then segsAdjacentOverlap (pb, pC, pu)
                                else if u = cid then segsAdjacentOverlap (pC, pb, pv)
                                else if v = cid then segsAdjacentOverlap (pC, pb, pu)
                                else segsDisjointIntersect (pC, pb, pu, pv)
                            in
                              not hitAC andalso not hitBC
                            end
                        end
                    end
                in
                  List.all checkEdge frontList
                end
            end
        end

      (* Proximity / clearance test for a NEW interior vertex pNew against all active front edges *)
      fun newPointHasClearance (a : int, b : int, pNew : Geom2d.point, minDistSq : real,
                                frontList : (int * int * int) list) : bool =
        let
          val minVertSq = minDistSq * 1.35
        in
          List.all (fn (_, u, v) =>
            if u = a andalso v = b then true
            else
              let
                val pu = ptAt u
                val pv = ptAt v
                val dVert =
                  (u = a orelse u = b orelse distSq (pNew, pu) >= minVertSq)
                  andalso (v = a orelse v = b orelse distSq (pNew, pv) >= minVertSq)
                val dSeg =
                  if u = a orelse u = b orelse v = a orelse v = b then
                    (* Allow proximity near shared endpoint a or b, only check angle/distance from non-shared half *)
                    Geom2d.pointToSegDistSq (pNew, pu, pv) >= 0.16 * minDistSq
                  else
                    Geom2d.pointToSegDistSq (pNew, pu, pv) >= minDistSq
              in
                dVert andalso dSeg
              end) frontList
        end

      val trisG = gNew (ns0 * 4, (0, 0, 0))
      val sizing = #sizing opts
      val minQ = #minQualityRatio opts

      (* Main Advancing-Front Loop *)
      fun afLoop () : unit =
        if !activeCount <= 0 then ()
        else
          case heapPop frontHeap of
            NONE =>
              if !activeCount > 0 then
                Geom2dError.fail (Geom2dError.ConvergenceFailure, "advancingFront terminated with open front")
              else ()
          | SOME (_, eid) =>
              if not (gSub (feAlive, eid)) then afLoop ()
              else
                let
                  val a = gSub (feU, eid)
                  val b = gSub (feV, eid)
                  val pa = ptAt a
                  val pb = ptAt b
                  val len = Geom2d.dist (pa, pb)
                  val mid = midpoint (pa, pb)
                  val hRaw = sizing mid
                  val () = checkPosFinite ("sizing function value", hRaw)
                  (* Smooth gradation relative to base edge length *)
                  val hEff = Real.max (0.6 * len, Real.min (1.45 * len, hRaw))
                  val ht0 =
                    let val d = hEff * hEff - 0.25 * len * len
                    in if d > 0.0 then Math.sqrt d else 0.55 * len end
                  val ht = Real.max (0.55 * len, Real.min (1.25 * len, ht0))
                  val nx = ~(#y pb - #y pa) / len
                  val ny = (#x pb - #x pa) / len
                  val pIdeal = Geom2d.pt (#x mid + ht * nx, #y mid + ht * ny)

                  val frontList = aliveFrontEdges ()
                  val activeVerts =
                    let
                      val seen = Array.array (gLen ptsG, false)
                      val acc = ref ([] : int list)
                      val () = List.app (fn (_, u, v) => (
                        if not (Array.sub (seen, u)) then (Array.update (seen, u, true); acc := u :: !acc) else ();
                        if not (Array.sub (seen, v)) then (Array.update (seen, v, true); acc := v :: !acc) else ()
                      )) frontList
                    in !acc end

                  val searchRadSq = (2.2 * Real.max (len, hEff)) * (2.2 * Real.max (len, hEff))
                  val mergeRadSq = (0.78 * Real.max (len, hEff)) * (0.78 * Real.max (len, hEff))
                  val minClear = 0.45 * Real.min (len, hEff)
                  val minClearSq = minClear * minClear

                  (* Evaluate nearby existing front vertices *)
                  val bestExistingNear =
                    List.foldl (fn (w, best) =>
                      if w = a orelse w = b then best
                      else
                        let val pw = ptAt w
                        in
                          if distSq (pw, pIdeal) > searchRadSq andalso distSq (pw, mid) > searchRadSq then best
                          else if candidateValid (a, b, pw, SOME w, frontList) then
                            let
                              val q = triShapeQuality (pa, pb, pw)
                              val dIdealSq = distSq (pw, pIdeal)
                              (* Bonus if w closes an adjacent front edge *)
                              val closesEdge =
                                isSome (htFind (edgeMap, (w, a))) orelse isSome (htFind (edgeMap, (b, w)))
                              val bonus =
                                (if closesEdge then 0.25 else 0.0)
                                + (if dIdealSq <= mergeRadSq then 0.20 else 0.0)
                              val score = q + bonus
                            in
                              case best of
                                NONE => SOME (w, score, q, dIdealSq, closesEdge)
                              | SOME (_, bs, _, _, _) =>
                                  if score > bs then SOME (w, score, q, dIdealSq, closesEdge)
                                  else best
                            end
                          else best
                        end) NONE activeVerts

                  (* Evaluate ideal new vertex (and two closer heights if crowded) *)
                  fun tryNewPts [] = NONE
                    | tryNewPts (scale :: rest) =
                        let val pC = Geom2d.pt (#x mid + scale * ht * nx, #y mid + scale * ht * ny)
                        in
                          if candidateValid (a, b, pC, NONE, frontList)
                             andalso newPointHasClearance (a, b, pC, minClearSq, frontList) then
                            SOME (pC, triShapeQuality (pa, pb, pC))
                          else tryNewPts rest
                        end
                  val bestNew = tryNewPts [1.0, 0.78, 0.60]

                  (* Select between bestExistingNear, bestNew, or full fallback scan over all active front vertices *)
                  datatype choice = UseExisting of int | UseNew of Geom2d.point

                  val chosen =
                    case (bestExistingNear, bestNew) of
                      (SOME (w, _, qE, dIdealSq, closesE), SOME (pN, qN)) =>
                        if (closesE andalso qE >= Real.max (minQ, 0.50))
                           orelse (dIdealSq <= mergeRadSq andalso qE >= Real.max (minQ, 0.55))
                           orelse (qE >= qN * 0.95) then
                          UseExisting w
                        else UseNew pN
                    | (NONE, SOME (pN, _)) => UseNew pN
                    | (SOME (w, _, _, _, _), NONE) => UseExisting w
                    | (NONE, NONE) =>
                        (* Full fallback scan across ALL active front vertices (guaranteed non-empty by Two-Ears theorem) *)
                        let
                          val bestAny =
                            List.foldl (fn (w, best) =>
                              if w = a orelse w = b then best
                              else
                                let val pw = ptAt w
                                in
                                  if candidateValid (a, b, pw, SOME w, frontList) then
                                    let val q = triShapeQuality (pa, pb, pw)
                                    in
                                      case best of
                                        NONE => SOME (w, q)
                                      | SOME (_, bq) => if q > bq then SOME (w, q) else best
                                    end
                                  else best
                                end) NONE activeVerts
                        in
                          case bestAny of
                            SOME (w, _) => UseExisting w
                          | NONE =>
                              Geom2dError.fail (Geom2dError.ConvergenceFailure,
                                "advancingFront found no valid candidate vertex for active edge")
                        end

                  val cId =
                    case chosen of
                      UseExisting w => w
                    | UseNew pN => addFrontVertex pN

                  val () =
                    if gLen trisG >= #maxTriangles opts then
                      Geom2dError.fail (Geom2dError.LimitExceeded, "advancingFront exceeded maxTriangles")
                    else ()
                in
                  ignore (gPush (trisG, (a, b, cId)));
                  deleteFrontEdge eid;
                  addFrontEdge (a, cId);
                  addFrontEdge (cId, b);
                  afLoop ()
                end

      val () = afLoop ()
      val rawMesh : fem_mesh = {
        points = gToVector ptsG,
        triangles = gToVector trisG,
        boundaryEdges = gToVector initBndG,
        pointMarkers = gToVector pMkG
      }
    in
      if #smoothIterations opts <= 0 then rawMesh
      else
        let
          (* Optional post-smoothing alternating interior Delaunay flips and inversion-free smoothing *)
          fun flipAll (inMesh : fem_mesh) : fem_mesh =
            let
              val m = femMeshToMut inMesh
              val nSlots = tmNumSlots m
              fun flipPass p =
                if p >= 16 then ()
                else
                  let
                    val changed = ref false
                    fun scan t =
                      if t >= nSlots then ()
                      else (
                        if tmAlive (m, t) then
                          let
                            fun ck e =
                              if e >= 3 then ()
                              else (
                                case tmTryFlip (m, t, e) of
                                  NONE => ()
                                | SOME _ => changed := true;
                                ck (e + 1)
                              )
                          in ck 0 end
                        else ();
                        scan (t + 1)
                      )
                  in
                    scan 0;
                    if !changed then flipPass (p + 1) else ()
                  end
              val () = flipPass 0
            in
              tmExport m
            end
          fun polish (cur, rem) =
            if rem <= 0 then flipAll cur
            else
              let
                val f1 = flipAll cur
                val s1 = smoothMesh {
                  method = SmartLaplacian,
                  iterations = 2,
                  relaxation = 0.6,
                  freezeBoundary = true
                } f1
                val s2 = smoothMesh {
                  method = AngleOpt,
                  iterations = 1,
                  relaxation = 0.6,
                  freezeBoundary = true
                } s1
              in
                polish (s2, rem - 1)
              end
        in
          polish (rawMesh, #smoothIterations opts)
        end
    end

  (* ---- Riemannian Anisotropic Metric-Tensor 2D Mesh Adaptation ---- *)

  fun validateMetric (m : metric2) : unit =
    let
      val () = checkFinite ("metric m11", #m11 m)
      val () = checkFinite ("metric m12", #m12 m)
      val () = checkFinite ("metric m22", #m22 m)
      val det = #m11 m * #m22 m - #m12 m * #m12 m
    in
      if #m11 m <= 0.0 orelse #m22 m <= 0.0 orelse det <= 0.0 then
        Geom2dError.fail (Geom2dError.InvalidInput, "metric tensor must be symmetric positive definite")
      else ()
    end

  fun metricNorm (m : metric2, dx : real, dy : real) : real =
    let val q = #m11 m * dx * dx + 2.0 * #m12 m * dx * dy + #m22 m * dy * dy
    in if q <= 0.0 then 0.0 else Math.sqrt q end

  (* Exact logarithmic-mean Riemannian edge length between a and b under metric field M. *)
  fun metricEdgeLength (mFn : metric_fn, a : Geom2d.point, b : Geom2d.point) : real =
    let
      val ma = mFn a
      val mb = mFn b
      val () = validateMetric ma
      val () = validateMetric mb
      val dx = #x b - #x a
      val dy = #y b - #y a
      val la = metricNorm (ma, dx, dy)
      val lb = metricNorm (mb, dx, dy)
    in
      if la <= 1.0e~30 andalso lb <= 1.0e~30 then 0.0
      else if la <= 1.0e~30 orelse lb <= 1.0e~30 then 0.5 * (la + lb)
      else if Real.abs (la - lb) <= 1.0e~6 * Real.max (la, lb) then 0.5 * (la + lb)
      else (la - lb) / Math.ln (la / lb)
    end

  (* Anisotropic triangle shape quality Q_M in [0, 1] (1 = equilateral in metric M). *)
  fun metricTriQuality (mFn : metric_fn, a : Geom2d.point, b : Geom2d.point, c : Geom2d.point) : real =
    let
      val areaE = 0.5 * Geom2dMesh.orient2d (a, b, c)
    in
      if areaE <= 0.0 then 0.0
      else
        let
          val ma = mFn a
          val mb = mFn b
          val mc = mFn c
          val () = validateMetric ma
          val () = validateMetric mb
          val () = validateMetric mc
          val m11 = (#m11 ma + #m11 mb + #m11 mc) / 3.0
          val m12 = (#m12 ma + #m12 mb + #m12 mc) / 3.0
          val m22 = (#m22 ma + #m22 mb + #m22 mc) / 3.0
          val detM = m11 * m22 - m12 * m12
        in
          if detM <= 0.0 then 0.0
          else
            let
              val areaM = Math.sqrt detM * areaE
              val lab = metricEdgeLength (mFn, a, b)
              val lbc = metricEdgeLength (mFn, b, c)
              val lca = metricEdgeLength (mFn, c, a)
              val denom = lab * lab + lbc * lbc + lca * lca
            in
              if denom <= 1.0e~30 then 0.0
              else Real.min (1.0, fourSqrt3 * areaM / denom)
            end
        end
    end

  fun adaptMetric (opts : adapt_options) (mesh : fem_mesh) : fem_mesh =
    let
      val iters = #iterations opts
      val minL = #minEdgeMetricLen opts
      val maxL = #maxEdgeMetricLen opts
      val maxVerts = #maxVertices opts
      val maxTris = #maxTriangles opts
      val mFn = #metric opts
      val allowBndSplit = #allowBoundarySplit opts

      val () =
        if iters < 0 then
          Geom2dError.fail (Geom2dError.InvalidInput, "adaptMetric iterations must be non-negative")
        else ()
      val () = checkPosFinite ("minEdgeMetricLen", minL)
      val () = checkPosFinite ("maxEdgeMetricLen", maxL)
      val () =
        if minL >= maxL then
          Geom2dError.fail (Geom2dError.InvalidInput, "minEdgeMetricLen must be strictly less than maxEdgeMetricLen")
        else if maxVerts < 3 orelse maxTris < 1 then
          Geom2dError.fail (Geom2dError.InvalidInput, "maxVertices/maxTriangles must be positive")
        else ()

      val m = femMeshToMut mesh
      val activeVerts = ref (tmNumVerts m)
      val () =
        if !activeVerts > maxVerts then
          Geom2dError.fail (Geom2dError.LimitExceeded, "initial mesh exceeds maxVertices")
        else if !(#aliveCount m) > maxTris then
          Geom2dError.fail (Geom2dError.LimitExceeded, "initial mesh exceeds maxTriangles")
        else ()

      (* Mark original boundary vertices *)
      fun isBoundaryVert v = gSub (#pMk m, v) <> 0 orelse
        List.exists (fn t =>
          let val s = tmFindVertSlot (m, t, v)
          in s >= 0 andalso (tmConstr (m, t, (s + 1) mod 3) orelse tmConstr (m, t, (s + 2) mod 3)) end)
          (tmVertexStar (m, v))

      (* Split long edges: l_M(u, v) > maxL *)
      fun splitLongEdges () : unit =
        let
          val nSlots = tmNumSlots m
          val seen : unit pair_ht = htNew (nSlots * 2 + 16)
          val cands = ref ([] : (real * int * int * int * int) list)
          fun gather t =
            if t >= nSlots then ()
            else (
              if tmAlive (m, t) then
                let
                  fun ck e =
                    if e >= 3 then ()
                    else (
                      let
                        val (u, v) = tmEdgeVerts (m, t, e)
                        val key = canonPair (u, v)
                      in
                        case htFind (seen, key) of
                          SOME () => ()
                        | NONE => (
                            htInsert (seen, key, ());
                            if not (tmConstr (m, t, e)) orelse allowBndSplit then
                              let val lm = metricEdgeLength (mFn, tmPt (m, u), tmPt (m, v))
                              in
                                if lm > maxL then cands := (lm, t, e, u, v) :: !cands else ()
                              end
                            else ()
                          )
                      end;
                      ck (e + 1)
                    )
                in ck 0 end
              else ();
              gather (t + 1)
            )
          val () = gather 0
          val sorted = mergeSort (fn ((l1, _, _, _, _), (l2, _, _, _, _)) => Real.compare (l2, l1)) (!cands)

          (* Pure split without Euclidean Delaunay flips (anisotropic flips happen in step 3!) *)
          fun splitEdgeNoFlip (t1 : int, e1 : int, vid : int) : unit =
            let
              val c = tmVert (m, t1, e1)
              val (a, b) = tmEdgeVerts (m, t1, e1)
              val cE = tmConstr (m, t1, e1)
              val mE = tmMarker (m, t1, e1)
              val sCA = (e1 + 2) mod 3
              val sBC = (e1 + 1) mod 3
              val (nCA, cCA, mCA) = (tmNbr (m, t1, sCA), tmConstr (m, t1, sCA), tmMarker (m, t1, sCA))
              val (nBC, cBC, mBC) = (tmNbr (m, t1, sBC), tmConstr (m, t1, sBC), tmMarker (m, t1, sBC))
              val t2 = tmNbr (m, t1, e1)
            in
              if t2 < 0 orelse not (tmAlive (m, t2)) then
                let
                  val ta = t1
                  val tb = tmAddTri (m, vid, b, c)
                in
                  tmSetTriVerts (m, ta, vid, c, a);
                  tmSetEdgeFull (m, ta, 0, nCA, cCA, mCA);
                  tmSetEdgeFull (m, ta, 1, ~1, cE, mE);
                  tmSetEdgeFull (m, ta, 2, tb, false, 0);
                  tmSetEdgeFull (m, tb, 0, nBC, cBC, mBC);
                  tmSetEdgeFull (m, tb, 1, ta, false, 0);
                  tmSetEdgeFull (m, tb, 2, ~1, cE, mE);
                  tmRelinkNbr (m, nBC, tb, b, c)
                end
              else
                let
                  val e2 = tmFindOppEdge (m, t2, a, b)
                  val d = tmVert (m, t2, e2)
                  val sDB = (e2 + 2) mod 3
                  val sAD = (e2 + 1) mod 3
                  val (nDB, cDB, mDB) = (tmNbr (m, t2, sDB), tmConstr (m, t2, sDB), tmMarker (m, t2, sDB))
                  val (nAD, cAD, mAD) = (tmNbr (m, t2, sAD), tmConstr (m, t2, sAD), tmMarker (m, t2, sAD))
                  val ta = t1
                  val tb = tmAddTri (m, vid, b, c)
                  val tc = t2
                  val td = tmAddTri (m, vid, a, d)
                in
                  tmSetTriVerts (m, ta, vid, c, a);
                  tmSetTriVerts (m, tc, vid, d, b);
                  tmSetEdgeFull (m, ta, 0, nCA, cCA, mCA);
                  tmSetEdgeFull (m, ta, 1, td, cE, mE);
                  tmSetEdgeFull (m, ta, 2, tb, false, 0);
                  tmSetEdgeFull (m, tb, 0, nBC, cBC, mBC);
                  tmSetEdgeFull (m, tb, 1, ta, false, 0);
                  tmSetEdgeFull (m, tb, 2, tc, cE, mE);
                  tmSetEdgeFull (m, tc, 0, nDB, cDB, mDB);
                  tmSetEdgeFull (m, tc, 1, tb, cE, mE);
                  tmSetEdgeFull (m, tc, 2, td, false, 0);
                  tmSetEdgeFull (m, td, 0, nAD, cAD, mAD);
                  tmSetEdgeFull (m, td, 1, tc, false, 0);
                  tmSetEdgeFull (m, td, 2, ta, cE, mE);
                  tmRelinkNbr (m, nBC, tb, b, c);
                  tmRelinkNbr (m, nAD, td, a, d)
                end
            end
        in
          List.app (fn (_, t, e, u, v) =>
            if tmAlive (m, t) then
              let val (a, b) = tmEdgeVerts (m, t, e)
              in
                if (a = u andalso b = v) orelse (a = v andalso b = u) then
                  let
                    val () =
                      if !activeVerts >= maxVerts then
                        Geom2dError.fail (Geom2dError.LimitExceeded, "adaptMetric exceeded maxVertices")
                      else if !(#aliveCount m) + 2 > maxTris then
                        Geom2dError.fail (Geom2dError.LimitExceeded, "adaptMetric exceeded maxTriangles")
                      else ()
                    val mk = if tmConstr (m, t, e) then tmMarker (m, t, e) else 0
                    val vid = tmAddVert (m, midpoint (tmPt (m, a), tmPt (m, b)), mk)
                  in
                    activeVerts := !activeVerts + 1;
                    splitEdgeNoFlip (t, e, vid)
                  end
                else ()
              end
            else ()) sorted
        end

      (* Collapse short unconstrained interior edges: l_M(u, v) < minL *)
      fun collapseShortEdges () : unit =
        let
          val nSlots = tmNumSlots m
          fun tryCollapseEdge (t1 : int, e1 : int) : bool =
            if not (tmAlive (m, t1)) orelse tmConstr (m, t1, e1) then false
            else
              let val t2 = tmNbr (m, t1, e1)
              in
                if t2 < 0 orelse not (tmAlive (m, t2)) then false
                else
                  let
                    val c = tmVert (m, t1, e1)
                    val (a, b) = tmEdgeVerts (m, t1, e1)
                    val lm = metricEdgeLength (mFn, tmPt (m, a), tmPt (m, b))
                  in
                    if lm >= minL then false
                    else
                      let
                        val aBnd = isBoundaryVert a
                        val bBnd = isBoundaryVert b
                      in
                        if aBnd andalso bBnd then false
                        else
                          let
                            (* Collapse `rm` into `keep` *)
                            val (keep, rm, newPos) =
                              if aBnd then (a, b, tmPt (m, a))
                              else if bBnd then (b, a, tmPt (m, b))
                              else (a, b, midpoint (tmPt (m, a), tmPt (m, b)))
                            val e2 = tmFindOppEdge (m, t2, a, b)
                            val d = tmVert (m, t2, e2)
                            val starKeep = tmVertexStar (m, keep)
                            val starRm = tmVertexStar (m, rm)

                            (* Link condition: common neighbors of keep and rm must ONLY be {c, d} *)
                            fun neighborsOf (v, star) =
                              List.foldl (fn (tid, acc) =>
                                let
                                  val s = tmFindVertSlot (m, tid, v)
                                  val (x, y) = tmEdgeVerts (m, tid, s)
                                  val acc1 = if List.exists (fn z => z = x) acc then acc else x :: acc
                                in
                                  if List.exists (fn z => z = y) acc1 then acc1 else y :: acc1
                                end) [] star
                            val nbsK = neighborsOf (keep, starKeep)
                            val nbsR = neighborsOf (rm, starRm)
                            val common = List.filter (fn x => List.exists (fn y => y = x) nbsR) nbsK
                            val linkOk =
                              List.length common = 2
                              andalso List.exists (fn x => x = c) common
                              andalso List.exists (fn x => x = d) common
                          in
                            if not linkOk then false
                            else
                              let
                                (* Check zero inverted triangles & bounded new edge lengths *)
                                fun triOk (tid, vRep) =
                                  if tid = t1 orelse tid = t2 then true
                                  else
                                    let
                                      val s = tmFindVertSlot (m, tid, vRep)
                                      val (x, y) = tmEdgeVerts (m, tid, s)
                                      val px = tmPt (m, x)
                                      val py = tmPt (m, y)
                                    in
                                      Geom2dMesh.orient2d (newPos, px, py) > 0.0
                                      andalso metricEdgeLength (mFn, newPos, px) <= maxL * 1.45
                                      andalso metricEdgeLength (mFn, newPos, py) <= maxL * 1.45
                                    end
                              in
                                if not (List.all (fn tid => triOk (tid, keep)) starKeep
                                        andalso List.all (fn tid => triOk (tid, rm)) starRm) then false
                                else
                                  let
                                    (* Stitch neighbors of t1 and t2 across the collapsed edges *)
                                    val sCA = (e1 + 2) mod 3 (* (c, a) *)
                                    val sBC = (e1 + 1) mod 3 (* (b, c) *)
                                    val sDB = (e2 + 2) mod 3 (* (d, b) *)
                                    val sAD = (e2 + 1) mod 3 (* (a, d) *)
                                    val (nCA, cCA, mCA) = (tmNbr (m, t1, sCA), tmConstr (m, t1, sCA), tmMarker (m, t1, sCA))
                                    val (nBC, cBC, mBC) = (tmNbr (m, t1, sBC), tmConstr (m, t1, sBC), tmMarker (m, t1, sBC))
                                    val (nDB, cDB, mDB) = (tmNbr (m, t2, sDB), tmConstr (m, t2, sDB), tmMarker (m, t2, sDB))
                                    val (nAD, cAD, mAD) = (tmNbr (m, t2, sAD), tmConstr (m, t2, sAD), tmMarker (m, t2, sAD))
                                    (* Do not collapse across constrained edge on t1 or t2 *)
                                  in
                                    if cCA orelse cBC orelse cDB orelse cAD then false
                                    else (
                                      (* Update keep position *)
                                      gUpd (#px m, keep, #x newPos);
                                      gUpd (#py m, keep, #y newPos);
                                      (* Replace vertex rm with keep in all surviving triangles of starRm *)
                                      List.app (fn tid =>
                                        if tid <> t1 andalso tid <> t2 andalso tmAlive (m, tid) then
                                          let val s = tmFindVertSlot (m, tid, rm)
                                          in
                                            if s >= 0 then (
                                              tmSetVert (m, tid, s, keep);
                                              gUpd (#vTri m, keep, tid)
                                            ) else ()
                                          end
                                        else ()) starRm;
                                      (* Relink nCA <-> nBC (now sharing edge (c, keep) / (keep, c)) *)
                                      if nCA >= 0 andalso nBC >= 0 then
                                        let
                                          val eCA = tmFindOppEdge (m, nCA, c, keep)
                                          val eBC = tmFindOppEdge (m, nBC, keep, c)
                                        in
                                          tmLinkPair (m, nCA, eCA, nBC, eBC, false, 0)
                                        end
                                      else if nCA >= 0 then
                                        let val eCA = tmFindOppEdge (m, nCA, c, keep)
                                        in tmSetEdgeFull (m, nCA, eCA, ~1, true, 1) end
                                      else if nBC >= 0 then
                                        let val eBC = tmFindOppEdge (m, nBC, keep, c)
                                        in tmSetEdgeFull (m, nBC, eBC, ~1, true, 1) end
                                      else ();
                                      (* Relink nDB <-> nAD (now sharing edge (d, keep) / (keep, d)) *)
                                      if nDB >= 0 andalso nAD >= 0 then
                                        let
                                          val eDB = tmFindOppEdge (m, nDB, d, keep)
                                          val eAD = tmFindOppEdge (m, nAD, keep, d)
                                        in
                                          tmLinkPair (m, nDB, eDB, nAD, eAD, false, 0)
                                        end
                                      else if nDB >= 0 then
                                        let val eDB = tmFindOppEdge (m, nDB, d, keep)
                                        in tmSetEdgeFull (m, nDB, eDB, ~1, true, 1) end
                                      else if nAD >= 0 then
                                        let val eAD = tmFindOppEdge (m, nAD, keep, d)
                                        in tmSetEdgeFull (m, nAD, eAD, ~1, true, 1) end
                                      else ();
                                      tmKillTri (m, t1);
                                      tmKillTri (m, t2);
                                      gUpd (#vTri m, rm, ~1);
                                      if nCA >= 0 then (gUpd (#vTri m, c, nCA); gUpd (#vTri m, keep, nCA))
                                      else if nBC >= 0 then (gUpd (#vTri m, c, nBC); gUpd (#vTri m, keep, nBC))
                                      else ();
                                      if nDB >= 0 then gUpd (#vTri m, d, nDB)
                                      else if nAD >= 0 then gUpd (#vTri m, d, nAD)
                                      else ();
                                      activeVerts := !activeVerts - 1;
                                      true
                                    )
                                  end
                              end
                          end
                      end
                  end
              end

          fun scan t =
            if t >= nSlots then ()
            else (
              if tmAlive (m, t) then (
                ignore (tryCollapseEdge (t, 0));
                if tmAlive (m, t) then ignore (tryCollapseEdge (t, 1)) else ();
                if tmAlive (m, t) then ignore (tryCollapseEdge (t, 2)) else ()
              ) else ();
              scan (t + 1)
            )
        in
          scan 0
        end

      (* Anisotropic quality-maximizing edge flips *)
      fun flipAnisotropic () : unit =
        let
          val nSlots = tmNumSlots m
          fun pass k =
            if k >= 8 then ()
            else
              let
                val changed = ref false
                fun tryFlipM (t1, e1) =
                  if not (tmAlive (m, t1)) orelse tmConstr (m, t1, e1) then ()
                  else
                    let val t2 = tmNbr (m, t1, e1)
                    in
                      if t2 < 0 orelse not (tmAlive (m, t2)) then ()
                      else
                        let
                          val p = tmVert (m, t1, e1)
                          val (a, b) = tmEdgeVerts (m, t1, e1)
                          val e2 = tmFindOppEdge (m, t2, a, b)
                          val d = tmVert (m, t2, e2)
                          val pp = tmPt (m, p)
                          val pa = tmPt (m, a)
                          val pb = tmPt (m, b)
                          val pd = tmPt (m, d)
                        in
                          if Geom2dMesh.orient2d (pp, pa, pd) > 0.0
                             andalso Geom2dMesh.orient2d (pp, pd, pb) > 0.0 then
                            let
                              val qOld = Real.min (metricTriQuality (mFn, pp, pa, pb),
                                                   metricTriQuality (mFn, pb, pa, pd))
                              val qNew = Real.min (metricTriQuality (mFn, pp, pa, pd),
                                                   metricTriQuality (mFn, pp, pd, pb))
                            in
                              if qNew > qOld + 1.0e~6 then
                                let
                                  val sPA = (e1 + 2) mod 3
                                  val sBP = (e1 + 1) mod 3
                                  val sAD = (e2 + 1) mod 3
                                  val sDB = (e2 + 2) mod 3
                                  val (nPA, cPA, mPA) = (tmNbr (m, t1, sPA), tmConstr (m, t1, sPA), tmMarker (m, t1, sPA))
                                  val (nBP, cBP, mBP) = (tmNbr (m, t1, sBP), tmConstr (m, t1, sBP), tmMarker (m, t1, sBP))
                                  val (nAD, cAD, mAD) = (tmNbr (m, t2, sAD), tmConstr (m, t2, sAD), tmMarker (m, t2, sAD))
                                  val (nDB, cDB, mDB) = (tmNbr (m, t2, sDB), tmConstr (m, t2, sDB), tmMarker (m, t2, sDB))
                                in
                                  tmSetTriVerts (m, t1, p, a, d);
                                  tmSetTriVerts (m, t2, p, d, b);
                                  tmSetEdgeFull (m, t1, 0, nAD, cAD, mAD);
                                  tmSetEdgeFull (m, t1, 1, t2, false, 0);
                                  tmSetEdgeFull (m, t1, 2, nPA, cPA, mPA);
                                  tmSetEdgeFull (m, t2, 0, nDB, cDB, mDB);
                                  tmSetEdgeFull (m, t2, 1, nBP, cBP, mBP);
                                  tmSetEdgeFull (m, t2, 2, t1, false, 0);
                                  tmRelinkNbr (m, nAD, t1, a, d);
                                  tmRelinkNbr (m, nBP, t2, b, p);
                                  changed := true
                                end
                              else ()
                            end
                          else ()
                        end
                    end
                fun scan t =
                  if t >= nSlots then ()
                  else (
                    if tmAlive (m, t) then (
                      tryFlipM (t, 0);
                      tryFlipM (t, 1);
                      tryFlipM (t, 2)
                    ) else ();
                    scan (t + 1)
                  )
              in
                scan 0;
                if !changed then pass (k + 1) else ()
              end
        in pass 0 end

      (* Metric-weighted vertex smoothing with strict zero-inversion & metric-quality guard *)
      fun smoothAnisotropic () : unit =
        let
          val nv = tmNumVerts m
          fun visit v =
            if v >= nv then ()
            else (
              if gSub (#vTri m, v) >= 0 andalso not (isBoundaryVert v) then
                let
                  val star = tmVertexStar (m, v)
                  val oldP = tmPt (m, v)
                  val pairs = List.map (fn tid =>
                    tmEdgeVerts (m, tid, tmFindVertSlot (m, tid, v))) star
                  val seen = ref ([] : int list)
                  val () = List.app (fn (a, b) => (
                    if List.exists (fn z => z = a) (!seen) then () else seen := a :: !seen;
                    if List.exists (fn z => z = b) (!seen) then () else seen := b :: !seen
                  )) pairs
                  val (wx, wy, wSum) =
                    List.foldl (fn (u, (sx, sy, sw)) =>
                      let
                        val pu = tmPt (m, u)
                        val w = Real.max (1.0e~6, metricEdgeLength (mFn, oldP, pu))
                      in (sx + w * #x pu, sy + w * #y pu, sw + w) end) (0.0, 0.0, 0.0) (!seen)
                in
                  if wSum > 0.0 then
                    let
                      val tgt = Geom2d.pt (wx / wSum, wy / wSum)
                      fun starQ cand =
                        let
                          fun go ([], qMin) = SOME qMin
                            | go ((a, b) :: rest, qMin) =
                                let
                                  val pa = tmPt (m, a)
                                  val pb = tmPt (m, b)
                                in
                                  if Geom2dMesh.orient2d (cand, pa, pb) <= 0.0 then NONE
                                  else go (rest, Real.min (qMin, metricTriQuality (mFn, cand, pa, pb)))
                                end
                        in go (pairs, 1.0) end
                      val oldQ = case starQ oldP of NONE => 0.0 | SOME q => q
                      fun tryMove (alpha, d) =
                        if d > 8 then ()
                        else
                          let val cand = Geom2d.lerpPt alpha (oldP, tgt)
                          in
                            case starQ cand of
                              SOME qNew =>
                                if qNew >= oldQ - 1.0e~9 then (
                                  gUpd (#px m, v, #x cand);
                                  gUpd (#py m, v, #y cand)
                                ) else tryMove (0.5 * alpha, d + 1)
                            | NONE => tryMove (0.5 * alpha, d + 1)
                          end
                    in tryMove (0.5, 0) end
                  else ()
                end
              else ();
              visit (v + 1)
            )
        in visit 0 end

      fun runPasses p =
        if p >= iters then ()
        else (
          splitLongEdges ();
          collapseShortEdges ();
          flipAnisotropic ();
          smoothAnisotropic ();
          flipAnisotropic ();
          runPasses (p + 1)
        )
      val () = runPasses 0
    in
      tmExport m
    end

  (* ---- Exact 2D FEM CSR Sparsity Pattern (d06cb) ---- *)

  fun femSparsityPattern (order : fem_element_order) (mesh : fem_mesh) : sparsity_pattern =
    let
      val pts = #points mesh
      val tris = #triangles mesh
      val nv = Vector.length pts
      val nt = Vector.length tris

      val () = Vector.appi (fn (i, (a, b, c)) =>
        if a < 0 orelse a >= nv orelse b < 0 orelse b >= nv orelse c < 0 orelse c >= nv then
          Geom2dError.fail (Geom2dError.InvalidInput, "triangle " ^ Int.toString i ^ " has out-of-range vertex index")
        else ()) tris

      fun buildCsr (nNodes : int, adjLists : int list array) : sparsity_pattern =
        let
          val rowPtr = Array.array (nNodes + 1, 0)
          val sortedRows = Array.array (nNodes, [] : int list)
          fun dedupSorted ([], acc) = List.rev acc
            | dedupSorted ([x], acc) = List.rev (x :: acc)
            | dedupSorted (x :: (rest as (y :: _)), acc) =
                if x = y then dedupSorted (rest, acc)
                else dedupSorted (rest, x :: acc)
          fun prepRows (i, offset) =
            if i >= nNodes then (Array.update (rowPtr, nNodes, offset); offset)
            else
              let
                val s = dedupSorted (mergeSort Int.compare (i :: Array.sub (adjLists, i)), [])
                val len = List.length s
              in
                Array.update (rowPtr, i, offset);
                Array.update (sortedRows, i, s);
                prepRows (i + 1, offset + len)
              end
          val nnz = prepRows (0, 0)
          val colArr = Array.array (nnz, 0)
          fun fillCols i =
            if i >= nNodes then ()
            else
              let
                fun write ([], _) = ()
                  | write (c :: cs, pos) = (Array.update (colArr, pos, c); write (cs, pos + 1))
              in
                write (Array.sub (sortedRows, i), Array.sub (rowPtr, i));
                fillCols (i + 1)
              end
          val () = fillCols 0
        in
          {
            numNodes = nNodes,
            rowPtr = Array.vector rowPtr,
            colInd = Array.vector colArr,
            nnz = nnz
          }
        end
    in
      case order of
        P1 =>
          let
            val adj = Array.array (nv, [] : int list)
            fun addPair (u, v) = Array.update (adj, u, v :: Array.sub (adj, u))
            val () = Vector.app (fn (a, b, c) => (
              addPair (a, b); addPair (a, c);
              addPair (b, a); addPair (b, c);
              addPair (c, a); addPair (c, b)
            )) tris
          in
            buildCsr (nv, adj)
          end
      | P2 =>
          let
            (* Collect all unique undirected edges deterministically in ascending lexicographic order *)
            val edgeSet : unit pair_ht = htNew (nt * 3 + 16)
            val () = Vector.app (fn (a, b, c) => (
              htInsert (edgeSet, canonPair (a, b), ());
              htInsert (edgeSet, canonPair (b, c), ());
              htInsert (edgeSet, canonPair (c, a), ())
            )) tris
            val rawEdges = htFold (fn (k, (), acc) => k :: acc) [] edgeSet
            val sortedEdges = mergeSort (fn ((a1, b1), (a2, b2)) =>
              case Int.compare (a1, a2) of EQUAL => Int.compare (b1, b2) | ord => ord) rawEdges
            val edgeIdMap : int pair_ht = htNew (List.length sortedEdges * 2 + 16)
            val ne =
              List.foldl (fn (e, idx) => (htInsert (edgeIdMap, e, nv + idx); idx + 1)) 0 sortedEdges
            val nNodes = nv + ne
            val adj = Array.array (nNodes, [] : int list)
            fun edgeNode (u, v) =
              case htFind (edgeIdMap, canonPair (u, v)) of
                SOME id => id
              | NONE => Geom2dError.fail (Geom2dError.InvalidInput, "missing edge in P2 sparsity build")
            val () = Vector.app (fn (a, b, c) =>
              let
                val e0 = edgeNode (b, c)
                val e1 = edgeNode (c, a)
                val e2 = edgeNode (a, b)
                val localDofs = [a, b, c, e0, e1, e2]
              in
                List.app (fn u =>
                  List.app (fn v =>
                    Array.update (adj, u, v :: Array.sub (adj, u))) localDofs) localDofs
              end) tris
          in
            buildCsr (nNodes, adj)
          end
    end

  (* ---- Mesh Transform & Conformal Boundary-Weld Join (d06db) ---- *)

  fun transformMesh (mat : Geom2d.matrix) (mesh : fem_mesh) : fem_mesh =
    let
      val () =
        if not (Geom2d.isFiniteMatrix mat) then
          Geom2dError.fail (Geom2dError.NonFiniteInput, "transform matrix contains non-finite entries")
        else ()
      val d = Geom2d.det mat
      val () =
        if Real.abs d <= 1.0e~30 then
          Geom2dError.fail (Geom2dError.DegenerateGeometry, "transform matrix is singular")
        else ()
      val pts = #points mesh
      val () = Vector.appi (fn (i, p) => checkFinitePt ("mesh vertex " ^ Int.toString i, p)) pts
      val newPts = Vector.map (fn p => Geom2d.applyPoint (mat, p)) pts
      val flip = d < 0.0
      val newTris =
        if flip then Vector.map (fn (a, b, c) => (a, c, b)) (#triangles mesh)
        else #triangles mesh
      val newBnds =
        if flip then Vector.map (fn (u, v, mk) => (v, u, mk)) (#boundaryEdges mesh)
        else #boundaryEdges mesh
    in
      {
        points = newPts,
        triangles = newTris,
        boundaryEdges = newBnds,
        pointMarkers = #pointMarkers mesh
      }
    end

  fun joinMeshes ({tolerance} : {tolerance : real}) (m1 : fem_mesh, m2 : fem_mesh) : fem_mesh =
    let
      val () = checkFinite ("tolerance", tolerance)
      val () =
        if tolerance < 0.0 then
          Geom2dError.fail (Geom2dError.InvalidInput, "tolerance must be non-negative")
        else ()
      val pts1 = #points m1
      val pts2 = #points m2
      val tris1 = #triangles m1
      val tris2 = #triangles m2
      val bnds1 = #boundaryEdges m1
      val bnds2 = #boundaryEdges m2
      val mk1 = #pointMarkers m1
      val mk2 = #pointMarkers m2
      val nv1 = Vector.length pts1
      val nv2 = Vector.length pts2
      val () = Vector.appi (fn (i, p) => checkFinitePt ("m1 vertex " ^ Int.toString i, p)) pts1
      val () = Vector.appi (fn (i, p) => checkFinitePt ("m2 vertex " ^ Int.toString i, p)) pts2
      val tolSq = tolerance * tolerance

      val outPts = gNew (nv1 + nv2, Geom2d.origin)
      val outMk = gNew (nv1 + nv2, 0)
      val () = Vector.appi (fn (i, p) => (
        ignore (gPush (outPts, p));
        ignore (gPush (outMk, if Vector.length mk1 > 0 then Vector.sub (mk1, i) else 0))
      )) pts1

      (* Map vertices of m2 into outPts, welding any vertex within tolerance of a vertex in m1 *)
      val map2 = Array.array (nv2, ~1)
      fun mapVert2 j =
        if j >= nv2 then ()
        else
          let
            val p = Vector.sub (pts2, j)
            fun findMatch (i, best) =
              if i >= nv1 then best
              else
                let val d2 = distSq (p, Vector.sub (pts1, i))
                in
                  if d2 <= tolSq then
                    case best of
                      NONE => findMatch (i + 1, SOME (i, d2))
                    | SOME (_, bd) =>
                        if d2 < bd then findMatch (i + 1, SOME (i, d2))
                        else findMatch (i + 1, best)
                  else findMatch (i + 1, best)
                end
          in
            case findMatch (0, NONE) of
              SOME (idx1, _) => Array.update (map2, j, idx1)
            | NONE =>
                let val id = gPush (outPts, p)
                in
                  ignore (gPush (outMk, if Vector.length mk2 > 0 then Vector.sub (mk2, j) else 0));
                  Array.update (map2, j, id)
                end;
            mapVert2 (j + 1)
          end
      val () = mapVert2 0

      val outTris = gNew (Vector.length tris1 + Vector.length tris2, (0, 0, 0))
      val edgeInc : int pair_ht = htNew ((Vector.length tris1 + Vector.length tris2) * 3 + 16)
      val dirEdgeSet : unit pair_ht = htNew ((Vector.length tris1 + Vector.length tris2) * 3 + 16)

      fun pushTri (a, b, c) =
        if a = b orelse b = c orelse c = a then
          Geom2dError.fail (Geom2dError.DegenerateGeometry, "joinMeshes collapsed a triangle under tolerance")
        else if Geom2dMesh.orient2d (gSub (outPts, a), gSub (outPts, b), gSub (outPts, c)) <= 0.0 then
          Geom2dError.fail (Geom2dError.DegenerateGeometry, "joinMeshes produced an inverted or degenerate triangle")
        else (
          List.app (fn (u, v) =>
            let
              val ck = canonPair (u, v)
              val cnt = case htFind (edgeInc, ck) of NONE => 0 | SOME x => x
            in
              if cnt >= 2 then
                Geom2dError.fail (Geom2dError.NonSimplePolygon, "joinMeshes encountered non-manifold overlapping edge")
              else (
                case htFind (dirEdgeSet, (u, v)) of
                  SOME () =>
                    Geom2dError.fail (Geom2dError.NonSimplePolygon, "joinMeshes encountered consistently-oriented overlapping triangles")
                | NONE => (
                    htInsert (dirEdgeSet, (u, v), ());
                    htInsert (edgeInc, ck, cnt + 1)
                  )
              )
            end) [(a, b), (b, c), (c, a)];
          ignore (gPush (outTris, (a, b, c)))
        )

      val () = Vector.app pushTri tris1
      val () = Vector.app (fn (a, b, c) =>
        pushTri (Array.sub (map2, a), Array.sub (map2, b), Array.sub (map2, c))) tris2

      (* Merge boundary edges: cancel opposite pairs (u, v) and (v, u) along the welded conformal interface *)
      val bndMap : int pair_ht = htNew (Vector.length bnds1 + Vector.length bnds2 + 16)
      val () = Vector.app (fn (u, v, mk) => htInsert (bndMap, (u, v), mk)) bnds1
      val () = Vector.app (fn (u0, v0, mk) =>
        let
          val u = Array.sub (map2, u0)
          val v = Array.sub (map2, v0)
        in
          case htRemove (bndMap, (v, u)) of
            SOME _ => () (* Interface edge welded and internalized *)
          | NONE => htInsert (bndMap, (u, v), mk)
        end) bnds2

      val outBndList = htFold (fn ((u, v), mk, acc) => (u, v, mk) :: acc) [] bndMap
      val outBndSorted = mergeSort (fn ((u1, v1, _), (u2, v2, _)) =>
        case Int.compare (u1, u2) of EQUAL => Int.compare (v1, v2) | ord => ord) outBndList

      (* Recompute pointMarkers: interior welded vertices drop boundary marker to 0 *)
      val nvOut = gLen outPts
      val finalMk = Array.array (nvOut, 0)
      val () = List.app (fn (u, v, mk) => (
        if Array.sub (finalMk, u) = 0 then Array.update (finalMk, u, if mk <> 0 then mk else 1) else ();
        if Array.sub (finalMk, v) = 0 then Array.update (finalMk, v, if mk <> 0 then mk else 1) else ()
      )) outBndSorted
    in
      {
        points = gToVector outPts,
        triangles = gToVector outTris,
        boundaryEdges = Vector.fromList outBndSorted,
        pointMarkers = Array.vector finalMk
      }
    end

  (* ---- Mesh Quality, Euler Characteristic & Exact CDT Verification ---- *)

  fun meshQuality (mesh : fem_mesh) : quality_report =
    let
      val pts = #points mesh
      val tris = #triangles mesh
      val bnds = #boundaryEdges mesh
      val nv = Vector.length pts
      val nt = Vector.length tris
      val nb = Vector.length bnds
      val () = Vector.appi (fn (i, p) => checkFinitePt ("mesh vertex " ^ Int.toString i, p)) pts
    in
      if nt = 0 then
        {
          numVertices = nv,
          numEdges = 0,
          numTriangles = 0,
          numBoundaryEdges = nb,
          eulerCharacteristic = nv,
          totalArea = 0.0,
          minArea = 0.0,
          maxArea = 0.0,
          minAngleDeg = 0.0,
          maxAngleDeg = 0.0,
          minAspectRatio = 0.0,
          maxAspectRatio = 0.0,
          meanQuality = 0.0,
          invertedTriangles = 0,
          delaunayViolations = 0,
          allPositiveOrientation = true,
          isConstrainedDelaunay = true
        }
      else
        let
          val constrSet : unit pair_ht = htNew (nb * 2 + 16)
          val () = Vector.app (fn (u, v, _) =>
            if u < 0 orelse u >= nv orelse v < 0 orelse v >= nv then
              Geom2dError.fail (Geom2dError.InvalidInput, "boundary edge vertex out of range")
            else htInsert (constrSet, canonPair (u, v), ())) bnds

          (* Edge map: canonPair(u, v) -> list of (uDir, vDir, oppVert) *)
          val edgeAdj : (int * int * int) list pair_ht = htNew (nt * 3 + 16)

          fun addEdgeAdj (u, v, opp) =
            let
              val k = canonPair (u, v)
              val prev = case htFind (edgeAdj, k) of NONE => [] | SOME l => l
            in
              htInsert (edgeAdj, k, (u, v, opp) :: prev)
            end

          val totalArea = ref 0.0
          val minArea = ref Real.posInf
          val maxArea = ref 0.0
          val minAngDeg = ref 180.0
          val maxAngDeg = ref 0.0
          val minAR = ref Real.posInf
          val maxAR = ref 0.0
          val sumQ = ref 0.0
          val inverted = ref 0

          val () = Vector.appi (fn (i, (a, b, c)) =>
            if a < 0 orelse a >= nv orelse b < 0 orelse b >= nv orelse c < 0 orelse c >= nv then
              Geom2dError.fail (Geom2dError.InvalidInput, "triangle " ^ Int.toString i ^ " has out-of-range vertex index")
            else
              let
                val pa = Vector.sub (pts, a)
                val pb = Vector.sub (pts, b)
                val pc = Vector.sub (pts, c)
                val o2 = Geom2dMesh.orient2d (pa, pb, pc)
                val area = 0.5 * o2
                val () = addEdgeAdj (a, b, c)
                val () = addEdgeAdj (b, c, a)
                val () = addEdgeAdj (c, a, b)
              in
                if o2 <= 0.0 then (
                  inverted := !inverted + 1;
                  minArea := Real.min (!minArea, area);
                  minAngDeg := 0.0;
                  maxAngDeg := 180.0;
                  maxAR := Real.posInf
                ) else
                  let
                    val (r0, r1, r2) = triAnglesRad (pa, pb, pc)
                    val d0 = r0 * radToDeg
                    val d1 = r1 * radToDeg
                    val d2 = r2 * radToDeg
                    val la = Geom2d.dist (pb, pc)
                    val lb = Geom2d.dist (pc, pa)
                    val lc = Geom2d.dist (pa, pb)
                    val s = 0.5 * (la + lb + lc)
                    val rIn = area / s
                    val rCirc = (la * lb * lc) / (4.0 * area)
                    val ar = if rIn > 0.0 then rCirc / (2.0 * rIn) else Real.posInf
                    val q = triShapeQuality (pa, pb, pc)
                  in
                    totalArea := !totalArea + area;
                    minArea := Real.min (!minArea, area);
                    maxArea := Real.max (!maxArea, area);
                    minAngDeg := Real.min (!minAngDeg, Real.min (d0, Real.min (d1, d2)));
                    maxAngDeg := Real.max (!maxAngDeg, Real.max (d0, Real.max (d1, d2)));
                    minAR := Real.min (!minAR, ar);
                    maxAR := Real.max (!maxAR, ar);
                    sumQ := !sumQ + q
                  end
              end) tris

          val numEdges = htCount edgeAdj
          val violations =
            htFold (fn (k, incList, acc) =>
              case htFind (constrSet, k) of
                SOME () => acc
              | NONE =>
                  (case incList of
                     [(u1, v1, opp1), (u2, v2, opp2)] =>
                       if u1 = v2 andalso v1 = u2 then
                         let
                           val pu = Vector.sub (pts, u1)
                           val pv = Vector.sub (pts, v1)
                           val p1 = Vector.sub (pts, opp1)
                           val p2 = Vector.sub (pts, opp2)
                         in
                           if Geom2dMesh.orient2d (pu, pv, p1) > 0.0
                              andalso Geom2dMesh.incircle (pu, pv, p1, p2) > 0.0 then
                             acc + 1
                           else acc
                         end
                       else acc
                   | _ => acc)) 0 edgeAdj
        in
          {
            numVertices = nv,
            numEdges = numEdges,
            numTriangles = nt,
            numBoundaryEdges = nb,
            eulerCharacteristic = nv - numEdges + nt,
            totalArea = !totalArea,
            minArea = if Real.isFinite (!minArea) then !minArea else 0.0,
            maxArea = !maxArea,
            minAngleDeg = !minAngDeg,
            maxAngleDeg = !maxAngDeg,
            minAspectRatio = if Real.isFinite (!minAR) then !minAR else 0.0,
            maxAspectRatio = !maxAR,
            meanQuality = !sumQ / Real.fromInt nt,
            invertedTriangles = !inverted,
            delaunayViolations = violations,
            allPositiveOrientation = (!inverted = 0),
            isConstrainedDelaunay = (!inverted = 0 andalso violations = 0)
          }
        end
    end
end
