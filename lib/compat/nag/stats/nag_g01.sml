(* NAG Mark 31.1 Chapter G01 compatibility facade.

   Implements: NAG_G01 *)
structure NagG01 :> NAG_G01 =
struct
  val stdNormal = Dist.Normal {mu = 0.0, sigma = 1.0}

  val g01aa = Stats.summarize
  val nag_summary_stats_1var = g01aa

  fun g01am args = Stats.quantiles Stats.R7 args
  val nag_quantiles = g01am

  fun g01ea x = Dist.cdf stdNormal x
  val nag_prob_normal = g01ea

  fun g01eb (t, df) = Dist.cdf (Dist.StudentT {df = df}) t
  val nag_prob_students_t = g01eb

  fun g01ec (x, df) = Dist.cdf (Dist.ChiSquare {df = df}) x
  val nag_prob_chi_sq = g01ec

  fun g01ed (f, df1, df2) = Dist.cdf (Dist.FisherF {df1 = df1, df2 = df2}) f
  val nag_prob_f_dist = g01ed

  val g01em = StatsMvProb.studentizedRangeCdf
  val nag_prob_studentized_range = g01em

  val g01ep = HypothesisTest.durbinWatsonExact
  val nag_prob_durbin_watson = g01ep

  val g01ey = StatsMvProb.ksDistSf
  val nag_prob_kolmogorov_1 = g01ey

  fun g01fa p = Dist.quantile stdNormal p
  val nag_deviates_normal = g01fa

  fun g01fb (p, df) = Dist.quantile (Dist.StudentT {df = df}) p
  val nag_deviates_students_t = g01fb

  fun g01fc (p, df) = Dist.quantile (Dist.ChiSquare {df = df}) p
  val nag_deviates_chi_sq = g01fc

  fun g01fd (p, df1, df2) = Dist.quantile (Dist.FisherF {df1 = df1, df2 = df2}) p
  val nag_deviates_f_dist = g01fd

  val g01fm = StatsMvProb.studentizedRangeQuantile
  val nag_deviates_studentized_range = g01fm

  val g01ha = StatsMvProb.bivNormalCdf
  val nag_prob_bivariate_normal = g01ha

  val g01hb = StatsMvProb.mvNormalCdf
  val nag_prob_multi_normal = g01hb

  val g01hc = StatsMvProb.mvStudentTCdf
  val nag_prob_multi_students_t = g01hc

  val g01ja = StatsMvProb.andersonDarlingSf
  val nag_prob_anderson_darling = g01ja

  val g01na = HypothesisTest.grubbsTest
  val nag_outlier_grubbs = g01na
end
