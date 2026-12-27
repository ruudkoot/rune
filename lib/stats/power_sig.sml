(* Effect-size estimators (Cohen's d, Hedges' g, Glass's delta, eta^2, omega^2,
   Cramer's V, Cohen's h, odds ratio) and exact noncentral power and sample-size
   solvers for t, proportion, ANOVA, chi-square, and correlation tests.

   Area: Numerical computing and statistics *)
signature POWER =
sig
  (* Design variant for t-test power and sample-size calculations. *)
  datatype t_test_kind =
      OneSampleT (* One-sample t-test (`df = n - 1`, `ncp = sqrt(n) * delta / sd`). *)
    | TwoSampleT (* Balanced two-sample t-test with `n` per group (`df = 2*(n - 1)`). *)
    | PairedT    (* Paired-sample t-test (`df = n - 1`, `ncp = sqrt(n) * delta / sd`). *)

  (* ---- Effect-Size Estimators ---- *)

  (* `cohensD (xs, ys)` computes the pooled-SD standardized mean difference `(mean xs - mean ys) / s_pooled`.

     Raises: `StatsError.Error` if either sample has `< 2` points, pooled SD is 0, or inputs are non-finite.

     Example: `Real.abs (cohensD (Vector.fromList [2.0, 4.0, 6.0], Vector.fromList [0.0, 2.0, 4.0]) - 1.0) < 1.0e~12` *)
  val cohensD : real vector * real vector -> real

  (* `hedgesG (xs, ys)` computes Hedges' exact small-sample bias-corrected standardized mean difference.

     Raises: `StatsError.Error` if either sample has `< 2` points, pooled SD is 0, or inputs are non-finite. *)
  val hedgesG : real vector * real vector -> real

  (* `glassDelta (treatment, control)` computes Glass's delta `(mean treatment - mean control) / sd control`.

     Raises: `StatsError.Error` if `treatment` is empty, `control` has `< 2` points or zero SD, or inputs are non-finite. *)
  val glassDelta : real vector * real vector -> real

  (* `etaSquared {ssEffect, ssTotal}` computes `ssEffect / ssTotal`.

     Raises: `StatsError.Error` if `ssTotal <= 0`, `ssEffect < 0`, or inputs are non-finite.

     Example: `Real.abs (etaSquared {ssEffect = 3.0, ssTotal = 12.0} - 0.25) < 1.0e~14` *)
  val etaSquared : {ssEffect : real, ssTotal : real} -> real

  (* `partialEtaSquared {ssEffect, ssError}` computes `ssEffect / (ssEffect + ssError)`.

     Raises: `StatsError.Error` if `ssEffect < 0`, `ssError < 0`, their sum is 0, or inputs are non-finite. *)
  val partialEtaSquared : {ssEffect : real, ssError : real} -> real

  (* `omegaSquared {ssEffect, dfEffect, msError, ssTotal}` computes Hays' unbiased variance-accounted-for `omega^2`.

     Raises: `StatsError.Error` if inputs are invalid, non-finite, or `ssTotal + msError <= 0`. *)
  val omegaSquared : {ssEffect : real, dfEffect : real, msError : real, ssTotal : real} -> real

  (* `cramersV table` computes Cramer's V association measure on an `r x c` count table.

     Raises: `StatsError.Error` if `table` is smaller than `2 x 2`, ragged, negative, or has zero marginals. *)
  val cramersV : int vector vector -> real

  (* `cohensH (p1, p2)` computes Cohen's arcsine effect size `2 * asin(sqrt p1) - 2 * asin(sqrt p2)`.

     Raises: `StatsError.Error` if `p1` or `p2` is non-finite or outside `[0, 1]`.

     Example: `Real.abs (cohensH (0.5, 0.5)) < 1.0e~15` *)
  val cohensH : real * real -> real

  (* `oddsRatio ((a, b), (c, d))` computes the sample odds ratio `(a * d) / (b * c)` for a 2x2 table.

     Raises: `StatsError.Error` if any cell count is negative or `b * c = 0` when `a * d = 0`. *)
  val oddsRatio : (int * int) * (int * int) -> real

  (* ---- Exact Noncentral Power & Sample-Size Solvers ---- *)

  (* `powerTTest spec` computes exact noncentral-t statistical power in `[0, 1]`.

     Raises: `StatsError.Error` if `n <= 1`, `sd <= 0`, `alpha` is outside `(0, 1)`, or `delta` is non-finite.

     Example: `Real.abs (powerTTest {kind = TwoSampleT, n = 20.0, delta = 0.5, sd = 1.0, alpha = 0.05, alternative = HypothesisTest.TwoSided} - 0.337939) < 1.0e~5` *)
  val powerTTest : {kind : t_test_kind, n : real, delta : real, sd : real, alpha : real, alternative : HypothesisTest.alternative} -> real

  (* `sampleSizeTTest spec` solves for sample size `n` (per group for `TwoSampleT`) achieving target `#power spec`.

     Raises: `StatsError.Error` if parameters are invalid, `delta` is in the wrong direction, or root-finding fails. *)
  val sampleSizeTTest : {kind : t_test_kind, power : real, delta : real, sd : real, alpha : real, alternative : HypothesisTest.alternative} -> real

  (* `powerPropTest spec` computes two-sample proportion test power for `n` observations per group.

     Raises: `StatsError.Error` if `n <= 0`, `p1`/`p2` are outside `(0, 1)`, or `alpha` is outside `(0, 1)`. *)
  val powerPropTest : {n : real, p1 : real, p2 : real, alpha : real, alternative : HypothesisTest.alternative} -> real

  (* `sampleSizePropTest spec` solves for per-group sample size `n` achieving target `#power spec`.

     Raises: `StatsError.Error` if parameters are invalid, `p1 = p2`, or root-finding fails. *)
  val sampleSizePropTest : {power : real, p1 : real, p2 : real, alpha : real, alternative : HypothesisTest.alternative} -> real

  (* `powerAnova spec` computes exact noncentral-F power for balanced `k`-group one-way ANOVA with effect size `f = sigma_between / sigma_within`.

     Raises: `StatsError.Error` if `k < 2`, `nPerGroup <= 1`, `fEffect < 0`, or `alpha` is outside `(0, 1)`. *)
  val powerAnova : {k : int, nPerGroup : real, fEffect : real, alpha : real} -> real

  (* `sampleSizeAnova spec` solves for per-group sample size `nPerGroup` achieving target `#power spec`.

     Raises: `StatsError.Error` if `k < 2`, `fEffect <= 0`, `power` or `alpha` is outside `(0, 1)`, or root-finding fails. *)
  val sampleSizeAnova : {k : int, power : real, fEffect : real, alpha : real} -> real

  (* `powerChiSq spec` computes exact noncentral chi-square power for Cohen's `w` and total sample size `n`.

     Raises: `StatsError.Error` if `n <= 0`, `df <= 0`, `w < 0`, or `alpha` is outside `(0, 1)`. *)
  val powerChiSq : {w : real, n : real, df : real, alpha : real} -> real

  (* `sampleSizeChiSq spec` solves for total sample size `n` achieving target `#power spec` in a chi-square test.

     Raises: `StatsError.Error` if `w <= 0`, `df <= 0`, `power` or `alpha` is outside `(0, 1)`, or root-finding fails. *)
  val sampleSizeChiSq : {w : real, power : real, df : real, alpha : real} -> real

  (* `powerCorrelation spec` computes Pearson correlation test power via Fisher-z transformation and exact t critical threshold.

     Raises: `StatsError.Error` if `n <= 3`, `|r| >= 1`, or `alpha` is outside `(0, 1)`. *)
  val powerCorrelation : {r : real, n : real, alpha : real, alternative : HypothesisTest.alternative} -> real

  (* `sampleSizeCorrelation spec` solves for sample size `n` achieving target `#power spec` for correlation `r`.

     Raises: `StatsError.Error` if `|r| >= 1`, `r = 0`, `power` or `alpha` is outside `(0, 1)`, or root-finding fails. *)
  val sampleSizeCorrelation : {r : real, power : real, alpha : real, alternative : HypothesisTest.alternative} -> real
end
