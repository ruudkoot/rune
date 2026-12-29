(* libraries: test/unit random tensor autograd nn *)
(* Black-box acceptance tests for lib/nn foundation: NnError, NnLimits,
   NnBackend, ParamTree (valueAndGradTree, toDynList/fromDynList, .npy dir
   checkpointing & path-traversal rejection), NnInit (orthogonal, variance,
   truncNormal, dirac, sparse), and NnContext (Train/Eval, splitRng, GradScaler). *)
structure NnFoundationTests =
struct
  structure E = NnError
  structure L = NnLimits
  structure B = NnBackend
  structure PT = ParamTree
  structure I = NnInit
  structure C = NnContext
  structure A = Autograd
  structure T = Tensor
  structure D = TensorDtype

  val check = Expect.that

  fun approx (eps, a, b) =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun vecApprox (eps, t1 : T.f64, t2 : T.f64) : bool =
    T.shape t1 = T.shape t2
    andalso ListPair.all (fn (a, b) => approx (eps, a, b)) (T.toList t1, T.toList t2)

  fun isErr (expected : E.error_code) (E.Error {code, ...}) = code = expected
    | isErr _ _ = false

  fun testNnError () =
    let
      val allCodes = [
        E.ShapeMismatch, E.DtypeMismatch, E.InvalidArgument,
        E.MissingParameter, E.FormatError, E.LimitExceeded,
        E.UnsupportedOp, E.NumericalError, E.IoError
      ]
      val names = List.map E.codeToString allCodes
      fun allDistinct [] = true
        | allDistinct (x :: xs) = not (List.exists (fn y => y = x) xs) andalso allDistinct xs
      val info = {code = E.MissingParameter, opName = "lookup", message = "absent key"}
    in
      check ("9 error_code variants distinct",
        List.length allCodes = 9 andalso allDistinct names);
      check ("info accessors & format",
        E.opName info = "lookup"
        andalso E.message info = "absent key"
        andalso E.format info = "[MissingParameter] lookup: absent key");
      Expect.raises ("shapeError", isErr E.ShapeMismatch, fn () => E.shapeError ("op", "m"));
      Expect.raises ("dtypeError", isErr E.DtypeMismatch, fn () => E.dtypeError ("op", "m"));
      Expect.raises ("argError", isErr E.InvalidArgument, fn () => E.argError ("op", "m"));
      Expect.raises ("paramError", isErr E.MissingParameter, fn () => E.paramError ("op", "m"));
      Expect.raises ("formatError", isErr E.FormatError, fn () => E.formatError ("op", "m"));
      Expect.raises ("limitError", isErr E.LimitExceeded, fn () => E.limitError ("op", "m"));
      Expect.raises ("unsupportedError", isErr E.UnsupportedOp, fn () => E.unsupportedError ("op", "m"));
      Expect.raises ("numericalError", isErr E.NumericalError, fn () => E.numericalError ("op", "m"));
      Expect.raises ("ioError", isErr E.IoError, fn () => E.ioError ("op", "m"));
      Expect.raises ("fail", isErr E.FormatError, fn () => E.fail (E.FormatError, "f", "bad"))
    end

  fun testNnLimits () =
    let
      val defLim = L.default
      val strLim = L.strict
      val unlLim = L.unlimited
      val tLim = L.toTensorLimits defLim
      val () = L.validate defLim
      val () = L.validate strLim
      val () = L.validate unlLim
      val () = L.validateTensorSize defLim [2, 3, 4] 8
    in
      check ("defaultLimits >= strictLimits bounds",
        #maxProtoDepth defLim >= #maxProtoDepth strLim
        andalso #maxNodes defLim >= #maxNodes strLim
        andalso IntInf.>= (#maxTensorBytes defLim, #maxTensorBytes strLim)
        andalso #maxProtoDepth unlLim >= #maxProtoDepth defLim
        andalso IntInf.>= (#maxTensorBytes unlLim, #maxTensorBytes defLim)
        andalso #maxRank tLim = #maxRank defLim);
      Expect.raises ("validate rejects non-positive cap", isErr E.InvalidArgument,
        fn () => L.validate {
          maxProtoDepth = 0, maxMetadataDepth = 16, maxNodes = 100,
          maxTensorBytes = IntInf.fromInt 100, maxHeaderBytes = 100,
          maxStringBytes = 64, maxElements = IntInf.fromInt 1000,
          maxEntries = 100, maxRank = 8, maxArrayLen = 100,
          maxTokens = 100, maxMerges = 100, maxKvSeqLen = 100
        });
      Expect.raises ("rank > maxRank raises LimitExceeded", isErr E.LimitExceeded,
        fn () => L.validateTensorSize strLim (List.tabulate (#maxRank strLim + 1, fn _ => 1)) 4);
      Expect.raises ("elements > maxElements raises LimitExceeded", isErr E.LimitExceeded,
        fn () => L.validateTensorSize strLim [1000000, 1000000] 1);
      Expect.raises ("bytes > maxTensorBytes raises LimitExceeded", isErr E.LimitExceeded,
        fn () => L.validateTensorSize {
          maxProtoDepth = 16, maxMetadataDepth = 16, maxNodes = 100,
          maxTensorBytes = IntInf.fromInt 100, maxHeaderBytes = 100,
          maxStringBytes = 64, maxElements = IntInf.fromInt 1000,
          maxEntries = 100, maxRank = 8, maxArrayLen = 100,
          maxTokens = 100, maxMerges = 100, maxKvSeqLen = 100
        } [4, 4] 8);
      Expect.raises ("negative dim raises ShapeMismatch", isErr E.ShapeMismatch,
        fn () => L.validateTensorSize defLim [2, ~1] 8);
      Expect.raises ("negative dim with large leading dim raises ShapeMismatch", isErr E.ShapeMismatch,
        fn () => L.validateTensorSize strLim [1000000000, ~1] 8);
      L.validateTensorSize strLim [1000000000, 0] 8;
      L.validateTensorSize strLim [0, 1000000000] 8;
      Expect.raises ("non-positive elemBytes raises InvalidArgument", isErr E.InvalidArgument,
        fn () => L.validateTensorSize defLim [2, 3] 0)
    end

  fun testNnBackend () =
    let
      val pure = B.pureBackend
      val called = ref 0
      val mock : B.backend = {
        name = "mock-nn",
        conv2dForward = fn _ => (called := !called + 1; NONE),
        sdpaForward = fn _ => NONE,
        qgemv = fn _ => NONE,
        qgemm = fn _ => NONE,
        onnxEvalNode = fn _ => NONE
      }
      exception MockBoom
      val inner = ref ""
    in
      check ("initial currentBackend is pureBackend", #name (B.currentBackend ()) = #name pure);
      B.withBackend mock (fn () =>
        (check ("withBackend sets mock", #name (B.currentBackend ()) = "mock-nn");
         ignore ((#conv2dForward (B.currentBackend ())) {
           input = DynTensor.pack (T.zeros D.f64 [1, 1, 2, 2]),
           weight = DynTensor.pack (T.zeros D.f64 [1, 1, 1, 1]),
           bias = NONE, stride = (1, 1), padding = (0, 0), dilation = (1, 1), groups = 1
         });
         B.withBackend pure (fn () => inner := #name (B.currentBackend ()));
         check ("nested withBackend restored mock",
           !inner = #name pure andalso #name (B.currentBackend ()) = "mock-nn")));
      check ("withBackend restored pure & mock invoked",
        !called = 1 andalso #name (B.currentBackend ()) = #name pure);
      (B.withBackend mock (fn () => raise MockBoom)) handle MockBoom => ();
      check ("withBackend restores pure on exception",
        #name (B.currentBackend ()) = #name pure)
    end

  fun testParamTreeAndCheckpoint () =
    let
      val w0 = T.fromList D.f64 ([2, 2], [1.0, ~2.0, 3.0, 4.0])
      val b0 = T.fromList D.f64 ([2], [0.5, ~0.5])
      val t1 = PT.fromList [("w", w0), ("b", b0)]
      val t2 = PT.prefix "layer0" t1
      val sub = PT.subTree "layer0" t2
      val merged = PT.merge (PT.prefix "l0" t1, PT.prefix "l1" t1)
      val dyns = PT.toDynList t1
      val roundDyn = PT.fromDynList D.f64 dyns

      (* valueAndGradTree parity vs Autograd.valueAndGradList *)
      val (lossTree, gTree) = PT.valueAndGradTree (fn vt =>
        let
          val vw = PT.lookupVar (vt, "w")
          val vb = PT.lookupVar (vt, "b")
        in
          A.sum {axes = NONE, keepdims = false} (A.add (A.mul (vw, vw), vb))
        end) t1
      val (lossList, gwList, gbList) =
        case A.valueAndGradList (fn [vw, vb] =>
          A.sum {axes = NONE, keepdims = false} (A.add (A.mul (vw, vw), vb))
          | _ => raise Fail "arity") [w0, b0] of
          (l, [gw, gb]) => (l, gw, gb)
        | _ => raise Fail "arity"

      (* .npy directory checkpoint round-trip + invalid manifest & path traversal bombs *)
      val tmpDir = "/tmp/nn_pt_ckpt_test"
      val badDir = "/tmp/nn_pt_bad_ckpt"
      val badTravDir = "/tmp/nn_pt_bad_trav_ckpt"
      fun rmRf d =
        ignore (OS.Process.system ("rm -rf '" ^ d ^ "'"))
      val () = rmRf tmpDir
      val () = PT.saveNpyDir tmpDir merged
      val loaded = PT.loadNpyDir D.f64 tmpDir
      val () = rmRf tmpDir

      val () = rmRf badDir
      val () = OS.FileSys.mkDir badDir
      val () =
        let val os = TextIO.openOut (badDir ^ "/manifest.tsv")
        in TextIO.output (os, "../escape.weight\t../escape.npy\tf64\n"); TextIO.closeOut os end

      val () = rmRf badTravDir
      val () = OS.FileSys.mkDir badTravDir
      val () =
        let val os = TextIO.openOut (badTravDir ^ "/manifest.tsv")
        in TextIO.output (os, "escape.weight\t../escape.npy\n"); TextIO.closeOut os end
    in
      check ("ParamTree queries, prefix/subTree, merge, stats, dynList",
        PT.isEmpty PT.empty
        andalso PT.size t1 = 2
        andalso PT.keys t1 = ["b", "w"]
        andalso PT.mem (t1, "w")
        andalso Option.isSome (PT.find (t1, "b"))
        andalso PT.keys (PT.remove (t1, "b")) = ["w"]
        andalso PT.keys sub = ["b", "w"]
        andalso PT.size merged = 4
        andalso PT.numParams t1 = IntInf.fromInt 6
        andalso PT.totalBytes t1 = IntInf.fromInt 48
        andalso approx (1.0e~12, PT.globalNorm t1, Math.sqrt 30.5)
        andalso vecApprox (1.0e~14, PT.lookup (roundDyn, "w"), w0));
      check ("valueAndGradTree == Autograd.valueAndGradList",
        approx (1.0e~14, T.item lossTree, T.item lossList)
        andalso vecApprox (1.0e~14, PT.lookup (gTree, "w"), gwList)
        andalso vecApprox (1.0e~14, PT.lookup (gTree, "b"), gbList));
      check ("saveNpyDir / loadNpyDir round-trip",
        PT.keys loaded = PT.keys merged
        andalso vecApprox (1.0e~14, PT.lookup (loaded, "l0.w"), w0)
        andalso vecApprox (1.0e~14, PT.lookup (loaded, "l1.b"), b0));
      Expect.raises ("loadNpyDir rejects malformed 3-col manifest.tsv",
        fn E.NnError {code = E.FormatError, ...} => true
         | E.NnError {code = E.InvalidArgument, ...} => true
         | _ => false,
        fn () => (ignore (PT.loadNpyDir D.f64 badDir); rmRf badDir));
      rmRf badDir;
      Expect.raises ("loadNpyDir rejects 2-col path traversal via validateRelNpyFilename",
        fn E.NnError {code = E.FormatError, ...} => true
         | E.NnError {code = E.InvalidArgument, ...} => true
         | _ => false,
        fn () => (ignore (PT.loadNpyDir D.f64 badTravDir); rmRf badTravDir));
      rmRf badTravDir;
      Expect.raises ("ParamTree.lookup missing raises MissingParameter", isErr E.MissingParameter,
        fn () => ignore (PT.lookup (t1, "nope")));
      Expect.raises ("ParamTree.fromDynList dtype mismatch raises DtypeMismatch", isErr E.DtypeMismatch,
        fn () => ignore (PT.fromDynList D.f32 dyns));
      Expect.raises ("ParamTree.singleton invalid key raises InvalidArgument", isErr E.InvalidArgument,
        fn () => ignore (PT.singleton ("../bad", w0)));
      Expect.raises ("ParamTree.merge colliding keys raises InvalidArgument", isErr E.InvalidArgument,
        fn () => ignore (PT.merge (t1, t1)))
    end

  fun testNnInit () =
    let
      val g0 = Random.fromSeed 0wx123456789ABCDEF0
      val (u, g1) = I.uniform {low = ~1.0, high = 2.0} D.f64 [100] g0
      val (n, g2) = I.normal {mean = 0.0, std = 1.0} D.f64 [200] g1
      val (tn, g3) = I.truncNormal {mean = 0.0, std = 1.0, a = ~1.5, b = 1.5} D.f64 [400] g2
      val (xu, g4) = I.xavierUniform {gain = 1.0} D.f64 [200, 200] g3
      val (xn, g5) = I.xavierNormal {gain = 1.0} D.f64 [200, 200] g4
      val (ku, g6) = I.kaimingUniform {mode = I.FanIn, nonlinearity = I.ReLU} D.f64 [200, 200] g5
      val (kn, g7) = I.kaimingNormal {mode = I.FanOut, nonlinearity = I.ReLU} D.f64 [200, 200] g6
      val (orth, g8) = I.orthogonal {gain = 1.5} D.f64 [5, 3] g7
      val (orthWide, g9) = I.orthogonal {gain = 2.0} D.f64 [3, 5] g8
      val (sp, _) = I.sparse {sparsity = 0.5, std = 0.1} D.f64 [10, 8] g9

      val qtq = Blas.matmul (T.transpose orth, orth)
      val expOrth = T.mul (T.scalar D.f64 2.25, T.identity D.f64 3)
      val qqtWide = Blas.matmul (orthWide, T.transpose orthWide)
      val expOrthWide = T.mul (T.scalar D.f64 4.0, T.identity D.f64 3)
      val gainHuge = I.calculateGain (I.LeakyReLU 1.0e200)
      val dir4 = I.dirac {groups = 2} D.f64 [4, 2, 3, 3]
      val dirSum = T.item (T.sum {axes = NONE, keepdims = false} dir4)

      fun empiricalVar t =
        T.item (T.variance {axes = NONE, keepdims = false, ddof = 1} t)
      (* Xavier var = 2 / (200 + 200) = 0.005; Kaiming ReLU var = 2 / 200 = 0.01 *)
      val spZeros = List.length (List.filter (fn x => Real.== (x, 0.0)) (T.toList sp))
    in
      check ("calculateGain & calculateFans",
        approx (1.0e~12, I.calculateGain I.ReLU, Math.sqrt 2.0)
        andalso approx (1.0e~12, I.calculateGain I.Tanh, 5.0 / 3.0)
        andalso I.calculateFans [4, 8, 3, 3] = (8 * 9, 4 * 9));
      check ("zeros/ones/constant/uniform/normal",
        ListPair.all Real.== (T.toList (I.zeros D.f64 [2]), [0.0, 0.0])
        andalso ListPair.all Real.== (T.toList (I.ones D.f64 [2]), [1.0, 1.0])
        andalso ListPair.all Real.== (T.toList (I.constant D.f64 [2] 3.5), [3.5, 3.5])
        andalso List.all (fn x => x >= ~1.0 andalso x < 2.0) (T.toList u)
        andalso T.shape n = [200]);
      check ("truncNormal bounds [a, b]",
        List.all (fn x => x >= ~1.5 andalso x <= 1.5) (T.toList tn));
      check ("xavier & kaiming empirical variance",
        approx (0.0015, empiricalVar xu, 0.005)
        andalso approx (0.0015, empiricalVar xn, 0.005)
        andalso approx (0.0025, empiricalVar ku, 0.01)
        andalso approx (0.0025, empiricalVar kn, 0.01));
      check ("orthogonal Q^T Q = gain^2 * I & wide Q Q^T = gain^2 * I",
        vecApprox (1.0e~12, qtq, expOrth)
        andalso vecApprox (1.0e~12, qqtWide, expOrthWide));
      check ("LeakyReLU gain at slope=1e200 does not underflow/overflow",
        Real.isFinite gainHuge andalso gainHuge > 1.0e~201 andalso gainHuge < 2.0e~200);
      Expect.raises ("calculateFans overflow raises LimitExceeded", isErr E.LimitExceeded,
        fn () => ignore (I.calculateFans [1000000, 1000000, 1000000, 1000000, 1000000]));
      Expect.raises ("zeros exceeding maxElements raises LimitExceeded", isErr E.LimitExceeded,
        fn () => ignore (I.zeros D.f64 [1000000, 1000000]));
      Expect.raises ("xavierUniform negative gain raises InvalidArgument", isErr E.InvalidArgument,
        fn () => ignore (I.xavierUniform {gain = ~1.0} D.f64 [4, 4] g0));
      check ("dirac 4D groups=2 has 4 identity impulses",
        approx (1.0e~12, dirSum, 4.0)
        andalso approx (1.0e~12, T.get (dir4, [2, 0, 1, 1]), 1.0)
        andalso approx (1.0e~12, T.get (dir4, [0, 1, 1, 1]), 0.0));
      check ("sparse 50% zeros per column",
        spZeros = 40)
    end

  fun testNnContextAndGradScaler () =
    let
      val g0 = Random.fromSeed 0wxABCDEF0123456789
      val ctx0 = C.train g0
      val ctxEval = C.withMode C.Eval ctx0
      val (gA, ctx1) = C.splitRng ctx0
      val (gB, _) = C.splitRng ctx1
      val (r1, _) = Random.real gA
      val (r2, _) = Random.real gB

      val sc = C.makeScaler {initScale = 16.0, growthFactor = 2.0, backoffFactor = 0.5, growthInterval = 2}
      val ctxAmp = C.withAmp (SOME C.AmpF16) (SOME sc) ctx0
      val loss = A.const (T.scalar D.f64 3.0)
      val scaled = C.scaleLoss ctxAmp loss

      val finiteGrads = PT.fromList [("w", T.fromList D.f64 ([2], [32.0, ~16.0]))]
      val infGrads = PT.fromList [("w", T.fromList D.f64 ([2], [Real.posInf, 1.0]))]
      val (unsc, okFin) = C.unscaleTree ctxAmp finiteGrads
      val (step1, ctxS1) = C.stepAmp ctxAmp finiteGrads (fn g => PT.lookup (g, "w"))
      val (step2, ctxS2) = C.stepAmp ctxS1 finiteGrads (fn g => PT.lookup (g, "w"))
      val (stepInf, ctxS3) = C.stepAmp ctxS2 infGrads (fn g => PT.lookup (g, "w"))
      val sc2 = Option.valOf (C.scaler ctxS2)
      val sc3 = Option.valOf (C.scaler ctxS3)

      (* Extreme subnormal scale does not produce 0 * inf = NaN in unscaleTree *)
      val scTiny = C.makeScaler {initScale = 1.0e~315, growthFactor = 2.0, backoffFactor = 0.5, growthInterval = 2}
      val ctxTiny = C.withAmp NONE (SOME scTiny) ctx0
      val zeroGrads = PT.fromList [("w", T.fromList D.f64 ([2], [0.0, 0.0]))]
      val (unscTiny, okTiny) = C.unscaleTree ctxTiny zeroGrads
      (* Huge F64 scale with F32 grads unscales accurately via F64 fallback *)
      val scHuge = C.makeScaler {initScale = 1.0e38, growthFactor = 2.0, backoffFactor = 0.5, growthInterval = 2}
      val ctxHuge = C.withAmp NONE (SOME scHuge) ctx0
      val f32Grads = PT.fromList [("w", T.cast D.f32 (T.fromList D.f64 ([2], [2.0e38, ~1.0e38])))]
      val (unscHuge, okHuge) = C.unscaleTree ctxHuge f32Grads
    in
      check ("mode, splitRng determinism, ampDtype",
        C.isTrain ctx0 andalso C.mode ctx0 = C.Train
        andalso not (C.isTrain ctxEval) andalso C.mode ctxEval = C.Eval
        andalso not (Real.== (r1, r2))
        andalso C.ampDtype ctxAmp = SOME C.AmpF16
        andalso approx (1.0e~12, T.item (A.primal scaled), 48.0));
      check ("unscaleTree & GradScaler growth after 2 steps + backoff on Inf",
        okFin
        andalso vecApprox (1.0e~12, PT.lookup (unsc, "w"), T.fromList D.f64 ([2], [2.0, ~1.0]))
        andalso Option.isSome step1 andalso Option.isSome step2
        andalso approx (1.0e~12, #scale sc2, 32.0)
        andalso #growthTracker sc2 = 0
        andalso not (Option.isSome stepInf)
        andalso approx (1.0e~12, #scale sc3, 16.0));
      check ("unscaleTree extreme subnormal & huge scales",
        okTiny
        andalso vecApprox (1.0e~12, PT.lookup (unscTiny, "w"), T.fromList D.f64 ([2], [0.0, 0.0]))
        andalso okHuge
        andalso vecApprox (1.0e~5, T.cast D.f64 (PT.lookup (unscHuge, "w")),
                  T.fromList D.f64 ([2], [2.0, ~1.0])));
      Expect.raises ("makeScaler invalid scale raises InvalidArgument", isErr E.InvalidArgument,
        fn () => ignore (C.makeScaler {initScale = 0.0, growthFactor = 2.0, backoffFactor = 0.5, growthInterval = 2}))
    end

  val tests =
    Test.describe "nn/foundation"
      [Test.it "nn-error" testNnError,
       Test.it "nn-limits" testNnLimits,
       Test.it "nn-backend" testNnBackend,
       Test.it "param-tree-and-npy-checkpoint" testParamTreeAndCheckpoint,
       Test.it "nn-init" testNnInit,
       Test.it "nn-context-and-grad-scaler" testNnContextAndGradScaler]
end

structure NnFoundationTestsMain =
  Main (struct val name = "nn/foundation" val tests = NnFoundationTests.tests end)
val () = NnFoundationTestsMain.main ()
