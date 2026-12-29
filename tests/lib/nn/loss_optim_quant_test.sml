(* libraries: test/unit random pretty tensor autograd nn *)
(* Black-box GradCheck, convergence, quantization, data/training, and REPL
   acceptance tests for NnLoss (all 12+ losses incl. focal & log-space CTC),
   NnOptim (Muon Newton-Schulz, SGD/Adam/AdamW/RMSprop/Adagrad/Adadelta/Lion/
   L-BFGS, Optax combinators, ModelEma), NnSched (all 9 schedulers), NnQuant
   (PTQ MinMax/Percentile/Entropy & QAT STE), NnData, NnTrain, and NnRepl. *)
structure NnLossOptimQuantTests =
struct
  structure Loss = NnLoss
  structure Opt = NnOptim
  structure Sch = NnSched
  structure Q = NnQuant
  structure Data = NnData
  structure Tr = NnTrain
  structure NR = NnRepl
  structure E = NnError
  structure C = NnContext
  structure PT = ParamTree
  structure L = NnLayer
  structure A = Autograd
  structure GC = GradCheck
  structure T = Tensor
  structure D = TensorDtype

  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun vecApprox (eps, t1 : T.f64, t2 : T.f64) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (T.toList t1, T.toList t2)

  fun checkGrad64 (name : string, f : A.f64 list -> A.f64, xs : T.f64 list) : unit =
    let
      val res = GC.check GC.defaultOpts f xs
    in
      check (name ^ " GradCheck",
        #ok res andalso #maxAbsErr res <= 1.0e~7)
    end

  fun testAllLosses () =
    let
      val pred = T.fromList D.f64 ([2, 3], [0.4, ~0.7, 1.2, ~0.5, 0.8, ~1.1])
      val tgt = T.fromList D.f64 ([2, 3], [0.1, ~0.1, 0.5, 0.3, ~0.4, 0.2])
      val probs = T.fromList D.f64 ([2, 3], [0.2, 0.7, 0.4, 0.8, 0.3, 0.6])
      val bTgt = T.fromList D.f64 ([2, 3], [0.0, 1.0, 0.0, 1.0, 0.0, 1.0])
      val posW = T.fromList D.f64 ([3], [1.5, 0.8, 1.2])

      val logits = T.fromList D.f64 ([3, 4], [
        0.5, ~0.3, 1.1, ~0.7,
        ~0.4, 0.9, 0.2, 0.6,
        0.3, ~0.5, ~0.2, 1.3
      ])
      val clsTgt = T.fromList D.i64 ([3], List.map Int64.fromInt [2, 0, 3])
      val clsW = T.fromList D.f64 ([4], [1.0, 1.2, 0.8, 1.5])
      val qProbs = T.fromList D.f64 ([3, 4], [
        0.1, 0.2, 0.5, 0.2,
        0.4, 0.3, 0.2, 0.1,
        0.15, 0.25, 0.2, 0.4
      ])
      val qLogProbs = T.ln qProbs

      val x1 = T.fromList D.f64 ([2, 3], [0.6, ~0.4, 0.9, ~0.5, 0.7, 0.2])
      val x2 = T.fromList D.f64 ([2, 3], [0.3, 0.5, ~0.4, 0.8, ~0.2, 0.6])
      val cosTgt = T.fromList D.f64 ([2], [1.0, ~1.0])

      val anc = T.fromList D.f64 ([2, 3], [0.5, ~0.3, 0.8, ~0.2, 0.6, 0.4])
      val pos = T.fromList D.f64 ([2, 3], [0.6, ~0.2, 0.7, ~0.1, 0.5, 0.3])
      val neg = T.fromList D.f64 ([2, 3], [0.4, ~0.4, 0.6, 0.0, 0.4, 0.2])

      (* CTC: [T=5, B=2, C=4], blank=0, batch 0 has repeated labels [1, 1, 2] *)
      val ctcLogits = T.tabulate D.f64 ([5, 2, 4], fn [t, b, c] =>
        Real.fromInt ((t * 5 + b * 3 - c * 2) mod 7 - 3) * 0.2 | _ => 0.0)
      val ctcTgts = [Vector.fromList [1, 1, 2], Vector.fromList [2, 1]]
      val ctcInLens = Vector.fromList [5, 4]
      val ctcTgtLens = Vector.fromList [3, 2]

      (* CTC impossible lengths (T=2, target=[1,1,2] requires min length 4) with zeroInfinity=true *)
      val ctcBadIn = T.zeros D.f64 [2, 1, 4]
      val (ctcZeroVal, ctcZeroGrad) = A.valueAndGrad (fn vx =>
        Loss.ctc {blank = 0, zeroInfinity = true, reduction = Loss.Mean}
          {logProbs = A.logSoftmax {axis = 2} vx,
           targets = [Vector.fromList [1, 1, 2]],
           inputLengths = Vector.fromList [2],
           targetLengths = Vector.fromList [3]}) ctcBadIn
    in
      checkGrad64 ("Loss.mse/l1/smoothL1/huber",
        fn [vp] =>
          A.add (A.add (Loss.mse Loss.Mean (vp, A.const tgt),
                        Loss.l1 Loss.Mean (vp, A.const tgt)),
                 A.add (Loss.smoothL1 {beta = 0.5, reduction = Loss.Sum} (vp, A.const tgt),
                        Loss.huber {delta = 0.5, reduction = Loss.Mean} (vp, A.const tgt)))
         | _ => raise Fail "arity",
        [pred]);
      checkGrad64 ("Loss.bce & bceWithLogits",
        fn [vpr, vlg] =>
          A.add (Loss.bce Loss.Mean (vpr, A.const bTgt),
                 Loss.bceWithLogits {posWeight = SOME posW, reduction = Loss.Mean} (vlg, A.const bTgt))
         | _ => raise Fail "arity",
        [probs, pred]);
      checkGrad64 ("Loss.nll & crossEntropy",
        fn [vlg] =>
          let
            val lsm = A.logSoftmax {axis = 1} vlg
            val n1 = Loss.nll {ignoreIndex = SOME 0, weight = SOME clsW, reduction = Loss.Mean} (lsm, clsTgt)
            val ce = Loss.crossEntropy {labelSmoothing = 0.1, ignoreIndex = SOME 0,
                                        classWeights = SOME clsW, reduction = Loss.Mean} (vlg, clsTgt)
          in
            A.add (n1, ce)
          end
         | _ => raise Fail "arity",
        [logits]);
      checkGrad64 ("Loss.klDiv (logTarget=false and true)",
        fn [vlg] =>
          let
            val lsm = A.logSoftmax {axis = 1} vlg
          in
            A.add (Loss.klDiv {logTarget = false, reduction = Loss.Mean} (lsm, A.const qProbs),
                   Loss.klDiv {logTarget = true, reduction = Loss.Sum} (lsm, A.const qLogProbs))
          end
         | _ => raise Fail "arity",
        [logits]);
      checkGrad64 ("Loss.cosineEmbedding & tripletMargin",
        fn [vx1, vx2, va, vp, vn] =>
          A.add (Loss.cosineEmbedding {margin = 0.2, reduction = Loss.Mean}
                   {x1 = vx1, x2 = vx2, target = cosTgt},
                 Loss.tripletMargin {margin = 0.5, p = 2.0, eps = 1.0e~6, swap = true, reduction = Loss.Mean}
                   {anchor = va, positive = vp, negative = vn})
         | _ => raise Fail "arity",
        [x1, x2, anc, pos, neg]);
      checkGrad64 ("Loss.focal",
        fn [vlg] =>
          Loss.focal {alpha = SOME 0.25, gamma = 2.0, reduction = Loss.Mean} (vlg, clsTgt)
         | _ => raise Fail "arity",
        [logits]);
      checkGrad64 ("Loss.ctc (repeated labels, logSoftmax)",
        fn [vx] =>
          Loss.ctc {blank = 0, zeroInfinity = false, reduction = Loss.Mean}
            {logProbs = A.logSoftmax {axis = 2} vx,
             targets = ctcTgts, inputLengths = ctcInLens, targetLengths = ctcTgtLens}
         | _ => raise Fail "arity",
        [ctcLogits]);
      check ("Loss.ctc zeroInfinity=true on impossible lengths returns 0",
        approx (1.0e~12, T.item ctcZeroVal, 0.0)
        andalso vecApprox (1.0e~12, ctcZeroGrad, T.zeros D.f64 [2, 1, 4]));

      (* Hardening regressions for all losses:
         1) bceWithLogits extreme x=+/-100, +/-1000, +/-inf: zero cancellation & no 0*inf=NaN
         2) nll & crossEntropy (w/ labelSmoothing) all targets ignored -> 0.0 loss & 0.0 grad (no 0/0=NaN)
         3) crossEntropy classWeights=[0,2] + labelSmoothing>0 on uniform logits -> ln(2)
         4) klDiv logTarget=true at target=-inf & logTarget=false at target=0, input=-inf -> 0.0, no NaN
         5) focal gamma=0.5 at extreme logit=100 -> finite exact loss/grad (no 0^(-0.5)*0=NaN)
         6) ctc zeroInfinity=true propagates NaN instead of zeroing it
         7) cosineEmbedding invalid target raises InvalidArgument; tripletMargin eps=0 at a=p -> finite *)
      let
        val xBceExt = T.fromList D.f64 ([4], [100.0, ~100.0, 1000.0, ~1000.0])
        val yBceExt = T.fromList D.f64 ([4], [1.0, 0.0, 1.0, 0.0])
        val (lBceExt, gBceExt) = A.valueAndGrad (fn vx =>
          Loss.bceWithLogits {posWeight = NONE, reduction = Loss.Sum} (vx, A.const yBceExt)) xBceExt
        val lBce100 = T.item (A.primal (Loss.bceWithLogits {posWeight = NONE, reduction = Loss.NoReduction}
                        (A.const (T.fromList D.f64 ([1], [100.0])), A.const (T.fromList D.f64 ([1], [1.0])))))
        val (lBceInf, gBceInf) = A.valueAndGrad (fn vx =>
          Loss.bceWithLogits {posWeight = NONE, reduction = Loss.Sum}
            (vx, A.const (T.fromList D.f64 ([2], [1.0, 0.0]))))
            (T.fromList D.f64 ([2], [Real.posInf, Real.negInf]))

        val allIgn = T.fromList D.i64 ([3], List.map Int64.fromInt [~100, ~100, ~100])
        val (lNllIgn, gNllIgn) = A.valueAndGrad (fn vx =>
          Loss.nll {ignoreIndex = SOME ~100, weight = NONE, reduction = Loss.Mean}
            (A.logSoftmax {axis = 1} vx, allIgn)) logits
        val (lCeIgn, gCeIgn) = A.valueAndGrad (fn vx =>
          Loss.crossEntropy {labelSmoothing = 0.1, ignoreIndex = SOME ~100,
                             classWeights = SOME clsW, reduction = Loss.Mean} (vx, allIgn)) logits
        val lCeUnif = T.item (A.primal (Loss.crossEntropy {
          labelSmoothing = 0.2, ignoreIndex = NONE,
          classWeights = SOME (T.fromList D.f64 ([2], [0.0, 2.0])),
          reduction = Loss.Mean
        } (A.const (T.zeros D.f64 [1, 2]), T.fromList D.i64 ([1], [Int64.fromInt 0]))))

        val (lKlLog, gKlLog) = A.valueAndGrad (fn vx =>
          Loss.klDiv {logTarget = true, reduction = Loss.Sum}
            (vx, A.const (T.fromList D.f64 ([2], [Real.negInf, ~1.0]))))
            (T.fromList D.f64 ([2], [~2.0, ~0.5]))
        val (lKlLin, gKlLin) = A.valueAndGrad (fn vx =>
          Loss.klDiv {logTarget = false, reduction = Loss.Sum}
            (A.const (T.fromList D.f64 ([2], [Real.negInf, ~0.5])), vx))
            (T.fromList D.f64 ([2], [0.0, 1.0]))

        val xFocExt = T.fromList D.f64 ([2, 2], [100.0, 0.0, ~100.0, 0.0])
        val tFocExt = T.fromList D.i64 ([2], List.map Int64.fromInt [0, 0])
        val (lFocHalf, gFocHalf) = A.valueAndGrad (fn vx =>
          Loss.focal {alpha = SOME 0.5, gamma = 0.5, reduction = Loss.Mean} (vx, tFocExt)) xFocExt

        val ctcNanIn = T.fromList D.f64 ([2, 1, 3], [0.0 / 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
        val (ctcNanVal, ctcNanGrad) = A.valueAndGrad (fn vx =>
          Loss.ctc {blank = 0, zeroInfinity = true, reduction = Loss.Mean}
            {logProbs = vx, targets = [Vector.fromList [1]],
             inputLengths = Vector.fromList [2], targetLengths = Vector.fromList [1]}) ctcNanIn

        val aSame = T.fromList D.f64 ([1, 3], [1.0, 2.0, 3.0])
        val nDiff = T.fromList D.f64 ([1, 3], [1.5, 2.0, 3.0])
        val gTrip0 = A.grad (fn vx =>
          Loss.tripletMargin {margin = 1.0, p = 2.0, eps = 0.0, swap = false, reduction = Loss.Mean}
            {anchor = vx, positive = A.const aSame, negative = A.const nDiff}) aSame
      in
        check ("bceWithLogits extreme precision (no cancellation) & +/-inf stability",
          Real.isFinite (T.item lBceExt) andalso List.all Real.isFinite (T.toList gBceExt)
          andalso lBce100 > 3.0e~44 andalso lBce100 < 4.5e~44
          andalso approx (1.0e~12, T.item lBceInf, 0.0)
          andalso vecApprox (1.0e~12, gBceInf, T.zeros D.f64 [2]));
        check ("nll & crossEntropy all-ignored -> 0 & weighted smoothed uniform -> ln 2",
          approx (1.0e~12, T.item lNllIgn, 0.0)
          andalso vecApprox (1.0e~12, gNllIgn, T.zeros D.f64 [3, 4])
          andalso approx (1.0e~12, T.item lCeIgn, 0.0)
          andalso vecApprox (1.0e~12, gCeIgn, T.zeros D.f64 [3, 4])
          andalso approx (1.0e~12, lCeUnif, Math.ln 2.0));
        check ("klDiv logTarget=true (-inf) & logTarget=false (0 * -inf) avoid NaN",
          Real.isFinite (T.item lKlLog) andalso List.all Real.isFinite (T.toList gKlLog)
          andalso approx (1.0e~12, T.get (gKlLog, [0]), 0.0)
          andalso Real.isFinite (T.item lKlLin) andalso List.all Real.isFinite (T.toList gKlLin)
          andalso approx (1.0e~12, T.get (gKlLin, [0]), 0.0));
        check ("focal gamma=0.5 at extreme confident logit=100 has finite loss & grad",
          Real.isFinite (T.item lFocHalf) andalso List.all Real.isFinite (T.toList gFocHalf));
        checkGrad64 ("Loss.focal gamma=0.5",
          fn [vlg] => Loss.focal {alpha = SOME 0.5, gamma = 0.5, reduction = Loss.Mean} (vlg, clsTgt)
           | _ => raise Fail "arity",
          [logits]);
        check ("ctc zeroInfinity=true propagates NaN in loss and grad",
          Real.isNan (T.item ctcNanVal) andalso Real.isNan (T.get (ctcNanGrad, [0, 0, 0])));
        check ("tripletMargin eps=0 at anchor=positive has finite gradient",
          List.all Real.isFinite (T.toList gTrip0));
        Expect.raises ("cosineEmbedding invalid target raises InvalidArgument",
          fn E.NnError {code = E.InvalidArgument, ...} => true | _ => false,
          fn () => ignore (Loss.cosineEmbedding {margin = 0.0, reduction = Loss.Mean}
                             {x1 = A.const x1, x2 = A.const x2, target = T.fromList D.f64 ([2], [0.5, 1.0])}))
      end
    end

  fun testOptimizersAndSchedulers () =
    let
      (* 1. Newton-Schulz orthogonalization *)
      val g0 = Random.fromSeed 0wx51525354
      val (nsIn, g1) = T.randUniform {low = ~1.0, high = 1.0} [4, 3] g0
      val initNsErr = T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false}
                                (T.sub (Blas.matmul (T.transpose nsIn, nsIn), T.identity D.f64 3)))
      val nsOut = Opt.newtonSchulz5 5 nsIn
      val ntn = Blas.matmul (T.transpose nsOut, nsOut)
      val nsErr = T.item (T.norm {kind = T.NormFrobenius, axes = NONE, keepdims = false}
                            (T.sub (ntn, T.identity D.f64 3)))

      (* 2. Quadratic bowl convergence for all Optax transforms *)
      val wStar = T.fromList D.f64 ([3, 2], [1.0, ~0.5, 0.8, ~1.2, 0.4, 0.9])
      val bStar = T.fromList D.f64 ([2], [~0.6, 0.7])
      val p0 = PT.fromList [
        ("weight", T.zeros D.f64 [3, 2]),
        ("bias", T.zeros D.f64 [2])
      ]
      fun bowlVg pt =
        PT.valueAndGradTree (fn vt =>
          let
            val dw = A.sub (PT.lookupVar (vt, "weight"), A.const wStar)
            val db = A.sub (PT.lookupVar (vt, "bias"), A.const bStar)
          in
            A.scale (0.5, A.add (A.sum {axes = NONE, keepdims = false} (A.mul (dw, dw)),
                                 A.sum {axes = NONE, keepdims = false} (A.mul (db, db))))
          end) pt
      val initLoss = T.item (#1 (bowlVg p0))

      fun runOptim (name, tx, steps) =
        let
          fun loop (k, p, st) =
            if k >= steps then (p, st)
            else
              let
                val (_, gs) = bowlVg p
                val (p', st') = Opt.step tx (gs, p, st)
              in
                loop (k + 1, p', st')
              end
          val (pf, _) = loop (0, p0, Opt.init tx p0)
          val finLoss = T.item (#1 (bowlVg pf))
        in
          check ("Optim." ^ name ^ " converges on quadratic bowl",
            finLoss < initLoss * 0.25)
        end

      val optimCases = [
        ("sgd", Opt.sgd {lr = 0.2, momentum = 0.8, dampening = 0.0, nesterov = true, weightDecay = 0.0}, 25),
        ("adam", Opt.adam {lr = 0.1, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 0.0}, 25),
        ("adamW", Opt.adamW {lr = 0.1, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 0.01}, 25),
        ("rmsprop", Opt.rmsprop {lr = 0.08, alpha = 0.9, eps = 1.0e~8, momentum = 0.5, weightDecay = 0.0, centered = true}, 25),
        ("adagrad", Opt.adagrad {lr = 0.25, lrDecay = 0.0, weightDecay = 0.0, eps = 1.0e~8, initialAccum = 0.0}, 25),
        ("adadelta", Opt.adadelta {lr = 1.0, rho = 0.9, eps = 1.0e~3, weightDecay = 0.0}, 80),
        ("lion", Opt.lion {lr = 0.05, beta1 = 0.9, beta2 = 0.99, weightDecay = 0.0}, 30),
        ("muon", Opt.muon {lr = 0.15, momentum = 0.8, nesterov = true, nsSteps = 5, weightDecay = 0.0}, 25),
        ("chain+clip+sched",
          Opt.chain [
            Opt.zeroNans,
            Opt.clipByGlobalNorm 5.0,
            Opt.clipByValue {min = ~2.0, max = 2.0},
            Opt.addDecayedWeights 0.001,
            Opt.adam {lr = 0.1, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 0.0},
            Opt.scaleBySchedule (Sch.cosineAnnealing {tMax = 30, baseLr = 1.0, etaMin = 0.2})
          ], 25),
        ("multiTransform",
          Opt.multiTransform (fn k => if k = "weight" then "w" else "b")
            [("w", Opt.muon {lr = 0.15, momentum = 0.8, nesterov = true, nsSteps = 5, weightDecay = 0.0}),
             ("b", Opt.adamW {lr = 0.1, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 0.0})], 25)
      ]
      val () = List.app runOptim optimCases

      (* gradAccum & ModelEma & L-BFGS *)
      val gaTx = Opt.gradAccum {everySteps = 2, inner = Opt.sgd {lr = 0.5, momentum = 0.0, dampening = 0.0, nesterov = false, weightDecay = 0.0}}
      val (_, gs0) = bowlVg p0
      val stGa0 = Opt.init gaTx p0
      val (pGa1, stGa1) = Opt.step gaTx (gs0, p0, stGa0)
      val (pGa2, _) = Opt.step gaTx (gs0, pGa1, stGa1)

      val ema0 = Opt.emaInit {decay = 0.9} p0
      val ema1 = Opt.emaUpdate (PT.insert (p0, "bias", T.ones D.f64 [2])) ema0

      fun quarticVg pt =
        PT.valueAndGradTree (fn vt =>
          let
            val dw = A.sub (PT.lookupVar (vt, "weight"), A.const wStar)
            val db = A.sub (PT.lookupVar (vt, "bias"), A.const bStar)
            val q = A.add (A.sum {axes = NONE, keepdims = false} (A.mul (dw, dw)),
                           A.sum {axes = NONE, keepdims = false} (A.mul (db, db)))
          in
            A.add (A.scale (0.5, q), A.scale (0.2, A.mul (q, q)))
          end) pt
      val lbInit = T.item (#1 (quarticVg p0))
      val lb0 = Opt.lbfgsInit {historySize = 5, lr = 1.0, maxLineSearch = 10} p0
      val (lbL1, lbP1, lb1) = Opt.lbfgsStep quarticVg (p0, lb0)
      val (lbL2, _, _) = Opt.lbfgsStep quarticVg (lbP1, lb1)

      (* All 9 schedulers *)
      val sc1 = Sch.constant 0.1 5
      val sc2 = Sch.linearWarmup {warmupSteps = 10, baseLr = 0.0, endLr = 1.0} 5
      val sc3 = Sch.stepLr {stepSize = 4, gamma = 0.5, baseLr = 1.0} 8
      val sc4 = Sch.multiStepLr {milestones = [3, 7], gamma = 0.1, baseLr = 1.0} 7
      val sc5 = Sch.exponentialLr {gamma = 0.5, baseLr = 1.0} 3
      val sc6 = Sch.cosineAnnealing {tMax = 10, baseLr = 1.0, etaMin = 0.0} 10
      val sc7 = Sch.cosineWarmup {warmupSteps = 4, totalSteps = 14, baseLr = 1.0, minLr = 0.1} 4
      val ocSched = Sch.oneCycle {maxLr = 1.0, totalSteps = 10, pctStart = 0.3, divFactor = 10.0, finalDivFactor = 100.0}
      val ocVals = List.tabulate (11, ocSched)
      val sc8 = List.nth (ocVals, 3)
      val pl0 = Sch.plateauInit {mode = Sch.PlateauMin, factor = 0.5, patience = 1, threshold = 0.01, minLr = 1.0e~4, initLr = 1.0}
      val pl1 = Sch.plateauStep 1.0 pl0
      val pl2 = Sch.plateauStep 1.0 pl1
      val pl3 = Sch.plateauStep 1.0 pl2
      val _ = g1

      (* clipByGlobalNorm small maxNorm exactness; rmsprop/lion NaN propagation *)
      val clipSmall = Opt.clipByGlobalNorm 1.0e~12
      val tinyGrads = PT.singleton ("w", T.fromList D.f64 ([2], [2.0e~12, 0.0]))
      val (clippedTiny, _) = Opt.update clipSmall (tinyGrads, tinyGrads, Opt.init clipSmall tinyGrads)
      val nanTree = PT.singleton ("w", T.fromList D.f64 ([1], [0.0 / 0.0]))
      val rmsCentered = Opt.rmsprop {lr = 0.1, alpha = 0.9, eps = 1.0e~8, momentum = 0.0, weightDecay = 0.0, centered = true}
      val (rmsNanU, _) = Opt.update rmsCentered (nanTree, PT.singleton ("w", T.zeros D.f64 [1]), Opt.init rmsCentered nanTree)
      val lionOpt = Opt.lion {lr = 0.1, beta1 = 0.9, beta2 = 0.99, weightDecay = 0.0}
      val (lionNanU, _) = Opt.update lionOpt (nanTree, PT.singleton ("w", T.zeros D.f64 [1]), Opt.init lionOpt nanTree)
    in
      check ("Optim.newtonSchulz5 improves near-orthogonality",
        nsErr < 0.6 andalso nsErr < initNsErr);
      check ("Optim.gradAccum holds step 1 & applies on step 2",
        vecApprox (1.0e~14, PT.lookup (pGa1, "bias"), T.zeros D.f64 [2])
        andalso not (vecApprox (1.0e~6, PT.lookup (pGa2, "bias"), T.zeros D.f64 [2])));
      check ("Optim.ModelEma shadow update (warmup decay 2/11)",
        vecApprox (1.0e~11, PT.lookup (Opt.emaParams ema1, "bias"), T.full D.f64 ([2], 9.0 / 11.0)));
      check ("Optim.L-BFGS reduces non-quadratic loss",
        T.item lbL2 < T.item lbL1 andalso T.item lbL1 < lbInit);
      check ("Optim.clipByGlobalNorm exact at 1e-12 & rmsprop/lion propagate NaN",
        approx (1.0e~24, PT.globalNorm clippedTiny, 1.0e~12)
        andalso Real.isNan (T.item (PT.lookup (rmsNanU, "w")))
        andalso Real.isNan (T.item (PT.lookup (lionNanU, "w"))));
      check ("Sched all 9 schedulers & oneCycle full rise-and-decay monotonicity",
        approx (1.0e~12, sc1, 0.1)
        andalso approx (1.0e~12, sc2, 0.5)
        andalso approx (1.0e~12, sc3, 0.25)
        andalso approx (1.0e~12, sc4, 0.01)
        andalso approx (1.0e~12, sc5, 0.125)
        andalso approx (1.0e~12, sc6, 0.0)
        andalso approx (1.0e~12, sc7, 1.0)
        andalso approx (1.0e~12, List.nth (ocVals, 0), 0.1)
        andalso approx (1.0e~12, sc8, 1.0)
        andalso List.nth (ocVals, 4) > 0.9 andalso List.nth (ocVals, 4) < 1.0
        andalso List.nth (ocVals, 6) < List.nth (ocVals, 4)
        andalso approx (1.0e~12, List.nth (ocVals, 10), 0.001)
        andalso approx (1.0e~12, Sch.plateauLr pl1, 1.0)
        andalso approx (1.0e~12, Sch.plateauLr pl3, 0.5));
      Expect.raises ("Optim.multiTransform duplicate label raises InvalidArgument",
        fn E.NnError {code = E.InvalidArgument, ...} => true | _ => false,
        fn () => ignore (Opt.multiTransform (fn _ => "a") [("a", Opt.identity), ("a", Opt.identity)]))
    end

  fun testQuantDataTrainAndRepl () =
    let
      (* 1. Quantization PTQ & QAT STE *)
      val w = T.fromList D.f64 ([4, 4], [
        0.5, ~1.2, 0.8, ~0.3,
        1.5, ~0.7, 0.2, 1.1,
        ~1.4, 0.9, ~0.4, 0.6,
        0.3, ~0.8, 1.3, ~1.0
      ])
      val qpMm = Q.calibrateMinMax {qdtype = Q.QInt8, symmetric = true, scheme = Q.PerTensor} w
      val qpPct = Q.calibratePercentile {qdtype = Q.QUInt8, symmetric = false, scheme = Q.PerChannel 0, percentile = 99.0} w
      val qpEnt = Q.calibrateEntropy {qdtype = Q.QInt4, symmetric = true, scheme = Q.PerGroup {axis = 1, groupSize = 2}, numBins = 64} w
      val qtMm = Q.quantize qpMm w
      val dqMm = Q.dequantize D.f64 qtMm
      val maxQErr = T.item (T.max {axes = NONE, keepdims = false} (T.abs (T.sub (w, dqMm))))
      val qpZero : Q.qparams = {
        qdtype = Q.QInt8,
        symmetric = true,
        scheme = Q.PerTensor,
        scale = T.zeros D.f64 (T.shape (#scale qpMm)),
        zeroPoint = #zeroPoint qpMm
      }
      fun isInvalidArg (E.NnError {code = E.InvalidArgument, ...}) = true
        | isInvalidArg _ = false

      (* STE gradient: 1.0 inside [-qrange, +qrange] and 0.0 outside *)
      val xSte = T.fromList D.f64 ([4], [0.25, ~0.6, 5.0, ~5.0])
      val gSte = A.grad (fn vx =>
        A.sum {axes = NONE, keepdims = false} (Q.fakeQuantize qpMm vx)) xSte

      val linPt = PT.fromList [("weight", w), ("bias", T.fromList D.f64 ([4], [0.1, ~0.2, 0.3, ~0.1]))]
      val qLayer = Q.quantizeLinearLayer {qdtype = Q.QInt8, symmetric = true, perChannel = true} linPt
      val xLin = T.fromList D.f64 ([2, 4], [0.5, ~0.3, 0.8, 0.2, ~0.4, 0.9, ~0.1, 0.6])
      val yQ = Q.linearQuantizedForward qLayer xLin
      val yF = T.add (Blas.matmul (xLin, T.transpose w), PT.lookup (linPt, "bias"))
      val qLinErr = T.item (T.max {axes = NONE, keepdims = false} (T.abs (T.sub (yQ, yF))))

      (* 2. NnData Dataset & deterministic DataLoader *)
      val ds0 = Data.Dataset.fromList [0, 1, 2, 3, 4]
      val dsMap = Data.Dataset.map (fn i =>
        (T.fromList D.f64 ([2], [Real.fromInt i, 1.0]),
         T.fromList D.f64 ([1], [Real.fromInt (2 * i + 1)]))) ds0
      val dsTake = Data.Dataset.take (4, dsMap)
      val loader = Data.DataLoader.make {
        dataset = dsTake, batchSize = 2, shuffle = true, dropLast = true,
        collate = Data.DataLoader.collateTensorPairs
      }
      val g0 = Random.fromSeed 0wx778899AA
      val (bList1, g1) = Data.DataLoader.toList g0 loader
      val (bList2, _) = Data.DataLoader.toList g0 loader
      val (bListNext, _) = Data.DataLoader.toList g1 loader

      (* 3. NnTrain: trainStep, trainStepAmp, evalLoop, fit *)
      val linMod = L.linear {inFeatures = 2, outFeatures = 1, bias = false}
      val (pTrain0, (), g2) = #init linMod D.f64 g0
      val optim = Opt.adam {lr = 0.2, beta1 = 0.9, beta2 = 0.999, eps = 1.0e~8, weightDecay = 0.0}
      val optSt0 = Opt.init optim pTrain0
      fun batchLoss (vt, ctx, (bx, by)) =
        let
          val (yp, (), ctx') = #apply linMod (vt, (), ctx, A.const bx)
        in
          (Loss.mse Loss.Mean (yp, A.const by), ctx')
        end
      val ckptDir = "/tmp/nn_fit_ckpt_test"
      fun rmRf d = ignore (OS.Process.system ("rm -rf '" ^ d ^ "'"))
      val () = rmRf ckptDir
      val fitRes = Tr.fit {
        epochs = 3,
        optimizer = optim,
        lossFn = batchLoss,
        valLossFn = SOME (fn (pt, ctx, b) =>
          let val (lv, ctx') = batchLoss (PT.constVarTree pt, ctx, b)
          in (T.item (A.primal lv), ctx') end),
        emaDecay = SOME 0.9,
        patience = NONE,
        checkpointDir = SOME ckptDir,
        onEpochEnd = NONE
      } {
        params = pTrain0,
        ctx = C.train g2,
        trainLoader = loader,
        valLoader = SOME loader
      }
      val () = rmRf ckptDir

      (* AMP trainStepAmp *)
      val scAmp = C.makeScaler {initScale = 16.0, growthFactor = 2.0, backoffFactor = 0.5, growthInterval = 2}
      val ctxAmp = C.withAmp (SOME C.AmpF16) (SOME scAmp) (C.train g2)
      val (bx0, by0) = hd bList1
      val ampLin = L.linear {inFeatures = 2, outFeatures = 1, bias = false}
      val ampRes = Tr.trainStepAmp {optimizer = optim, computeDtype = D.f16} (fn vt =>
        let val (yp, (), _) = #apply ampLin (vt, (), ctxAmp, A.const (T.cast D.f16 bx0))
        in Loss.mse Loss.Mean (yp, A.const (T.cast D.f16 by0)) end)
        (pTrain0, optSt0, ctxAmp)

      (* 4. NnRepl *)
      val savedReplOpts = NR.getPrintOptions ()
      val () = NR.setPrintOptions {precision = 4, lineWidth = 72}
      val () = NR.installPrinters ()
      fun pStr p =
        case p of
          Compiler.PrettyString s => s
        | Compiler.PrettyLineBreak => "\n"
        | Compiler.PrettyBlock (_, _, _, xs) => String.concat (List.map pStr xs)
        | _ => ""
      val errInfo = {code = E.ShapeMismatch, opName = "test", message = "bad"}
      val sErr0 = pStr (NR.prettyError 0 () errInfo)
      val sErr3 = pStr (NR.prettyError 3 () errInfo)
      val sPt0 = pStr (NR.prettyParamTree 0 (fn _ => Compiler.PrettyString "") pTrain0)
      val sPt3 = pStr (NR.prettyParamTree 3 (fn _ => Compiler.PrettyString "") pTrain0)
      val sCtx3 = pStr (NR.prettyContext 3 () ctxAmp)
      val sQp3 = pStr (NR.prettyQParams 3 () qpMm)
      val optsOk =
        #precision (NR.getPrintOptions ()) = 4
        andalso #lineWidth (NR.getPrintOptions ()) = 72
      val () = NR.setPrintOptions savedReplOpts
    in
      check ("Quant PTQ & QAT STE gradient",
        T.shape dqMm = [4, 4] andalso maxQErr < 0.02
        andalso T.shape (#scale qpPct) = [4]
        andalso T.shape (#scale qpEnt) = [4, 2]
        andalso vecApprox (1.0e~12, gSte, T.fromList D.f64 ([4], [1.0, 1.0, 0.0, 0.0]))
        andalso qLinErr < 0.05);
      Expect.raises ("NnQuant.quantize scale=0.0 raises InvalidArgument", isInvalidArg,
        fn () => ignore (Q.quantize qpZero w));
      Expect.raises ("NnQuant.fakeQuantize scale=0.0 raises InvalidArgument", isInvalidArg,
        fn () => ignore (Q.fakeQuantize qpZero (A.const w)));
      (* Quantization extreme outlier clamping, constant zero tensor, percentile<50, NaN rejection *)
      let
        val qpConstZero = Q.calibrateMinMax {qdtype = Q.QInt8, symmetric = true, scheme = Q.PerTensor} (T.zeros D.f64 [4])
        val xOutlier = T.fromList D.f64 ([4], [1.0e20, ~1.0e20, Real.posInf, Real.negInf])
        val qtOutlier = Q.quantize qpConstZero xOutlier
        val fqOutlier = A.primal (Q.fakeQuantize qpConstZero (A.const xOutlier))
        val (yFqNan, gFqNan) = A.valueAndGrad (fn vx =>
          A.sum {axes = NONE, keepdims = false} (Q.fakeQuantize qpMm vx))
          (T.fromList D.f64 ([2], [0.0 / 0.0, 0.25]))
        val qpPct25 = Q.calibratePercentile {qdtype = Q.QUInt8, symmetric = false, scheme = Q.PerTensor, percentile = 25.0} w
        fun isNumErr (E.NnError {code = E.NumericalError, ...}) = true | isNumErr _ = false
      in
        check ("NnQuant clamps 1e20/+/-inf without Overflow, propagates NaN, handles percentile<50",
          T.toList (#data qtOutlier) = List.map Int64.fromInt [127, ~127, 127, ~127]
          andalso List.all Real.isFinite (T.toList fqOutlier)
          andalso Real.isNan (T.item yFqNan)
          andalso Real.isNan (T.get (gFqNan, [0]))
          andalso approx (1.0e~12, T.get (gFqNan, [1]), 1.0)
          andalso T.item (#scale qpPct25) > 0.0);
        Expect.raises ("NnQuant.calibratePercentile rejects NaN with NumericalError", isNumErr,
          fn () => ignore (Q.calibratePercentile {qdtype = Q.QInt8, symmetric = true, scheme = Q.PerTensor, percentile = 99.0}
                             (T.fromList D.f64 ([2], [0.0 / 0.0, 1.0]))));
        Expect.raises ("NnQuant.calibrateEntropy rejects Inf with NumericalError", isNumErr,
          fn () => ignore (Q.calibrateEntropy {qdtype = Q.QInt8, symmetric = true, scheme = Q.PerTensor, numBins = 32}
                             (T.fromList D.f64 ([2], [Real.posInf, 1.0]))))
      end;
      check ("DataLoader deterministic shuffling",
        Data.DataLoader.numBatches loader = 2
        andalso List.length bList1 = 2
        andalso vecApprox (1.0e~14, #1 (List.nth (bList1, 0)), #1 (List.nth (bList2, 0)))
        andalso not (vecApprox (1.0e~14, #1 (List.nth (bList1, 0)), #1 (List.nth (bListNext, 0)))));
      check ("Train fit & trainStepAmp",
        List.length (#history fitRes) = 3
        andalso #trainLoss (List.nth (#history fitRes, 2)) < #trainLoss (List.nth (#history fitRes, 0))
        andalso Option.isSome (#ema fitRes)
        andalso not (#skipped ampRes) andalso Real.isFinite (#loss ampRes));
      check ("NnRepl formatting",
        optsOk andalso sErr0 = "..." andalso sPt0 = "..."
        andalso String.size sErr3 > 3 andalso String.size sPt3 > 3
        andalso String.size sCtx3 > 3 andalso String.size sQp3 > 3)
    end

  val tests =
    Test.describe "nn/loss-optim-quant"
      [Test.it "all-12-losses-incl-focal-ctc" testAllLosses,
       Test.it "optimizers-muon-and-9-schedulers" testOptimizersAndSchedulers,
       Test.it "quant-data-train-and-repl" testQuantDataTrainAndRepl]
end

structure NnLossOptimQuantTestsMain =
  Main (struct val name = "nn/loss-optim-quant" val tests = NnLossOptimQuantTests.tests end)
val () = NnLossOptimQuantTestsMain.main ()
