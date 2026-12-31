(* Quadratic Assignment Problem (QAP) exact linearizations and Robust Tabu Search.

   Implements: QAP *)
structure Qap :> QAP =
struct
  structure E = CombOptError
  structure L = CombOptLimits

  datatype status =
      Optimal
    | Feasible
    | Infeasible
    | LimitReached

  datatype algorithm =
      ExactCpSat
    | ExactMilp
    | RobustTabu
    | TwoOpt
    | Auto

  type problem = {
    name : string,
    n : int,
    weights : IntInf.int vector vector,
    distances : IntInf.int vector vector,
    bestKnown : IntInf.int option
  }

  type options = {
    algorithm : algorithm,
    maxIterations : int,
    tabuMinTenure : int,
    tabuMaxTenure : int,
    numRestarts : int,
    limits : CombOptLimits.t
  }

  type solution = {
    status : status,
    permutation : int vector,
    cost : IntInf.int,
    lowerBound : IntInf.int option,
    algorithmUsed : algorithm,
    iterations : int
  }

  type check_report = {
    feasible : bool,
    cost : IntInf.int,
    violations : string list
  }

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1
  val zm1 : IntInf.int = IntInf.fromInt ~1
  fun ii (n : int) : IntInf.int = IntInf.fromInt n
  fun infToReal (x : IntInf.int) : real = Rational.toReal (Rational.fromIntInf x)

  val defaultOptions : options = {
    algorithm = Auto,
    maxIterations = 5000,
    tabuMinTenure = 0,
    tabuMaxTenure = 0,
    numRestarts = 3,
    limits = L.default
  }

  fun statusToString st =
    case st of
      Optimal => "OPTIMAL"
    | Feasible => "FEASIBLE"
    | Infeasible => "INFEASIBLE"
    | LimitReached => "LIMIT_REACHED"

  fun algorithmToString alg =
    case alg of
      ExactCpSat => "EXACT_CP_SAT"
    | ExactMilp => "EXACT_MILP"
    | RobustTabu => "ROBUST_TABU"
    | TwoOpt => "TWO_OPT"
    | Auto => "AUTO"

  fun validateProblem (lim : L.t) (prob : problem) : unit =
    let
      val () = L.validate lim
      val n = #n prob
      val () =
        if n < 0 then E.fail (E.InvalidModel, "QAP order n must be non-negative")
        else if n > #maxQapN lim then
          E.fail (E.LimitExceeded, "QAP order " ^ Int.toString n
                  ^ " exceeds maxQapN " ^ Int.toString (#maxQapN lim))
        else if Vector.length (#weights prob) <> n then
          E.fail (E.InvalidModel, "QAP weights row count does not match n")
        else if Vector.length (#distances prob) <> n then
          E.fail (E.InvalidModel, "QAP distances row count does not match n")
        else ()
      val () =
        Vector.appi (fn (i, row) =>
          if Vector.length row <> n then
            E.fail (E.InvalidModel, "QAP weights row " ^ Int.toString i ^ " length mismatch")
          else ()) (#weights prob)
      val () =
        Vector.appi (fn (i, row) =>
          if Vector.length row <> n then
            E.fail (E.InvalidModel, "QAP distances row " ^ Int.toString i ^ " length mismatch")
          else ()) (#distances prob)
    in () end

  fun evalRaw (prob : problem, p : int vector) : IntInf.int =
    let
      val n = #n prob
      val f = #weights prob
      val d = #distances prob
      fun outer (i, acc) =
        if i >= n then acc
        else
          let
            val fi = Vector.sub (f, i)
            val dpi = Vector.sub (d, Vector.sub (p, i))
            fun inner (j, a2) =
              if j >= n then outer (i + 1, a2)
              else
                let val term = IntInf.* (Vector.sub (fi, j), Vector.sub (dpi, Vector.sub (p, j)))
                in inner (j + 1, IntInf.+ (a2, term)) end
          in inner (0, acc) end
    in outer (0, z0) end

  fun checkSolution (prob : problem, perm : int vector) : check_report =
    let
      val n = #n prob
    in
      if Vector.length perm <> n then
        {feasible = false, cost = z0,
         violations = ["permutation length " ^ Int.toString (Vector.length perm)
                       ^ " does not match QAP order " ^ Int.toString n]}
      else
        let
          val seen = Array.array (n, false)
          val violsRev = ref ([] : string list)
          val () =
            Vector.appi (fn (i, loc) =>
              if loc < 0 orelse loc >= n then
                violsRev := ("facility " ^ Int.toString i ^ " assigned out-of-range location " ^ Int.toString loc) :: !violsRev
              else if Array.sub (seen, loc) then
                violsRev := ("duplicate location " ^ Int.toString loc) :: !violsRev
              else Array.update (seen, loc, true)) perm
          val viols = List.rev (!violsRev)
        in
          if not (List.null viols) then
            {feasible = false, cost = z0, violations = viols}
          else
            {feasible = true, cost = evalRaw (prob, perm), violations = []}
        end
    end

  fun evaluate (prob : problem, perm : int vector) : IntInf.int =
    let val rep = checkSolution (prob, perm)
    in
      if #feasible rep then #cost rep
      else E.fail (E.InvalidIndex, String.concatWith "; " (#violations rep))
    end

  (* Exact O(n) swap delta for general (possibly asymmetric) QAP matrices F and D *)
  fun swapDelta (prob : problem, p : int array, r : int, s : int) : IntInf.int =
    let
      val n = #n prob
      val f = #weights prob
      val d = #distances prob
      val pr = Array.sub (p, r)
      val ps = Array.sub (p, s)
      val fr = Vector.sub (f, r)
      val fs = Vector.sub (f, s)
      val dpr = Vector.sub (d, pr)
      val dps = Vector.sub (d, ps)
      val diag =
        IntInf.+ (
          IntInf.* (IntInf.- (Vector.sub (fr, r), Vector.sub (fs, s)),
                    IntInf.- (Vector.sub (dps, ps), Vector.sub (dpr, pr))),
          IntInf.* (IntInf.- (Vector.sub (fr, s), Vector.sub (fs, r)),
                    IntInf.- (Vector.sub (dps, pr), Vector.sub (dpr, ps))))
      fun loop (k, acc) =
        if k >= n then acc
        else if k = r orelse k = s then loop (k + 1, acc)
        else
          let
            val pk = Array.sub (p, k)
            val fk = Vector.sub (f, k)
            val dpk = Vector.sub (d, pk)
            val t1 = IntInf.* (IntInf.- (Vector.sub (fk, r), Vector.sub (fk, s)),
                               IntInf.- (Vector.sub (dpk, ps), Vector.sub (dpk, pr)))
            val t2 = IntInf.* (IntInf.- (Vector.sub (fr, k), Vector.sub (fs, k)),
                               IntInf.- (Vector.sub (dps, pk), Vector.sub (dpr, pk)))
          in loop (k + 1, IntInf.+ (acc, IntInf.+ (t1, t2))) end
    in loop (0, diag) end

  fun shufflePerm (n : int, rng0 : Random.gen) : int array * Random.gen =
    let
      val arr = Array.tabulate (n, fn i => i)
      fun lp (i, g) =
        if i <= 0 then (arr, g)
        else
          let
            val (j, g1) = Random.int (0, i) g
            val tmp = Array.sub (arr, i)
          in
            Array.update (arr, i, Array.sub (arr, j));
            Array.update (arr, j, tmp);
            lp (i - 1, g1)
          end
    in lp (n - 1, rng0) end

  (* ---- Steepest-Descent 2-Opt Local Search ---- *)

  fun runTwoOpt (prob : problem, maxIters : int, numRestarts : int, rng0 : Random.gen)
      : solution * Random.gen =
    let
      val n = #n prob
      val bestPerm = ref (Vector.tabulate (n, fn i => i))
      val bestCost = ref (evalRaw (prob, !bestPerm))
      val totalIters = ref 0

      fun oneRun (p : int array) : unit =
        let
          val curCost = ref (evalRaw (prob, Array.vector p))
          val () =
            if IntInf.< (!curCost, !bestCost) then
              (bestCost := !curCost; bestPerm := Array.vector p)
            else ()
          fun step () =
            if !totalIters >= maxIters then ()
            else
              let
                val () = totalIters := !totalIters + 1
                val bestMove = ref (NONE : (int * int * IntInf.int) option)
                fun outer r =
                  if r >= n then ()
                  else
                    let
                      fun inner s =
                        if s >= n then outer (r + 1)
                        else
                          let val del = swapDelta (prob, p, r, s)
                          in
                            if IntInf.< (del, z0) then
                              (case !bestMove of
                                 NONE => bestMove := SOME (r, s, del)
                               | SOME (_, _, bd) => if IntInf.< (del, bd) then bestMove := SOME (r, s, del) else ())
                            else ();
                            inner (s + 1)
                          end
                    in inner (r + 1) end
                val () = outer 0
              in
                case !bestMove of
                  NONE => ()
                | SOME (r, s, del) =>
                    let val tmp = Array.sub (p, r)
                    in
                      Array.update (p, r, Array.sub (p, s));
                      Array.update (p, s, tmp);
                      curCost := IntInf.+ (!curCost, del);
                      if IntInf.< (!curCost, !bestCost) then
                        (bestCost := !curCost; bestPerm := Array.vector p)
                      else ();
                      step ()
                    end
              end
        in step () end

      fun restarts (k, g) =
        if k >= numRestarts orelse !totalIters >= maxIters then g
        else
          let
            val (p, g1) =
              if k = 0 then (Array.tabulate (n, fn i => i), g)
              else shufflePerm (n, g)
            val () = oneRun p
          in restarts (k + 1, g1) end
      val rngOut = restarts (0, rng0)
    in
      ({status = Feasible,
        permutation = !bestPerm,
        cost = !bestCost,
        lowerBound = NONE,
        algorithmUsed = TwoOpt,
        iterations = !totalIters}, rngOut)
    end

  (* ---- Taillard's Deterministic Robust Tabu Search ---- *)

  fun runRobustTabu (prob : problem, opts : options, maxIters : int, rng0 : Random.gen)
      : solution * Random.gen =
    let
      val n = #n prob
      val minTen =
        if #tabuMinTenure opts > 0 then #tabuMinTenure opts
        else Int.max (2, (9 * n) div 10)
      val maxTen =
        if #tabuMaxTenure opts > 0 then Int.max (minTen, #tabuMaxTenure opts)
        else Int.max (minTen + 1, (11 * n + 9) div 10)
      val numRestarts = Int.max (1, #numRestarts opts)
      val itersPerRun = Int.max (1, maxIters div numRestarts)
      val aspirationDiv = Int.max (5 * n, 2 * n * n)

      val globalBestPerm = ref (Vector.tabulate (n, fn i => i))
      val globalBestCost = ref (evalRaw (prob, !globalBestPerm))
      val totalIters = ref 0

      fun singleRun (startP : int array, g0 : Random.gen) : Random.gen =
        let
          val p = startP
          val curCost = ref (evalRaw (prob, Array.vector p))
          val () =
            if IntInf.< (!curCost, !globalBestCost) then
              (globalBestCost := !curCost; globalBestPerm := Array.vector p)
            else ()
          (* tabu[facility * n + location] = earliest iteration allowed *)
          val tabu = Array.array (n * n, 0)

          fun loop (it : int, g : Random.gen) : Random.gen =
            if it > itersPerRun orelse !totalIters >= maxIters then g
            else
              let
                val () = totalIters := !totalIters + 1
                val bestCand = ref (NONE : (int * int * IntInf.int * bool) option)
                fun outer r =
                  if r >= n then ()
                  else
                    let
                      val pr = Array.sub (p, r)
                      fun inner s =
                        if s >= n then outer (r + 1)
                        else
                          let
                            val ps = Array.sub (p, s)
                            val del = swapDelta (prob, p, r, s)
                            val candCost = IntInf.+ (!curCost, del)
                            val isAsp = IntInf.< (candCost, !globalBestCost)
                            val isTabu =
                              Array.sub (tabu, r * n + ps) >= it
                              andalso Array.sub (tabu, s * n + pr) >= it
                            val isDiv =
                              not isAsp andalso
                              Array.sub (tabu, r * n + ps) < it - aspirationDiv
                              andalso Array.sub (tabu, s * n + pr) < it - aspirationDiv
                          in
                            if isAsp orelse not isTabu then
                              (case !bestCand of
                                 NONE => bestCand := SOME (r, s, del, isAsp orelse isDiv)
                               | SOME (_, _, bd, bPrio) =>
                                   if isAsp andalso not bPrio then
                                     bestCand := SOME (r, s, del, true)
                                   else if (isAsp = bPrio) andalso IntInf.< (del, bd) then
                                     bestCand := SOME (r, s, del, isAsp)
                                   else ())
                            else ();
                            inner (s + 1)
                          end
                    in inner (r + 1) end
                val () = outer 0
              in
                case !bestCand of
                  NONE =>
                    (* Fallback: pick best move ignoring tabu *)
                    let
                      val fb = ref (0, 1, swapDelta (prob, p, 0, 1))
                      fun fOut r =
                        if r >= n then ()
                        else
                          let
                            fun fIn s =
                              if s >= n then fOut (r + 1)
                              else
                                let val d = swapDelta (prob, p, r, s)
                                in
                                  if IntInf.< (d, #3 (!fb)) then fb := (r, s, d) else ();
                                  fIn (s + 1)
                                end
                          in fIn (r + 1) end
                      val () = fOut 0
                      val (r, s, del) = !fb
                      val pr = Array.sub (p, r) val ps = Array.sub (p, s)
                      val (t1, g1) = Random.int (minTen, maxTen) g
                      val (t2, g2) = Random.int (minTen, maxTen) g1
                    in
                      Array.update (p, r, ps);
                      Array.update (p, s, pr);
                      Array.update (tabu, r * n + pr, it + t1);
                      Array.update (tabu, s * n + ps, it + t2);
                      curCost := IntInf.+ (!curCost, del);
                      if IntInf.< (!curCost, !globalBestCost) then
                        (globalBestCost := !curCost; globalBestPerm := Array.vector p)
                      else ();
                      loop (it + 1, g2)
                    end
                | SOME (r, s, del, _) =>
                    let
                      val pr = Array.sub (p, r) val ps = Array.sub (p, s)
                      val (t1, g1) = Random.int (minTen, maxTen) g
                      val (t2, g2) = Random.int (minTen, maxTen) g1
                    in
                      Array.update (p, r, ps);
                      Array.update (p, s, pr);
                      Array.update (tabu, r * n + pr, it + t1);
                      Array.update (tabu, s * n + ps, it + t2);
                      curCost := IntInf.+ (!curCost, del);
                      if IntInf.< (!curCost, !globalBestCost) then
                        (globalBestCost := !curCost; globalBestPerm := Array.vector p)
                      else ();
                      loop (it + 1, g2)
                    end
              end
        in loop (1, g0) end

      fun restarts (k, g) =
        if k >= numRestarts orelse !totalIters >= maxIters then g
        else
          let
            val (p, g1) = shufflePerm (n, g)
            val g2 = singleRun (p, g1)
          in restarts (k + 1, g2) end
      val rngOut = restarts (0, rng0)
    in
      ({status = Feasible,
        permutation = !globalBestPerm,
        cost = !globalBestCost,
        lowerBound = NONE,
        algorithmUsed = RobustTabu,
        iterations = !totalIters}, rngOut)
    end

  (* ---- Kaufman-Broeckx Exact Bounds Helper ---- *)

  fun kbBounds (prob : problem, i : int, k : int) : IntInf.int * IntInf.int =
    let
      val n = #n prob
      val fi = Vector.sub (#weights prob, i)
      val dk = Vector.sub (#distances prob, k)
      fun sumJ (j, loAcc, hiAcc) =
        if j >= n then (loAcc, hiAcc)
        else
          let
            val fij = Vector.sub (fi, j)
            fun scanL (l, mn, mx) =
              if l >= n then (mn, mx)
              else
                let val prod = IntInf.* (fij, Vector.sub (dk, l))
                in scanL (l + 1, IntInf.min (mn, prod), IntInf.max (mx, prod)) end
            val p0 = IntInf.* (fij, Vector.sub (dk, 0))
            val (mnJ, mxJ) = scanL (1, p0, p0)
          in sumJ (j + 1, IntInf.+ (loAcc, mnJ), IntInf.+ (hiAcc, mxJ)) end
    in sumJ (0, z0, z0) end

  (* ---- Exact CP-SAT Kaufman-Broeckx Linearization ---- *)

  fun solveExactCpSat (prob : problem, lim : L.t, maxIters : int) : solution =
    let
      val n = #n prob
      val () =
        if n > 16 then
          E.fail (E.LimitExceeded, "Qap.ExactCpSat supports n <= 16, got " ^ Int.toString n)
        else ()
      val f = #weights prob
      val d = #distances prob
      val cp0 = CpModel.withName (#name prob, CpModel.empty ())

      (* x[i*n + k] in {0, 1}, w[i*n + k] = x_{i,k} * sum_{j,l} F[i,j]*D[k,l]*x_{j,l} *)
      fun mkX (idx, cp, acc) =
        if idx >= n * n then (Vector.fromList (List.rev acc), cp)
        else
          let val (v, cp') = CpModel.addBoolVar ("x_" ^ Int.toString idx) cp
          in mkX (idx + 1, cp', v :: acc) end
      val (xVars, cp1) = mkX (0, cp0, [])

      (* Assignment constraints: sum_k x_{i,k} = 1 and sum_i x_{i,k} = 1 *)
      fun addRows (i, cp) =
        if i >= n then cp
        else
          let
            val lits = List.tabulate (n, fn k => Vector.sub (xVars, i * n + k))
            val (_, cp') = CpModel.addExactlyOne lits cp
          in addRows (i + 1, cp') end
      fun addCols (k, cp) =
        if k >= n then cp
        else
          let
            val lits = List.tabulate (n, fn i => Vector.sub (xVars, i * n + k))
            val (_, cp') = CpModel.addExactlyOne lits cp
          in addCols (k + 1, cp') end
      val cp2 = addCols (0, addRows (0, cp1))

      (* w_{i,k} variables + half-reified exact linearization + Kaufman-Broeckx LP cut *)
      fun mkW (i, k, cp, acc) =
        if i >= n then (Vector.fromList (List.rev acc), cp)
        else if k >= n then mkW (i + 1, 0, cp, acc)
        else
          let
            val (loIK, hiIK) = kbBounds (prob, i, k)
            val wLo = IntInf.min (z0, loIK)
            val wHi = IntInf.max (z0, hiIK)
            val (wv, c1) = CpModel.addIntVar {name = "w_" ^ Int.toString i ^ "_" ^ Int.toString k,
                                              min = wLo, max = wHi} cp
            val xik = Vector.sub (xVars, i * n + k)
            val fi = Vector.sub (f, i)
            val dk = Vector.sub (d, k)
            val vsRev = ref ([wv] : int list)
            val csRev = ref ([z1] : IntInf.int list)
            val () =
              let
                fun lpJ j =
                  if j >= n then ()
                  else
                    let
                      val fij = Vector.sub (fi, j)
                      fun lpL l =
                        if l >= n then lpJ (j + 1)
                        else
                          let val prod = IntInf.* (fij, Vector.sub (dk, l))
                          in
                            if prod <> z0 then
                              (vsRev := Vector.sub (xVars, j * n + l) :: !vsRev;
                               csRev := IntInf.~ prod :: !csRev)
                            else ();
                            lpL (l + 1)
                          end
                    in if fij = z0 then lpJ (j + 1) else lpL 0 end
              in lpJ 0 end
            val vs = Vector.fromList (List.rev (!vsRev))
            val cs = Vector.fromList (List.rev (!csRev))
            val nonNeg = FdDomain.interval (FdDomain.Finite z0, FdDomain.PosInf)
            (* Enforced: x_{i,k} = 1 => w_{i,k} - c_{i,k}(x) >= 0 *)
            val (_, c2) = CpModel.addConstraintWith {
              name = "", enforcementLiterals = [xik],
              kind = CpModel.Linear {vars = vs, coeffs = cs, domain = nonNeg}
            } c1
            (* Enforced: x_{i,k} = 0 => w_{i,k} >= 0 *)
            val (_, c3) = CpModel.addConstraintWith {
              name = "", enforcementLiterals = [CpModel.notLit xik],
              kind = CpModel.Linear {vars = Vector.fromList [wv], coeffs = Vector.fromList [z1], domain = nonNeg}
            } c2
            (* Unconditional Kaufman-Broeckx cut for stronger LP relaxation *)
            val bigM = IntInf.max (z0, IntInf.- (hiIK, wLo))
            val c4 =
              if IntInf.> (bigM, z0) then
                let
                  val (_, cCut) = CpModel.addLinear {
                    vars = Vector.foldr op:: [xik] vs,
                    coeffs = Vector.foldr op:: [IntInf.~ bigM] cs,
                    domain = FdDomain.interval (FdDomain.Finite (IntInf.~ bigM), FdDomain.PosInf)
                  } c3
                in cCut end
              else c3
          in mkW (i, k + 1, c4, wv :: acc) end
      val (wVars, cp3) = mkW (0, 0, cp2, [])
      val cp4 = CpModel.minimize (Vector.foldr (fn (w, a) => (z1, w) :: a) [] wVars, 0.0) cp3

      val cpLim0 = CpSatLimits.default
      val cpLim : CpSatLimits.t = {
        maxVars = Int.max (CpModel.numVars cp4 + 32, #maxVars cpLim0),
        maxConstraints = Int.max (CpModel.numConstraints cp4 + 32, #maxConstraints cpLim0),
        maxBoolLiterals = #maxBoolLiterals cpLim0,
        maxDomainIntervals = #maxDomainIntervals cpLim0,
        maxConflicts = Int.max (2000, maxIters),
        maxBranches = Int.max (2000, maxIters),
        maxLpSolves = #maxLpSolves cpLim0,
        maxPresolvePasses = #maxPresolvePasses cpLim0,
        maxBytes = #maxBytes lim
      }
      val cpOpts : CpSolver.options = {
        presolve = true,
        symmetry = false,
        probing = true,
        useLp = true,
        useCuts = false,
        maxCutRounds = 0,
        searchBranching = CpSolver.AutomaticSearch,
        enumerateAllSolutions = false,
        maxSolutions = NONE,
        fillTightenedDomains = false,
        randomSeed = 0w1,
        limits = cpLim
      }
      val resp = CpSolver.solve cpOpts cp4
      val steps = IntInf.toInt (#numBranches (#stats resp)) handle Overflow => maxIters
    in
      if Vector.length (#solution resp) = 0 then
        {status = LimitReached, permutation = Vector.fromList [], cost = z0,
         lowerBound = NONE, algorithmUsed = ExactCpSat, iterations = steps}
      else
        let
          val sv = #solution resp
          val perm =
            Vector.tabulate (n, fn i =>
              let
                fun findK k =
                  if k + 1 >= n then k
                  else if Vector.sub (sv, Vector.sub (xVars, i * n + k)) = z1 then k
                  else findK (k + 1)
              in findK 0 end)
          val exactCost = evalRaw (prob, perm)
          val st =
            case #status resp of
              CpSolver.Optimal => Optimal
            | CpSolver.Feasible => Feasible
            | _ => LimitReached
          val lb =
            case st of
              Optimal => SOME exactCost
            | _ => #innerObjectiveLowerBound resp
        in
          {status = st, permutation = perm, cost = exactCost,
           lowerBound = lb, algorithmUsed = ExactCpSat, iterations = steps}
        end
    end

  (* ---- Exact MILP Kaufman-Broeckx Linearization ---- *)

  fun solveExactMilp (prob : problem, lim : L.t, maxIters : int) : solution =
    let
      val n = #n prob
      val () =
        if n > 12 then
          E.fail (E.LimitExceeded, "Qap.ExactMilp supports n <= 12, got " ^ Int.toString n)
        else ()
      val f = #weights prob
      val d = #distances prob
      val nn = n * n
      val nVars = 2 * nn (* 0..nn-1: x_{i,k} binary; nn..2*nn-1: w_{i,k} continuous *)
      val nRows = 2 * n + 2 * nn
      val tripsRev = ref ([] : (int * int * real) list)
      val rLoArr = Array.array (nRows, 0.0)
      val rHiArr = Array.array (nRows, 0.0)

      (* Row assignment sum_k x_{i,k} = 1 *)
      val () =
        let
          fun lpI i =
            if i >= n then ()
            else
              (Array.update (rLoArr, i, 1.0);
               Array.update (rHiArr, i, 1.0);
               let fun lpK k = if k >= n then () else (tripsRev := (i, i * n + k, 1.0) :: !tripsRev; lpK (k + 1))
               in lpK 0 end;
               lpI (i + 1))
        in lpI 0 end

      (* Col assignment sum_i x_{i,k} = 1 *)
      val () =
        let
          fun lpK k =
            if k >= n then ()
            else
              (Array.update (rLoArr, n + k, 1.0);
               Array.update (rHiArr, n + k, 1.0);
               let fun lpI i = if i >= n then () else (tripsRev := (n + k, i * n + k, 1.0) :: !tripsRev; lpI (i + 1))
               in lpI 0 end;
               lpK (k + 1))
        in lpK 0 end

      val colLoArr = Array.tabulate (nVars, fn _ => 0.0)
      val colHiArr = Array.tabulate (nVars, fn v => if v < nn then 1.0 else Real.posInf)

      (* Kaufman-Broeckx rows per (i, k) *)
      val () =
        let
          fun lpI i =
            if i >= n then ()
            else
              let
                val fi = Vector.sub (f, i)
                fun lpK k =
                  if k >= n then lpI (i + 1)
                  else
                    let
                      val idx = i * n + k
                      val wVar = nn + idx
                      val (loIK, hiIK) = kbBounds (prob, i, k)
                      val minNegLo = IntInf.min (z0, loIK)
                      val bigM = IntInf.max (z0, hiIK)
                      val () = Array.update (colLoArr, wVar, infToReal minNegLo)
                      (* Row A: w_{i,k} - min(0, L_{i,k}) * x_{i,k} >= 0 *)
                      val rA = 2 * n + 2 * idx
                      val () = Array.update (rLoArr, rA, 0.0)
                      val () = Array.update (rHiArr, rA, Real.posInf)
                      val () = tripsRev := (rA, wVar, 1.0) :: !tripsRev
                      val () =
                        if minNegLo <> z0 then
                          tripsRev := (rA, idx, ~ (infToReal minNegLo)) :: !tripsRev
                        else ()
                      (* Row B: w_{i,k} - sum_{j,l} F[i,j]*D[k,l]*x_{j,l} - M_{i,k}*x_{i,k} >= -M_{i,k} *)
                      val rB = rA + 1
                      val () = Array.update (rLoArr, rB, ~ (infToReal bigM))
                      val () = Array.update (rHiArr, rB, Real.posInf)
                      val () = tripsRev := (rB, wVar, 1.0) :: !tripsRev
                      val dk = Vector.sub (d, k)
                      fun lpJ j =
                        if j >= n then ()
                        else
                          let
                            val fij = Vector.sub (fi, j)
                            fun lpL l =
                              if l >= n then lpJ (j + 1)
                              else
                                let
                                  val jl = j * n + l
                                  val baseC = IntInf.* (fij, Vector.sub (dk, l))
                                  val totalC = if jl = idx then IntInf.+ (baseC, bigM) else baseC
                                in
                                  if totalC <> z0 then
                                    tripsRev := (rB, jl, ~ (infToReal totalC)) :: !tripsRev
                                  else ();
                                  lpL (l + 1)
                                end
                          in lpL 0 end
                      val () = lpJ 0
                    in lpK (k + 1) end
              in lpK 0 end
        in lpI 0 end

      val aMat = SparseMat.fromTriplets TensorDtype.f64 {rows = nRows, cols = nVars, entries = !tripsRev}
      val milpProb : OptMilp.problem = {
        sense = OptLp.Minimize,
        c = RealVector.tabulate (nVars, fn v => if v >= nn then 1.0 else 0.0),
        objOffset = 0.0,
        a = aMat,
        rowLower = RealVector.tabulate (nRows, fn r => Array.sub (rLoArr, r)),
        rowUpper = RealVector.tabulate (nRows, fn r => Array.sub (rHiArr, r)),
        colLower = RealVector.tabulate (nVars, fn v => Array.sub (colLoArr, v)),
        colUpper = RealVector.tabulate (nVars, fn v => Array.sub (colHiArr, v)),
        varKinds = Vector.tabulate (nVars, fn v => if v < nn then OptMilp.Binary else OptMilp.Continuous)
      }
      val optLim0 = OptLimits.default
      val optLim : OptLimits.t = {
        maxVars = Int.max (nVars + 16, #maxVars optLim0),
        maxCons = Int.max (nRows + 16, #maxCons optLim0),
        maxNnz = Int.max (List.length (!tripsRev) + 16, #maxNnz optLim0),
        maxSdpDim = #maxSdpDim optLim0,
        maxIter = #maxIter optLim0,
        maxFuncEvals = #maxFuncEvals optLim0,
        maxBbNodes = Int.max (100, maxIters),
        maxBytes = #maxBytes lim
      }
      val mOpts : OptMilp.options = {
        branchRule = #branchRule OptMilp.defaultOptions,
        enableCuts = true,
        maxCutRounds = 5,
        enableHeuristics = true,
        tolInt = 1.0e~6,
        tolFeas = 1.0e~7,
        tolGap = 1.0e~8,
        tolAbsGap = 1.0e~7,
        maxNodes = Int.max (100, maxIters),
        limits = optLim
      }
      val sol = OptMilp.solve mOpts milpProb
      val x = #x sol
    in
      if RealVector.length x <> nVars then
        {status = LimitReached, permutation = Vector.fromList [], cost = z0,
         lowerBound = NONE, algorithmUsed = ExactMilp, iterations = #nodesExplored sol}
      else
        let
          val perm =
            Vector.tabulate (n, fn i =>
              let
                fun findK k =
                  if k + 1 >= n then k
                  else if RealVector.sub (x, i * n + k) >= 0.5 then k
                  else findK (k + 1)
              in findK 0 end)
          val rep = checkSolution (prob, perm)
        in
          if not (#feasible rep) then
            {status = LimitReached, permutation = Vector.fromList [], cost = z0,
             lowerBound = NONE, algorithmUsed = ExactMilp, iterations = #nodesExplored sol}
          else
            let
              val st = if #status sol = OptLp.Optimal then Optimal else Feasible
              val lb = if st = Optimal then SOME (#cost rep) else NONE
            in
              {status = st, permutation = perm, cost = #cost rep,
               lowerBound = lb, algorithmUsed = ExactMilp, iterations = #nodesExplored sol}
            end
        end
    end

  (* ---- Public Solve Entrypoints ---- *)

  fun solveWithRng (opts : options) (rng : Random.gen) (prob : problem) : solution * Random.gen =
    let
      val lim = #limits opts
      val () = validateProblem lim prob
      val () =
        if #maxIterations opts <= 0 then
          E.fail (E.InvalidConfig, "Qap.options.maxIterations must be positive")
        else if #tabuMinTenure opts < 0 orelse #tabuMaxTenure opts < 0 then
          E.fail (E.InvalidConfig, "Qap tabu tenures must be non-negative")
        else if #numRestarts opts <= 0 then
          E.fail (E.InvalidConfig, "Qap.options.numRestarts must be positive")
        else ()
      val maxIters = Int.min (#maxIterations opts, #maxIterations lim)
      val n = #n prob
    in
      if n = 0 then
        ({status = Optimal, permutation = Vector.fromList [], cost = z0,
          lowerBound = SOME z0, algorithmUsed = #algorithm opts, iterations = 0}, rng)
      else if n = 1 then
        let val p = Vector.fromList [0] val c = evalRaw (prob, p)
        in
          ({status = Optimal, permutation = p, cost = c,
            lowerBound = SOME c, algorithmUsed = #algorithm opts, iterations = 0}, rng)
        end
      else
        let
          val alg =
            case #algorithm opts of
              Auto => if n <= 7 then ExactCpSat else RobustTabu
            | a => a
        in
          case alg of
            ExactCpSat => (solveExactCpSat (prob, lim, maxIters), rng)
          | ExactMilp => (solveExactMilp (prob, lim, maxIters), rng)
          | TwoOpt => runTwoOpt (prob, maxIters, #numRestarts opts, rng)
          | RobustTabu => runRobustTabu (prob, opts, maxIters, rng)
          | Auto => runRobustTabu (prob, opts, maxIters, rng)
        end
    end

  fun solve opts prob = #1 (solveWithRng opts (Random.fromSeed 0w1) prob)
end
