(* Internal exact route-level and multi-vehicle coupled LP dimension scheduler
   plus fast Vidal-style subpath concatenation feasibility filters.

   Implements Fourier-Motzkin forward/backward interval propagation for hard
   time windows and capacities, exact convex piecewise-linear DP for soft bounds
   and `PiecewiseLinear` costs, driver break scheduling, and `OptModel` LP
   scheduling for multi-vehicle global-span coupling. *)
structure RoutingSched =
struct
  structure E = RoutingError
  structure I = RoutingIndex
  structure M = RoutingModel

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val bigInf : IntInf.int = IntInf.pow (IntInf.fromInt 10, 18)
  val lpSafeLimit : IntInf.int = IntInf.pow (IntInf.fromInt 10, 11)

  fun minI (a : IntInf.int, b : IntInf.int) : IntInf.int = if IntInf.< (a, b) then a else b
  fun maxI (a : IntInf.int, b : IntInf.int) : IntInf.int = if IntInf.> (a, b) then a else b

  fun roundToInf (x : real) : IntInf.int =
    if not (Real.isFinite x) then z0
    else Real.toLargeInt IEEEReal.TO_NEAREST x

  fun infToReal (x : IntInf.int) : real = Real.fromLargeInt x

  (* ---- 1. Fast Subpath Concatenation Filters (Vidal-style summaries) ---- *)

  type seg_summary = {
    len : int,
    minDur : IntInf.int,
    earliestEnd : IntInf.int,
    latestStart : IntInf.int,
    loadDelta : IntInf.int,
    minPrefixLoad : IntInf.int,
    maxPrefixLoad : IntInf.int
  }

  fun singletonSummary (lo : IntInf.int, hi : IntInf.int, demand : IntInf.int) : seg_summary = {
    len = 1,
    minDur = z0,
    earliestEnd = lo,
    latestStart = hi,
    loadDelta = demand,
    minPrefixLoad = minI (z0, demand),
    maxPrefixLoad = maxI (z0, demand)
  }

  fun concatSummaries (p : seg_summary, transit : IntInf.int, q : seg_summary) : seg_summary =
    let
      val eP = #earliestEnd p
      val dP = #minDur p
      val lP = #latestStart p
      val eQ = #earliestEnd q
      val dQ = #minDur q
      val lQ = #latestStart q
      val deltaWait = maxI (z0, IntInf.- (IntInf.- (eQ, dQ), IntInf.+ (eP, transit)))
      val newDur = IntInf.+ (IntInf.+ (IntInf.+ (dP, transit), dQ), deltaWait)
      val newEarliest = maxI (IntInf.+ (IntInf.+ (eP, transit), dQ), eQ)
      val newLatest = minI (lP, IntInf.- (IntInf.- (lQ, dP), transit))
      val newDelta = IntInf.+ (#loadDelta p, #loadDelta q)
      val newMinPre = minI (#minPrefixLoad p, IntInf.+ (#loadDelta p, #minPrefixLoad q))
      val newMaxPre = maxI (#maxPrefixLoad p, IntInf.+ (#loadDelta p, #maxPrefixLoad q))
    in
      {
        len = #len p + #len q,
        minDur = newDur,
        earliestEnd = newEarliest,
        latestStart = newLatest,
        loadDelta = newDelta,
        minPrefixLoad = newMinPre,
        maxPrefixLoad = newMaxPre
      }
    end

  fun isSummaryFeasible (s : seg_summary, capLo : IntInf.int, capHi : IntInf.int) : bool =
    IntInf.<= (IntInf.- (#earliestEnd s, #minDur s), #latestStart s)
    andalso IntInf.>= (#minPrefixLoad s, capLo)
    andalso IntInf.<= (#maxPrefixLoad s, capHi)

  (* ---- 2. Exact Convex Piecewise-Linear DP on a Chain ---- *)

  (* Convex PWL function on closed interval [domL, domR]:
     - yAtL is exact value at domL
     - pieces = [(x1, m1), ..., (xt, mt)] with domL < x1 < ... < xt = domR
       and strictly increasing slopes m1 < m2 < ... < mt.
     When domL = domR, pieces = []. *)
  type conv_pwl = {
    domL : IntInf.int,
    domR : IntInf.int,
    yAtL : IntInf.int,
    pieces : (IntInf.int * IntInf.int) list
  }

  fun mergeSlopes (ps : (IntInf.int * IntInf.int) list) : (IntInf.int * IntInf.int) list =
    case ps of
      [] => []
    | [p] => [p]
    | (x1, m1) :: (x2, m2) :: rest =>
        if m1 = m2 then mergeSlopes ((x2, m2) :: rest)
        else (x1, m1) :: mergeSlopes ((x2, m2) :: rest)

  fun constPwl (lo : IntInf.int, hi : IntInf.int) : conv_pwl =
    if lo = hi then {domL = lo, domR = hi, yAtL = z0, pieces = []}
    else {domL = lo, domR = hi, yAtL = z0, pieces = [(hi, z0)]}

  fun evalConvPwl (f : conv_pwl, x : IntInf.int) : IntInf.int =
    let
      fun loop (curX, curY, []) = curY
        | loop (curX, curY, (nx, slope) :: rest) =
            if IntInf.<= (x, nx) then
              IntInf.+ (curY, IntInf.* (slope, IntInf.- (x, curX)))
            else
              loop (nx, IntInf.+ (curY, IntInf.* (slope, IntInf.- (nx, curX))), rest)
    in
      if IntInf.<= (x, #domL f) then #yAtL f
      else loop (#domL f, #yAtL f, #pieces f)
    end

  fun addLinearTerm (f : conv_pwl, coeff : IntInf.int) : conv_pwl =
    if coeff = z0 then f
    else
      {
        domL = #domL f,
        domR = #domR f,
        yAtL = IntInf.+ (#yAtL f, IntInf.* (coeff, #domL f)),
        pieces = mergeSlopes (List.map (fn (x, m) => (x, IntInf.+ (m, coeff))) (#pieces f))
      }

  fun addSoftUpper (f : conv_pwl, bound : IntInf.int, coeff : IntInf.int) : conv_pwl =
    if coeff = z0 orelse IntInf.<= (#domR f, bound) then f
    else if IntInf.>= (#domL f, bound) then
      {
        domL = #domL f,
        domR = #domR f,
        yAtL = IntInf.+ (#yAtL f, IntInf.* (coeff, IntInf.- (#domL f, bound))),
        pieces = mergeSlopes (List.map (fn (x, m) => (x, IntInf.+ (m, coeff))) (#pieces f))
      }
    else
      let
        fun split (curX, []) = []
          | split (curX, (nx, m) :: rest) =
              if IntInf.<= (nx, bound) then (nx, m) :: split (nx, rest)
              else if IntInf.< (curX, bound) then
                (bound, m) :: (nx, IntInf.+ (m, coeff)) :: List.map (fn (rx, rm) => (rx, IntInf.+ (rm, coeff))) rest
              else
                (nx, IntInf.+ (m, coeff)) :: List.map (fn (rx, rm) => (rx, IntInf.+ (rm, coeff))) rest
      in
        {
          domL = #domL f,
          domR = #domR f,
          yAtL = #yAtL f,
          pieces = mergeSlopes (split (#domL f, #pieces f))
        }
      end

  fun addSoftLower (f : conv_pwl, bound : IntInf.int, coeff : IntInf.int) : conv_pwl =
    if coeff = z0 orelse IntInf.>= (#domL f, bound) then f
    else if IntInf.<= (#domR f, bound) then
      {
        domL = #domL f,
        domR = #domR f,
        yAtL = IntInf.+ (#yAtL f, IntInf.* (coeff, IntInf.- (bound, #domL f))),
        pieces = mergeSlopes (List.map (fn (x, m) => (x, IntInf.- (m, coeff))) (#pieces f))
      }
    else
      let
        fun split (curX, []) = []
          | split (curX, (nx, m) :: rest) =
              if IntInf.<= (nx, bound) then (nx, IntInf.- (m, coeff)) :: split (nx, rest)
              else if IntInf.< (curX, bound) then
                (bound, IntInf.- (m, coeff)) :: (nx, m) :: rest
              else
                (nx, m) :: rest
      in
        {
          domL = #domL f,
          domR = #domR f,
          yAtL = IntInf.+ (#yAtL f, IntInf.* (coeff, IntInf.- (bound, #domL f))),
          pieces = mergeSlopes (split (#domL f, #pieces f))
        }
      end

  fun clampConvPwl (f : conv_pwl, lo : IntInf.int, hi : IntInf.int) : conv_pwl option =
    let
      val nl = maxI (#domL f, lo)
      val nr = minI (#domR f, hi)
    in
      if IntInf.> (nl, nr) then NONE
      else if nl = nr then SOME {domL = nl, domR = nr, yAtL = evalConvPwl (f, nl), pieces = []}
      else
        let
          val newY = evalConvPwl (f, nl)
          fun clip (curX, []) = []
            | clip (curX, (nx, m) :: rest) =
                if IntInf.<= (nx, nl) then clip (nx, rest)
                else if IntInf.>= (curX, nr) then []
                else
                  let val rx = minI (nx, nr)
                  in (rx, m) :: clip (nx, rest) end
        in
          SOME {domL = nl, domR = nr, yAtL = newY, pieces = mergeSlopes (clip (#domL f, #pieces f))}
        end
    end

  fun addPiecewiseLinearCost (f : conv_pwl, pwl : PiecewiseLinear.t) : conv_pwl option =
    let
      val segs = PiecewiseLinear.segments pwl
    in
      case segs of
        [] => NONE
      | s0 :: _ =>
          let
            val pLo = #startX s0
            val pHi = #endX (List.last segs)
          in
            case clampConvPwl (f, pLo, pHi) of
              NONE => NONE
            | SOME fc =>
                if #domL fc = #domR fc then
                  (case PiecewiseLinear.eval (pwl, #domL fc) of
                     NONE => NONE
                   | SOME py => SOME {domL = #domL fc, domR = #domR fc,
                                      yAtL = IntInf.+ (#yAtL fc, py), pieces = []})
                else
                  let
                    val dL = #domL fc
                    val dR = #domR fc
                    val baseY =
                      case PiecewiseLinear.eval (pwl, dL) of
                        NONE => z0
                      | SOME py => IntInf.+ (#yAtL fc, py)
                    (* Merge breakpoints of fc and segs inside (dL, dR] *)
                    fun slopeOfSegs (xMid : IntInf.int, ss : PiecewiseLinear.segment list) : IntInf.int =
                      case ss of
                        [] => z0
                      | s :: rest =>
                          if IntInf.>= (xMid, #startX s) andalso IntInf.< (xMid, #endX s) then #slope s
                          else slopeOfSegs (xMid, rest)
                    val knots1 = List.map #1 (#pieces fc)
                    val knots2 = List.mapPartial (fn (s : PiecewiseLinear.segment) =>
                      if IntInf.> (#endX s, dL) andalso IntInf.<= (#endX s, dR) then SOME (#endX s)
                      else NONE) segs
                    val allKnots = ListSort.sortUnique IntInf.compare (dR :: knots1 @ knots2)
                    fun slopeOfFc (xMid : IntInf.int, curX : IntInf.int, ps : (IntInf.int * IntInf.int) list) : IntInf.int =
                      case ps of
                        [] => z0
                      | (nx, m) :: rest =>
                          if IntInf.>= (xMid, curX) andalso IntInf.< (xMid, nx) then m
                          else slopeOfFc (xMid, nx, rest)
                    fun buildPieces (curX, []) = []
                      | buildPieces (curX, kx :: rest) =
                          if IntInf.<= (kx, curX) then buildPieces (curX, rest)
                          else
                            let
                              val m1 = slopeOfFc (curX, dL, #pieces fc)
                              val m2 = slopeOfSegs (curX, segs)
                            in
                              (kx, IntInf.+ (m1, m2)) :: buildPieces (kx, rest)
                            end
                  in
                    SOME {
                      domL = dL,
                      domR = dR,
                      yAtL = baseY,
                      pieces = mergeSlopes (buildPieces (dL, allKnots))
                    }
                  end
          end
    end

  (* Minimizer interval [minL, minR] of convex PWL function f. *)
  fun minimizerInterval (f : conv_pwl) : IntInf.int * IntInf.int =
    let
      fun loop (curX, []) = (curX, curX)
        | loop (curX, (nx, m) :: rest) =
            if IntInf.< (m, z0) then loop (nx, rest)
            else if m = z0 then (curX, nx)
            else (curX, curX)
    in
      loop (#domL f, #pieces f)
    end

  (* Infimal convolution: G(y) = min_{x in [y - b, y - a]} F(x), then clamped to [nextLo, nextHi]. *)
  fun propagateConvPwl (f : conv_pwl, a : IntInf.int, b : IntInf.int,
                        nextLo : IntInf.int, nextHi : IntInf.int) : conv_pwl option =
    let
      val gap = IntInf.- (b, a)
      val newDomL = IntInf.+ (#domL f, a)
      val newDomR = IntInf.+ (#domR f, b)
      val newPieces =
        if IntInf.<= (gap, z0) then
          List.map (fn (x, m) => (IntInf.+ (x, a), m)) (#pieces f)
        else
          let
            fun transform (curX, insertedFlat, []) =
                  if insertedFlat then []
                  else [(IntInf.+ (curX, b), z0)]
              | transform (curX, insertedFlat, (nx, m) :: rest) =
                  if IntInf.< (m, z0) then
                    (IntInf.+ (nx, a), m) :: transform (nx, insertedFlat, rest)
                  else if m = z0 then
                    (IntInf.+ (nx, b), z0) :: transform (nx, true, rest)
                  else if not insertedFlat then
                    (IntInf.+ (curX, b), z0) :: (IntInf.+ (nx, b), m) :: transform (nx, true, rest)
                  else
                    (IntInf.+ (nx, b), m) :: transform (nx, true, rest)
          in
            mergeSlopes (transform (#domL f, false, #pieces f))
          end
      val shifted : conv_pwl = {
        domL = newDomL,
        domR = newDomR,
        yAtL = #yAtL f,
        pieces = newPieces
      }
    in
      clampConvPwl (shifted, nextLo, nextHi)
    end

  (* ---- 3. Exact Chain Solver (Fourier-Motzkin / Convex PWL DP / OptModel LP) ---- *)

  type chain_node_spec = {
    lo : IntInf.int,
    hi : IntInf.int,
    softLo : (IntInf.int * IntInf.int) option,
    softHi : (IntInf.int * IntInf.int) option,
    pwl : PiecewiseLinear.t option
  }

  type chain_edge_spec = {
    minDiff : IntInf.int,
    maxDiff : IntInf.int
  }

  type chain_result = {
    values : IntInf.int vector,
    spanCost : IntInf.int,
    softCost : IntInf.int,
    pwlCost : IntInf.int
  }

  fun evalNodeSoftAndPwl (spec : chain_node_spec, x : IntInf.int) : IntInf.int * IntInf.int =
    let
      val cLo =
        case #softLo spec of
          NONE => z0
        | SOME (b, c) => if IntInf.< (x, b) then IntInf.* (c, IntInf.- (b, x)) else z0
      val cHi =
        case #softHi spec of
          NONE => z0
        | SOME (b, c) => if IntInf.> (x, b) then IntInf.* (c, IntInf.- (x, b)) else z0
      val cPwl =
        case #pwl spec of
          NONE => z0
        | SOME p =>
            (case PiecewiseLinear.eval (p, x) of
               SOME y => y
             | NONE => z0)
    in
      (IntInf.+ (cLo, cHi), cPwl)
    end

  fun verifyChainSchedule (nodes : chain_node_spec vector,
                           edges : chain_edge_spec vector,
                           spanUb : IntInf.int option,
                           spanCoeff : IntInf.int,
                           xs : IntInf.int vector) : chain_result option =
    let
      val n = Vector.length nodes
      fun checkNodes (i, softAcc, pwlAcc) =
        if i >= n then SOME (softAcc, pwlAcc)
        else
          let
            val nd = Vector.sub (nodes, i)
            val x = Vector.sub (xs, i)
          in
            if IntInf.< (x, #lo nd) orelse IntInf.> (x, #hi nd) then NONE
            else
              let
                val pwlOk =
                  case #pwl nd of
                    NONE => true
                  | SOME p => PiecewiseLinear.inDomain (p, x)
              in
                if not pwlOk then NONE
                else
                  let val (sc, pc) = evalNodeSoftAndPwl (nd, x)
                  in checkNodes (i + 1, IntInf.+ (softAcc, sc), IntInf.+ (pwlAcc, pc)) end
              end
          end
      fun checkEdges i =
        if i >= n - 1 then true
        else
          let
            val ed = Vector.sub (edges, i)
            val d = IntInf.- (Vector.sub (xs, i + 1), Vector.sub (xs, i))
          in
            IntInf.>= (d, #minDiff ed) andalso IntInf.<= (d, #maxDiff ed) andalso checkEdges (i + 1)
          end
    in
      if Vector.length xs <> n orelse not (checkEdges 0) then NONE
      else
        let
          val span = IntInf.- (Vector.sub (xs, n - 1), Vector.sub (xs, 0))
          val spanOk =
            case spanUb of
              NONE => true
            | SOME ub => IntInf.<= (span, ub)
        in
          if not spanOk then NONE
          else
            case checkNodes (0, z0, z0) of
              NONE => NONE
            | SOME (softC, pwlC) =>
                SOME {
                  values = xs,
                  spanCost = IntInf.* (spanCoeff, span),
                  softCost = softC,
                  pwlCost = pwlC
                }
        end
    end

  (* Fast O(n) exact Fourier-Motzkin forward/backward solver when no soft/PWL costs exist. *)
  fun solveChainHard (nodes : chain_node_spec vector,
                      edges : chain_edge_spec vector,
                      spanUb : IntInf.int option,
                      spanCoeff : IntInf.int) : chain_result option =
    let
      val n = Vector.length nodes
      val loArr = Array.array (n, z0)
      val hiArr = Array.array (n, z0)
      val () = Array.update (loArr, 0, #lo (Vector.sub (nodes, 0)))
      val () = Array.update (hiArr, 0, #hi (Vector.sub (nodes, 0)))
      fun fwd i =
        if i >= n then true
        else if i = 0 then
          if IntInf.> (Array.sub (loArr, 0), Array.sub (hiArr, 0)) then false
          else fwd 1
        else
          let
            val nd = Vector.sub (nodes, i)
            val ed = Vector.sub (edges, i - 1)
            val nLo = maxI (#lo nd, IntInf.+ (Array.sub (loArr, i - 1), #minDiff ed))
            val nHi = minI (#hi nd, IntInf.+ (Array.sub (hiArr, i - 1), #maxDiff ed))
          in
            if IntInf.> (nLo, nHi) then false
            else
              (Array.update (loArr, i, nLo);
               Array.update (hiArr, i, nHi);
               fwd (i + 1))
          end
      fun bwd i =
        if i < 0 then true
        else
          let
            val ed = Vector.sub (edges, i)
            val nLo = maxI (Array.sub (loArr, i), IntInf.- (Array.sub (loArr, i + 1), #maxDiff ed))
            val nHi = minI (Array.sub (hiArr, i), IntInf.- (Array.sub (hiArr, i + 1), #minDiff ed))
          in
            if IntInf.> (nLo, nHi) then false
            else
              (Array.update (loArr, i, nLo);
               Array.update (hiArr, i, nHi);
               bwd (i - 1))
          end
    in
      if not (fwd 0) orelse not (bwd (n - 2)) then NONE
      else
        let
          val xArr = Array.array (n, z0)
          val () = Array.update (xArr, n - 1, Array.sub (loArr, n - 1))
          fun assign r =
            if r < 0 then ()
            else
              let
                val ed = Vector.sub (edges, r)
                val xNext = Array.sub (xArr, r + 1)
                val xCur = minI (Array.sub (hiArr, r), IntInf.- (xNext, #minDiff ed))
              in
                Array.update (xArr, r, xCur);
                assign (r - 1)
              end
          val () = assign (n - 2)
          val xs = Array.vector xArr
          val span = IntInf.- (Vector.sub (xs, n - 1), Vector.sub (xs, 0))
          val spanOk =
            case spanUb of
              NONE => true
            | SOME ub => IntInf.<= (span, ub)
        in
          if not spanOk then NONE
          else
            SOME {
              values = xs,
              spanCost = IntInf.* (spanCoeff, span),
              softCost = z0,
              pwlCost = z0
            }
        end
    end

  (* Exact OptModel LP chain solver (used for simultaneous soft bounds + spanUpperBound). *)
  fun solveChainLp (nodes : chain_node_spec vector,
                    edges : chain_edge_spec vector,
                    extraDiffs : (int * int * IntInf.int * IntInf.int) list,
                    spanUb : IntInf.int option,
                    spanCoeff : IntInf.int) : chain_result option =
    let
      val n = Vector.length nodes
      (* Compute base shift to keep LP variables well-conditioned within 53-bit IEEE-754 *)
      val baseShift =
        Vector.foldl (fn (nd : chain_node_spec, acc) =>
          if IntInf.< (#lo nd, acc) then #lo nd else acc) (#lo (Vector.sub (nodes, 0))) nodes
      fun shifted (v : IntInf.int) : real = infToReal (IntInf.- (v, baseShift))
      fun isInLpRange (v : IntInf.int) : bool =
        IntInf.<= (IntInf.abs (IntInf.- (v, baseShift)), lpSafeLimit)
      val m0 = OptModel.empty ()
      val m1 = OptModel.addVars {
        count = n, names = NONE, lower = Real.negInf, upper = Real.posInf, kind = OptModel.Continuous
      } m0
      fun setBox (i, m) =
        if i >= n then m
        else
          let
            val nd = Vector.sub (nodes, i)
            val loR = if isInLpRange (#lo nd) then shifted (#lo nd) else Real.negInf
            val hiR = if isInLpRange (#hi nd) then shifted (#hi nd) else Real.posInf
          in
            setBox (i + 1, OptModel.setBounds {idx = i, lower = loR, upper = hiR} m)
          end
      val m2 = setBox (0, m1)
      fun addEdges (i, m) =
        if i >= n - 1 then m
        else
          let
            val ed = Vector.sub (edges, i)
            val loR = if IntInf.<= (IntInf.abs (#minDiff ed), lpSafeLimit) then infToReal (#minDiff ed) else Real.negInf
            val hiR = if IntInf.<= (IntInf.abs (#maxDiff ed), lpSafeLimit) then infToReal (#maxDiff ed) else Real.posInf
            val m' = OptModel.addLinCon {
              name = "e" ^ Int.toString i,
              coeffs = [(i + 1, 1.0), (i, ~1.0)],
              lower = loR,
              upper = hiR
            } m
          in
            addEdges (i + 1, m')
          end
      val m3 = addEdges (0, m2)
      val m4 =
        List.foldl (fn ((u, v, loD, hiD), m) =>
          let
            val loR = if IntInf.<= (IntInf.abs loD, lpSafeLimit) then infToReal loD else Real.negInf
            val hiR = if IntInf.<= (IntInf.abs hiD, lpSafeLimit) then infToReal hiD else Real.posInf
          in
            OptModel.addLinCon {
              name = "x" ^ Int.toString u ^ "_" ^ Int.toString v,
              coeffs = [(v, 1.0), (u, ~1.0)],
              lower = loR,
              upper = hiR
            } m
          end) m3 extraDiffs
      val m5 =
        case spanUb of
          NONE => m4
        | SOME ub =>
            if IntInf.<= (ub, lpSafeLimit) then
              OptModel.addLinCon {
                name = "span_ub",
                coeffs = [(n - 1, 1.0), (0, ~1.0)],
                lower = Real.negInf,
                upper = infToReal ub
              } m4
            else m4

      (* Auxiliary slack variables for soft lower/upper bounds *)
      val nextVar = ref n
      val objTerms =
        ref (if spanCoeff = z0 then []
             else [(0, ~(infToReal spanCoeff)), (n - 1, infToReal spanCoeff)])

      fun addSofts (i, m) =
        if i >= n then m
        else
          let
            val nd = Vector.sub (nodes, i)
            val mA =
              case #softLo nd of
                NONE => m
              | SOME (b, c) =>
                  if not (isInLpRange b) orelse IntInf.> (c, lpSafeLimit) then m
                  else
                    let
                      val sv = !nextVar
                      val () = nextVar := sv + 1
                      val () = objTerms := (sv, infToReal c) :: !objTerms
                      val m' = OptModel.addVars {
                        count = 1, names = NONE, lower = 0.0, upper = Real.posInf, kind = OptModel.Continuous
                      } m
                    in
                      OptModel.addLinCon {
                        name = "slo" ^ Int.toString i,
                        coeffs = [(i, 1.0), (sv, 1.0)],
                        lower = shifted b,
                        upper = Real.posInf
                      } m'
                    end
            val mB =
              case #softHi nd of
                NONE => mA
              | SOME (b, c) =>
                  if not (isInLpRange b) orelse IntInf.> (c, lpSafeLimit) then mA
                  else
                    let
                      val sv = !nextVar
                      val () = nextVar := sv + 1
                      val () = objTerms := (sv, infToReal c) :: !objTerms
                      val m' = OptModel.addVars {
                        count = 1, names = NONE, lower = 0.0, upper = Real.posInf, kind = OptModel.Continuous
                      } mA
                    in
                      OptModel.addLinCon {
                        name = "shi" ^ Int.toString i,
                        coeffs = [(i, 1.0), (sv, ~1.0)],
                        lower = Real.negInf,
                        upper = shifted b
                      } m'
                    end
          in
            addSofts (i + 1, mB)
          end
      val m6 = addSofts (0, m5)
      val m7 = OptModel.setLinObjSparse {coeffs = !objTerms, offset = 0.0} m6
      val sol = OptModel.solve m7
    in
      case #status sol of
        OptLp.Optimal =>
          let
            val xs = Vector.tabulate (n, fn i => IntInf.+ (baseShift, roundToInf (RealVector.sub (#x sol, i))))
          in
            verifyChainSchedule (nodes, edges, spanUb, spanCoeff, xs)
          end
      | _ => NONE
    end handle OptError.Error _ => NONE

  fun solveChain (nodes : chain_node_spec vector,
                  edges : chain_edge_spec vector,
                  spanUb : IntInf.int option,
                  spanCoeff : IntInf.int) : chain_result option =
    let
      val n = Vector.length nodes
      val hasSoftOrPwl =
        Vector.exists (fn (nd : chain_node_spec) =>
          Option.isSome (#softLo nd) orelse Option.isSome (#softHi nd) orelse Option.isSome (#pwl nd)) nodes
    in
      if not hasSoftOrPwl then
        solveChainHard (nodes, edges, spanUb, spanCoeff)
      else
        (* Exact convex PWL DP along the chain *)
        let
          val dpArr = Array.array (n, NONE : conv_pwl option)
          fun applyNodeCost (i : int, f : conv_pwl) : conv_pwl option =
            let
              val nd = Vector.sub (nodes, i)
              val f1 =
                case #softLo nd of
                  NONE => f
                | SOME (b, c) => addSoftLower (f, b, c)
              val f2 =
                case #softHi nd of
                  NONE => f1
                | SOME (b, c) => addSoftUpper (f1, b, c)
              val f3 =
                if i = 0 andalso IntInf.> (spanCoeff, z0) then addLinearTerm (f2, IntInf.~ spanCoeff)
                else if i = n - 1 andalso IntInf.> (spanCoeff, z0) then addLinearTerm (f2, spanCoeff)
                else f2
            in
              case #pwl nd of
                NONE => SOME f3
              | SOME p => addPiecewiseLinearCost (f3, p)
            end
          val nd0 = Vector.sub (nodes, 0)
          val initOpt =
            if IntInf.> (#lo nd0, #hi nd0) then NONE
            else applyNodeCost (0, constPwl (#lo nd0, #hi nd0))
        in
          case initOpt of
            NONE => NONE
          | SOME f0 =>
              let
                val () = Array.update (dpArr, 0, SOME f0)
                fun fwd i =
                  if i >= n then true
                  else
                    case Array.sub (dpArr, i - 1) of
                      NONE => false
                    | SOME prevF =>
                        let
                          val nd = Vector.sub (nodes, i)
                          val ed = Vector.sub (edges, i - 1)
                        in
                          case propagateConvPwl (prevF, #minDiff ed, #maxDiff ed, #lo nd, #hi nd) of
                            NONE => false
                          | SOME propF =>
                              (case applyNodeCost (i, propF) of
                                 NONE => false
                               | SOME curF =>
                                   (Array.update (dpArr, i, SOME curF); fwd (i + 1)))
                        end
              in
                if not (fwd 1) then NONE
                else
                  let
                    val xArr = Array.array (n, z0)
                    val lastF = valOf (Array.sub (dpArr, n - 1))
                    val (optEndL, _) = minimizerInterval lastF
                    val () = Array.update (xArr, n - 1, optEndL)
                    fun backtrack r =
                      if r < 0 then ()
                      else
                        let
                          val fR = valOf (Array.sub (dpArr, r))
                          val ed = Vector.sub (edges, r)
                          val xNext = Array.sub (xArr, r + 1)
                          val feasL = maxI (#domL fR, IntInf.- (xNext, #maxDiff ed))
                          val feasR = minI (#domR fR, IntInf.- (xNext, #minDiff ed))
                          val (mL, mR) = minimizerInterval fR
                          val chosen =
                            if IntInf.< (mR, feasL) then feasL
                            else if IntInf.> (mL, feasR) then feasR
                            else maxI (feasL, minI (feasR, mR))
                        in
                          Array.update (xArr, r, chosen);
                          backtrack (r - 1)
                        end
                    val () = backtrack (n - 2)
                    val xs = Array.vector xArr
                  in
                    case verifyChainSchedule (nodes, edges, spanUb, spanCoeff, xs) of
                      SOME res => SOME res
                    | NONE =>
                        (* Span upper bound conflicted with unconstrained soft-bound optimum: solve exact LP! *)
                        solveChainLp (nodes, edges, [], spanUb, spanCoeff)
                  end
              end
        end
    end

  (* ---- 4. Single-Route Dimension Scheduling (Including Driver Breaks) ---- *)

  type route_dim_result = {
    cumuls : IntInf.int vector,
    breakStarts : IntInf.int list,
    spanCost : IntInf.int,
    softCost : IntInf.int,
    pwlCost : IntInf.int
  }

  fun totalDimRouteCost (r : route_dim_result) : IntInf.int =
    IntInf.+ (IntInf.+ (#spanCost r, #softCost r), #pwlCost r)

  fun buildBaseChain (mv : M.model_view, dim : M.dimension_view, v : int, visits : int list)
      : (int vector * chain_node_spec vector * chain_edge_spec vector * IntInf.int vector) option =
    let
      val idx = #index mv
      val sIdx = I.startOfVehicle (idx, v)
      val eIdx = I.endOfVehicle (idx, v)
      val seq = Vector.fromList (sIdx :: visits @ [eIdx])
      val m = Vector.length seq
      val cap = Vector.sub (#vehicleCapacities dim, v)
      val transitFn = Vector.sub (#transits dim, v)
      val ok = ref true
      val nodes =
        Vector.tabulate (m, fn r =>
          let
            val u = Vector.sub (seq, r)
            val (wLo, wHi) = Vector.sub (#cumulWindows dim, u)
            val effLo = if r = 0 andalso #fixStartCumulToZero dim then maxI (wLo, z0) else wLo
            val effHi0 = minI (wHi, cap)
            val effHi = if r = 0 andalso #fixStartCumulToZero dim then minI (effHi0, z0) else effHi0
            val () = if IntInf.> (effLo, effHi) then ok := false else ()
          in
            {
              lo = effLo,
              hi = effHi,
              softLo = Vector.sub (#softLowerBounds dim, u),
              softHi = Vector.sub (#softUpperBounds dim, u),
              pwl = Vector.sub (#piecewiseCosts dim, u)
            }
          end)
      val transits =
        Vector.tabulate (m - 1, fn r => transitFn (Vector.sub (seq, r), Vector.sub (seq, r + 1)))
      val edges =
        Vector.tabulate (m - 1, fn r =>
          let
            val u = Vector.sub (seq, r)
            val t = Vector.sub (transits, r)
            val (sLo, sHi) = Vector.sub (#slackWindows dim, u)
          in
            {minDiff = IntInf.+ (t, sLo), maxDiff = IntInf.+ (t, sHi)}
          end)
    in
      if not (!ok) then NONE else SOME (seq, nodes, edges, transits)
    end

  fun solveRouteWithBreakAssignment
        (nodes : chain_node_spec vector,
         edges : chain_edge_spec vector,
         transits : IntInf.int vector,
         mandBrks : M.break_interval vector,
         gapOfBrk : int vector,
         spanUb : IntInf.int option,
         spanCoeff : IntInf.int) : route_dim_result option =
    let
      val m = Vector.length nodes
      val nb = Vector.length mandBrks
      (* Build expanded chain interleaving breaks placed in each gap r = 0..m-2 *)
      val expNodesRev = ref ([] : chain_node_spec list)
      val expEdgesRev = ref ([] : chain_edge_spec list)
      val nodePosArr = Array.array (m, 0)
      val brkPosArr = Array.array (nb, 0)
      val gapExtraDiffs = ref ([] : (int * int * IntInf.int * IntInf.int) list)
      val curPos = ref 0

      fun addNode nd =
        let val p = !curPos
        in expNodesRev := nd :: !expNodesRev; curPos := p + 1; p end

      fun buildGap r =
        if r >= m then ()
        else
          let
            val pNode = addNode (Vector.sub (nodes, r))
            val () = Array.update (nodePosArr, r, pNode)
          in
            if r = m - 1 then ()
            else
              let
                (* Collect all breaks assigned to gap r in order *)
                fun collectB (b, acc) =
                  if b >= nb then List.rev acc
                  else if Vector.sub (gapOfBrk, b) = r then collectB (b + 1, b :: acc)
                  else collectB (b + 1, acc)
                val bsInGap = collectB (0, [])
                val ed = Vector.sub (edges, r)
                val t = Vector.sub (transits, r)
              in
                case bsInGap of
                  [] =>
                    (expEdgesRev := ed :: !expEdgesRev;
                     buildGap (r + 1))
                | b0 :: brest =>
                    let
                      val brk0 = Vector.sub (mandBrks, b0)
                      val pB0 = addNode {lo = #startMin brk0, hi = #startMax brk0,
                                         softLo = NONE, softHi = NONE, pwl = NONE}
                      val () = Array.update (brkPosArr, b0, pB0)
                      val () = expEdgesRev := {minDiff = maxI (z0, t), maxDiff = bigInf} :: !expEdgesRev
                      fun addMore (prevB, []) =
                            let val prevBrk = Vector.sub (mandBrks, prevB)
                            in expEdgesRev := {minDiff = #duration prevBrk, maxDiff = bigInf} :: !expEdgesRev end
                        | addMore (prevB, bNext :: rest) =
                            let
                              val prevBrk = Vector.sub (mandBrks, prevB)
                              val nextBrk = Vector.sub (mandBrks, bNext)
                              val () = expEdgesRev := {minDiff = #duration prevBrk, maxDiff = bigInf} :: !expEdgesRev
                              val pBN = addNode {lo = #startMin nextBrk, hi = #startMax nextBrk,
                                                 softLo = NONE, softHi = NONE, pwl = NONE}
                              val () = Array.update (brkPosArr, bNext, pBN)
                            in
                              addMore (bNext, rest)
                            end
                      val () = addMore (b0, brest)
                      val pNextNode = !curPos
                      val () = gapExtraDiffs := (pNode, pNextNode, #minDiff ed, #maxDiff ed) :: !gapExtraDiffs
                    in
                      buildGap (r + 1)
                    end
              end
          end
      val () = buildGap 0
      val expNodes = Vector.fromList (List.rev (!expNodesRev))
      val expEdges = Vector.fromList (List.rev (!expEdgesRev))

      fun checkAndExtract (res : chain_result) : route_dim_result option =
        let
          val vals = #values res
          val origCumuls = Vector.tabulate (m, fn r => Vector.sub (vals, Array.sub (nodePosArr, r)))
          val brkStarts = List.tabulate (nb, fn b => Vector.sub (vals, Array.sub (brkPosArr, b)))
          (* Verify original gap slack upper/lower bounds *)
          fun checkGaps r =
            if r >= m - 1 then true
            else
              let
                val ed = Vector.sub (edges, r)
                val d = IntInf.- (Vector.sub (origCumuls, r + 1), Vector.sub (origCumuls, r))
              in
                IntInf.>= (d, #minDiff ed) andalso IntInf.<= (d, #maxDiff ed) andalso checkGaps (r + 1)
              end
          (* Verify breaks lie within [cumul(start), cumul(end)] *)
          val cStart = Vector.sub (origCumuls, 0)
          val cEnd = Vector.sub (origCumuls, m - 1)
          fun checkBrkSpan b =
            if b >= nb then true
            else
              let
                val bs = Vector.sub (vals, Array.sub (brkPosArr, b))
                val dur = #duration (Vector.sub (mandBrks, b))
              in
                IntInf.>= (bs, cStart) andalso IntInf.<= (IntInf.+ (bs, dur), cEnd)
                andalso checkBrkSpan (b + 1)
              end
        in
          if checkGaps 0 andalso checkBrkSpan 0 then
            SOME {
              cumuls = origCumuls,
              breakStarts = brkStarts,
              spanCost = #spanCost res,
              softCost = #softCost res,
              pwlCost = #pwlCost res
            }
          else NONE
        end
    in
      case solveChain (expNodes, expEdges, spanUb, spanCoeff) of
        SOME res =>
          (case checkAndExtract res of
             SOME ok => SOME ok
           | NONE =>
               (case solveChainLp (expNodes, expEdges, !gapExtraDiffs, spanUb, spanCoeff) of
                  SOME resLp => checkAndExtract resLp
                | NONE => NONE))
      | NONE => NONE
    end

  fun scheduleRouteDim (mv : M.model_view, dim : M.dimension_view, v : int, visits : int list)
      : route_dim_result option =
    if List.null visits then
      SOME {cumuls = Vector.fromList [], breakStarts = [], spanCost = z0, softCost = z0, pwlCost = z0}
    else
      case buildBaseChain (mv, dim, v, visits) of
        NONE => NONE
      | SOME (_, nodes, edges, transits) =>
          let
            val spanUb = Vector.sub (#spanUpperBounds dim, v)
            val spanCoeff = Vector.sub (#spanCostCoeffs dim, v)
            val rawBrks = Vector.sub (#breaks dim, v)
            val mandList =
              ListSort.sort (fn (a : M.break_interval, b : M.break_interval) =>
                case IntInf.compare (#startMin a, #startMin b) of
                  EQUAL => IntInf.compare (#startMax a, #startMax b)
                | ord => ord)
                (List.filter (fn b => not (#isOptional b)) rawBrks)
          in
            case mandList of
              [] =>
                (case solveChain (nodes, edges, spanUb, spanCoeff) of
                   NONE => NONE
                 | SOME res =>
                     SOME {
                       cumuls = #values res,
                       breakStarts = [],
                       spanCost = #spanCost res,
                       softCost = #softCost res,
                       pwlCost = #pwlCost res
                     })
            | _ =>
                let
                  val mandBrks = Vector.fromList mandList
                  val nb = Vector.length mandBrks
                  val numGaps = Vector.length edges
                  (* Precompute earliest arrival and latest departure per node for fast gap pruning *)
                  val m = Vector.length nodes
                  val eArr = Array.array (m, z0)
                  val lArr = Array.array (m, z0)
                  val () = Array.update (eArr, 0, #lo (Vector.sub (nodes, 0)))
                  val () = Array.update (lArr, m - 1, #hi (Vector.sub (nodes, m - 1)))
                  fun compE i =
                    if i >= m then ()
                    else
                      (Array.update (eArr, i,
                         maxI (#lo (Vector.sub (nodes, i)),
                               IntInf.+ (Array.sub (eArr, i - 1), #minDiff (Vector.sub (edges, i - 1)))));
                       compE (i + 1))
                  fun compL i =
                    if i < 0 then ()
                    else
                      (Array.update (lArr, i,
                         minI (#hi (Vector.sub (nodes, i)),
                               IntInf.- (Array.sub (lArr, i + 1), #minDiff (Vector.sub (edges, i)))));
                       compL (i - 1))
                  val () = compE 1
                  val () = compL (m - 2)
                  fun gapMayFit (b : int, r : int) : bool =
                    let
                      val brk = Vector.sub (mandBrks, b)
                      val t = maxI (z0, Vector.sub (transits, r))
                      val earliestStart = maxI (#startMin brk, IntInf.+ (Array.sub (eArr, r), t))
                      val latestFinish = Array.sub (lArr, r + 1)
                    in
                      IntInf.<= (earliestStart, #startMax brk)
                      andalso IntInf.<= (IntInf.+ (earliestStart, #duration brk), latestFinish)
                    end
                in
                  if nb <= 3 andalso numGaps <= 24 then
                    let
                      val best = ref (NONE : route_dim_result option)
                      val assignArr = Array.array (nb, 0)
                      fun tryBest (cand : route_dim_result) =
                        case !best of
                          NONE => best := SOME cand
                        | SOME cur =>
                            if IntInf.< (totalDimRouteCost cand, totalDimRouteCost cur) then
                              best := SOME cand
                            else ()
                      fun search (b : int, minGap : int) =
                        if b >= nb then
                          (case solveRouteWithBreakAssignment
                                  (nodes, edges, transits, mandBrks, Array.vector assignArr, spanUb, spanCoeff) of
                             SOME res => tryBest res
                           | NONE => ())
                        else
                          let
                            fun loopG g =
                              if g >= numGaps then ()
                              else
                                (if gapMayFit (b, g) then
                                   (Array.update (assignArr, b, g);
                                    search (b + 1, g))
                                 else ();
                                 loopG (g + 1))
                          in
                            loopG minGap
                          end
                      val () = search (0, 0)
                    in
                      !best
                    end
                  else
                    (* Greedy earliest-feasible-gap placement for many breaks or long routes *)
                    let
                      val assignArr = Array.array (nb, 0)
                      fun place (b, minGap) =
                        if b >= nb then true
                        else
                          let
                            fun findG g =
                              if g >= numGaps then ~1
                              else if gapMayFit (b, g) then g
                              else findG (g + 1)
                            val g = findG minGap
                          in
                            if g < 0 then false
                            else (Array.update (assignArr, b, g); place (b + 1, g))
                          end
                    in
                      if not (place (0, 0)) then NONE
                      else solveRouteWithBreakAssignment
                             (nodes, edges, transits, mandBrks, Array.vector assignArr, spanUb, spanCoeff)
                    end
                end
          end

  (* ---- 5. Multi-Vehicle Coupled LP Scheduling for Global Span ---- *)

  type dim_result = {
    name : string,
    cumuls : IntInf.int vector vector,
    breakStarts : IntInf.int list vector,
    spanCost : IntInf.int,
    globalSpanCost : IntInf.int,
    softCost : IntInf.int,
    pwlCost : IntInf.int
  }

  fun computeGlobalSpan (cumuls : IntInf.int vector vector) : IntInf.int =
    let
      val nv = Vector.length cumuls
      fun scan (v, accOpt) =
        if v >= nv then accOpt
        else
          let val cv = Vector.sub (cumuls, v)
          in
            if Vector.length cv = 0 then scan (v + 1, accOpt)
            else
              let
                val s = Vector.sub (cv, 0)
                val e = Vector.sub (cv, Vector.length cv - 1)
              in
                case accOpt of
                  NONE => scan (v + 1, SOME (s, e))
                | SOME (mn, mx) => scan (v + 1, SOME (minI (mn, s), maxI (mx, e)))
              end
          end
    in
      case scan (0, NONE) of
        NONE => z0
      | SOME (mn, mx) => maxI (z0, IntInf.- (mx, mn))
    end

  fun tryGlobalSpanLp (mv : M.model_view, dim : M.dimension_view,
                       routes : int list vector,
                       indep : route_dim_result vector) : dim_result option =
    let
      val nv = Vector.length routes
      val gCoeff = #globalSpanCostCoeff dim
      val hasAnyBreaksOrPwl =
        Vector.exists (fn bs => List.exists (fn b => not (#isOptional b)) bs) (#breaks dim)
        orelse Vector.exists Option.isSome (#piecewiseCosts dim)
    in
      if gCoeff = z0 orelse hasAnyBreaksOrPwl then NONE
      else
        let
          (* Collect chains for all used vehicles *)
          val chainsRev = ref ([] : (int * chain_node_spec vector * chain_edge_spec vector) list)
          val minLoRef = ref bigInf
          val ok = ref true
          fun gather v =
            if v >= nv then ()
            else
              let val vis = Vector.sub (routes, v)
              in
                if List.null vis then gather (v + 1)
                else
                  case buildBaseChain (mv, dim, v, vis) of
                    NONE => ok := false
                  | SOME (_, nds, eds, _) =>
                      (Vector.app (fn nd =>
                         if IntInf.< (#lo nd, !minLoRef) then minLoRef := #lo nd else ()) nds;
                       chainsRev := (v, nds, eds) :: !chainsRev;
                       gather (v + 1))
              end
          val () = gather 0
          val chains = List.rev (!chainsRev)
        in
          if not (!ok) orelse List.length chains < 2 then NONE
          else
            let
              val baseShift = !minLoRef
              fun shifted x = infToReal (IntInf.- (x, baseShift))
              fun inRange x = IntInf.<= (IntInf.abs (IntInf.- (x, baseShift)), lpSafeLimit)
              (* Var 0 = G_min, Var 1 = G_max *)
              val m0 = OptModel.addVars {
                count = 2, names = SOME ["G_min", "G_max"],
                lower = Real.negInf, upper = Real.posInf, kind = OptModel.Continuous
              } (OptModel.empty ())
              val nextVar = ref 2
              val objTerms = ref [(0, ~(infToReal gCoeff)), (1, infToReal gCoeff)]
              val offsets = Array.array (nv, ~1)
              val lengths = Array.array (nv, 0)

              fun addVehicle ((v, nds, eds), m) =
                let
                  val k = Vector.length nds
                  val off = !nextVar
                  val () = nextVar := off + k
                  val () = Array.update (offsets, v, off)
                  val () = Array.update (lengths, v, k)
                  val sCoeff = Vector.sub (#spanCostCoeffs dim, v)
                  val () =
                    if sCoeff <> z0 then
                      objTerms := (off, ~(infToReal sCoeff)) :: (off + k - 1, infToReal sCoeff) :: !objTerms
                    else ()
                  val m1 = OptModel.addVars {
                    count = k, names = NONE, lower = Real.negInf, upper = Real.posInf, kind = OptModel.Continuous
                  } m
                  fun setBoxes (i, ma) =
                    if i >= k then ma
                    else
                      let
                        val nd = Vector.sub (nds, i)
                        val loR = if inRange (#lo nd) then shifted (#lo nd) else Real.negInf
                        val hiR = if inRange (#hi nd) then shifted (#hi nd) else Real.posInf
                      in
                        setBoxes (i + 1, OptModel.setBounds {idx = off + i, lower = loR, upper = hiR} ma)
                      end
                  val m2 = setBoxes (0, m1)
                  fun addEds (i, ma) =
                    if i >= k - 1 then ma
                    else
                      let
                        val ed = Vector.sub (eds, i)
                        val loR = if IntInf.<= (IntInf.abs (#minDiff ed), lpSafeLimit) then infToReal (#minDiff ed) else Real.negInf
                        val hiR = if IntInf.<= (IntInf.abs (#maxDiff ed), lpSafeLimit) then infToReal (#maxDiff ed) else Real.posInf
                      in
                        addEds (i + 1, OptModel.addLinCon {
                          name = "e_" ^ Int.toString v ^ "_" ^ Int.toString i,
                          coeffs = [(off + i + 1, 1.0), (off + i, ~1.0)],
                          lower = loR, upper = hiR
                        } ma)
                      end
                  val m3 = addEds (0, m2)
                  (* Coupling to global span: G_min <= x_{v, 0}, x_{v, k-1} <= G_max *)
                  val m4 = OptModel.addLinCon {
                    name = "gmin_" ^ Int.toString v,
                    coeffs = [(off, 1.0), (0, ~1.0)],
                    lower = 0.0, upper = Real.posInf
                  } m3
                  val m5 = OptModel.addLinCon {
                    name = "gmax_" ^ Int.toString v,
                    coeffs = [(1, 1.0), (off + k - 1, ~1.0)],
                    lower = 0.0, upper = Real.posInf
                  } m4
                  val m6 =
                    case Vector.sub (#spanUpperBounds dim, v) of
                      NONE => m5
                    | SOME ub =>
                        if IntInf.<= (ub, lpSafeLimit) then
                          OptModel.addLinCon {
                            name = "sub_" ^ Int.toString v,
                            coeffs = [(off + k - 1, 1.0), (off, ~1.0)],
                            lower = Real.negInf, upper = infToReal ub
                          } m5
                        else m5
                  fun addSofts (i, ma) =
                    if i >= k then ma
                    else
                      let
                        val nd = Vector.sub (nds, i)
                        val ma1 =
                          case #softLo nd of
                            NONE => ma
                          | SOME (b, c) =>
                              if not (inRange b) orelse IntInf.> (c, lpSafeLimit) then ma
                              else
                                let
                                  val sv = !nextVar
                                  val () = nextVar := sv + 1
                                  val () = objTerms := (sv, infToReal c) :: !objTerms
                                  val mb = OptModel.addVars {
                                    count = 1, names = NONE, lower = 0.0, upper = Real.posInf, kind = OptModel.Continuous
                                  } ma
                                in
                                  OptModel.addLinCon {
                                    name = "slo_" ^ Int.toString v ^ "_" ^ Int.toString i,
                                    coeffs = [(off + i, 1.0), (sv, 1.0)],
                                    lower = shifted b, upper = Real.posInf
                                  } mb
                                end
                        val ma2 =
                          case #softHi nd of
                            NONE => ma1
                          | SOME (b, c) =>
                              if not (inRange b) orelse IntInf.> (c, lpSafeLimit) then ma1
                              else
                                let
                                  val sv = !nextVar
                                  val () = nextVar := sv + 1
                                  val () = objTerms := (sv, infToReal c) :: !objTerms
                                  val mb = OptModel.addVars {
                                    count = 1, names = NONE, lower = 0.0, upper = Real.posInf, kind = OptModel.Continuous
                                  } ma1
                                in
                                  OptModel.addLinCon {
                                    name = "shi_" ^ Int.toString v ^ "_" ^ Int.toString i,
                                    coeffs = [(off + i, 1.0), (sv, ~1.0)],
                                    lower = Real.negInf, upper = shifted b
                                  } mb
                                end
                      in
                        addSofts (i + 1, ma2)
                      end
                in
                  addSofts (0, m6)
                end

              val mAll = List.foldl addVehicle m0 chains
              val mObj = OptModel.setLinObjSparse {coeffs = !objTerms, offset = 0.0} mAll
              val sol = OptModel.solve mObj
            in
              case #status sol of
                OptLp.Optimal =>
                  let
                    val xVec = #x sol
                    val allOk = ref true
                    val spanSum = ref z0
                    val softSum = ref z0
                    val pwlSum = ref z0
                    val cumulsVec =
                      Vector.tabulate (nv, fn v =>
                        let val off = Array.sub (offsets, v)
                        in
                          if off < 0 then Vector.fromList []
                          else
                            let
                              val k = Array.sub (lengths, v)
                              val xs = Vector.tabulate (k, fn i =>
                                IntInf.+ (baseShift, roundToInf (RealVector.sub (xVec, off + i))))
                              val vis = Vector.sub (routes, v)
                            in
                              case buildBaseChain (mv, dim, v, vis) of
                                NONE => (allOk := false; Vector.fromList [])
                              | SOME (_, nds, eds, _) =>
                                  (case verifyChainSchedule
                                          (nds, eds, Vector.sub (#spanUpperBounds dim, v),
                                           Vector.sub (#spanCostCoeffs dim, v), xs) of
                                     NONE => (allOk := false; Vector.fromList [])
                                   | SOME cr =>
                                       (spanSum := IntInf.+ (!spanSum, #spanCost cr);
                                        softSum := IntInf.+ (!softSum, #softCost cr);
                                        pwlSum := IntInf.+ (!pwlSum, #pwlCost cr);
                                        xs))
                            end
                        end)
                  in
                    if not (!allOk) then NONE
                    else
                      let
                        val gSpan = computeGlobalSpan cumulsVec
                        val gCost = IntInf.* (gCoeff, gSpan)
                        val lpTotal = IntInf.+ (IntInf.+ (!spanSum, gCost), IntInf.+ (!softSum, !pwlSum))
                        val indepCumuls = Vector.map #cumuls indep
                        val indepGSpan = computeGlobalSpan indepCumuls
                        val indepTotal =
                          IntInf.+ (
                            IntInf.* (gCoeff, indepGSpan),
                            Vector.foldl (fn (r, acc) => IntInf.+ (acc, totalDimRouteCost r)) z0 indep)
                      in
                        if IntInf.<= (lpTotal, indepTotal) then
                          SOME {
                            name = #name dim,
                            cumuls = cumulsVec,
                            breakStarts = Vector.tabulate (nv, fn _ => []),
                            spanCost = !spanSum,
                            globalSpanCost = gCost,
                            softCost = !softSum,
                            pwlCost = !pwlSum
                          }
                        else NONE
                      end
                  end
              | _ => NONE
            end
        end
    end handle OptError.Error _ => NONE

  fun scheduleDim (mv : M.model_view, dim : M.dimension_view, routes : int list vector) : dim_result option =
    let
      val nv = Vector.length routes
      val resArr = Array.array (nv, {cumuls = Vector.fromList [], breakStarts = [],
                                     spanCost = z0, softCost = z0, pwlCost = z0})
      fun loop v =
        if v >= nv then true
        else
          case scheduleRouteDim (mv, dim, v, Vector.sub (routes, v)) of
            NONE => false
          | SOME r => (Array.update (resArr, v, r); loop (v + 1))
    in
      if not (loop 0) then NONE
      else
        let
          val indep = Array.vector resArr
        in
          case tryGlobalSpanLp (mv, dim, routes, indep) of
            SOME lpRes => SOME lpRes
          | NONE =>
              let
                val cumuls = Vector.map #cumuls indep
                val brks = Vector.map #breakStarts indep
                val spanSum = Vector.foldl (fn (r, a) => IntInf.+ (a, #spanCost r)) z0 indep
                val softSum = Vector.foldl (fn (r, a) => IntInf.+ (a, #softCost r)) z0 indep
                val pwlSum = Vector.foldl (fn (r, a) => IntInf.+ (a, #pwlCost r)) z0 indep
                val gSpan = computeGlobalSpan cumuls
                val gCost = IntInf.* (#globalSpanCostCoeff dim, gSpan)
              in
                SOME {
                  name = #name dim,
                  cumuls = cumuls,
                  breakStarts = brks,
                  spanCost = spanSum,
                  globalSpanCost = gCost,
                  softCost = softSum,
                  pwlCost = pwlSum
                }
              end
        end
    end

  fun scheduleAll (mv : M.model_view, routes : int list vector) : dim_result list option =
    let
      val dims = #dimensions mv
      val nd = Vector.length dims
      fun loop (d, acc) =
        if d >= nd then SOME (List.rev acc)
        else
          case scheduleDim (mv, Vector.sub (dims, d), routes) of
            NONE => NONE
          | SOME dr => loop (d + 1, dr :: acc)
    in
      loop (0, [])
    end

  (* ---- 6. Full Route Evaluation Helper (Arc + Fixed + Disjunction + Dimensions + P&D) ---- *)

  fun vehicleAllowed (mv : M.model_view, idx : int, v : int) : bool =
    case Vector.sub (#allowedVehicles mv, idx) of
      NONE => true
    | SOME vs => List.exists (fn x => x = v) vs

  fun routeArcCost (mv : M.model_view, v : int, visits : int list) : IntInf.int =
    case visits of
      [] => z0
    | first :: rest =>
        let
          val idx = #index mv
          val s = I.startOfVehicle (idx, v)
          val e = I.endOfVehicle (idx, v)
          val eval = Vector.sub (#arcEvaluators mv, v)
          fun walk (prev, [], acc) = IntInf.+ (acc, eval (prev, e))
            | walk (prev, u :: us, acc) = walk (u, us, IntInf.+ (acc, eval (prev, u)))
        in
          walk (first, rest, eval (s, first))
        end

  fun checkRoutePdAndCompat (mv : M.model_view, v : int, visits : int list) : bool =
    let
      val idx = #index mv
      val ni = I.numIndices idx
      val pds = #pickupDeliveries mv
      val npd = Vector.length pds
      val vehPolicy = Vector.sub (#vehiclePdPolicies mv, v)
      fun checkCompat [] = true
        | checkCompat (u :: us) = vehicleAllowed (mv, u, v) andalso checkCompat us
    in
      if not (checkCompat visits) then false
      else if npd = 0 then true
      else
        let
          val posArr = Array.array (ni, ~1)
          fun markPos (p, []) = ()
            | markPos (p, u :: us) = (Array.update (posArr, u, p); markPos (p + 1, us))
          val () = markPos (0, visits)
          val needLifo = ref (vehPolicy = M.PdLifo)
          val needFifo = ref (vehPolicy = M.PdFifo)
          fun checkPairs i =
            if i >= npd then true
            else
              let
                val pd = Vector.sub (pds, i)
                val pp = Array.sub (posArr, #pickup pd)
                val dp = Array.sub (posArr, #delivery pd)
              in
                if pp < 0 andalso dp < 0 then checkPairs (i + 1)
                else if pp >= 0 andalso dp >= 0 andalso pp < dp then
                  (if #policy pd = M.PdLifo then needLifo := true else ();
                   if #policy pd = M.PdFifo then needFifo := true else ();
                   checkPairs (i + 1))
                else false
              end
        in
          if not (checkPairs 0) then false
          else if not (!needLifo) andalso not (!needFifo) then true
          else
            let
              (* Map each pickup and delivery index on this route to pair id *)
              val isPick = Array.array (ni, ~1)
              val isDeliv = Array.array (ni, ~1)
              val pairPol = Array.array (npd, M.PdNoOrder)
              fun fillPd i =
                if i >= npd then ()
                else
                  let
                    val pd = Vector.sub (pds, i)
                    val effPol =
                      if #policy pd <> M.PdNoOrder then #policy pd else vehPolicy
                  in
                    Array.update (pairPol, i, effPol);
                    if Array.sub (posArr, #pickup pd) >= 0 then
                      (Array.update (isPick, #pickup pd, i);
                       Array.update (isDeliv, #delivery pd, i))
                    else ();
                    fillPd (i + 1)
                  end
              val () = fillPd 0
              fun checkLifo ([], stk) = List.null stk
                | checkLifo (u :: us, stk) =
                    let
                      val pid = Array.sub (isPick, u)
                      val did = Array.sub (isDeliv, u)
                    in
                      if pid >= 0 andalso Array.sub (pairPol, pid) = M.PdLifo then
                        checkLifo (us, pid :: stk)
                      else if did >= 0 andalso Array.sub (pairPol, did) = M.PdLifo then
                        (case stk of
                           top :: rest => if top = did then checkLifo (us, rest) else false
                         | [] => false)
                      else checkLifo (us, stk)
                    end
              fun checkFifo ([], q) = List.null q
                | checkFifo (u :: us, q) =
                    let
                      val pid = Array.sub (isPick, u)
                      val did = Array.sub (isDeliv, u)
                    in
                      if pid >= 0 andalso Array.sub (pairPol, pid) = M.PdFifo then
                        checkFifo (us, q @ [pid])
                      else if did >= 0 andalso Array.sub (pairPol, did) = M.PdFifo then
                        (case q of
                           front :: rest => if front = did then checkFifo (us, rest) else false
                         | [] => false)
                      else checkFifo (us, q)
                    end
            in
              (not (!needLifo) orelse checkLifo (visits, []))
              andalso (not (!needFifo) orelse checkFifo (visits, []))
            end
        end
    end

  fun isSingleRouteFeasible (mv : M.model_view, v : int, visits : int list) : bool =
    if not (checkRoutePdAndCompat (mv, v, visits)) then false
    else
      let
        val dims = #dimensions mv
        val nd = Vector.length dims
        fun chk d =
          if d >= nd then true
          else
            case scheduleRouteDim (mv, Vector.sub (dims, d), v, visits) of
              NONE => false
            | SOME _ => chk (d + 1)
      in
        chk 0
      end

  fun routeTotalLocalCost (mv : M.model_view, v : int, visits : int list) : IntInf.int option =
    if List.null visits then SOME z0
    else if not (checkRoutePdAndCompat (mv, v, visits)) then NONE
    else
      let
        val base = IntInf.+ (routeArcCost (mv, v, visits), Vector.sub (#vehicleFixedCosts mv, v))
        val dims = #dimensions mv
        val nd = Vector.length dims
        fun loop (d, acc) =
          if d >= nd then SOME acc
          else
            case scheduleRouteDim (mv, Vector.sub (dims, d), v, visits) of
              NONE => NONE
            | SOME dr => loop (d + 1, IntInf.+ (acc, totalDimRouteCost dr))
      in
        loop (0, base)
      end

  type eval_solution = {
    arcCost : IntInf.int,
    fixedCost : IntInf.int,
    disjunctionPenalty : IntInf.int,
    spanCost : IntInf.int,
    globalSpanCost : IntInf.int,
    softBoundCost : IntInf.int,
    piecewiseCost : IntInf.int,
    totalCost : IntInf.int,
    dimResults : dim_result list,
    unperformed : int list
  }

  fun evaluateSolution (mv : M.model_view, routes : int list vector) : eval_solution option =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
    in
      if Vector.length routes <> nv then NONE
      else
        let
          val visited = Array.array (ni, ~1)
          val structOk = ref true
          fun markRoute v =
            if v >= nv then ()
            else
              let
                val vis = Vector.sub (routes, v)
                fun walk [] = ()
                  | walk (u :: us) =
                      if u < 0 orelse u >= ni orelse not (I.isVisit (idx, u)) then structOk := false
                      else if Array.sub (visited, u) >= 0 then structOk := false
                      else if not (vehicleAllowed (mv, u, v)) then structOk := false
                      else (Array.update (visited, u, v); walk us)
              in
                walk vis;
                if !structOk andalso not (checkRoutePdAndCompat (mv, v, vis)) then structOk := false else ();
                if !structOk then markRoute (v + 1) else ()
              end
          val () = markRoute 0
        in
          if not (!structOk) then NONE
          else
            let
              (* Check disjunctions and mandatory visits *)
              val inDisj = Array.array (ni, false)
              val disjs = #disjunctions mv
              val ndisj = Vector.length disjs
              fun checkDisjs (d, penAcc) =
                if d >= ndisj then SOME penAcc
                else
                  let
                    val dj = Vector.sub (disjs, d)
                    val cnt =
                      List.foldl (fn (u, c) =>
                        (Array.update (inDisj, u, true);
                         if Array.sub (visited, u) >= 0 then c + 1 else c)) 0 (#indices dj)
                  in
                    if cnt > #maxCardinality dj then NONE
                    else if cnt = 0 then
                      (case #penalty dj of
                         NONE => NONE
                       | SOME p => checkDisjs (d + 1, IntInf.+ (penAcc, p)))
                    else checkDisjs (d + 1, penAcc)
                  end
            in
              case checkDisjs (0, z0) of
                NONE => NONE
              | SOME disjPen =>
                  let
                    val visitsVec = I.visitIndices idx
                    val nvVisits = Vector.length visitsVec
                    val unperfRev = ref ([] : int list)
                    fun checkMand k =
                      if k >= nvVisits then true
                      else
                        let val u = Vector.sub (visitsVec, k)
                        in
                          if Array.sub (visited, u) < 0 then
                            if not (Array.sub (inDisj, u)) then false
                            else (unperfRev := u :: !unperfRev; checkMand (k + 1))
                          else checkMand (k + 1)
                        end
                    (* Verify cross-vehicle P&D pairing (both performed on same vehicle or both unperformed) *)
                    val pds = #pickupDeliveries mv
                    val npd = Vector.length pds
                    fun checkPdGlobal i =
                      if i >= npd then true
                      else
                        let
                          val pd = Vector.sub (pds, i)
                          val vp = Array.sub (visited, #pickup pd)
                          val vd = Array.sub (visited, #delivery pd)
                        in
                          vp = vd andalso checkPdGlobal (i + 1)
                        end
                  in
                    if not (checkMand 0) orelse not (checkPdGlobal 0) then NONE
                    else
                      case scheduleAll (mv, routes) of
                        NONE => NONE
                      | SOME dimRes =>
                          let
                            fun sumArcFix (v, aAcc, fAcc) =
                              if v >= nv then (aAcc, fAcc)
                              else
                                let val vis = Vector.sub (routes, v)
                                in
                                  if List.null vis then sumArcFix (v + 1, aAcc, fAcc)
                                  else
                                    sumArcFix (v + 1,
                                      IntInf.+ (aAcc, routeArcCost (mv, v, vis)),
                                      IntInf.+ (fAcc, Vector.sub (#vehicleFixedCosts mv, v)))
                                end
                            val (arcC, fixC) = sumArcFix (0, z0, z0)
                            val (spanC, gSpanC, softC, pwlC) =
                              List.foldl (fn (dr : dim_result, (s, g, sf, pw)) =>
                                (IntInf.+ (s, #spanCost dr),
                                 IntInf.+ (g, #globalSpanCost dr),
                                 IntInf.+ (sf, #softCost dr),
                                 IntInf.+ (pw, #pwlCost dr))) (z0, z0, z0, z0) dimRes
                            val tot =
                              IntInf.+ (IntInf.+ (IntInf.+ (arcC, fixC), disjPen),
                                        IntInf.+ (IntInf.+ (spanC, gSpanC), IntInf.+ (softC, pwlC)))
                          in
                            SOME {
                              arcCost = arcC,
                              fixedCost = fixC,
                              disjunctionPenalty = disjPen,
                              spanCost = spanC,
                              globalSpanCost = gSpanC,
                              softBoundCost = softC,
                              piecewiseCost = pwlC,
                              totalCost = tot,
                              dimResults = dimRes,
                              unperformed = List.rev (!unperfRev)
                            }
                          end
                  end
            end
        end
    end
end
