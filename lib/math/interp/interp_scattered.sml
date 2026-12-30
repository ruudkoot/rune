(* Scattered 2D, 3D, and n-dimensional interpolation backed by an immutable
   balanced KD-tree: Renka modified quadratic and cubic Shepard, polynomial-
   augmented Radial Basis Functions, 2D/3D Delaunay piecewise-linear, 2D C1
   Clough-Tocher macro-elements, and 2D Sibson natural-neighbor interpolation.

   Implements: INTERP_SCATTERED *)
structure InterpScattered :> INTERP_SCATTERED =
struct
  datatype shepard_order =
      ShepardQuadratic
    | ShepardCubic

  datatype rbf_kernel =
      ThinPlateSpline
    | Multiquadric of real
    | InverseMultiquadric of real
    | Gaussian of real
    | Polyharmonic of int
    | WendlandC2 of real
    | WendlandC4 of real

  (* ---- Immutable Balanced KD-Tree ---- *)

  datatype kd_node =
      KdLeaf of int vector
    | KdBranch of {
        axis : int,
        split : real,
        left : kd_node,
        right : kd_node
      }

  type kdtree = {
    dim : int,
    n : int,
    coords : RealVector.vector,
    root : kd_node
  }

  (* ---- Internal Helpers ---- *)

  val nanVal : real = Real.posInf * 0.0

  fun resolveLimits (limOpt : InterpLimits.t option) : InterpLimits.t =
    let
      val lim = Option.getOpt (limOpt, InterpLimits.default)
      val () = InterpLimits.validate lim
    in
      lim
    end

  fun validatePointsMatrix (whereName : string, points : Tensor.f64, lim : InterpLimits.t)
      : int * int * RealVector.vector =
    case Tensor.shape points of
      [n, d] =>
        let
          val () =
            if n < 1 then
              InterpError.fail (InterpError.InsufficientData, whereName ^ ": require at least 1 site")
            else if d < 1 then
              InterpError.fail (InterpError.InvalidInput, whereName ^ ": spatial dimension must be >= 1")
            else if d > #maxDim lim then
              InterpError.fail (InterpError.LimitExceeded, whereName ^ ": dimension exceeds maxDim")
            else if n > #maxNodes lim then
              InterpError.fail (InterpError.LimitExceeded, whereName ^ ": site count exceeds maxNodes")
            else ()
          val flat = Tensor.toRealVector points
          val () =
            if RealVector.all Real.isFinite flat then ()
            else InterpError.fail (InterpError.NonFiniteInput, whereName ^ ": non-finite site coordinate")
        in
          (n, d, flat)
        end
    | _ => InterpError.fail (InterpError.InvalidInput, whereName ^ ": points must be a 2-D [n, d] tensor")

  fun validateValues (whereName : string, n : int, values : RealVector.vector) : unit =
    if RealVector.length values <> n then
      InterpError.fail (InterpError.InvalidInput, whereName ^ ": values length does not match site count")
    else if RealVector.all Real.isFinite values then ()
    else InterpError.fail (InterpError.NonFiniteInput, whereName ^ ": non-finite site value")

  fun sqDistIdx (coords : RealVector.vector, d : int, idx : int, q : RealVector.vector) : real =
    let
      val base = idx * d
      fun loop (r, acc) =
        if r >= d then acc
        else
          let val diff = RealVector.sub (q, r) - RealVector.sub (coords, base + r)
          in loop (r + 1, acc + diff * diff) end
    in
      loop (0, 0.0)
    end

  fun buildKdTreeFromFlat (n : int, d : int, flat : RealVector.vector) : kdtree =
    let
      val idxArr = Array.tabulate (n, fn i => i)
      val leafSize = 8
      fun build (lo : int, hi : int) : kd_node =
        let val count = hi - lo
        in
          if count <= leafSize then
            KdLeaf (Vector.tabulate (count, fn k => Array.sub (idxArr, lo + k)))
          else
            let
              (* Pick axis of widest spread. *)
              fun pickAxis (r, bestAxis, bestSpread) =
                if r >= d then bestAxis
                else
                  let
                    val firstV = RealVector.sub (flat, Array.sub (idxArr, lo) * d + r)
                    fun scan (k, mn, mx) =
                      if k >= hi then mx - mn
                      else
                        let val v = RealVector.sub (flat, Array.sub (idxArr, k) * d + r)
                        in scan (k + 1, Real.min (mn, v), Real.max (mx, v)) end
                    val sp = scan (lo + 1, firstV, firstV)
                  in
                    if sp > bestSpread then pickAxis (r + 1, r, sp)
                    else pickAxis (r + 1, bestAxis, bestSpread)
                  end
              val axis = pickAxis (0, 0, ~1.0)
              (* Sort slice [lo, hi) along chosen axis and split at median. *)
              val subArr = Array.tabulate (count, fn k => Array.sub (idxArr, lo + k))
              val () = ArraySort.sort (fn (i, j) =>
                Real.compare (RealVector.sub (flat, i * d + axis),
                              RealVector.sub (flat, j * d + axis))) subArr
              fun copyBack k =
                if k >= count then ()
                else (Array.update (idxArr, lo + k, Array.sub (subArr, k)); copyBack (k + 1))
              val () = copyBack 0
              val mid = lo + count div 2
              val splitVal = RealVector.sub (flat, Array.sub (idxArr, mid) * d + axis)
            in
              KdBranch {
                axis = axis,
                split = splitVal,
                left = build (lo, mid),
                right = build (mid, hi)
              }
            end
        end
    in
      {dim = d, n = n, coords = flat, root = build (0, n)}
    end

  fun buildKdTree {points : Tensor.f64, limits : InterpLimits.t option} : kdtree =
    let
      val lim = resolveLimits limits
      val (n, d, flat) = validatePointsMatrix ("InterpScattered.buildKdTree", points, lim)
    in
      buildKdTreeFromFlat (n, d, flat)
    end

  fun knn (tree : kdtree, query : RealVector.vector, kReq : int) : (int * real) vector =
    let
      val d = #dim tree
      val () =
        if RealVector.length query <> d then
          InterpError.fail (InterpError.InvalidInput, "InterpScattered.knn: query dimension mismatch")
        else if not (RealVector.all Real.isFinite query) then
          InterpError.fail (InterpError.NonFiniteInput, "InterpScattered.knn: non-finite query coordinate")
        else if kReq < 0 then
          InterpError.fail (InterpError.InvalidConfig, "InterpScattered.knn: k must be non-negative")
        else ()
      val k = Int.min (kReq, #n tree)
    in
      if k = 0 then Vector.fromList []
      else
        let
          val coords = #coords tree
          (* Keep ascending sorted buffer of up to k best (idx, distSq) pairs; small k makes insertion O(k) fast. *)
          val bestIdx = Array.array (k, ~1)
          val bestDist = RealArray.array (k, Real.posInf)
          val countRef = ref 0
          fun worstDist () =
            if !countRef < k then Real.posInf else RealArray.sub (bestDist, k - 1)
          fun insertCand (idx : int, dist2 : real) : unit =
            let
              val cnt = !countRef
              fun lessCand (i1, d1, i2, d2) =
                d1 < d2 orelse (Real.== (d1, d2) andalso i1 < i2)
            in
              if cnt = k andalso not (lessCand (idx, dist2, Array.sub (bestIdx, k - 1), RealArray.sub (bestDist, k - 1))) then
                ()
              else
                let
                  val newCnt = if cnt < k then cnt + 1 else k
                  val () = countRef := newCnt
                  fun shift pos =
                    if pos <= 0 then
                      (Array.update (bestIdx, 0, idx); RealArray.update (bestDist, 0, dist2))
                    else
                      let
                        val pi = Array.sub (bestIdx, pos - 1)
                        val pd = RealArray.sub (bestDist, pos - 1)
                      in
                        if lessCand (idx, dist2, pi, pd) then
                          (Array.update (bestIdx, pos, pi);
                           RealArray.update (bestDist, pos, pd);
                           shift (pos - 1))
                        else
                          (Array.update (bestIdx, pos, idx);
                           RealArray.update (bestDist, pos, dist2))
                      end
                in
                  shift (newCnt - 1)
                end
            end
          fun visit node =
            case node of
              KdLeaf idxs =>
                Vector.app (fn idx => insertCand (idx, sqDistIdx (coords, d, idx, query))) idxs
            | KdBranch {axis, split, left, right} =>
                let
                  val diff = RealVector.sub (query, axis) - split
                  val (nearN, farN) = if diff <= 0.0 then (left, right) else (right, left)
                in
                  visit nearN;
                  if diff * diff <= worstDist () then visit farN else ()
                end
          val () = visit (#root tree)
          val finalCnt = !countRef
        in
          Vector.tabulate (finalCnt, fn i => (Array.sub (bestIdx, i), RealArray.sub (bestDist, i)))
        end
    end

  fun radiusSearch (tree : kdtree, query : RealVector.vector, radius : real) : (int * real) vector =
    let
      val d = #dim tree
      val () =
        if RealVector.length query <> d then
          InterpError.fail (InterpError.InvalidInput, "InterpScattered.radiusSearch: query dimension mismatch")
        else if not (RealVector.all Real.isFinite query) then
          InterpError.fail (InterpError.NonFiniteInput, "InterpScattered.radiusSearch: non-finite query coordinate")
        else if not (Real.isFinite radius) then
          InterpError.fail (InterpError.NonFiniteInput, "InterpScattered.radiusSearch: non-finite radius")
        else if radius < 0.0 then
          InterpError.fail (InterpError.InvalidConfig, "InterpScattered.radiusSearch: radius must be non-negative")
        else ()
      val r2 = radius * radius
      val coords = #coords tree
      val hits = ref ([] : (int * real) list)
      fun visit node =
        case node of
          KdLeaf idxs =>
            Vector.app (fn idx =>
              let val d2 = sqDistIdx (coords, d, idx, query)
              in if d2 <= r2 then hits := (idx, d2) :: !hits else () end) idxs
        | KdBranch {axis, split, left, right} =>
            let
              val diff = RealVector.sub (query, axis) - split
              val (nearN, farN) = if diff <= 0.0 then (left, right) else (right, left)
            in
              visit nearN;
              if diff * diff <= r2 then visit farN else ()
            end
      val () = visit (#root tree)
      val arr = Array.fromList (!hits)
      val () = ArraySort.sort (fn ((i1, d1), (i2, d2)) =>
        case Real.compare (d1, d2) of
          EQUAL => Int.compare (i1, i2)
        | ord => ord) arr
    in
      Array.vector arr
    end

  fun computeBBoxScale (coords : RealVector.vector, n : int, d : int) : real =
    let
      fun axisSpan r =
        let
          val x0 = RealVector.sub (coords, r)
          fun scan (i, mn, mx) =
            if i >= n then mx - mn
            else
              let val v = RealVector.sub (coords, i * d + r)
              in scan (i + 1, Real.min (mn, v), Real.max (mx, v)) end
        in
          scan (1, x0, x0)
        end
      fun maxSpan (r, m) = if r >= d then m else maxSpan (r + 1, Real.max (m, axisSpan r))
      val s = maxSpan (0, 0.0)
    in
      if s > 0.0 then s else 1.0
    end

  fun checkNoDuplicateSites (whereName : string, tree : kdtree, scale : real) : unit =
    let
      val n = #n tree
      val d = #dim tree
      val coords = #coords tree
      val eps2 = (1.0e~13 * scale) * (1.0e~13 * scale)
      fun loop i =
        if i >= n then ()
        else
          let
            val pt = RealVector.tabulate (d, fn r => RealVector.sub (coords, i * d + r))
            val nbrs = knn (tree, pt, 2)
          in
            if Vector.length nbrs >= 2 andalso #2 (Vector.sub (nbrs, 1)) <= eps2 then
              InterpError.fail (InterpError.DuplicateNodes, whereName ^ ": duplicate scattered site detected")
            else loop (i + 1)
          end
    in
      if n >= 2 then loop 0 else ()
    end

  (* ---- Internal Representations for All Scattered Methods ---- *)

  datatype taylor_mono =
      Mono1 of int
    | Mono2 of int * int
    | Mono3 of int * int * int

  type ct_subtri = {
    p0 : real * real, p1 : real * real, p2 : real * real,
    (* 10 cubic Bernstein control points (b300, b210, b201, b120, b111, b102, b030, b021, b012, b003) *)
    b300 : real, b210 : real, b201 : real,
    b120 : real, b111 : real, b102 : real,
    b030 : real, b021 : real, b012 : real, b003 : real,
    (* Exact barycentric gradients: grad(mu_k) = (gx_k, gy_k) *)
    g0 : real * real, g1 : real * real, g2 : real * real
  }

  type ct_macro = {
    v0 : real * real, v1 : real * real, v2 : real * real,
    minX : real, minY : real, maxX : real, maxY : real,
    invArea2 : real,
    sub0 : ct_subtri, (* opposite v0: (centroid, v1, v2) *)
    sub1 : ct_subtri, (* opposite v1: (centroid, v2, v0) *)
    sub2 : ct_subtri  (* opposite v2: (centroid, v0, v1) *)
  }

  type tri2d_rec = {
    x0 : real, y0 : real, f0 : real,
    x1 : real, y1 : real, f1 : real,
    x2 : real, y2 : real, f2 : real,
    minX : real, minY : real, maxX : real, maxY : real,
    invDet : real,
    gx : real, gy : real
  }

  type tet3d_rec = {
    p0 : real * real * real, f0 : real,
    e1 : real * real * real, df1 : real,
    e2 : real * real * real, df2 : real,
    e3 : real * real * real, df3 : real,
    minX : real, minY : real, minZ : real,
    maxX : real, maxY : real, maxZ : real,
    invDet : real,
    gx : real, gy : real, gz : real
  }

  type voronoi_cell_rec = {
    px : real, py : real, f : real,
    verts : (real * real) vector,
    minX : real, minY : real, maxX : real, maxY : real
  }

  datatype engine =
      EngShepard of {
        tree : kdtree,
        values : RealVector.vector,
        monos : taylor_mono vector,
        nodalCoeffs : RealVector.vector, (* flat n * nMono *)
        rw : RealVector.vector,
        maxRw : real,
        nw : int
      }
    | EngRbf of {
        dim : int,
        n : int,
        coords : RealVector.vector,
        kernel : rbf_kernel,
        weights : RealVector.vector,
        polyExps : int vector vector,
        polyCoeffs : RealVector.vector,
        center : RealVector.vector,
        invScale : real
      }
    | EngDelaunay2d of {
        n : int,
        tris : tri2d_rec vector,
        fillValue : real
      }
    | EngDelaunay3d of {
        n : int,
        tets : tet3d_rec vector,
        fillValue : real
      }
    | EngCloughTocher2d of {
        n : int,
        macros : ct_macro vector,
        fillValue : real
      }
    | EngNaturalNeighbor2d of {
        tree : kdtree,
        scale : real,
        tris : tri2d_rec vector,
        cells : voronoi_cell_rec vector,
        fillValue : real
      }

  type t = {
    dim : int,
    n : int,
    methodTag : string,
    eng : engine
  }

  (* ---- Renka Modified Quadratic / Cubic Shepard ---- *)

  fun buildTaylorMonos (d : int, order : shepard_order) : taylor_mono vector =
    let
      val deg1 = List.tabulate (d, Mono1)
      val deg2 =
        let
          fun outer (i, acc) =
            if i >= d then List.rev acc
            else
              let
                fun inner (j, a) =
                  if j >= d then a else inner (j + 1, Mono2 (i, j) :: a)
              in
                outer (i + 1, inner (i, acc))
              end
        in outer (0, []) end
      val deg3 =
        case order of
          ShepardQuadratic => []
        | ShepardCubic =>
            let
              fun l1 (i, a1) =
                if i >= d then List.rev a1
                else
                  let
                    fun l2 (j, a2) =
                      if j >= d then a2
                      else
                        let
                          fun l3 (l, a3) =
                            if l >= d then a3 else l3 (l + 1, Mono3 (i, j, l) :: a3)
                        in l2 (j + 1, l3 (j, a2)) end
                  in l1 (i + 1, l2 (i, a1)) end
            in l1 (0, []) end
    in
      Vector.fromList (deg1 @ deg2 @ deg3)
    end

  fun evalMono (m : taylor_mono, dx : RealVector.vector) : real =
    case m of
      Mono1 i => RealVector.sub (dx, i)
    | Mono2 (i, j) => RealVector.sub (dx, i) * RealVector.sub (dx, j)
    | Mono3 (i, j, l) => RealVector.sub (dx, i) * RealVector.sub (dx, j) * RealVector.sub (dx, l)

  fun evalNodalPolyAndGrad (monos : taylor_mono vector, coeffs : RealVector.vector,
                            coeffOff : int, fVal : real, dx : RealVector.vector)
      : real * RealVector.vector =
    let
      val d = RealVector.length dx
      val nMono = Vector.length monos
      val gArr = RealArray.array (d, 0.0)
      fun loop (m, qAcc) =
        if m >= nMono then qAcc
        else
          let
            val c = RealVector.sub (coeffs, coeffOff + m)
          in
            case Vector.sub (monos, m) of
              Mono1 i =>
                let val xi = RealVector.sub (dx, i)
                in
                  RealArray.update (gArr, i, RealArray.sub (gArr, i) + c);
                  loop (m + 1, qAcc + c * xi)
                end
            | Mono2 (i, j) =>
                let
                  val xi = RealVector.sub (dx, i)
                  val xj = RealVector.sub (dx, j)
                in
                  RealArray.update (gArr, i, RealArray.sub (gArr, i) + c * xj);
                  RealArray.update (gArr, j, RealArray.sub (gArr, j) + c * xi);
                  loop (m + 1, qAcc + c * xi * xj)
                end
            | Mono3 (i, j, l) =>
                let
                  val xi = RealVector.sub (dx, i)
                  val xj = RealVector.sub (dx, j)
                  val xl = RealVector.sub (dx, l)
                in
                  RealArray.update (gArr, i, RealArray.sub (gArr, i) + c * xj * xl);
                  RealArray.update (gArr, j, RealArray.sub (gArr, j) + c * xi * xl);
                  RealArray.update (gArr, l, RealArray.sub (gArr, l) + c * xi * xj);
                  loop (m + 1, qAcc + c * xi * xj * xl)
                end
          end
      val qVal = loop (0, fVal)
    in
      (qVal, RealArray.vector gArr)
    end

  fun shepard {points : Tensor.f64, values : RealVector.vector, order : shepard_order,
               nq : int option, nw : int option, limits : InterpLimits.t option} : t =
    let
      val lim = resolveLimits limits
      val (n, d, flat) = validatePointsMatrix ("InterpScattered.shepard", points, lim)
      val () = validateValues ("InterpScattered.shepard", n, values)
      val monos = buildTaylorMonos (d, order)
      val nMono = Vector.length monos
      val () =
        if n < nMono + 1 then
          InterpError.fail (InterpError.InsufficientData,
            "InterpScattered.shepard: need at least " ^ Int.toString (nMono + 1) ^ " sites for local polynomial fit")
        else ()
      val tree = buildKdTreeFromFlat (n, d, flat)
      val scale = computeBBoxScale (flat, n, d)
      val () = checkNoDuplicateSites ("InterpScattered.shepard", tree, scale)
      val defaultNq =
        case (d, order) of
          (2, ShepardQuadratic) => Int.min (n - 1, 13)
        | (2, ShepardCubic) => Int.min (n - 1, 18)
        | (3, ShepardQuadratic) => Int.min (n - 1, 17)
        | _ => Int.min (n - 1, Int.max (nMono + 2, 2 * nMono))
      val defaultNw =
        case d of
          2 => Int.min (n - 1, 19)
        | 3 => Int.min (n - 1, 32)
        | _ => Int.min (n - 1, Int.max (nMono + 4, 2 * d + 5))
      val effNq = Option.getOpt (nq, defaultNq)
      val effNw = Option.getOpt (nw, defaultNw)
      val () =
        if effNq < nMono orelse effNq > n - 1 then
          InterpError.fail (InterpError.InvalidConfig,
            "InterpScattered.shepard: nq must satisfy " ^ Int.toString nMono ^ " <= nq <= n - 1")
        else if effNw < 1 orelse effNw > n - 1 then
          InterpError.fail (InterpError.InvalidConfig, "InterpScattered.shepard: nw must satisfy 1 <= nw <= n - 1")
        else ()
      val maxKQuery = Int.min (n, Int.max (effNq, effNw) + 2)
      val coeffsArr = RealArray.array (n * nMono, 0.0)
      val rwArr = RealArray.array (n, 0.0)
      val maxRwRef = ref 0.0

      fun fitSite k =
        if k >= n then ()
        else
          let
            val xk = RealVector.tabulate (d, fn r => RealVector.sub (flat, k * d + r))
            val fk = RealVector.sub (values, k)
            val allNbrs = knn (tree, xk, maxKQuery)
            (* Exclude self k. *)
            val nbrList =
              Vector.foldr (fn ((idx, d2), acc) => if idx = k then acc else (idx, d2) :: acc) [] allNbrs
            val nbrVec = Vector.fromList nbrList
            val nNbr = Vector.length nbrVec
            val rq =
              if effNq < nNbr then
                let val dNext = Math.sqrt (#2 (Vector.sub (nbrVec, effNq)))
                    val dPrev = Math.sqrt (#2 (Vector.sub (nbrVec, effNq - 1)))
                in if dNext > dPrev * 1.0001 then dNext else dPrev * 1.05 end
              else
                Math.sqrt (#2 (Vector.sub (nbrVec, effNq - 1))) * 1.05
            val rwk =
              if effNw < nNbr then
                let val dNext = Math.sqrt (#2 (Vector.sub (nbrVec, effNw)))
                    val dPrev = Math.sqrt (#2 (Vector.sub (nbrVec, effNw - 1)))
                in if dNext > dPrev * 1.0001 then dNext else dPrev * 1.05 end
              else
                Math.sqrt (#2 (Vector.sub (nbrVec, effNw - 1))) * 1.05
            val () = RealArray.update (rwArr, k, rwk)
            val () = if rwk > !maxRwRef then maxRwRef := rwk else ()

            (* Assemble weighted local LS system A [effNq, nMono], b [effNq]. *)
            val aArr = RealArray.array (effNq * nMono, 0.0)
            val bArr = RealArray.array (effNq, 0.0)
            fun fillRow j =
              if j >= effNq then ()
              else
                let
                  val (jIdx, d2) = Vector.sub (nbrVec, j)
                  val r = Math.sqrt d2
                  val w = Real.max (1.0e~12, (rq - r) / (rq * r))
                  val dx = RealVector.tabulate (d, fn axis =>
                    RealVector.sub (flat, jIdx * d + axis) - RealVector.sub (xk, axis))
                  fun fillCol m =
                    if m >= nMono then ()
                    else
                      (RealArray.update (aArr, j * nMono + m, w * evalMono (Vector.sub (monos, m), dx));
                       fillCol (m + 1))
                in
                  fillCol 0;
                  RealArray.update (bArr, j, w * (RealVector.sub (values, jIdx) - fk));
                  fillRow (j + 1)
                end
            val () = fillRow 0
            val aT = Tensor.fromRealVector ([effNq, nMono], RealArray.vector aArr)
            val bT = Tensor.fromRealVector ([effNq], RealArray.vector bArr)
            val {solution, ...} =
              Lapack.lstsq {rcond = SOME 1.0e~12} (aT, bT)
              handle TensorError.Error _ =>
                       InterpError.fail (InterpError.SingularSystem, "InterpScattered.shepard: local LS failed")
            val solVec = Tensor.toRealVector solution
            fun storeCol m =
              if m >= nMono then ()
              else (RealArray.update (coeffsArr, k * nMono + m, RealVector.sub (solVec, m)); storeCol (m + 1))
          in
            storeCol 0;
            fitSite (k + 1)
          end
      val () = fitSite 0
      val tag =
        case order of
          ShepardQuadratic => "shepard-quadratic"
        | ShepardCubic => "shepard-cubic"
    in
      {
        dim = d,
        n = n,
        methodTag = tag,
        eng = EngShepard {
          tree = tree,
          values = values,
          monos = monos,
          nodalCoeffs = RealArray.vector coeffsArr,
          rw = RealArray.vector rwArr,
          maxRw = !maxRwRef,
          nw = effNw
        }
      }
    end

  fun evalShepardWithGrad (eng, q : RealVector.vector) : real * RealVector.vector =
    let
      val {tree, values, monos, nodalCoeffs, rw, maxRw, nw} = eng
      val d = #dim tree
      val coords = #coords tree
      val nMono = Vector.length monos
      val cands = radiusSearch (tree, q, maxRw)
      (* Keep only sites k where r_k < rw_k. *)
      val activeList =
        Vector.foldr (fn ((k, d2), acc) =>
          let val rwk = RealVector.sub (rw, k)
          in if d2 < rwk * rwk then (k, Math.sqrt d2, rwk) :: acc else acc end) [] cands
      (* Fallback if query lies outside all nodal spheres: blend nw nearest sites with enlarged radius. *)
      val active =
        if not (List.null activeList) then activeList
        else
          let
            val kNear = Int.min (#n tree, nw + 1)
            val nbrs = knn (tree, q, kNear)
            val maxD = Math.sqrt (#2 (Vector.sub (nbrs, Vector.length nbrs - 1)))
            val rEff = if maxD > 0.0 then 1.05 * maxD else 1.0
          in
            Vector.foldr (fn ((k, d2), acc) => (k, Math.sqrt d2, rEff) :: acc) [] nbrs
          end
      (* Check exact hit on a site. *)
      fun findExact [] = NONE
        | findExact ((k, r, rwk) :: rest) =
            if r <= 1.0e~14 * Real.max (1.0, rwk) then SOME k else findExact rest
    in
      case findExact active of
        SOME k =>
          let
            val fk = RealVector.sub (values, k)
            val gradK = RealVector.tabulate (d, fn axis => RealVector.sub (nodalCoeffs, k * nMono + axis))
          in
            (fk, gradK)
          end
      | NONE =>
          let
            val sumNum = ref 0.0
            val sumDen = ref 0.0
            val gNum = RealArray.array (d, 0.0)
            val gDen = RealArray.array (d, 0.0)
            fun accum (k, r, rwk) =
              let
                val dx = RealVector.tabulate (d, fn axis =>
                  RealVector.sub (q, axis) - RealVector.sub (coords, k * d + axis))
                val u = (rwk - r) / (rwk * r)
                val wk = u * u
                val dwFactor = ~2.0 * (rwk - r) / (rwk * r * r * r * r)
                val (qk, gqk) = evalNodalPolyAndGrad (monos, nodalCoeffs, k * nMono, RealVector.sub (values, k), dx)
                fun updG axis =
                  if axis >= d then ()
                  else
                    let
                      val dwAxis = dwFactor * RealVector.sub (dx, axis)
                      val gqAxis = RealVector.sub (gqk, axis)
                    in
                      RealArray.update (gNum, axis, RealArray.sub (gNum, axis) + wk * gqAxis + qk * dwAxis);
                      RealArray.update (gDen, axis, RealArray.sub (gDen, axis) + dwAxis);
                      updG (axis + 1)
                    end
              in
                sumNum := !sumNum + wk * qk;
                sumDen := !sumDen + wk;
                updG 0
              end
            val () = List.app accum active
            val den = !sumDen
            val sVal = !sumNum / den
            val gradS = RealVector.tabulate (d, fn axis =>
              (RealArray.sub (gNum, axis) - sVal * RealArray.sub (gDen, axis)) / den)
          in
            (sVal, gradS)
          end
    end

  (* ---- Radial Basis Functions (`e01zm`) ---- *)

  fun rbfDefaultPolyDegree (kernel : rbf_kernel) : int =
    case kernel of
      ThinPlateSpline => 1
    | Multiquadric _ => 0
    | InverseMultiquadric _ => ~1
    | Gaussian _ => ~1
    | Polyharmonic m => m div 2
    | WendlandC2 _ => ~1
    | WendlandC4 _ => ~1

  fun validateRbfKernel (kernel : rbf_kernel) : unit =
    case kernel of
      ThinPlateSpline => ()
    | Multiquadric c =>
        if not (Real.isFinite c) orelse c <= 0.0 then
          InterpError.fail (InterpError.InvalidConfig, "InterpScattered.rbf: Multiquadric shape parameter must be positive")
        else ()
    | InverseMultiquadric c =>
        if not (Real.isFinite c) orelse c <= 0.0 then
          InterpError.fail (InterpError.InvalidConfig, "InterpScattered.rbf: InverseMultiquadric shape parameter must be positive")
        else ()
    | Gaussian c =>
        if not (Real.isFinite c) orelse c <= 0.0 then
          InterpError.fail (InterpError.InvalidConfig, "InterpScattered.rbf: Gaussian length scale must be positive")
        else ()
    | Polyharmonic m =>
        if m < 1 then
          InterpError.fail (InterpError.InvalidConfig, "InterpScattered.rbf: Polyharmonic exponent must be >= 1")
        else ()
    | WendlandC2 rho =>
        if not (Real.isFinite rho) orelse rho <= 0.0 then
          InterpError.fail (InterpError.InvalidConfig, "InterpScattered.rbf: WendlandC2 support radius must be positive")
        else ()
    | WendlandC4 rho =>
        if not (Real.isFinite rho) orelse rho <= 0.0 then
          InterpError.fail (InterpError.InvalidConfig, "InterpScattered.rbf: WendlandC4 support radius must be positive")
        else ()

  fun intPow (x : real, e : int) : real =
    let
      fun lp (b, k, acc) =
        if k <= 0 then acc
        else if k mod 2 = 1 then lp (b * b, k div 2, acc * b)
        else lp (b * b, k div 2, acc)
    in lp (x, e, 1.0) end

  (* Returns (phi(r), phi'(r) / r) for Euclidean distance r >= 0. *)
  fun evalKernelAndDerivDivR (kernel : rbf_kernel, r : real) : real * real =
    case kernel of
      ThinPlateSpline =>
        if r <= 0.0 then (0.0, 0.0)
        else let val lr = Math.ln r in (r * r * lr, 2.0 * lr + 1.0) end
    | Multiquadric c =>
        let val s = Math.sqrt (r * r + c * c)
        in (s, 1.0 / s) end
    | InverseMultiquadric c =>
        let val s2 = r * r + c * c
            val s = Math.sqrt s2
        in (1.0 / s, ~(1.0 / (s2 * s))) end
    | Gaussian c =>
        let val invC2 = 1.0 / (c * c)
            val e = Math.exp (~(r * r * invC2))
        in (e, ~2.0 * invC2 * e) end
    | Polyharmonic m =>
        if m mod 2 = 1 then
          if m = 1 then (r, if r > 0.0 then 1.0 / r else 0.0)
          else (intPow (r, m), Real.fromInt m * intPow (r, m - 2))
        else
          if r <= 0.0 then (0.0, 0.0)
          else
            let val lr = Math.ln r
                val rm2 = intPow (r, m - 2)
            in (rm2 * r * r * lr, rm2 * (Real.fromInt m * lr + 1.0)) end
    | WendlandC2 rho =>
        let val t = r / rho
        in
          if t >= 1.0 then (0.0, 0.0)
          else
            let
              val omt = 1.0 - t
              val omt3 = omt * omt * omt
            in
              (omt3 * omt * (4.0 * t + 1.0), ~(20.0 / (rho * rho)) * omt3)
            end
        end
    | WendlandC4 rho =>
        let val t = r / rho
        in
          if t >= 1.0 then (0.0, 0.0)
          else
            let
              val omt = 1.0 - t
              val omt2 = omt * omt
              val omt5 = omt2 * omt2 * omt
            in
              ((omt5 * omt * (35.0 * t * t + 18.0 * t + 3.0)) / 3.0,
               ~((56.0 / (3.0 * rho * rho)) * omt5 * (5.0 * t + 1.0)))
            end
        end

  (* Generate all d-dimensional exponent tuples with total degree <= maxDeg. *)
  fun generateMultiIndices (d : int, maxDeg : int) : int vector vector =
    if maxDeg < 0 then Vector.fromList []
    else
      let
        fun gen (axis : int, remDeg : int, revPrefix : int list) : int vector list =
          if axis = d - 1 then
            [Vector.fromList (List.rev (remDeg :: revPrefix))]
          else
            let
              fun loop e =
                if e > remDeg then []
                else gen (axis + 1, remDeg - e, e :: revPrefix) @ loop (e + 1)
            in loop 0 end
        fun allDegs (deg, acc) =
          if deg > maxDeg then Vector.fromList acc
          else allDegs (deg + 1, acc @ gen (0, deg, []))
      in
        allDegs (0, [])
      end

  fun evalMultiIndex (exps : int vector, u : RealVector.vector) : real =
    let
      val d = Vector.length exps
      fun loop (r, acc) =
        if r >= d then acc
        else
          let val e = Vector.sub (exps, r)
          in if e = 0 then loop (r + 1, acc) else loop (r + 1, acc * intPow (RealVector.sub (u, r), e)) end
    in
      loop (0, 1.0)
    end

  fun rbf {points : Tensor.f64, values : RealVector.vector, kernel : rbf_kernel,
           polyDegree : int option, smoothing : real, limits : InterpLimits.t option} : t =
    let
      val lim = resolveLimits limits
      val (n, d, flat) = validatePointsMatrix ("InterpScattered.rbf", points, lim)
      val () = validateValues ("InterpScattered.rbf", n, values)
      val () = validateRbfKernel kernel
      val () =
        if not (Real.isFinite smoothing) then
          InterpError.fail (InterpError.NonFiniteInput, "InterpScattered.rbf: non-finite smoothing parameter")
        else if smoothing < 0.0 then
          InterpError.fail (InterpError.InvalidConfig, "InterpScattered.rbf: smoothing must be non-negative")
        else ()
      val pDeg = Option.getOpt (polyDegree, rbfDefaultPolyDegree kernel)
      val () =
        if pDeg < ~1 then
          InterpError.fail (InterpError.InvalidConfig, "InterpScattered.rbf: polyDegree must be >= ~1")
        else if pDeg > #maxDegree lim then
          InterpError.fail (InterpError.LimitExceeded, "InterpScattered.rbf: polyDegree exceeds maxDegree")
        else ()
      val tree = buildKdTreeFromFlat (n, d, flat)
      val scale = computeBBoxScale (flat, n, d)
      val () =
        if Real.== (smoothing, 0.0) then checkNoDuplicateSites ("InterpScattered.rbf", tree, scale)
        else ()
      val polyExps = generateMultiIndices (d, pDeg)
      val nPoly = Vector.length polyExps
      val () =
        if n < nPoly then
          InterpError.fail (InterpError.InsufficientData,
            "InterpScattered.rbf: require at least " ^ Int.toString nPoly ^ " sites for polynomial degree " ^ Int.toString pDeg)
        else ()
      val sysN = n + nPoly
      val totalCells = IntInf.* (IntInf.fromInt sysN, IntInf.fromInt sysN)
      val () =
        if IntInf.> (totalCells, #maxCells lim) then
          InterpError.fail (InterpError.LimitExceeded, "InterpScattered.rbf: dense RBF matrix exceeds maxCells")
        else ()

      (* Compute center and scale for polynomial basis conditioning. *)
      val center = RealVector.tabulate (d, fn r =>
        let
          fun sumR (i, acc) = if i >= n then acc else sumR (i + 1, acc + RealVector.sub (flat, i * d + r))
        in sumR (0, 0.0) / Real.fromInt n end)
      val invScale = 1.0 / scale

      val matArr = RealArray.array (sysN * sysN, 0.0)
      val rhsArr = RealArray.array (sysN, 0.0)
      fun fillKernelBlock i =
        if i >= n then ()
        else
          let
            val () = RealArray.update (rhsArr, i, RealVector.sub (values, i))
            val (phi0, _) = evalKernelAndDerivDivR (kernel, 0.0)
            val () = RealArray.update (matArr, i * sysN + i, phi0 + smoothing)
            fun inner j =
              if j >= i then ()
              else
                let
                  fun sqD (r, acc) =
                    if r >= d then acc
                    else
                      let val diff = RealVector.sub (flat, i * d + r) - RealVector.sub (flat, j * d + r)
                      in sqD (r + 1, acc + diff * diff) end
                  val dist = Math.sqrt (sqD (0, 0.0))
                  val (v, _) = evalKernelAndDerivDivR (kernel, dist)
                in
                  RealArray.update (matArr, i * sysN + j, v);
                  RealArray.update (matArr, j * sysN + i, v);
                  inner (j + 1)
                end
          in
            inner 0;
            fillKernelBlock (i + 1)
          end
      val () = fillKernelBlock 0

      fun fillPolyBlock i =
        if i >= n then ()
        else
          let
            val ui = RealVector.tabulate (d, fn r =>
              (RealVector.sub (flat, i * d + r) - RealVector.sub (center, r)) * invScale)
            fun fillCol m =
              if m >= nPoly then ()
              else
                let val pv = evalMultiIndex (Vector.sub (polyExps, m), ui)
                in
                  RealArray.update (matArr, i * sysN + (n + m), pv);
                  RealArray.update (matArr, (n + m) * sysN + i, pv);
                  fillCol (m + 1)
                end
          in
            fillCol 0;
            fillPolyBlock (i + 1)
          end
      val () = if nPoly > 0 then fillPolyBlock 0 else ()

      val aT = Tensor.fromRealVector ([sysN, sysN], RealArray.vector matArr)
      val bT = Tensor.fromRealVector ([sysN], RealArray.vector rhsArr)
      (* Solve symmetric indefinite saddle-point system via Bunch-Kaufman Lapack.ldlt. *)
      val solVec =
        let
          val {l, d, perm} = Lapack.ldlt {uplo = Lapack.Lower} aT
          val pIdx = Vector.tabulate (sysN, fn i => Int64.toInt (Tensor.get (perm, [i])))
          val bp = Tensor.fromRealVector ([sysN],
            RealVector.tabulate (sysN, fn i => RealArray.sub (rhsArr, Vector.sub (pIdx, i))))
          val y = Tensor.toRealVector (Lapack.solveTriangular
            {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = true} (l, bp))
          val maxD =
            let
              fun lp (i, mx) =
                if i >= sysN then mx
                else
                  let
                    val d0 = Real.abs (Tensor.get (d, [i, i]))
                    val d1 = if i + 1 < sysN then Real.abs (Tensor.get (d, [i + 1, i])) else 0.0
                  in lp (i + 1, Real.max (mx, Real.max (d0, d1))) end
            in lp (0, 0.0) end
          val () =
            if maxD <= 0.0 orelse not (Real.isFinite maxD) then
              InterpError.fail (InterpError.SingularSystem, "InterpScattered.rbf: zero Bunch-Kaufman factor")
            else ()
          val zArr = RealArray.array (sysN, 0.0)
          fun solveD i =
            if i >= sysN then ()
            else if i + 1 < sysN andalso Real.abs (Tensor.get (d, [i + 1, i])) > 0.0 then
              let
                val a00 = Tensor.get (d, [i, i])
                val a10 = Tensor.get (d, [i + 1, i])
                val a11 = Tensor.get (d, [i + 1, i + 1])
                val det = a00 * a11 - a10 * a10
                val yi = RealVector.sub (y, i)
                val yi1 = RealVector.sub (y, i + 1)
              in
                if Real.abs det <= 1.0e~26 * maxD * maxD then
                  InterpError.fail (InterpError.SingularSystem, "InterpScattered.rbf: singular 2x2 pivot in ldlt")
                else
                  (RealArray.update (zArr, i, (a11 * yi - a10 * yi1) / det);
                   RealArray.update (zArr, i + 1, (~a10 * yi + a00 * yi1) / det);
                   solveD (i + 2))
              end
            else
              let val dii = Tensor.get (d, [i, i])
              in
                if Real.abs dii <= 1.0e~13 * maxD then
                  InterpError.fail (InterpError.SingularSystem, "InterpScattered.rbf: singular 1x1 pivot in ldlt")
                else
                  (RealArray.update (zArr, i, RealVector.sub (y, i) / dii);
                   solveD (i + 1))
              end
          val () = solveD 0
          val w = Tensor.toRealVector (Lapack.solveTriangular
            {uplo = Lapack.Lower, trans = Blas.Trans, unitDiag = true}
            (l, Tensor.fromRealVector ([sysN], RealArray.vector zArr)))
          val xArr = RealArray.array (sysN, 0.0)
          fun unperm i =
            if i >= sysN then ()
            else (RealArray.update (xArr, Vector.sub (pIdx, i), RealVector.sub (w, i)); unperm (i + 1))
          val () = unperm 0
        in
          RealArray.vector xArr
        end
        handle TensorError.Error _ =>
                 InterpError.fail (InterpError.SingularSystem, "InterpScattered.rbf: singular RBF saddle-point system")
      val () =
        if not (RealVector.all Real.isFinite solVec) then
          InterpError.fail (InterpError.SingularSystem, "InterpScattered.rbf: non-finite RBF solution")
        else ()
      val rbfW = RealVector.tabulate (n, fn i => RealVector.sub (solVec, i))
      val polyC = RealVector.tabulate (nPoly, fn m => RealVector.sub (solVec, n + m))
    in
      {
        dim = d,
        n = n,
        methodTag = "rbf",
        eng = EngRbf {
          dim = d,
          n = n,
          coords = flat,
          kernel = kernel,
          weights = rbfW,
          polyExps = polyExps,
          polyCoeffs = polyC,
          center = center,
          invScale = invScale
        }
      }
    end

  fun evalRbfWithGrad (eng, q : RealVector.vector) : real * RealVector.vector =
    let
      val {dim = d, n, coords, kernel, weights, polyExps, polyCoeffs, center, invScale} = eng
      val gArr = RealArray.array (d, 0.0)
      fun sumRbf (i, acc) =
        if i >= n then acc
        else
          let
            val base = i * d
            fun sqD (r, s) =
              if r >= d then s
              else
                let val diff = RealVector.sub (q, r) - RealVector.sub (coords, base + r)
                in sqD (r + 1, s + diff * diff) end
            val r = Math.sqrt (sqD (0, 0.0))
            val (phi, dPhiDivR) = evalKernelAndDerivDivR (kernel, r)
            val wi = RealVector.sub (weights, i)
            val wf = wi * dPhiDivR
            fun updG ax =
              if ax >= d then ()
              else
                (RealArray.update (gArr, ax,
                   RealArray.sub (gArr, ax) + wf * (RealVector.sub (q, ax) - RealVector.sub (coords, base + ax)));
                 updG (ax + 1))
          in
            updG 0;
            sumRbf (i + 1, acc + wi * phi)
          end
      val vRbf = sumRbf (0, 0.0)
      val nPoly = Vector.length polyExps
      val vPoly =
        if nPoly = 0 then 0.0
        else
          let
            val u = RealVector.tabulate (d, fn r => (RealVector.sub (q, r) - RealVector.sub (center, r)) * invScale)
            fun sumP (m, acc) =
              if m >= nPoly then acc
              else
                let
                  val exps = Vector.sub (polyExps, m)
                  val cm = RealVector.sub (polyCoeffs, m)
                  val mv = evalMultiIndex (exps, u)
                  fun updAxis ax =
                    if ax >= d then ()
                    else
                      let val ea = Vector.sub (exps, ax)
                      in
                        if ea = 0 then updAxis (ax + 1)
                        else
                          let
                            fun prodOther (r, p) =
                              if r >= d then p
                              else if r = ax then prodOther (r + 1, p * intPow (RealVector.sub (u, r), ea - 1))
                              else
                                let val er = Vector.sub (exps, r)
                                in if er = 0 then prodOther (r + 1, p) else prodOther (r + 1, p * intPow (RealVector.sub (u, r), er)) end
                            val dm = cm * Real.fromInt ea * prodOther (0, 1.0) * invScale
                          in
                            RealArray.update (gArr, ax, RealArray.sub (gArr, ax) + dm);
                            updAxis (ax + 1)
                          end
                      end
                in
                  updAxis 0;
                  sumP (m + 1, acc + cm * mv)
                end
          in
            sumP (0, 0.0)
          end
    in
      (vRbf + vPoly, RealArray.vector gArr)
    end

  (* ---- 2D & 3D Delaunay Triangulation Helpers ---- *)

  fun buildDelaunay2dTriangles (whereName : string, flat : RealVector.vector,
                                values : RealVector.vector, n : int, tree : kdtree)
      : Geom2d.point vector * RealVector.vector * (int * int * int) vector * tri2d_rec vector =
    let
      val pts2 = Vector.tabulate (n, fn i =>
        Geom2d.pt (RealVector.sub (flat, 2 * i), RealVector.sub (flat, 2 * i + 1)))
      val {points = delPts, triangles = rawTris, ...} = Geom2dMesh.delaunay pts2
      val nTris = Vector.length rawTris
      val () =
        if nTris = 0 then
          InterpError.fail (InterpError.SingularSystem, whereName ^ ": degenerate or collinear 2D sites")
        else ()
      val nDel = Vector.length delPts
      val delVals = RealVector.tabulate (nDel, fn i =>
        let
          val p = Vector.sub (delPts, i)
          val nbrs = knn (tree, RealVector.fromList [#x p, #y p], 1)
        in
          RealVector.sub (values, #1 (Vector.sub (nbrs, 0)))
        end)
      fun makeTri (i0, i1, i2) =
        let
          val p0 = Vector.sub (delPts, i0)
          val p1 = Vector.sub (delPts, i1)
          val p2 = Vector.sub (delPts, i2)
          val area2 = Geom2dMesh.orient2d (p0, p1, p2)
          val (a0, a1, a2, f0, f1, f2, det) =
            if area2 >= 0.0 then
              (p0, p1, p2, RealVector.sub (delVals, i0), RealVector.sub (delVals, i1), RealVector.sub (delVals, i2), area2)
            else
              (p0, p2, p1, RealVector.sub (delVals, i0), RealVector.sub (delVals, i2), RealVector.sub (delVals, i1), ~area2)
          val invD = if det > 0.0 then 1.0 / det else 0.0
          val gx = ((#y a1 - #y a2) * f0 + (#y a2 - #y a0) * f1 + (#y a0 - #y a1) * f2) * invD
          val gy = ((#x a2 - #x a1) * f0 + (#x a0 - #x a2) * f1 + (#x a1 - #x a0) * f2) * invD
        in
          {
            x0 = #x a0, y0 = #y a0, f0 = f0,
            x1 = #x a1, y1 = #y a1, f1 = f1,
            x2 = #x a2, y2 = #y a2, f2 = f2,
            minX = Real.min (#x a0, Real.min (#x a1, #x a2)),
            minY = Real.min (#y a0, Real.min (#y a1, #y a2)),
            maxX = Real.max (#x a0, Real.max (#x a1, #x a2)),
            maxY = Real.max (#y a0, Real.max (#y a1, #y a2)),
            invDet = invD,
            gx = gx,
            gy = gy
          }
        end
      val triRecs = Vector.tabulate (nTris, fn t => makeTri (Vector.sub (rawTris, t)))
    in
      (delPts, delVals, rawTris, triRecs)
    end

  fun findTri2d (tris : tri2d_rec vector, x : real, y : real) : (tri2d_rec * real * real * real) option =
    let
      val nT = Vector.length tris
      val tol = ~1.0e~10
      val pad = 1.0e~10
      fun loop i =
        if i >= nT then NONE
        else
          let val tr = Vector.sub (tris, i)
          in
            if x < #minX tr - pad orelse x > #maxX tr + pad
               orelse y < #minY tr - pad orelse y > #maxY tr + pad
               orelse Real.== (#invDet tr, 0.0) then
              loop (i + 1)
            else
              let
                val l0 = ((#y1 tr - #y2 tr) * (x - #x2 tr) + (#x2 tr - #x1 tr) * (y - #y2 tr)) * #invDet tr
                val l1 = ((#y2 tr - #y0 tr) * (x - #x2 tr) + (#x0 tr - #x2 tr) * (y - #y2 tr)) * #invDet tr
                val l2 = 1.0 - l0 - l1
              in
                if l0 >= tol andalso l1 >= tol andalso l2 >= tol then
                  SOME (tr, l0, l1, l2)
                else loop (i + 1)
              end
          end
    in
      loop 0
    end

  fun det3 ((a1, a2, a3), (b1, b2, b3), (c1, c2, c3)) : real =
    a1 * (b2 * c3 - b3 * c2) - a2 * (b1 * c3 - b3 * c1) + a3 * (b1 * c2 - b2 * c1)

  fun delaunayLinear {points : Tensor.f64, values : RealVector.vector,
                      fillValue : real option, limits : InterpLimits.t option} : t =
    let
      val lim = resolveLimits limits
      val (n, d, flat) = validatePointsMatrix ("InterpScattered.delaunayLinear", points, lim)
      val () = validateValues ("InterpScattered.delaunayLinear", n, values)
      val fillV = Option.getOpt (fillValue, nanVal)
      val tree = buildKdTreeFromFlat (n, d, flat)
      val scale = computeBBoxScale (flat, n, d)
      val () = checkNoDuplicateSites ("InterpScattered.delaunayLinear", tree, scale)
    in
      if d = 2 then
        let
          val () =
            if n < 3 then
              InterpError.fail (InterpError.InsufficientData, "InterpScattered.delaunayLinear: 2D requires >= 3 sites")
            else ()
          val (_, _, _, triRecs) =
            buildDelaunay2dTriangles ("InterpScattered.delaunayLinear", flat, values, n, tree)
        in
          {dim = 2, n = n, methodTag = "delaunay-linear-2d",
           eng = EngDelaunay2d {n = n, tris = triRecs, fillValue = fillV}}
        end
      else if d = 3 then
        let
          val () =
            if n < 4 then
              InterpError.fail (InterpError.InsufficientData, "InterpScattered.delaunayLinear: 3D requires >= 4 sites")
            else ()
          val pts3 = Vector.tabulate (n, fn i =>
            {x = RealVector.sub (flat, 3 * i),
             y = RealVector.sub (flat, 3 * i + 1),
             z = RealVector.sub (flat, 3 * i + 2)})
          val {points = delPts, tetrahedra = rawTets, ...} =
            MeshHull.delaunay3d pts3
            handle MeshError.Error _ =>
                     InterpError.fail (InterpError.SingularSystem, "InterpScattered.delaunayLinear: degenerate 3D sites")
          val nTets = Vector.length rawTets
          val () =
            if nTets = 0 then
              InterpError.fail (InterpError.SingularSystem, "InterpScattered.delaunayLinear: coplanar or degenerate 3D sites")
            else ()
          val nDel = Vector.length delPts
          val delVals = RealVector.tabulate (nDel, fn i =>
            let
              val p = Vector.sub (delPts, i)
              val nbrs = knn (tree, RealVector.fromList [#x p, #y p, #z p], 1)
            in
              RealVector.sub (values, #1 (Vector.sub (nbrs, 0)))
            end)
          fun mkTet (i0, i1, i2, i3) : tet3d_rec =
            let
              val p0 = Vector.sub (delPts, i0)
              val p1 = Vector.sub (delPts, i1)
              val p2 = Vector.sub (delPts, i2)
              val p3 = Vector.sub (delPts, i3)
              val e1 = (#x p1 - #x p0, #y p1 - #y p0, #z p1 - #z p0)
              val e2 = (#x p2 - #x p0, #y p2 - #y p0, #z p2 - #z p0)
              val e3 = (#x p3 - #x p0, #y p3 - #y p0, #z p3 - #z p0)
              val f0 = RealVector.sub (delVals, i0)
              val df1 = RealVector.sub (delVals, i1) - f0
              val df2 = RealVector.sub (delVals, i2) - f0
              val df3 = RealVector.sub (delVals, i3) - f0
              val dt = det3 (e1, e2, e3)
              val invD = if Real.abs dt > 1.0e~24 then 1.0 / dt else 0.0
              (* Solve [e1; e2; e3] * grad = [df1; df2; df3] via Cramer's rule on rows. *)
              val (e1x, e1y, e1z) = e1
              val (e2x, e2y, e2z) = e2
              val (e3x, e3y, e3z) = e3
              val gx = det3 ((df1, e1y, e1z), (df2, e2y, e2z), (df3, e3y, e3z)) * invD
              val gy = det3 ((e1x, df1, e1z), (e2x, df2, e2z), (e3x, df3, e3z)) * invD
              val gz = det3 ((e1x, e1y, df1), (e2x, e2y, df2), (e3x, e3y, df3)) * invD
            in
              {
                p0 = (#x p0, #y p0, #z p0), f0 = f0,
                e1 = e1, df1 = df1,
                e2 = e2, df2 = df2,
                e3 = e3, df3 = df3,
                minX = Real.min (#x p0, Real.min (#x p1, Real.min (#x p2, #x p3))),
                minY = Real.min (#y p0, Real.min (#y p1, Real.min (#y p2, #y p3))),
                minZ = Real.min (#z p0, Real.min (#z p1, Real.min (#z p2, #z p3))),
                maxX = Real.max (#x p0, Real.max (#x p1, Real.max (#x p2, #x p3))),
                maxY = Real.max (#y p0, Real.max (#y p1, Real.max (#y p2, #y p3))),
                maxZ = Real.max (#z p0, Real.max (#z p1, Real.max (#z p2, #z p3))),
                invDet = invD,
                gx = gx, gy = gy, gz = gz
              }
            end
          val tetRecs = Vector.tabulate (nTets, fn t => mkTet (Vector.sub (rawTets, t)))
        in
          {dim = 3, n = n, methodTag = "delaunay-linear-3d",
           eng = EngDelaunay3d {n = n, tets = tetRecs, fillValue = fillV}}
        end
      else
        InterpError.fail (InterpError.InvalidConfig, "InterpScattered.delaunayLinear: supports 2D and 3D sites only")
    end

  fun findTet3d (tets : tet3d_rec vector, x : real, y : real, z : real) : (tet3d_rec * real * real * real) option =
    let
      val nT = Vector.length tets
      val tol = ~1.0e~9
      val pad = 1.0e~9
      fun loop i =
        if i >= nT then NONE
        else
          let val t = Vector.sub (tets, i)
          in
            if x < #minX t - pad orelse x > #maxX t + pad
               orelse y < #minY t - pad orelse y > #maxY t + pad
               orelse z < #minZ t - pad orelse z > #maxZ t + pad
               orelse Real.== (#invDet t, 0.0) then
              loop (i + 1)
            else
              let
                val (x0, y0, z0) = #p0 t
                val r = (x - x0, y - y0, z - z0)
                val u1 = det3 (r, #e2 t, #e3 t) * #invDet t
                val u2 = det3 (#e1 t, r, #e3 t) * #invDet t
                val u3 = det3 (#e1 t, #e2 t, r) * #invDet t
                val u0 = 1.0 - u1 - u2 - u3
              in
                if u0 >= tol andalso u1 >= tol andalso u2 >= tol andalso u3 >= tol then
                  SOME (t, u1, u2, u3)
                else loop (i + 1)
              end
          end
    in
      loop 0
    end

  (* ---- C1 Clough-Tocher Macro-Element 2D Interpolation (`e01sa`) ---- *)

  fun estimateGradients2d (pts : Geom2d.point vector, vals : RealVector.vector, tree : kdtree)
      : (real * real) vector =
    let
      val n = Vector.length pts
      fun estOne k =
        let
          val pk = Vector.sub (pts, k)
          val fk = RealVector.sub (vals, k)
          val qk = RealVector.fromList [#x pk, #y pk]
          val kNear = Int.min (n, if n >= 16 then 16 else n)
          val nbrs = knn (tree, qk, kNear)
          val others =
            Vector.foldr (fn ((idx, d2), acc) =>
              let val p = Vector.sub (pts, idx)
                  val dx = #x p - #x pk
                  val dy = #y p - #y pk
              in if dx * dx + dy * dy <= 1.0e~26 then acc else (dx, dy, RealVector.sub (vals, idx) - fk, d2) :: acc end)
              [] nbrs
          val m = List.length others
          val maxD2 = List.foldl (fn ((_, _, _, d2), mx) => Real.max (mx, d2)) 1.0e~12 others
          fun solveLinear () =
            let
              val aArr = RealArray.array (m * 2, 0.0)
              val bArr = RealArray.array (m, 0.0)
              fun fill (i, []) = ()
                | fill (i, (dx, dy, df, d2) :: rest) =
                    let val w = 1.0 / Math.sqrt (d2 + 1.0e~8 * maxD2)
                    in
                      RealArray.update (aArr, 2 * i, w * dx);
                      RealArray.update (aArr, 2 * i + 1, w * dy);
                      RealArray.update (bArr, i, w * df);
                      fill (i + 1, rest)
                    end
              val () = fill (0, others)
              val {solution, ...} = Lapack.lstsq {rcond = SOME 1.0e~12}
                (Tensor.fromRealVector ([m, 2], RealArray.vector aArr),
                 Tensor.fromRealVector ([m], RealArray.vector bArr))
              val sv = Tensor.toRealVector solution
            in
              (RealVector.sub (sv, 0), RealVector.sub (sv, 1))
            end
        in
          if m >= 5 then
            let
              val aArr = RealArray.array (m * 5, 0.0)
              val bArr = RealArray.array (m, 0.0)
              fun fill (i, []) = ()
                | fill (i, (dx, dy, df, d2) :: rest) =
                    let val w = 1.0 / Math.sqrt (d2 + 1.0e~8 * maxD2)
                    in
                      RealArray.update (aArr, 5 * i, w * dx);
                      RealArray.update (aArr, 5 * i + 1, w * dy);
                      RealArray.update (aArr, 5 * i + 2, w * dx * dx);
                      RealArray.update (aArr, 5 * i + 3, w * dx * dy);
                      RealArray.update (aArr, 5 * i + 4, w * dy * dy);
                      RealArray.update (bArr, i, w * df);
                      fill (i + 1, rest)
                    end
              val () = fill (0, others)
              val {solution, rank, ...} = Lapack.lstsq {rcond = SOME 1.0e~10}
                (Tensor.fromRealVector ([m, 5], RealArray.vector aArr),
                 Tensor.fromRealVector ([m], RealArray.vector bArr))
              val rk = Int64.toInt (Tensor.item rank)
            in
              if rk >= 5 then
                let val sv = Tensor.toRealVector solution
                in (RealVector.sub (sv, 0), RealVector.sub (sv, 1)) end
              else solveLinear ()
            end
          else solveLinear ()
        end
    in
      Vector.tabulate (n, estOne)
    end

  fun buildSubtri (p0 : real * real, p1 : real * real, p2 : real * real,
                   b300, b210, b201, b120, b111, b102, b030, b021, b012, b003) : ct_subtri =
    let
      val (x0, y0) = p0
      val (x1, y1) = p1
      val (x2, y2) = p2
      val det = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
      val invD = if Real.abs det > 1.0e~28 then 1.0 / det else 0.0
    in
      {
        p0 = p0, p1 = p1, p2 = p2,
        b300 = b300, b210 = b210, b201 = b201,
        b120 = b120, b111 = b111, b102 = b102,
        b030 = b030, b021 = b021, b012 = b012, b003 = b003,
        g0 = ((y1 - y2) * invD, (x2 - x1) * invD),
        g1 = ((y2 - y0) * invD, (x0 - x2) * invD),
        g2 = ((y0 - y1) * invD, (x1 - x0) * invD)
      }
    end

  fun buildCtMacro (v1 : real * real, f1 : real, g1 : real * real,
                    v2 : real * real, f2 : real, g2 : real * real,
                    v3 : real * real, f3 : real, g3 : real * real) : ct_macro =
    let
      val (x1, y1) = v1
      val (x2, y2) = v2
      val (x3, y3) = v3
      val v0 = ((x1 + x2 + x3) / 3.0, (y1 + y2 + y3) / 3.0)
      val (x0, y0) = v0
      fun dot2 ((a, b), (c, d)) = a * c + b * d
      fun sub2 ((a, b), (c, d)) = (a - c, b - d)

      (* Exterior edge control points from vertex values and gradients. *)
      val b112 = f1 + (1.0 / 3.0) * dot2 (g1, sub2 (v2, v1))
      val b113 = f1 + (1.0 / 3.0) * dot2 (g1, sub2 (v3, v1))
      val b221 = f2 + (1.0 / 3.0) * dot2 (g2, sub2 (v1, v2))
      val b223 = f2 + (1.0 / 3.0) * dot2 (g2, sub2 (v3, v2))
      val b331 = f3 + (1.0 / 3.0) * dot2 (g3, sub2 (v1, v3))
      val b332 = f3 + (1.0 / 3.0) * dot2 (g3, sub2 (v2, v3))

      (* Radial inner edge control points adjacent to exterior vertices. *)
      val b011 = (f1 + b112 + b113) / 3.0
      val b022 = (f2 + b223 + b221) / 3.0
      val b033 = (f3 + b331 + b332) / 3.0

      (* Midpoint interior control point of sub-triangle (v0, vs, vt) ensuring linear cross-edge normal derivative. *)
      fun edgeMid (vs, vt, fs, ft, b0ss, b0tt, bsst, bstt) =
        let
          val e = sub2 (vt, vs)
          val e2 = dot2 (e, e)
          val dt = ~(dot2 (sub2 (v0, vs), e) / e2)
          val ds = ~1.0 - dt
          val dS = b0ss + ds * fs + dt * bsst
          val dT = b0tt + ds * bstt + dt * ft
        in
          0.5 * (dS + dT) - ds * bsst - dt * bstt
        end

      val b023 = edgeMid (v2, v3, f2, f3, b022, b033, b223, b332)
      val b031 = edgeMid (v3, v1, f3, f1, b033, b011, b331, b113)
      val b012 = edgeMid (v1, v2, f1, f2, b011, b022, b112, b221)

      (* Central C1 continuity control points around centroid v0. *)
      val b001 = (b011 + b012 + b031) / 3.0
      val b002 = (b022 + b023 + b012) / 3.0
      val b003 = (b033 + b031 + b023) / 3.0
      val b000 = (b001 + b002 + b003) / 3.0

      val area2 = (x2 - x1) * (y3 - y1) - (x3 - x1) * (y2 - y1)
      val invA2 = if Real.abs area2 > 1.0e~28 then 1.0 / area2 else 0.0
      val sub0 = buildSubtri (v0, v2, v3, b000, b002, b003, b022, b023, b033, f2, b223, b332, f3)
      val sub1 = buildSubtri (v0, v3, v1, b000, b003, b001, b033, b031, b011, f3, b331, b113, f1)
      val sub2 = buildSubtri (v0, v1, v2, b000, b001, b002, b011, b012, b022, f1, b112, b221, f2)
    in
      {
        v0 = v1, v1 = v2, v2 = v3,
        minX = Real.min (x1, Real.min (x2, x3)),
        minY = Real.min (y1, Real.min (y2, y3)),
        maxX = Real.max (x1, Real.max (x2, x3)),
        maxY = Real.max (y1, Real.max (y2, y3)),
        invArea2 = invA2,
        sub0 = sub0, sub1 = sub1, sub2 = sub2
      }
    end

  fun evalCtSubtri (s : ct_subtri, u : real, v : real, w : real) : real * (real * real) =
    let
      val u2 = u * u
      val v2 = v * v
      val w2 = w * w
      (* Cubic Bernstein value *)
      val valB =
        #b300 s * u2 * u
        + 3.0 * #b210 s * u2 * v
        + 3.0 * #b201 s * u2 * w
        + 3.0 * #b120 s * u * v2
        + 6.0 * #b111 s * u * v * w
        + 3.0 * #b102 s * u * w2
        + #b030 s * v2 * v
        + 3.0 * #b021 s * v2 * w
        + 3.0 * #b012 s * v * w2
        + #b003 s * w2 * w
      (* Exact partial derivatives with respect to barycentric (u, v, w) *)
      val du = 3.0 * (#b300 s * u2 + 2.0 * #b210 s * u * v + 2.0 * #b201 s * u * w
                      + #b120 s * v2 + 2.0 * #b111 s * v * w + #b102 s * w2)
      val dv = 3.0 * (#b210 s * u2 + 2.0 * #b120 s * u * v + 2.0 * #b111 s * u * w
                      + #b030 s * v2 + 2.0 * #b021 s * v * w + #b012 s * w2)
      val dw = 3.0 * (#b201 s * u2 + 2.0 * #b111 s * u * v + 2.0 * #b102 s * u * w
                      + #b021 s * v2 + 2.0 * #b012 s * v * w + #b003 s * w2)
      val (g0x, g0y) = #g0 s
      val (g1x, g1y) = #g1 s
      val (g2x, g2y) = #g2 s
      val gx = du * g0x + dv * g1x + dw * g2x
      val gy = du * g0y + dv * g1y + dw * g2y
    in
      (valB, (gx, gy))
    end

  fun cloughTocher2d {points : Tensor.f64, values : RealVector.vector,
                      grads : Tensor.f64 option, fillValue : real option,
                      limits : InterpLimits.t option} : t =
    let
      val lim = resolveLimits limits
      val (n, d, flat) = validatePointsMatrix ("InterpScattered.cloughTocher2d", points, lim)
      val () =
        if d <> 2 then
          InterpError.fail (InterpError.InvalidConfig, "InterpScattered.cloughTocher2d: requires 2D points")
        else if n < 3 then
          InterpError.fail (InterpError.InsufficientData, "InterpScattered.cloughTocher2d: requires >= 3 sites")
        else ()
      val () = validateValues ("InterpScattered.cloughTocher2d", n, values)
      val fillV = Option.getOpt (fillValue, nanVal)
      val tree = buildKdTreeFromFlat (n, 2, flat)
      val scale = computeBBoxScale (flat, n, 2)
      val () = checkNoDuplicateSites ("InterpScattered.cloughTocher2d", tree, scale)
      val (delPts, delVals, rawTris, _) =
        buildDelaunay2dTriangles ("InterpScattered.cloughTocher2d", flat, values, n, tree)
      val nDel = Vector.length delPts
      val delTree =
        let
          val delFlat = RealVector.tabulate (2 * nDel, fn k =>
            let val p = Vector.sub (delPts, k div 2)
            in if k mod 2 = 0 then #x p else #y p end)
        in buildKdTreeFromFlat (nDel, 2, delFlat) end
      val delGrads =
        case grads of
          NONE => estimateGradients2d (delPts, delVals, delTree)
        | SOME gT =>
            let
              val () =
                if Tensor.shape gT <> [n, 2] then
                  InterpError.fail (InterpError.InvalidInput, "InterpScattered.cloughTocher2d: grads shape must be [n, 2]")
                else ()
              val gFlat = Tensor.toRealVector gT
              val () =
                if RealVector.all Real.isFinite gFlat then ()
                else InterpError.fail (InterpError.NonFiniteInput, "InterpScattered.cloughTocher2d: non-finite gradient")
            in
              Vector.tabulate (nDel, fn i =>
                let
                  val p = Vector.sub (delPts, i)
                  val origIdx = #1 (Vector.sub (knn (tree, RealVector.fromList [#x p, #y p], 1), 0))
                in
                  (RealVector.sub (gFlat, 2 * origIdx), RealVector.sub (gFlat, 2 * origIdx + 1))
                end)
            end
      val macros = Vector.tabulate (Vector.length rawTris, fn t =>
        let
          val (i0, i1, i2) = Vector.sub (rawTris, t)
          val p0 = Vector.sub (delPts, i0)
          val p1 = Vector.sub (delPts, i1)
          val p2 = Vector.sub (delPts, i2)
          val area2 = Geom2dMesh.orient2d (p0, p1, p2)
          val (j0, j1, j2) = if area2 >= 0.0 then (i0, i1, i2) else (i0, i2, i1)
          val q0 = Vector.sub (delPts, j0)
          val q1 = Vector.sub (delPts, j1)
          val q2 = Vector.sub (delPts, j2)
        in
          buildCtMacro (
            (#x q0, #y q0), RealVector.sub (delVals, j0), Vector.sub (delGrads, j0),
            (#x q1, #y q1), RealVector.sub (delVals, j1), Vector.sub (delGrads, j1),
            (#x q2, #y q2), RealVector.sub (delVals, j2), Vector.sub (delGrads, j2))
        end)
    in
      {
        dim = 2,
        n = n,
        methodTag = "clough-tocher-2d",
        eng = EngCloughTocher2d {n = n, macros = macros, fillValue = fillV}
      }
    end

  fun evalCloughTocher2d (macros : ct_macro vector, fillV : real, x : real, y : real) : real * (real * real) =
    let
      val nM = Vector.length macros
      val tol = ~1.0e~10
      val pad = 1.0e~10
      fun loop i =
        if i >= nM then (fillV, (fillV, fillV))
        else
          let val m = Vector.sub (macros, i)
          in
            if x < #minX m - pad orelse x > #maxX m + pad
               orelse y < #minY m - pad orelse y > #maxY m + pad
               orelse Real.== (#invArea2 m, 0.0) then
              loop (i + 1)
            else
              let
                val (x0, y0) = #v0 m
                val (x1, y1) = #v1 m
                val (x2, y2) = #v2 m
                val l0 = ((y1 - y2) * (x - x2) + (x2 - x1) * (y - y2)) * #invArea2 m
                val l1 = ((y2 - y0) * (x - x2) + (x0 - x2) * (y - y2)) * #invArea2 m
                val l2 = 1.0 - l0 - l1
              in
                if l0 >= tol andalso l1 >= tol andalso l2 >= tol then
                  if l0 <= l1 andalso l0 <= l2 then
                    evalCtSubtri (#sub0 m, 3.0 * l0, l1 - l0, l2 - l0)
                  else if l1 <= l0 andalso l1 <= l2 then
                    evalCtSubtri (#sub1 m, 3.0 * l1, l2 - l1, l0 - l1)
                  else
                    evalCtSubtri (#sub2 m, 3.0 * l2, l0 - l2, l1 - l2)
                else loop (i + 1)
              end
          end
    in
      loop 0
    end

  (* ---- Sibson Natural-Neighbor 2D Interpolation over Clipped Voronoi Cells ---- *)

  fun polygonArea (verts : (real * real) list) : real =
    case verts of
      [] => 0.0
    | [_] => 0.0
    | [_, _] => 0.0
    | first :: _ =>
        let
          fun loop ([(xn, yn)], acc) =
                let val (x0, y0) = first
                in 0.5 * Real.abs (acc + (xn * y0 - x0 * yn)) end
            | loop ((xa, ya) :: (rest as ((xb, yb) :: _)), acc) =
                loop (rest, acc + (xa * yb - xb * ya))
            | loop ([], acc) = 0.5 * Real.abs acc
        in
          loop (verts, 0.0)
        end

  (* Clip convex polygon `verts` against half-plane nx * x + ny * y <= c. *)
  fun clipHalfPlane (verts : (real * real) vector, nx : real, ny : real, c : real) : (real * real) list =
    let
      val m = Vector.length verts
    in
      if m < 3 then []
      else
        let
          fun evalF (x, y) = nx * x + ny * y - c
          fun step (i, outAcc) =
            if i >= m then List.rev outAcc
            else
              let
                val a as (ax, ay) = Vector.sub (verts, i)
                val b as (bx, by) = Vector.sub (verts, if i + 1 = m then 0 else i + 1)
                val fa = evalF a
                val fb = evalF b
                val inA = fa <= 1.0e~13
                val inB = fb <= 1.0e~13
                fun intersect () =
                  let val t = fa / (fa - fb)
                  in (ax + t * (bx - ax), ay + t * (by - ay)) end
              in
                if inA andalso inB then step (i + 1, b :: outAcc)
                else if inA andalso not inB then step (i + 1, intersect () :: outAcc)
                else if not inA andalso inB then step (i + 1, b :: intersect () :: outAcc)
                else step (i + 1, outAcc)
              end
        in
          step (0, [])
        end
    end

  fun circumcenter (p0 : Geom2d.point, p1 : Geom2d.point, p2 : Geom2d.point) : (real * real) option =
    let
      val ax = #x p0 val ay = #y p0
      val bx = #x p1 val by = #y p1
      val cx = #x p2 val cy = #y p2
      val d = 2.0 * (ax * (by - cy) + bx * (cy - ay) + cx * (ay - by))
    in
      if Real.abs d < 1.0e~24 then NONE
      else
        let
          val a2 = ax * ax + ay * ay
          val b2 = bx * bx + by * by
          val c2 = cx * cx + cy * cy
          val ux = (a2 * (by - cy) + b2 * (cy - ay) + c2 * (ay - by)) / d
          val uy = (a2 * (cx - bx) + b2 * (ax - cx) + c2 * (bx - ax)) / d
        in
          if Real.isFinite ux andalso Real.isFinite uy then SOME (ux, uy) else NONE
        end
    end

  fun naturalNeighbor2d {points : Tensor.f64, values : RealVector.vector,
                         fillValue : real option, limits : InterpLimits.t option} : t =
    let
      val lim = resolveLimits limits
      val (n, d, flat) = validatePointsMatrix ("InterpScattered.naturalNeighbor2d", points, lim)
      val () =
        if d <> 2 then
          InterpError.fail (InterpError.InvalidConfig, "InterpScattered.naturalNeighbor2d: requires 2D points")
        else if n < 3 then
          InterpError.fail (InterpError.InsufficientData, "InterpScattered.naturalNeighbor2d: requires >= 3 sites")
        else ()
      val () = validateValues ("InterpScattered.naturalNeighbor2d", n, values)
      val fillV = Option.getOpt (fillValue, nanVal)
      val tree = buildKdTreeFromFlat (n, 2, flat)
      val scale = computeBBoxScale (flat, n, 2)
      val () = checkNoDuplicateSites ("InterpScattered.naturalNeighbor2d", tree, scale)
      val (delPts, delVals, rawTris, triRecs) =
        buildDelaunay2dTriangles ("InterpScattered.naturalNeighbor2d", flat, values, n, tree)
      val nDel = Vector.length delPts

      (* Build bounding box covering all sites and all Delaunay circumcenters with generous margin. *)
      val pFirst = Vector.sub (delPts, 0)
      val (mnX0, mxX0, mnY0, mxY0) =
        Vector.foldl (fn (p, (ax, bx, ay, by)) =>
          (Real.min (ax, #x p), Real.max (bx, #x p), Real.min (ay, #y p), Real.max (by, #y p)))
          (#x pFirst, #x pFirst, #y pFirst, #y pFirst) delPts
      val (mnX, mxX, mnY, mxY) =
        Vector.foldl (fn ((i0, i1, i2), (ax, bx, ay, by)) =>
          case circumcenter (Vector.sub (delPts, i0), Vector.sub (delPts, i1), Vector.sub (delPts, i2)) of
            NONE => (ax, bx, ay, by)
          | SOME (cx, cy) =>
              (* Clamp extreme slivers so bounding box stays numerically well-scaled. *)
              let val limR = 50.0 * scale
              in
                if Real.abs (cx - mnX0) < limR andalso Real.abs (cy - mnY0) < limR then
                  (Real.min (ax, cx), Real.max (bx, cx), Real.min (ay, cy), Real.max (by, cy))
                else (ax, bx, ay, by)
              end)
          (mnX0, mxX0, mnY0, mxY0) rawTris
      val pad = 4.0 * scale
      val vorBox : Geom2d.box = {
        minX = mnX - pad, minY = mnY - pad,
        maxX = mxX + pad, maxY = mxY + pad
      }
      val {cells = rawCells, ...} = Geom2dMesh.voronoi vorBox delPts
      val cellRecs = Vector.tabulate (nDel, fn i =>
        let
          val site = Vector.sub (delPts, i)
          val poly = Vector.sub (rawCells, i)
          val vPairs = Vector.tabulate (Vector.length poly, fn j =>
            let val p = Vector.sub (poly, j) in (#x p, #y p) end)
          val (cMinX, cMaxX, cMinY, cMaxY) =
            Vector.foldl (fn ((vx, vy), (ax, bx, ay, by)) =>
              (Real.min (ax, vx), Real.max (bx, vx), Real.min (ay, vy), Real.max (by, vy)))
              (Real.posInf, Real.negInf, Real.posInf, Real.negInf) vPairs
        in
          {
            px = #x site, py = #y site, f = RealVector.sub (delVals, i),
            verts = vPairs,
            minX = cMinX, minY = cMinY, maxX = cMaxX, maxY = cMaxY
          }
        end)
    in
      {
        dim = 2,
        n = n,
        methodTag = "natural-neighbor-2d",
        eng = EngNaturalNeighbor2d {
          tree = tree,
          scale = scale,
          tris = triRecs,
          cells = cellRecs,
          fillValue = fillV
        }
      }
    end

  fun evalNaturalNeighbor2d (eng, x : real, y : real) : real =
    let
      val {tree, scale, tris, cells, fillValue} = eng
      val qVec = RealVector.fromList [x, y]
      val near = knn (tree, qVec, 1)
      val hitTol = (1.0e~13 * scale) * (1.0e~13 * scale)
    in
      if Vector.length near > 0 andalso #2 (Vector.sub (near, 0)) <= hitTol then
        (* Exact site hit: match against cell site coordinate. *)
        let
          fun findSite i =
            if i >= Vector.length cells then fillValue
            else
              let val c = Vector.sub (cells, i)
                  val dx = x - #px c
                  val dy = y - #py c
              in if dx * dx + dy * dy <= hitTol then #f c else findSite (i + 1) end
        in
          findSite 0
        end
      else
        case findTri2d (tris, x, y) of
          NONE => fillValue
        | SOME _ =>
            let
              val nC = Vector.length cells
              fun loop (i, wSum, wfSum) =
                if i >= nC then
                  if wSum > 0.0 then wfSum / wSum else fillValue
                else
                  let
                    val c = Vector.sub (cells, i)
                    val nx = #px c - x
                    val ny = #py c - y
                    val mx = 0.5 * (#px c + x)
                    val my = 0.5 * (#py c + y)
                    val rhs = nx * mx + ny * my
                    (* Quick AABB rejection: check minimum of nx * vx + ny * vy over cell bbox. *)
                    val minVal =
                      (if nx >= 0.0 then nx * #minX c else nx * #maxX c)
                      + (if ny >= 0.0 then ny * #minY c else ny * #maxY c)
                  in
                    if minVal > rhs + 1.0e~12 then loop (i + 1, wSum, wfSum)
                    else
                      let
                        val clipped = clipHalfPlane (#verts c, nx, ny, rhs)
                        val area = polygonArea clipped
                      in
                        if area > 0.0 then loop (i + 1, wSum + area, wfSum + area * #f c)
                        else loop (i + 1, wSum, wfSum)
                      end
                  end
            in
              loop (0, 0.0, 0.0)
            end
    end

  (* ---- Public Dispatch: Metadata, eval, evalBatch, grad ---- *)

  fun dim (s : t) : int = #dim s
  fun numPoints (s : t) : int = #n s
  fun methodName (s : t) : string = #methodTag s

  fun checkQuery (whereName : string, s : t, q : RealVector.vector) : unit =
    if RealVector.length q <> #dim s then
      InterpError.fail (InterpError.InvalidInput, whereName ^ ": query dimension mismatch")
    else if RealVector.all Real.isFinite q then ()
    else InterpError.fail (InterpError.NonFiniteInput, whereName ^ ": non-finite query coordinate")

  fun eval (s : t, q : RealVector.vector) : real =
    let val () = checkQuery ("InterpScattered.eval", s, q)
    in
      case #eng s of
        EngShepard e => #1 (evalShepardWithGrad (e, q))
      | EngRbf e => #1 (evalRbfWithGrad (e, q))
      | EngDelaunay2d {tris, fillValue, ...} =>
          (case findTri2d (tris, RealVector.sub (q, 0), RealVector.sub (q, 1)) of
             NONE => fillValue
           | SOME (tr, l0, l1, l2) => l0 * #f0 tr + l1 * #f1 tr + l2 * #f2 tr)
      | EngDelaunay3d {tets, fillValue, ...} =>
          (case findTet3d (tets, RealVector.sub (q, 0), RealVector.sub (q, 1), RealVector.sub (q, 2)) of
             NONE => fillValue
           | SOME (tet, u1, u2, u3) => #f0 tet + u1 * #df1 tet + u2 * #df2 tet + u3 * #df3 tet)
      | EngCloughTocher2d {macros, fillValue, ...} =>
          #1 (evalCloughTocher2d (macros, fillValue, RealVector.sub (q, 0), RealVector.sub (q, 1)))
      | EngNaturalNeighbor2d e =>
          evalNaturalNeighbor2d (e, RealVector.sub (q, 0), RealVector.sub (q, 1))
    end

  fun grad (s : t, q : RealVector.vector) : RealVector.vector =
    let val () = checkQuery ("InterpScattered.grad", s, q)
    in
      case #eng s of
        EngShepard e => #2 (evalShepardWithGrad (e, q))
      | EngRbf e => #2 (evalRbfWithGrad (e, q))
      | EngDelaunay2d {tris, fillValue, ...} =>
          (case findTri2d (tris, RealVector.sub (q, 0), RealVector.sub (q, 1)) of
             NONE => RealVector.fromList [fillValue, fillValue]
           | SOME (tr, _, _, _) => RealVector.fromList [#gx tr, #gy tr])
      | EngDelaunay3d {tets, fillValue, ...} =>
          (case findTet3d (tets, RealVector.sub (q, 0), RealVector.sub (q, 1), RealVector.sub (q, 2)) of
             NONE => RealVector.fromList [fillValue, fillValue, fillValue]
           | SOME (tet, _, _, _) => RealVector.fromList [#gx tet, #gy tet, #gz tet])
      | EngCloughTocher2d {macros, fillValue, ...} =>
          let val (_, (gx, gy)) = evalCloughTocher2d (macros, fillValue, RealVector.sub (q, 0), RealVector.sub (q, 1))
          in RealVector.fromList [gx, gy] end
      | EngNaturalNeighbor2d e =>
          let
            val x = RealVector.sub (q, 0)
            val y = RealVector.sub (q, 1)
            val f0 = evalNaturalNeighbor2d (e, x, y)
          in
            if Real.isNan f0 then RealVector.fromList [#fillValue e, #fillValue e]
            else
              let
                val h = 1.0e~6 * #scale e
                fun diffAxis (dx, dy) =
                  let
                    val fp = evalNaturalNeighbor2d (e, x + dx, y + dy)
                    val fm = evalNaturalNeighbor2d (e, x - dx, y - dy)
                    val step = if Real.== (dx, 0.0) then dy else dx
                  in
                    if Real.isFinite fp andalso Real.isFinite fm then (fp - fm) / (2.0 * step)
                    else if Real.isFinite fp then (fp - f0) / step
                    else if Real.isFinite fm then (f0 - fm) / step
                    else 0.0
                  end
              in
                RealVector.fromList [diffAxis (h, 0.0), diffAxis (0.0, h)]
              end
          end
    end

  fun evalBatch (s : t, points : Tensor.f64) : Tensor.f64 =
    let
      val d = #dim s
      val shp = Tensor.shape points
      val rk = List.length shp
      val () =
        if rk < 1 then
          InterpError.fail (InterpError.InvalidInput, "InterpScattered.evalBatch: expected tensor of rank >= 1")
        else if List.nth (shp, rk - 1) <> d then
          InterpError.fail (InterpError.InvalidInput, "InterpScattered.evalBatch: trailing dimension mismatch")
        else ()
      val outShp = List.take (shp, rk - 1)
      val nPts = List.foldl op * 1 outShp
      val flat = Tensor.toRealVector points
      val out = RealVector.tabulate (nPts, fn i =>
        let val pt = RealVector.tabulate (d, fn r => RealVector.sub (flat, i * d + r))
        in eval (s, pt) end)
    in
      Tensor.fromRealVector (outShp, out)
    end
end
