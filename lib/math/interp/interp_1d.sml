(* One-dimensional advanced interpolation: Berrut-Trefethen barycentric
   Lagrange and Chebyshev, Floater-Hormann pole-free rational, osculatory
   Newton-Hermite, and arbitrary-degree banded B-spline interpolation.

   Implements: INTERP_1D *)
structure Interp1d :> INTERP_1D =
struct
  datatype cheb_node_kind =
      ChebFirstKind
    | ChebSecondKind

  datatype bspline_bc =
      NotAKnot
    | Natural
    | Clamped of real * real
    | Periodic

  datatype repr =
      Barycentric of {
        xs : RealVector.vector,
        ys : RealVector.vector,
        ws : RealVector.vector,
        lo : real,
        hi : real,
        kindTag : string
      }
    | NewtonHermite of {
        zs : RealVector.vector,
        dd : RealVector.vector,
        lo : real,
        hi : real
      }
    | BSpline1d of {
        knots : RealVector.vector,
        coeffs : RealVector.vector,
        degree : int,
        lo : real,
        hi : real,
        periodic : bool
      }
    | WrappedSpline of Spline.t

  type t = repr

  val pi : real = FloatConst.pi

  fun resolveLimits (limOpt : InterpLimits.t option) : InterpLimits.t =
    let
      val lim = Option.getOpt (limOpt, InterpLimits.default)
      val () = InterpLimits.validate lim
    in
      lim
    end

  fun checkAllFinite (whereName : string, v : RealVector.vector) : unit =
    if RealVector.all Real.isFinite v then ()
    else InterpError.fail (InterpError.NonFiniteInput, whereName ^ ": non-finite value in vector")

  fun checkStrictlyIncreasing (whereName : string, xs : RealVector.vector) : unit =
    let
      val n = RealVector.length xs
      fun loop i =
        if i >= n then ()
        else
          let
            val prev = RealVector.sub (xs, i - 1)
            val curr = RealVector.sub (xs, i)
          in
            if Real.== (curr, prev) then
              InterpError.fail (InterpError.DuplicateNodes, whereName ^ ": duplicate node coordinate")
            else if curr < prev then
              InterpError.fail (InterpError.UnsortedNodes, whereName ^ ": nodes must be strictly increasing")
            else loop (i + 1)
          end
    in
      checkAllFinite (whereName, xs);
      loop 1
    end

  fun sortPairs (xs : RealVector.vector, ys : RealVector.vector, whereName : string)
      : RealVector.vector * RealVector.vector =
    let
      val n = RealVector.length xs
      val idxArr = Array.tabulate (n, fn i => i)
      val () = ArraySort.sort (fn (i, j) =>
        Real.compare (RealVector.sub (xs, i), RealVector.sub (xs, j))) idxArr
      val xsSorted = RealVector.tabulate (n, fn k => RealVector.sub (xs, Array.sub (idxArr, k)))
      val ysSorted = RealVector.tabulate (n, fn k => RealVector.sub (ys, Array.sub (idxArr, k)))
      fun checkDup i =
        if i >= n then ()
        else if Real.== (RealVector.sub (xsSorted, i), RealVector.sub (xsSorted, i - 1)) then
          InterpError.fail (InterpError.DuplicateNodes, whereName ^ ": duplicate node coordinate")
        else checkDup (i + 1)
      val () = checkDup 1
    in
      (xsSorted, ysSorted)
    end

  (* ---- Chebyshev Nodes & Barycentric Constructors ---- *)

  fun chebyshevNodes {a : real, b : real, n : int, kind : cheb_node_kind} : RealVector.vector =
    let
      val () =
        if not (Real.isFinite a) orelse not (Real.isFinite b) then
          InterpError.fail (InterpError.NonFiniteInput, "Interp1d.chebyshevNodes: non-finite interval")
        else if a >= b then
          InterpError.fail (InterpError.InvalidConfig, "Interp1d.chebyshevNodes: require a < b")
        else ()
      val mid = 0.5 * (a + b)
      val half = 0.5 * (b - a)
    in
      case kind of
        ChebFirstKind =>
          let
            val () =
              if n < 1 then
                InterpError.fail (InterpError.InvalidConfig, "Interp1d.chebyshevNodes: require n >= 1")
              else ()
            val denom = Real.fromInt (2 * n)
          in
            RealVector.tabulate (n, fn j =>
              let val theta = (Real.fromInt (2 * j + 1) * pi) / denom
              in mid - half * Math.cos theta end)
          end
      | ChebSecondKind =>
          let
            val () =
              if n < 2 then
                InterpError.fail (InterpError.InvalidConfig, "Interp1d.chebyshevNodes: require n >= 2 for ChebSecondKind")
              else ()
            val denom = Real.fromInt (n - 1)
          in
            RealVector.tabulate (n, fn j =>
              if j = 0 then a
              else if j = n - 1 then b
              else
                let val theta = (Real.fromInt j * pi) / denom
                in mid - half * Math.cos theta end)
          end
    end

  fun barycentricLagrange {xs : RealVector.vector, ys : RealVector.vector, limits : InterpLimits.t option} : t =
    let
      val lim = resolveLimits limits
      val n = RealVector.length xs
      val () =
        if n < 1 then
          InterpError.fail (InterpError.InsufficientData, "Interp1d.barycentricLagrange: require at least 1 node")
        else if RealVector.length ys <> n then
          InterpError.fail (InterpError.InvalidInput, "Interp1d.barycentricLagrange: xs and ys length mismatch")
        else if n > #maxNodes lim then
          InterpError.fail (InterpError.LimitExceeded, "Interp1d.barycentricLagrange: node count exceeds maxNodes")
        else ()
      val () = checkAllFinite ("Interp1d.barycentricLagrange", xs)
      val () = checkAllFinite ("Interp1d.barycentricLagrange", ys)
      val (xsS, ysS) = sortPairs (xs, ys, "Interp1d.barycentricLagrange")
      val lo = RealVector.sub (xsS, 0)
      val hi = RealVector.sub (xsS, n - 1)
      val ws =
        if n = 1 then RealVector.fromList [1.0]
        else
          let
            (* Compute log-magnitude of product |x_j - x_k| for overflow-free weights. *)
            val logProd = RealArray.array (n, 0.0)
            fun fillLog j =
              if j >= n then ()
              else
                let
                  val xj = RealVector.sub (xsS, j)
                  fun inner (k, acc) =
                    if k >= n then acc
                    else if k = j then inner (k + 1, acc)
                    else inner (k + 1, acc + Math.ln (Real.abs (xj - RealVector.sub (xsS, k))))
                in
                  RealArray.update (logProd, j, inner (0, 0.0));
                  fillLog (j + 1)
                end
            val () = fillLog 0
            fun findMin (j, m) =
              if j >= n then m
              else findMin (j + 1, Real.min (m, RealArray.sub (logProd, j)))
            val minLog = findMin (1, RealArray.sub (logProd, 0))
          in
            RealVector.tabulate (n, fn j =>
              let
                val sgn = if (n - 1 - j) mod 2 = 0 then 1.0 else ~1.0
              in
                sgn * Math.exp (minLog - RealArray.sub (logProd, j))
              end)
          end
    in
      Barycentric {xs = xsS, ys = ysS, ws = ws, lo = lo, hi = hi, kindTag = "barycentric-lagrange"}
    end

  fun barycentricChebyshev {a : real, b : real, ys : RealVector.vector,
                            kind : cheb_node_kind, limits : InterpLimits.t option} : t =
    let
      val lim = resolveLimits limits
      val n = RealVector.length ys
      val () =
        if n > #maxNodes lim then
          InterpError.fail (InterpError.LimitExceeded, "Interp1d.barycentricChebyshev: node count exceeds maxNodes")
        else ()
      val () = checkAllFinite ("Interp1d.barycentricChebyshev", ys)
      val xs = chebyshevNodes {a = a, b = b, n = n, kind = kind}
      val ws =
        case kind of
          ChebFirstKind =>
            let val denom = Real.fromInt (2 * n)
            in
              RealVector.tabulate (n, fn j =>
                let
                  val sgn = if j mod 2 = 0 then 1.0 else ~1.0
                  val theta = (Real.fromInt (2 * j + 1) * pi) / denom
                in
                  sgn * Math.sin theta
                end)
            end
        | ChebSecondKind =>
            RealVector.tabulate (n, fn j =>
              let
                val sgn = if j mod 2 = 0 then 1.0 else ~1.0
                val delta = if j = 0 orelse j = n - 1 then 0.5 else 1.0
              in
                sgn * delta
              end)
    in
      Barycentric {xs = xs, ys = ys, ws = ws, lo = a, hi = b, kindTag = "barycentric-chebyshev"}
    end

  fun barycentricRational {xs : RealVector.vector, ys : RealVector.vector,
                           order : int, limits : InterpLimits.t option} : t =
    let
      val lim = resolveLimits limits
      val n = RealVector.length xs
      val () =
        if n < 1 then
          InterpError.fail (InterpError.InsufficientData, "Interp1d.barycentricRational: require at least 1 node")
        else if RealVector.length ys <> n then
          InterpError.fail (InterpError.InvalidInput, "Interp1d.barycentricRational: xs and ys length mismatch")
        else if n > #maxNodes lim then
          InterpError.fail (InterpError.LimitExceeded, "Interp1d.barycentricRational: node count exceeds maxNodes")
        else if order < 0 orelse order >= n then
          InterpError.fail (InterpError.InvalidConfig, "Interp1d.barycentricRational: require 0 <= order < length xs")
        else if order > #maxDegree lim then
          InterpError.fail (InterpError.LimitExceeded, "Interp1d.barycentricRational: order exceeds maxDegree")
        else ()
      val () = checkStrictlyIncreasing ("Interp1d.barycentricRational", xs)
      val () = checkAllFinite ("Interp1d.barycentricRational", ys)
      val lo = RealVector.sub (xs, 0)
      val hi = RealVector.sub (xs, n - 1)
      val span = hi - lo
      val scale = if span > 0.0 then span / 4.0 else 1.0
      val invScale = 1.0 / scale
      (* Floater-Hormann (2007): w_k = (-1)^(k - d) * sum_{i=max(0,k-d)}^{min(n-1-d,k)} prod_{j=i, j<>k}^{i+d} 1/|x_k - x_j| *)
      val wArr = RealArray.array (n, 0.0)
      fun fillW k =
        if k >= n then ()
        else
          let
            val xk = RealVector.sub (xs, k)
            val iStart = Int.max (0, k - order)
            val iEnd = Int.min (n - 1 - order, k)
            fun sumTerms (i, acc) =
              if i > iEnd then acc
              else
                let
                  fun prodLoop (j, p) =
                    if j > i + order then p
                    else if j = k then prodLoop (j + 1, p)
                    else
                      let val diff = Real.abs (xk - RealVector.sub (xs, j)) * invScale
                      in prodLoop (j + 1, p / diff) end
                in
                  sumTerms (i + 1, acc + prodLoop (i, 1.0))
                end
            val mag = sumTerms (iStart, 0.0)
            val sgn = if Int.abs (k - order) mod 2 = 0 then 1.0 else ~1.0
          in
            RealArray.update (wArr, k, sgn * mag);
            fillW (k + 1)
          end
      val () = fillW 0
      fun maxW (i, m) =
        if i >= n then m else maxW (i + 1, Real.max (m, Real.abs (RealArray.sub (wArr, i))))
      val mW = maxW (0, 0.0)
      val ws =
        if mW > 0.0 andalso Real.isFinite mW then
          RealVector.tabulate (n, fn k => RealArray.sub (wArr, k) / mW)
        else
          InterpError.fail (InterpError.SingularSystem, "Interp1d.barycentricRational: degenerate node spacing")
    in
      Barycentric {xs = xs, ys = ys, ws = ws, lo = lo, hi = hi, kindTag = "floater-hormann"}
    end

  (* ---- Osculatory Newton-Hermite Interpolation (`e01ae`) ---- *)

  fun hermite {nodes : {x : real, derivs : RealVector.vector} vector, limits : InterpLimits.t option} : t =
    let
      val lim = resolveLimits limits
      val m = Vector.length nodes
      val () =
        if m < 1 then
          InterpError.fail (InterpError.InsufficientData, "Interp1d.hermite: require at least 1 node")
        else ()
      (* Validate finiteness, non-empty derivs, and total confluent order. *)
      fun countAndCheck (i, total) =
        if i >= m then total
        else
          let
            val {x, derivs} = Vector.sub (nodes, i)
            val dLen = RealVector.length derivs
          in
            if not (Real.isFinite x) then
              InterpError.fail (InterpError.NonFiniteInput, "Interp1d.hermite: non-finite node x")
            else if dLen < 1 then
              InterpError.fail (InterpError.InvalidInput, "Interp1d.hermite: each node requires at least f(x)")
            else
              (checkAllFinite ("Interp1d.hermite", derivs);
               countAndCheck (i + 1, total + dLen))
          end
      val totalN = countAndCheck (0, 0)
      val () =
        if totalN > #maxNodes lim then
          InterpError.fail (InterpError.LimitExceeded, "Interp1d.hermite: total conditions exceed maxNodes")
        else if totalN - 1 > #maxDegree lim then
          InterpError.fail (InterpError.LimitExceeded, "Interp1d.hermite: polynomial degree exceeds maxDegree")
        else ()
      (* Sort distinct nodes ascending by x. *)
      val idxArr = Array.tabulate (m, fn i => i)
      val () = ArraySort.sort (fn (i, j) =>
        Real.compare (#x (Vector.sub (nodes, i)), #x (Vector.sub (nodes, j)))) idxArr
      val sortedNodes = Vector.tabulate (m, fn k => Vector.sub (nodes, Array.sub (idxArr, k)))
      fun checkDistinct i =
        if i >= m then ()
        else if Real.== (#x (Vector.sub (sortedNodes, i)), #x (Vector.sub (sortedNodes, i - 1))) then
          InterpError.fail (InterpError.DuplicateNodes, "Interp1d.hermite: duplicate node coordinate")
        else checkDistinct (i + 1)
      val () = checkDistinct 1
      val lo = #x (Vector.sub (sortedNodes, 0))
      val hi = #x (Vector.sub (sortedNodes, m - 1))

      (* Expand confluent nodes zs[0..totalN-1] and source node ids. *)
      val zsArr = RealArray.array (totalN, 0.0)
      val srcArr = Array.array (totalN, 0)
      val tbl = RealArray.array (totalN, 0.0)
      fun fillExpand (nodeIdx, pos) =
        if nodeIdx >= m then ()
        else
          let
            val {x, derivs} = Vector.sub (sortedNodes, nodeIdx)
            val dLen = RealVector.length derivs
            val y0 = RealVector.sub (derivs, 0)
            fun rep (r, p) =
              if r >= dLen then p
              else
                (RealArray.update (zsArr, p, x);
                 Array.update (srcArr, p, nodeIdx);
                 RealArray.update (tbl, p, y0);
                 rep (r + 1, p + 1))
          in
            fillExpand (nodeIdx + 1, rep (0, pos))
          end
      val () = fillExpand (0, 0)

      (* Build Newton divided differences in-place: after column k, tbl[i] = f[z_{i-k}, ..., z_i]. *)
      fun buildCols (k, factK) =
        if k >= totalN then ()
        else
          let
            val nextFact = factK * Real.fromInt k
            fun sweep i =
              if i < k then ()
              else
                let
                  val sLeft = Array.sub (srcArr, i - k)
                  val sRight = Array.sub (srcArr, i)
                  val v =
                    if sLeft = sRight then
                      let val {derivs, ...} = Vector.sub (sortedNodes, sRight)
                      in RealVector.sub (derivs, k) / nextFact end
                    else
                      (RealArray.sub (tbl, i) - RealArray.sub (tbl, i - 1))
                      / (RealArray.sub (zsArr, i) - RealArray.sub (zsArr, i - k))
                in
                  if not (Real.isFinite v) then
                    InterpError.fail (InterpError.SingularSystem, "Interp1d.hermite: non-finite divided difference")
                  else
                    (RealArray.update (tbl, i, v);
                     sweep (i - 1))
                end
          in
            sweep (totalN - 1);
            buildCols (k + 1, nextFact)
          end
      val () = buildCols (1, 1.0)
    in
      NewtonHermite {
        zs = RealArray.vector zsArr,
        dd = RealArray.vector tbl,
        lo = lo,
        hi = hi
      }
    end

  (* ---- Arbitrary-Degree Interpolating B-Splines (`bsplineInterp`) ---- *)

  fun solveBandedReal (kl : int, ku : int, n : int, abArr : RealArray.array, rhs : RealVector.vector)
      : RealVector.vector =
    let
      val ab = Tensor.fromRealVector ([kl + ku + 1, n], RealArray.vector abArr)
      val b = Tensor.fromRealVector ([n], rhs)
      val sol =
        Lapack.solveBanded {kl = kl, ku = ku, ab = ab, rhs = b}
        handle TensorError.Error _ =>
                 InterpError.fail (InterpError.SingularSystem, "Interp1d.bsplineInterp: singular collocation system")
    in
      Tensor.toRealVector sol
    end

  fun bsplineInterp {xs : RealVector.vector, ys : RealVector.vector,
                     degree : int, bc : bspline_bc, limits : InterpLimits.t option} : t =
    let
      val lim = resolveLimits limits
      val n = RealVector.length xs
      val () =
        if RealVector.length ys <> n then
          InterpError.fail (InterpError.InvalidInput, "Interp1d.bsplineInterp: xs and ys length mismatch")
        else if degree < 1 then
          InterpError.fail (InterpError.InvalidConfig, "Interp1d.bsplineInterp: degree must be >= 1")
        else if degree > #maxDegree lim then
          InterpError.fail (InterpError.LimitExceeded, "Interp1d.bsplineInterp: degree exceeds maxDegree")
        else if n < degree + 1 then
          InterpError.fail (InterpError.InsufficientData, "Interp1d.bsplineInterp: require at least degree + 1 nodes")
        else if n > #maxNodes lim then
          InterpError.fail (InterpError.LimitExceeded, "Interp1d.bsplineInterp: node count exceeds maxNodes")
        else ()
      val () = checkStrictlyIncreasing ("Interp1d.bsplineInterp", xs)
      val () = checkAllFinite ("Interp1d.bsplineInterp", ys)
      val lo = RealVector.sub (xs, 0)
      val hi = RealVector.sub (xs, n - 1)
      val k = degree

      fun packAndSolve (knots : RealVector.vector, nBasis : int,
                        rows : (int * RealVector.vector * real) list) : RealVector.vector =
        let
          val () =
            if RealVector.length knots > #maxKnots lim then
              InterpError.fail (InterpError.LimitExceeded, "Interp1d.bsplineInterp: knot count exceeds maxKnots")
            else ()
          (* Determine exact kl and ku across all rows. *)
          val (kl, ku) =
            List.foldl (fn ((r, rowVec, _), (curKl, curKu)) =>
              let
                fun scan (c, l, u) =
                  if c >= nBasis then (l, u)
                  else if Real.== (RealVector.sub (rowVec, c), 0.0) then scan (c + 1, l, u)
                  else scan (c + 1, Int.max (l, r - c), Int.max (u, c - r))
              in
                scan (0, curKl, curKu)
              end) (0, 0) rows
          val ld = kl + ku + 1
          val abArr = RealArray.array (ld * nBasis, 0.0)
          val rhsArr = RealArray.array (nBasis, 0.0)
          val () =
            List.app (fn (r, rowVec, rhsVal) =>
              let
                val cStart = Int.max (0, r - kl)
                val cEnd = Int.min (nBasis - 1, r + ku)
                fun fill c =
                  if c > cEnd then ()
                  else
                    (RealArray.update (abArr, (ku + r - c) * nBasis + c, RealVector.sub (rowVec, c));
                     fill (c + 1))
              in
                fill cStart;
                RealArray.update (rhsArr, r, rhsVal)
              end) rows
        in
          solveBandedReal (kl, ku, nBasis, abArr, RealArray.vector rhsArr)
        end
    in
      case bc of
        NotAKnot =>
          let
            val nInt = n - k - 1
            val interior =
              if nInt <= 0 then RealVector.fromList []
              else if k mod 2 = 1 then
                let val r = (k + 1) div 2
                in RealVector.tabulate (nInt, fn j => RealVector.sub (xs, r + j)) end
              else
                let val r = k div 2
                in RealVector.tabulate (nInt, fn j =>
                     0.5 * (RealVector.sub (xs, r + j) + RealVector.sub (xs, r + j + 1))) end
            val knots = Spline.clampedKnotVector {interiorKnots = interior, degree = k, lo = lo, hi = hi}
            val basisFn = Spline.bsplineBasis {knots = knots, degree = k, extrap = Spline.ExtrapClamp}
            val rows = List.tabulate (n, fn i => (i, basisFn (RealVector.sub (xs, i)), RealVector.sub (ys, i)))
            val coeffs = packAndSolve (knots, n, rows)
          in
            BSpline1d {knots = knots, coeffs = coeffs, degree = k, lo = lo, hi = hi, periodic = false}
          end
      | Clamped (dLo, dHi) =>
          let
            val () =
              if not (Real.isFinite dLo) orelse not (Real.isFinite dHi) then
                InterpError.fail (InterpError.NonFiniteInput, "Interp1d.bsplineInterp: non-finite clamped derivatives")
              else if k < 2 then
                InterpError.fail (InterpError.InvalidConfig, "Interp1d.bsplineInterp: Clamped BC requires degree >= 2")
              else ()
            val nInt = n - k + 1
            val interior =
              if nInt <= 0 then RealVector.fromList []
              else if k = 3 then
                RealVector.tabulate (n - 2, fn j => RealVector.sub (xs, j + 1))
              else if k mod 2 = 1 then
                let val r = (k - 1) div 2
                in RealVector.tabulate (nInt, fn j => RealVector.sub (xs, r + j)) end
              else
                let val r = (k - 2) div 2
                in RealVector.tabulate (nInt, fn j =>
                     0.5 * (RealVector.sub (xs, r + j) + RealVector.sub (xs, r + j + 1))) end
            val knots = Spline.clampedKnotVector {interiorKnots = interior, degree = k, lo = lo, hi = hi}
            val nBasis = RealVector.length knots - k - 1
            val bdFn = Spline.bsplineBasisAndDerivs {knots = knots, degree = k, maxDeriv = 1, extrap = Spline.ExtrapClamp}
            val loTbl = bdFn lo
            val hiTbl = bdFn hi
            val midRows =
              List.tabulate (n - 2, fn idx =>
                let val i = idx + 1
                in (i + 1, Vector.sub (bdFn (RealVector.sub (xs, i)), 0), RealVector.sub (ys, i)) end)
            val rows =
              (0, Vector.sub (loTbl, 0), RealVector.sub (ys, 0))
              :: (1, Vector.sub (loTbl, 1), dLo)
              :: (midRows @ [(n, Vector.sub (hiTbl, 1), dHi),
                             (n + 1, Vector.sub (hiTbl, 0), RealVector.sub (ys, n - 1))])
            val coeffs = packAndSolve (knots, nBasis, rows)
          in
            BSpline1d {knots = knots, coeffs = coeffs, degree = k, lo = lo, hi = hi, periodic = false}
          end
      | Natural =>
          let
            val () =
              if k < 3 orelse k mod 2 = 0 then
                InterpError.fail (InterpError.InvalidConfig, "Interp1d.bsplineInterp: Natural BC requires odd degree >= 3")
              else ()
            val r = (k + 1) div 2
            val nExtraSide = r - 1
            val interior = RealVector.tabulate (n - 2, fn j => RealVector.sub (xs, j + 1))
            val knots = Spline.clampedKnotVector {interiorKnots = interior, degree = k, lo = lo, hi = hi}
            val nBasis = RealVector.length knots - k - 1
            val maxOrder = 2 * r - 2
            val bdFn = Spline.bsplineBasisAndDerivs {knots = knots, degree = k, maxDeriv = maxOrder, extrap = Spline.ExtrapClamp}
            val loTbl = bdFn lo
            val hiTbl = bdFn hi
            val leftRows =
              List.tabulate (nExtraSide, fn idx => (idx, Vector.sub (loTbl, r + idx), 0.0))
            val midRows =
              List.tabulate (n, fn i =>
                (nExtraSide + i, Vector.sub (bdFn (RealVector.sub (xs, i)), 0), RealVector.sub (ys, i)))
            val rightRows =
              List.tabulate (nExtraSide, fn idx => (nExtraSide + n + idx, Vector.sub (hiTbl, r + idx), 0.0))
            val coeffs = packAndSolve (knots, nBasis, leftRows @ midRows @ rightRows)
          in
            BSpline1d {knots = knots, coeffs = coeffs, degree = k, lo = lo, hi = hi, periodic = false}
          end
      | Periodic =>
          let
            val y0 = RealVector.sub (ys, 0)
            val yLast = RealVector.sub (ys, n - 1)
            val tol = 1.0e~10 * Real.max (1.0, Real.max (Real.abs y0, Real.abs yLast))
            val () =
              if Real.abs (y0 - yLast) > tol then
                InterpError.fail (InterpError.InvalidInput, "Interp1d.bsplineInterp: Periodic BC requires ys[0] = ys[n-1]")
              else ()
            val interior = RealVector.tabulate (n - 2, fn j => RealVector.sub (xs, j + 1))
            val knots = Spline.clampedKnotVector {interiorKnots = interior, degree = k, lo = lo, hi = hi}
            val nBasis = RealVector.length knots - k - 1
            val () =
              if RealVector.length knots > #maxKnots lim then
                InterpError.fail (InterpError.LimitExceeded, "Interp1d.bsplineInterp: knot count exceeds maxKnots")
              else ()
            val bdFn = Spline.bsplineBasisAndDerivs {knots = knots, degree = k, maxDeriv = k - 1, extrap = Spline.ExtrapClamp}
            val loTbl = bdFn lo
            val hiTbl = bdFn hi
            (* nBasis = n + k - 1 equations: n value equations + (k - 1) periodic derivative matches. *)
            val matArr = RealArray.array (nBasis * nBasis, 0.0)
            val rhsArr = RealArray.array (nBasis, 0.0)
            fun fillVal i =
              if i >= n then ()
              else
                let
                  val row = Vector.sub (bdFn (RealVector.sub (xs, i)), 0)
                  fun cp j =
                    if j >= nBasis then ()
                    else (RealArray.update (matArr, i * nBasis + j, RealVector.sub (row, j)); cp (j + 1))
                in
                  cp 0;
                  RealArray.update (rhsArr, i, RealVector.sub (ys, i));
                  fillVal (i + 1)
                end
            val () = fillVal 0
            fun fillPer d =
              if d >= k then ()
              else
                let
                  val rowIdx = n + d - 1
                  val rLo = Vector.sub (loTbl, d)
                  val rHi = Vector.sub (hiTbl, d)
                  fun cp j =
                    if j >= nBasis then ()
                    else (RealArray.update (matArr, rowIdx * nBasis + j,
                            RealVector.sub (rLo, j) - RealVector.sub (rHi, j));
                          cp (j + 1))
                in
                  cp 0;
                  RealArray.update (rhsArr, rowIdx, 0.0);
                  fillPer (d + 1)
                end
            val () = fillPer 1
            val aT = Tensor.fromRealVector ([nBasis, nBasis], RealArray.vector matArr)
            val bT = Tensor.fromRealVector ([nBasis], RealArray.vector rhsArr)
            val sol =
              Lapack.solve (aT, bT)
              handle TensorError.Error _ =>
                       InterpError.fail (InterpError.SingularSystem, "Interp1d.bsplineInterp: singular periodic system")
          in
            BSpline1d {knots = knots, coeffs = Tensor.toRealVector sol, degree = k, lo = lo, hi = hi, periodic = true}
          end
    end

  fun fromSpline (s : Spline.t) : t = WrappedSpline s

  (* ---- Evaluation, Higher-Order Derivatives, and Integration ---- *)

  fun domain (p : t) : real * real =
    case p of
      Barycentric {lo, hi, ...} => (lo, hi)
    | NewtonHermite {lo, hi, ...} => (lo, hi)
    | BSpline1d {lo, hi, ...} => (lo, hi)
    | WrappedSpline s => Spline.domain s

  fun kindName (p : t) : string =
    case p of
      Barycentric {kindTag, ...} => kindTag
    | NewtonHermite _ => "newton-hermite"
    | BSpline1d {degree, ...} => "bspline-deg" ^ Int.toString degree
    | WrappedSpline _ => "cubic-spline"

  fun findExactNode (xs : RealVector.vector, x : real) : int option =
    let
      val n = RealVector.length xs
      val idx = BinarySearch.partitionPoint (fn i => RealVector.sub (xs, i) < x) (0, n)
      val scale = Real.max (1.0, Real.abs x)
      val eps = 1.0e~15 * scale
    in
      if idx < n andalso Real.abs (RealVector.sub (xs, idx) - x) <= eps then SOME idx
      else if idx > 0 andalso Real.abs (RealVector.sub (xs, idx - 1) - x) <= eps then SOME (idx - 1)
      else NONE
    end

  fun evalBary (xs, ys, ws, x) : real =
    case findExactNode (xs, x) of
      SOME idx => RealVector.sub (ys, idx)
    | NONE =>
        let
          val n = RealVector.length xs
          fun loop (j, num, den) =
            if j >= n then num / den
            else
              let
                val t = RealVector.sub (ws, j) / (x - RealVector.sub (xs, j))
              in
                loop (j + 1, num + t * RealVector.sub (ys, j), den + t)
              end
        in
          loop (0, 0.0, 0.0)
        end

  (* Exact Schneider-Werner recursive derivative of arbitrary order for any barycentric rational/Lagrange form. *)
  fun derivOrderBary (xs, ys, ws, order : int, x : real) : real =
    if order = 0 then evalBary (xs, ys, ws, x)
    else
      let
        val n = RealVector.length xs
      in
        if n <= 1 then 0.0
        else
          case findExactNode (xs, x) of
            SOME idx =>
              let
                val xi = RealVector.sub (xs, idx)
                val yi = RealVector.sub (ys, idx)
                val wi = RealVector.sub (ws, idx)
                val phi = RealArray.tabulate (n, fn j =>
                  if j = idx then 0.0
                  else (yi - RealVector.sub (ys, j)) / (xi - RealVector.sub (xs, j)))
                fun step (k, curDeriv) =
                  if k > order then curDeriv
                  else
                    let
                      val rk = Real.fromInt k
                      fun sumJ (j, acc) =
                        if j >= n then acc
                        else if j = idx then sumJ (j + 1, acc)
                        else sumJ (j + 1, acc + RealVector.sub (ws, j) * RealArray.sub (phi, j))
                      val dk = ~(rk / wi) * sumJ (0, 0.0)
                      fun updPhi j =
                        if j >= n then ()
                        else if j = idx then updPhi (j + 1)
                        else
                          (RealArray.update (phi, j,
                             (dk - rk * RealArray.sub (phi, j)) / (xi - RealVector.sub (xs, j)));
                           updPhi (j + 1))
                    in
                      if k < order then updPhi 0 else ();
                      step (k + 1, dk)
                    end
              in
                step (1, yi)
              end
          | NONE =>
              let
                val px = evalBary (xs, ys, ws, x)
                val psi = RealArray.tabulate (n, fn j =>
                  (px - RealVector.sub (ys, j)) / (x - RealVector.sub (xs, j)))
                fun sumS0 (j, acc) =
                  if j >= n then acc
                  else sumS0 (j + 1, acc + RealVector.sub (ws, j) / (x - RealVector.sub (xs, j)))
                val s0 = sumS0 (0, 0.0)
                fun step (k, curDeriv) =
                  if k > order then curDeriv
                  else
                    let
                      val rk = Real.fromInt k
                      fun sumNum (j, acc) =
                        if j >= n then acc
                        else sumNum (j + 1, acc + RealVector.sub (ws, j) * RealArray.sub (psi, j) / (x - RealVector.sub (xs, j)))
                      val dk = (rk * sumNum (0, 0.0)) / s0
                      fun updPsi j =
                        if j >= n then ()
                        else
                          (RealArray.update (psi, j,
                             (dk - rk * RealArray.sub (psi, j)) / (x - RealVector.sub (xs, j)));
                           updPsi (j + 1))
                    in
                      if k < order then updPsi 0 else ();
                      step (k + 1, dk)
                    end
              in
                step (1, px)
              end
      end

  fun derivOrderHermite (zs, dd, order : int, x : real) : real =
    let
      val n = RealVector.length dd
    in
      if order >= n then 0.0
      else if order = 0 then
        let
          fun horner (k, acc) =
            if k < 0 then acc
            else horner (k - 1, acc * (x - RealVector.sub (zs, k)) + RealVector.sub (dd, k))
        in
          horner (n - 2, RealVector.sub (dd, n - 1))
        end
      else
        let
          val a = RealArray.array (order + 1, 0.0)
          val () = RealArray.update (a, 0, RealVector.sub (dd, n - 1))
          fun outer k =
            if k < 0 then ()
            else
              let
                val dx = x - RealVector.sub (zs, k)
                fun inner m =
                  if m < 1 then ()
                  else
                    (RealArray.update (a, m, RealArray.sub (a, m) * dx + RealArray.sub (a, m - 1));
                     inner (m - 1))
              in
                inner order;
                RealArray.update (a, 0, RealArray.sub (a, 0) * dx + RealVector.sub (dd, k));
                outer (k - 1)
              end
          val () = outer (n - 2)
          fun fact (m, acc) = if m <= 1 then acc else fact (m - 1, acc * Real.fromInt m)
        in
          fact (order, 1.0) * RealArray.sub (a, order)
        end
    end

  (* Evaluate B-spline basis and derivatives at x; extrapolates smoothly using boundary polynomial outside [lo, hi]. *)
  fun evalBsplineSmooth (knots : RealVector.vector, coeffs : RealVector.vector,
                         degree : int, lo : real, hi : real, periodic : bool,
                         order : int, x : real) : real =
    let
      val xEff =
        if periodic andalso (x < lo orelse x > hi) then
          let
            val span = hi - lo
            val w = x - Real.realFloor ((x - lo) / span) * span
          in
            if w < lo orelse w >= hi then lo else w
          end
        else x
    in
      if order > degree then 0.0
      else if xEff >= lo andalso xEff <= hi then
        let
          val tbl = Spline.bsplineBasisAndDerivs
            {knots = knots, degree = degree, maxDeriv = order, extrap = Spline.ExtrapClamp} xEff
          val row = Vector.sub (tbl, order)
          val n = RealVector.length coeffs
          fun dot (j, acc) =
            if j >= n then acc else dot (j + 1, acc + RealVector.sub (coeffs, j) * RealVector.sub (row, j))
        in
          dot (0, 0.0)
        end
      else
        (* Smooth polynomial extrapolation via exact Taylor expansion of boundary piece at lo or hi. *)
        let
          val xb = if xEff < lo then lo else hi
          val dx = xEff - xb
          val tbl = Spline.bsplineBasisAndDerivs
            {knots = knots, degree = degree, maxDeriv = degree, extrap = Spline.ExtrapClamp} xb
          val n = RealVector.length coeffs
          fun derivAtB d =
            let
              val row = Vector.sub (tbl, d)
              fun dot (j, acc) =
                if j >= n then acc else dot (j + 1, acc + RealVector.sub (coeffs, j) * RealVector.sub (row, j))
            in
              dot (0, 0.0)
            end
          fun taylor (m, powDx, factM, acc) =
            if m + order > degree then acc
            else
              let
                val term = derivAtB (m + order) * powDx / factM
              in
                taylor (m + 1, powDx * dx, factM * Real.fromInt (m + 1), acc + term)
              end
        in
          taylor (0, 1.0, 1.0, 0.0)
        end
    end

  fun eval (p : t, x : real) : real =
    let
      val () =
        if Real.isFinite x then ()
        else InterpError.fail (InterpError.NonFiniteInput, "Interp1d.eval: non-finite evaluation point")
    in
      case p of
        Barycentric {xs, ys, ws, ...} => evalBary (xs, ys, ws, x)
      | NewtonHermite {zs, dd, ...} => derivOrderHermite (zs, dd, 0, x)
      | BSpline1d {knots, coeffs, degree, lo, hi, periodic} =>
          evalBsplineSmooth (knots, coeffs, degree, lo, hi, periodic, 0, x)
      | WrappedSpline s => Spline.eval (s, x)
    end

  fun evalBatch (p : t, xs : Tensor.f64) : Tensor.f64 =
    let
      val shp = Tensor.shape xs
      val flat = Tensor.toRealVector xs
      val n = RealVector.length flat
      val out = RealVector.tabulate (n, fn i => eval (p, RealVector.sub (flat, i)))
    in
      Tensor.fromRealVector (shp, out)
    end

  fun derivOrder (p : t, order : int, x : real) : real =
    let
      val () =
        if order < 0 then
          InterpError.fail (InterpError.InvalidConfig, "Interp1d.derivOrder: order must be non-negative")
        else if not (Real.isFinite x) then
          InterpError.fail (InterpError.NonFiniteInput, "Interp1d.derivOrder: non-finite evaluation point")
        else ()
    in
      case p of
        Barycentric {xs, ys, ws, ...} => derivOrderBary (xs, ys, ws, order, x)
      | NewtonHermite {zs, dd, ...} => derivOrderHermite (zs, dd, order, x)
      | BSpline1d {knots, coeffs, degree, lo, hi, periodic} =>
          evalBsplineSmooth (knots, coeffs, degree, lo, hi, periodic, order, x)
      | WrappedSpline s =>
          if order = 0 then Spline.eval (s, x)
          else if order = 1 then Spline.deriv (s, x)
          else if order = 2 then Spline.secondDeriv (s, x)
          else if order = 3 then
            let
              val (lo, hi) = Spline.domain s
              val h = 1.0e~4 * Real.max (1.0, hi - lo)
              val xm = if x + h > hi then x - h else x
            in
              (Spline.secondDeriv (s, xm + h) - Spline.secondDeriv (s, xm)) / h
            end
          else 0.0
    end

  fun deriv (p : t, x : real) : real = derivOrder (p, 1, x)

  (* Exact de Boor antiderivative of a clamped degree-k B-spline on [lo, hi], plus exact boundary polynomial tails. *)
  fun integrateBspline (knots, coeffs, degree, lo, hi, periodic, a, b) : real =
    if Real.== (a, b) then 0.0
    else if a > b then ~(integrateBspline (knots, coeffs, degree, lo, hi, periodic, b, a))
    else
      let
        val m = RealVector.length knots
        val n = RealVector.length coeffs
        val extKnots = RealVector.tabulate (m + 2, fn i =>
          if i = 0 then RealVector.sub (knots, 0)
          else if i = m + 1 then RealVector.sub (knots, m - 1)
          else RealVector.sub (knots, i - 1))
        val antiCoeffs = RealArray.array (n + 1, 0.0)
        val invKp1 = 1.0 / Real.fromInt (degree + 1)
        fun buildAnti j =
          if j >= n then ()
          else
            let
              val spanJ = RealVector.sub (knots, j + degree + 1) - RealVector.sub (knots, j)
              val prev = RealArray.sub (antiCoeffs, j)
            in
              RealArray.update (antiCoeffs, j + 1, prev + RealVector.sub (coeffs, j) * spanJ * invKp1);
              buildAnti (j + 1)
            end
        val () = buildAnti 0
        val basisKp1 = Spline.bsplineBasis {knots = extKnots, degree = degree + 1, extrap = Spline.ExtrapClamp}
        fun evalAntiIn x =
          let
            val row = basisKp1 x
            fun dot (r, acc) =
              if r > n then acc else dot (r + 1, acc + RealArray.sub (antiCoeffs, r) * RealVector.sub (row, r))
          in
            dot (0, 0.0)
          end
        fun intInDomain (u, v) = evalAntiIn v - evalAntiIn u
        fun intBoundaryTail (xb, u, v) =
          (* Integrate degree-k Taylor polynomial around xb from u to v. *)
          let
            val tbl = Spline.bsplineBasisAndDerivs
              {knots = knots, degree = degree, maxDeriv = degree, extrap = Spline.ExtrapClamp} xb
            fun derivAt d =
              let
                val row = Vector.sub (tbl, d)
                fun dot (j, acc) =
                  if j >= n then acc else dot (j + 1, acc + RealVector.sub (coeffs, j) * RealVector.sub (row, j))
              in dot (0, 0.0) end
            val du = u - xb
            val dv = v - xb
            fun sumLoop (mIdx, factMp1, powU, powV, acc) =
              if mIdx > degree then acc
              else
                let val term = derivAt mIdx * (powV - powU) / factMp1
                in sumLoop (mIdx + 1, factMp1 * Real.fromInt (mIdx + 2), powU * du, powV * dv, acc + term) end
          in
            sumLoop (0, 1.0, du, dv, 0.0)
          end
      in
        if periodic then
          let
            val span = hi - lo
            val kA = Real.realFloor ((a - lo) / span)
            val kB = Real.realFloor ((b - lo) / span)
            val fullCycles = kB - kA
            val aW = a - kA * span
            val bW = b - kB * span
            val perInt = intInDomain (lo, hi)
          in
            fullCycles * perInt + intInDomain (lo, bW) - intInDomain (lo, aW)
          end
        else if b <= lo then intBoundaryTail (lo, a, b)
        else if a >= hi then intBoundaryTail (hi, a, b)
        else
          let
            val leftPart = if a < lo then intBoundaryTail (lo, a, lo) else 0.0
            val midLo = Real.max (a, lo)
            val midHi = Real.min (b, hi)
            val midPart = if midLo < midHi then intInDomain (midLo, midHi) else 0.0
            val rightPart = if b > hi then intBoundaryTail (hi, hi, b) else 0.0
          in
            leftPart + midPart + rightPart
          end
      end

  fun integrate (p : t, a : real, b : real) : real =
    let
      val () =
        if not (Real.isFinite a) orelse not (Real.isFinite b) then
          InterpError.fail (InterpError.NonFiniteInput, "Interp1d.integrate: non-finite integration bounds")
        else ()
    in
      if Real.== (a, b) then 0.0
      else
        case p of
          WrappedSpline s => Spline.integrate (s, a, b)
        | BSpline1d {knots, coeffs, degree, lo, hi, periodic} =>
            integrateBspline (knots, coeffs, degree, lo, hi, periodic, a, b)
        | _ =>
            let
              val opts : Integrate.quad_opts = {absTol = 1.0e~13, relTol = 1.0e~13, maxSubdivisions = 200}
              val res =
                Integrate.quad opts (fn x => eval (p, x), Integrate.Finite a, Integrate.Finite b)
                handle MathError.Error {msg, ...} =>
                  InterpError.fail (InterpError.ConvergenceFailure, "Interp1d.integrate: " ^ msg)
            in
              #value res
            end
    end
end
