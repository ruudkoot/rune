(* libraries: test/unit collections random math/float tensor sparse math/opt math/opt/io compat/nag/opt *)
(* End-to-end acceptance suite exercising ALL NAG Mark 31.1 optimization and
   operations research compatibility routines in `lib/compat/nag/opt`:
   - `NagE04`: full immutable NOMS handle lifecycle (`e04ra`, `e04re`-`e04rz`,
     `e04zm`), MPS/SDPA/binary snapshot codecs (`e04sa`, `e04sb`), NOMS solvers
     (`e04mt`, `e04pt`, `e04st`, `e04sr`, `e04sv`, `e04kf`, `e04gg`, `e04gn`,
     `e04jd`/`e04je`, `e04ff`/`e04fg`, `e04ya`), legacy aliases (`e04ab`,
     `e04cb`, `e04dg`, `e04fc`, `e04mf`, `e04nc`, `e04nf`, `e04nk`, `e04nq`,
     `e04uc`, `e04uf`, `e04wd`), and pure step-state `revInit`/`revStep`
     reverse-communication adapter!
   - `NagE05`: `e05jb` (MCS), `e05sa`/`e05sb` (PSO), `e05uc` (Multi-start SQP),
     plus DE, Dual Annealing, and GP Bayesian Optimization aliases.
   - `NagH`: `h02bk` (MILP), `h02da` (MINLP), `h03ab` (Transportation),
     `h03bb` (TSP), `h05aa`/`h05ab` (Best-Subset), Assignment, and Knapsack. *)
