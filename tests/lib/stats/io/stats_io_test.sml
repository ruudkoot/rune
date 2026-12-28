(* libraries: test/unit collections binary unicode io json tensor tensor/io math/float stats/core stats stats/io *)
(* Black-box acceptance and regression tests for `lib/stats/io`:
   `StatsPersist` (.rstat across all 11 model variants + inspectHeader/Source/File),
   `StatsStanCsv` (streaming reader/writer, # metadata, diagnostics, param.1.2 shapes),
   `StatsArvizJson` (JSON + .npz + self-contained archive round-trips), and
   `StatsError` limit/format/non-finite validations. *)
structure StatsIoTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun tensorApprox (eps : real, a : Tensor.f64, b : Tensor.f64) : bool =
    if Tensor.shape a <> Tensor.shape b then false
    else
      let
        val av = Tensor.toRealVector (Tensor.contiguous a)
        val bv = Tensor.toRealVector (Tensor.contiguous b)
        val n = RealVector.length av
        fun lp i =
          if i >= n then true
          else approx (eps, RealVector.sub (av, i), RealVector.sub (bv, i)) andalso lp (i + 1)
      in
        lp 0
      end

  fun tensorI64Eq (a : Tensor.i64, b : Tensor.i64) : bool =
    Tensor.shape a = Tensor.shape b andalso Tensor.toList a = Tensor.toList b

  fun tensorMaskEq (a : Tensor.mask, b : Tensor.mask) : bool =
    Tensor.shape a = Tensor.shape b andalso Tensor.toList a = Tensor.toList b

  fun isStatsErr (expectedCode : StatsError.error_code) (ex : exn) : bool =
    case ex of
      StatsError.Error {code, ...} => code = expectedCode
    | _ => false

  fun wrapDiag (f : unit -> unit) : unit =
    f ()
    handle StatsError.Error info => Expect.fail (StatsError.format info)

  fun withTempDir (name : string) (f : string -> unit) : unit =
    let
      val pid = Int.toString (SysWord.toInt (Posix.Process.pidToWord (Posix.ProcEnv.getpid ())))
      val dir = "/tmp/m20b_io_" ^ name ^ "_" ^ pid
    in
      FileIo.removeTree dir;
      FileIo.mkdirs dir;
      (f dir handle ex => (FileIo.removeTree dir; raise ex));
      FileIo.removeTree dir
    end

  fun withLimits (base : StatsLimits.t, upd : {maxSamples : int, maxFeatures : int, maxChains : int, maxDraws : int, maxBytes : IntInf.int, maxJsonDepth : int}) : StatsLimits.t = {
    maxSamples = #maxSamples upd,
    maxFeatures = #maxFeatures upd,
    maxGroups = #maxGroups base,
    maxChains = #maxChains upd,
    maxDraws = #maxDraws upd,
    maxTreeDepth = #maxTreeDepth base,
    maxFormulaDepth = #maxFormulaDepth base,
    maxFormulaTerms = #maxFormulaTerms base,
    maxLag = #maxLag base,
    maxOrder = #maxOrder base,
    maxIter = #maxIter base,
    maxExactStates = #maxExactStates base,
    maxBytes = #maxBytes upd,
    maxJsonDepth = #maxJsonDepth upd
  }

  fun putU32LE (arr : Word8Array.array, off : int, v : int) : unit =
    let val w = Word.fromInt v
    in
      Word8Array.update (arr, off, Word8.fromInt (Word.toInt (Word.andb (w, 0wxFF))));
      Word8Array.update (arr, off + 1, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w8), 0wxFF))));
      Word8Array.update (arr, off + 2, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w16), 0wxFF))));
      Word8Array.update (arr, off + 3, Word8.fromInt (Word.toInt (Word.andb (Word.>> (w, 0w24), 0wxFF))))
    end

  fun putU64LE (arr : Word8Array.array, off : int, v : IntInf.int) : unit =
    let
      val b256 = IntInf.fromInt 256
      fun lp (i, rem) =
        if i >= 8 then ()
        else
          (Word8Array.update (arr, off + i, Word8.fromInt (IntInf.toInt (IntInf.mod (rem, b256))));
           lp (i + 1, IntInf.div (rem, b256)))
    in
      lp (0, v)
    end

  fun mkRstatRaw (metaStr : string, weightsBytes : Word8Vector.vector) : Word8Vector.vector =
    let
      val metaBytes = Byte.stringToBytes metaStr
      val hdr = Word8Array.array (24, 0w0)
      val () =
        (Word8Array.update (hdr, 0, Word8.fromInt (Char.ord #"R"));
         Word8Array.update (hdr, 1, Word8.fromInt (Char.ord #"S"));
         Word8Array.update (hdr, 2, Word8.fromInt (Char.ord #"T"));
         Word8Array.update (hdr, 3, Word8.fromInt (Char.ord #"1"));
         putU32LE (hdr, 4, 1);
         putU64LE (hdr, 8, IntInf.fromInt (Word8Vector.length metaBytes));
         putU64LE (hdr, 16, IntInf.fromInt (Word8Vector.length weightsBytes)))
    in
      Word8Vector.concat [Word8Array.vector hdr, metaBytes, weightsBytes]
    end

  fun coefTableEq (a : Regression.coef_row vector, b : Regression.coef_row vector) : bool =
    Vector.length a = Vector.length b
    andalso Vector.foldli (fn (i, ra, acc) =>
      let val rb = Vector.sub (b, i)
      in
        acc
        andalso #name ra = #name rb
        andalso approx (1.0e~12, #estimate ra, #estimate rb)
        andalso approx (1.0e~12, #se ra, #se rb)
        andalso approx (1.0e~12, #stat ra, #stat rb)
        andalso approx (1.0e~12, #pValue ra, #pValue rb)
        andalso #aliased ra = #aliased rb
      end) true a

  fun idataEqual (a : Mcmc.inference_data, b : Mcmc.inference_data) : bool =
    let
      fun assocMatch ([], []) = true
        | assocMatch ((k1, t1) :: r1, ys) =
            (case List.find (fn (k2, _) => k1 = k2) ys of
               SOME (_, t2) => tensorApprox (1.0e~10, t1, t2) andalso assocMatch (r1, List.filter (fn (k2, _) => k2 <> k1) ys)
             | NONE => false)
        | assocMatch _ = false
      val llEq =
        case (#logLikelihood a, #logLikelihood b) of
          (NONE, NONE) => true
        | (SOME l1, SOME l2) => tensorApprox (1.0e~10, l1, l2)
        | _ => false
      val ssEq =
        case (#sampleStats a, #sampleStats b) of
          (NONE, NONE) => true
        | (SOME s1, SOME s2) =>
            tensorApprox (1.0e~10, #lp s1, #lp s2)
            andalso tensorMaskEq (#divergent s1, #divergent s2)
            andalso tensorApprox (1.0e~10, #energy s1, #energy s2)
            andalso tensorI64Eq (#treeDepth s1, #treeDepth s2)
            andalso tensorApprox (1.0e~10, #acceptStat s1, #acceptStat s2)
            andalso tensorApprox (1.0e~10, #stepSize s1, #stepSize s2)
        | _ => false
    in
      #nChains a = #nChains b
      andalso #nDraws a = #nDraws b
      andalso assocMatch (#posterior a, #posterior b)
      andalso assocMatch (#posteriorPredictive a, #posteriorPredictive b)
      andalso llEq
      andalso ssEq
    end

  fun sampleIdata () : Mcmc.inference_data =
    {
      nChains = 2,
      nDraws = 6,
      posterior = [
        ("mu", Tensor.fromList TensorDtype.f64 ([2, 6], [
          1.1, 1.2, 1.3, 1.4, 1.5, 1.6,
          0.9, 1.0, 1.1, 1.2, 1.3, 1.4
        ])),
        ("beta", Tensor.fromList TensorDtype.f64 ([2, 6, 2], [
          0.1, ~0.1,  0.2, ~0.2,  0.3, ~0.3,  0.4, ~0.4,  0.5, ~0.5,  0.6, ~0.6,
          0.15, ~0.15, 0.25, ~0.25, 0.35, ~0.35, 0.45, ~0.45, 0.55, ~0.55, 0.65, ~0.65
        ]))
      ],
      logLikelihood = SOME (Tensor.fromList TensorDtype.f64 ([2, 6, 3], List.tabulate (36, fn i => ~1.0 - Real.fromInt i * 0.05))),
      posteriorPredictive = [
        ("y_rep", Tensor.fromList TensorDtype.f64 ([2, 6, 3], List.tabulate (36, fn i => Real.fromInt i * 0.1)))
      ],
      sampleStats = SOME {
        lp = Tensor.fromList TensorDtype.f64 ([2, 6], List.tabulate (12, fn i => ~10.0 + Real.fromInt i * 0.25)),
        divergent = Tensor.fromList TensorDtype.bool ([2, 6], List.tabulate (12, fn i => i = 5)),
        energy = Tensor.fromList TensorDtype.f64 ([2, 6], List.tabulate (12, fn i => 12.0 + Real.fromInt i * 0.3)),
        treeDepth = Tensor.fromList TensorDtype.i64 ([2, 6], List.tabulate (12, fn i => Int64.fromInt (2 + (i mod 3)))),
        acceptStat = Tensor.fromList TensorDtype.f64 ([2, 6], List.tabulate (12, fn i => 0.75 + Real.fromInt (i mod 4) * 0.05)),
        stepSize = Tensor.fromList TensorDtype.f64 ([2], [0.12, 0.15])
      }
    }

  (* ---- 1. StatsPersist: All 11 Model Variants + Inspection ---- *)

  fun roundTrip (m : StatsPersist.model) : StatsPersist.model =
    let
      val bytes = StatsPersist.encode m
      val hdr = StatsPersist.inspectHeader StatsLimits.default bytes
      val src = ByteSource.fromBytes bytes
      val hdrSrc = StatsPersist.inspectSource StatsLimits.default src
      val backFromSrc = StatsPersist.readSource StatsLimits.default src
      val () = ByteSource.close src
      val _ = backFromSrc
    in
      check ("inspectHeader/Source match " ^ StatsPersist.modelTypeName m,
        #version hdr = StatsPersist.formatVersion
        andalso #modelType hdr = StatsPersist.modelTypeName m
        andalso #version hdrSrc = #version hdr
        andalso #modelType hdrSrc = #modelType hdr
        andalso not (List.null (#tensors hdr)));
      StatsPersist.decode StatsLimits.default bytes
    end

  fun testPersistAllVariants () =
    withTempDir "persist" (fn dir =>
      let
        (* Regression, GLM, GAM *)
        val linD = StatsDataset.makeLinearInference {
          nSamples = 24, nFeatures = 2, noiseStd = 0.25, colinear = 0.1, seed = 0w11
        }
        val xWithInt = Tensor.concat {axis = 1} [Tensor.ones TensorDtype.f64 [24, 1], #x linD]
        val olsFit = Regression.fitOls {
          x = xWithInt, y = #y linD, weights = NONE, featureNames = NONE,
          covType = Regression.CovHC1, alpha = 0.05
        }
        val yCount = Tensor.fromList TensorDtype.f64 ([24], List.tabulate (24, fn i => Real.fromInt (i mod 5 + 1)))
        val glmFit = Glm.fit {
          family = Glm.FamNegBin NONE, link = Glm.LinkCanonical,
          x = xWithInt, y = yCount, trials = NONE, weights = NONE, offset = NONE, xInflate = NONE,
          featureNames = NONE, covType = Regression.CovClassical, maxIter = 50, tol = 1.0e~8, alpha = 0.05
        }
        val gx = Tensor.linspace {start = 0.0, stop = 1.0, num = 20, endpoint = true}
        val gy = Tensor.fromRealVector ([20], RealVector.tabulate (20, fn i =>
          let val v = Real.fromInt i / 19.0 in Math.sin (3.14159 * v) + 0.05 * Real.fromInt (i mod 3) end))
        val gamFit = Gam.fitGam {
          family = Glm.FamGaussian, link = Glm.LinkCanonical,
          y = gy, xParametric = NONE, parametricNames = NONE,
          smooths = [Gam.Cubic {name = "s(x)", x = gx, k = 5}],
          weights = NONE, offset = NONE, criterion = Gam.CritReml,
          fixedLambda = NONE, maxIter = 50, tol = 1.0e~6, alpha = 0.05
        }

        (* LMER, GLMER *)
        val mixD = StatsDataset.makeMixedData {
          nGroups = 5, nPerGroup = 6, nFeatures = 1,
          randomSlope = false, tau0 = 0.7, tau1 = 0.0, sigma = 0.4, seed = 0w19
        }
        val lmerFit = MixedEffects.fitLmer {
          reml = true, x = #x mixD, y = #y mixD,
          random = [MixedEffects.RandomIntercept {name = "grp", group = #group mixD}],
          weights = NONE, offset = NONE, featureNames = NONE,
          maxIter = 200, tol = 1.0e~6, alpha = 0.05
        }
        val yMixBin = Tensor.fromRealVector ([30], RealVector.tabulate (30, fn i =>
          if Tensor.get (#y mixD, [i]) > 0.0 then 1.0 else 0.0))
        val glmerFit = MixedEffects.fitGlmer {
          family = Glm.FamBinomial, link = Glm.LinkCanonical, nAgq = 1,
          x = #x mixD, y = yMixBin, trials = NONE, weights = NONE, offset = NONE,
          random = [MixedEffects.RandomIntercept {name = "grp", group = #group mixD}],
          featureNames = NONE, maxIter = 100, tol = 1.0e~5, alpha = 0.05
        }

        (* Cox, AFT *)
        val survD = StatsDataset.makeSurvivalData {
          nSamples = 36, nFeatures = 2, censorRate = 0.2,
          baselineRate = 0.1, baselineShape = 1.2, seed = 0w29
        }
        val coxFit = Survival.fitCoxPh {
          time = #time survD, event = #event survD, x = #x survD,
          startTime = NONE, strata = NONE, offset = NONE, weights = NONE, cluster = NONE,
          robust = false, tieMethod = Survival.TieEfron, ridge = 0.0,
          featureNames = NONE, alpha = 0.05, maxIter = 50, tol = 1.0e~8
        }
        val aftFit = Survival.fitAft {
          dist = Survival.AftWeibull, time = #time survD, event = #event survD, x = #x survD,
          offset = NONE, weights = NONE, featureNames = NONE,
          alpha = 0.05, maxIter = 100, tol = 1.0e~8
        }

        (* ARIMA, VAR, GARCH *)
        val arD = StatsDataset.makeArimaSeries {
          n = 60, ar = Vector.fromList [0.5], ma = Vector.fromList [],
          d = 0, sigma = 0.5, mean = 0.5, seed = 0w31
        }
        val arimaFit = TimeSeries.fitArima {order = {p = 1, d = 0, q = 0}, trend = true} (#y arD)
        val varD = StatsDataset.makeVarSeries {n = 50, nVars = 2, lags = 1, seed = 0w37}
        val varFit = TimeSeries.fitVar {
          lags = SOME 1, maxLag = 2, ic = "aic", trend = TimeSeries.TrendConst, exog = NONE
        } (#y varD)
        val gaD = StatsDataset.makeGarchSeries {
          n = 100, omega = 0.1, alpha = Vector.fromList [0.15],
          beta = Vector.fromList [0.75], mu = 0.0, seed = 0w41
        }
        val garchFit = TimeSeries.fitGarch {
          model = TimeSeries.Garch, dist = TimeSeries.InnovNormal,
          p = 1, q = 1, meanOrder = 0, includeMean = true
        } (#y gaD)

        (* InferenceData *)
        val idata = sampleIdata ()
        val rstatPath = dir ^ "/ols.rstat"
        val () = StatsPersist.writeFile (rstatPath, StatsPersist.Ols (StatsPersist.snapshotOls olsFit))
        val hdrFile = StatsPersist.inspectFile StatsLimits.default rstatPath
        val loadedFile = StatsPersist.readFile StatsLimits.default rstatPath
        val idPath = dir ^ "/idata.rstat"
        val () = StatsPersist.writeInferenceDataFile (idPath, idata)
        val idLoaded = StatsPersist.readInferenceDataFile StatsLimits.default idPath
      in
        (case roundTrip (StatsPersist.Ols (StatsPersist.snapshotOls olsFit)) of
           StatsPersist.Ols s2 =>
             let val s1 = StatsPersist.snapshotOls olsFit
                 val s3 = StatsPersist.decodeOls StatsLimits.default (StatsPersist.encodeOls olsFit)
             in
               check ("Ols snapshot round-trip",
                 coefTableEq (#coefTable s1, #coefTable s2)
                 andalso tensorApprox (1.0e~12, #params s1, #params s2)
                 andalso tensorApprox (1.0e~12, #covParams s1, #covParams s2)
                 andalso tensorApprox (1.0e~12, #fittedValues s1, #fittedValues s3)
                 andalso approx (1.0e~12, #rSquared (#summary s1), #rSquared (#summary s2)))
             end
         | _ => check ("Ols tag", false));
        (case roundTrip (StatsPersist.Glm (StatsPersist.snapshotGlm glmFit)) of
           StatsPersist.Glm s2 =>
             let val s1 = StatsPersist.snapshotGlm glmFit
                 val s3 = StatsPersist.decodeGlm StatsLimits.default (StatsPersist.encodeGlm glmFit)
             in
               check ("Glm snapshot round-trip (with NegBin theta)",
                 coefTableEq (#coefTable s1, #coefTable s2)
                 andalso tensorApprox (1.0e~12, #residuals s1, #residuals s3)
                 andalso Option.isSome (#theta (#summary s2))
                 andalso approx (1.0e~12, valOf (#theta (#summary s1)), valOf (#theta (#summary s2))))
             end
         | _ => check ("Glm tag", false));
        (case roundTrip (StatsPersist.Gam (StatsPersist.snapshotGam gamFit)) of
           StatsPersist.Gam s2 =>
             let val s1 = StatsPersist.snapshotGam gamFit
                 val _ = StatsPersist.decodeGam StatsLimits.default (StatsPersist.encodeGam gamFit)
             in
               check ("Gam snapshot round-trip",
                 coefTableEq (#coefTable s1, #coefTable s2)
                 andalso Vector.length (#smoothTable s1) = Vector.length (#smoothTable s2)
                 andalso approx (1.0e~12, #effectiveDf s1, #effectiveDf s2)
                 andalso approx (1.0e~12, #reml (#summary s1), #reml (#summary s2)))
             end
         | _ => check ("Gam tag", false));
        (case roundTrip (StatsPersist.Lmer (StatsPersist.snapshotLmer lmerFit)) of
           StatsPersist.Lmer s2 =>
             let val s1 = StatsPersist.snapshotLmer lmerFit
                 val _ = StatsPersist.decodeLmer StatsLimits.default (StatsPersist.encodeLmer lmerFit)
             in
               check ("Lmer snapshot round-trip",
                 tensorApprox (1.0e~12, #params s1, #params s2)
                 andalso tensorApprox (1.0e~12, #fitted s1, #fitted s2)
                 andalso Vector.length (#randomEffects s1) = Vector.length (#randomEffects s2)
                 andalso approx (1.0e~12, #adjusted (#icc s1), #adjusted (#icc s2)))
             end
         | _ => check ("Lmer tag", false));
        (case roundTrip (StatsPersist.Glmer (StatsPersist.snapshotGlmer glmerFit)) of
           StatsPersist.Glmer s2 =>
             let val s1 = StatsPersist.snapshotGlmer glmerFit
                 val _ = StatsPersist.decodeGlmer StatsLimits.default (StatsPersist.encodeGlmer glmerFit)
             in
               check ("Glmer snapshot round-trip",
                 Vector.length (#fixedEffects s1) = Vector.length (#fixedEffects s2)
                 andalso #n (#summary s1) = #n (#summary s2)
                 andalso approx (1.0e~12, #logLik (#summary s1), #logLik (#summary s2)))
             end
         | _ => check ("Glmer tag", false));
        (case roundTrip (StatsPersist.Cox (StatsPersist.snapshotCox coxFit)) of
           StatsPersist.Cox s2 =>
             let val s1 = StatsPersist.snapshotCox coxFit
                 val _ = StatsPersist.decodeCox StatsLimits.default (StatsPersist.encodeCox coxFit)
             in
               check ("Cox snapshot round-trip",
                 tensorApprox (1.0e~12, #params s1, #params s2)
                 andalso tensorApprox (1.0e~12, #linearPredictors s1, #linearPredictors s2)
                 andalso approx (1.0e~12, #concordance (#summary s1), #concordance (#summary s2)))
             end
         | _ => check ("Cox tag", false));
        (case roundTrip (StatsPersist.Aft (StatsPersist.snapshotAft aftFit)) of
           StatsPersist.Aft s2 =>
             let val s1 = StatsPersist.snapshotAft aftFit
                 val _ = StatsPersist.decodeAft StatsLimits.default (StatsPersist.encodeAft aftFit)
             in
               check ("Aft snapshot round-trip",
                 tensorApprox (1.0e~12, #params s1, #params s2)
                 andalso approx (1.0e~12, #scale s1, #scale s2)
                 andalso approx (1.0e~12, #logLik (#summary s1), #logLik (#summary s2)))
             end
         | _ => check ("Aft tag", false));
        (case roundTrip (StatsPersist.Arima (StatsPersist.snapshotArima arimaFit)) of
           StatsPersist.Arima s2 =>
             let val s1 = StatsPersist.snapshotArima arimaFit
                 val _ = StatsPersist.decodeArima StatsLimits.default (StatsPersist.encodeArima arimaFit)
             in
               check ("Arima snapshot round-trip",
                 tensorApprox (1.0e~12, #ar (#params s1), #ar (#params s2))
                 andalso tensorApprox (1.0e~12, #residuals s1, #residuals s2)
                 andalso approx (1.0e~12, #logLik (#summary s1), #logLik (#summary s2)))
             end
         | _ => check ("Arima tag", false));
        (case roundTrip (StatsPersist.Var (StatsPersist.snapshotVar varFit)) of
           StatsPersist.Var s2 =>
             let val s1 = StatsPersist.snapshotVar varFit
                 val _ = StatsPersist.decodeVar StatsLimits.default (StatsPersist.encodeVar varFit)
             in
               check ("Var snapshot round-trip",
                 tensorApprox (1.0e~12, #coefs (#coefs s1), #coefs (#coefs s2))
                 andalso tensorApprox (1.0e~12, #residuals s1, #residuals s2)
                 andalso #isStable (#summary s1) = #isStable (#summary s2))
             end
         | _ => check ("Var tag", false));
        (case roundTrip (StatsPersist.Garch (StatsPersist.snapshotGarch garchFit)) of
           StatsPersist.Garch s2 =>
             let val s1 = StatsPersist.snapshotGarch garchFit
                 val _ = StatsPersist.decodeGarch StatsLimits.default (StatsPersist.encodeGarch garchFit)
             in
               check ("Garch snapshot round-trip",
                 coefTableEq (#coefTable s1, #coefTable s2)
                 andalso tensorApprox (1.0e~12, #volatility s1, #volatility s2)
                 andalso approx (1.0e~12, #persistence (#summary s1), #persistence (#summary s2)))
             end
         | _ => check ("Garch tag", false));
        (case roundTrip (StatsPersist.InferenceData idata) of
           StatsPersist.InferenceData d2 =>
             let val d3 = StatsPersist.decodeInferenceData StatsLimits.default (StatsPersist.encodeInferenceData idata)
             in
               check ("InferenceData snapshot round-trip",
                 idataEqual (idata, d2) andalso idataEqual (idata, d3) andalso idataEqual (idata, idLoaded))
             end
         | _ => check ("InferenceData tag", false));
        check ("inspectFile and readFile Ols parity",
          #modelType hdrFile = "Ols"
          andalso (case loadedFile of StatsPersist.Ols _ => true | _ => false))
      end)

  (* ---- 2. StatsStanCsv: Streaming Reader/Writer & Array Shapes ---- *)

  fun testStanCsv () =
    withTempDir "stancsv" (fn dir =>
      let
        val csvChain1 =
          "# stan_version_major = 2\n" ^
          "# model = hier_test\n" ^
          "lp__,accept_stat__,stepsize__,treedepth__,n_leapfrog__,divergent__,energy__,mu,theta.1,theta.2,mat.1.1,mat.2.1,mat.1.2,mat.2.2\n" ^
          "# Adaptation terminated\n" ^
          "-10.5,0.92,0.125,3,7,0,12.1,1.0,0.1,0.2,1.0,2.0,3.0,4.0\n" ^
          "-10.2,0.88,0.125,2,3,1,11.8,1.2,0.3,0.4,1.5,2.5,3.5,4.5\n"
        val csvChain2 =
          "# stan_version_major = 2\n" ^
          "# model = hier_test\n" ^
          "lp__,accept_stat__,stepsize__,treedepth__,n_leapfrog__,divergent__,energy__,mu,theta.1,theta.2,mat.1.1,mat.2.1,mat.1.2,mat.2.2\n" ^
          "# Adaptation terminated\n" ^
          "-10.8,0.95,0.140,3,7,0,12.4,0.9,0.2,0.1,1.1,2.1,3.1,4.1\n" ^
          "-10.1,0.91,0.140,3,7,0,11.7,1.3,0.4,0.5,1.6,2.6,3.6,4.6\n"

        val s1 = ByteSource.fromBytes (Byte.stringToBytes csvChain1)
        val parsed1 = StatsStanCsv.readSource StatsLimits.default s1
        val () = ByteSource.close s1

        val sa = ByteSource.fromBytes (Byte.stringToBytes csvChain1)
        val sb = ByteSource.fromBytes (Byte.stringToBytes csvChain2)
        val parsedMulti = StatsStanCsv.readSources StatsLimits.default [sa, sb]
        val () = (ByteSource.close sa; ByteSource.close sb)

        val idMulti = #idata parsedMulti
        fun findVar (nm : string, xs : (string * Tensor.f64) list) : Tensor.f64 =
          #2 (valOf (List.find (fn (k, _) => k = nm) xs))
        val thetaT = findVar ("theta", #posterior idMulti)
        val matT = findVar ("mat", #posterior idMulti)

        (* Write and re-read multi-chain CmdStan CSV files preserving comments *)
        val p1 = dir ^ "/chain1.csv"
        val p2 = dir ^ "/chain2.csv"
        val () = StatsStanCsv.writeStanCsvFiles ([p1, p2], parsedMulti)
        val backMulti = StatsStanCsv.readFiles StatsLimits.default [p1, p2]

        (* Single-chain writeFile / readFile and writeSink *)
        val pSingle = dir ^ "/single.csv"
        val () = StatsStanCsv.writeStanCsvFile (pSingle, parsed1)
        val backSingle = StatsStanCsv.readFile StatsLimits.default pSingle

        (* writeSink test *)
        val sinkPath = dir ^ "/sink.csv"
        val sink = ByteSink.toFile sinkPath
        val () = StatsStanCsv.writeSink {comments = ["sink_test = 1"]} (sink, #idata parsed1)
        val () = ByteSink.close sink
        val backSink = StatsStanCsv.readFile StatsLimits.default sinkPath
      in
        check ("single-chain Stan CSV comments, diagnostics, and shapes",
          List.length (List.hd (#comments parsed1)) = 3
          andalso #nChains (#idata parsed1) = 1
          andalso #nDraws (#idata parsed1) = 2
          andalso Option.isSome (#nLeapfrog parsed1)
          andalso Option.isSome (#stepSizes parsed1)
          andalso Option.isSome (#sampleStats (#idata parsed1)));
        check ("multi-chain Stan CSV param.1.2 tensor shapes and values",
          #nChains idMulti = 2
          andalso #nDraws idMulti = 2
          andalso Tensor.shape thetaT = [2, 2, 2]
          andalso Tensor.shape matT = [2, 2, 2, 2]
          andalso approx (1.0e~12, Tensor.get (matT, [0, 0, 1, 0]), 2.0)
          andalso approx (1.0e~12, Tensor.get (matT, [1, 1, 0, 1]), 3.6));
        check ("Stan CSV writeStanCsvFiles / readFiles round-trip",
          idataEqual (idMulti, #idata backMulti)
          andalso List.length (#comments backMulti) = 2
          andalso idataEqual (#idata parsed1, #idata backSingle)
          andalso #nDraws (#idata backSink) = 2)
      end)

  (* ---- 3. StatsArvizJson: JSON & .npz Round-Trips ---- *)

  fun testArvizJsonAndNpz () =
    withTempDir "arviz" (fn dir =>
      let
        val idata = sampleIdata ()
        val compact = StatsArvizJson.encode idata
        val pretty = StatsArvizJson.encodePretty idata
        val backCompact = StatsArvizJson.decode StatsLimits.default compact
        val backPretty = StatsArvizJson.decode StatsLimits.default pretty

        val jsonPath = dir ^ "/idata.json"
        val () = StatsArvizJson.writeFile (jsonPath, idata)
        val backFile = StatsArvizJson.readFile StatsLimits.default jsonPath

        val bundleComp = StatsArvizJson.encodeNpz {compress = true} idata
        val bundleRaw = StatsArvizJson.encodeNpz {compress = false} idata
        val backComp = StatsArvizJson.decodeNpz StatsLimits.default bundleComp
        val backRaw = StatsArvizJson.decodeNpz StatsLimits.default bundleRaw

        val pairPaths = {jsonPath = dir ^ "/meta.json", npzPath = dir ^ "/data.npz"}
        val () = StatsArvizJson.writeNpzFiles {compress = true} (pairPaths, idata)
        val backPair = StatsArvizJson.readNpzFiles StatsLimits.default pairPaths

        val archBytes = StatsArvizJson.encodeArchive {compress = true} idata
        val backArch = StatsArvizJson.decodeArchive StatsLimits.default archBytes
        val archPath = dir ^ "/archive.npz"
        val () = StatsArvizJson.writeArchiveFile {compress = false} (archPath, idata)
        val backArchFile = StatsArvizJson.readArchiveFile StatsLimits.default archPath
      in
        check ("ArviZ JSON compact, pretty, and file round-trip parity",
          idataEqual (idata, backCompact)
          andalso idataEqual (idata, backPretty)
          andalso idataEqual (idata, backFile));
        check ("ArviZ JSON+NPZ compressed, uncompressed, and file pair parity",
          idataEqual (idata, backComp)
          andalso idataEqual (idata, backRaw)
          andalso idataEqual (idata, backPair));
        check ("ArviZ self-contained NPZ archive round-trip parity",
          idataEqual (idata, backArch)
          andalso idataEqual (idata, backArchFile))
      end)

  (* ---- 4. StatsError Limit & Format Checks ---- *)

  fun testIoErrorsAndLimits () =
    let
      val lim = StatsLimits.default
      val idata = sampleIdata ()
      val rstatBytes = StatsPersist.encode (StatsPersist.InferenceData idata)
      val arvizJson = StatsArvizJson.encode idata

      val tightBytesLim = withLimits (lim, {
        maxSamples = #maxSamples lim, maxFeatures = #maxFeatures lim,
        maxChains = #maxChains lim, maxDraws = #maxDraws lim,
        maxBytes = IntInf.fromInt 16, maxJsonDepth = #maxJsonDepth lim
      })
      val tightChainLim = withLimits (lim, {
        maxSamples = #maxSamples lim, maxFeatures = #maxFeatures lim,
        maxChains = 1, maxDraws = #maxDraws lim,
        maxBytes = #maxBytes lim, maxJsonDepth = #maxJsonDepth lim
      })
      val tightDrawLim = withLimits (lim, {
        maxSamples = #maxSamples lim, maxFeatures = #maxFeatures lim,
        maxChains = #maxChains lim, maxDraws = 2,
        maxBytes = #maxBytes lim, maxJsonDepth = #maxJsonDepth lim
      })
      val tightFeatLim = withLimits (lim, {
        maxSamples = #maxSamples lim, maxFeatures = 2,
        maxChains = #maxChains lim, maxDraws = #maxDraws lim,
        maxBytes = #maxBytes lim, maxJsonDepth = #maxJsonDepth lim
      })
      val tightDepthLim = withLimits (lim, {
        maxSamples = #maxSamples lim, maxFeatures = #maxFeatures lim,
        maxChains = #maxChains lim, maxDraws = #maxDraws lim,
        maxBytes = #maxBytes lim, maxJsonDepth = 2
      })

      val rstatDrawsBomb = mkRstatRaw (
        "{\"format\":\"rstat\",\"model_type\":\"InferenceData\",\"params\":{\"n_chains\":2,\"n_draws\":1000000000},\"version\":1}",
        Word8Vector.fromList [])
      val rstatChainsBomb = mkRstatRaw (
        "{\"format\":\"rstat\",\"model_type\":\"InferenceData\",\"params\":{\"n_chains\":100000,\"n_draws\":4},\"version\":1}",
        Word8Vector.fromList [])

      val nanIdata : Mcmc.inference_data = {
        nChains = 1, nDraws = 2,
        posterior = [("mu", Tensor.fromList TensorDtype.f64 ([1, 2], [1.0, 0.0 / 0.0]))],
        logLikelihood = NONE, posteriorPredictive = [], sampleStats = NONE
      }

      fun rebuildRstat (bytes : Word8Vector.vector, mutMeta : Json.value -> Json.value,
                        mutTensors : (string * DynTensor.t) list -> (string * DynTensor.t) list) : Word8Vector.vector =
        let
          val metaLen = IntInf.toInt (Binary.getU64LE (bytes, 8))
          val weightsLen = IntInf.toInt (Binary.getU64LE (bytes, 16))
          val metaBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 24, SOME metaLen))
          val metaJson = Json.parseBytes JsonConfig.default metaBytes
          val newMetaStr = Json.encodeCanonical (mutMeta metaJson)
          val wBytes = Word8VectorSlice.vector (Word8VectorSlice.slice (bytes, 24 + metaLen, SOME weightsLen))
          val decodedSt = TensorSafetensors.decode TensorError.defaultLimits wBytes
          val newWBytes = TensorSafetensors.encode {
            metadata = #metadata decodedSt,
            tensors = mutTensors (#tensors decodedSt)
          }
        in
          mkRstatRaw (newMetaStr, newWBytes)
        end

      fun replaceTensor (name : string, newT : DynTensor.t) (ts : (string * DynTensor.t) list) =
        List.map (fn (k, v) => if k = name then (k, newT) else (k, v)) ts

      fun setParamField (key : string, v : Json.value) (root : Json.value) : Json.value =
        case Json.toObject root of
          SOME fs =>
            Json.Object (List.map (fn (k, fv) =>
              if k = "params" then
                (case Json.toObject fv of
                   SOME pfs => (k, Json.Object (List.map (fn (pk, pv) => if pk = key then (pk, v) else (pk, pv)) pfs))
                 | NONE => (k, fv))
              else (k, fv)) fs)
        | NONE => root

      val survD = StatsDataset.makeSurvivalData {
        nSamples = 20, nFeatures = 2, censorRate = 0.2,
        baselineRate = 0.1, baselineShape = 1.2, seed = 0w29
      }
      val aftBytes = StatsPersist.encodeAft (Survival.fitAft {
        dist = Survival.AftWeibull, time = #time survD, event = #event survD, x = #x survD,
        offset = NONE, weights = NONE, featureNames = NONE,
        alpha = 0.05, maxIter = 100, tol = 1.0e~8
      })
      val aftBadCov = rebuildRstat (aftBytes, fn j => j,
        replaceTensor ("cov_params", DynTensor.F64 (Tensor.zeros TensorDtype.f64 [1, 1])))

      val arD = StatsDataset.makeArimaSeries {
        n = 30, ar = Vector.fromList [0.5], ma = Vector.fromList [],
        d = 0, sigma = 0.5, mean = 0.5, seed = 0w31
      }
      val arimaBytes = StatsPersist.encodeArima (TimeSeries.fitArima {
        order = {p = 1, d = 0, q = 0}, trend = true
      } (#y arD))
      val arimaBadResid = rebuildRstat (arimaBytes, fn j => j,
        replaceTensor ("residuals", DynTensor.F64 (Tensor.zeros TensorDtype.f64 [5])))
      val arimaBadFitted = rebuildRstat (arimaBytes, fn j => j,
        replaceTensor ("fitted", DynTensor.F64 (Tensor.zeros TensorDtype.f64 [5])))

      val gaD = StatsDataset.makeGarchSeries {
        n = 60, omega = 0.1, alpha = Vector.fromList [0.15],
        beta = Vector.fromList [0.75], mu = 0.0, seed = 0w41
      }
      val garchBytes = StatsPersist.encodeGarch (TimeSeries.fitGarch {
        model = TimeSeries.Garch, dist = TimeSeries.InnovNormal,
        p = 1, q = 1, meanOrder = 0, includeMean = true
      } (#y gaD))
      val garchBadCoefLen = rebuildRstat (garchBytes,
        setParamField ("coef_names", Json.Array [Json.String "only_one"]),
        fn ts => replaceTensor ("coef_aliased", DynTensor.U8 (Tensor.zeros TensorDtype.u8 [1]))
                   (replaceTensor ("coef_values", DynTensor.F64 (Tensor.zeros TensorDtype.f64 [1, 6])) ts))
      val garchBadQmlLen = rebuildRstat (garchBytes,
        setParamField ("qml_coef_names", Json.Array [Json.String "only_one"]),
        fn ts => replaceTensor ("qml_coef_aliased", DynTensor.U8 (Tensor.zeros TensorDtype.u8 [1]))
                   (replaceTensor ("qml_coef_values", DynTensor.F64 (Tensor.zeros TensorDtype.f64 [1, 6])) ts))
      val garchBadCoefShape = rebuildRstat (garchBytes, fn j => j,
        replaceTensor ("coef_values", DynTensor.F64 (Tensor.zeros TensorDtype.f64 [1, 6])))
      val garchBadQmlShape = rebuildRstat (garchBytes, fn j => j,
        replaceTensor ("qml_coef_values", DynTensor.F64 (Tensor.zeros TensorDtype.f64 [1, 6])))

      val smallIdata : Mcmc.inference_data = {
        nChains = 2, nDraws = 3,
        posterior = [("mu", Tensor.fromList TensorDtype.f64 ([2, 3], [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]))],
        logLikelihood = NONE, posteriorPredictive = [], sampleStats = NONE
      }
      val smallNpz = #npz (StatsArvizJson.encodeNpz {compress = false} smallIdata)
      val stanBadDiagCases = [
        ("Stan CSV treedepth__ 1e20 -> InvalidFormat", "treedepth__,mu\n1e20,1.0\n"),
        ("Stan CSV treedepth__ 2^63 -> InvalidFormat", "treedepth__,mu\n9223372036854775808,1.0\n"),
        ("Stan CSV n_leapfrog__ 1e20 -> InvalidFormat", "n_leapfrog__,mu\n1e20,1.0\n"),
        ("Stan CSV n_leapfrog__ 2^63 -> InvalidFormat", "n_leapfrog__,mu\n9223372036854775808,1.0\n"),
        ("Stan CSV divergent__ -1 -> InvalidFormat", "divergent__,mu\n-1,1.0\n"),
        ("Stan CSV divergent__ 2.5 -> InvalidFormat", "divergent__,mu\n2.5,1.0\n"),
        ("Stan CSV divergent__ 0.5 -> InvalidFormat", "divergent__,mu\n0.5,1.0\n")
      ]
      val npzMismatchCases = [
        ("ArviZ decodeNpz n_chains mismatch -> ShapeMismatch",
         "{\"format\":\"arviz-npz\",\"version\":1,\"n_chains\":3,\"n_draws\":3}"),
        ("ArviZ decodeNpz n_draws mismatch -> ShapeMismatch",
         "{\"format\":\"arviz-npz\",\"version\":1,\"n_chains\":2,\"n_draws\":5}"),
        ("ArviZ decodeNpz data_vars.mu.shape mismatch -> ShapeMismatch",
         "{\"format\":\"arviz-npz\",\"version\":1,\"n_chains\":2,\"n_draws\":3,\"posterior\":{\"data_vars\":{\"mu\":{\"shape\":[2,4]}}}}")
      ]
      val persistShapeCases = [
        ("rstat Aft cov_params shape mismatch -> ShapeMismatch", aftBadCov),
        ("rstat Arima residuals shape mismatch -> ShapeMismatch", arimaBadResid),
        ("rstat Arima fitted shape mismatch -> ShapeMismatch", arimaBadFitted),
        ("rstat Garch coef length mismatch -> ShapeMismatch", garchBadCoefLen),
        ("rstat Garch qml_coef length mismatch -> ShapeMismatch", garchBadQmlLen),
        ("rstat Garch coef_values tensor shape mismatch -> ShapeMismatch", garchBadCoefShape),
        ("rstat Garch qml_coef_values tensor shape mismatch -> ShapeMismatch", garchBadQmlShape)
      ]
    in
      (* StatsPersist errors *)
      Expect.raises ("rstat bad magic -> InvalidFormat", isStatsErr StatsError.InvalidFormat,
        fn () => StatsPersist.decode lim (Byte.stringToBytes "BAD!000000000000000000000000"));
      Expect.raises ("rstat maxBytes -> LimitExceeded", isStatsErr StatsError.LimitExceeded,
        fn () => StatsPersist.decode tightBytesLim rstatBytes);
      Expect.raises ("rstat n_draws bomb inspectHeader -> LimitExceeded", isStatsErr StatsError.LimitExceeded,
        fn () => StatsPersist.inspectHeader lim rstatDrawsBomb);
      Expect.raises ("rstat n_chains bomb inspectHeader -> LimitExceeded", isStatsErr StatsError.LimitExceeded,
        fn () => StatsPersist.inspectHeader lim rstatChainsBomb);
      Expect.raises ("rstat maxChains -> LimitExceeded", isStatsErr StatsError.LimitExceeded,
        fn () => StatsPersist.inspectHeader tightChainLim rstatBytes);
      Expect.raises ("rstat maxJsonDepth -> LimitExceeded", isStatsErr StatsError.LimitExceeded,
        fn () => StatsPersist.inspectHeader tightDepthLim rstatBytes);
      Expect.raises ("rstat wrong model type decodeOls -> InvalidFormat", isStatsErr StatsError.InvalidFormat,
        fn () => StatsPersist.decodeOls lim rstatBytes);
      Expect.raises ("rstat encode NaN -> NonFiniteInput", isStatsErr StatsError.NonFiniteInput,
        fn () => StatsPersist.encode (StatsPersist.InferenceData nanIdata));
      List.app (fn (label, payload) =>
        Expect.raises (label, isStatsErr StatsError.ShapeMismatch,
          fn () => StatsPersist.decode lim payload)) persistShapeCases;

      (* StatsStanCsv errors *)
      Expect.raises ("Stan CSV empty -> EmptyData", isStatsErr StatsError.EmptyData,
        fn () => StatsStanCsv.readSource lim (ByteSource.fromBytes (Byte.stringToBytes "# comment\n\n")));
      Expect.raises ("Stan CSV NaN draw -> NonFiniteInput", isStatsErr StatsError.NonFiniteInput,
        fn () => StatsStanCsv.readSource lim (ByteSource.fromBytes (Byte.stringToBytes "mu\nNaN\n")));
      Expect.raises ("Stan CSV Inf draw -> NonFiniteInput", isStatsErr StatsError.NonFiniteInput,
        fn () => StatsStanCsv.readSource lim (ByteSource.fromBytes (Byte.stringToBytes "mu\ninf\n")));
      Expect.raises ("Stan CSV truncated row -> InvalidFormat", isStatsErr StatsError.InvalidFormat,
        fn () => StatsStanCsv.readSource lim (ByteSource.fromBytes (Byte.stringToBytes "a,b\n1.0\n")));
      Expect.raises ("Stan CSV maxFeatures -> LimitExceeded", isStatsErr StatsError.LimitExceeded,
        fn () => StatsStanCsv.readSource tightFeatLim (ByteSource.fromBytes (Byte.stringToBytes "a,b,c\n1.0,2.0,3.0\n")));
      Expect.raises ("Stan CSV maxDraws -> LimitExceeded", isStatsErr StatsError.LimitExceeded,
        fn () => StatsStanCsv.readSource tightDrawLim (ByteSource.fromBytes (Byte.stringToBytes "a\n1\n2\n3\n")));
      Expect.raises ("Stan CSV chain header mismatch -> ShapeMismatch", isStatsErr StatsError.ShapeMismatch,
        fn () => StatsStanCsv.readSources lim [
          ByteSource.fromBytes (Byte.stringToBytes "a\n1.0\n"),
          ByteSource.fromBytes (Byte.stringToBytes "b\n1.0\n")
        ]);
      List.app (fn (label, csvStr) =>
        Expect.raises (label, isStatsErr StatsError.InvalidFormat,
          fn () => StatsStanCsv.readSource lim (ByteSource.fromBytes (Byte.stringToBytes csvStr)))) stanBadDiagCases;

      (* StatsArvizJson errors *)
      Expect.raises ("ArviZ malformed JSON -> InvalidFormat", isStatsErr StatsError.InvalidFormat,
        fn () => StatsArvizJson.decode lim "{bad");
      Expect.raises ("ArviZ missing posterior -> InvalidFormat", isStatsErr StatsError.InvalidFormat,
        fn () => StatsArvizJson.decode lim "{\"other\":{}}");
      Expect.raises ("ArviZ maxJsonDepth -> LimitExceeded", isStatsErr StatsError.LimitExceeded,
        fn () => StatsArvizJson.decode tightDepthLim arvizJson);
      Expect.raises ("ArviZ maxChains -> LimitExceeded", isStatsErr StatsError.LimitExceeded,
        fn () => StatsArvizJson.decode tightChainLim arvizJson);
      Expect.raises ("ArviZ maxDraws -> LimitExceeded", isStatsErr StatsError.LimitExceeded,
        fn () => StatsArvizJson.decode tightDrawLim arvizJson);
      Expect.raises ("ArviZ maxBytes -> LimitExceeded", isStatsErr StatsError.LimitExceeded,
        fn () => StatsArvizJson.decode tightBytesLim arvizJson);
      Expect.raises ("ArviZ 1e500 overflow draw -> NonFiniteInput", isStatsErr StatsError.NonFiniteInput,
        fn () => StatsArvizJson.decode lim
          "{\"posterior\":{\"data_vars\":{\"mu\":{\"dims\":[\"chain\",\"draw\"],\"data\":[[1.0,1e500]]}}}}");
      Expect.raises ("ArviZ bare NaN draw -> InvalidFormat", isStatsErr StatsError.InvalidFormat,
        fn () => StatsArvizJson.decode lim
          "{\"posterior\":{\"data_vars\":{\"mu\":{\"dims\":[\"chain\",\"draw\"],\"data\":[[1.0,NaN]]}}}}");
      Expect.raises ("ArviZ encode NaN -> NonFiniteInput", isStatsErr StatsError.NonFiniteInput,
        fn () => StatsArvizJson.encode nanIdata);
      Expect.raises ("ArviZ decodeArchive invalid zip -> InvalidFormat", isStatsErr StatsError.InvalidFormat,
        fn () => StatsArvizJson.decodeArchive lim (Byte.stringToBytes "NOT_A_ZIP"));
      List.app (fn (label, metaStr) =>
        Expect.raises (label, isStatsErr StatsError.ShapeMismatch,
          fn () => StatsArvizJson.decodeNpz lim {json = metaStr, npz = smallNpz})) npzMismatchCases
    end

  fun testHardeningRegressions () =
    withTempDir "hardening" (fn dir =>
      let
        val lim = StatsLimits.default
        val tightFeatLim = withLimits (lim, {
          maxSamples = #maxSamples lim, maxFeatures = 2,
          maxChains = #maxChains lim, maxDraws = #maxDraws lim,
          maxBytes = #maxBytes lim, maxJsonDepth = #maxJsonDepth lim
        })

        (* 1. StatsPersist hardening *)
        val dupKeyRstat = mkRstatRaw (
          "{\"format\":\"rstat\",\"model_type\":\"InferenceData\",\"params\":{\"n_chains\":1,\"n_chains\":2,\"n_draws\":1},\"version\":1}",
          Word8Vector.fromList [])
        val lyingOlsSt = TensorSafetensors.encode {
          metadata = [],
          tensors = [
            ("params", DynTensor.F64 (Tensor.zeros TensorDtype.f64 [10]))
          ]
        }
        val lyingOlsRstat = mkRstatRaw (
          "{\"format\":\"rstat\",\"model_type\":\"Ols\",\"params\":{\"n_samples\":5,\"n_features\":1},\"version\":1}",
          lyingOlsSt)
        val dupPostSt = TensorSafetensors.encode {
          metadata = [],
          tensors = [
            ("posterior/mu", DynTensor.F64 (Tensor.ones TensorDtype.f64 [1, 2]))
          ]
        }
        val dupPostRstat = mkRstatRaw (
          "{\"format\":\"rstat\",\"model_type\":\"InferenceData\",\"params\":{\"n_chains\":1,\"n_draws\":2,\"n_features\":2,\"posterior_names\":[\"mu\",\"mu\"],\"posterior_predictive_names\":[],\"has_log_likelihood\":false,\"has_sample_stats\":false},\"version\":1}",
          dupPostSt)

        (* 2. StatsStanCsv hardening: 1.e5, tilde rejection, huge grid overflow, multi-chunk line, newline comment *)
        val csv1e5 = "mu,tau\n1.e5,2.\n-3.e-2,+4.E1\n"
        val s1e5 = ByteSource.fromBytes (Byte.stringToBytes csv1e5)
        val p1e5 = StatsStanCsv.readSource lim s1e5
        val () = ByteSource.close s1e5
        val mu1e5 = #2 (valOf (List.find (fn (k, _) => k = "mu") (#posterior (#idata p1e5))))
        val tau1e5 = #2 (valOf (List.find (fn (k, _) => k = "tau") (#posterior (#idata p1e5))))

        val gridOverflowCsv = "x.1.1,x.1000000000.1000000000\n1.0,2.0\n"
        val bigCols = 5000
        val bigHdr = String.concatWith "," (List.tabulate (bigCols, fn i => "param_" ^ Int.toString i))
        val bigRow = String.concatWith "," (List.tabulate (bigCols, fn _ => "1.25"))
        val bigSrc = ByteSource.fromBytes (Byte.stringToBytes (bigHdr ^ "\n" ^ bigRow ^ "\n"))
        val bigParsed = StatsStanCsv.readSource lim bigSrc
        val () = ByteSource.close bigSrc

        val oneIdata : Mcmc.inference_data = {
          nChains = 1, nDraws = 2,
          posterior = [("mu", Tensor.fromList TensorDtype.f64 ([1, 2], [1.0, 2.0]))],
          logLikelihood = NONE, posteriorPredictive = [], sampleStats = NONE
        }
        val cmtPath = dir ^ "/cmt.csv"
        val () = StatsStanCsv.writeFile {comments = ["line1\ninjected,header"]} (cmtPath, oneIdata)
        val backCmt = StatsStanCsv.readFile lim cmtPath

        val badParamIdata : Mcmc.inference_data = {
          nChains = 1, nDraws = 2,
          posterior = [("a,b", Tensor.fromList TensorDtype.f64 ([1, 2], [1.0, 2.0]))],
          logLikelihood = NONE, posteriorPredictive = [], sampleStats = NONE
        }

        (* 3. StatsArvizJson hardening *)
        val arvizDupKey =
          "{\"posterior\":{\"data_vars\":{\"mu\":{\"dims\":[\"chain\",\"draw\"],\"data\":[[1.0,2.0]]},\"mu\":{\"dims\":[\"chain\",\"draw\"],\"data\":[[3.0,4.0]]}}}}"
        val arvizConflictAlias =
          "{\"posterior\":{\"data_vars\":{\"mu\":{\"dims\":[\"chain\",\"draw\"],\"data\":[[1.0,2.0]]}}}," ^
          "\"sample_stats\":{\"data_vars\":{\"diverging\":{\"dims\":[\"chain\",\"draw\"],\"data\":[[false,true]]}," ^
          "\"divergent\":{\"dims\":[\"chain\",\"draw\"],\"data\":[[true,false]]}}}}"
        val bundle1 = StatsArvizJson.encodeNpz {compress = false} oneIdata
        val halfBytesLim = withLimits (lim, {
          maxSamples = #maxSamples lim, maxFeatures = #maxFeatures lim,
          maxChains = #maxChains lim, maxDraws = #maxDraws lim,
          maxBytes = IntInf.fromInt (Int.max (String.size (#json bundle1), Word8Vector.length (#npz bundle1)) + 1),
          maxJsonDepth = #maxJsonDepth lim
        })
      in
        Expect.raises ("StatsPersist rejects duplicate JSON keys", isStatsErr StatsError.InvalidFormat,
          fn () => StatsPersist.decode lim dupKeyRstat);
        Expect.raises ("StatsPersist enforces maxFeatures on params tensor pre-decode", isStatsErr StatsError.LimitExceeded,
          fn () => StatsPersist.inspectHeader tightFeatLim lyingOlsRstat);
        Expect.raises ("StatsPersist rejects duplicate posterior_names", isStatsErr StatsError.InvalidFormat,
          fn () => StatsPersist.decode lim dupPostRstat);
        check ("StatsStanCsv parses 1.e5, 2., -3.e-2, +4.E1 accurately",
          approx (1.0e~9, Tensor.get (mu1e5, [0, 0]), 100000.0)
          andalso approx (1.0e~9, Tensor.get (tau1e5, [0, 0]), 2.0)
          andalso approx (1.0e~9, Tensor.get (mu1e5, [0, 1]), ~0.03)
          andalso approx (1.0e~9, Tensor.get (tau1e5, [0, 1]), 40.0));
        Expect.raises ("StatsStanCsv rejects SML tilde draw", isStatsErr StatsError.InvalidFormat,
          fn () => StatsStanCsv.readSource lim (ByteSource.fromBytes (Byte.stringToBytes "mu\n~1.5\n")));
        Expect.raises ("StatsStanCsv rejects incomplete huge index grid without Overflow", isStatsErr StatsError.InvalidFormat,
          fn () => StatsStanCsv.readSource lim (ByteSource.fromBytes (Byte.stringToBytes gridOverflowCsv)));
        check ("StatsStanCsv streams multi-chunk long line cleanly",
          List.length (#paramNames bigParsed) = bigCols andalso #nDraws (#idata bigParsed) = 1);
        check ("StatsStanCsv sanitizes embedded newline in comments on write",
          idataEqual (oneIdata, #idata backCmt) andalso List.length (List.hd (#comments backCmt)) = 2);
        Expect.raises ("StatsStanCsv write rejects comma in parameter name", isStatsErr StatsError.InvalidInput,
          fn () => StatsStanCsv.writeFile {comments = []} (dir ^ "/bad.csv", badParamIdata));
        Expect.raises ("StatsArvizJson rejects duplicate JSON keys", isStatsErr StatsError.InvalidFormat,
          fn () => StatsArvizJson.decode lim arvizDupKey);
        Expect.raises ("StatsArvizJson rejects conflicting sample_stats aliases", isStatsErr StatsError.InvalidFormat,
          fn () => StatsArvizJson.decode lim arvizConflictAlias);
        Expect.raises ("StatsArvizJson decodeNpz rejects bad format field", isStatsErr StatsError.InvalidFormat,
          fn () => StatsArvizJson.decodeNpz lim {json = "{\"format\":\"wrong\",\"version\":1}", npz = #npz bundle1});
        Expect.raises ("StatsArvizJson decodeNpz enforces combined json+npz maxBytes", isStatsErr StatsError.LimitExceeded,
          fn () => StatsArvizJson.decodeNpz halfBytesLim bundle1)
      end)

  val tests =
    Test.describe "stats/io"
      [Test.it "persist-all-11-variants" (fn () => wrapDiag testPersistAllVariants),
       Test.it "stan-csv-streaming" (fn () => wrapDiag testStanCsv),
       Test.it "arviz-json-and-npz" (fn () => wrapDiag testArvizJsonAndNpz),
       Test.it "io-errors-and-limits" (fn () => wrapDiag testIoErrorsAndLimits),
       Test.it "hardening-regressions" (fn () => wrapDiag testHardeningRegressions)]
end

structure StatsIoTestsMain =
  Main (struct val name = "stats/io" val tests = StatsIoTests.tests end)
val () = StatsIoTestsMain.main ()
