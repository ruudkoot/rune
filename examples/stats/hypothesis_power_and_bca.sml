(* Standalone Rune-only example: Biostatistical hypothesis testing pipeline:
   Shapiro-Wilk normality, Levene/Bartlett variance checks, Student/Welch t,
   Type III factorial ANOVA + Tukey HSD, exact Fisher 2x2 & Mann-Whitney U
   (Hodges-Lehmann CI), Benjamini-Hochberg/Storey q FDR, BCa bootstrap CI, and
   exact noncentral power / sample-size curve. *)
structure HypothesisPowerAndBcaExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("hypothesis_power_and_bca failed: " ^ msg)

  fun fmt3 (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 3)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 3)) x

  fun fmt4 (x : real) : string =
    if x < 0.0 then "-" ^ Real.fmt (StringCvt.FIX (SOME 4)) (~x)
    else Real.fmt (StringCvt.FIX (SOME 4)) x

  fun vecMean (v : real vector) : real =
    Vector.foldl (op +) 0.0 v / Real.fromInt (Vector.length v)

  fun rvMean (v : RealVector.vector) : real =
    RealVector.foldl (op +) 0.0 v / Real.fromInt (RealVector.length v)

  fun rvToVec (v : RealVector.vector) : real vector =
    Vector.tabulate (RealVector.length v, fn i => RealVector.sub (v, i))

  fun main () : unit =
    let
      (* 1. Three clinical dose groups drawn deterministically from Normal *)
      val g0 = Random.fromSeed 0w101
      val (ctrlRv, g1) = Dist.sampleN (Dist.Normal {mu = 10.0, sigma = 1.8}) (24, g0)
      val (lowRv, g2) = Dist.sampleN (Dist.Normal {mu = 11.4, sigma = 1.8}) (24, g1)
      val (highRv, _) = Dist.sampleN (Dist.Normal {mu = 13.1, sigma = 2.0}) (24, g2)

      val ctrl = rvToVec ctrlRv
      val low = rvToVec lowRv
      val high = rvToVec highRv
      val groups = Vector.fromList [ctrl, low, high]

      (* 2. Normality & homogeneity of variance checks *)
      val swCtrl = HypothesisTest.shapiroWilk ctrl
      val swHigh = HypothesisTest.shapiroWilk high
      val lev = HypothesisTest.leveneTest {center = HypothesisTest.LeveneMedian} groups
      val bart = HypothesisTest.bartlettTest groups
      val () = need (#pValue swCtrl > 0.01 andalso #pValue swHigh > 0.01,
                     "normal samples unexpectedly rejected by Shapiro-Wilk")
      val () = need (#pValue lev > 0.01 andalso #pValue bart > 0.01,
                     "near-homoskedastic groups rejected")

      (* 3. Student & Welch two-sample t-tests + non-parametric Mann-Whitney U *)
      val tStudent = HypothesisTest.tTestTwoSample {
        mu = 0.0, equalVar = true, confLevel = 0.95, alternative = HypothesisTest.TwoSided
      } (high, ctrl)
      val tWelch = HypothesisTest.tTestTwoSample {
        mu = 0.0, equalVar = false, confLevel = 0.95, alternative = HypothesisTest.TwoSided
      } (high, ctrl)
      val mwu = HypothesisTest.mannWhitneyU {
        confLevel = 0.95, alternative = HypothesisTest.TwoSided, exact = NONE, correct = true
      } (high, ctrl)
      val () = need (#pValue tStudent < 0.001 andalso #pValue tWelch < 0.001,
                     "two-sample t-test failed to detect high vs ctrl effect")
      val () = need (#pValue mwu < 0.001 andalso Option.isSome (#estimate mwu),
                     "Mann-Whitney U failed to detect high vs ctrl shift")

      (* 4. Type III 2x2 factorial ANOVA + One-way ANOVA & Tukey HSD *)
      val aov1 = HypothesisTest.anovaOneWay groups
      val tukey = HypothesisTest.tukeyHsd {confLevel = 0.95} groups
      val () = need (#pValue aov1 < 0.001 andalso Vector.length tukey = 3,
                     "one-way ANOVA or Tukey HSD unexpected")

      val (yFact, fA, fB) =
        let
          fun build (i, g, ys, as_, bs_) =
            if i >= 40 then
              (Vector.fromList (List.rev ys),
               Vector.fromList (List.rev as_),
               Vector.fromList (List.rev bs_))
            else
              let
                val a = (i div 10) mod 2
                val b = (i div 20) mod 2
                val (z, gNext) = Dist.sample (Dist.Normal {mu = 0.0, sigma = 0.9}) g
                val y = 5.0 + 2.2 * Real.fromInt a - 1.4 * Real.fromInt b
                        + 1.6 * Real.fromInt (a * b) + z
              in
                build (i + 1, gNext, y :: ys, a :: as_, b :: bs_)
              end
        in
          build (0, Random.fromSeed 0w202, [], [], [])
        end
      val factRes = HypothesisTest.anovaFactorial {ssType = HypothesisTest.TypeIII} {
        y = yFact,
        factors = Vector.fromList [fA, fB]
      }
      val () = need (Vector.length (#rows factRes) = 3 andalso #residualDf factRes = 36,
                     "unexpected Type III factorial ANOVA dimensions")

      (* 5. Exact Fisher 2x2 contingency test *)
      val fisher = HypothesisTest.fisherExact2x2 {
        orNull = 1.0, confLevel = 0.95, alternative = HypothesisTest.TwoSided
      } ((18, 6), (7, 17))
      val () = need (#pValue fisher < 0.01 andalso Option.isSome (#estimate fisher),
                     "Fisher 2x2 failed to detect responder imbalance")

      (* 6. Multiple-testing corrections (Benjamini-Hochberg & Storey q) *)
      val rawPs = Vector.fromList [
        0.0004, 0.0021, 0.009, 0.018, 0.041, 0.12, 0.24, 0.39, 0.55, 0.72, 0.84, 0.93
      ]
      val bhAdj = HypothesisTest.pAdjust HypothesisTest.BenjaminiHochberg rawPs
      val qAdj = HypothesisTest.pAdjust HypothesisTest.StoreyQ rawPs
      val () = need (Vector.sub (bhAdj, 0) <= 0.01 andalso Vector.sub (qAdj, 0) <= Vector.sub (bhAdj, 0) + 1.0e~12,
                     "FDR adjustment ordering unexpected")

      (* 7. BCa Bootstrap CI for trimmed-like ratio/mean difference *)
      val boot = Resample.bootstrap {nResamples = 600, seed = 0w303} rvMean highRv
      val (bcaLo, bcaHi) = Resample.bootstrapCi {
        kind = Resample.CiBca, confLevel = 0.95
      } rvMean highRv boot
      val estHigh = vecMean high
      val () = need (bcaLo < estHigh andalso estHigh < bcaHi,
                     "BCa CI does not bracket sample estimate")

      (* 8. Effect sizes & exact noncentral power / sample-size curve *)
      val dVal = Power.cohensD (high, ctrl)
      val gVal = Power.hedgesG (high, ctrl)
      val () = need (dVal > 1.0 andalso gVal < dVal,
                     "Cohen's d / Hedges' g ordering unexpected")
      val targets = [0.70, 0.80, 0.90, 0.95]
      val nCurve = List.map (fn pwr =>
        let
          val nReq = Power.sampleSizeTTest {
            kind = Power.TwoSampleT,
            power = pwr,
            delta = 0.8,
            sd = 1.0,
            alpha = 0.05,
            alternative = HypothesisTest.TwoSided
          }
          val pwrCheck = Power.powerTTest {
            kind = Power.TwoSampleT,
            n = nReq,
            delta = 0.8,
            sd = 1.0,
            alpha = 0.05,
            alternative = HypothesisTest.TwoSided
          }
          val () = need (Real.abs (pwrCheck - pwr) < 1.0e~5, "power/sampleSize round-trip mismatch")
        in
          (pwr, nReq)
        end) targets

      val opts = StatsPretty.defaultOptions
      val () = print "=== Biostatistical Hypothesis Testing, BCa Bootstrap & Power Curve ===\n"
      val () = print (StatsPretty.renderTest opts swCtrl ^ "\n")
      val () = print (StatsPretty.renderTest opts tWelch ^ "\n")
      val () = print (StatsPretty.renderTest opts mwu ^ "\n")
      val () = print (StatsPretty.renderTest opts fisher ^ "\n")
      val () = print ("  Type III ANOVA residual df=" ^ Int.toString (#residualDf factRes)
        ^ ", BH[0]=" ^ fmt4 (Vector.sub (bhAdj, 0))
        ^ ", StoreyQ[0]=" ^ fmt4 (Vector.sub (qAdj, 0)) ^ "\n")
      val () = print ("  High-dose mean=" ^ fmt3 estHigh
        ^ ", BCa 95% CI=[" ^ fmt3 bcaLo ^ ", " ^ fmt3 bcaHi ^ "]"
        ^ ", Cohen's d=" ^ fmt3 dVal ^ ", Hedges' g=" ^ fmt3 gVal ^ "\n")
      val () = print "  Two-sample t power curve (delta=0.8, alpha=0.05): "
      val () = List.app (fn (p, n) => print ("(pwr=" ^ fmt3 p ^ " -> n=" ^ fmt3 n ^ ") ")) nCurve
      val () = print "\nhypothesis_power_and_bca OK!\n"
    in
      ()
    end

  val () = main ()
end