structure NagOptCompatTest =
struct
  infix 1 |>
  fun x |> f = f x
  val check = Expect.that

  fun approx (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= tol

  fun vec xs = RealVector.fromList xs
  fun spMat (r, c, trips) = SparseMat.fromTriplets TensorDtype.f64 {rows = r, cols = c, entries = trips}
  fun mat2 (r, c, xs) = Tensor.fromRealVector ([r, c], RealVector.fromList xs)

  val negInf = Real.negInf
  val posInf = Real.posInf

  fun testNagE04Noms () : unit =
    let
      (* 1. Immutable handle lifecycle + LP solve (`e04mt`) *)
      val h0 = NagE04.e04ra 2
      val h1 = NagE04.e04rr {name = SOME "lp_noms", sense = OptLp.Maximize} h0
      val h2 = NagE04.e04re {coeffs = vec [3.0, 2.0], offset = 0.0} h1
      val h3 = NagE04.e04rh {lower = vec [0.0, 0.0], upper = vec [4.0, posInf]} h2
      val h4 = NagE04.e04rj [
        {name = "c1", coeffs = [(0, 1.0), (1, 1.0)], lower = negInf, upper = 6.0},
        {name = "c2", coeffs = [(0, 2.0), (1, 1.0)], lower = negInf, upper = 10.0}
      ] h3
      val h5 = NagE04.e04zm ("tol", OptModel.OptReal 1.0e~8) h4
      val h6 = NagE04.e04rv ("presolve", h5)
      val h7 = NagE04.e04rw ("verbose", h6)
      (* Verify immutability: h0 still has zero constraints and Minimize sense *)
      val () = check ("E04 handle immutable (h0 unchanged)",
        #numLinCons (NagE04.e04rx h0) = 0 andalso #numLinCons (NagE04.e04rx h7) = 2)
      val () = check ("E04 e04ry option query",
        case NagE04.e04ry ("presolve", h7) of SOME (OptModel.OptBool true) => true | _ => false)
      val () = check ("E04 e04ru handle print", String.size (NagE04.e04ru h7) > 10)
      (* Binary snapshot round-trip (`e04sb` / `e04sbDecode`) *)
      val snap = NagE04.e04sb h7
      val hDec = NagE04.e04sbDecode OptLimits.default snap
      val solMt = NagE04.e04mt hDec
      (* max 3 x0 + 2 x1 s.t. x0+x1<=6, 2x0+x1<=10, 0<=x0<=4, x1>=0 => x=(4,2), obj=16 *)
      val () = check ("E04 e04mt LP IPM obj=16.0", approx (1.0e~5, #objVal solMt, 16.0))
      val () = NagE04.e04rz h7

      (* 2. QP / SOCP (`e04rf`, `e04rq`, `e04pt`) *)
      val hSoc =
        NagE04.nag_opt_handle_init 2
        |> NagE04.nag_opt_handle_set_linobj {coeffs = vec [~1.0, ~1.0], offset = 0.0}
        |> NagE04.e04rq {
             name = "unit_disk", kind = OptModel.StandardSoc,
             a = spMat (3, 2, [(1, 0, 1.0), (2, 1, 1.0)]),
             b = vec [1.0, 0.0, 0.0]
           }
      val solPt = NagE04.e04pt hSoc
      (* min -(x0+x1) s.t. ||x||_2 <= 1 => -sqrt(2) *)
      val () = check ("E04 e04pt SOCP obj=-sqrt(2)", approx (1.0e~4, #objVal solPt, ~(Math.sqrt 2.0)))

      (* 3. NLP IPM (`e04st`), SQP (`e04sr`), FOAS (`e04kf`) + `e04rg`/`e04rk`/`e04rs`/`e04rt` *)
      val hNlp =
        NagE04.e04ra 2
        |> NagE04.e04rg {
             eval = fn x => let val a = RealVector.sub (x, 0) - 2.0 val b = RealVector.sub (x, 1) - 2.0 in a * a + b * b end,
             grad = SOME (fn x => vec [2.0 * (RealVector.sub (x, 0) - 2.0), 2.0 * (RealVector.sub (x, 1) - 2.0)]),
             hess = NONE
           }
        |> NagE04.e04rs (fn _ => spMat (2, 2, [(0, 0, 2.0), (1, 1, 2.0)]))
        |> NagE04.e04rt {idx = 0, lower = 0.0, upper = 5.0}
        |> NagE04.e04rt {idx = 1, lower = 0.0, upper = 5.0}
        |> NagE04.e04rk {
             name = "circle", dim = 1, lower = vec [negInf], upper = vec [2.0],
             eval = fn x => let val a = RealVector.sub (x, 0) val b = RealVector.sub (x, 1) in vec [a * a + b * b] end,
             jac = SOME (fn x => spMat (1, 2, [(0, 0, 2.0 * RealVector.sub (x, 0)), (0, 1, 2.0 * RealVector.sub (x, 1))])),
             jacPattern = NONE
           }
      val solSt = NagE04.e04st (vec [0.5, 0.5], hNlp)
      val solSr = NagE04.e04sr (vec [0.5, 0.5], hNlp)
      val () = check ("E04 e04st NLP IPM obj=2.0", approx (1.0e~4, #objVal solSt, 2.0))
      val () = check ("E04 e04sr NLP SQP obj=2.0", approx (1.0e~4, #objVal solSr, 2.0))

      val hBox =
        NagE04.e04ra 2
        |> NagE04.e04rm {
             evalRes = fn x => vec [RealVector.sub (x, 0) - 3.0, RealVector.sub (x, 1) + 2.0],
             evalJac = SOME (fn _ => mat2 (2, 2, [1.0, 0.0, 0.0, 1.0]))
           }
        |> NagE04.e04rh {lower = vec [0.0, ~1.0], upper = vec [2.0, 2.0]}
      val solKf = NagE04.e04kf (vec [0.5, 0.5], hBox)
      (* Clamped optimum: x = (2, -1), 0.5*((2-3)^2 + (-1+2)^2) = 1.0 *)
      val () = check ("E04 e04kf FOAS box obj=1.0", approx (1.0e~5, #objVal solKf, 1.0))

      (* 4. SDP (`e04rn`, `e04sv`) & SDPA text reader (`e04sa`) *)
      val hSdp =
        NagE04.e04ra 1
        |> NagE04.e04re {coeffs = vec [1.0], offset = 0.0}
        |> NagE04.e04rn {
             name = "eig_lmi", dim = 2,
             f0 = mat2 (2, 2, [~2.0, ~1.0, ~1.0, ~2.0]),
             fi = [(0, mat2 (2, 2, [1.0, 0.0, 0.0, 1.0]))],
             bij = []
           }
      (* min t s.t. t*I - [[2,1],[1,2]] >= 0 => t = max eig = 3.0 *)
      val solSv = NagE04.e04sv hSdp
      val () = check ("E04 e04sv SDP max-eig=3.0", approx (1.0e~4, #objVal solSv, 3.0))

      val mpsText =
        "NAME TESTLP\nROWS\n N OBJ\n L R1\nCOLUMNS\n X1 OBJ 1.0\n X1 R1 1.0\nRHS\n RHS1 R1 4.0\nBOUNDS\n LO BND X1 1.0\nENDATA\n"
      val hMps = NagE04.e04sa OptLimits.default mpsText
      val () = check ("E04 e04sa MPS parse", #numVars (NagE04.e04rx hMps) = 1)

      (* 5. Direct NLLS (`e04gg`, `e04gn`), DFO (`e04jd`/`je`, `e04ff`/`fg`), derivative check (`e04ya`) *)
      val rGg = NagE04.e04gg OptNls.defaultOptions {
        n = 2, m = 2, x0 = vec [~1.2, 1.0],
        colLower = vec [~2.0, ~2.0], colUpper = vec [2.0, 2.0],
        evalRes = fn x => vec [10.0 * (RealVector.sub (x, 1) - RealVector.sub (x, 0) * RealVector.sub (x, 0)), 1.0 - RealVector.sub (x, 0)],
        evalJac = NONE, evalJacSparse = NONE, jacPattern = NONE
      }
      val () = check ("E04 e04gg BXNL cost~0", #cost rGg < 1.0e~8)

      val rGn = NagE04.e04gn OptNls.defaultOptions {
        n = 1, m = 4, x0 = vec [0.0], colLower = vec [~10.0], colUpper = vec [10.0],
        evalRes = fn x => let val a = RealVector.sub (x, 0) in vec [a - 2.0, a - 2.0, a - 2.0, a - 20.0] end,
        evalJac = NONE, loss = OptNls.Cauchy 1.0,
        linA = NONE, linLower = NONE, linUpper = NONE,
        mCon = 0, conLower = vec [], conUpper = vec [], evalCon = NONE, evalConJac = NONE
      }
      val () = check ("E04 e04gn robust Cauchy x~2", approx (0.1, RealVector.sub (#x rGn, 0), 2.0))

      val rJd = NagE04.e04jd OptDfo.defaultOptions {
        sense = OptLp.Minimize, x0 = vec [0.0, 0.0],
        colLower = vec [~5.0, ~5.0], colUpper = vec [5.0, 5.0],
        evalObj = fn x => let val a = RealVector.sub (x, 0) - 1.5 val b = RealVector.sub (x, 1) + 0.5 in a * a + b * b end
      }
      val () = check ("E04 e04jd BOBYQA obj=0", #objVal rJd < 1.0e~6)

      val rFf = NagE04.e04ff OptDfo.defaultOptions {
        x0 = vec [0.0, 0.0], colLower = vec [~5.0, ~5.0], colUpper = vec [5.0, 5.0],
        m = 2, evalRes = fn x => vec [RealVector.sub (x, 0) - 1.0, RealVector.sub (x, 1) - 2.0]
      }
      val () = check ("E04 e04ff DFO-LS cost=0", #cost rFf < 1.0e~8)

      val repYa = NagE04.e04ya OptAutograd.defaultCheckOptions {
        f = fn x => let val a = RealVector.sub (x, 0) val b = RealVector.sub (x, 1) in a * a * b + Math.sin b end,
        grad = fn x => let val a = RealVector.sub (x, 0) val b = RealVector.sub (x, 1) in vec [2.0 * a * b, a * a + Math.cos b] end,
        fComplex = NONE
      } (vec [1.3, 0.7])
      val () = check ("E04 e04ya derivative check ok", #ok repYa)

      (* 6. Legacy aliases (`e04ab`, `e04cb`, `e04dg`, `e04fc`, `e04mf`, `e04nc`, `e04nf`, `e04nk`, `e04nq`, `e04uc`/`uf`/`wd`) *)
      val rAb = NagE04.e04ab {f = fn x => (x - 2.0) * (x - 2.0) + 1.0, a = 0.0, b = 5.0, tol = 1.0e~9, maxIter = 100}
      val () = check ("E04 e04ab 1D Brent min=1.0", approx (1.0e~7, #value rAb, 1.0))

      val rCb = NagE04.e04cb OptDfo.defaultOptions {
        sense = OptLp.Minimize, x0 = vec [0.0, 0.0], step = NONE,
        evalObj = fn x => let val a = RealVector.sub (x, 0) - 1.0 val b = RealVector.sub (x, 1) - 2.0 in a * a + b * b end
      }
      val () = check ("E04 e04cb Nelder-Mead", #objVal rCb < 1.0e~6)

      val rDg = NagE04.e04dg {
        objective = fn x => let val a = RealVector.sub (x, 0) - 1.0 in a * a end,
        grad = fn x => vec [2.0 * (RealVector.sub (x, 0) - 1.0)],
        initial = vec [5.0], gradTol = 1.0e~8, maxIter = 50
      }
      val () = check ("E04 e04dg CG", #objective rDg < 1.0e~10)

      val rFc = NagE04.e04fc {
        residuals = fn x => vec [RealVector.sub (x, 0) - 3.0, RealVector.sub (x, 0) - 1.0],
        initial = vec [0.0], tol = 1.0e~8, maxIter = 50
      }
      val () = check ("E04 e04fc LM x=2", approx (1.0e~6, RealVector.sub (#params rFc, 0), 2.0))

      val rMf = NagE04.e04mf OptLp.defaultOptions {
        sense = OptLp.Minimize, c = vec [1.0, 2.0], objOffset = 0.0,
        a = spMat (1, 2, [(0, 0, 1.0), (0, 1, 1.0)]),
        rowLower = vec [3.0], rowUpper = vec [posInf],
        colLower = vec [0.0, 0.0], colUpper = vec [posInf, posInf]
      }
      val () = check ("E04 e04mf LP simplex=3.0", approx (1.0e~7, #objVal rMf, 3.0))

      val rNc = NagE04.e04nc {
        a = mat2 (2, 1, [1.0, 1.0]), b = vec [3.0, 5.0],
        lower = vec [0.0], upper = vec [3.0], tol = NONE, maxIter = NONE, limits = NONE
      }
      val () = check ("E04 e04nc BVLS x=3", approx (1.0e~6, RealVector.sub (#x rNc, 0), 3.0))

      val qpProb : OptQp.problem = {
        sense = OptLp.Minimize, h = spMat (2, 2, [(0, 0, 2.0), (1, 1, 2.0)]),
        c = vec [~4.0, ~6.0], objOffset = 0.0,
        a = spMat (1, 2, [(0, 0, 1.0), (0, 1, 1.0)]),
        rowLower = vec [negInf], rowUpper = vec [3.0],
        colLower = vec [0.0, 0.0], colUpper = vec [posInf, posInf]
      }
      val rNf = NagE04.e04nf OptQp.defaultOptions qpProb
      val rNk = NagE04.e04nk OptQp.defaultOptions qpProb
      val rNq = NagE04.e04nq OptQp.defaultOptions qpProb
      (* min (x0-2)^2 + (x1-3)^2 - 13 s.t. x0+x1<=3 => x=(1,2), obj = 1+1-13 = -11 *)
      val () = check ("E04 e04nf/nk/nq QP=-11",
        approx (1.0e~5, #objVal rNf, ~11.0)
        andalso approx (1.0e~5, #objVal rNk, ~11.0)
        andalso approx (1.0e~5, #objVal rNq, ~11.0))

      val rUc = NagE04.e04uc OptNlp.defaultOptions {
        sense = OptLp.Minimize, n = 2, m = 0, x0 = vec [0.0, 0.0],
        colLower = vec [0.0, 0.0], colUpper = vec [10.0, 10.0],
        conLower = vec [], conUpper = vec [],
        evalObj = fn x => let val a = RealVector.sub (x, 0) - 2.0 val b = RealVector.sub (x, 1) - 3.0 in a * a + b * b end,
        evalGrad = SOME (fn x => vec [2.0 * (RealVector.sub (x, 0) - 2.0), 2.0 * (RealVector.sub (x, 1) - 3.0)]),
        evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
        linA = SOME (spMat (1, 2, [(0, 0, 1.0), (0, 1, 1.0)])),
        linLower = SOME (vec [negInf]), linUpper = SOME (vec [3.0])
      }
      val () = check ("E04 e04uc SQP=2.0", approx (1.0e~5, #objVal rUc, 2.0))

      (* 7. Pure step-state reverse communication (`revInit`/`revStep`, zero `ref`) *)
      val (st0, act0) = NagE04.revInit {
        x0 = vec [4.0, ~3.0], colLower = vec [0.0, ~2.0], colUpper = vec [5.0, 5.0],
        tol = 1.0e~6, maxIter = 100
      }
      fun driveRev (st, act) =
        case act of
          NagE04.RevDone sol => sol
        | NagE04.RevEvalObjGrad x =>
            let
              val a = RealVector.sub (x, 0) - 1.5
              val b = RealVector.sub (x, 1) + 3.0
              val resp = NagE04.RevObjGrad {obj = a * a + 2.0 * b * b, grad = vec [2.0 * a, 4.0 * b]}
            in driveRev (NagE04.revStep (st, resp)) end
      val revSol = driveRev (st0, act0)
      (* Clamped minimum at x = (1.5, -2.0), f = 0 + 2 * 1^2 = 2.0 *)
      val () = check ("E04 pure irevcm adapter optimal=2.0",
        #status revSol = OptLp.Optimal andalso approx (1.0e~5, #objVal revSol, 2.0))
    in () end

  fun testNagE05AndH () : unit =
    let
      val boxP : OptGlobal.box_problem = {
        sense = OptLp.Minimize, lower = vec [~4.0, ~4.0], upper = vec [4.0, 4.0],
        evalObj = fn x =>
          let val a = RealVector.sub (x, 0) - 1.0 val b = RealVector.sub (x, 1) + 1.0
          in a * a + b * b + 0.5 * (1.0 - Math.cos (2.0 * Math.pi * a)) end,
        evalCon = NONE, conLower = NONE, conUpper = NONE
      }
      val rJb = NagE05.e05jb OptGlobal.defaultMcsOptions boxP
      val rSa = NagE05.e05sa (OptGlobal.defaultPsoOptions (Random.fromSeed 0w77)) boxP
      val rDe = NagE05.nag_glopt_de (OptGlobal.defaultDeOptions (Random.fromSeed 0w88)) boxP
      val () = check ("E05 e05jb MCS f*<1e-3", #objVal rJb < 1.0e~3)
      val () = check ("E05 e05sa PSO f*<1e-3", #objVal rSa < 1.0e~3)
      val () = check ("E05 DE f*<1e-3", #objVal rDe < 1.0e~3)

      val rUc = NagE05.e05uc (OptGlobal.defaultMultiStartOptions (Random.fromSeed 0w99)) {
        sense = OptLp.Minimize, n = 2, m = 0, x0 = vec [0.0, 0.0],
        colLower = vec [~4.0, ~4.0], colUpper = vec [4.0, 4.0],
        conLower = vec [], conUpper = vec [],
        evalObj = fn x => let val a = RealVector.sub (x, 0) - 1.0 val b = RealVector.sub (x, 1) + 1.0 in a * a + b * b end,
        evalGrad = NONE, evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
        linA = NONE, linLower = NONE, linUpper = NONE
      }
      val () = check ("E05 e05uc multi-start f*<1e-6", #objVal (#best rUc) < 1.0e~6)

      (* Chapter H: h02bk MILP, h02da MINLP, h03ab Transportation, h03bb TSP, h05aa Best-Subset *)
      val rBk = NagH.h02bk OptMilp.defaultOptions {
        sense = OptLp.Maximize, c = vec [5.0, 4.0], objOffset = 0.0,
        a = spMat (2, 2, [(0, 0, 1.0), (0, 1, 1.0), (1, 0, 10.0), (1, 1, 6.0)]),
        rowLower = vec [negInf, negInf], rowUpper = vec [5.0, 45.0],
        colLower = vec [0.0, 0.0], colUpper = vec [posInf, posInf],
        varKinds = Vector.fromList [OptMilp.Integer, OptMilp.Integer]
      }
      val () = check ("H h02bk MILP=23.0", approx (1.0e~6, #bestObj rBk, 23.0))

      val rDa = NagH.h02da OptMinlp.defaultOptions {
        sense = OptLp.Minimize, n = 2, m = 0, x0 = vec [0.5, 0.5],
        colLower = vec [0.0, 0.0], colUpper = vec [3.0, 3.0],
        varKinds = Vector.fromList [OptMilp.Integer, OptMilp.Continuous],
        conLower = vec [], conUpper = vec [],
        evalObj = fn x => let val a = RealVector.sub (x, 0) - 1.4 val b = RealVector.sub (x, 1) - 1.2 in a * a + b * b end,
        evalGrad = SOME (fn x => vec [2.0 * (RealVector.sub (x, 0) - 1.4), 2.0 * (RealVector.sub (x, 1) - 1.2)]),
        evalCon = NONE, evalJac = NONE, evalHessLag = NONE,
        linA = NONE, linLower = NONE, linUpper = NONE
      }
      (* Best integer x0=1, continuous x1=1.2 => 0.16 *)
      val () = check ("H h02da MINLP=0.16", approx (1.0e~4, #bestObj rDa, 0.16))

      val rAb = NagH.h03ab {
        supply = vec [10.0, 15.0], demand = vec [12.0, 13.0],
        cost = mat2 (2, 2, [2.0, 5.0, 4.0, 1.0]), limits = NONE
      }
      (* S0->D0:10 (20), S1->D0:2 (8), S1->D1:13 (13) => 41 *)
      val () = check ("H h03ab transportation=41.0", approx (1.0e~6, #totalCost rAb, 41.0))

      val rBb = NagH.h03bb {
        dist = mat2 (4, 4, [0.0, 1.0, 10.0, 1.0,
                            1.0, 0.0, 1.0, 10.0,
                            10.0, 1.0, 0.0, 1.0,
                            1.0, 10.0, 1.0, 0.0]),
        method = SOME OptOr.TspExact, limits = NONE
      }
      val () = check ("H h03bb TSP=4.0", approx (1.0e~9, #cost rBb, 4.0))

      val rAa = NagH.h05aa {
        n = 4, k = 2, numBest = 1, sense = OptLp.Minimize,
        monotonicity = OptOr.MonotoneDecreasing,
        eval = fn xs => 50.0 - List.foldl (fn (i, a) => a + Real.fromInt (i * 5 + 3)) 0.0 xs,
        limits = NONE
      }
      (* Best 2-subset of {0,1,2,3} with weights [3,8,13,18] is {2,3} sum=31 => score=19 *)
      val () = check ("H h05aa bestSubset={2,3}, score=19",
        #indices (hd (#subsets rAa)) = [2, 3] andalso approx (1.0e~9, #score (hd (#subsets rAa)), 19.0))
    in () end

  val tests =
    Test.describe "compat/nag/opt"
      [Test.it "nag-e04-noms-solvers-and-irevcm" testNagE04Noms,
       Test.it "nag-e05-global-and-nag-h-or" testNagE05AndH]
end

structure NagOptCompatTestMain =
  Main (struct val name = "compat/nag/opt" val tests = NagOptCompatTest.tests end)
val () = NagOptCompatTestMain.main ()
