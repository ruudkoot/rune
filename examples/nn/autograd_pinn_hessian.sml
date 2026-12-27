(* Standalone Rune-only example:
   1. 1-D Boundary-Value PDE PINN (u'' + pi^2 * u = 0, u(0) = 0, u(1) = 0, u(0.5) = 1)
      using Autograd.gradWithGraph (exact 2nd spatial derivative on tape),
      Autograd.hvp (forward-over-reverse Hessian-vector product check),
      and NnOptim.lbfgsInit / lbfgsStep.
   2. Gaussian-Process Log-Marginal-Likelihood optimization over RBF kernel
      hyperparameters using GradLapack (cholesky, slogdet, solve) + L-BFGS. *)
structure AutogradPinnHessianExample =
struct
  structure T = Tensor
  structure D = TensorDtype
  structure A = Autograd
  structure GL = GradLapack
  structure PT = ParamTree
  structure Opt = NnOptim

  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("autograd_pinn_hessian failed: " ^ msg)

  fun fmt (digits : int) (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME digits)) (~x)
    else Real.fmt (StringCvt.FIX (SOME digits)) x

  datatype cli_mode = Help | Run

  fun parseArgs (args : string list) : cli_mode =
    case args of
      [] => Run
    | ["-h"] => Help
    | ["--help"] => Help
    | "--out" :: _ :: rest => parseArgs rest
    | arg :: rest =>
        if String.isPrefix "--out=" arg then parseArgs rest
        else raise Fail ("unknown argument: " ^ arg)

  (* ---- 1. PINN Solver for u'' + pi^2 u = 0, u(0) = 0, u(1) = 0, u(0.5) = 1 ---- *)

  fun pinnForward (vt : real PT.var_tree, vx : A.f64) : A.f64 =
    let
      val w1 = PT.lookupVar (vt, "w1") (* [8] *)
      val b1 = PT.lookupVar (vt, "b1") (* [8] *)
      val w2 = PT.lookupVar (vt, "w2") (* [8] *)
      val b2 = PT.lookupVar (vt, "b2") (* [] *)
      val h = A.tanh (A.add (A.mul (vx, w1), b1))
    in
      A.add (A.sum {axes = NONE, keepdims = false} (A.mul (h, w2)), b2)
    end

  fun pinnObjective (collocPts : real list) (vt : real PT.var_tree) : A.f64 =
    let
      val pi2 = Math.pi * Math.pi
      val pdeTerms =
        List.map (fn x =>
          let
            val xConst = A.const (T.scalar D.f64 x)
            fun u (z : A.f64) : A.f64 = pinnForward (vt, z)
            val ux = u xConst
            val uxx = A.gradWithGraph (fn z => A.gradWithGraph u z) xConst
            val r = A.add (uxx, A.scale (pi2, ux))
          in
            A.mul (r, r)
          end) collocPts
      val pdeLoss =
        A.scale (1.0 / Real.fromInt (List.length collocPts),
          List.foldl A.add (A.const (T.scalar D.f64 0.0)) pdeTerms)
      val u0 = pinnForward (vt, A.const (T.scalar D.f64 0.0))
      val u1 = pinnForward (vt, A.const (T.scalar D.f64 1.0))
      val uMid = pinnForward (vt, A.const (T.scalar D.f64 0.5))
      val dMid = A.sub (uMid, A.const (T.scalar D.f64 1.0))
      val bcLoss =
        A.scale (10.0,
          A.add (A.mul (u0, u0), A.add (A.mul (u1, u1), A.mul (dMid, dMid))))
    in
      A.add (pdeLoss, bcLoss)
    end

  fun runPinnAndHvp () : unit =
    let
      val _ = print "=== 1. PINN (u'' + pi^2 u = 0) via gradWithGraph + L-BFGS + HVP ===\n"
      val hDim = 8
      val g0 = Random.fromSeed 0wx20261222
      val (w1, g1) = NnInit.normal {mean = 0.0, std = 1.2} D.f64 [hDim] g0
      val b1 = NnInit.zeros D.f64 [hDim]
      val (w2, _) = NnInit.normal {mean = 0.0, std = 0.5} D.f64 [hDim] g1
      val b2 = T.scalar D.f64 0.0
      val params0 = PT.fromList [("w1", w1), ("b1", b1), ("w2", w2), ("b2", b2)]

      val collocPts = [0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9]
      val objFn = pinnObjective collocPts
      val (loss0, _) = PT.valueAndGradTree objFn params0
      val l0 = T.item loss0

      val st0 = Opt.lbfgsInit {historySize = 10, lr = 1.0, maxLineSearch = 20} params0
      fun loop (k, p, st, curL) =
        if k >= 60 then (p, curL)
        else
          let val (lT, p', st') = Opt.lbfgsStep (PT.valueAndGradTree objFn) (p, st)
          in loop (k + 1, p', st', T.item lT) end
      val (paramsFinal, lossFinal) = loop (0, params0, st0, l0)

      val evalGrid = [0.0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 1.0]
      val vtFinal = PT.constVarTree paramsFinal
      val maxErr =
        List.foldl (fn (x, acc) =>
          let
            val uPred = T.item (A.primal (pinnForward (vtFinal, A.const (T.scalar D.f64 x))))
            val uExact = Math.sin (Math.pi * x)
            val err = Real.abs (uPred - uExact)
          in
            if err > acc then err else acc
          end) 0.0 evalGrid

      val _ = print ("  PINN loss: " ^ fmt 6 l0 ^ " -> " ^ fmt 8 lossFinal
                     ^ ", max |u - sin(pi*x)| = " ^ fmt 6 maxErr ^ "\n")
      val () = need (lossFinal < 1.0e~3 andalso lossFinal < l0 * 1.0e~3,
                     "PINN L-BFGS did not converge")
      val () = need (maxErr < 5.0e~3, "PINN solution did not match sin(pi*x)")

      (* Verify forward-over-reverse Autograd.hvp on flattened PINN parameters *)
      fun flatPinnLoss (vFlat : A.f64) : A.f64 =
        let
          val vw1 = A.slice (vFlat, [T.Range {start = SOME 0, stop = SOME hDim, step = NONE}])
          val vb1 = A.slice (vFlat, [T.Range {start = SOME hDim, stop = SOME (2 * hDim), step = NONE}])
          val vw2 = A.slice (vFlat, [T.Range {start = SOME (2 * hDim), stop = SOME (3 * hDim), step = NONE}])
          val vb2 = A.slice (vFlat, [T.Idx (3 * hDim)])
          val pi2 = Math.pi * Math.pi
          fun u (z : A.f64) : A.f64 =
            A.add (A.sum {axes = NONE, keepdims = false}
                     (A.mul (A.tanh (A.add (A.mul (z, vw1), vb1)), vw2)), vb2)
          val xPt = A.const (T.scalar D.f64 0.35)
          val uxx = A.gradWithGraph (fn z => A.gradWithGraph u z) xPt
          val r = A.add (uxx, A.scale (pi2, u xPt))
        in
          A.mul (r, r)
        end

      val flatW = T.concat {axis = 0} [
        PT.lookup (paramsFinal, "w1"),
        PT.lookup (paramsFinal, "b1"),
        PT.lookup (paramsFinal, "w2"),
        T.reshape (PT.lookup (paramsFinal, "b2"), [1])
      ]
      val (vDir, _) = NnInit.normal {mean = 0.0, std = 0.25} D.f64 [3 * hDim + 1] (Random.fromSeed 0w99)
      val hvExact = A.hvp flatPinnLoss (flatW, vDir)
      val eps = 1.0e~6
      val gPlus = A.grad flatPinnLoss (T.add (flatW, T.mul (T.scalar D.f64 eps, vDir)))
      val gMinus = A.grad flatPinnLoss (T.sub (flatW, T.mul (T.scalar D.f64 eps, vDir)))
      val hvFd = T.mul (T.scalar D.f64 (0.5 / eps), T.sub (gPlus, gMinus))
      val hvpErr = T.item (T.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false}
                             (T.sub (hvExact, hvFd)))
      val _ = print ("  Autograd.hvp vs finite-diff grad residual = " ^ fmt 10 hvpErr ^ "\n")
    in
      need (hvpErr < 1.0e~5, "Autograd.hvp mismatch against finite differences")
    end

  (* ---- 2. Gaussian Process LML Optimization via GradLapack ---- *)

  fun runGpLml () : unit =
    let
      val _ = print "=== 2. GP Log-Marginal-Likelihood via GradLapack (cholesky + slogdet + solve) ===\n"
      val xs = [~1.5, ~1.0, ~0.5, 0.0, 0.5, 1.0, 1.5, 2.0]
      val n = List.length xs
      val noise = [0.04, ~0.05, 0.03, ~0.02, 0.05, ~0.04, 0.03, ~0.03]
      val ys = ListPair.map (fn (x, e) => Math.sin (1.3 * x) + 0.05 * x + e) (xs, noise)
      val yCol = T.fromList D.f64 ([n, 1], ys)

      val sqDist = T.tabulate D.f64 ([n, n], fn [i, j] =>
        let val d = List.nth (xs, i) - List.nth (xs, j)
        in d * d end
        | _ => 0.0)
      val eye = T.identity D.f64 n

      fun gpNll (vt : real PT.var_tree) : A.f64 =
        let
          val theta = PT.lookupVar (vt, "theta") (* [log_sf, log_ell, log_sn] *)
          val logSf = A.slice (theta, [T.Idx 0])
          val logEll = A.slice (theta, [T.Idx 1])
          val logSn = A.slice (theta, [T.Idx 2])
          val sf2 = A.exp (A.scale (2.0, logSf))
          val inv2Ell2 = A.scale (~0.5, A.exp (A.scale (~2.0, logEll)))
          val sn2 = A.add (A.exp (A.scale (2.0, logSn)), A.const (T.scalar D.f64 1.0e~5))
          val kMat =
            A.add (
              A.mul (sf2, A.exp (A.mul (inv2Ell2, A.const sqDist))),
              A.mul (sn2, A.const eye))
          (* Exercise cholesky, slogdet, and solve together *)
          val lChol = GL.cholesky {uplo = Lapack.Lower} kMat
          val {logabsdet, ...} = GL.slogdet kMat
          val alpha = GL.solve (kMat, A.const yCol)
          val quad = A.scale (0.5, A.sum {axes = NONE, keepdims = false} (A.mul (A.const yCol, alpha)))
          val cholDiag = A.sum {axes = NONE, keepdims = false} (A.mul (lChol, A.const eye))
          val logDetTerm = A.scale (0.5, logabsdet)
          val reg = A.scale (1.0e~3, A.sum {axes = NONE, keepdims = false} (A.mul (theta, theta)))
        in
          A.add (A.add (quad, logDetTerm), A.add (reg, A.scale (1.0e~12, cholDiag)))
        end

      val theta0 = T.fromList D.f64 ([3], [1.0, ~1.2, ~0.2])
      val gp0 = PT.fromList [("theta", theta0)]
      val (nll0, _) = PT.valueAndGradTree gpNll gp0
      val st0 = Opt.lbfgsInit {historySize = 6, lr = 0.5, maxLineSearch = 20} gp0
      fun loop (k, p, st, cur) =
        if k >= 45 then (p, cur)
        else
          let val (lT, p', st') = Opt.lbfgsStep (PT.valueAndGradTree gpNll) (p, st)
          in loop (k + 1, p', st', T.item lT) end
      val (gpFinal, nllFinal) = loop (0, gp0, st0, T.item nll0)
      val (_, gradFinal) = PT.valueAndGradTree gpNll gpFinal
      val gNorm = PT.globalNorm gradFinal
      val thList = T.toList (PT.lookup (gpFinal, "theta"))
      val _ = print ("  GP NLL: " ^ fmt 4 (T.item nll0) ^ " -> " ^ fmt 4 nllFinal
                     ^ ", |grad| = " ^ fmt 7 gNorm
                     ^ ", sf=" ^ fmt 3 (Math.exp (List.nth (thList, 0)))
                     ^ ", ell=" ^ fmt 3 (Math.exp (List.nth (thList, 1)))
                     ^ ", sn=" ^ fmt 4 (Math.exp (List.nth (thList, 2))) ^ "\n")
    in
      need (nllFinal < T.item nll0 - 1.0, "GP NLL did not decrease sufficiently");
      need (gNorm < 1.0e~3, "GP hyperparameters did not converge to stationary point")
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: autograd_pinn_hessian [--out DIR] [-h|--help]\n"
    | Run => (runPinnAndHvp (); runGpLml (); print "autograd_pinn_hessian OK!\n")
end
