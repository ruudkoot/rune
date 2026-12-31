(* Mixed-Integer Nonlinear Programming (MINLP) solvers: Duran-Grossmann Outer
   Approximation (`outerApprox`) and Nonlinear Branch-and-Bound (`branchAndBound`).

   Implements: OPT_MINLP *)
structure OptMinlp :> OPT_MINLP =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense
  datatype var_kind = datatype OptMilp.var_kind

  datatype method =
      OuterApprox
    | BranchAndBound
    | Auto

  type problem = {
    sense : sense,
    n : int,
    m : int,
    x0 : RealVector.vector,
    colLower : RealVector.vector,
    colUpper : RealVector.vector,
    varKinds : var_kind vector,
    conLower : RealVector.vector,
    conUpper : RealVector.vector,
    evalObj : RealVector.vector -> real,
    evalGrad : (RealVector.vector -> RealVector.vector) option,
    evalCon : (RealVector.vector -> RealVector.vector) option,
    evalJac : (RealVector.vector -> SparseMat.f64) option,
    evalHessLag : (RealVector.vector * real * RealVector.vector -> SparseMat.f64) option,
    linA : SparseMat.f64 option,
    linLower : RealVector.vector option,
    linUpper : RealVector.vector option
  }

  type options = {
    method : method,
    tolInt : real,
    tolFeas : real,
    tolGap : real,
    maxNodes : int,
    nlpOptions : OptNlp.options,
    milpOptions : OptMilp.options,
    limits : OptLimits.t
  }

  type solution = {
    status : status,
    bestObj : real,
    bestBound : real,
    gap : real,
    x : RealVector.vector,
    primalRes : real,
    nodesExplored : int,
    nlpSolves : int,
    milpSolves : int
  }

  val defaultOptions : options = {
    method = Auto,
    tolInt = 1.0e~5,
    tolFeas = 1.0e~6,
    tolGap = 1.0e~5,
    maxNodes = 500,
    nlpOptions = {
      method = OptNlp.Sqp,
      hessianMode = OptNlp.ExactHessian,
      tolFeas = 1.0e~7,
      tolOpt = 1.0e~7,
      tolComp = 1.0e~7,
      maxIter = 250,
      maxFuncEvals = 5000,
      initMu = 0.1,
      initTrustRadius = 1.0,
      limits = L.default
    },
    milpOptions = OptMilp.defaultOptions,
    limits = L.default
  }

  fun validateOptions (opts : options) : unit =
    let
      val () = L.validate (#limits opts)
    in
      if not (Real.isFinite (#tolInt opts)) orelse #tolInt opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolInt must be finite and positive")
      else if not (Real.isFinite (#tolFeas opts)) orelse #tolFeas opts <= 0.0 then
        E.fail (E.InvalidConfig, "tolFeas must be finite and positive")
      else if not (Real.isFinite (#tolGap opts)) orelse #tolGap opts < 0.0 then
        E.fail (E.InvalidConfig, "tolGap must be finite and non-negative")
      else if #maxNodes opts <= 0 then
        E.fail (E.InvalidConfig, "maxNodes must be positive")
      else ()
    end

  fun isDisc (k : var_kind) : bool = k <> OptMilp.Continuous
  fun nearestInt (x : real) : real = Real.realRound x
  fun intViol (x : real) : real = Real.abs (x - nearestInt x)

  fun validateProblem (lim : L.t, prob : problem) : unit =
    let
      val n = #n prob
      val m = #m prob
    in
      if n < 0 orelse m < 0 then E.fail (E.InvalidModel, "n and m must be non-negative")
      else if n > #maxVars lim then E.fail (E.LimitExceeded, "n exceeds maxVars")
      else if m > #maxCons lim then E.fail (E.LimitExceeded, "m exceeds maxCons")
      else if RealVector.length (#x0 prob) <> n then E.fail (E.ShapeMismatch, "x0 length must equal n")
      else if Vector.length (#varKinds prob) <> n then E.fail (E.ShapeMismatch, "varKinds length must equal n")
      else (C.checkFiniteVec ("x0", #x0 prob);
            C.checkBoundVecs ("col", #colLower prob, #colUpper prob, n);
            C.checkBoundVecs ("con", #conLower prob, #conUpper prob, m))
    end

  fun tightenedBounds (prob : problem, tol : real) : (RealVector.vector * RealVector.vector) option =
    let
      val n = #n prob
      val lo = RealArray.array (n, 0.0)
      val hi = RealArray.array (n, 0.0)
      fun go j =
        if j >= n then true
        else
          let
            val l0 = RealVector.sub (#colLower prob, j)
            val u0 = RealVector.sub (#colUpper prob, j)
            val (l1, u1) =
              case Vector.sub (#varKinds prob, j) of
                OptMilp.Continuous => (l0, u0)
              | OptMilp.Binary =>
                  (if Real.isFinite l0 then Real.max (0.0, Real.realCeil (l0 - tol)) else 0.0,
                   if Real.isFinite u0 then Real.min (1.0, Real.realFloor (u0 + tol)) else 1.0)
              | OptMilp.Integer =>
                  (if Real.isFinite l0 then Real.realCeil (l0 - tol) else l0,
                   if Real.isFinite u0 then Real.realFloor (u0 + tol) else u0)
          in
            if l1 > u1 + tol then false
            else (RealArray.update (lo, j, l1); RealArray.update (hi, j, u1); go (j + 1))
          end
    in
      if go 0 then SOME (RealArray.vector lo, RealArray.vector hi) else NONE
    end

  fun primalViolation (prob : problem, cLo : RealVector.vector, cHi : RealVector.vector, x : RealVector.vector) : real =
    let
      val n = #n prob
      val m = #m prob
      fun vBox (j, mx) =
        if j >= n then mx
        else
          let val xj = RealVector.sub (x, j)
              val lj = RealVector.sub (cLo, j)
              val uj = RealVector.sub (cHi, j)
              val v1 = if Real.isFinite lj then Real.max (0.0, lj - xj) else 0.0
              val v2 = if Real.isFinite uj then Real.max (0.0, xj - uj) else 0.0
              val vi = if isDisc (Vector.sub (#varKinds prob, j)) then intViol xj else 0.0
          in vBox (j + 1, Real.max (mx, Real.max (vi, Real.max (v1, v2)))) end
      val v1 = vBox (0, 0.0)
      val v2 =
        case #evalCon prob of
          NONE => v1
        | SOME cf =>
            let val c = cf x
                fun vC (i, mx) =
                  if i >= m then mx
                  else
                    let val ci = RealVector.sub (c, i)
                        val l = RealVector.sub (#conLower prob, i)
                        val u = RealVector.sub (#conUpper prob, i)
                        val d1 = if Real.isFinite l then Real.max (0.0, l - ci) else 0.0
                        val d2 = if Real.isFinite u then Real.max (0.0, ci - u) else 0.0
                    in vC (i + 1, Real.max (mx, Real.max (d1, d2))) end
            in vC (0, v1) end
      val v3 =
        case (#linA prob, #linLower prob, #linUpper prob) of
          (SOME a, SOME ll, SOME lu) =>
            let val ax = C.spmvSafe (a, x)
                val ml = SparseMat.rows a
                fun vL (i, mx) =
                  if i >= ml then mx
                  else
                    let val ai = RealVector.sub (ax, i)
                        val l = RealVector.sub (ll, i)
                        val u = RealVector.sub (lu, i)
                        val d1 = if Real.isFinite l then Real.max (0.0, l - ai) else 0.0
                        val d2 = if Real.isFinite u then Real.max (0.0, ai - u) else 0.0
                    in vL (i + 1, Real.max (mx, Real.max (d1, d2))) end
            in vL (0, v2) end
        | _ => v2
    in v3 end

  fun fdGrad (f : RealVector.vector -> real, x : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length x
      val arr = C.vecToArr x
      val out = RealArray.array (n, 0.0)
      fun loop j =
        if j >= n then ()
        else
          let val xj = RealArray.sub (arr, j)
              val h = C.cbrtEps * Real.max (1.0, Real.abs xj)
              val () = RealArray.update (arr, j, xj + h)
              val fp = f (RealArray.vector arr)
              val () = RealArray.update (arr, j, xj - h)
              val fm = f (RealArray.vector arr)
              val () = RealArray.update (arr, j, xj)
          in RealArray.update (out, j, (fp - fm) / (2.0 * h)); loop (j + 1) end
    in loop 0; RealArray.vector out end

  fun fdJac (cf : RealVector.vector -> RealVector.vector, m : int, x : RealVector.vector) : SparseMat.f64 =
    let
      val n = RealVector.length x
      val arr = C.vecToArr x
      val trips = ref ([] : (int * int * real) list)
      fun colLoop j =
        if j >= n then ()
        else
          let val xj = RealArray.sub (arr, j)
              val h = C.cbrtEps * Real.max (1.0, Real.abs xj)
              val () = RealArray.update (arr, j, xj + h)
              val cp = cf (RealArray.vector arr)
              val () = RealArray.update (arr, j, xj - h)
              val cm = cf (RealArray.vector arr)
              val () = RealArray.update (arr, j, xj)
              fun rowLoop i =
                if i >= m then ()
                else
                  let val d = (RealVector.sub (cp, i) - RealVector.sub (cm, i)) / (2.0 * h)
                  in if Real.abs d > 0.0 then trips := (i, j, d) :: !trips else (); rowLoop (i + 1) end
          in rowLoop 0; colLoop (j + 1) end
    in colLoop 0; SparseMat.fromTriplets TensorDtype.f64 {rows = m, cols = n, entries = !trips} end

  fun solveNlpSub (opts : options, prob : problem, sign : real,
                   xStart : RealVector.vector, cLo : RealVector.vector, cHi : RealVector.vector) : OptNlp.solution =
    let
      val n = #n prob
      val xClamped = RealVector.tabulate (n, fn j =>
        C.clamp (RealVector.sub (cLo, j), RealVector.sub (cHi, j), RealVector.sub (xStart, j)))
      val evalObjMin = fn x => sign * (#evalObj prob x)
      val evalGradMin =
        Option.map (fn gf => fn x =>
          let val g = gf x in if Real.== (sign, 1.0) then g else RealVector.map (fn v => ~v) g end) (#evalGrad prob)
      val evalHessMin =
        Option.map (fn hf => fn (x, sigma, lam) => hf (x, sign * sigma, lam)) (#evalHessLag prob)
    in
      OptNlp.solve (#nlpOptions opts) {
        sense = Minimize, n = n, m = #m prob, x0 = xClamped,
        colLower = cLo, colUpper = cHi,
        conLower = #conLower prob, conUpper = #conUpper prob,
        evalObj = evalObjMin, evalGrad = evalGradMin,
        evalCon = #evalCon prob, evalJac = #evalJac prob, evalHessLag = evalHessMin,
        linA = #linA prob, linLower = #linLower prob, linUpper = #linUpper prob
      }
    end

  fun fracsOf (prob : problem, x : RealVector.vector, tolInt : real) : (int * real) list =
    let
      val n = #n prob
      fun go (j, acc) =
        if j >= n then List.rev acc
        else if isDisc (Vector.sub (#varKinds prob, j)) then
          let val v = intViol (RealVector.sub (x, j))
          in if v > tolInt then go (j + 1, (j, v) :: acc) else go (j + 1, acc) end
        else go (j + 1, acc)
    in go (0, []) end

  fun snapInt (prob : problem, x : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (#n prob, fn j =>
      if isDisc (Vector.sub (#varKinds prob, j)) then nearestInt (RealVector.sub (x, j))
      else RealVector.sub (x, j))

  fun relGap (inc : real, bnd : real) : real =
    if not (Real.isFinite inc) orelse not (Real.isFinite bnd) then Real.posInf
    else Real.max (0.0, (inc - bnd) / Real.max (1.0, Real.abs inc))

  (* ================================================================
     1. Nonlinear Branch-and-Bound (`branchAndBound`)
     ================================================================ *)

  type nl_node = {
    bound : real,
    colLo : RealVector.vector,
    colHi : RealVector.vector,
    warmX : RealVector.vector
  }

  datatype nl_heap =
      NhEmpty
    | NhNode of int * nl_node * nl_heap * nl_heap

  fun nhRank NhEmpty = 0 | nhRank (NhNode (r, _, _, _)) = r
  fun nhMake (x, a, b) = if nhRank a >= nhRank b then NhNode (nhRank b + 1, x, a, b) else NhNode (nhRank a + 1, x, b, a)
  fun nhMerge (h, NhEmpty) = h
    | nhMerge (NhEmpty, h) = h
    | nhMerge (h1 as NhNode (_, x, a1, b1), h2 as NhNode (_, y, a2, b2)) =
        if #bound x <= #bound y then nhMake (x, a1, nhMerge (b1, h2)) else nhMake (y, a2, nhMerge (h1, b2))
  fun nhPush (x, h) = nhMerge (NhNode (1, x, NhEmpty, NhEmpty), h)
  fun nhPop NhEmpty = NONE | nhPop (NhNode (_, x, a, b)) = SOME (x, nhMerge (a, b))
  fun nhPeek NhEmpty = NONE | nhPeek (NhNode (_, x, _, _)) = SOME (#bound x)

  fun runBranchAndBound (opts : options, prob : problem) : solution =
    let
      val n = #n prob
      val sign = case #sense prob of Minimize => 1.0 | Maximize => ~1.0
      val maxNodes = Int.min (#maxNodes opts, #maxBbNodes (#limits opts))
      val tolInt = #tolInt opts
      val tolFeas = #tolFeas opts
      val tolGap = #tolGap opts
      val nlpCount = ref 0
      val nodesCount = ref 0
    in
      case tightenedBounds (prob, tolFeas) of
        NONE =>
          {status = Infeasible, bestObj = sign * Real.posInf, bestBound = sign * Real.posInf,
           gap = Real.posInf, x = C.zerosVec n, primalRes = 1.0,
           nodesExplored = 0, nlpSolves = 0, milpSolves = 0}
      | SOME (rootLo, rootHi) =>
          let
            val bestObjRef = ref Real.posInf
            val bestXRef = ref (NONE : RealVector.vector option)

            fun setIdx (v, j, valJ) = RealVector.tabulate (n, fn i => if i = j then valJ else RealVector.sub (v, i))

            fun evalNode (cLo, cHi, warmX) : (nl_node * (int * real) list) option =
              let
                val () = nlpCount := !nlpCount + 1
                val sol = solveNlpSub (opts, prob, sign, warmX, cLo, cHi)
              in
                if #primalRes sol <= tolFeas * 10.0 andalso
                   (#status sol = Optimal orelse #status sol = Suboptimal) then
                  let
                    val fracs = fracsOf (prob, #x sol, tolInt)
                    val objVal = #objVal sol
                  in
                    if List.null fracs then
                      let
                        val xs = snapInt (prob, #x sol)
                        val v = primalViolation (prob, rootLo, rootHi, xs)
                        val fExact = sign * (#evalObj prob xs)
                      in
                        if v <= tolFeas * 10.0 andalso fExact < !bestObjRef then
                          (bestObjRef := fExact; bestXRef := SOME xs)
                        else ();
                        NONE
                      end
                    else if objVal >= !bestObjRef - 1.0e~7
                            orelse (Real.isFinite (!bestObjRef) andalso relGap (!bestObjRef, objVal) <= tolGap) then
                      NONE
                    else SOME ({bound = objVal, colLo = cLo, colHi = cHi, warmX = #x sol}, fracs)
                  end
                else NONE
              end

            val () = nodesCount := 1
            val rootRes = evalNode (rootLo, rootHi, #x0 prob)
          in
            case rootRes of
              NONE =>
                (case !bestXRef of
                   SOME x =>
                     {status = Optimal, bestObj = sign * (!bestObjRef), bestBound = sign * (!bestObjRef),
                      gap = 0.0, x = x, primalRes = primalViolation (prob, rootLo, rootHi, x),
                      nodesExplored = !nodesCount, nlpSolves = !nlpCount, milpSolves = 0}
                 | NONE =>
                     {status = Infeasible, bestObj = sign * Real.posInf, bestBound = sign * Real.posInf,
                      gap = Real.posInf, x = C.zerosVec n, primalRes = 1.0,
                      nodesExplored = !nodesCount, nlpSolves = !nlpCount, milpSolves = 0})
            | SOME (rNd, _) =>
                let
                  val rootBound = #bound rNd
                  fun loop (pq : nl_heap) : status * real =
                    if !nodesCount >= maxNodes then
                      (MaxNodes, Option.getOpt (nhPeek pq, if Real.isFinite (!bestObjRef) then !bestObjRef else rootBound))
                    else
                      case nhPop pq of
                        NONE =>
                          if isSome (!bestXRef) then (Optimal, !bestObjRef)
                          else (Infeasible, Real.posInf)
                      | SOME (nd, pq') =>
                          if #bound nd >= !bestObjRef - 1.0e~7
                             orelse (Real.isFinite (!bestObjRef) andalso relGap (!bestObjRef, #bound nd) <= tolGap) then
                            (Optimal, !bestObjRef)
                          else
                            let
                              val fracs = fracsOf (prob, #warmX nd, tolInt)
                            in
                              if List.null fracs then loop pq'
                              else
                                let
                                  val bestFrac = List.foldl (fn ((j, f), (bj, bf)) => if f > bf then (j, f) else (bj, bf)) (hd fracs) (tl fracs)
                                  val jBr = #1 bestFrac
                                  val xj = RealVector.sub (#warmX nd, jBr)
                                  val fl = Real.realFloor xj
                                  val cl = Real.realCeil xj
                                  val pq1 =
                                    if fl >= RealVector.sub (#colLo nd, jBr) - tolFeas then
                                      (nodesCount := !nodesCount + 1;
                                       case evalNode (#colLo nd, setIdx (#colHi nd, jBr, fl), #warmX nd) of
                                         SOME (cNd, _) => nhPush (cNd, pq')
                                       | NONE => pq')
                                    else pq'
                                  val pq2 =
                                    if !nodesCount < maxNodes andalso cl <= RealVector.sub (#colHi nd, jBr) + tolFeas then
                                      (nodesCount := !nodesCount + 1;
                                       case evalNode (setIdx (#colLo nd, jBr, cl), #colHi nd, #warmX nd) of
                                         SOME (cNd, _) => nhPush (cNd, pq1)
                                       | NONE => pq1)
                                    else pq1
                                in loop pq2 end
                            end
                  val (st, bndMin) = loop (nhPush (rNd, NhEmpty))
                  val (xOut, objMin, pRes) =
                    case !bestXRef of
                      SOME x => (x, !bestObjRef, primalViolation (prob, rootLo, rootHi, x))
                    | NONE => (C.zerosVec n, Real.posInf, 1.0)
                in
                  {status = st,
                   bestObj = if Real.isFinite objMin then sign * objMin else sign * Real.posInf,
                   bestBound = if Real.isFinite bndMin then sign * bndMin else sign * Real.posInf,
                   gap = if st = Optimal then 0.0 else relGap (objMin, bndMin),
                   x = xOut, primalRes = pRes,
                   nodesExplored = !nodesCount, nlpSolves = !nlpCount, milpSolves = 0}
                end
          end
    end

  (* ================================================================
     2. Duran-Grossmann Outer Approximation (`outerApprox`)
     ================================================================ *)

  fun runOuterApprox (opts : options, prob : problem) : solution =
    let
      val n = #n prob
      val m = #m prob
      val sign = case #sense prob of Minimize => 1.0 | Maximize => ~1.0
      val maxOuter = Int.min (Int.min (#maxNodes opts, #maxBbNodes (#limits opts)), 100)
      val tolInt = #tolInt opts
      val tolFeas = #tolFeas opts
      val tolGap = #tolGap opts
      val nlpCount = ref 0
      val milpCount = ref 0

      fun evalFMin x = sign * (#evalObj prob x)
      fun evalGMin x =
        case #evalGrad prob of
          SOME gf => let val g = gf x in if Real.== (sign, 1.0) then g else RealVector.map (fn v => ~v) g end
        | NONE => fdGrad (evalFMin, x)
      fun evalC x = case #evalCon prob of SOME cf => cf x | NONE => C.zerosVec 0
      fun evalJ x =
        if m = 0 then SparseMat.empty TensorDtype.f64 (0, n)
        else case #evalJac prob of SOME jf => jf x | NONE => fdJac (valOf (#evalCon prob), m, x)
    in
      case tightenedBounds (prob, tolFeas) of
        NONE =>
          {status = Infeasible, bestObj = sign * Real.posInf, bestBound = sign * Real.posInf,
           gap = Real.posInf, x = C.zerosVec n, primalRes = 1.0,
           nodesExplored = 0, nlpSolves = 0, milpSolves = 0}
      | SOME (rootLo, rootHi) =>
          let
            (* Initial continuous relaxation *)
            val () = nlpCount := 1
            val relSol = solveNlpSub (opts, prob, sign, #x0 prob, rootLo, rootHi)
          in
            if #status relSol = Infeasible then
              {status = Infeasible, bestObj = sign * Real.posInf, bestBound = sign * Real.posInf,
               gap = Real.posInf, x = C.zerosVec n, primalRes = 1.0,
               nodesExplored = 1, nlpSolves = 1, milpSolves = 0}
            else if List.null (fracsOf (prob, #x relSol, tolInt)) then
              let
                val xs = snapInt (prob, #x relSol)
                val obj = sign * evalFMin xs
              in
                {status = Optimal, bestObj = obj, bestBound = obj, gap = 0.0,
                 x = xs, primalRes = primalViolation (prob, rootLo, rootHi, xs),
                 nodesExplored = 1, nlpSolves = 1, milpSolves = 0}
              end
            else
              let
                (* Master MILP variables: x[0..n-1], eta = x[n] (epigraph of f(x)) *)
                val nMast = n + 1
                val bestUb = ref Real.posInf
                val bestX = ref (NONE : RealVector.vector option)
                val lowerBnd = ref (#objVal relSol)

                (* Master constraints accumulated as (terms, lo, hi) *)
                val cutRows = ref ([] : ((int * real) list * real * real) list)

                (* Add original linear constraints *)
                val () =
                  case (#linA prob, #linLower prob, #linUpper prob) of
                    (SOME a, SOME ll, SOME lu) =>
                      let
                        val csr = SparseMat.toCsr a
                        val ml = SparseMat.rows csr
                        val rp = SparseMat.rowPtr csr
                        val ci = SparseMat.colIdx csr
                        val vv = SparseMat.valuesReal csr
                        fun addR i =
                          if i >= ml then ()
                          else
                            let
                              val s = Vector.sub (rp, i)
                              val e = Vector.sub (rp, i + 1)
                              fun col (p, acc) = if p >= e then acc else col (p + 1, (Vector.sub (ci, p), RealVector.sub (vv, p)) :: acc)
                            in
                              cutRows := (col (s, []), RealVector.sub (ll, i), RealVector.sub (lu, i)) :: !cutRows;
                              addR (i + 1)
                            end
                      in addR 0 end
                  | _ => ()

                (* Add OA linearizations of objective and nonlinear constraints at point xk *)
                fun addOaLinearizations (xk : RealVector.vector) : unit =
                  let
                    val fk = evalFMin xk
                    val gk = evalGMin xk
                    val gx = C.dot (gk, xk)
                    (* Objective cut: grad f(xk)^T x - eta <= grad f(xk)^T xk - f(xk) *)
                    val objTerms = (n, ~1.0) :: List.tabulate (n, fn j => (j, RealVector.sub (gk, j)))
                    val () = cutRows := (objTerms, Real.negInf, gx - fk) :: !cutRows
                  in
                    if m > 0 then
                      let
                        val ck = evalC xk
                        val jk = SparseMat.toCsr (evalJ xk)
                        val rp = SparseMat.rowPtr jk
                        val ci = SparseMat.colIdx jk
                        val vv = SparseMat.valuesReal jk
                        fun addCon i =
                          if i >= m then ()
                          else
                            let
                              val s = Vector.sub (rp, i)
                              val e = Vector.sub (rp, i + 1)
                              fun collect (p, acc, dotAcc) =
                                if p >= e then (acc, dotAcc)
                                else
                                  let val j = Vector.sub (ci, p)
                                      val v = RealVector.sub (vv, p)
                                  in collect (p + 1, (j, v) :: acc, dotAcc + v * RealVector.sub (xk, j)) end
                              val (terms, jx) = collect (s, [], 0.0)
                              val cki = RealVector.sub (ck, i)
                              val lo = RealVector.sub (#conLower prob, i)
                              val hi = RealVector.sub (#conUpper prob, i)
                              val isEq = Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~10
                            in
                              if not isEq then
                                (if Real.isFinite hi then
                                   cutRows := (terms, Real.negInf, hi - cki + jx) :: !cutRows
                                 else ();
                                 if Real.isFinite lo then
                                   cutRows := (terms, lo - cki + jx, Real.posInf) :: !cutRows
                                 else ())
                              else ();
                              addCon (i + 1)
                            end
                      in addCon 0 end
                    else ()
                  end

                (* Add integer no-good cut for binary discrete combinations to prevent cycling *)
                val allBinDisc = Vector.all (fn k => k = OptMilp.Continuous orelse k = OptMilp.Binary) (#varKinds prob)
                fun addNoGoodBinary (xk : RealVector.vector) : unit =
                  if not allBinDisc then ()
                  else
                    let
                      val terms = ref ([] : (int * real) list)
                      val onesCount = ref 0
                      fun go j =
                        if j >= n then ()
                        else
                          (if Vector.sub (#varKinds prob, j) = OptMilp.Binary then
                             if RealVector.sub (xk, j) >= 0.5 then
                               (terms := (j, 1.0) :: !terms; onesCount := !onesCount + 1)
                             else
                               terms := (j, ~1.0) :: !terms
                           else ();
                           go (j + 1))
                      val () = go 0
                    in
                      (* sum_{j in B1} x_j - sum_{j in B0} x_j <= |B1| - 1 *)
                      if not (List.null (!terms)) then
                        cutRows := (!terms, Real.negInf, Real.fromInt (!onesCount - 1)) :: !cutRows
                      else ()
                    end

                val () = addOaLinearizations (#x relSol)

                fun solveMaster () : OptMilp.solution =
                  let
                    val rows = List.rev (!cutRows)
                    val mCur = List.length rows
                    val trips = ref ([] : (int * int * real) list)
                    val rLo = RealArray.array (mCur, Real.negInf)
                    val rHi = RealArray.array (mCur, Real.posInf)
                    val () = C.listAppi (fn (r, (ts, lo, hi)) =>
                      (List.app (fn (j, v) => if Real.abs v > 0.0 then trips := (r, j, v) :: !trips else ()) ts;
                       RealArray.update (rLo, r, lo);
                       RealArray.update (rHi, r, hi))) rows
                    val aMat = SparseMat.fromTriplets TensorDtype.f64 {rows = mCur, cols = nMast, entries = !trips}
                    val cObj = RealVector.tabulate (nMast, fn j => if j = n then 1.0 else 0.0)
                    val cLo = RealVector.tabulate (nMast, fn j =>
                      if j < n then RealVector.sub (rootLo, j) else Real.max (~1.0e12, !lowerBnd - 1.0e6))
                    val cHi = RealVector.tabulate (nMast, fn j =>
                      if j < n then RealVector.sub (rootHi, j)
                      else if Real.isFinite (!bestUb) then !bestUb - 1.0e~7 * Real.max (1.0, Real.abs (!bestUb))
                      else 1.0e12)
                    val vKinds = Vector.tabulate (nMast, fn j => if j < n then Vector.sub (#varKinds prob, j) else OptMilp.Continuous)
                    val () = milpCount := !milpCount + 1
                  in
                    OptMilp.solve (#milpOptions opts) {
                      sense = Minimize, c = cObj, objOffset = 0.0,
                      a = aMat, rowLower = RealArray.vector rLo, rowUpper = RealArray.vector rHi,
                      colLower = cLo, colUpper = cHi, varKinds = vKinds
                    }
                  end

                (* Solve NLP subproblem with integer variables fixed to yInt *)
                fun solveFixedNlp (yInt : RealVector.vector) : OptNlp.solution =
                  let
                    val fixLo = RealVector.tabulate (n, fn j =>
                      if isDisc (Vector.sub (#varKinds prob, j)) then nearestInt (RealVector.sub (yInt, j))
                      else RealVector.sub (rootLo, j))
                    val fixHi = RealVector.tabulate (n, fn j =>
                      if isDisc (Vector.sub (#varKinds prob, j)) then nearestInt (RealVector.sub (yInt, j))
                      else RealVector.sub (rootHi, j))
                    val () = nlpCount := !nlpCount + 1
                  in
                    solveNlpSub (opts, prob, sign, yInt, fixLo, fixHi)
                  end

                fun oaLoop (iter : int, yNext : RealVector.vector, visited : RealVector.vector list) : status * int =
                  if iter >= maxOuter then (MaxNodes, iter)
                  else
                    let
                      val subSol = solveFixedNlp yNext
                      val () =
                        if #primalRes subSol <= tolFeas * 10.0 andalso
                           (#status subSol = Optimal orelse #status subSol = Suboptimal) then
                          let
                            val xs = snapInt (prob, #x subSol)
                            val fx = evalFMin xs
                          in
                            if fx < !bestUb then (bestUb := fx; bestX := SOME xs) else ();
                            addOaLinearizations xs
                          end
                        else
                          addOaLinearizations (#x subSol)
                      val () = addNoGoodBinary yNext
                      val mSol = solveMaster ()
                    in
                      if #status mSol = Infeasible then
                        (if isSome (!bestX) then (Optimal, iter + 1) else (Infeasible, iter + 1))
                      else if #status mSol <> Optimal then
                        (if isSome (!bestX) andalso relGap (!bestUb, !lowerBnd) <= tolGap then (Optimal, iter + 1)
                         else (#status mSol, iter + 1))
                      else
                        let
                          val lbNew = Real.max (!lowerBnd, #bestBound mSol)
                          val () = lowerBnd := lbNew
                          val yCand = RealVector.tabulate (n, fn j => RealVector.sub (#x mSol, j))
                          fun sameInt (a, b) =
                            let
                              fun eq j =
                                if j >= n then true
                                else if isDisc (Vector.sub (#varKinds prob, j)) then
                                  Real.abs (nearestInt (RealVector.sub (a, j)) - nearestInt (RealVector.sub (b, j))) <= 0.1 andalso eq (j + 1)
                                else eq (j + 1)
                            in eq 0 end
                          val alreadySeen = List.exists (fn v => sameInt (v, yCand)) (yNext :: visited)
                        in
                          if Real.isFinite (!bestUb) andalso (relGap (!bestUb, lbNew) <= tolGap orelse !bestUb - lbNew <= 1.0e~6) then
                            (Optimal, iter + 1)
                          else if alreadySeen then
                            (if isSome (!bestX) then (Optimal, iter + 1) else (Stalled, iter + 1))
                          else
                            oaLoop (iter + 1, yCand, yNext :: visited)
                        end
                    end

                val yStart = snapInt (prob, #x relSol)
                val (st, iters) = oaLoop (0, yStart, [])
                val (xOut, objMin, pRes) =
                  case !bestX of
                    SOME x => (x, !bestUb, primalViolation (prob, rootLo, rootHi, x))
                  | NONE => (C.zerosVec n, Real.posInf, 1.0)
              in
                {status = st,
                 bestObj = if Real.isFinite objMin then sign * objMin else sign * Real.posInf,
                 bestBound = if st = Optimal andalso Real.isFinite objMin then sign * objMin else sign * (!lowerBnd),
                 gap = if st = Optimal then 0.0 else relGap (objMin, !lowerBnd),
                 x = xOut, primalRes = pRes,
                 nodesExplored = iters, nlpSolves = !nlpCount, milpSolves = !milpCount}
              end
          end
    end

  fun solve (opts : options) (prob : problem) : solution =
    let
      val () = validateOptions opts
      val () = validateProblem (#limits opts, prob)
    in
      case #method opts of
        OuterApprox => runOuterApprox (opts, prob)
      | BranchAndBound => runBranchAndBound (opts, prob)
      | Auto =>
          (* Use Outer Approximation when all nonlinear constraints are inequalities,
             else Branch-and-Bound for non-convex equalities *)
          let
            val m = #m prob
            fun hasNlEq i =
              if i >= m then false
              else
                let val lo = RealVector.sub (#conLower prob, i)
                    val hi = RealVector.sub (#conUpper prob, i)
                in (Real.isFinite lo andalso Real.isFinite hi andalso (hi - lo) <= 1.0e~10)
                   orelse hasNlEq (i + 1) end
          in
            if hasNlEq 0 then runBranchAndBound (opts, prob)
            else
              let val oa = runOuterApprox (opts, prob)
              in
                if #status oa = Optimal then oa
                else runBranchAndBound (opts, prob)
              end
          end
    end

  fun setMethod (m : method, opts : options) : options = {
    method = m, tolInt = #tolInt opts, tolFeas = #tolFeas opts, tolGap = #tolGap opts,
    maxNodes = #maxNodes opts, nlpOptions = #nlpOptions opts,
    milpOptions = #milpOptions opts, limits = #limits opts
  }

  fun outerApprox opts prob = solve (setMethod (OuterApprox, opts)) prob
  fun branchAndBound opts prob = solve (setMethod (BranchAndBound, opts)) prob
end
