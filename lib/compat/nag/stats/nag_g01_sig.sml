(* NAG Mark 31.1 Chapter `G01` compatibility facade: univariate summaries,
   quantiles, univariate/bivariate/multivariate Normal and Student-t CDFs,
   Studentized range, exact KS/AD distributions, Grubbs, and exact DW.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G01` (`g01aa`, `g01am`, `g01ea`..`g01ed`,
   `g01em`, `g01ep`, `g01ey`, `g01fa`..`g01fd`, `g01fm`, `g01ha`, `g01hb`,
   `g01hc`); `Stats`, `Dist`, `StatsMvProb`, `HypothesisTest`. *)
signature NAG_G01 =
sig
  (* `g01aa xs` computes Welford univariate summary statistics (`Stats.summarize`).

     Equivalents: NAG `g01aa` (`nag_summary_stats_1var`). *)
  val g01aa : real vector -> Stats.summary

  (* `nag_summary_stats_1var xs` computes univariate summary statistics (`g01aa`). *)
  val nag_summary_stats_1var : real vector -> Stats.summary

  (* `g01am (xs, ps)` computes R7 sample quantiles at probabilities `ps` (`Stats.quantiles`).

     Equivalents: NAG `g01am` (`nag_quantiles`). *)
  val g01am : real vector * real vector -> real vector

  (* `nag_quantiles (xs, ps)` computes sample quantiles (`g01am`). *)
  val nag_quantiles : real vector * real vector -> real vector

  (* `g01ea x` evaluates the standard normal CDF `Phi(x)` (`Dist.cdf`).

     Equivalents: NAG `g01ea` (`nag_prob_normal`). *)
  val g01ea : real -> real

  (* `nag_prob_normal x` evaluates the standard normal CDF (`g01ea`). *)
  val nag_prob_normal : real -> real

  (* `g01eb (t, df)` evaluates Student's t CDF (`Dist.cdf`).

     Equivalents: NAG `g01eb` (`nag_prob_students_t`). *)
  val g01eb : real * real -> real

  (* `nag_prob_students_t (t, df)` evaluates Student's t CDF (`g01eb`). *)
  val nag_prob_students_t : real * real -> real

  (* `g01ec (x, df)` evaluates the chi-square CDF (`Dist.cdf`).

     Equivalents: NAG `g01ec` (`nag_prob_chi_sq`). *)
  val g01ec : real * real -> real

  (* `nag_prob_chi_sq (x, df)` evaluates the chi-square CDF (`g01ec`). *)
  val nag_prob_chi_sq : real * real -> real

  (* `g01ed (f, df1, df2)` evaluates the Fisher F CDF (`Dist.cdf`).

     Equivalents: NAG `g01ed` (`nag_prob_f_dist`). *)
  val g01ed : real * real * real -> real

  (* `nag_prob_f_dist (f, df1, df2)` evaluates the Fisher F CDF (`g01ed`). *)
  val nag_prob_f_dist : real * real * real -> real

  (* `g01em args` evaluates the Studentized range CDF (`StatsMvProb.studentizedRangeCdf`).

     Equivalents: NAG `g01em` (`nag_prob_studentized_range`). *)
  val g01em : {q : real, nGroups : int, df : real} -> real

  (* `nag_prob_studentized_range args` evaluates the Studentized range CDF (`g01em`). *)
  val nag_prob_studentized_range : {q : real, nGroups : int, df : real} -> real

  (* `g01ep args` computes exact Imhof Durbin-Watson p-values (`HypothesisTest.durbinWatsonExact`).

     Equivalents: NAG `g01ep` (`nag_prob_durbin_watson`). *)
  val g01ep : {x : Tensor.f64, residuals : RealVector.vector, alternative : HypothesisTest.alternative} -> {
    statistic : real, pValue : real, pValueLower : real, pValueUpper : real, eigenvalues : RealVector.vector
  }

  (* `nag_prob_durbin_watson args` computes exact Durbin-Watson p-values (`g01ep`). *)
  val nag_prob_durbin_watson : {x : Tensor.f64, residuals : RealVector.vector, alternative : HypothesisTest.alternative} -> {
    statistic : real, pValue : real, pValueLower : real, pValueUpper : real, eigenvalues : RealVector.vector
  }

  (* `g01ey args` evaluates the exact one-sample Kolmogorov-Smirnov upper-tail probability (`StatsMvProb.ksDistSf`).

     Equivalents: NAG `g01ey` (`nag_prob_kolmogorov_1`). *)
  val g01ey : {n : int, d : real} -> real

  (* `nag_prob_kolmogorov_1 args` evaluates the exact KS upper-tail probability (`g01ey`). *)
  val nag_prob_kolmogorov_1 : {n : int, d : real} -> real

  (* `g01fa p` evaluates the standard normal quantile `Phi^{-1}(p)` (`Dist.quantile`).

     Equivalents: NAG `g01fa` (`nag_deviates_normal`). *)
  val g01fa : real -> real

  (* `nag_deviates_normal p` evaluates the standard normal quantile (`g01fa`). *)
  val nag_deviates_normal : real -> real

  (* `g01fb (p, df)` evaluates Student's t quantile (`Dist.quantile`).

     Equivalents: NAG `g01fb` (`nag_deviates_students_t`). *)
  val g01fb : real * real -> real

  (* `nag_deviates_students_t (p, df)` evaluates Student's t quantile (`g01fb`). *)
  val nag_deviates_students_t : real * real -> real

  (* `g01fc (p, df)` evaluates the chi-square quantile (`Dist.quantile`).

     Equivalents: NAG `g01fc` (`nag_deviates_chi_sq`). *)
  val g01fc : real * real -> real

  (* `nag_deviates_chi_sq (p, df)` evaluates the chi-square quantile (`g01fc`). *)
  val nag_deviates_chi_sq : real * real -> real

  (* `g01fd (p, df1, df2)` evaluates the Fisher F quantile (`Dist.quantile`).

     Equivalents: NAG `g01fd` (`nag_deviates_f_dist`). *)
  val g01fd : real * real * real -> real

  (* `nag_deviates_f_dist (p, df1, df2)` evaluates the Fisher F quantile (`g01fd`). *)
  val nag_deviates_f_dist : real * real * real -> real

  (* `g01fm args` evaluates the Studentized range quantile (`StatsMvProb.studentizedRangeQuantile`).

     Equivalents: NAG `g01fm` (`nag_deviates_studentized_range`). *)
  val g01fm : {p : real, nGroups : int, df : real} -> real

  (* `nag_deviates_studentized_range args` evaluates the Studentized range quantile (`g01fm`). *)
  val nag_deviates_studentized_range : {p : real, nGroups : int, df : real} -> real

  (* `g01ha args` evaluates the exact bivariate normal CDF (`StatsMvProb.bivNormalCdf`).

     Equivalents: NAG `g01ha` (`nag_prob_bivariate_normal`). *)
  val g01ha : {x : real, y : real, rho : real} -> real

  (* `nag_prob_bivariate_normal args` evaluates the exact bivariate normal CDF (`g01ha`). *)
  val nag_prob_bivariate_normal : {x : real, y : real, rho : real} -> real

  (* `g01hb args` computes multivariate normal rectangle probabilities via Genz QMC (`StatsMvProb.mvNormalCdf`).

     Equivalents: NAG `g01hb` (`nag_prob_multi_normal`). *)
  val g01hb : {
    limits : StatsLimits.t,
    lower : RealVector.vector,
    upper : RealVector.vector,
    mean : RealVector.vector,
    cov : Tensor.f64,
    nSamples : int,
    nShifts : int,
    rng : Random.gen
  } -> StatsMvProb.mv_prob_result

  (* `nag_prob_multi_normal args` computes multivariate normal rectangle probabilities (`g01hb`). *)
  val nag_prob_multi_normal : {
    limits : StatsLimits.t,
    lower : RealVector.vector,
    upper : RealVector.vector,
    mean : RealVector.vector,
    cov : Tensor.f64,
    nSamples : int,
    nShifts : int,
    rng : Random.gen
  } -> StatsMvProb.mv_prob_result

  (* `g01hc args` computes multivariate Student-t rectangle probabilities via Genz-Bretz QMC (`StatsMvProb.mvStudentTCdf`).

     Equivalents: NAG `g01hc` (`nag_prob_multi_students_t`). *)
  val g01hc : {
    limits : StatsLimits.t,
    df : real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    mean : RealVector.vector,
    scale : Tensor.f64,
    nSamples : int,
    nShifts : int,
    rng : Random.gen
  } -> StatsMvProb.mv_prob_result

  (* `nag_prob_multi_students_t args` computes multivariate Student-t rectangle probabilities (`g01hc`). *)
  val nag_prob_multi_students_t : {
    limits : StatsLimits.t,
    df : real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    mean : RealVector.vector,
    scale : Tensor.f64,
    nSamples : int,
    nShifts : int,
    rng : Random.gen
  } -> StatsMvProb.mv_prob_result

  (* `g01ja args` evaluates the exact Anderson-Darling upper-tail probability (`StatsMvProb.andersonDarlingSf`). *)
  val g01ja : {n : int option, a2 : real} -> real

  (* `nag_prob_anderson_darling args` evaluates the exact Anderson-Darling upper-tail probability (`g01ja`). *)
  val nag_prob_anderson_darling : {n : int option, a2 : real} -> real

  (* `g01na opts xs` runs Grubbs' test for a single outlier (`HypothesisTest.grubbsTest`). *)
  val g01na : {alternative : HypothesisTest.alternative} -> real vector -> {
    statistic : real, pValue : real, outlierIndex : int, outlierValue : real, alternative : HypothesisTest.alternative
  }

  (* `nag_outlier_grubbs opts xs` runs Grubbs' outlier test (`g01na`). *)
  val nag_outlier_grubbs : {alternative : HypothesisTest.alternative} -> real vector -> {
    statistic : real, pValue : real, outlierIndex : int, outlierValue : real, alternative : HypothesisTest.alternative
  }
end
