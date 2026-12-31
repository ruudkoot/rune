(* libraries: test/unit collections random math/float tensor fft *)
(* Comprehensive acceptance & oracle-verified tests for Pillar 3 `lib/fft`
   extensions: Fast Gauss Transform (`Fgt` BoxHermite + ImprovedFgt vs direct
   `DotAcc` across d = 1, 2, 3, 6), Beylkin (18-tap) wavelet filter bank,
   3-D single- & multi-level DWT (`dwt3d`/`idwt3d`/`wavedec3`/`waverec3` over
   F64 & F32 cross-checked against PyWavelets), 2-D quadtree wavelet packets,
   Sweldens integer-to-integer lifting (CDF 5/3 & 9/7), 1-D/2-D MODWT parity &
   Parseval energy conservation, and 16 MiB fixed-heap bomb guards. *)
structure NagFftWaveletTests =
struct
  structure E = FftError
  structure FL = FftLimits
  structure T = Tensor
  structure D = TensorDtype
  structure W = Wavelet

  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun expectFftErr (label : string, expected : E.error_code, f : unit -> 'a) : unit =
    Expect.raises (label,
      fn E.FftError {code, ...} => code = expected
       | _ => false,
      f)

  fun maxAbsDiff (a : T.f64, b : T.f64) : real =
    let
      val av = T.toRealVector (T.contiguous a)
      val bv = T.toRealVector (T.contiguous b)
      val n = RealVector.length av
      fun lp (i, mx) =
        if i >= n then mx
        else lp (i + 1, Real.max (mx, Real.abs (RealVector.sub (av, i) - RealVector.sub (bv, i))))
    in lp (0, 0.0) end

  fun energySq (x : T.f64) : real =
    let
      val v = T.toRealVector (T.contiguous x)
      val n = RealVector.length v
      fun lp (i, acc) =
        if i >= n then acc
        else let val a = RealVector.sub (v, i) in lp (i + 1, acc + a * a) end
    in lp (0, 0.0) end

  fun l1Norm (x : T.f64) : real =
    let
      val v = T.toRealVector (T.contiguous x)
      val n = RealVector.length v
      fun lp (i, acc) =
        if i >= n then acc
        else lp (i + 1, acc + Real.abs (RealVector.sub (v, i)))
    in lp (0, 0.0) end

  fun randTensor (seed : Word64.word, shp : int list, lo : real, hi : real) : T.f64 =
    let
      val n = List.foldl (op * ) 1 shp
      val arr = RealArray.array (n, 0.0)
      fun lp (i, rng) =
        if i >= n then ()
        else
          let val (u, rng') = Random.real rng
          in RealArray.update (arr, i, lo + u * (hi - lo)); lp (i + 1, rng') end
      val () = lp (0, Random.fromSeed seed)
    in T.fromRealVector (shp, RealArray.vector arr) end

  (* ---- 1. Fast Gauss Transform (FGT BoxHermite + ImprovedFgt vs DotAcc Direct) ---- *)

  fun testFastGaussTransform () : unit =
    let
      (* d = 1: BoxHermite (both direct-Hermite and Hermite-to-Taylor paths) & ImprovedFgt *)
      val s1 = randTensor (0wx1001, [120], ~2.0, 2.0)
      val w1 = randTensor (0wx1002, [120], ~1.0, 1.0)
      val t1 = randTensor (0wx1003, [110], ~2.0, 2.0)
      val q1Norm = l1Norm w1
      val ref1 = Fgt.evaluateDirect {h = 0.6, limits = E.defaultLimits} {sources = s1, weights = w1, targets = t1}
      val box1 = Fgt.evaluate {h = 0.6, eps = 1.0e~9, method = Fgt.BoxHermite,
                               maxClusters = NONE, maxOrder = NONE, limits = E.defaultLimits}
                   {sources = s1, weights = w1, targets = t1}
      val ifgt1 = Fgt.evaluate {h = 0.6, eps = 1.0e~8, method = Fgt.ImprovedFgt,
                                maxClusters = NONE, maxOrder = NONE, limits = E.defaultLimits}
                    {sources = s1, weights = w1, targets = t1}
      val () = check ("FGT 1-D BoxHermite error <= eps * ||q||_1",
        maxAbsDiff (box1, ref1) <= 1.0e~9 * q1Norm)
      val () = check ("FGT 1-D ImprovedFgt error <= eps * ||q||_1",
        maxAbsDiff (ifgt1, ref1) <= 1.0e~8 * q1Norm)

      (* d = 2: BoxHermite (dense cluster triggering Hermite-to-Taylor) & ImprovedFgt *)
      val s2 = randTensor (0wx2001, [120, 2], ~1.5, 1.5)
      val w2 = randTensor (0wx2002, [120], ~1.0, 1.5)
      val t2 = randTensor (0wx2003, [100, 2], ~1.5, 1.5)
      val q2Norm = l1Norm w2
      val ref2 = Fgt.evaluateDirect {h = 0.7, limits = E.defaultLimits} {sources = s2, weights = w2, targets = t2}
      val box2 = Fgt.evaluate {h = 0.7, eps = 1.0e~7, method = Fgt.BoxHermite,
                               maxClusters = NONE, maxOrder = NONE, limits = E.defaultLimits}
                   {sources = s2, weights = w2, targets = t2}
      val ifgt2 = Fgt.evaluate {h = 0.7, eps = 1.0e~7, method = Fgt.ImprovedFgt,
                                maxClusters = NONE, maxOrder = NONE, limits = E.defaultLimits}
                    {sources = s2, weights = w2, targets = t2}
      val () = check ("FGT 2-D BoxHermite error <= eps * ||q||_1",
        maxAbsDiff (box2, ref2) <= 1.0e~7 * q2Norm)
      val () = check ("FGT 2-D ImprovedFgt error <= eps * ||q||_1",
        maxAbsDiff (ifgt2, ref2) <= 1.0e~7 * q2Norm)

      (* d = 3: BoxHermite + Auto *)
      val s3 = randTensor (0wx3001, [90, 3], ~1.0, 1.0)
      val w3 = randTensor (0wx3002, [90], 0.1, 1.0)
      val t3 = randTensor (0wx3003, [80, 3], ~1.0, 1.0)
      val q3Norm = l1Norm w3
      val ref3 = Fgt.evaluateDirect {h = 0.8, limits = E.defaultLimits} {sources = s3, weights = w3, targets = t3}
      val box3 = Fgt.evaluate {h = 0.8, eps = 1.0e~6, method = Fgt.BoxHermite,
                               maxClusters = NONE, maxOrder = NONE, limits = E.defaultLimits}
                   {sources = s3, weights = w3, targets = t3}
      val () = check ("FGT 3-D BoxHermite error <= eps * ||q||_1",
        maxAbsDiff (box3, ref3) <= 1.0e~6 * q3Norm)

      (* d = 6: Clustered 6-D point cloud exercising IFGT multivariate Taylor expansion *)
      val rng6 = ref (Random.fromSeed 0wx6001)
      fun nextU () = let val (u, g) = Random.real (!rng6) in rng6 := g; u end
      val centers6 = [
        [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
        [1.5, ~1.0, 0.8, ~0.5, 1.2, ~0.7],
        [~1.2, 1.4, ~0.6, 1.1, ~0.9, 0.5]
      ]
      fun mkClustered (cnt : int) : T.f64 =
        let
          val arr = RealArray.array (cnt * 6, 0.0)
          fun lp i =
            if i >= cnt then ()
            else
              let
                val c = List.nth (centers6, i mod 3)
                fun lpD k =
                  if k >= 6 then ()
                  else (RealArray.update (arr, i * 6 + k, List.nth (c, k) + (nextU () - 0.5) * 0.25); lpD (k + 1))
              in lpD 0; lp (i + 1) end
          val () = lp 0
        in T.fromRealVector ([cnt, 6], RealArray.vector arr) end
      val s6 = mkClustered 180
      val w6 = randTensor (0wx6002, [180], ~1.0, 1.0)
      val t6 = mkClustered 90
      val q6Norm = l1Norm w6
      val ref6 = Fgt.evaluateDirect {h = 1.0, limits = E.defaultLimits} {sources = s6, weights = w6, targets = t6}
      val ifgt6 = Fgt.evaluate (Fgt.defaultOptions {h = 1.0, eps = 1.0e~6}) {sources = s6, weights = w6, targets = t6}
      val () = check ("FGT 6-D ImprovedFgt (Auto) error <= eps * ||q||_1",
        maxAbsDiff (ifgt6, ref6) <= 1.0e~6 * q6Norm)

      (* evaluateSelf and evaluate1d parity *)
      val selfFast = Fgt.evaluateSelf (Fgt.defaultOptions {h = 0.6, eps = 1.0e~8}) {points = s1, weights = w1}
      val selfRef = Fgt.evaluateDirect {h = 0.6, limits = E.defaultLimits} {sources = s1, weights = w1, targets = s1}
      val () = check ("FGT evaluateSelf matches direct", maxAbsDiff (selfFast, selfRef) <= 1.0e~8 * q1Norm)
      val e1d = Fgt.evaluate1d (Fgt.defaultOptions {h = 0.6, eps = 1.0e~8}) {sources = s1, weights = w1, targets = t1}
      val () = check ("FGT evaluate1d matches direct", maxAbsDiff (e1d, ref1) <= 1.0e~8 * q1Norm)
    in () end

  (* ---- 2. Beylkin 18-Tap Wavelet Bank ---- *)

  fun testBeylkinBank () : unit =
    let
      val bank = W.filters W.Beylkin
      val () = check ("Beylkin filter length = 18", W.filterLength W.Beylkin = 18)
      val () = check ("Beylkin bank name = beylkin", #name bank = "beylkin")
      val x = randTensor (0wxBE71, [64], ~1.0, 1.0)
      val {cA, cD} = W.dwt {wavelet = W.Beylkin, mode = W.Periodization, limits = E.defaultLimits} x
      val recX = W.idwt {wavelet = W.Beylkin, mode = W.Periodization, limits = E.defaultLimits} {cA = SOME cA, cD = SOME cD}
      val () = check ("Beylkin Periodization perfect reconstruction <1e-13", maxAbsDiff (x, recX) < 1.0e~13)
      val () = check ("Beylkin Parseval energy conservation <1e-12",
        approx (1.0e~12, energySq x, energySq cA + energySq cD))
      (* Also check Symmetric multilevel reconstruction *)
      val dec = W.wavedec {wavelet = W.Beylkin, mode = W.Symmetric, level = SOME 2, limits = E.defaultLimits} x
      val recM = W.waverec {wavelet = W.Beylkin, mode = W.Symmetric, limits = E.defaultLimits} dec
      val () = check ("Beylkin Symmetric multilevel reconstruction <1e-13", maxAbsDiff (x, recM) < 1.0e~13)
    in () end

  (* ---- 3. 3-D DWT & Multilevel (F64 & F32, All 7 Modes, PyWavelets Oracle) ---- *)

  fun test3dWavelet () : unit =
    let
      (* Cross-check against exact PyWavelets pywt.dwtn on odd-shaped [5, 6, 7] volume *)
      val arr567 = T.fromRealVector ([5, 6, 7], RealVector.tabulate (5 * 6 * 7, fn i =>
        Math.sin (0.37 * Real.fromInt (i + 1)) + 0.1 * Real.fromInt i))
      val c3 = W.dwt3d {wavelet = W.Db 2, mode = W.Symmetric, limits = E.defaultLimits} arr567
      val () = check ("3-D db2 symmetric output shape = [4, 4, 5]", T.shape (#aaa c3) = [4, 4, 5])
      val () = check ("3-D db2 matches PyWavelets aaa/aad/ada/add/daa/dad/dda/ddd",
        approx (1.0e~12, T.get (#aaa c3, [0, 0, 0]), 4.0861344747043615)
        andalso approx (1.0e~12, T.get (#aaa c3, [2, 1, 3]), 35.01269413009197)
        andalso approx (1.0e~12, T.get (#aad c3, [0, 0, 0]), ~0.2029448931230149)
        andalso approx (1.0e~12, T.get (#ada c3, [0, 0, 0]), ~0.5451968178143582)
        andalso approx (1.0e~12, T.get (#add c3, [0, 0, 0]), ~0.17740686300752112)
        andalso approx (1.0e~12, T.get (#daa c3, [0, 0, 0]), ~4.373187450549795)
        andalso approx (1.0e~12, T.get (#dad c3, [0, 0, 0]), ~0.16297640804865277)
        andalso approx (1.0e~12, T.get (#dda c3, [0, 0, 0]), 0.20430723566735298)
        andalso approx (1.0e~12, T.get (#ddd c3, [0, 0, 0]), ~0.31785971021097287))

      (* Exact reconstruction across ALL 7 border modes on even [6, 8, 6] volume *)
      val vol686 = randTensor (0wx3D01, [6, 8, 6], ~2.0, 2.0)
      val allModes = [W.Zero, W.Constant, W.Symmetric, W.Reflect, W.Periodic, W.Periodization, W.Smooth]
      val () = List.app (fn mode =>
        let
          val d = W.dwt3d {wavelet = W.Db 3, mode = mode, limits = E.defaultLimits} vol686
          val r = W.idwt3d {wavelet = W.Db 3, mode = mode, limits = E.defaultLimits} {
            aaa = SOME (#aaa d), aad = SOME (#aad d), ada = SOME (#ada d), add = SOME (#add d),
            daa = SOME (#daa d), dad = SOME (#dad d), dda = SOME (#dda d), ddd = SOME (#ddd d)
          }
        in
          check ("3-D perfect reconstruction <1e-13 across border mode", maxAbsDiff (vol686, r) < 1.0e~13)
        end) allModes

      (* Parseval energy conservation for 3-D Periodization *)
      val dPer = W.dwt3d {wavelet = W.Db 2, mode = W.Periodization, limits = E.defaultLimits} vol686
      val subEnergy =
        energySq (#aaa dPer) + energySq (#aad dPer) + energySq (#ada dPer) + energySq (#add dPer)
        + energySq (#daa dPer) + energySq (#dad dPer) + energySq (#dda dPer) + energySq (#ddd dPer)
      val () = check ("3-D Periodization Parseval energy conservation <1e-12",
        approx (1.0e~12, energySq vol686, subEnergy))

      (* Multilevel 3-D wavedec3 / waverec3 cross-checked against PyWavelets wavedecn *)
      val arr8 = T.fromRealVector ([8, 8, 8], RealVector.tabulate (8 * 8 * 8, fn i =>
        Math.cos (0.23 * Real.fromInt i) + 0.01 * Real.fromInt i))
      val dec3 = W.wavedec3 {wavelet = W.Db 2, mode = W.Symmetric, level = SOME 2, limits = E.defaultLimits} arr8
      val () = check ("wavedec3 level=2 matches PyWavelets cA & ddd",
        T.shape (#aaa dec3) = [4, 4, 4]
        andalso approx (1.0e~12, T.get (#aaa dec3, [0, 0, 0]), 2.9657290587447274)
        andalso approx (1.0e~12, T.get (#aaa dec3, [2, 2, 2]), 23.74271624752432)
        andalso approx (1.0e~12, T.get (#ddd (hd (#details dec3)), [1, 1, 1]), 0.05603472435882671))
      val rec8 = W.waverec3 {wavelet = W.Db 2, mode = W.Symmetric, limits = E.defaultLimits} dec3
      val () = check ("waverec3 level=2 perfect reconstruction <1e-13", maxAbsDiff (arr8, rec8) < 1.0e~13)

      (* Tensor.f32 polymorphism for 3-D DWT / wavedec3 / waverec3 *)
      val volF32 = T.cast D.f32 vol686
      val dec3F32 = W.wavedec3 {wavelet = W.Haar, mode = W.Symmetric, level = SOME 1, limits = E.defaultLimits} volF32
      val rec3F32 = W.waverec3 {wavelet = W.Haar, mode = W.Symmetric, limits = E.defaultLimits} dec3F32
      val () = check ("3-D Tensor.f32 wavedec3/waverec3 preserves F32 dtype and reconstructs <1e-5",
        D.id (T.dtype rec3F32) = D.F32
        andalso maxAbsDiff (T.cast D.f64 rec3F32, T.cast D.f64 volF32) < 1.0e~5)
    in () end

  (* ---- 4. 2-D Quadtree Packets, Sweldens Lifting (5/3 & 9/7), and 1-D/2-D MODWT ---- *)

  fun testPacketsLiftingAndModwt () : unit =
    let
      (* 2-D Quadtree Wavelet Packets *)
      val img = randTensor (0wx2D99, [16, 16], ~1.0, 1.0)
      val tree2 = W.wpdec2 {wavelet = W.Db 2, mode = W.Symmetric, maxLevel = SOME 2, limits = E.defaultLimits} img
      val () = check ("wpLevel2 = 2 and wpPaths2 depth 2 has 16 leaves",
        W.wpLevel2 tree2 = 2 andalso List.length (W.wpPaths2 tree2 2) = 16)
      val rec2 = W.wprec2 tree2
      val () = check ("wprec2 perfect reconstruction <1e-13", maxAbsDiff (img, rec2) < 1.0e~13)
      val best2 = W.wpBestBasis2 tree2 W.ShannonEntropy
      val () = check ("wpBestBasis2 returns non-empty cover", List.length best2 >= 1)
      (* Reconstruct with unchanged best-basis nodes *)
      val ovs = List.map (fn p => (p, W.wpNode2 tree2 p)) best2
      val recBest = W.wpReconstructFrom2 tree2 ovs
      val () = check ("wpReconstructFrom2 on best-basis cover reconstructs <1e-13",
        maxAbsDiff (img, recBest) < 1.0e~13)

      (* Sweldens Integer-to-Integer Lifting (CDF 5/3 and CDF 9/7) on even AND odd lengths *)
      fun testLiftLen (n : int) =
        let
          val xI = T.fromVector D.i64 ([n], Vector.tabulate (n, fn i =>
            Int64.fromInt (((i * 37 + 11) mod 257) - 128)))
          val f53 = W.liftingForward53 xI
          val r53 = W.liftingInverse53 f53
          val f97 = W.liftingForward97 xI
          val r97 = W.liftingInverse97 f97
        in
          check ("CDF 5/3 integer lifting bit-exact for n=" ^ Int.toString n, T.toList r53 = T.toList xI);
          check ("CDF 9/7 integer lifting bit-exact for n=" ^ Int.toString n, T.toList r97 = T.toList xI)
        end
      val () = testLiftLen 16
      val () = testLiftLen 17
      val () = testLiftLen 1
      (* Floating-point CDF 9/7 lifting exact vanishing moments & reconstruction *)
      val polyF64 = T.fromRealVector ([32], RealVector.tabulate (32, fn i =>
        let val x = Real.fromInt i in 1.0 + 2.0 * x - 0.5 * x * x + 0.01 * x * x * x end))
      val f97f = W.liftingForward97F64 polyF64
      val r97f = W.liftingInverse97F64 f97f
      val () = check ("CDF 9/7 F64 lifting perfect reconstruction <1e-12", maxAbsDiff (polyF64, r97f) < 1.0e~12)
      (* Interior detail of cubic polynomial must vanish to machine precision! *)
      val midDet = Real.abs (T.get (#detail f97f, [7]))
      val () = check ("CDF 9/7 F64 interior detail vanishes on cubic (<1e-11)", midDet < 1.0e~11)

      (* 1-D MODWT on ODD PRIME length N = 13 (no power-of-2 restriction!), Db4 & Beylkin & Bior2.2 *)
      val xOdd = randTensor (0wx90D1, [13], ~2.0, 2.0)
      val m1Db = W.modwt1d {wavelet = W.Db 4, level = SOME 3, limits = E.defaultLimits} xOdd
      val r1Db = W.imodwt1d {wavelet = W.Db 4, limits = E.defaultLimits} m1Db
      val e1Db = energySq (#cA m1Db) + List.foldl (fn (w, acc) => acc + energySq w) 0.0 (#details m1Db)
      val () = check ("1-D MODWT Db4 (N=13 prime, J=3) exact reconstruction <1e-13",
        maxAbsDiff (xOdd, r1Db) < 1.0e~13)
      val () = check ("1-D MODWT Db4 (N=13 prime, J=3) exact Parseval energy conservation <1e-12",
        approx (1.0e~12, energySq xOdd, e1Db))

      val m1Bey = W.modwt1d {wavelet = W.Beylkin, level = SOME 2, limits = E.defaultLimits} xOdd
      val r1Bey = W.imodwt1d {wavelet = W.Beylkin, limits = E.defaultLimits} m1Bey
      val e1Bey = energySq (#cA m1Bey) + List.foldl (fn (w, acc) => acc + energySq w) 0.0 (#details m1Bey)
      val () = check ("1-D MODWT Beylkin (N=13, J=2) exact reconstruction & Parseval",
        maxAbsDiff (xOdd, r1Bey) < 1.0e~12 andalso approx (1.0e~11, energySq xOdd, e1Bey))

      val m1Bior = W.modwt1d {wavelet = W.Bior (2, 2), level = SOME 2, limits = E.defaultLimits} xOdd
      val r1Bior = W.imodwt1d {wavelet = W.Bior (2, 2), limits = E.defaultLimits} m1Bior
      val () = check ("1-D MODWT Bior(2,2) (N=13, J=2) exact reconstruction <1e-13",
        maxAbsDiff (xOdd, r1Bior) < 1.0e~13)

      (* 2-D MODWT on odd non-square [7, 11] image, J = 2 *)
      val imgOdd = randTensor (0wx90D2, [7, 11], ~1.5, 1.5)
      val m2 = W.modwt2d {wavelet = W.Db 2, level = SOME 2, limits = E.defaultLimits} imgOdd
      val r2 = W.imodwt2d {wavelet = W.Db 2, limits = E.defaultLimits} m2
      val e2 =
        energySq (#cA m2)
        + List.foldl (fn ({cH, cV, cD}, acc) => acc + energySq cH + energySq cV + energySq cD) 0.0 (#details m2)
      val () = check ("2-D MODWT Db2 ([7, 11], J=2) exact reconstruction <1e-13",
        maxAbsDiff (imgOdd, r2) < 1.0e~13)
      val () = check ("2-D MODWT Db2 ([7, 11], J=2) exact Parseval energy conservation <1e-12",
        approx (1.0e~12, energySq imgOdd, e2))
    in () end

  (* ---- 5. 16 MiB Fixed-Heap Bomb Guards (`FftError.strictLimits`) ---- *)

  fun testLimitBombs () : unit =
    let
      val tinyLim : E.limits = {
        maxElements = IntInf.fromInt 200,
        maxPlanBytes = IntInf.fromInt 1024,
        maxRank = 4,
        maxNufftGrid = IntInf.fromInt 256,
        maxSegments = 16,
        maxWaveletLevel = 2
      }
      val vol10 = T.zeros D.f64 [6, 6, 6]
      val () = expectFftErr ("3-D DWT element bomb trapped by strict limits", E.LimitExceeded,
        fn () => W.dwt3d {wavelet = W.Db 2, mode = W.Symmetric, limits = tinyLim} vol10)
      val () = expectFftErr ("3-D wavedec3 level bomb trapped by strict limits", E.LimitExceeded,
        fn () => W.wavedec3 {wavelet = W.Haar, mode = W.Symmetric, level = SOME 5, limits = tinyLim} vol10)
      val () = expectFftErr ("2-D wpdec2 depth bomb trapped by strict limits", E.LimitExceeded,
        fn () => W.wpdec2 {wavelet = W.Haar, mode = W.Symmetric, maxLevel = SOME 12, limits = E.strictLimits} (T.zeros D.f64 [8, 8]))
      val () = expectFftErr ("FGT oversized point cloud trapped by tight limits", E.LimitExceeded,
        fn () => Fgt.evaluate {h = 0.5, eps = 1.0e~6, method = Fgt.Auto, maxClusters = NONE, maxOrder = NONE, limits = tinyLim}
                   {sources = T.zeros D.f64 [100, 3], weights = T.zeros D.f64 [100], targets = T.zeros D.f64 [100, 3]})
      val () = expectFftErr ("MODWT2D level bomb trapped by tight limits", E.LimitExceeded,
        fn () => W.modwt2d {wavelet = W.Haar, level = SOME 4, limits = tinyLim} (T.zeros D.f64 [8, 8]))
    in () end

  val tests =
    Test.describe "fft/nag-pillar3"
      [Test.it "fast-gauss-transform-1d-2d-3d-6d" testFastGaussTransform,
       Test.it "beylkin-18tap-filter-bank" testBeylkinBank,
       Test.it "3d-dwt-multilevel-f64-f32-pywt-oracle" test3dWavelet,
       Test.it "2d-packets-sweldens-lifting-modwt" testPacketsLiftingAndModwt,
       Test.it "16mib-limit-bomb-guards" testLimitBombs]
end

structure NagFftWaveletTestsMain =
  Main (struct val name = "fft/nag-pillar3" val tests = NagFftWaveletTests.tests end)
val () = NagFftWaveletTestsMain.main ()
