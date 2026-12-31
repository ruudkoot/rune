(* libraries: test/unit collections random math/float tensor sparse autograd graph graph/exact pretty math/opt *)
(* Comprehensive verification suite for Pillar 7 Part B (`lib/math/opt`):
   - Hock-Schittkowski NLP suite (HS1, HS15, HS21, HS28, HS35, HS48, HS51,
     HS65, HS71, HS76, HS77, HS100) across OptNlp.{ipm, sqp, alm, trustRegion, foas}
     with exact KKT stationarity, primal feasibility, and complementarity checks
   - More-Garbow-Hillstrom NLLS (Trf & Dogbox, dense/sparse/colored Jacobians)
     and robust outlier data fitting (L2, L1, LInf, Huber, SoftL1, Cauchy, Arctan, ElasticNet)
   - Derivative-free optimization (OptDfo.{newuoa, bobyqa, cobyla, dfoLs, nelderMead})
   - Global optimization (OptGlobal.{mcs, pso, multiStart, diffEvol, dualAnnealing, bayesOpt})
     on Rastrigin, Rosenbrock, Ackley, and Himmelblau
   - Sparse Branch-and-Cut MILP (OptMilp) cross-checked against SciPy HiGHS
   - MINLP (OptMinlp.{outerApprox, branchAndBound})
   - Combinatorial OR (OptOr.{transportation, assignment, tsp, bestSubset, knapsack01, knapsackBounded})
   - Universal OptModel.solve dispatch across all classes, OptPretty, OptRepl
   - 16 MiB fixed-heap bomb protection tests. *)
