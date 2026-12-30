(* libraries: test/unit collections random tensor math/float stats/core autograd stats *)
(* Unit tests for HypothesisTest, Resample, and Power. *)
structure StatsHypothesisResamplePowerTests =
struct
  val check = Expect.that

  fun approx (eps : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b andalso Real.abs (a - b) <= eps

  fun pureRelApprox (tol : real, a : real, b : real) : bool =
    Real.isFinite a andalso Real.isFinite b
    andalso Real.abs (a - b) <= tol * Real.abs b

  fun containsSub (needle : string) (haystack : string) : bool =
    let
      val nLen = String.size needle
      val hLen = String.size haystack
      fun lp i =
        if i + nLen > hLen then false
        else if String.substring (haystack, i, nLen) = needle then true
        else lp (i + 1)
    in
      if nLen = 0 then true else lp 0
    end

  fun isStatsErr (expectedCode : StatsError.error_code) (ex : exn) : bool =
    case ex of
      StatsError.Error {code, ...} => code = expectedCode
    | _ => false

  fun testParametricAndAnova () =
    let
      val xs = Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0]
      val ys = Vector.fromList [3.0, 4.0, 5.0, 6.0, 7.0]
      val ysP = Vector.fromList [2.8, 4.1, 4.9, 6.2, 7.0]
      val t1 = HypothesisTest.tTestOneSample {mu = 3.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided} xs
      val t2Eq = HypothesisTest.tTestTwoSample {mu = 0.0, equalVar = true, confLevel = 0.95, alternative = HypothesisTest.TwoSided} (xs, ys)
      val t2W = HypothesisTest.tTestTwoSample {mu = 0.0, equalVar = false, confLevel = 0.95, alternative = HypothesisTest.Less} (xs, ys)
      val tP = HypothesisTest.tTestPaired {mu = ~2.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided} (xs, ysP)
      val z1 = HypothesisTest.zTestOneSample {mu = 3.0, sigma = 1.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided} xs
      val z2 = HypothesisTest.zTestTwoSample {mu = 0.0, sigmaX = 1.0, sigmaY = 1.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided} (xs, ys)

      val atm = StatsDataset.nistAtmWtAg ()
      val atmGroups = Vector.map (fn rv => Vector.tabulate (RealVector.length rv, fn i => RealVector.sub (rv, i))) (#groups atm)
      val aAtm = HypothesisTest.anovaOneWay atmGroups
      val g1 = Vector.fromList [2.0, 3.0, 4.0, 5.0]
      val g2 = Vector.fromList [6.0, 7.0, 8.0, 9.0, 10.0]
      val g3 = Vector.fromList [11.0, 12.0, 13.0, 14.0]
      val groups = Vector.fromList [g1, g2, g3]
      val a1 = HypothesisTest.anovaOneWay groups
      val aW = HypothesisTest.anovaWelch groups
      val tukey = HypothesisTest.tukeyHsd {confLevel = 0.95} groups
      val dunnett = HypothesisTest.dunnettTest {control = 0, confLevel = 0.95, alternative = HypothesisTest.TwoSided} groups
      val gh = HypothesisTest.gamesHowell {confLevel = 0.95} groups

      (* Factorial 2x2 unbalanced ANOVA *)
      val facData = {
        y = Vector.fromList [5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 12.0, 13.0, 14.0],
        factors = Vector.fromList [
          Vector.fromList [0, 0, 0, 0, 1, 1, 1, 1, 1],
          Vector.fromList [0, 0, 1, 1, 0, 0, 1, 1, 1]
        ]
      }
      val f1 = HypothesisTest.anovaFactorial {ssType = HypothesisTest.TypeI} facData
      val f2 = HypothesisTest.anovaFactorial {ssType = HypothesisTest.TypeII} facData
      val f3 = HypothesisTest.anovaFactorial {ssType = HypothesisTest.TypeIII} facData

      (* Repeated measures ANOVA *)
      val rmMat = Vector.fromList [
        Vector.fromList [4.0, 6.0, 9.0],
        Vector.fromList [5.0, 7.0, 10.0],
        Vector.fromList [3.0, 5.0, 8.0],
        Vector.fromList [6.0, 8.0, 11.0],
        Vector.fromList [4.0, 7.0, 10.0]
      ]
      val rm = HypothesisTest.anovaRepeatedMeasures rmMat
    in
      check ("One-sample, two-sample, paired t & z tests",
        approx (1.0e~12, #pValue t1, 1.0)
        andalso approx (1.0e~12, #statistic t1, 0.0)
        andalso #pValue t2Eq < 0.1
        andalso #pValue t2W < 0.05
        andalso #pValue tP > 0.99
        andalso approx (1.0e~12, #pValue z1, 1.0)
        andalso #pValue z2 < 0.01);
      check ("NIST AtmWtAg one-way ANOVA parity",
        approx (1.0e~6, #statistic aAtm, #fStat atm));
      check ("ANOVA Welch & Post-hoc Tukey/Dunnett/Games-Howell",
        #pValue a1 < 1.0e~3 andalso #pValue aW < 1.0e~3
        andalso Vector.length tukey = 3
        andalso Vector.length dunnett = 2
        andalso Vector.length gh = 3
        andalso Vector.all (fn r => #pValue r < 0.05) tukey);
      check ("Factorial ANOVA Type I/II/III",
        Vector.length (#rows f1) = 3
        andalso Vector.length (#rows f2) = 3
        andalso Vector.length (#rows f3) = 3
        andalso #residualDf f3 = 5);
      check ("Repeated-measures ANOVA with GG & HF",
        #fStat rm > 20.0 andalso #pValue rm < 1.0e~3
        andalso #ggEpsilon rm > 0.5 andalso #ggEpsilon rm <= 1.0
        andalso #hfEpsilon rm >= #ggEpsilon rm);
      (* Regression: anovaFactorial shift-invariant (zero cancellation) & unbalanced Dunnett accuracy *)
      let
        val facShifted = {
          y = Vector.map (fn v => v + 1.0e6) (#y facData),
          factors = #factors facData
        }
        val f1S = HypothesisTest.anovaFactorial {ssType = HypothesisTest.TypeI} facShifted
        val f3S = HypothesisTest.anovaFactorial {ssType = HypothesisTest.TypeIII} facShifted
        fun rowsClose (r1, r2) =
          Vector.length r1 = Vector.length r2
          andalso Vector.foldli (fn (i, a, acc) =>
            let val b = Vector.sub (r2, i)
            in acc andalso approx (1.0e~7, #sumSq a, #sumSq b)
               andalso approx (1.0e~7, #fStat a, #fStat b)
            end) true r1
        val dCtrl = Vector.fromList [1.0, 2.0, 3.0]
        val dT1 = Vector.tabulate (40, fn i => if i mod 2 = 0 then 2.0 else 4.0)
        val dT2 = Vector.tabulate (40, fn i => if i mod 2 = 0 then 4.0 else 6.0)
        val dUnbal = HypothesisTest.dunnettTest {
          control = 0, confLevel = 0.95, alternative = HypothesisTest.TwoSided
        } (Vector.fromList [dCtrl, dT1, dT2])
        val d0 = Vector.sub (dUnbal, 0)
        val d1 = Vector.sub (dUnbal, 1)
      in
        check ("Factorial ANOVA Type I/III shift invariance (y + 1e6)",
          rowsClose (#rows f1, #rows f1S)
          andalso rowsClose (#rows f3, #rows f3S)
          andalso approx (1.0e~7, #residualSs f3, #residualSs f3S));
        check ("Dunnett unbalanced groups (lambda = 0.9645) exact quadrature parity",
          approx (1.0e~6, #statistic d0, 1.6500399573)
          andalso approx (1.0e~6, #pValue d0, 0.1337302102)
          andalso approx (1.0e~6, #statistic d1, 4.9501198720)
          andalso approx (1.0e~7, #pValue d1, 6.493886e~6))
      end
    end

  fun testVarianceProportionCorrelation () =
    let
      val xs = Vector.fromList [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]
      val ys = Vector.fromList [1.0, 3.0, 5.0, 7.0, 9.0, 11.0]
      val zs = Vector.fromList [2.0, 4.0, 5.0, 8.0, 10.0, 13.0]
      val fV = HypothesisTest.fTestVar {ratio = 1.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided} (xs, ys)
      val levM = HypothesisTest.leveneTest {center = HypothesisTest.LeveneMean} (Vector.fromList [xs, ys])
      val levMed = HypothesisTest.leveneTest {center = HypothesisTest.LeveneMedian} (Vector.fromList [xs, ys])
      val bart = HypothesisTest.bartlettTest (Vector.fromList [xs, ys])
      val flig = HypothesisTest.flignerKilleenTest (Vector.fromList [xs, ys])

      val p1 = HypothesisTest.propTest {p0 = 0.5, confLevel = 0.95, alternative = HypothesisTest.TwoSided, correct = true} (30, 50)
      val p2 = HypothesisTest.propTestTwoSample {confLevel = 0.95, alternative = HypothesisTest.TwoSided, correct = false} ((30, 50), (15, 50))
      val binEx = HypothesisTest.binomTestExact {p = 0.5, confLevel = 0.95, alternative = HypothesisTest.TwoSided} (15, 20)
      val ciW = HypothesisTest.propCi HypothesisTest.Wilson {confLevel = 0.95} (15, 20)
      val ciAC = HypothesisTest.propCi HypothesisTest.AgrestiCoull {confLevel = 0.95} (15, 20)
      val ciCP = HypothesisTest.propCi HypothesisTest.ClopperPearson {confLevel = 0.95} (15, 20)
      val ciWald = HypothesisTest.propCi HypothesisTest.Wald {confLevel = 0.95} (15, 20)

      val cP = HypothesisTest.corTest {method = HypothesisTest.Pearson, confLevel = 0.95, alternative = HypothesisTest.TwoSided} (xs, zs)
      val cS = HypothesisTest.corTest {method = HypothesisTest.Spearman, confLevel = 0.95, alternative = HypothesisTest.TwoSided} (xs, zs)
      val cKb = HypothesisTest.corTest {method = HypothesisTest.KendallTauB, confLevel = 0.95, alternative = HypothesisTest.TwoSided} (xs, zs)
      val cKc = HypothesisTest.corTest {method = HypothesisTest.KendallTauC, confLevel = 0.95, alternative = HypothesisTest.TwoSided} (xs, zs)
    in
      check ("Variance homogeneity tests (F, Levene, Bartlett, Fligner)",
        approx (1.0e~12, Option.valOf (#estimate fV), 0.25)
        andalso #pValue levM > 0.0 andalso #pValue levMed > 0.0
        andalso #pValue bart > 0.0 andalso #pValue flig > 0.0);
      check ("Proportion tests & 4 CI methods",
        #pValue p1 > 0.05 andalso #pValue p2 < 0.01 andalso #pValue binEx < 0.05
        andalso #1 ciW < 0.75 andalso #2 ciW > 0.75
        andalso #1 ciAC < 0.75 andalso #2 ciAC > 0.75
        andalso #1 ciCP < 0.75 andalso #2 ciCP > 0.75
        andalso #1 ciWald < 0.75 andalso #2 ciWald > 0.75);
      check ("Correlation tests Pearson, Spearman, Kendall tau-b/c",
        Option.valOf (#estimate cP) > 0.98
        andalso approx (1.0e~12, Option.valOf (#estimate cS), 1.0)
        andalso approx (1.0e~12, Option.valOf (#estimate cKb), 1.0)
        andalso Option.valOf (#estimate cKc) > 0.8);
      (* Regression: Kendall tau-b and tau-c O(n log n) Knight algorithm & tie variance parity with SciPy *)
      let
        val tx = Vector.fromList [1.0, 1.0, 2.0, 2.0, 3.0, 3.0, 3.0, 4.0, 4.0, 5.0]
        val ty = Vector.fromList [1.0, 2.0, 1.0, 2.0, 2.0, 3.0, 3.0, 3.0, 4.0, 4.0]
        val kb = HypothesisTest.corTest {
          method = HypothesisTest.KendallTauB, confLevel = 0.95, alternative = HypothesisTest.TwoSided
        } (tx, ty)
        val kc = HypothesisTest.corTest {
          method = HypothesisTest.KendallTauC, confLevel = 0.95, alternative = HypothesisTest.TwoSided
        } (tx, ty)
      in
        check ("Kendall tau-b & tau-c with ties SciPy parity",
          approx (1.0e~10, Option.valOf (#estimate kb), 0.7897471897389846)
          andalso approx (1.0e~10, #pValue kb, 0.004244739193861182)
          andalso approx (1.0e~10, Option.valOf (#estimate kc), 0.8)
          andalso approx (1.0e~10, #pValue kc, 0.004244739193861182))
      end
    end

  fun testContingencyAndGoF () =
    let
      val gof1 = HypothesisTest.chiSqTest {probs = NONE} (Vector.fromList [15, 16, 14, 15])
      val tab2x2 = Vector.fromList [Vector.fromList [10, 2], Vector.fromList [3, 12]]
      val c2x2 = HypothesisTest.chiSqCont {correct = true, simulatePValue = false, nSim = 100, seed = 0w1} tab2x2
      val g2x2 = HypothesisTest.gTest {williams = true} tab2x2
      val f2x2 = HypothesisTest.fisherExact2x2 {orNull = 1.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided} ((10, 2), (3, 12))
      val tabRxC = Vector.fromList [
        Vector.fromList [4, 1, 0],
        Vector.fromList [1, 5, 1],
        Vector.fromList [0, 2, 5]
      ]
      val fRxC = HypothesisTest.fisherExactRxC {seed = 0w7} tabRxC
      val mcn = HypothesisTest.mcnemarTest {correct = true} ((20, 12), (2, 18))
      val cmh = HypothesisTest.cochranMantelHaenszel {
        correct = true, confLevel = 0.95, alternative = HypothesisTest.TwoSided
      } (Vector.fromList [((10, 5), (4, 12)), ((8, 3), (2, 10))])

      (* GoF tests on normal sample *)
      val (normSample, g1) = Dist.sampleN (Dist.Normal {mu = 0.0, sigma = 1.0}) (60, Random.fromSeed 0w42)
      val normVec = Vector.tabulate (60, fn i => RealVector.sub (normSample, i))
      val (unifSample, _) = Dist.sampleN (Dist.Uniform {a = 0.0, b = 1.0}) (60, g1)
      val unifVec = Vector.tabulate (60, fn i => RealVector.sub (unifSample, i))

      val swN = HypothesisTest.shapiroWilk normVec
      val swU = HypothesisTest.shapiroWilk unifVec
      val adN = HypothesisTest.andersonDarling normVec
      val jbN = HypothesisTest.jarqueBera normVec
      val dpN = HypothesisTest.dagostinoPearson normVec
      val lilN = HypothesisTest.lilliefors normVec
      val ks1 = HypothesisTest.ksTest1Sample {
        cdf = Dist.cdf (Dist.Normal {mu = 0.0, sigma = 1.0}),
        alternative = HypothesisTest.TwoSided
      } normVec
      val ks2 = HypothesisTest.ksTest2Sample {
        alternative = HypothesisTest.TwoSided, exact = SOME true
      } (Vector.fromList [1.0, 2.0, 3.0, 4.0], Vector.fromList [10.0, 11.0, 12.0, 13.0])
      val cvm = HypothesisTest.cramerVonMises {
        cdf = Dist.cdf (Dist.Normal {mu = 0.0, sigma = 1.0})
      } normVec

      val tightLim : StatsLimits.t = {
        maxSamples = #maxSamples StatsLimits.default,
        maxFeatures = #maxFeatures StatsLimits.default,
        maxGroups = #maxGroups StatsLimits.default,
        maxChains = #maxChains StatsLimits.default,
        maxDraws = #maxDraws StatsLimits.default,
        maxTreeDepth = #maxTreeDepth StatsLimits.default,
        maxFormulaDepth = #maxFormulaDepth StatsLimits.default,
        maxFormulaTerms = #maxFormulaTerms StatsLimits.default,
        maxLag = #maxLag StatsLimits.default,
        maxOrder = #maxOrder StatsLimits.default,
        maxIter = #maxIter StatsLimits.default,
        maxExactStates = 5,
        maxBytes = #maxBytes StatsLimits.default,
        maxJsonDepth = #maxJsonDepth StatsLimits.default
      }
      val bigTable = Vector.fromList [
        Vector.fromList [10, 10, 10],
        Vector.fromList [10, 10, 10],
        Vector.fromList [10, 10, 10]
      ]
    in
      check ("ChiSq, G-test, Fisher 2x2 & RxC, McNemar, CMH",
        #pValue gof1 > 0.9
        andalso #pValue c2x2 < 0.01
        andalso #pValue g2x2 < 0.01
        andalso #pValue f2x2 < 0.01
        andalso Option.isSome (#ci f2x2)
        andalso #pValue fRxC < 0.01
        andalso #pValue mcn < 0.05
        andalso #pValue cmh < 0.01);
      check ("GoF normality & KS/CvM tests",
        #pValue swN > 0.05 andalso #pValue swU < 0.1
        andalso #pValue adN > 0.05
        andalso #pValue jbN > 0.05
        andalso #pValue dpN > 0.05
        andalso #pValue lilN > 0.05
        andalso #pValue ks1 > 0.05
        andalso #pValue ks2 < 0.05
        andalso #pValue cvm > 0.05);
      Expect.raises ("fisherExactRxCWithLimits enforces maxExactStates",
        isStatsErr StatsError.LimitExceeded,
        fn () => HypothesisTest.fisherExactRxCWithLimits tightLim {exactOnly = true, seed = 0w1} bigTable);
      (* Regression: Lilliefors all 3 Dallal-Wilkinson regimes & CMH one-sided continuity correction *)
      let
        val lilLow = HypothesisTest.lilliefors
          (Vector.fromList [~1.5, ~1.0, ~0.7, ~0.4, ~0.1, 0.0, 0.1, 0.3, 0.6, 0.9, 1.3, 1.8])
        val lilMid = HypothesisTest.lilliefors
          (Vector.fromList [~1.8, ~1.2, ~0.8, ~0.5, ~0.2, 0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.9, 1.5, 2.4])
        val lilHigh = HypothesisTest.lilliefors
          (Vector.fromList [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.1, 0.2, 0.5, 1.0, 2.0, 5.0])
        val cmhTabs = Vector.fromList [((10, 8), (5, 12)), ((14, 9), (6, 15))]
        val cmhCorG = HypothesisTest.cochranMantelHaenszel {
          correct = true, confLevel = 0.95, alternative = HypothesisTest.Greater
        } cmhTabs
        val cmhCorL = HypothesisTest.cochranMantelHaenszel {
          correct = true, confLevel = 0.95, alternative = HypothesisTest.Less
        } cmhTabs
        val cmhRawG = HypothesisTest.cochranMantelHaenszel {
          correct = false, confLevel = 0.95, alternative = HypothesisTest.Greater
        } cmhTabs
        val cmhRawL = HypothesisTest.cochranMantelHaenszel {
          correct = false, confLevel = 0.95, alternative = HypothesisTest.Less
        } cmhTabs
      in
        check ("Lilliefors all 3 Dallal-Wilkinson / nortest regimes exact parity",
          approx (1.0e~8, #pValue lilLow, 0.9987770476619431)
          andalso approx (1.0e~8, #pValue lilMid, 0.7763697212485399)
          andalso approx (1.0e~8, #pValue lilHigh, 0.0019348232005328766));
        check ("CMH one-sided continuity correction matches R mantelhaen.test",
          approx (1.0e~8, #statistic cmhCorG, 5.696789888469)
          andalso approx (1.0e~8, #pValue cmhCorG, 0.008497985111)
          andalso approx (1.0e~8, #pValue cmhCorL, 0.991502014889)
          andalso approx (1.0e~8, #statistic cmhRawG, 6.815481778143)
          andalso approx (1.0e~8, #pValue cmhRawG, 0.004518545983)
          andalso approx (1.0e~8, #pValue cmhRawL, 0.995481454017))
      end
    end

  fun testNonParametricAndPAdjust () =
    let
      val a = Vector.fromList [1.2, 1.8, 2.1, 2.4, 2.9]
      val b = Vector.fromList [5.2, 5.8, 6.1, 6.5, 7.0]
      val c = Vector.fromList [9.0, 9.5, 10.1, 10.4, 11.0]
      val mw = HypothesisTest.mannWhitneyU {
        confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = SOME true, correct = true
      } (b, a)
      val w1 = HypothesisTest.wilcoxonSignedRank {
        mu = 0.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = SOME true, correct = true
      } a
      val wP = HypothesisTest.wilcoxonSignedRankPaired {
        mu = 0.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = SOME true, correct = true
      } (b, a)
      val kw = HypothesisTest.kruskalWallis (Vector.fromList [a, b, c])
      val dunn = HypothesisTest.dunnTest {adjust = HypothesisTest.Holm} (Vector.fromList [a, b, c])
      val fr = HypothesisTest.friedmanTest (Vector.fromList [
        Vector.fromList [1.0, 2.0, 3.0],
        Vector.fromList [1.5, 2.5, 3.5],
        Vector.fromList [0.8, 2.1, 3.9],
        Vector.fromList [1.1, 1.9, 3.1]
      ])
      val sg = HypothesisTest.signTest {mu = 0.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided} a
      val rn = HypothesisTest.runsTest {alternative = HypothesisTest.TwoSided}
        (Vector.fromList [1.0, 2.0, 10.0, 11.0, 3.0, 4.0, 12.0, 13.0])
      val mood = HypothesisTest.moodsMedianTest (Vector.fromList [a, b, c])

      val rawP = Vector.fromList [0.001, 0.01, 0.04, 0.2, 0.8]
      val adjMethods = [
        HypothesisTest.Bonferroni,
        HypothesisTest.Holm,
        HypothesisTest.Hochberg,
        HypothesisTest.Hommel,
        HypothesisTest.Sidak,
        HypothesisTest.BenjaminiHochberg,
        HypothesisTest.BenjaminiYekutieli,
        HypothesisTest.StoreyQ
      ]
      val allAdjOk = List.all (fn m =>
        let val adj = HypothesisTest.pAdjust m rawP
        in
          Vector.length adj = 5
          andalso Vector.sub (adj, 0) >= Vector.sub (rawP, 0) - 1.0e~12
          andalso Vector.all (fn p => p >= 0.0 andalso p <= 1.0) adj
        end) adjMethods

      (* Wilcoxon signed-rank with zero differences & ties vs R stats::wilcox.test *)
      val wx1 = Vector.fromList [0.0, 0.0, 1.0, 1.0, ~1.0, 2.0, 2.0, 2.0, 3.0, 3.0, 5.0, 0.0]
      val wTiesT = HypothesisTest.wilcoxonSignedRank {
        mu = 0.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = NONE, correct = true
      } wx1
      val wTiesF = HypothesisTest.wilcoxonSignedRank {
        mu = 0.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = NONE, correct = false
      } wx1
      val wx2 = Vector.fromList [1.0, 1.0, 1.0, 2.0, 3.0, 4.0, 5.0]
      val wShift = HypothesisTest.wilcoxonSignedRank {
        mu = 1.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = NONE, correct = true
      } wx2
      fun ciMatch (rOpt, expLo, expHi, eps) =
        case rOpt of
          SOME (lo, hi) => approx (eps, lo, expLo) andalso approx (eps, hi, expHi)
        | NONE => false
    in
      check ("Non-parametric tests & Hodges-Lehmann CI",
        #pValue mw < 0.02
        andalso Option.isSome (#estimate mw)
        andalso Option.isSome (#ci mw)
        andalso #pValue w1 < 0.1
        andalso #pValue wP < 0.1
        andalso #pValue kw < 0.01
        andalso Vector.length dunn = 3
        andalso #pValue fr < 0.02
        andalso #pValue sg < 0.1
        andalso #pValue rn > 0.0
        andalso #pValue mood < 0.05);
      check ("Wilcoxon signed-rank zero-diff & ties R parity",
        approx (1.0e~12, #statistic wTiesT, 43.0)
        andalso approx (1.0e~12, #pValue wTiesT, 0.01692533300395738)
        andalso approx (1.0e~12, Option.valOf (#estimate wTiesT), 2.0)
        andalso ciMatch (#ci wTiesT, 0.5000178993434652, 3.499982100656535, 1.0e~4)
        andalso approx (1.0e~12, #statistic wTiesF, 43.0)
        andalso approx (1.0e~12, #pValue wTiesF, 0.01436381485553226)
        andalso approx (1.0e~12, Option.valOf (#estimate wTiesF), 2.0)
        andalso ciMatch (#ci wTiesF, 0.9999461846668214, 3.000053815333178, 1.0e~4)
        andalso approx (1.0e~12, #statistic wShift, 10.0)
        andalso approx (1.0e~12, #pValue wShift, 0.1003482464622908)
        andalso approx (1.0e~12, Option.valOf (#estimate wShift), 3.5)
        andalso ciMatch (#ci wShift, 2.000056384042874, 4.999943615957125, 1.0e~4));
      check ("All 8 pAdjust methods", allAdjOk);
      (* Regression: signTest CI coverage, Sidak small-p cancellation, MWU/Wilcoxon method string *)
      let
        val sg10 = HypothesisTest.signTest {
          mu = 0.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided
        } (Vector.tabulate (10, fn i => Real.fromInt (i + 1)))
        val sidakTiny = HypothesisTest.pAdjust HypothesisTest.Sidak
          (Vector.tabulate (100, fn _ => 1.0e~12))
        val mwNoCor = HypothesisTest.mannWhitneyU {
          confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = SOME false, correct = false
        } (b, a)
        val wNoCor = HypothesisTest.wilcoxonSignedRank {
          mu = 0.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = SOME false, correct = false
        } a
      in
        check ("signTest 95% CI on 1..10 is (2.0, 9.0) with >=95% coverage",
          ciMatch (#ci sg10, 2.0, 9.0, 1.0e~12));
        check ("pAdjust Sidak avoids catastrophic cancellation at p=1e-12, m=100",
          pureRelApprox (1.0e~10, Vector.sub (sidakTiny, 0), 9.999999999505e~11));
        check ("mannWhitneyU/wilcoxonSignedRank omit continuity correction label when correct=false",
          not (containsSub "continuity correction" (#method mwNoCor))
          andalso not (containsSub "continuity correction" (#method wNoCor)))
      end
    end

  fun testResampleAndPower () =
    let
      val rv = RealVector.fromList [2.1, 3.4, 2.8, 4.2, 3.9, 5.1, 3.3, 4.6, 2.9, 4.0, 3.7, 4.4]
      val meanFn = fn v => RealVector.foldl (op +) 0.0 v / Real.fromInt (RealVector.length v)
      val boot = Resample.bootstrap {nResamples = 200, seed = 0w42} meanFn rv
      val ciKinds = [
        Resample.CiPercentile,
        Resample.CiBasic,
        Resample.CiNormal,
        Resample.CiStudentized,
        Resample.CiBca
      ]
      val cisOk = List.all (fn k =>
        let val (lo, hi) = Resample.bootstrapCi {kind = k, confLevel = 0.95} meanFn rv boot
        in lo < #estimate boot andalso #estimate boot < hi end) ciKinds
      val blk = Resample.blockBootstrap {blockLen = 3, circular = true, nResamples = 80, seed = 0w5} meanFn rv
      val parB = Resample.parametricBootstrap {nResamples = 80, seed = 0w6}
        (fn g => Dist.sampleN (Dist.Normal {mu = 3.7, sigma = 0.8}) (12, g)) meanFn rv
      val jk = Resample.jackknife meanFn rv

      val gA = RealVector.fromList [1.0, 2.0, 1.5, 2.2]
      val gB = RealVector.fromList [5.0, 6.0, 5.5, 6.2]
      val perm = Resample.permutationTest {
        nResamples = 200, alternative = HypothesisTest.TwoSided, seed = 0w9
      } (fn (x, y) => meanFn y - meanFn x) (gA, gB)

      val tightLim : StatsLimits.t = {
        maxSamples = #maxSamples StatsLimits.default,
        maxFeatures = #maxFeatures StatsLimits.default,
        maxGroups = #maxGroups StatsLimits.default,
        maxChains = #maxChains StatsLimits.default,
        maxDraws = #maxDraws StatsLimits.default,
        maxTreeDepth = #maxTreeDepth StatsLimits.default,
        maxFormulaDepth = #maxFormulaDepth StatsLimits.default,
        maxFormulaTerms = #maxFormulaTerms StatsLimits.default,
        maxLag = #maxLag StatsLimits.default,
        maxOrder = #maxOrder StatsLimits.default,
        maxIter = #maxIter StatsLimits.default,
        maxExactStates = 5,
        maxBytes = #maxBytes StatsLimits.default,
        maxJsonDepth = #maxJsonDepth StatsLimits.default
      }

      (* Effect sizes & Power *)
      val xV = Vector.fromList [2.0, 4.0, 6.0]
      val yV = Vector.fromList [0.0, 2.0, 4.0]
      val cd = Power.cohensD (xV, yV)
      val hg = Power.hedgesG (xV, yV)
      val gd = Power.glassDelta (xV, yV)
      val e2 = Power.etaSquared {ssEffect = 3.0, ssTotal = 12.0}
      val pe2 = Power.partialEtaSquared {ssEffect = 3.0, ssError = 9.0}
      val o2 = Power.omegaSquared {ssEffect = 6.0, dfEffect = 2.0, msError = 1.0, ssTotal = 20.0}
      val cv = Power.cramersV (Vector.fromList [Vector.fromList [10, 2], Vector.fromList [2, 10]])
      val ch = Power.cohensH (0.7, 0.3)
      val orVal = Power.oddsRatio ((10, 2), (3, 12))

      val pwT = Power.powerTTest {kind = Power.TwoSampleT, n = 20.0, delta = 0.5, sd = 1.0, alpha = 0.05, alternative = HypothesisTest.TwoSided}
      val nT = Power.sampleSizeTTest {kind = Power.TwoSampleT, power = pwT, delta = 0.5, sd = 1.0, alpha = 0.05, alternative = HypothesisTest.TwoSided}
      val pwP = Power.powerPropTest {n = 50.0, p1 = 0.6, p2 = 0.35, alpha = 0.05, alternative = HypothesisTest.TwoSided}
      val nP = Power.sampleSizePropTest {power = pwP, p1 = 0.6, p2 = 0.35, alpha = 0.05, alternative = HypothesisTest.TwoSided}
      val pwA = Power.powerAnova {k = 3, nPerGroup = 15.0, fEffect = 0.4, alpha = 0.05}
      val nA = Power.sampleSizeAnova {k = 3, power = pwA, fEffect = 0.4, alpha = 0.05}
      val pwC = Power.powerChiSq {w = 0.3, n = 80.0, df = 3.0, alpha = 0.05}
      val nC = Power.sampleSizeChiSq {w = 0.3, power = pwC, df = 3.0, alpha = 0.05}
      val pwR = Power.powerCorrelation {r = 0.4, n = 40.0, alpha = 0.05, alternative = HypothesisTest.TwoSided}
      val nR = Power.sampleSizeCorrelation {r = 0.4, power = pwR, alpha = 0.05, alternative = HypothesisTest.TwoSided}
    in
      check ("Bootstrap all 5 CIs (incl BCa), block, parametric, jackknife",
        cisOk
        andalso RealVector.length (#replicates blk) = 80
        andalso RealVector.length (#replicates parB) = 80
        andalso approx (1.0e~12, #estimate jk, meanFn rv)
        andalso #se jk > 0.0
        andalso #pValue perm < 0.05);
      Expect.raises ("permutationTestWithLimits enforces maxExactStates",
        isStatsErr StatsError.LimitExceeded,
        fn () => Resample.permutationTestWithLimits tightLim
          {exactOnly = true, nResamples = 100, alternative = HypothesisTest.TwoSided, seed = 0w1}
          (fn (x, y) => meanFn y - meanFn x) (gA, gB));
      check ("Effect sizes",
        approx (1.0e~12, cd, 1.0)
        andalso hg > 0.7 andalso hg < cd
        andalso approx (1.0e~12, gd, 1.0)
        andalso approx (1.0e~12, e2, 0.25)
        andalso approx (1.0e~12, pe2, 0.25)
        andalso o2 > 0.0 andalso o2 < 1.0
        andalso cv > 0.5 andalso ch > 0.5
        andalso approx (1.0e~12, orVal, 20.0));
      check ("Exact noncentral Power & Sample-Size round-trip",
        approx (1.0e~5, pwT, 0.337939)
        andalso approx (1.0e~4, nT, 20.0)
        andalso approx (1.0e~4, nP, 50.0)
        andalso approx (1.0e~4, nA, 15.0)
        andalso approx (1.0e~4, nC, 80.0)
        andalso approx (1.0e~4, nR, 40.0));
      Expect.raises ("sampleSizeTTest rejects power < alpha",
        isStatsErr StatsError.InvalidInput,
        fn () => Power.sampleSizeTTest {
          kind = Power.TwoSampleT, power = 0.03, delta = 0.5, sd = 1.0,
          alpha = 0.05, alternative = HypothesisTest.TwoSided
        });
      Expect.raises ("sampleSizeTTest rejects power = alpha",
        isStatsErr StatsError.InvalidInput,
        fn () => Power.sampleSizeTTest {
          kind = Power.TwoSampleT, power = 0.05, delta = 0.5, sd = 1.0,
          alpha = 0.05, alternative = HypothesisTest.TwoSided
        });
      (* Regression: BCa denominator sign-flip guard when 1 - acc*(z0 + z) <= 0 *)
      let
        val skew20 = RealVector.tabulate (20, fn i => if i = 19 then 100.0 else 0.0)
        val skewReps = RealVector.tabulate (200, fn i =>
          if i = 199 then 10.0 else 4.9 - Real.fromInt i * 0.01)
        val skewBoot : Resample.boot_result = {
          estimate = 5.0,
          replicates = skewReps,
          bias = ~1.0,
          se = 0.8
        }
        val (bcaLo, bcaHi) = Resample.bootstrapCi {
          kind = Resample.CiBca, confLevel = 0.99999
        } meanFn skew20 skewBoot
      in
        check ("BCa handles den = 1 - acc*(z0+z) <= 0 without inverting upper bound",
          Real.isFinite bcaLo andalso Real.isFinite bcaHi
          andalso bcaLo <= bcaHi
          andalso approx (1.0e~12, bcaHi, 10.0))
      end;
      (* Regression: Power sampleSize* rejects power <= alpha and wrong-direction one-sided effects *)
      Expect.raises ("sampleSizePropTest rejects power <= alpha",
        isStatsErr StatsError.InvalidInput,
        fn () => Power.sampleSizePropTest {
          power = 0.05, p1 = 0.6, p2 = 0.35, alpha = 0.05, alternative = HypothesisTest.TwoSided
        });
      Expect.raises ("sampleSizePropTest rejects wrong direction for Greater",
        isStatsErr StatsError.InvalidConfig,
        fn () => Power.sampleSizePropTest {
          power = 0.8, p1 = 0.35, p2 = 0.6, alpha = 0.05, alternative = HypothesisTest.Greater
        });
      Expect.raises ("sampleSizeAnova rejects power <= alpha",
        isStatsErr StatsError.InvalidInput,
        fn () => Power.sampleSizeAnova {k = 3, power = 0.04, fEffect = 0.4, alpha = 0.05});
      Expect.raises ("sampleSizeChiSq rejects power <= alpha",
        isStatsErr StatsError.InvalidInput,
        fn () => Power.sampleSizeChiSq {w = 0.3, power = 0.05, df = 3.0, alpha = 0.05});
      Expect.raises ("sampleSizeCorrelation rejects power <= alpha",
        isStatsErr StatsError.InvalidInput,
        fn () => Power.sampleSizeCorrelation {
          r = 0.4, power = 0.05, alpha = 0.05, alternative = HypothesisTest.TwoSided
        });
      Expect.raises ("sampleSizeCorrelation rejects wrong direction for Less",
        isStatsErr StatsError.InvalidConfig,
        fn () => Power.sampleSizeCorrelation {
          r = 0.4, power = 0.8, alpha = 0.05, alternative = HypothesisTest.Less
        })
    end

  val tests =
    Test.describe "stats/hypothesis_resample_power"
      [Test.it "parametric-and-anova" testParametricAndAnova,
       Test.it "variance-proportion-correlation" testVarianceProportionCorrelation,
       Test.it "contingency-and-gof" testContingencyAndGoF,
       Test.it "nonparametric-and-padjust" testNonParametricAndPAdjust,
       Test.it "resample-and-power" testResampleAndPower]
end

structure StatsHypothesisResamplePowerTestsMain =
  Main (struct val name = "stats/hypothesis_resample_power" val tests = StatsHypothesisResamplePowerTests.tests end)
val () = StatsHypothesisResamplePowerTestsMain.main ()
