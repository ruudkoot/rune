(* libraries: test/unit random math/float tensor autograd *)
(* Black-box acceptance tests for higher-order AD: gradWithGraph (2nd/3rd order,
   WGAN-GP gradient penalty, PINN residual u'' + u), vjpWithGraph,
   customVjpHigherOrder, jacrev == jacfwd, hvp, hessian symmetry &
   GradCheck.checkSecondOrder, checkpoint forward/grad/hessian & Random.gen
   PRNG replay, and AutogradRepl formatting. *)
structure AutogradHigherOrderTests =
struct
  structure E = AutogradError
  structure A = Autograd
  structure TD = TensorDual
  structure GC = GradCheck
  structure AR = AutogradRepl
  structure T = Tensor
  structure D = TensorDtype

  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun vecApprox (eps, t1 : T.f64, t2 : T.f64) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (T.toList t1, T.toList t2)

  fun testGradWithGraphAndPhysics () =
    let
      (* 1. 2nd & 3rd order scalar derivatives: f(x) = x^4 + exp(0.5*x) *)
      fun fScalar (x : A.f64) : A.f64 =
        let
          val x2 = A.mul (x, x)
          val x4 = A.mul (x2, x2)
        in
          A.add (x4, A.exp (A.scale (0.5, x)))
        end
      val x0 = T.scalar D.f64 1.2
      val d1 = A.grad fScalar x0
      val d2 = A.grad (fn z => A.gradWithGraph fScalar z) x0
      val d3 = A.grad (fn z => A.gradWithGraph (fn w => A.gradWithGraph fScalar w) z) x0
      val r = 1.2
      val e1 = 4.0 * r * r * r + 0.5 * Math.exp (0.5 * r)
      val e2 = 12.0 * r * r + 0.25 * Math.exp (0.5 * r)
      val e3 = 24.0 * r + 0.125 * Math.exp (0.5 * r)

      (* 2. WGAN-GP style gradient penalty: (||grad_x D(w, x)||_2 - 1)^2 w.r.t. w *)
      val wInit = T.fromList D.f64 ([3, 2], [0.4, ~0.5, 0.7, ~0.3, 0.2, 0.6])
      val xPt = T.fromList D.f64 ([2, 3], [0.5, ~0.2, 0.8, ~0.4, 0.6, 0.1])
      fun wganGpLoss (vw : A.f64) : A.f64 =
        let
          fun critic (vx : A.f64) : A.f64 =
            let
              val h = A.tanh (A.matmul (vx, vw))
            in
              A.sum {axes = NONE, keepdims = false} (A.mul (h, h))
            end
          val gx = A.gradWithGraph critic (A.const xPt)
          val gNorm = A.sqrt (A.add (A.sum {axes = NONE, keepdims = false} (A.mul (gx, gx)),
                                     A.const (T.scalar D.f64 1.0e~8)))
          val diff = A.sub (gNorm, A.const (T.scalar D.f64 1.0))
        in
          A.mul (diff, diff)
        end
      val gpRes = GC.check GC.defaultOpts (fn [vw] => wganGpLoss vw | _ => raise Fail "arity") [wInit]

      (* 3. PINN residual loss: u(a, b; x) = a * x^3 + b * sin(x), R(x) = u''(x) + u(x) *)
      val abInit = T.fromList D.f64 ([2], [0.4, ~0.7])
      val xCol = T.scalar D.f64 0.8
      fun pinnLoss (vab : A.f64) : A.f64 =
        let
          val va = A.slice (vab, [T.Idx 0])
          val vb = A.slice (vab, [T.Idx 1])
          fun u (vx : A.f64) : A.f64 =
            let
              val vx3 = A.mul (vx, A.mul (vx, vx))
            in
              A.add (A.mul (va, vx3), A.mul (vb, A.sin vx))
            end
          val ux = u (A.const xCol)
          val uxx = A.gradWithGraph (fn z => A.gradWithGraph u z) (A.const xCol)
          val res = A.add (uxx, ux)
        in
          A.mul (res, res)
        end
      val pinnRes = GC.check GC.defaultOpts (fn [vab] => pinnLoss vab | _ => raise Fail "arity") [abInit]
    in
      check ("2nd & 3rd order scalar gradWithGraph",
        approx (1.0e~11, T.item d1, e1)
        andalso approx (1.0e~11, T.item d2, e2)
        andalso approx (1.0e~10, T.item d3, e3));
      check ("WGAN-GP gradient penalty GradCheck",
        #ok gpRes andalso #maxAbsErr gpRes < 1.0e~6);
      check ("PINN u'' + u residual GradCheck",
        #ok pinnRes andalso #maxAbsErr pinnRes < 1.0e~6)
    end

  fun testVjpWithGraphCustomAndJacrevEqJacfwd () =
    let
      (* vjpWithGraph inside 2nd-order differentiation *)
      val x = T.fromList D.f64 ([3], [0.5, ~0.3, 0.8])
      val w = T.fromList D.f64 ([3], [0.7, 0.2, ~0.6])
      val vjp2Res = GC.check GC.defaultOpts (fn [vx] =>
        let
          val (ys, pb) = A.vjpWithGraph (fn [z] =>
            [A.add (A.mul (z, z), A.sin z)] | _ => raise Fail "arity") [vx]
          val gVars = pb [A.const w]
          val g0 = hd gVars
        in
          A.sum {axes = NONE, keepdims = false} (A.add (hd ys, A.mul (g0, g0)))
        end | _ => raise Fail "arity") [x]

      (* customVjpHigherOrder & customVjpMultiHigherOrder 2nd order *)
      val cHoRes = GC.checkSecondOrder GC.defaultSecondOrderOpts (fn vx =>
        let
          val cube = A.customVjpHigherOrder {
            forward = (fn [px] =>
              (T.mul (px, T.mul (px, px)),
               fn g => [T.mul (T.mul (T.scalar D.f64 3.0, T.mul (px, px)), g)])
              | _ => raise Fail "arity"),
            forwardVar = SOME (fn [zx] =>
              (A.mul (zx, A.mul (zx, zx)),
               fn g => [A.mul (A.scale (3.0, A.mul (zx, zx)), g)])
              | _ => raise Fail "arity")
          } [vx]
        in
          A.sum {axes = NONE, keepdims = false} cube
        end) x

      (* jacrev == jacfwd on 2D -> 2D nonlinear map *)
      val mX = T.fromList D.f64 ([2, 3], [0.2, ~0.4, 0.6, ~0.1, 0.5, ~0.3])
      val mW = T.fromList D.f64 ([3, 2], [0.5, ~0.3, 0.4, 0.7, ~0.2, 0.6])
      val jRev = A.jacrev (fn z =>
        A.softmax {axis = 1} (A.tanh (A.matmul (z, A.const mW)))) mX
      val jFwd = TD.jacfwd (fn z =>
        TD.softmax {axis = 1} (TD.tanh (TD.matmul (z, TD.const mW)))) mX
    in
      check ("vjpWithGraph 2nd-order GradCheck",
        #ok vjp2Res andalso #maxAbsErr vjp2Res < 1.0e~6);
      check ("customVjpHigherOrder 2nd-order GradCheck",
        #ok cHoRes andalso #maxAbsErr cHoRes < 1.0e~4);
      check ("jacrev == jacfwd on 2D->2D map",
        T.shape jRev = [2, 2, 2, 3]
        andalso vecApprox (1.0e~12, jRev, jFwd))
    end

  fun testHvpHessianAndSecondOrderCheck () =
    let
      val x = T.fromList D.f64 ([3], [0.4, ~0.6, 0.7])
      val v = T.fromList D.f64 ([3], [1.2, ~0.5, 0.3])
      fun f (z : A.f64) : A.f64 =
        let
          val s = A.sum {axes = NONE, keepdims = false} (A.mul (z, z))
          val e = A.sum {axes = NONE, keepdims = false} (A.exp (A.scale (0.4, z)))
          val c = A.sum {axes = NONE, keepdims = false} (A.cos (A.scale (0.7, z)))
        in
          A.add (A.mul (s, s), A.add (e, c))
        end
      val hv = A.hvp f (x, v)
      val hess = A.hessian f x
      val hessT = T.transpose hess
      val hvFromHess = T.reshape (Blas.matmul (hess, T.reshape (v, [3, 1])), [3])
      val hvRevManual = A.grad (fn z =>
        A.sum {axes = NONE, keepdims = false} (A.mul (A.gradWithGraph f z, A.const v))) x
      val secRes = GC.checkSecondOrder GC.defaultSecondOrderOpts f x

      (* Broadcasted Autograd.add must not detach outer tape during 2nd-order AD *)
      val xBroad = T.fromList D.f64 ([2], [0.4, ~0.7])
      val mBroad = T.fromList D.f64 ([2, 2], [0.2, ~0.5, 0.9, 0.3])
      fun fBroad (vx : A.f64) : A.f64 =
        A.sum {axes = NONE, keepdims = false} (A.exp (A.add (vx, A.const mBroad)))
      val hBroad = A.hessian fBroad xBroad
      val gBroad2 = A.grad (fn vx =>
        A.sum {axes = NONE, keepdims = false} (A.gradWithGraph fBroad vx)) xBroad
      val broadSecRes = GC.checkSecondOrder GC.defaultSecondOrderOpts fBroad xBroad

      (* NormLp Real.posInf inside gradWithGraph *)
      val xInf = T.fromList D.f64 ([3], [0.4, ~1.5, 0.7])
      fun fInf (vx : A.f64) : A.f64 =
        A.mul (A.norm {kind = T.NormLp Real.posInf, axes = NONE, keepdims = false} vx,
               A.sum {axes = NONE, keepdims = false} (A.mul (vx, vx)))
      val gInf2 = A.grad (fn vx =>
        A.sum {axes = NONE, keepdims = false} (A.gradWithGraph fInf vx)) xInf
      val infSecRes = GC.checkSecondOrder GC.defaultSecondOrderOpts fInf xInf
    in
      check ("hvp == hessian @ v == manual reverse-over-reverse",
        T.shape hess = [3, 3]
        andalso vecApprox (1.0e~12, hv, hvFromHess)
        andalso vecApprox (1.0e~12, hv, hvRevManual));
      check ("hessian symmetry H = H^T",
        vecApprox (1.0e~12, hess, hessT));
      check ("GradCheck.checkSecondOrder",
        #ok secRes andalso #maxAbsErr secRes < 1.0e~4);
      check ("2nd-order hessian/gradWithGraph preserves outer tape through broadcasted Autograd.add",
        T.shape hBroad = [2, 2]
        andalso T.get (hBroad, [0, 0]) > 1.0
        andalso T.get (hBroad, [1, 1]) > 0.5
        andalso List.all Real.isFinite (T.toList gBroad2)
        andalso #ok broadSecRes andalso #maxAbsErr broadSecRes < 1.0e~4);
      check ("NormLp Real.posInf inside gradWithGraph & 2nd-order GradCheck",
        List.all Real.isFinite (T.toList gInf2)
        andalso #ok infSecRes andalso #maxAbsErr infSecRes < 1.0e~4)
    end

  fun testCheckpointAndPrngReplay () =
    let
      val x = T.fromList D.f64 ([2, 3], [0.3, ~0.5, 0.7, ~0.2, 0.6, 0.4])
      val w = T.fromList D.f64 ([3, 2], [0.5, ~0.4, 0.2, 0.8, ~0.3, 0.6])
      val g0 = Random.fromSeed 0wxCAFEBABE12345678

      (* Stochastic dropout-style layer consuming Random.gen inside checkpoint *)
      fun stochBlock ([vx, vw] : A.f64 list) (gen : Random.gen) : A.f64 list =
        let
          val (maskRaw, _) = T.randUniform {low = 0.0, high = 1.0} (A.shape vx) gen
          val mask = T.tabulate D.f64 (A.shape vx, fn idx =>
            if T.get (maskRaw, idx) > 0.4 then 1.25 else 0.0)
          val h = A.tanh (A.matmul (A.mul (vx, A.const mask), vw))
        in
          [A.sum {axes = NONE, keepdims = false} (A.mul (h, h))]
        end
        | stochBlock _ _ = raise Fail "arity"

      fun runPlain (vx, vw) =
        hd (stochBlock [vx, vw] g0)
      fun runCkpt (vx, vw) =
        hd (A.checkpoint stochBlock [vx, vw] g0)

      val (yPlain, gsPlain) = A.valueAndGradList (fn [vx, vw] => runPlain (vx, vw) | _ => raise Fail "arity") [x, w]
      val (yCkpt, gsCkpt) = A.valueAndGradList (fn [vx, vw] => runCkpt (vx, vw) | _ => raise Fail "arity") [x, w]

      (* 2nd-order hessian parity across checkpoint *)
      fun detBlock ([vx] : A.f64 list) (_ : Random.gen) : A.f64 list =
        let val s = A.sum {axes = NONE, keepdims = false} (A.mul (vx, vx))
        in [A.add (A.mul (s, s), A.sum {axes = NONE, keepdims = false} (A.exp (A.scale (0.3, vx))))] end
        | detBlock _ _ = raise Fail "arity"
      val xSmall = T.fromList D.f64 ([3], [0.4, ~0.2, 0.5])
      val hPlain = A.hessian (fn vx => hd (detBlock [vx] g0)) xSmall
      val hCkpt = A.hessian (fn vx => hd (A.checkpoint detBlock [vx] g0)) xSmall
    in
      check ("checkpoint forward & grad parity with bit-exact Random.gen PRNG replay",
        approx (1.0e~14, T.item yPlain, T.item yCkpt)
        andalso vecApprox (1.0e~14, List.nth (gsPlain, 0), List.nth (gsCkpt, 0))
        andalso vecApprox (1.0e~14, List.nth (gsPlain, 1), List.nth (gsCkpt, 1)));
      check ("checkpoint 2nd-order hessian parity",
        vecApprox (1.0e~12, hPlain, hCkpt))
    end

  fun prettyToString (p : Compiler.pretty) : string =
    case p of
      Compiler.PrettyString s => s
    | Compiler.PrettyLineBreak => "\n"
    | Compiler.PrettyBlock (_, _, _, xs) => String.concat (List.map prettyToString xs)
    | _ => ""

  fun contains (sub : string, s : string) : bool =
    let
      val m = String.size sub
      val n = String.size s
      fun loop i =
        if i + m > n then false
        else if String.substring (s, i, m) = sub then true
        else loop (i + 1)
    in
      loop 0
    end

  fun testAutogradReplFormatting () =
    let
      val () = AR.installPrinters ()
      val d = Dual.make (1.5, ~2.25)
      val h = Dual.hyperMake {primal = 1.0, d1 = 2.0, d2 = 3.0, d12 = 4.0}
      val x = T.fromList D.f64 ([2], [1.0, 2.0])
      val dx = T.fromList D.f64 ([2], [0.5, ~0.5])
      val td = TD.make (x, dx)
      val d0 = prettyToString (AR.prettyDual 0 () d)
      val d3 = prettyToString (AR.prettyDual 3 () d)
      val h0 = prettyToString (AR.prettyHyper 0 () h)
      val h3 = prettyToString (AR.prettyHyper 3 () h)
      val td0 = prettyToString (AR.prettyTensorDual 0 (fn _ => Compiler.PrettyString "") td)
      val td3 = prettyToString (AR.prettyTensorDual 3 (fn _ => Compiler.PrettyString "") td)
      val vConst = A.const x
      val vc3 = prettyToString (AR.prettyVar 3 (fn _ => Compiler.PrettyString "") vConst)
      val vt3 = A.withTape (fn t =>
        let val v = A.variable t x
        in prettyToString (AR.prettyVar 3 (fn _ => Compiler.PrettyString "") v) end)
      val v0 = prettyToString (AR.prettyVar 0 (fn _ => Compiler.PrettyString "") vConst)
      val origOpts = AR.getPrintOptions ()
      val () = AR.setPrintOptions {precision = 3, lineWidth = 60, tensorOptions = NONE}
      val dPrec3 = prettyToString (AR.prettyDual 3 () (Dual.make (1.23456, 2.34567)))
      val () = AR.setPrintOptions origOpts
    in
      check ("AutogradRepl depth=0 emits '...'",
        d0 = "..." andalso h0 = "..." andalso td0 = "..." andalso v0 = "...");
      check ("AutogradRepl depth=3 formats Dual/Hyper/TensorDual/Var",
        contains ("dual(primal=", d3) andalso contains ("tangent=", d3)
        andalso contains ("hyper(primal=", h3) andalso contains ("d12=", h3)
        andalso contains ("tensor_dual(", td3) andalso contains ("tangent=", td3)
        andalso contains ("var(tracked=false", vc3)
        andalso contains ("var(tracked=true", vt3));
      check ("AutogradRepl print_options round-trip",
        #precision (AR.getPrintOptions ()) = #precision AR.defaultOptions
        andalso contains ("1.23", dPrec3));
      Expect.raises ("AutogradError.Error catches AutogradError.fail",
        fn E.Error {code = E.InvalidArgument, ...} => true | _ => false,
        fn () => E.fail (E.InvalidArgument, "test"))
    end

  fun testAuditHigherOrderRegressions () =
    let
      (* 1. vjpWithGraph returning an outer-tape variable unchanged alongside inner output *)
      val x0 = T.fromList D.f64 ([2], [0.6, ~0.4])
      val w0 = T.fromList D.f64 ([2], [1.2, 0.8])
      val vjpOuterRes = GC.check GC.defaultOpts (fn [vx, vw] =>
        let
          val (ys, pb) = A.vjpWithGraph (fn [z] => [A.mul (z, z), vw] | _ => raise Fail "arity") [vx]
          val gVars = pb [A.const (T.onesLike x0), A.const (T.onesLike w0)]
          val gx = hd gVars
        in
          A.sum {axes = NONE, keepdims = false} (A.add (List.nth (ys, 1), A.mul (gx, gx)))
        end | _ => raise Fail "arity") [x0, w0]

      (* 2. 2nd-order pow(x, 0.0) at x = 0.0 must be 0.0 (no 0 * Inf = NaN) *)
      val d2Pow0 = A.grad (fn vx =>
        A.gradWithGraph (fn z => A.pow (z, A.const (T.scalar D.f64 0.0))) vx) (T.scalar D.f64 0.0)

      (* 3. 2nd-order repeated-label einsum ("ii->" and "ii->i") *)
      val mSq = T.fromList D.f64 ([2, 2], [0.5, ~0.3, 0.7, 1.2])
      fun trSqLoss (va : A.f64) : A.f64 =
        let val tr = A.einsum ("ii->", [va])
        in A.mul (tr, tr) end
      val hTrSq = A.hessian trSqLoss mSq
      val trSecRes = GC.checkSecondOrder GC.defaultSecondOrderOpts trSqLoss mSq
      fun diagCubeLoss (va : A.f64) : A.f64 =
        let val d = A.einsum ("ii->i", [va])
        in A.sum {axes = NONE, keepdims = false} (A.mul (d, A.mul (d, d))) end
      val diagSecRes = GC.checkSecondOrder GC.defaultSecondOrderOpts diagCubeLoss mSq

      (* 4. 3rd-order differentiation through Autograd.cast *)
      fun cubeCast (x : A.f64) : A.f64 =
        let val y = A.cast D.f64 x
        in A.mul (y, A.mul (y, y)) end
      val d3Cast = A.grad (fn z => A.gradWithGraph (fn w => A.gradWithGraph cubeCast w) z) (T.scalar D.f64 1.5)

      (* 5. Deep negative tail logNdtr at x = -50.0 (1st and 2nd order) *)
      val xDeep = T.scalar D.f64 (~50.0)
      val d1Ndtr = T.item (A.grad A.logNdtr xDeep)
      val d2Ndtr = T.item (A.grad (fn z => A.gradWithGraph A.logNdtr z) xDeep)
      val r50 = Math.sqrt (2.0 / Math.pi) / Special.erfcx (50.0 / Math.sqrt 2.0)
      val expD2Ndtr = ~(r50 * (~50.0 + r50))
    in
      check ("vjpWithGraph with outer-tape passthrough output GradCheck",
        #ok vjpOuterRes andalso #maxAbsErr vjpOuterRes < 1.0e~6);
      check ("2nd-order pow(x, 0) at x = 0 is finite 0.0",
        approx (1.0e~15, T.item d2Pow0, 0.0));
      check ("2nd-order repeated-label einsum ('ii->' and 'ii->i')",
        T.shape hTrSq = [2, 2, 2, 2]
        andalso approx (1.0e~12, T.get (hTrSq, [0, 0, 0, 0]), 2.0)
        andalso approx (1.0e~12, T.get (hTrSq, [0, 0, 1, 1]), 2.0)
        andalso approx (1.0e~12, T.get (hTrSq, [0, 1, 0, 1]), 0.0)
        andalso #ok trSecRes andalso #maxAbsErr trSecRes < 1.0e~4
        andalso #ok diagSecRes andalso #maxAbsErr diagSecRes < 1.0e~4);
      check ("3rd-order differentiation through Autograd.cast",
        approx (1.0e~11, T.item d3Cast, 6.0));
      check ("logNdtr deep tail x=-50 1st & 2nd order",
        approx (1.0e~10, d1Ndtr, r50)
        andalso approx (1.0e~10, d2Ndtr, expD2Ndtr))
    end

  val tests =
    Test.describe "autograd/higher-order"
      [Test.it "gradWithGraph-wgan-gp-and-pinn" testGradWithGraphAndPhysics,
       Test.it "vjpWithGraph-customVjpHO-and-jacrev-eq-jacfwd" testVjpWithGraphCustomAndJacrevEqJacfwd,
       Test.it "hvp-hessian-and-second-order-check" testHvpHessianAndSecondOrderCheck,
       Test.it "checkpoint-and-prng-replay" testCheckpointAndPrngReplay,
       Test.it "autograd-repl-formatting" testAutogradReplFormatting,
       Test.it "audit-higher-order-regressions" testAuditHigherOrderRegressions]
end

structure AutogradHigherOrderTestsMain =
  Main (struct val name = "autograd/higher-order" val tests = AutogradHigherOrderTests.tests end)
val () = AutogradHigherOrderTestsMain.main ()
