(* Arbitrary-dimension regular-grid interpolation (nearest, multilinear,
   Catmull-Rom cubic convolution, C2 bicubic/nD cubic splines, and
   tensor-product B-splines) with analytical gradients, mixed partial
   derivatives, and exact axis-aligned box integration.

   Implements: INTERP_GRID *)
structure InterpGrid :> INTERP_GRID =
struct
  datatype method =
      Nearest
    | Linear
    | CatmullRom
    | CubicSpline
    | TensorBSpline of int

  datatype bounds_mode =
      BoundsError
    | BoundsClamp
    | BoundsExtrap
    | BoundsFill of real

  datatype engine =
      EngNearest of RealVector.vector
    | EngLinear of RealVector.vector
    | EngCatmullRom of RealVector.vector
    | EngBSpline of {
        knots : RealVector.vector vector,
        degrees : int vector,
        coeffs : RealVector.vector
      }

  type t = {
    axes : RealVector.vector vector,
    dims : int vector,
    strides : int vector,
    bounds : bounds_mode,
    methodTag : string,
    eng : engine
  }

  fun resolveLimits (limOpt : InterpLimits.t option) : InterpLimits.t =
    let
      val lim = Option.getOpt (limOpt, InterpLimits.default)
      val () = InterpLimits.validate lim
    in
      lim
    end

  fun computeStrides (dims : int vector) : int vector =
    let
      val d = Vector.length dims
      val arr = Array.array (d, 1)
      fun loop (i, prod) =
        if i < 0 then ()
        else
          (Array.update (arr, i, prod);
           loop (i - 1, prod * Vector.sub (dims, i)))
      val () = loop (d - 1, 1)
    in
      Array.vector arr
    end

  fun validateAxes (axes : RealVector.vector vector, values : Tensor.f64, lim : InterpLimits.t)
      : int vector * int vector =
    let
      val d = Vector.length axes
      val () =
        if d < 1 then
          InterpError.fail (InterpError.InvalidInput, "InterpGrid: require at least 1 axis")
        else if d > #maxDim lim then
          InterpError.fail (InterpError.LimitExceeded, "InterpGrid: dimension exceeds maxDim")
        else ()
      val dims = Vector.tabulate (d, fn r => RealVector.length (Vector.sub (axes, r)))
      val totalCells =
        Vector.foldl (fn (nr, acc) => IntInf.* (acc, IntInf.fromInt nr)) (IntInf.fromInt 1) dims
      val () =
        if IntInf.> (totalCells, #maxCells lim) then
          InterpError.fail (InterpError.LimitExceeded, "InterpGrid: total grid cells exceed maxCells")
        else ()
      fun chkAxis r =
        if r >= d then ()
        else
          let
            val ax = Vector.sub (axes, r)
            val nr = RealVector.length ax
            val () =
              if nr < 1 then
                InterpError.fail (InterpError.InsufficientData, "InterpGrid: axis must have at least 1 coordinate")
              else if nr > #maxNodes lim then
                InterpError.fail (InterpError.LimitExceeded, "InterpGrid: axis length exceeds maxNodes")
              else ()
            fun chkElem i =
              if i >= nr then ()
              else
                let val xi = RealVector.sub (ax, i)
                in
                  if not (Real.isFinite xi) then
                    InterpError.fail (InterpError.NonFiniteInput, "InterpGrid: non-finite axis coordinate")
                  else if i > 0 then
                    let val prev = RealVector.sub (ax, i - 1)
                    in
                      if Real.== (xi, prev) then
                        InterpError.fail (InterpError.DuplicateNodes, "InterpGrid: duplicate axis coordinate")
                      else if xi < prev then
                        InterpError.fail (InterpError.UnsortedNodes, "InterpGrid: axis coordinates must be strictly increasing")
                      else chkElem (i + 1)
                    end
                  else chkElem (i + 1)
                end
          in
            chkElem 0;
            chkAxis (r + 1)
          end
      val () = chkAxis 0
      val expectedShape = Vector.foldr op :: [] dims
      val () =
        if Tensor.shape values <> expectedShape then
          InterpError.fail (InterpError.InvalidInput, "InterpGrid: values shape does not match axes lengths")
        else ()
      val flat = Tensor.toRealVector values
      val () =
        if RealVector.all Real.isFinite flat then ()
        else InterpError.fail (InterpError.NonFiniteInput, "InterpGrid: non-finite grid value")
    in
      (dims, computeStrides dims)
    end

  (* Build 1D not-a-knot clamped B-spline knot vector and banded collocation matrix for axis `ax` of degree `k`. *)
  fun buildAxisBspline (ax : RealVector.vector, k : int, lim : InterpLimits.t)
      : RealVector.vector * int * int * Tensor.f64 =
    let
      val n = RealVector.length ax
      val lo = RealVector.sub (ax, 0)
      val hi = RealVector.sub (ax, n - 1)
    in
      if k = 0 then
        let
          val hiDummy = hi + 1.0
          val knots = RealVector.fromList [lo, hiDummy]
          val ab = Tensor.fromRealVector ([1, 1], RealVector.fromList [1.0])
        in
          (knots, 0, 0, ab)
        end
      else
        let
          val nInt = n - k - 1
          val interior =
            if nInt <= 0 then RealVector.fromList []
            else if k mod 2 = 1 then
              let val r = (k + 1) div 2
              in RealVector.tabulate (nInt, fn j => RealVector.sub (ax, r + j)) end
            else
              let val r = k div 2
              in RealVector.tabulate (nInt, fn j =>
                   0.5 * (RealVector.sub (ax, r + j) + RealVector.sub (ax, r + j + 1))) end
          val knots = Spline.clampedKnotVector {interiorKnots = interior, degree = k, lo = lo, hi = hi}
          val () =
            if RealVector.length knots > #maxKnots lim then
              InterpError.fail (InterpError.LimitExceeded, "InterpGrid: knot count exceeds maxKnots")
            else ()
          val basisFn = Spline.bsplineBasis {knots = knots, degree = k, extrap = Spline.ExtrapClamp}
          val rows = Vector.tabulate (n, fn i => basisFn (RealVector.sub (ax, i)))
          fun findBand (r, curKl, curKu) =
            if r >= n then (curKl, curKu)
            else
              let
                val row = Vector.sub (rows, r)
                fun scan (c, l, u) =
                  if c >= n then (l, u)
                  else if Real.== (RealVector.sub (row, c), 0.0) then scan (c + 1, l, u)
                  else scan (c + 1, Int.max (l, r - c), Int.max (u, c - r))
                val (l', u') = scan (0, curKl, curKu)
              in
                findBand (r + 1, l', u')
              end
          val (kl, ku) = findBand (0, 0, 0)
          val ld = kl + ku + 1
          val abArr = RealArray.array (ld * n, 0.0)
          fun fillR r =
            if r >= n then ()
            else
              let
                val row = Vector.sub (rows, r)
                val cStart = Int.max (0, r - kl)
                val cEnd = Int.min (n - 1, r + ku)
                fun fillC c =
                  if c > cEnd then ()
                  else
                    (RealArray.update (abArr, (ku + r - c) * n + c, RealVector.sub (row, c));
                     fillC (c + 1))
              in
                fillC cStart;
                fillR (r + 1)
              end
          val () = fillR 0
        in
          (knots, kl, ku, Tensor.fromRealVector ([ld, n], RealArray.vector abArr))
        end
    end

  fun solveTensorBSpline (axes : RealVector.vector vector, dims : int vector,
                          values : Tensor.f64, reqDeg : int option, lim : InterpLimits.t) : engine =
    let
      val d = Vector.length axes
      val degrees = Vector.tabulate (d, fn r =>
        let val nr = Vector.sub (dims, r)
        in
          case reqDeg of
            NONE => Int.min (3, nr - 1)
          | SOME k =>
              if k < 0 then
                InterpError.fail (InterpError.InvalidConfig, "InterpGrid: TensorBSpline degree must be >= 0")
              else if k > #maxDegree lim then
                InterpError.fail (InterpError.LimitExceeded, "InterpGrid: TensorBSpline degree exceeds maxDegree")
              else if nr < k + 1 then
                InterpError.fail (InterpError.InsufficientData,
                  "InterpGrid: axis " ^ Int.toString r ^ " needs at least degree + 1 points")
              else k
        end)
      val knotList = Array.array (d, RealVector.fromList [])
      fun solveAxes (r, curTensor) =
        if r >= d then curTensor
        else
          let
            val ax = Vector.sub (axes, r)
            val nr = Vector.sub (dims, r)
            val kr = Vector.sub (degrees, r)
            val (knotsR, kl, ku, ab) = buildAxisBspline (ax, kr, lim)
            val () = Array.update (knotList, r, knotsR)
          in
            if kr = 0 then solveAxes (r + 1, curTensor)
            else
              let
                val moved = Tensor.contiguous (Tensor.moveAxis (curTensor, r, 0))
                val mShape = Tensor.shape moved
                val totalSz = Tensor.size moved
                val otherSz = totalSz div nr
                val rhs2d = Tensor.reshape (moved, [nr, otherSz])
                val sol2d =
                  Lapack.solveBanded {kl = kl, ku = ku, ab = ab, rhs = rhs2d}
                  handle TensorError.Error _ =>
                           InterpError.fail (InterpError.SingularSystem, "InterpGrid: singular tensor B-spline solve")
                val reshaped = Tensor.reshape (sol2d, mShape)
                val restored = Tensor.contiguous (Tensor.moveAxis (reshaped, 0, r))
              in
                solveAxes (r + 1, restored)
              end
          end
      val coeffTensor = solveAxes (0, Tensor.contiguous values)
    in
      EngBSpline {
        knots = Array.vector knotList,
        degrees = degrees,
        coeffs = Tensor.toRealVector coeffTensor
      }
    end

  fun create {axes : RealVector.vector vector, values : Tensor.f64,
              method : method, bounds : bounds_mode, limits : InterpLimits.t option} : t =
    let
      val lim = resolveLimits limits
      val (dims, strides) = validateAxes (axes, values, lim)
      val () =
        case bounds of
          BoundsFill v =>
            if Real.isFinite v orelse Real.isNan v then ()
            else ()
        | _ => ()
      val flatVals = Tensor.toRealVector values
      val (tag, eng) =
        case method of
          Nearest => ("nearest", EngNearest flatVals)
        | Linear => ("linear", EngLinear flatVals)
        | CatmullRom => ("catmull-rom", EngCatmullRom flatVals)
        | CubicSpline => ("cubic-spline", solveTensorBSpline (axes, dims, values, NONE, lim))
        | TensorBSpline k => ("tensor-bspline-deg" ^ Int.toString k,
                              solveTensorBSpline (axes, dims, values, SOME k, lim))
    in
      {axes = axes, dims = dims, strides = strides, bounds = bounds, methodTag = tag, eng = eng}
    end

  fun bicubic {xs : RealVector.vector, ys : RealVector.vector, zs : Tensor.f64,
               bounds : bounds_mode, limits : InterpLimits.t option} : t =
    create {
      axes = Vector.fromList [xs, ys],
      values = zs,
      method = CubicSpline,
      bounds = bounds,
      limits = limits
    }

  fun dim (g : t) : int = Vector.length (#axes g)
  fun shape (g : t) : int list = Vector.foldr op :: [] (#dims g)
  fun axes (g : t) : RealVector.vector vector = #axes g
  fun methodName (g : t) : string = #methodTag g

  (* ---- 1D Separable Weight Builders ---- *)

  (* Find segment index i in [0, n - 2] for x relative to sorted axis ax of length n >= 2. *)
  fun findSegment (ax : RealVector.vector, x : real) : int =
    let
      val n = RealVector.length ax
      val idx = BinarySearch.partitionPoint (fn j => RealVector.sub (ax, j) <= x) (1, n - 1) - 1
    in
      Int.max (0, Int.min (n - 2, idx))
    end

  (* Sparse 1D weights: (axisIndex, weight) list. *)
  type sparse_w = (int * real) list

  (* Nearest-neighbor 1D weights for derivative order `ord` at coordinate `x`. *)
  fun weightsNearest1d (ax : RealVector.vector, ord : int, x : real) : sparse_w =
    if ord > 0 then []
    else
      let
        val n = RealVector.length ax
      in
        if n = 1 then [(0, 1.0)]
        else
          let
            val i = findSegment (ax, x)
            val x0 = RealVector.sub (ax, i)
            val x1 = RealVector.sub (ax, i + 1)
            val best = if Real.abs (x - x0) <= Real.abs (x1 - x) then i else i + 1
          in
            [(best, 1.0)]
          end
      end

  (* Multilinear 1D weights for derivative order `ord` at coordinate `x`. *)
  fun weightsLinear1d (ax : RealVector.vector, ord : int, x : real) : sparse_w =
    let
      val n = RealVector.length ax
    in
      if n = 1 then
        if ord = 0 then [(0, 1.0)] else []
      else if ord >= 2 then []
      else
        let
          val i = findSegment (ax, x)
          val x0 = RealVector.sub (ax, i)
          val x1 = RealVector.sub (ax, i + 1)
          val h = x1 - x0
        in
          if ord = 0 then
            let val t = (x - x0) / h
            in [(i, 1.0 - t), (i + 1, t)] end
          else
            [(i, ~(1.0 / h)), (i + 1, 1.0 / h)]
        end
    end

  (* Local 3-point Bessel / non-uniform Catmull-Rom nodal slope weights: m_k = sum_j c_j * v_j. *)
  fun catmullSlopeWeights (ax : RealVector.vector, k : int) : sparse_w =
    let
      val n = RealVector.length ax
    in
      if n <= 1 then []
      else if n = 2 then
        let val invH = 1.0 / (RealVector.sub (ax, 1) - RealVector.sub (ax, 0))
        in [(0, ~invH), (1, invH)] end
      else if k = 0 then
        let
          val h0 = RealVector.sub (ax, 1) - RealVector.sub (ax, 0)
          val h1 = RealVector.sub (ax, 2) - RealVector.sub (ax, 1)
          val denom = h0 + h1
          val c0 = ~((2.0 * h0 + h1) / (h0 * denom))
          val c1 = (h0 + h1) / (h0 * h1)
          val c2 = ~(h0 / (h1 * denom))
        in
          [(0, c0), (1, c1), (2, c2)]
        end
      else if k = n - 1 then
        let
          val hm2 = RealVector.sub (ax, n - 2) - RealVector.sub (ax, n - 3)
          val hm1 = RealVector.sub (ax, n - 1) - RealVector.sub (ax, n - 2)
          val denom = hm2 + hm1
          val c0 = hm1 / (hm2 * denom)
          val c1 = ~((hm2 + hm1) / (hm2 * hm1))
          val c2 = (2.0 * hm1 + hm2) / (hm1 * denom)
        in
          [(n - 3, c0), (n - 2, c1), (n - 1, c2)]
        end
      else
        let
          val hL = RealVector.sub (ax, k) - RealVector.sub (ax, k - 1)
          val hR = RealVector.sub (ax, k + 1) - RealVector.sub (ax, k)
          val denom = hL + hR
          val cL = ~(hR / (hL * denom))
          val cC = (hR - hL) / (hL * hR)
          val cR = hL / (hR * denom)
        in
          [(k - 1, cL), (k, cC), (k + 1, cR)]
        end
    end

  fun mergeSparse (ws : sparse_w) : sparse_w =
    let
      val sorted = ListSort.sort (fn ((i, _), (j, _)) => Int.compare (i, j)) ws
      fun combine [] = []
        | combine [p] = if Real.== (#2 p, 0.0) then [] else [p]
        | combine ((i, a) :: (j, b) :: rest) =
            if i = j then combine ((i, a + b) :: rest)
            else if Real.== (a, 0.0) then combine ((j, b) :: rest)
            else (i, a) :: combine ((j, b) :: rest)
    in
      combine sorted
    end

  fun scaleSparse (s : real, ws : sparse_w) : sparse_w =
    if Real.== (s, 0.0) then [] else List.map (fn (i, w) => (i, s * w)) ws

  (* Cubic Hermite basis derivatives of order `ord` in t = (x - x0)/h, scaled by h^(-ord). *)
  fun weightsCatmull1d (ax : RealVector.vector, ord : int, x : real) : sparse_w =
    let
      val n = RealVector.length ax
    in
      if n = 1 then if ord = 0 then [(0, 1.0)] else []
      else if ord >= 4 then []
      else
        let
          val i = findSegment (ax, x)
          val x0 = RealVector.sub (ax, i)
          val x1 = RealVector.sub (ax, i + 1)
          val h = x1 - x0
          val t = (x - x0) / h
          val t2 = t * t
          val t3 = t2 * t
          val (h00, h10, h01, h11) =
            if ord = 0 then
              (2.0 * t3 - 3.0 * t2 + 1.0,
               (t3 - 2.0 * t2 + t) * h,
               ~2.0 * t3 + 3.0 * t2,
               (t3 - t2) * h)
            else if ord = 1 then
              ((6.0 * t2 - 6.0 * t) / h,
               3.0 * t2 - 4.0 * t + 1.0,
               (~6.0 * t2 + 6.0 * t) / h,
               3.0 * t2 - 2.0 * t)
            else if ord = 2 then
              ((12.0 * t - 6.0) / (h * h),
               (6.0 * t - 4.0) / h,
               (~12.0 * t + 6.0) / (h * h),
               (6.0 * t - 2.0) / h)
            else
              (12.0 / (h * h * h),
               6.0 / (h * h),
               ~12.0 / (h * h * h),
               6.0 / (h * h))
          val m0 = catmullSlopeWeights (ax, i)
          val m1 = catmullSlopeWeights (ax, i + 1)
        in
          mergeSparse ([(i, h00), (i + 1, h01)] @ scaleSparse (h10, m0) @ scaleSparse (h11, m1))
        end
    end

  (* 1D B-spline basis derivative weights (with exact smooth boundary polynomial extrapolation). *)
  fun weightsBspline1d (knots : RealVector.vector, deg : int, nBasis : int, ord : int, x : real) : sparse_w =
    if ord > deg then []
    else if deg = 0 then [(0, 1.0)]
    else
      let
        val lo = RealVector.sub (knots, deg)
        val hi = RealVector.sub (knots, RealVector.length knots - deg - 1)
      in
        if x >= lo andalso x <= hi then
          let
            val tbl = Spline.bsplineBasisAndDerivs
              {knots = knots, degree = deg, maxDeriv = ord, extrap = Spline.ExtrapClamp} x
            val row = Vector.sub (tbl, ord)
            fun collect (j, acc) =
              if j >= nBasis then List.rev acc
              else
                let val v = RealVector.sub (row, j)
                in if Real.== (v, 0.0) then collect (j + 1, acc) else collect (j + 1, (j, v) :: acc) end
          in
            collect (0, [])
          end
        else
          let
            val xb = if x < lo then lo else hi
            val dx = x - xb
            val tbl = Spline.bsplineBasisAndDerivs
              {knots = knots, degree = deg, maxDeriv = deg, extrap = Spline.ExtrapClamp} xb
            val accArr = RealArray.array (nBasis, 0.0)
            fun addTerm (mIdx, powDx, factM) =
              if mIdx + ord > deg then ()
              else
                let
                  val factor = powDx / factM
                  val row = Vector.sub (tbl, mIdx + ord)
                  fun upd j =
                    if j >= nBasis then ()
                    else
                      let val v = RealVector.sub (row, j)
                      in
                        if Real.== (v, 0.0) then upd (j + 1)
                        else (RealArray.update (accArr, j, RealArray.sub (accArr, j) + factor * v); upd (j + 1))
                      end
                in
                  upd 0;
                  addTerm (mIdx + 1, powDx * dx, factM * Real.fromInt (mIdx + 1))
                end
            val () = addTerm (0, 1.0, 1.0)
            fun collect (j, acc) =
              if j >= nBasis then List.rev acc
              else
                let val v = RealArray.sub (accArr, j)
                in if Real.== (v, 0.0) then collect (j + 1, acc) else collect (j + 1, (j, v) :: acc) end
          in
            collect (0, [])
          end
      end

  (* Contract flat tensor `data` with per-axis sparse weight lists `axisW[0..d-1]`. *)
  fun contractSparse (data : RealVector.vector, strides : int vector, axisW : sparse_w vector) : real =
    let
      val d = Vector.length strides
      fun recLoop (r, baseOff) : real =
        if r = d then RealVector.sub (data, baseOff)
        else
          let
            val st = Vector.sub (strides, r)
            fun sumTerms ([], acc) = acc
              | sumTerms ((idx, w) :: rest, acc) =
                  sumTerms (rest, acc + w * recLoop (r + 1, baseOff + idx * st))
          in
            sumTerms (Vector.sub (axisW, r), 0.0)
          end
    in
      recLoop (0, 0)
    end

  fun checkPointDim (whereName : string, g : t, pt : RealVector.vector) : unit =
    let
      val d = dim g
      val () =
        if RealVector.length pt <> d then
          InterpError.fail (InterpError.InvalidInput, whereName ^ ": query dimension mismatch")
        else if RealVector.all Real.isFinite pt then ()
        else
          InterpError.fail (InterpError.NonFiniteInput, whereName ^ ": non-finite query coordinate")
    in
      ()
    end

  fun evalWithOrders (whereName : string, g : t, orders : int vector, pt : RealVector.vector) : real =
    let
      val () = checkPointDim (whereName, g, pt)
      val d = dim g
      val axVec = #axes g
      (* Check out-of-bounds status across all axes. *)
      fun inspectAxes (r, anyOob, clamped) =
        if r >= d then (anyOob, Vector.fromList (List.rev clamped))
        else
          let
            val ax = Vector.sub (axVec, r)
            val lo = RealVector.sub (ax, 0)
            val hi = RealVector.sub (ax, RealVector.length ax - 1)
            val xr = RealVector.sub (pt, r)
            val oob = xr < lo orelse xr > hi
            val xc =
              case #bounds g of
                BoundsClamp => if xr < lo then lo else if xr > hi then hi else xr
              | _ => xr
          in
            inspectAxes (r + 1, anyOob orelse oob, xc :: clamped)
          end
      val (isOob, effPt) = inspectAxes (0, false, [])
      val totalOrder = Vector.foldl op + 0 orders
    in
      if isOob then
        case #bounds g of
          BoundsError =>
            InterpError.fail (InterpError.InvalidInput, whereName ^ ": query point outside grid domain")
        | BoundsFill v =>
            if totalOrder = 0 then v else 0.0
        | BoundsClamp =>
            (* Derivative with respect to a clamped out-of-bounds axis is 0. *)
            let
              fun anyDerivOnOob r =
                if r >= d then false
                else
                  let
                    val ax = Vector.sub (axVec, r)
                    val lo = RealVector.sub (ax, 0)
                    val hi = RealVector.sub (ax, RealVector.length ax - 1)
                    val xr = RealVector.sub (pt, r)
                  in
                    (Vector.sub (orders, r) > 0 andalso (xr < lo orelse xr > hi))
                    orelse anyDerivOnOob (r + 1)
                  end
            in
              if anyDerivOnOob 0 then 0.0
              else
                let
                  val (data, axisW) =
                    case #eng g of
                      EngNearest v => (v, Vector.tabulate (d, fn r =>
                        weightsNearest1d (Vector.sub (axVec, r), Vector.sub (orders, r), Vector.sub (effPt, r))))
                    | EngLinear v => (v, Vector.tabulate (d, fn r =>
                        weightsLinear1d (Vector.sub (axVec, r), Vector.sub (orders, r), Vector.sub (effPt, r))))
                    | EngCatmullRom v => (v, Vector.tabulate (d, fn r =>
                        weightsCatmull1d (Vector.sub (axVec, r), Vector.sub (orders, r), Vector.sub (effPt, r))))
                    | EngBSpline {knots, degrees, coeffs} => (coeffs, Vector.tabulate (d, fn r =>
                        weightsBspline1d (Vector.sub (knots, r), Vector.sub (degrees, r),
                                          Vector.sub (#dims g, r), Vector.sub (orders, r), Vector.sub (effPt, r))))
                in
                  contractSparse (data, #strides g, axisW)
                end
            end
        | BoundsExtrap =>
            let
              val (data, axisW) =
                case #eng g of
                  EngNearest v => (v, Vector.tabulate (d, fn r =>
                    weightsNearest1d (Vector.sub (axVec, r), Vector.sub (orders, r), Vector.sub (effPt, r))))
                | EngLinear v => (v, Vector.tabulate (d, fn r =>
                    weightsLinear1d (Vector.sub (axVec, r), Vector.sub (orders, r), Vector.sub (effPt, r))))
                | EngCatmullRom v => (v, Vector.tabulate (d, fn r =>
                    weightsCatmull1d (Vector.sub (axVec, r), Vector.sub (orders, r), Vector.sub (effPt, r))))
                | EngBSpline {knots, degrees, coeffs} => (coeffs, Vector.tabulate (d, fn r =>
                    weightsBspline1d (Vector.sub (knots, r), Vector.sub (degrees, r),
                                      Vector.sub (#dims g, r), Vector.sub (orders, r), Vector.sub (effPt, r))))
            in
              contractSparse (data, #strides g, axisW)
            end
      else
        let
          val (data, axisW) =
            case #eng g of
              EngNearest v => (v, Vector.tabulate (d, fn r =>
                weightsNearest1d (Vector.sub (axVec, r), Vector.sub (orders, r), Vector.sub (effPt, r))))
            | EngLinear v => (v, Vector.tabulate (d, fn r =>
                weightsLinear1d (Vector.sub (axVec, r), Vector.sub (orders, r), Vector.sub (effPt, r))))
            | EngCatmullRom v => (v, Vector.tabulate (d, fn r =>
                weightsCatmull1d (Vector.sub (axVec, r), Vector.sub (orders, r), Vector.sub (effPt, r))))
            | EngBSpline {knots, degrees, coeffs} => (coeffs, Vector.tabulate (d, fn r =>
                weightsBspline1d (Vector.sub (knots, r), Vector.sub (degrees, r),
                                  Vector.sub (#dims g, r), Vector.sub (orders, r), Vector.sub (effPt, r))))
        in
          contractSparse (data, #strides g, axisW)
        end
    end

  fun eval (g : t, pt : RealVector.vector) : real =
    evalWithOrders ("InterpGrid.eval", g, Vector.tabulate (dim g, fn _ => 0), pt)

  fun partialDeriv (g : t, orders : int vector, pt : RealVector.vector) : real =
    let
      val () =
        if Vector.length orders <> dim g then
          InterpError.fail (InterpError.InvalidInput, "InterpGrid.partialDeriv: orders length mismatch")
        else if Vector.exists (fn oVal => oVal < 0) orders then
          InterpError.fail (InterpError.InvalidConfig, "InterpGrid.partialDeriv: derivative order must be non-negative")
        else ()
    in
      evalWithOrders ("InterpGrid.partialDeriv", g, orders, pt)
    end

  fun grad (g : t, pt : RealVector.vector) : RealVector.vector =
    let
      val d = dim g
      val () = checkPointDim ("InterpGrid.grad", g, pt)
    in
      RealVector.tabulate (d, fn axis =>
        evalWithOrders ("InterpGrid.grad", g, Vector.tabulate (d, fn r => if r = axis then 1 else 0), pt))
    end

  fun evalBatch (g : t, points : Tensor.f64) : Tensor.f64 =
    let
      val d = dim g
      val shp = Tensor.shape points
      val rk = List.length shp
      val () =
        if rk < 1 then
          InterpError.fail (InterpError.InvalidInput, "InterpGrid.evalBatch: expected tensor of rank >= 1")
        else if List.nth (shp, rk - 1) <> d then
          InterpError.fail (InterpError.InvalidInput, "InterpGrid.evalBatch: trailing dimension must equal grid dim")
        else ()
      val outShp = List.take (shp, rk - 1)
      val nPts = List.foldl op * 1 outShp
      val flat = Tensor.toRealVector points
      val out = RealVector.tabulate (nPts, fn i =>
        let val pt = RealVector.tabulate (d, fn r => RealVector.sub (flat, i * d + r))
        in eval (g, pt) end)
    in
      Tensor.fromRealVector (outShp, out)
    end

  (* ---- Exact Separable Axis-Aligned Box Integration ---- *)

  fun integrateWeightsNearest1d (ax : RealVector.vector, a : real, b : real) : RealVector.vector =
    let
      val n = RealVector.length ax
      val w = RealArray.array (n, 0.0)
    in
      if n = 1 then (RealArray.update (w, 0, b - a); RealArray.vector w)
      else
        let
          fun loop i =
            if i >= n then ()
            else
              let
                val cellLo = if i = 0 then Real.negInf else 0.5 * (RealVector.sub (ax, i - 1) + RealVector.sub (ax, i))
                val cellHi = if i = n - 1 then Real.posInf else 0.5 * (RealVector.sub (ax, i) + RealVector.sub (ax, i + 1))
                val u = Real.max (a, cellLo)
                val v = Real.min (b, cellHi)
              in
                if v > u then RealArray.update (w, i, v - u) else ();
                loop (i + 1)
              end
        in
          loop 0;
          RealArray.vector w
        end
    end

  fun integrateWeightsLinear1d (ax : RealVector.vector, a : real, b : real) : RealVector.vector =
    let
      val n = RealVector.length ax
      val w = RealArray.array (n, 0.0)
    in
      if n = 1 then (RealArray.update (w, 0, b - a); RealArray.vector w)
      else
        let
          fun addSeg (i, u, v) =
            let
              val x0 = RealVector.sub (ax, i)
              val x1 = RealVector.sub (ax, i + 1)
              val h = x1 - x0
              val t0 = (u - x0) / h
              val t1 = (v - x0) / h
              val dt = v - u
              val w1 = 0.5 * (t0 + t1) * dt
              val w0 = dt - w1
            in
              RealArray.update (w, i, RealArray.sub (w, i) + w0);
              RealArray.update (w, i + 1, RealArray.sub (w, i + 1) + w1)
            end
          fun loop i =
            if i >= n - 1 then ()
            else
              let
                val segLo = if i = 0 then Real.min (a, RealVector.sub (ax, 0)) else RealVector.sub (ax, i)
                val segHi = if i = n - 2 then Real.max (b, RealVector.sub (ax, n - 1)) else RealVector.sub (ax, i + 1)
                val u = Real.max (a, segLo)
                val v = Real.min (b, segHi)
              in
                if v > u then addSeg (i, u, v) else ();
                loop (i + 1)
              end
        in
          loop 0;
          RealArray.vector w
        end
    end

  fun integrateWeightsCatmull1d (ax : RealVector.vector, a : real, b : real) : RealVector.vector =
    let
      val n = RealVector.length ax
      val w = RealArray.array (n, 0.0)
    in
      if n = 1 then (RealArray.update (w, 0, b - a); RealArray.vector w)
      else
        let
          (* Antiderivatives of cubic Hermite basis functions on [0, 1]. *)
          fun intH00 t = let val t2 = t * t in 0.5 * t2 * t2 - t2 * t + t end
          fun intH10 t = let val t2 = t * t in 0.25 * t2 * t2 - (2.0 / 3.0) * t2 * t + 0.5 * t2 end
          fun intH01 t = let val t2 = t * t in ~0.5 * t2 * t2 + t2 * t end
          fun intH11 t = let val t2 = t * t in 0.25 * t2 * t2 - (1.0 / 3.0) * t2 * t end
          fun addSeg (i, u, v) =
            let
              val x0 = RealVector.sub (ax, i)
              val x1 = RealVector.sub (ax, i + 1)
              val h = x1 - x0
              val t0 = (u - x0) / h
              val t1 = (v - x0) / h
              val c00 = h * (intH00 t1 - intH00 t0)
              val c10 = h * h * (intH10 t1 - intH10 t0)
              val c01 = h * (intH01 t1 - intH01 t0)
              val c11 = h * h * (intH11 t1 - intH11 t0)
              val () = RealArray.update (w, i, RealArray.sub (w, i) + c00)
              val () = RealArray.update (w, i + 1, RealArray.sub (w, i + 1) + c01)
              val () = List.app (fn (j, m) => RealArray.update (w, j, RealArray.sub (w, j) + c10 * m))
                                (catmullSlopeWeights (ax, i))
              val () = List.app (fn (j, m) => RealArray.update (w, j, RealArray.sub (w, j) + c11 * m))
                                (catmullSlopeWeights (ax, i + 1))
            in
              ()
            end
          fun loop i =
            if i >= n - 1 then ()
            else
              let
                val segLo = if i = 0 then Real.min (a, RealVector.sub (ax, 0)) else RealVector.sub (ax, i)
                val segHi = if i = n - 2 then Real.max (b, RealVector.sub (ax, n - 1)) else RealVector.sub (ax, i + 1)
                val u = Real.max (a, segLo)
                val v = Real.min (b, segHi)
              in
                if v > u then addSeg (i, u, v) else ();
                loop (i + 1)
              end
        in
          loop 0;
          RealArray.vector w
        end
    end

  (* Exact de Boor integral weight vector I[j] = int_a^b B_{j,k}(u) du via suffix sums of B_{r,k+1}. *)
  fun integrateWeightsBspline1d (knots : RealVector.vector, deg : int, n : int, a : real, b : real) : RealVector.vector =
    if deg = 0 then RealVector.fromList [b - a]
    else
      let
        val m = RealVector.length knots
        val lo = RealVector.sub (knots, deg)
        val hi = RealVector.sub (knots, m - deg - 1)
        val wArr = RealArray.array (n, 0.0)
        val invKp1 = 1.0 / Real.fromInt (deg + 1)
        fun addInDomain (u, v) =
          let
            val extKnots = RealVector.tabulate (m + 2, fn i =>
              if i = 0 then RealVector.sub (knots, 0)
              else if i = m + 1 then RealVector.sub (knots, m - 1)
              else RealVector.sub (knots, i - 1))
            val basisKp1 = Spline.bsplineBasis {knots = extKnots, degree = deg + 1, extrap = Spline.ExtrapClamp}
            val bU = basisKp1 u
            val bV = basisKp1 v
            (* Suffix sums U(x)[j] = sum_{r = j + 1}^{n} B_{r, k+1}(x) *)
            fun sweep (j, sufU, sufV) =
              if j < 0 then ()
              else
                let
                  val sU = sufU + RealVector.sub (bU, j + 1)
                  val sV = sufV + RealVector.sub (bV, j + 1)
                  val spanJ = RealVector.sub (knots, j + deg + 1) - RealVector.sub (knots, j)
                in
                  RealArray.update (wArr, j, RealArray.sub (wArr, j) + spanJ * invKp1 * (sV - sU));
                  sweep (j - 1, sU, sV)
                end
          in
            sweep (n - 1, 0.0, 0.0)
          end
        fun addTail (xb, u, v) =
          let
            val tbl = Spline.bsplineBasisAndDerivs
              {knots = knots, degree = deg, maxDeriv = deg, extrap = Spline.ExtrapClamp} xb
            val du = u - xb
            val dv = v - xb
            fun termLoop (mIdx, factMp1, powU, powV) =
              if mIdx > deg then ()
              else
                let
                  val coeff = (powV - powU) / factMp1
                  val row = Vector.sub (tbl, mIdx)
                  fun upd j =
                    if j >= n then ()
                    else
                      (RealArray.update (wArr, j, RealArray.sub (wArr, j) + coeff * RealVector.sub (row, j));
                       upd (j + 1))
                in
                  upd 0;
                  termLoop (mIdx + 1, factMp1 * Real.fromInt (mIdx + 2), powU * du, powV * dv)
                end
          in
            termLoop (0, 1.0, du, dv)
          end
      in
        if b <= lo then addTail (lo, a, b)
        else if a >= hi then addTail (hi, a, b)
        else
          (if a < lo then addTail (lo, a, lo) else ();
           let val u = Real.max (a, lo) val v = Real.min (b, hi)
           in if v > u then addInDomain (u, v) else () end;
           if b > hi then addTail (hi, hi, b) else ());
        RealArray.vector wArr
      end

  fun contractDense (data : RealVector.vector, dims : int vector, axisW : RealVector.vector vector) : real =
    let
      val d = Vector.length dims
      (* Contract sequentially from last axis down to axis 0 for O(totalCells) total work! *)
      fun step (r, curVec) =
        if r < 0 then RealVector.sub (curVec, 0)
        else
          let
            val nr = Vector.sub (dims, r)
            val wr = Vector.sub (axisW, r)
            val outLen = RealVector.length curVec div nr
            val nextVec = RealVector.tabulate (outLen, fn i =>
              let
                val base = i * nr
                fun dot (j, acc) =
                  if j >= nr then acc
                  else dot (j + 1, acc + RealVector.sub (curVec, base + j) * RealVector.sub (wr, j))
              in
                dot (0, 0.0)
              end)
          in
            step (r - 1, nextVec)
          end
    in
      step (d - 1, data)
    end

  fun integrate (g : t, loPt : RealVector.vector, hiPt : RealVector.vector) : real =
    let
      val () = checkPointDim ("InterpGrid.integrate", g, loPt)
      val () = checkPointDim ("InterpGrid.integrate", g, hiPt)
      val d = dim g
      val axVec = #axes g
      (* Canonicalize orientation: track sign if lo_r > hi_r. *)
      fun orient (r, sgn, ls, hs) =
        if r >= d then (sgn, Vector.fromList (List.rev ls), Vector.fromList (List.rev hs))
        else
          let
            val a = RealVector.sub (loPt, r)
            val b = RealVector.sub (hiPt, r)
          in
            if Real.== (a, b) then (0.0, Vector.fromList [], Vector.fromList [])
            else if a < b then orient (r + 1, sgn, a :: ls, b :: hs)
            else orient (r + 1, ~sgn, b :: ls, a :: hs)
          end
      val (sgn, aVec, bVec) = orient (0, 1.0, [], [])
    in
      if Real.== (sgn, 0.0) then 0.0
      else
        let
          fun axisIntWeights (r, a, b) : RealVector.vector =
            let
              val ax = Vector.sub (axVec, r)
              val n = RealVector.length ax
              val domLo = RealVector.sub (ax, 0)
              val domHi = RealVector.sub (ax, n - 1)
              fun coreWeights (u, v) =
                case #eng g of
                  EngNearest _ => integrateWeightsNearest1d (ax, u, v)
                | EngLinear _ => integrateWeightsLinear1d (ax, u, v)
                | EngCatmullRom _ => integrateWeightsCatmull1d (ax, u, v)
                | EngBSpline {knots, degrees, ...} =>
                    integrateWeightsBspline1d (Vector.sub (knots, r), Vector.sub (degrees, r), n, u, v)
              fun pointWeights x =
                let
                  val sw =
                    case #eng g of
                      EngNearest _ => weightsNearest1d (ax, 0, x)
                    | EngLinear _ => weightsLinear1d (ax, 0, x)
                    | EngCatmullRom _ => weightsCatmull1d (ax, 0, x)
                    | EngBSpline {knots, degrees, ...} =>
                        weightsBspline1d (Vector.sub (knots, r), Vector.sub (degrees, r), n, 0, x)
                  val arr = RealArray.array (n, 0.0)
                  val () = List.app (fn (j, w) => RealArray.update (arr, j, RealArray.sub (arr, j) + w)) sw
                in
                  RealArray.vector arr
                end
            in
              case #bounds g of
                BoundsError =>
                  if a < domLo orelse b > domHi then
                    InterpError.fail (InterpError.InvalidInput, "InterpGrid.integrate: integration box outside grid domain")
                  else coreWeights (a, b)
              | BoundsExtrap => coreWeights (a, b)
              | BoundsClamp =>
                  if b <= domLo then
                    let val pw = pointWeights domLo in RealVector.map (fn v => v * (b - a)) pw end
                  else if a >= domHi then
                    let val pw = pointWeights domHi in RealVector.map (fn v => v * (b - a)) pw end
                  else
                    let
                      val u = Real.max (a, domLo)
                      val v = Real.min (b, domHi)
                      val wMid = if v > u then coreWeights (u, v) else RealVector.tabulate (n, fn _ => 0.0)
                      val wL = if a < domLo then RealVector.map (fn x => x * (domLo - a)) (pointWeights domLo)
                               else RealVector.tabulate (n, fn _ => 0.0)
                      val wR = if b > domHi then RealVector.map (fn x => x * (b - domHi)) (pointWeights domHi)
                               else RealVector.tabulate (n, fn _ => 0.0)
                    in
                      RealVector.tabulate (n, fn j =>
                        RealVector.sub (wL, j) + RealVector.sub (wMid, j) + RealVector.sub (wR, j))
                    end
              | BoundsFill _ =>
                  let
                    val u = Real.max (a, domLo)
                    val v = Real.min (b, domHi)
                  in
                    if v > u then coreWeights (u, v) else RealVector.tabulate (n, fn _ => 0.0)
                  end
            end
          val data =
            case #eng g of
              EngNearest v => v
            | EngLinear v => v
            | EngCatmullRom v => v
            | EngBSpline {coeffs, ...} => coeffs
          val boxVol =
            let fun prod (r, acc) = if r >= d then acc else prod (r + 1, acc * (Vector.sub (bVec, r) - Vector.sub (aVec, r)))
            in prod (0, 1.0) end
          val interVol =
            let
              fun prod (r, acc) =
                if r >= d then acc
                else
                  let
                    val ax = Vector.sub (axVec, r)
                    val u = Real.max (Vector.sub (aVec, r), RealVector.sub (ax, 0))
                    val v = Real.min (Vector.sub (bVec, r), RealVector.sub (ax, RealVector.length ax - 1))
                  in
                    prod (r + 1, acc * Real.max (0.0, v - u))
                  end
            in prod (0, 1.0) end
          val axisW = Vector.tabulate (d, fn r => axisIntWeights (r, Vector.sub (aVec, r), Vector.sub (bVec, r)))
          val inVal = contractDense (data, #dims g, axisW)
          val total =
            case #bounds g of
              BoundsFill fillV => inVal + fillV * (boxVol - interVol)
            | _ => inVal
        in
          sgn * total
        end
    end
end