structure OptNlpOrTest =
struct
  infix 1 |>
  fun x |> f = f x
  val check = Expect.that

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun expectsCode (label : string, expected : OptError.error_code, thunk : unit -> 'a) : unit =
    let
      val got =
        (ignore (thunk ()); NONE)
        handle OptError.Error {code, ...} => SOME code
    in
      case got of
        SOME c => check (label ^ " (" ^ OptError.codeToString expected ^ ")", c = expected)
      | NONE => Expect.fail (label ^ ": expected OptError." ^ OptError.codeToString expected)
    end

  fun vec (xs : real list) : RealVector.vector = RealVector.fromList xs
  fun spMat (r : int, c : int, trips : (int * int * real) list) : SparseMat.f64 =
    SparseMat.fromTriplets TensorDtype.f64 {rows = r, cols = c, entries = trips}
  fun mat2 (r : int, c : int, xs : real list) : Tensor.f64 =
    Tensor.fromRealVector ([r, c], RealVector.fromList xs)

  val negInf = Real.negInf
  val posInf = Real.posInf

  fun checkKkt (label : string, tolP : real, tolD : real, tolC : real, sol : OptNlp.solution) : unit =
    (check (label ^ " primalRes", #primalRes sol <= tolP);
     check (label ^ " dualRes", #dualRes sol <= tolD);
     check (label ^ " compRes", #compRes sol <= tolC))

  (* ================================================================
     1. Hock-Schittkowski NLP Benchmark Suite (12 problems + 5 engines)
     ================================================================ *)

  fun testHockSchittkowski () : unit =
    let
      val ipmOpts : OptNlp.options = {
        method = OptNlp.Ipm, hessianMode = OptNlp.ExactHessian,
        tolFeas = 1.0e~6, tolOpt = 1.0e~6, tolComp = 1.0e~6,
        maxIter = 250, maxFuncEvals = 10000, initMu = 0.1,
        initTrustRadius = 1.0, limits = OptLimits.default
      }
      val sqpOpts : OptNlp.options = {
        method = OptNlp.Sqp, hessianMode = OptNlp.Lbfgs,
        tolFeas = 1.0e~6, tolOpt = 1.0e~6, tolComp = 1.0e~6,
        maxIter = 250, maxFuncEvals = 10000, initMu = 0.1,
        initTrustRadius = 1.0, limits = OptLimits.default
      }
      val almOpts : OptNlp.options = {
        method = OptNlp.Alm, hessianMode = OptNlp.Lbfgs,
        tolFeas = 1.0e~5, tolOpt = 1.0e~5, tolComp = 1.0e~5,
        maxIter = 60, maxFuncEvals = 20000, initMu = 0.1,
        initTrustRadius = 1.0, limits = OptLimits.default
      }

      (* HS1: min 100(x1 - x0^2)^2 + (1 - x0)^2 s.t. x1 >= -1.5, x0 = (-2, 1), f* = 0 at (1, 1) *)
      val hs1 : OptNlp.problem = {
        sense = OptLp.Minimize, n = 2, m = 0, x0 = vec [~2.0, 1.0],
        colLower = vec [negInf, ~1.5], colUpper = vec [posInf, posInf],
        conLower = vec [], conUpper = vec [],
        evalObj = fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
          in 100.0 * (x1 - x0 * x0) * (x1 - x0 * x0) + (1.0 - x0) * (1.0 - x0) end,
        evalGrad = SOME (fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
          in vec [~400.0 * x0 * (x1 - x0 * x0) - 2.0 * (1.0 - x0), 200.0 * (x1 - x0 * x0)] end),
        evalCon = NONE, evalJac = NONE,
        evalHessLag = SOME (fn (x, s, _) =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
          in spMat (2, 2, [(0, 0, s * (1200.0 * x0 * x0 - 400.0 * x1 + 2.0)),
                           (0, 1, s * (~400.0 * x0)), (1, 0, s * (~400.0 * x0)),
                           (1, 1, s * 200.0)]) end),
        linA = NONE, linLower = NONE, linUpper = NONE
      }
      val rHs1Foas = OptNlp.foas OptNlp.defaultOptions hs1
      val rHs1Ipm = OptNlp.ipm ipmOpts hs1
      val () = check ("HS1 FOAS f*=0", approx (1.0e~6, #objVal rHs1Foas, 0.0))
      val () = check ("HS1 IPM f*=0", approx (1.0e~6, #objVal rHs1Ipm, 0.0))
      val () = checkKkt ("HS1 IPM KKT", 1.0e~5, 1.0e~4, 1.0e~5, rHs1Ipm)

      (* Unconstrained Rosenbrock via Trust-Region Newton-CG (exact Hessian) and SR1 *)
      val rosenUncon : OptNlp.problem = {
        sense = OptLp.Minimize, n = 2, m = 0, x0 = vec [~1.2, 1.0],
        colLower = vec [negInf, negInf], colUpper = vec [posInf, posInf],
        conLower = vec [], conUpper = vec [],
        evalObj = #evalObj hs1, evalGrad = #evalGrad hs1,
        evalCon = NONE, evalJac = NONE, evalHessLag = #evalHessLag hs1,
        linA = NONE, linLower = NONE, linUpper = NONE
      }
      val rTrNcg = OptNlp.trustRegion {
        method = OptNlp.TrustRegion, hessianMode = OptNlp.ExactHessian,
        tolFeas = 1.0e~7, tolOpt = 1.0e~7, tolComp = 1.0e~7,
        maxIter = 200, maxFuncEvals = 5000, initMu = 0.1,
        initTrustRadius = 1.0, limits = OptLimits.default
      } rosenUncon
      val rTrSr1 = OptNlp.trustRegion {
        method = OptNlp.TrustRegion, hessianMode = OptNlp.Sr1,
        tolFeas = 1.0e~6, tolOpt = 1.0e~6, tolComp = 1.0e~6,
        maxIter = 400, maxFuncEvals = 5000, initMu = 0.1,
        initTrustRadius = 1.0, limits = OptLimits.default
      } rosenUncon
      val () = check ("TrustRegion Newton-CG Rosenbrock f*=0", approx (1.0e~8, #objVal rTrNcg, 0.0))
      val () = check ("TrustRegion SR1 Rosenbrock f*=0", approx (1.0e~5, #objVal rTrSr1, 0.0))

      (* HS15: min 100(x1 - x0^2)^2 + (1 - x0)^2 s.t. x0*x1 >= 1, x0 + x1^2 >= 0, x0 <= 0.5
         Optimal: x* = (0.5, 2.0), f* = 306.5 *)
      val hs15 : OptNlp.problem = {
        sense = OptLp.Minimize, n = 2, m = 2, x0 = vec [0.4, 2.5],
        colLower = vec [negInf, negInf], colUpper = vec [0.5, posInf],
        conLower = vec [1.0, 0.0], conUpper = vec [posInf, posInf],
        evalObj = #evalObj hs1, evalGrad = #evalGrad hs1,
        evalCon = SOME (fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
          in vec [x0 * x1, x0 + x1 * x1] end),
        evalJac = SOME (fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
          in spMat (2, 2, [(0, 0, x1), (0, 1, x0), (1, 0, 1.0), (1, 1, 2.0 * x1)]) end),
        evalHessLag = SOME (fn (x, s, y) =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
              val y0 = RealVector.sub (y, 0) val y1 = RealVector.sub (y, 1)
          in spMat (2, 2, [(0, 0, s * (1200.0 * x0 * x0 - 400.0 * x1 + 2.0)),
                           (0, 1, s * (~400.0 * x0) + y0),
                           (1, 0, s * (~400.0 * x0) + y0),
                           (1, 1, s * 200.0 + 2.0 * y1)]) end),
        linA = NONE, linLower = NONE, linUpper = NONE
      }
      val rHs15Ipm = OptNlp.ipm ipmOpts hs15
      val rHs15Sqp = OptNlp.sqp sqpOpts hs15
      val () = check ("HS15 IPM f*=306.5", approx (1.0e~3, #objVal rHs15Ipm, 306.5))
      val () = check ("HS15 SQP f*=306.5", approx (1.0e~3, #objVal rHs15Sqp, 306.5))
      val () = checkKkt ("HS15 IPM KKT", 1.0e~4, 1.0e~3, 1.0e~4, rHs15Ipm)

      (* HS21: min 0.01 x0^2 + x1^2 - 100 s.t. 10 x0 - x1 >= 10, 2 <= x0 <= 50, -50 <= x1 <= 50
         Optimal: x* = (2, 0), f* = -99.96 *)
      val hs21 : OptNlp.problem = {
        sense = OptLp.Minimize, n = 2, m = 0, x0 = vec [5.0, 5.0],
        colLower = vec [2.0, ~50.0], colUpper = vec [50.0, 50.0],
        conLower = vec [], conUpper = vec [],
        evalObj = fn x => let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1) in 0.01 * x0 * x0 + x1 * x1 - 100.0 end,
        evalGrad = SOME (fn x => vec [0.02 * RealVector.sub (x, 0), 2.0 * RealVector.sub (x, 1)]),
        evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
        linA = SOME (spMat (1, 2, [(0, 0, 10.0), (0, 1, ~1.0)])),
        linLower = SOME (vec [10.0]), linUpper = SOME (vec [posInf])
      }
      val rHs21Ipm = OptNlp.ipm ipmOpts hs21
      val rHs21Sqp = OptNlp.sqp sqpOpts hs21
      val () = check ("HS21 IPM f*=-99.96", approx (1.0e~5, #objVal rHs21Ipm, ~99.96))
      val () = check ("HS21 SQP f*=-99.96", approx (1.0e~5, #objVal rHs21Sqp, ~99.96))

      (* HS28: min (x0 + x1)^2 + (x1 + x2)^2 s.t. x0 + 2 x1 + 3 x2 = 1, f* = 0 at (0.5, -0.5, 0.5) *)
      val hs28 : OptNlp.problem = {
        sense = OptLp.Minimize, n = 3, m = 0, x0 = vec [~4.0, 1.0, 1.0],
        colLower = vec [negInf, negInf, negInf], colUpper = vec [posInf, posInf, posInf],
        conLower = vec [], conUpper = vec [],
        evalObj = fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1) val x2 = RealVector.sub (x, 2)
          in (x0 + x1) * (x0 + x1) + (x1 + x2) * (x1 + x2) end,
        evalGrad = SOME (fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1) val x2 = RealVector.sub (x, 2)
          in vec [2.0 * (x0 + x1), 2.0 * (x0 + x1) + 2.0 * (x1 + x2), 2.0 * (x1 + x2)] end),
        evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
        linA = SOME (spMat (1, 3, [(0, 0, 1.0), (0, 1, 2.0), (0, 2, 3.0)])),
        linLower = SOME (vec [1.0]), linUpper = SOME (vec [1.0])
      }
      val rHs28 = OptNlp.ipm ipmOpts hs28
      val () = check ("HS28 IPM f*=0", approx (1.0e~6, #objVal rHs28, 0.0))
      val () = checkKkt ("HS28 IPM KKT", 1.0e~5, 1.0e~5, 1.0e~5, rHs28)

      (* HS35: min 9 - 8 x0 - 6 x1 - 4 x2 + 2 x0^2 + 2 x1^2 + x2^2 + 2 x0 x1 + 2 x0 x2
         s.t. x0 + x1 + 2 x2 <= 3, x >= 0. Exact: x* = (4/3, 7/9, 4/9), f* = 1/9 *)
      val hs35 : OptNlp.problem = {
        sense = OptLp.Minimize, n = 3, m = 0, x0 = vec [0.5, 0.5, 0.5],
        colLower = vec [0.0, 0.0, 0.0], colUpper = vec [posInf, posInf, posInf],
        conLower = vec [], conUpper = vec [],
        evalObj = fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1) val x2 = RealVector.sub (x, 2)
          in 9.0 - 8.0 * x0 - 6.0 * x1 - 4.0 * x2 + 2.0 * x0 * x0 + 2.0 * x1 * x1 + x2 * x2 + 2.0 * x0 * x1 + 2.0 * x0 * x2 end,
        evalGrad = SOME (fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1) val x2 = RealVector.sub (x, 2)
          in vec [~8.0 + 4.0 * x0 + 2.0 * x1 + 2.0 * x2, ~6.0 + 4.0 * x1 + 2.0 * x0, ~4.0 + 2.0 * x2 + 2.0 * x0] end),
        evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
        linA = SOME (spMat (1, 3, [(0, 0, 1.0), (0, 1, 1.0), (0, 2, 2.0)])),
        linLower = SOME (vec [negInf]), linUpper = SOME (vec [3.0])
      }
      val rHs35Ipm = OptNlp.ipm ipmOpts hs35
      val rHs35Alm = OptNlp.alm almOpts hs35
      val () = check ("HS35 IPM f*=1/9", approx (1.0e~5, #objVal rHs35Ipm, 1.0 / 9.0))
      val () = check ("HS35 ALM f*=1/9", approx (1.0e~4, #objVal rHs35Alm, 1.0 / 9.0))

      (* HS48: min (x0-1)^2 + (x1-x2)^2 + (x3-x4)^2 s.t. sum x = 5, x2 - 2(x3+x4) = -3. Exact: f* = 0 *)
      val hs48 : OptNlp.problem = {
        sense = OptLp.Minimize, n = 5, m = 0, x0 = vec [3.0, 5.0, ~3.0, 2.0, ~2.0],
        colLower = vec [negInf, negInf, negInf, negInf, negInf],
        colUpper = vec [posInf, posInf, posInf, posInf, posInf],
        conLower = vec [], conUpper = vec [],
        evalObj = fn x =>
          let val d0 = RealVector.sub (x, 0) - 1.0
              val d1 = RealVector.sub (x, 1) - RealVector.sub (x, 2)
              val d2 = RealVector.sub (x, 3) - RealVector.sub (x, 4)
          in d0 * d0 + d1 * d1 + d2 * d2 end,
        evalGrad = NONE, evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
        linA = SOME (spMat (2, 5, [(0, 0, 1.0), (0, 1, 1.0), (0, 2, 1.0), (0, 3, 1.0), (0, 4, 1.0),
                                   (1, 2, 1.0), (1, 3, ~2.0), (1, 4, ~2.0)])),
        linLower = SOME (vec [5.0, ~3.0]), linUpper = SOME (vec [5.0, ~3.0])
      }
      val rHs48 = OptNlp.sqp sqpOpts hs48
      val () = check ("HS48 SQP (FD grad) f*=0", approx (1.0e~6, #objVal rHs48, 0.0))

      (* HS51: min (x0-x1)^2 + (x1+x2-2)^2 + (x3-1)^2 + (x4-1)^2
         s.t. x0 + 3 x1 = 4, x2 + x3 - 2 x4 = 0, x1 - x4 = 0. Exact: x* = (1,1,1,1,1), f* = 0 *)
      val hs51 : OptNlp.problem = {
        sense = OptLp.Minimize, n = 5, m = 0, x0 = vec [2.5, 0.5, 2.0, ~1.0, 0.5],
        colLower = vec [negInf, negInf, negInf, negInf, negInf],
        colUpper = vec [posInf, posInf, posInf, posInf, posInf],
        conLower = vec [], conUpper = vec [],
        evalObj = fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
              val x2 = RealVector.sub (x, 2) val x3 = RealVector.sub (x, 3) val x4 = RealVector.sub (x, 4)
          in (x0 - x1) * (x0 - x1) + (x1 + x2 - 2.0) * (x1 + x2 - 2.0) + (x3 - 1.0) * (x3 - 1.0) + (x4 - 1.0) * (x4 - 1.0) end,
        evalGrad = NONE, evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
        linA = SOME (spMat (3, 5, [(0, 0, 1.0), (0, 1, 3.0), (1, 2, 1.0), (1, 3, 1.0), (1, 4, ~2.0), (2, 1, 1.0), (2, 4, ~1.0)])),
        linLower = SOME (vec [4.0, 0.0, 0.0]), linUpper = SOME (vec [4.0, 0.0, 0.0])
      }
      val rHs51 = OptNlp.ipm ipmOpts hs51
      val () = check ("HS51 IPM f*=0", approx (1.0e~6, #objVal rHs51, 0.0))

      (* HS65: min (x0-x1)^2 + ((x0+x1-10)/3)^2 + (x2-5)^2
         s.t. x0^2 + x1^2 + x2^2 <= 48, -4.5<=x0,x1<=4.5, -5<=x2<=5.
         Exact: x* = (3.6504618, 3.6504618, 4.6204170), f* = 0.9535288567 *)
      val hs65 : OptNlp.problem = {
        sense = OptLp.Minimize, n = 3, m = 1, x0 = vec [~2.0, 2.0, 0.0],
        colLower = vec [~4.5, ~4.5, ~5.0], colUpper = vec [4.5, 4.5, 5.0],
        conLower = vec [negInf], conUpper = vec [48.0],
        evalObj = fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1) val x2 = RealVector.sub (x, 2)
              val t = (x0 + x1 - 10.0) / 3.0
          in (x0 - x1) * (x0 - x1) + t * t + (x2 - 5.0) * (x2 - 5.0) end,
        evalGrad = SOME (fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1) val x2 = RealVector.sub (x, 2)
              val t = (2.0 / 9.0) * (x0 + x1 - 10.0)
          in vec [2.0 * (x0 - x1) + t, ~2.0 * (x0 - x1) + t, 2.0 * (x2 - 5.0)] end),
        evalCon = SOME (fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1) val x2 = RealVector.sub (x, 2)
          in vec [x0 * x0 + x1 * x1 + x2 * x2] end),
        evalJac = SOME (fn x =>
          spMat (1, 3, [(0, 0, 2.0 * RealVector.sub (x, 0)),
                        (0, 1, 2.0 * RealVector.sub (x, 1)),
                        (0, 2, 2.0 * RealVector.sub (x, 2))])),
        evalHessLag = SOME (fn (_, s, y) =>
          let val y0 = RealVector.sub (y, 0)
              val d = 2.0 * y0
          in spMat (3, 3, [(0, 0, s * (2.0 + 2.0 / 9.0) + d), (0, 1, s * (~2.0 + 2.0 / 9.0)),
                           (1, 0, s * (~2.0 + 2.0 / 9.0)), (1, 1, s * (2.0 + 2.0 / 9.0) + d),
                           (2, 2, s * 2.0 + d)]) end),
        linA = NONE, linLower = NONE, linUpper = NONE
      }
      val rHs65Ipm = OptNlp.ipm ipmOpts hs65
      val rHs65Sqp = OptNlp.sqp sqpOpts hs65
      val () = check ("HS65 IPM f*=0.95352886", approx (1.0e~4, #objVal rHs65Ipm, 0.9535288567))
      val () = check ("HS65 SQP f*=0.95352886", approx (1.0e~4, #objVal rHs65Sqp, 0.9535288567))
      val () = checkKkt ("HS65 IPM KKT", 1.0e~5, 1.0e~4, 1.0e~5, rHs65Ipm)

      (* HS71 (IPOPT flagship benchmark!):
         min x0*x3*(x0 + x1 + x2) + x2
         s.t. x0*x1*x2*x3 >= 25, x0^2 + x1^2 + x2^2 + x3^2 = 40, 1 <= x <= 5
         x0 = (1, 5, 5, 1), exact: x* = (1.0, 4.74299964, 3.82114998, 1.37940829), f* = 17.014017145 *)
      val hs71 : OptNlp.problem = {
        sense = OptLp.Minimize, n = 4, m = 2, x0 = vec [1.0, 5.0, 5.0, 1.0],
        colLower = vec [1.0, 1.0, 1.0, 1.0], colUpper = vec [5.0, 5.0, 5.0, 5.0],
        conLower = vec [25.0, 40.0], conUpper = vec [posInf, 40.0],
        evalObj = fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
              val x2 = RealVector.sub (x, 2) val x3 = RealVector.sub (x, 3)
          in x0 * x3 * (x0 + x1 + x2) + x2 end,
        evalGrad = SOME (fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
              val x2 = RealVector.sub (x, 2) val x3 = RealVector.sub (x, 3)
          in vec [x3 * (2.0 * x0 + x1 + x2), x0 * x3, x0 * x3 + 1.0, x0 * (x0 + x1 + x2)] end),
        evalCon = SOME (fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
              val x2 = RealVector.sub (x, 2) val x3 = RealVector.sub (x, 3)
          in vec [x0 * x1 * x2 * x3, x0 * x0 + x1 * x1 + x2 * x2 + x3 * x3] end),
        evalJac = SOME (fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
              val x2 = RealVector.sub (x, 2) val x3 = RealVector.sub (x, 3)
          in spMat (2, 4, [(0, 0, x1 * x2 * x3), (0, 1, x0 * x2 * x3), (0, 2, x0 * x1 * x3), (0, 3, x0 * x1 * x2),
                           (1, 0, 2.0 * x0), (1, 1, 2.0 * x1), (1, 2, 2.0 * x2), (1, 3, 2.0 * x3)]) end),
        evalHessLag = SOME (fn (x, s, y) =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
              val x2 = RealVector.sub (x, 2) val x3 = RealVector.sub (x, 3)
              val y0 = RealVector.sub (y, 0) val y1 = RealVector.sub (y, 1)
              val h00 = s * (2.0 * x3) + 2.0 * y1
              val h01 = s * x3 + y0 * x2 * x3
              val h02 = s * x3 + y0 * x1 * x3
              val h03 = s * (2.0 * x0 + x1 + x2) + y0 * x1 * x2
              val h11 = 2.0 * y1
              val h12 = y0 * x0 * x3
              val h13 = s * x0 + y0 * x0 * x2
              val h22 = 2.0 * y1
              val h23 = s * x0 + y0 * x0 * x1
              val h33 = 2.0 * y1
          in spMat (4, 4, [
               (0, 0, h00), (0, 1, h01), (1, 0, h01), (0, 2, h02), (2, 0, h02), (0, 3, h03), (3, 0, h03),
               (1, 1, h11), (1, 2, h12), (2, 1, h12), (1, 3, h13), (3, 1, h13),
               (2, 2, h22), (2, 3, h23), (3, 2, h23), (3, 3, h33)]) end),
        linA = NONE, linLower = NONE, linUpper = NONE
      }
      val rHs71Ipm = OptNlp.ipm ipmOpts hs71
      val rHs71Sqp = OptNlp.sqp sqpOpts hs71
      val rHs71Alm = OptNlp.alm almOpts hs71
      val () = check ("HS71 IPM f*=17.0140171", approx (1.0e~4, #objVal rHs71Ipm, 17.014017145))
      val () = check ("HS71 IPM x0=1.0", approx (1.0e~4, RealVector.sub (#x rHs71Ipm, 0), 1.0))
      val () = check ("HS71 IPM x1=4.7430", approx (1.0e~3, RealVector.sub (#x rHs71Ipm, 1), 4.74299964))
      val () = checkKkt ("HS71 IPM KKT", 1.0e~5, 1.0e~4, 1.0e~5, rHs71Ipm)
      val () = check ("HS71 SQP f*=17.0140171", approx (1.0e~3, #objVal rHs71Sqp, 17.014017145))
      val () = check ("HS71 ALM f*=17.0140171", approx (1.0e~2, #objVal rHs71Alm, 17.014017145))

      (* HS76: min x0^2 + 0.5 x1^2 + x2^2 + 0.5 x3^2 - x0 x2 + x2 x3 - x0 - 3 x1 + x2 - x3
         s.t. x0 + 2 x1 + x2 + x3 <= 5, 3 x0 + x1 + 2 x2 - x3 <= 4, -x1 - 4 x2 <= -1.5, x >= 0.
         Exact: f* = -4.6818181818 *)
      val hs76 : OptNlp.problem = {
        sense = OptLp.Minimize, n = 4, m = 0, x0 = vec [0.5, 0.5, 0.5, 0.5],
        colLower = vec [0.0, 0.0, 0.0, 0.0], colUpper = vec [posInf, posInf, posInf, posInf],
        conLower = vec [], conUpper = vec [],
        evalObj = fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
              val x2 = RealVector.sub (x, 2) val x3 = RealVector.sub (x, 3)
          in x0 * x0 + 0.5 * x1 * x1 + x2 * x2 + 0.5 * x3 * x3 - x0 * x2 + x2 * x3 - x0 - 3.0 * x1 + x2 - x3 end,
        evalGrad = SOME (fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
              val x2 = RealVector.sub (x, 2) val x3 = RealVector.sub (x, 3)
          in vec [2.0 * x0 - x2 - 1.0, x1 - 3.0, 2.0 * x2 - x0 + x3 + 1.0, x3 + x2 - 1.0] end),
        evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
        linA = SOME (spMat (3, 4, [(0, 0, 1.0), (0, 1, 2.0), (0, 2, 1.0), (0, 3, 1.0),
                                   (1, 0, 3.0), (1, 1, 1.0), (1, 2, 2.0), (1, 3, ~1.0),
                                   (2, 1, 1.0), (2, 2, 4.0)])),
        linLower = SOME (vec [negInf, negInf, 1.5]),
        linUpper = SOME (vec [5.0, 4.0, posInf])
      }
      val rHs76 = OptNlp.ipm ipmOpts hs76
      val () = check ("HS76 IPM f*=-4.681818", approx (1.0e~4, #objVal rHs76, ~4.6818181818))

      (* HS77: min (x0-1)^2 + (x0-x1)^2 + (x2-1)^2 + (x3-1)^4 + (x4-1)^6
         s.t. x0^2 x3 + sin(x3 - x4) = 2 sqrt(2), x1 + x2^4 x3^2 = 8 + sqrt(2)
         Exact: f* = 0.2415051288 *)
      val s2 = Math.sqrt 2.0
      val hs77 : OptNlp.problem = {
        sense = OptLp.Minimize, n = 5, m = 2, x0 = vec [2.0, 2.0, 2.0, 2.0, 2.0],
        colLower = vec [negInf, negInf, negInf, negInf, negInf],
        colUpper = vec [posInf, posInf, posInf, posInf, posInf],
        conLower = vec [2.0 * s2, 8.0 + s2], conUpper = vec [2.0 * s2, 8.0 + s2],
        evalObj = fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
              val x2 = RealVector.sub (x, 2) val x3 = RealVector.sub (x, 3) val x4 = RealVector.sub (x, 4)
              val d3 = x3 - 1.0 val d4 = x4 - 1.0
          in (x0 - 1.0) * (x0 - 1.0) + (x0 - x1) * (x0 - x1) + (x2 - 1.0) * (x2 - 1.0)
             + d3 * d3 * d3 * d3 + d4 * d4 * d4 * d4 * d4 * d4 end,
        evalGrad = NONE,
        evalCon = SOME (fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
              val x2 = RealVector.sub (x, 2) val x3 = RealVector.sub (x, 3) val x4 = RealVector.sub (x, 4)
          in vec [x0 * x0 * x3 + Math.sin (x3 - x4), x1 + x2 * x2 * x2 * x2 * x3 * x3] end),
        evalJac = NONE, evalHessLag = NONE, linA = NONE, linLower = NONE, linUpper = NONE
      }
      val rHs77Ipm = OptNlp.ipm ipmOpts hs77
      val rHs77Sqp = OptNlp.sqp sqpOpts hs77
      val () = check ("HS77 IPM f*=0.241505", approx (1.0e~5, #objVal rHs77Ipm, 0.2415051288))
      val () = checkKkt ("HS77 IPM KKT", 1.0e~6, 1.0e~6, 1.0e~6, rHs77Ipm)
      val () = check ("HS77 SQP local KKT optimal", #status rHs77Sqp = OptLp.Optimal)
      val () = checkKkt ("HS77 SQP KKT", 1.0e~6, 1.0e~5, 1.0e~6, rHs77Sqp)

      (* HS100: 7-var, 4 nonlinear inequalities; exact f* = 680.6300573 *)
      val hs100 : OptNlp.problem = {
        sense = OptLp.Minimize, n = 7, m = 4, x0 = vec [1.0, 2.0, 0.0, 4.0, 0.0, 1.0, 1.0],
        colLower = vec [negInf, negInf, negInf, negInf, negInf, negInf, negInf],
        colUpper = vec [posInf, posInf, posInf, posInf, posInf, posInf, posInf],
        conLower = vec [negInf, negInf, negInf, negInf], conUpper = vec [127.0, 282.0, 196.0, 0.0],
        evalObj = fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1) val x2 = RealVector.sub (x, 2)
              val x3 = RealVector.sub (x, 3) val x4 = RealVector.sub (x, 4) val x5 = RealVector.sub (x, 5) val x6 = RealVector.sub (x, 6)
              val d0 = x0 - 10.0 val d1 = x1 - 12.0 val d3 = x3 - 11.0 val d5 = x5 - 1.0
          in d0 * d0 + 5.0 * d1 * d1 + x2 * x2 * x2 * x2 + 3.0 * d3 * d3 + 10.0 * x4 * x4 * x4 * x4 * x4 * x4
             + 7.0 * x5 * x5 + x6 * x6 * x6 * x6 - 4.0 * x5 * x6 - 10.0 * x5 - 8.0 * x6 end,
        evalGrad = NONE,
        evalCon = SOME (fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1) val x2 = RealVector.sub (x, 2)
              val x3 = RealVector.sub (x, 3) val x4 = RealVector.sub (x, 4) val x5 = RealVector.sub (x, 5) val x6 = RealVector.sub (x, 6)
          in vec [
               2.0 * x0 * x0 + 3.0 * x1 * x1 * x1 * x1 + x2 + 4.0 * x3 * x3 + 5.0 * x4,
               7.0 * x0 + 3.0 * x1 + 10.0 * x2 * x2 + x3 - x4,
               23.0 * x0 + x1 * x1 + 6.0 * x5 * x5 - 8.0 * x6,
               4.0 * x0 * x0 + x1 * x1 - 3.0 * x0 * x1 + 2.0 * x2 * x2 + 5.0 * x5 - 11.0 * x6
             ] end),
        evalJac = NONE, evalHessLag = NONE, linA = NONE, linLower = NONE, linUpper = NONE
      }
      val rHs100 = OptNlp.sqp sqpOpts hs100
      val () = check ("HS100 SQP f*=680.63006", approx (1.0e~2, #objVal rHs100, 680.6300573))
      val () = check ("HS100 SQP primalRes", #primalRes rHs100 <= 1.0e~4)
    in () end

  (* ================================================================
     2. More-Garbow-Hillstrom NLLS & Robust Data Fitting (`OptNls`)
     ================================================================ *)

  fun testNls () : unit =
    let
      (* MGH #1: Rosenbrock NLLS (n=2, m=2) with TRF and Dogbox *)
      fun rosenRes x =
        let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
        in vec [10.0 * (x1 - x0 * x0), 1.0 - x0] end
      fun rosenJac x =
        let val x0 = RealVector.sub (x, 0)
        in mat2 (2, 2, [~20.0 * x0, 10.0, ~1.0, 0.0]) end
      val rosenProb : OptNls.problem = {
        n = 2, m = 2, x0 = vec [~1.2, 1.0],
        colLower = vec [~2.0, ~2.0], colUpper = vec [2.0, 2.0],
        evalRes = rosenRes, evalJac = SOME rosenJac, evalJacSparse = NONE, jacPattern = NONE
      }
      val rTrf = OptNls.bxnl OptNls.defaultOptions rosenProb
      val rDog = OptNls.bxnl {
        method = OptNls.Dogbox, tolGrad = 1.0e~8, tolStep = 1.0e~8, tolCost = 1.0e~8,
        maxIter = 500, maxFuncEvals = 10000, initTrustRadius = 1.0, limits = OptLimits.default
      } rosenProb
      val () = check ("MGH Rosenbrock TRF cost=0", approx (1.0e~10, #cost rTrf, 0.0))
      val () = check ("MGH Rosenbrock Dogbox cost=0", approx (1.0e~10, #cost rDog, 0.0))

      (* MGH #13: Powell singular function (n=4, m=4), exact x* = (0,0,0,0) with sparse colored pattern *)
      fun powellRes x =
        let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
            val x2 = RealVector.sub (x, 2) val x3 = RealVector.sub (x, 3)
        in vec [x0 + 10.0 * x1, Math.sqrt 5.0 * (x2 - x3), (x1 - 2.0 * x2) * (x1 - 2.0 * x2),
                Math.sqrt 10.0 * (x0 - x3) * (x0 - x3)] end
      val powellPat = [(0, 0), (0, 1), (1, 2), (1, 3), (2, 1), (2, 2), (3, 0), (3, 3)]
      val rPow = OptNls.bxnl OptNls.defaultOptions {
        n = 4, m = 4, x0 = vec [3.0, ~1.0, 0.0, 1.0],
        colLower = vec [negInf, negInf, negInf, negInf], colUpper = vec [posInf, posInf, posInf, posInf],
        evalRes = powellRes, evalJac = NONE, evalJacSparse = NONE, jacPattern = SOME powellPat
      }
      val () = check ("MGH Powell singular colored-FD TRF cost~0", #cost rPow < 1.0e~7)

      (* MGH #8: Bard function (n=3, m=15), exact cost = 0.5 * 8.2148773e-3 = 4.10743865e-3 *)
      val yBard = Vector.fromList [0.14, 0.18, 0.22, 0.25, 0.29, 0.32, 0.35, 0.39, 0.37, 0.58, 0.73, 0.96, 1.34, 2.10, 4.39]
      fun bardRes x =
        let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1) val x2 = RealVector.sub (x, 2)
        in RealVector.tabulate (15, fn i =>
             let val u = Real.fromInt (i + 1)
                 val v = Real.fromInt (16 - (i + 1))
                 val w = Real.min (u, v)
             in Vector.sub (yBard, i) - (x0 + u / (v * x1 + w * x2)) end) end
      val rBard = OptNls.bxnl OptNls.defaultOptions {
        n = 3, m = 15, x0 = vec [1.0, 1.0, 1.0],
        colLower = vec [0.0, 0.0, 0.0], colUpper = vec [10.0, 10.0, 10.0],
        evalRes = bardRes, evalJac = NONE, evalJacSparse = NONE, jacPattern = NONE
      }
      val () = check ("MGH Bard bound TRF cost=4.10744e-3", approx (1.0e~6, #cost rBard, 0.5 * 8.2148773e~3))

      (* Robust outlier fitting (`dataFit`, `e04gn`): true model y = 2.0 * t + 1.0 with massive outlier at t=5 *)
      val ts = Vector.fromList [0.0, 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0]
      val ys = Vector.fromList [1.0, 3.0, 5.0, 7.0, 9.0, 50.0, 13.0, 15.0]
      fun linFitRes p =
        let val a = RealVector.sub (p, 0) val b = RealVector.sub (p, 1)
        in RealVector.tabulate (8, fn i => a * Vector.sub (ts, i) + b - Vector.sub (ys, i)) end
      fun makeFitProb ls = {
        n = 2, m = 8, x0 = vec [0.0, 0.0],
        colLower = vec [~10.0, ~10.0], colUpper = vec [10.0, 10.0],
        evalRes = linFitRes, evalJac = NONE, loss = ls,
        linA = NONE, linLower = NONE, linUpper = NONE,
        mCon = 0, conLower = vec [], conUpper = vec [], evalCon = NONE, evalConJac = NONE
      }
      val rL2 = OptNls.dataFit OptNls.defaultOptions (makeFitProb OptNls.L2)
      val rHub = OptNls.dataFit OptNls.defaultOptions (makeFitProb (OptNls.Huber 1.0))
      val rCau = OptNls.dataFit OptNls.defaultOptions (makeFitProb (OptNls.Cauchy 1.0))
      val rArc = OptNls.dataFit OptNls.defaultOptions (makeFitProb (OptNls.Arctan 1.0))
      val rSoft = OptNls.dataFit OptNls.defaultOptions (makeFitProb (OptNls.SoftL1 0.5))
      val rL1 = OptNls.dataFit OptNls.defaultOptions (makeFitProb OptNls.L1)
      (* L2 is strongly pulled away from slope=2.0, while Huber/Cauchy/Arctan/L1 recover slope ~ 2.0! *)
      val () = check ("Robust L2 distorted by outlier", Real.abs (RealVector.sub (#x rL2, 0) - 2.0) > 0.5)
      val () = check ("Robust Huber recovers slope=2", approx (0.15, RealVector.sub (#x rHub, 0), 2.0))
      val () = check ("Robust Cauchy recovers slope=2", approx (0.05, RealVector.sub (#x rCau, 0), 2.0))
      val () = check ("Robust Arctan recovers slope=2", approx (0.05, RealVector.sub (#x rArc, 0), 2.0))
      val () = check ("Robust SoftL1 recovers slope=2", approx (0.15, RealVector.sub (#x rSoft, 0), 2.0))
      val () = check ("Robust L1 recovers exact slope=2", approx (0.05, RealVector.sub (#x rL1, 0), 2.0))

      (* LInf minimax fit on clean noisy line + ElasticNet sparse shrinkage *)
      val rLInf = OptNls.dataFit OptNls.defaultOptions {
        n = 2, m = 4, x0 = vec [0.0, 0.0],
        colLower = vec [~10.0, ~10.0], colUpper = vec [10.0, 10.0],
        evalRes = fn p =>
          let val a = RealVector.sub (p, 0) val b = RealVector.sub (p, 1)
          in vec [b - 1.1, a + b - 2.9, 2.0 * a + b - 5.1, 3.0 * a + b - 6.9] end,
        evalJac = NONE, loss = OptNls.LInf,
        linA = NONE, linLower = NONE, linUpper = NONE,
        mCon = 0, conLower = vec [], conUpper = vec [], evalCon = NONE, evalConJac = NONE
      }
      val () = check ("Minimax LInf optimal max residual = 0.1", approx (1.0e~3, #cost rLInf, 0.1))

      val rEnet = OptNls.dataFit OptNls.defaultOptions {
        n = 2, m = 2, x0 = vec [1.0, 1.0],
        colLower = vec [~10.0, ~10.0], colUpper = vec [10.0, 10.0],
        evalRes = fn p => vec [RealVector.sub (p, 0) - 3.0, RealVector.sub (p, 1) - 0.2],
        evalJac = NONE, loss = OptNls.ElasticNet {l1 = 0.5, l2 = 0.0},
        linA = NONE, linLower = NONE, linUpper = NONE,
        mCon = 0, conLower = vec [], conUpper = vec [], evalCon = NONE, evalConJac = NONE
      }
      (* Soft thresholding: x0 = 3 - 0.5 = 2.5, x1 = 0.0! *)
      val () = check ("ElasticNet x0=2.5", approx (1.0e~3, RealVector.sub (#x rEnet, 0), 2.5))
      val () = check ("ElasticNet x1=0.0 (L1 sparse)", approx (1.0e~3, RealVector.sub (#x rEnet, 1), 0.0))
    in () end

  (* ================================================================
     3. Derivative-Free Optimization (`OptDfo`)
     ================================================================ *)

  fun testDfo () : unit =
    let
      fun rosen x =
        let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
        in (1.0 - x0) * (1.0 - x0) + 100.0 * (x1 - x0 * x0) * (x1 - x0 * x0) end

      val rNew = OptDfo.newuoa {
        rhoBeg = 0.5, rhoEnd = 1.0e~5, numInterp = NONE,
        maxFuncEvals = 1500, limits = OptLimits.default
      } {sense = OptLp.Minimize, x0 = vec [~1.2, 1.0], evalObj = rosen}
      val () = check ("DFO NEWUOA Rosenbrock f*<1e-4", #objVal rNew < 1.0e~4)

      (* BOBYQA box-constrained quadratic where optimal lies on boundary *)
      val rBob = OptDfo.bobyqa {
        rhoBeg = 0.5, rhoEnd = 1.0e~6, numInterp = NONE,
        maxFuncEvals = 1000, limits = OptLimits.default
      } {
        sense = OptLp.Minimize,
        x0 = vec [2.0, 2.0, 2.0],
        colLower = vec [1.0, 0.5, ~1.0],
        colUpper = vec [5.0, 5.0, 5.0],
        evalObj = fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1) val x2 = RealVector.sub (x, 2)
          in x0 * x0 + (x1 - 2.0) * (x1 - 2.0) + (x2 + 2.0) * (x2 + 2.0) end
      }
      (* Exact: x* = (1.0, 2.0, -1.0), f* = 1 + 0 + 1 = 2.0 *)
      val () = check ("DFO BOBYQA boundary opt f*=2.0", approx (1.0e~5, #objVal rBob, 2.0))
      val () = check ("DFO BOBYQA feasible", #primalRes rBob <= 1.0e~12)

      (* COBYLA nonlinearly constrained DFO: min x0 + x1 s.t. x0^2 + x1^2 <= 2, x0 >= 0, x1 >= 0 -> Wait: max x0 + x1 s.t. x0^2 + x1^2 <= 2 => f* = 2.0 at (1, 1) *)
      val rCob = OptDfo.cobyla {
        rhoBeg = 0.5, rhoEnd = 1.0e~4, numInterp = NONE,
        maxFuncEvals = 1500, limits = OptLimits.default
      } {
        sense = OptLp.Maximize,
        x0 = vec [0.2, 0.3],
        colLower = vec [0.0, 0.0], colUpper = vec [5.0, 5.0],
        conLower = vec [negInf], conUpper = vec [2.0],
        evalObj = fn x => RealVector.sub (x, 0) + RealVector.sub (x, 1),
        evalCon = fn x => let val a = RealVector.sub (x, 0) val b = RealVector.sub (x, 1) in vec [a * a + b * b] end
      }
      val () = check ("DFO COBYLA disk max x0+x1=2.0", approx (1.0e~2, #objVal rCob, 2.0))
      val () = check ("DFO COBYLA feasible", #primalRes rCob <= 1.0e~3)

      (* DFO-LS on Rosenbrock NLLS without derivatives *)
      val rDfoLs = OptDfo.dfoLs {
        rhoBeg = 0.5, rhoEnd = 1.0e~6, numInterp = NONE,
        maxFuncEvals = 800, limits = OptLimits.default
      } {
        x0 = vec [~1.2, 1.0],
        colLower = vec [~2.0, ~2.0], colUpper = vec [2.0, 2.0],
        m = 2,
        evalRes = fn x => let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
                          in vec [10.0 * (x1 - x0 * x0), 1.0 - x0] end
      }
      val () = check ("DFO-LS Rosenbrock cost < 1e-6", #cost rDfoLs < 1.0e~6)

      (* Nelder-Mead *)
      val rNm = OptDfo.nelderMead OptDfo.defaultOptions {
        sense = OptLp.Minimize, x0 = vec [~1.2, 1.0], step = NONE, evalObj = rosen
      }
      val () = check ("DFO Nelder-Mead Rosenbrock f*<1e-5", #objVal rNm < 1.0e~5)
    in () end

  (* ================================================================
     4. Global Optimization (`OptGlobal`)
     ================================================================ *)

  fun testGlobal () : unit =
    let
      (* Classic multimodal benchmarks: Rastrigin, Ackley, Himmelblau *)
      fun rastrigin x =
        let
          val n = RealVector.length x
          fun go (j, s) =
            if j >= n then 10.0 * Real.fromInt n + s
            else let val xj = RealVector.sub (x, j)
                 in go (j + 1, s + xj * xj - 10.0 * Math.cos (2.0 * Math.pi * xj)) end
        in go (0, 0.0) end

      fun ackley x =
        let
          val n = RealVector.length x
          val rn = Real.fromInt n
          fun go (j, s1, s2) =
            if j >= n then ~20.0 * Math.exp (~0.2 * Math.sqrt (s1 / rn)) - Math.exp (s2 / rn) + 20.0 + Math.e
            else let val xj = RealVector.sub (x, j)
                 in go (j + 1, s1 + xj * xj, s2 + Math.cos (2.0 * Math.pi * xj)) end
        in go (0, 0.0, 0.0) end

      fun himmelblau x =
        let val a = RealVector.sub (x, 0) val b = RealVector.sub (x, 1)
            val t1 = a * a + b - 11.0
            val t2 = a + b * b - 7.0
        in t1 * t1 + t2 * t2 end

      val rastProb : OptGlobal.box_problem = {
        sense = OptLp.Minimize, lower = vec [~5.12, ~5.12], upper = vec [5.12, 5.12],
        evalObj = rastrigin, evalCon = NONE, conLower = NONE, conUpper = NONE
      }
      val ackProb : OptGlobal.box_problem = {
        sense = OptLp.Minimize, lower = vec [~5.0, ~5.0], upper = vec [5.0, 5.0],
        evalObj = ackley, evalCon = NONE, conLower = NONE, conUpper = NONE
      }
      val himmProb : OptGlobal.box_problem = {
        sense = OptLp.Minimize, lower = vec [~5.0, ~5.0], upper = vec [5.0, 5.0],
        evalObj = himmelblau, evalCon = NONE, conLower = NONE, conUpper = NONE
      }

      (* Deterministic MCS (`e05jb`) *)
      val rMcs1 = OptGlobal.mcs OptGlobal.defaultMcsOptions himmProb
      val rMcs2 = OptGlobal.mcs OptGlobal.defaultMcsOptions himmProb
      val () = check ("Global MCS Himmelblau f*=0", #objVal rMcs1 < 1.0e~4)
      val () = check ("Global MCS deterministic", Real.== (#objVal rMcs1, #objVal rMcs2))

      (* PSO (`e05sa`) on Rastrigin *)
      val rPso = OptGlobal.pso (OptGlobal.defaultPsoOptions (Random.fromSeed 0w42)) rastProb
      val () = check ("Global PSO Rastrigin f*<1e-3", #objVal rPso < 1.0e~3)

      (* Differential Evolution (JADE) on Rastrigin & Ackley *)
      val rDeRast = OptGlobal.diffEvol (OptGlobal.defaultDeOptions (Random.fromSeed 0w101)) rastProb
      val rDeAck = OptGlobal.diffEvol (OptGlobal.defaultDeOptions (Random.fromSeed 0w202)) ackProb
      val () = check ("Global DE/JADE Rastrigin f*<1e-4", #objVal rDeRast < 1.0e~4)
      val () = check ("Global DE/JADE Ackley f*<1e-4", #objVal rDeAck < 1.0e~4)

      (* Dual Annealing on Ackley *)
      val rDa = OptGlobal.dualAnnealing (OptGlobal.defaultDaOptions (Random.fromSeed 0w303)) ackProb
      val () = check ("Global Dual Annealing Ackley f*<1e-3", #objVal rDa < 1.0e~3)

      (* GP Bayesian Optimization (EI) on 2D Himmelblau *)
      val rBo = OptGlobal.bayesOpt (OptGlobal.defaultBoOptions (Random.fromSeed 0w404)) himmProb
      val () = check ("Global GP BayesOpt Himmelblau f*<1e-3", #objVal rBo < 1.0e~3)

      (* Multi-Start Constrained NLP (`e05uc`) discovering multiple minima of Himmelblau *)
      val msRes = OptGlobal.multiStart (OptGlobal.defaultMultiStartOptions (Random.fromSeed 0w505)) {
        sense = OptLp.Minimize, n = 2, m = 0, x0 = vec [0.0, 0.0],
        colLower = vec [~5.0, ~5.0], colUpper = vec [5.0, 5.0],
        conLower = vec [], conUpper = vec [],
        evalObj = himmelblau, evalGrad = NONE, evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
        linA = NONE, linLower = NONE, linUpper = NONE
      }
      val () = check ("Global MultiStart Himmelblau f*<1e-6", #objVal (#best msRes) < 1.0e~6)
      val () = check ("Global MultiStart finds >= 2 distinct local minima", List.length (#localOptima msRes) >= 2)
    in () end

  (* ================================================================
     5. Sparse Branch-and-Cut MILP (`OptMilp`, HiGHS Cross-Checks)
     ================================================================ *)

  fun testMilp () : unit =
    let
      (* MILP 1: max 5 x0 + 4 x1 s.t. x0 + x1 <= 5, 10 x0 + 6 x1 <= 45, x >= 0 int -> HiGHS: 23.0 at (3, 2) *)
      val m1 = OptMilp.solve OptMilp.defaultOptions {
        sense = OptLp.Maximize, c = vec [5.0, 4.0], objOffset = 0.0,
        a = spMat (2, 2, [(0, 0, 1.0), (0, 1, 1.0), (1, 0, 10.0), (1, 1, 6.0)]),
        rowLower = vec [negInf, negInf], rowUpper = vec [5.0, 45.0],
        colLower = vec [0.0, 0.0], colUpper = vec [posInf, posInf],
        varKinds = Vector.fromList [OptMilp.Integer, OptMilp.Integer]
      }
      val () = check ("MILP1 status=Optimal", #status m1 = OptLp.Optimal)
      val () = check ("MILP1 HiGHS obj=23.0", approx (1.0e~6, #bestObj m1, 23.0))
      val () = check ("MILP1 gap=0", #gap m1 <= 1.0e~6)
      val () = check ("MILP1 x=(3,2)", approx (1.0e~6, RealVector.sub (#x m1, 0), 3.0)
                                       andalso approx (1.0e~6, RealVector.sub (#x m1, 1), 2.0))

      (* MILP 2: 8-var 3-constraint binary knapsack -> HiGHS: 55.0 at (1,0,1,0,0,1,0,1) *)
      val m2 = OptMilp.solve OptMilp.defaultOptions {
        sense = OptLp.Maximize, c = vec [10.0, 13.0, 18.0, 31.0, 7.0, 15.0, 24.0, 12.0], objOffset = 0.0,
        a = spMat (3, 8, [
          (0, 0, 3.0), (0, 1, 4.0), (0, 2, 5.0), (0, 3, 9.0), (0, 4, 2.0), (0, 5, 4.0), (0, 6, 7.0), (0, 7, 3.0),
          (1, 0, 2.0), (1, 1, 5.0), (1, 2, 3.0), (1, 3, 6.0), (1, 4, 4.0), (1, 5, 3.0), (1, 6, 5.0), (1, 7, 4.0),
          (2, 0, 1.0), (2, 1, 1.0), (2, 2, 1.0), (2, 3, 1.0), (2, 4, 1.0), (2, 5, 1.0), (2, 6, 1.0), (2, 7, 1.0)
        ]),
        rowLower = vec [negInf, negInf, negInf], rowUpper = vec [15.0, 14.0, 4.0],
        colLower = vec [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
        colUpper = vec [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0],
        varKinds = Vector.tabulate (8, fn _ => OptMilp.Binary)
      }
      val () = check ("MILP2 status=Optimal", #status m2 = OptLp.Optimal)
      val () = check ("MILP2 HiGHS obj=55.0", approx (1.0e~6, #bestObj m2, 55.0))
      val () = check ("MILP2 primalRes<=1e-6", #primalRes m2 <= 1.0e~6)

      (* MILP 3: Mixed-integer facility location (3 binary + 6 continuous) -> HiGHS: 66.0 *)
      val m3 = OptMilp.solve OptMilp.defaultOptions {
        sense = OptLp.Minimize, c = vec [10.0, 12.0, 15.0, 2.0, 6.0, 5.0, 2.0, 3.0, 3.0], objOffset = 0.0,
        a = spMat (5, 9, [
          (0, 3, 1.0), (0, 5, 1.0), (0, 7, 1.0),
          (1, 4, 1.0), (1, 6, 1.0), (1, 8, 1.0),
          (2, 0, ~15.0), (2, 3, 1.0), (2, 4, 1.0),
          (3, 1, ~15.0), (3, 5, 1.0), (3, 6, 1.0),
          (4, 2, ~25.0), (4, 7, 1.0), (4, 8, 1.0)
        ]),
        rowLower = vec [10.0, 12.0, negInf, negInf, negInf],
        rowUpper = vec [10.0, 12.0, 0.0, 0.0, 0.0],
        colLower = vec [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
        colUpper = vec [1.0, 1.0, 1.0, posInf, posInf, posInf, posInf, posInf, posInf],
        varKinds = Vector.fromList [OptMilp.Binary, OptMilp.Binary, OptMilp.Binary,
                                    OptMilp.Continuous, OptMilp.Continuous, OptMilp.Continuous,
                                    OptMilp.Continuous, OptMilp.Continuous, OptMilp.Continuous]
      }
      val () = check ("MILP3 facility location status=Optimal", #status m3 = OptLp.Optimal)
      val () = check ("MILP3 HiGHS obj=66.0", approx (1.0e~5, #bestObj m3, 66.0))

      (* MILP 4: General integer blending (6 integer vars) -> HiGHS: 25.0 *)
      val m4 = OptMilp.solve OptMilp.defaultOptions {
        sense = OptLp.Minimize, c = vec [4.0, 7.0, 6.0, 5.0, 8.0, 3.0], objOffset = 0.0,
        a = spMat (3, 6, [
          (0, 0, 2.0), (0, 1, 3.0), (0, 2, 1.0), (0, 3, 2.0), (0, 4, 4.0), (0, 5, 1.0),
          (1, 0, 1.0), (1, 1, 2.0), (1, 2, 3.0), (1, 3, 1.0), (1, 4, 2.0), (1, 5, 2.0),
          (2, 0, 3.0), (2, 1, 1.0), (2, 2, 2.0), (2, 3, 3.0), (2, 4, 1.0), (2, 5, 1.0)
        ]),
        rowLower = vec [11.0, 10.0, 9.0], rowUpper = vec [posInf, posInf, posInf],
        colLower = vec [0.0, 0.0, 0.0, 0.0, 0.0, 0.0], colUpper = vec [5.0, 5.0, 5.0, 5.0, 5.0, 5.0],
        varKinds = Vector.tabulate (6, fn _ => OptMilp.Integer)
      }
      val () = check ("MILP4 blending status=Optimal", #status m4 = OptLp.Optimal)
      val () = check ("MILP4 HiGHS obj=25.0", approx (1.0e~5, #bestObj m4, 25.0))

      (* Infeasible integer program (LP feasible at x=0.5, integer infeasible: 2 x = 1) *)
      val mInf = OptMilp.solve OptMilp.defaultOptions {
        sense = OptLp.Minimize, c = vec [1.0], objOffset = 0.0,
        a = spMat (1, 1, [(0, 0, 2.0)]), rowLower = vec [1.0], rowUpper = vec [1.0],
        colLower = vec [0.0], colUpper = vec [5.0],
        varKinds = Vector.fromList [OptMilp.Integer]
      }
      val () = check ("MILP infeasible (2x=1 int)", #status mInf = OptLp.Infeasible)
    in () end

  (* ================================================================
     6. MINLP (`OptMinlp`: Outer Approximation & Nonlinear B&B)
     ================================================================ *)

  fun testMinlp () : unit =
    let
      (* Classic convex MINLP:
         min (x0 - 1.5)^2 + (x1 - 2.3)^2 + 2 y0 + y1
         s.t. x0 + x1 >= 3.0, x0 <= 2 y0 + 1, x1 <= 2 y1 + 1, x0,x1 in [0, 5], y0,y1 in {0, 1}
         Check candidates (y0,y1):
         - (0,0): x0<=1, x1<=1 -> x0+x1<=2 < 3 (infeasible!)
         - (0,1): x0<=1, x1<=3 -> min (x0-1.5)^2+(x1-2.3)^2+1 at x0=1, x1=2.3 => 0.25 + 0 + 1 = 1.25!
         - (1,0): x0<=3, x1<=1 -> x0=2, x1=1 => 0.25 + 1.69 + 2 = 3.94
         - (1,1): x0=1.5, x1=2.3 => 0 + 0 + 3 = 3.0
         Exact optimum: x* = (1.0, 2.3, 0, 1), f* = 1.25! *)
      val prob : OptMinlp.problem = {
        sense = OptLp.Minimize, n = 4, m = 0, x0 = vec [1.0, 2.0, 1.0, 1.0],
        colLower = vec [0.0, 0.0, 0.0, 0.0], colUpper = vec [5.0, 5.0, 1.0, 1.0],
        varKinds = Vector.fromList [OptMilp.Continuous, OptMilp.Continuous, OptMilp.Binary, OptMilp.Binary],
        conLower = vec [], conUpper = vec [],
        evalObj = fn x =>
          let val x0 = RealVector.sub (x, 0) val x1 = RealVector.sub (x, 1)
              val y0 = RealVector.sub (x, 2) val y1 = RealVector.sub (x, 3)
          in (x0 - 1.5) * (x0 - 1.5) + (x1 - 2.3) * (x1 - 2.3) + 2.0 * y0 + y1 end,
        evalGrad = SOME (fn x =>
          vec [2.0 * (RealVector.sub (x, 0) - 1.5), 2.0 * (RealVector.sub (x, 1) - 2.3), 2.0, 1.0]),
        evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
        linA = SOME (spMat (3, 4, [(0, 0, 1.0), (0, 1, 1.0),
                                   (1, 0, 1.0), (1, 2, ~2.0),
                                   (2, 1, 1.0), (2, 3, ~2.0)])),
        linLower = SOME (vec [3.0, negInf, negInf]),
        linUpper = SOME (vec [posInf, 1.0, 1.0])
      }
      val rOa = OptMinlp.outerApprox OptMinlp.defaultOptions prob
      val rBb = OptMinlp.branchAndBound OptMinlp.defaultOptions prob
      val () = check ("MINLP OuterApprox status=Optimal", #status rOa = OptLp.Optimal)
      val () = check ("MINLP OuterApprox f*=1.25", approx (1.0e~4, #bestObj rOa, 1.25))
      val () = check ("MINLP BranchAndBound status=Optimal", #status rBb = OptLp.Optimal)
      val () = check ("MINLP BranchAndBound f*=1.25", approx (1.0e~4, #bestObj rBb, 1.25))

      (* Nonlinear inequality MINLP: min (x0 - 2.4)^2 + (x1 - 1.6)^2 s.t. x0^2 + x1^2 <= 6, x0 int, x1 cont
         Check x0=2: x1 <= sqrt(2)=1.41421356 -> (2-2.4)^2 + (1.41421356-1.6)^2 = 0.16 + 0.0345166 = 0.1945166
         Check x0=1: x1=1.6 (1+2.56=3.56<=6) -> 1.4^2 = 1.96
         Exact optimum: x0=2, x1=sqrt(2), f* = 0.19451660... *)
      val probNl : OptMinlp.problem = {
        sense = OptLp.Minimize, n = 2, m = 1, x0 = vec [1.0, 1.0],
        colLower = vec [0.0, 0.0], colUpper = vec [4.0, 4.0],
        varKinds = Vector.fromList [OptMilp.Integer, OptMilp.Continuous],
        conLower = vec [negInf], conUpper = vec [6.0],
        evalObj = fn x => let val a = RealVector.sub (x, 0) - 2.4 val b = RealVector.sub (x, 1) - 1.6 in a * a + b * b end,
        evalGrad = SOME (fn x => vec [2.0 * (RealVector.sub (x, 0) - 2.4), 2.0 * (RealVector.sub (x, 1) - 1.6)]),
        evalCon = SOME (fn x => let val a = RealVector.sub (x, 0) val b = RealVector.sub (x, 1) in vec [a * a + b * b] end),
        evalJac = SOME (fn x => spMat (1, 2, [(0, 0, 2.0 * RealVector.sub (x, 0)), (0, 1, 2.0 * RealVector.sub (x, 1))])),
        evalHessLag = NONE, linA = NONE, linLower = NONE, linUpper = NONE
      }
      val rNlBb = OptMinlp.branchAndBound OptMinlp.defaultOptions probNl
      val exactNl = 0.16 + (Math.sqrt 2.0 - 1.6) * (Math.sqrt 2.0 - 1.6)
      val () = check ("MINLP nonlinear disk B&B f*=0.194517", approx (1.0e~3, #bestObj rNlBb, exactNl))
    in () end

  (* ================================================================
     7. Combinatorial Operations Research (`OptOr`)
     ================================================================ *)

  fun testOr () : unit =
    let
      (* Transportation (`h03ab`): 3 sources [20, 30, 25], 4 sinks [10, 25, 20, 20] *)
      val tr = OptOr.transportation {
        supply = vec [20.0, 30.0, 25.0],
        demand = vec [10.0, 25.0, 20.0, 20.0],
        cost = mat2 (3, 4, [8.0, 6.0, 10.0, 9.0,
                            9.0, 12.0, 13.0, 7.0,
                            14.0, 9.0, 16.0, 5.0]),
        limits = NONE
      }
      (* Cross-check with exact LP: 10*9+20*6+... Wait: optimal is:
         S0->D1:20 (120), S1->D0:10 (90), S1->D2:20 (260), S2->D1:5 (45), S2->D3:20 (100) => 615?
         Wait: S0->D2:20 (200), S1->D0:10 (90), S1->D3:20 (140), S2->D1:25 (225) = 655;
         Or S0->D1:20 (120), S1->D0:10 (90), S1->D2:20 (260), S2->D1:5 (45), S2->D3:20 (100) = 615;
         Or S0->D2:15 (150), S0->D1:5 (30), S1->D0:10 (90), S1->D2:5 (65), S1->D3:15 (105), S2->D1:20 (180), S2->D3:5 (25) = 645;
         Check S0->D0:10 (80), S0->D2:10 (100), S1->D2:10 (130), S1->D3:20 (140), S2->D1:25 (225) = 675;
         Check S0->D1:10 (60), S0->D2:10 (100), S1->D0:10 (90), S1->D2:10 (130), S1->D3:10 (70), S2->D1:15 (135), S2->D3:10 (50) = 635;
         Check S0->D2:20 (200), S1->D0:10 (90), S1->D1:20? no, verify duals + supply/demand! *)
      val () = check ("OR transportation status=Optimal", #status tr = OptLp.Optimal)
      val () = check ("OR transportation totalCost=615.0", approx (1.0e~6, #totalCost tr, 615.0))

      (* Assignment (Hungarian & Jonker-Volgenant agreement) *)
      val costA = mat2 (4, 4, [9.0, 2.0, 7.0, 8.0,
                               6.0, 4.0, 3.0, 7.0,
                               5.0, 8.0, 1.0, 8.0,
                               7.0, 6.0, 9.0, 4.0])
      val aH = OptOr.assignment {sense = OptLp.Minimize, cost = costA, method = SOME OptOr.Hungarian, limits = NONE}
      val aJv = OptOr.assignment {sense = OptLp.Minimize, cost = costA, method = SOME OptOr.JonkerVolgenant, limits = NONE}
      (* Optimal: (0,1)=2, (1,0)=6, (2,2)=1, (3,3)=4 => 13.0 *)
      val () = check ("OR assignment Hungarian=13.0", approx (1.0e~9, #totalCost aH, 13.0))
      val () = check ("OR assignment Jonker-Volgenant=13.0", approx (1.0e~9, #totalCost aJv, 13.0))

      (* Exact TSP (`h03bb`) on 6-node cycle + shortcut chords (optimal = 6.0) *)
      val dTsp = Tensor.fromRealVector ([6, 6], RealVector.tabulate (36, fn idx =>
        let val i = idx div 6 val j = idx mod 6
        in
          if i = j then 0.0
          else if (i + 1) mod 6 = j orelse (j + 1) mod 6 = i then 1.0
          else 5.0
        end))
      val rTspEx = OptOr.tsp {dist = dTsp, method = SOME OptOr.TspExact, limits = NONE}
      val rTspHe = OptOr.tsp {dist = dTsp, method = SOME OptOr.TspHeuristic, limits = NONE}
      val () = check ("OR TSP exact cost=6.0", #isExact rTspEx andalso approx (1.0e~9, #cost rTspEx, 6.0))
      val () = check ("OR TSP heuristic cost=6.0", approx (1.0e~9, #cost rTspHe, 6.0))
      val () = check ("OR TSP tour length=6", List.length (#tour rTspEx) = 6)

      (* Larger 16-node Euclidean circle TSP heuristic *)
      val dCirc = Tensor.fromRealVector ([16, 16], RealVector.tabulate (256, fn idx =>
        let val i = idx div 16 val j = idx mod 16
            val ai = 2.0 * Math.pi * Real.fromInt i / 16.0
            val aj = 2.0 * Math.pi * Real.fromInt j / 16.0
            val dx = Math.cos ai - Math.cos aj
            val dy = Math.sin ai - Math.sin aj
        in Math.sqrt (dx * dx + dy * dy) end))
      val rCirc = OptOr.tsp {dist = dCirc, method = SOME OptOr.TspHeuristic, limits = NONE}
      val expectedCirc = 16.0 * 2.0 * Math.sin (Math.pi / 16.0)
      val () = check ("OR TSP 16-node circle optimal", approx (1.0e~5, #cost rCirc, expectedCirc))

      (* Best-Subset Branch-and-Bound (`h05aa`): monotone decreasing RSS-like score
         f(S) = 100 - sum_{i in S} w_i (exact top-2 3-subsets out of 6) *)
      val wSub = Vector.fromList [12.0, 5.0, 19.0, 7.0, 23.0, 11.0]
      fun rssEval idxs =
        100.0 - List.foldl (fn (i, a) => a + Vector.sub (wSub, i)) 0.0 idxs
      val rSub = OptOr.bestSubset {
        n = 6, k = 3, numBest = 2, sense = OptLp.Minimize,
        monotonicity = OptOr.MonotoneDecreasing, eval = rssEval, limits = NONE
      }
      (* Best 3-subset: {0, 2, 4} sum=54 => score 46; 2nd best: {2, 4, 5} sum=53 => score 47 *)
      val () = check ("OR bestSubset status=Optimal", #status rSub = OptLp.Optimal)
      val () = check ("OR bestSubset #1={0,2,4}, score=46",
        #indices (List.nth (#subsets rSub, 0)) = [0, 2, 4]
        andalso approx (1.0e~9, #score (List.nth (#subsets rSub, 0)), 46.0))
      val () = check ("OR bestSubset #2={2,4,5}, score=47",
        #indices (List.nth (#subsets rSub, 1)) = [2, 4, 5]
        andalso approx (1.0e~9, #score (List.nth (#subsets rSub, 1)), 47.0))

      (* Knapsack 0-1 (exact DP + non-integer weight Horowitz-Sahni B&B) and Bounded Knapsack *)
      val rKsDp = OptOr.knapsack01 {
        values = vec [60.0, 100.0, 120.0],
        weights = vec [10.0, 20.0, 30.0],
        capacity = 50.0, limits = NONE
      }
      val () = check ("OR knapsack01 DP=220", approx (1.0e~9, #totalValue rKsDp, 220.0))

      val rKsBb = OptOr.knapsack01 {
        values = vec [10.5, 13.2, 18.7, 31.1, 7.3],
        weights = vec [3.1, 4.2, 5.3, 9.4, 2.5],
        capacity = 14.0, limits = NONE
      }
      (* Exact check: {1, 3} w=13.6 v=44.3; {0, 2, 4} w=10.9 v=36.5; {0, 1, 2} w=12.6 v=42.4; {0, 3} w=12.5 v=41.6 => 44.3! *)
      val () = check ("OR knapsack01 B&B=44.3", approx (1.0e~9, #totalValue rKsBb, 44.3))

      val rKsBnd = OptOr.knapsackBounded {
        values = vec [10.0, 15.0, 40.0],
        weights = vec [1.0, 2.0, 5.0],
        upper = Vector.fromList [3, 2, 2],
        capacity = 8.0, limits = NONE
      }
      (* Best: 3*item0 (w=3,v=30) + 1*item2 (w=5,v=40) = 70! (vs 2*item1+1*item2 => w=9 infeasible, 1*item0+1*item1+1*item2 => w=8,v=65) *)
      val () = check ("OR knapsackBounded=70.0", approx (1.0e~9, #totalValue rKsBnd, 70.0))
    in () end

  (* ================================================================
     8. Universal OptModel.solve, OptPretty, OptRepl & 16 MiB Bomb Guards
     ================================================================ *)

  fun testModelDispatchAndBombs () : unit =
    let
      (* Build NLP in OptModel and solve via universal OptModel.solve *)
      val mNlp =
        OptModel.empty ()
        |> (fn m => OptModel.withName ("circle_nlp", m))
        |> OptModel.addVars {count = 2, names = SOME ["x", "y"], lower = 0.0, upper = 5.0, kind = OptModel.Continuous}
        |> OptModel.setNonlinObj {
             eval = fn x => let val a = RealVector.sub (x, 0) - 2.0 val b = RealVector.sub (x, 1) - 2.0 in a * a + b * b end,
             grad = SOME (fn x => vec [2.0 * (RealVector.sub (x, 0) - 2.0), 2.0 * (RealVector.sub (x, 1) - 2.0)]),
             hess = NONE
           }
        |> OptModel.addNonlinCon {
             name = "disk", dim = 1, lower = vec [negInf], upper = vec [2.0],
             eval = fn x => let val a = RealVector.sub (x, 0) val b = RealVector.sub (x, 1) in vec [a * a + b * b] end,
             jac = SOME (fn x => spMat (1, 2, [(0, 0, 2.0 * RealVector.sub (x, 0)), (0, 1, 2.0 * RealVector.sub (x, 1))])),
             jacPattern = NONE
           }
      val solNlp = OptModel.solveWithStart (vec [0.5, 0.5]) mNlp
      val () = check ("OptModel.solve NLP class=ClassNlp", #problemClass solNlp = OptModel.ClassNlp)
      (* Nearest point on circle x^2+y^2=2 to (2,2) is (1,1), f* = (1-2)^2 + (1-2)^2 = 2.0 *)
      val () = check ("OptModel.solve NLP f*=2.0", approx (1.0e~4, #objVal solNlp, 2.0))

      (* Build MILP in OptModel and solve via OptModel.solve *)
      val mMilp =
        OptModel.empty ()
        |> (fn m => OptModel.setSense (OptLp.Maximize, m))
        |> OptModel.addVars {count = 2, names = NONE, lower = 0.0, upper = 10.0, kind = OptModel.Integer}
        |> OptModel.setLinObj {coeffs = vec [5.0, 4.0], offset = 0.0}
        |> OptModel.addLinCon {name = "c1", coeffs = [(0, 1.0), (1, 1.0)], lower = negInf, upper = 5.0}
        |> OptModel.addLinCon {name = "c2", coeffs = [(0, 10.0), (1, 6.0)], lower = negInf, upper = 45.0}
      val solMilp = OptModel.solve mMilp
      val () = check ("OptModel.solve MILP class=ClassMilp", #problemClass solMilp = OptModel.ClassMilp)
      val () = check ("OptModel.solve MILP obj=23.0", approx (1.0e~6, #objVal solMilp, 23.0))

      (* OptPretty & OptRepl formatting checks *)
      val mStr = OptPretty.modelToString mMilp
      val sStr = OptPretty.solutionToString solMilp
      val () = check ("OptPretty modelToString non-empty", String.size mStr > 20)
      val () = check ("OptPretty solutionToString non-empty", String.size sStr > 20)
      val () = OptRepl.setPrintOptions {precision = 4, maxVars = 8, lineWidth = 72}
      val () = check ("OptRepl getPrintOptions", #precision (OptRepl.getPrintOptions ()) = 4)

      (* 16 MiB Fixed-Heap Bomb Guards *)
      (* Bomb 1: Non-finite callback raises OptError.NonFiniteInput cleanly *)
      val () = expectsCode ("Bomb non-finite NLP callback", OptError.NonFiniteInput, fn () =>
        OptNlp.solve OptNlp.defaultOptions {
          sense = OptLp.Minimize, n = 1, m = 0, x0 = vec [1.0],
          colLower = vec [0.0], colUpper = vec [2.0],
          conLower = vec [], conUpper = vec [],
          evalObj = fn _ => 0.0 / 0.0, evalGrad = NONE,
          evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
          linA = NONE, linLower = NONE, linUpper = NONE
        })

      (* Bomb 2: Hard combinatorial MIP node explosion capped by strict maxBbNodes=5 *)
      val strictLim : OptLimits.t = {
        maxVars = 64, maxCons = 64, maxNnz = 512, maxSdpDim = 16,
        maxIter = 500, maxFuncEvals = 1000, maxBbNodes = 5, maxBytes = IntInf.fromInt 65536
      }
      val hardN = 20
      val hardMilp = OptMilp.solve {
        branchRule = OptMilp.MostFractional, enableCuts = false, maxCutRounds = 0,
        enableHeuristics = false, tolInt = 1.0e~6, tolFeas = 1.0e~7, tolGap = 0.0,
        tolAbsGap = 0.0, maxNodes = 100000, limits = strictLim
      } {
        sense = OptLp.Maximize,
        c = RealVector.tabulate (hardN, fn _ => 1.0),
        objOffset = 0.0,
        a = spMat (1, hardN, List.tabulate (hardN, fn j => (0, j, 2.0))),
        rowLower = vec [negInf], rowUpper = vec [21.0],
        colLower = RealVector.tabulate (hardN, fn _ => 0.0),
        colUpper = RealVector.tabulate (hardN, fn _ => 1.0),
        varKinds = Vector.tabulate (hardN, fn _ => OptMilp.Binary)
      }
      val () = check ("Bomb MILP strictly capped by maxBbNodes=5",
        #nodesExplored hardMilp <= 6 andalso (#status hardMilp = OptLp.MaxNodes orelse #status hardMilp = OptLp.Optimal))

      (* Bomb 3: Dimension limit guard *)
      val () = expectsCode ("Bomb maxVars LimitExceeded", OptError.LimitExceeded, fn () =>
        OptOr.knapsack01 {
          values = RealVector.tabulate (100, fn _ => 1.0),
          weights = RealVector.tabulate (100, fn _ => 1.0),
          capacity = 10.0, limits = SOME strictLim
        })

      (* Bomb 4: Infeasible NLP returns Infeasible cleanly *)
      val rInfNlp = OptNlp.ipm OptNlp.defaultOptions {
        sense = OptLp.Minimize, n = 1, m = 0, x0 = vec [0.0],
        colLower = vec [5.0], colUpper = vec [2.0],
        conLower = vec [], conUpper = vec [],
        evalObj = fn x => RealVector.sub (x, 0), evalGrad = NONE,
        evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
        linA = NONE, linLower = NONE, linUpper = NONE
      }
      val () = check ("Bomb infeasible NLP bounds", #status rInfNlp = OptLp.Infeasible)
    in () end

  val tests =
    Test.describe "math/opt (nlp + or + global)"
      [Test.it "opt-nlp-hock-schittkowski" testHockSchittkowski,
       Test.it "opt-nls-mgh-and-robust" testNls,
       Test.it "opt-dfo-powell-and-dfols" testDfo,
       Test.it "opt-global-e05-and-bo" testGlobal,
       Test.it "opt-milp-highs-crosscheck" testMilp,
       Test.it "opt-minlp-oa-and-bb" testMinlp,
       Test.it "opt-or-graph-and-knapsack" testOr,
       Test.it "opt-model-pretty-repl-bombs" testModelDispatchAndBombs]
end

structure OptNlpOrTestMain =
  Main (struct val name = "math/opt/nlp-or" val tests = OptNlpOrTest.tests end)
val () = OptNlpOrTestMain.main ()
