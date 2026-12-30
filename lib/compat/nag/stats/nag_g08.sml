(* NAG Mark 31.1 Chapter G08 compatibility facade.

   Implements: NAG_G08 *)
structure NagG08 :> NAG_G08 =
struct
  val g08aa = HypothesisTest.signTest
  val nag_sign_test = g08aa

  val g08ag = HypothesisTest.wilcoxonSignedRank
  val nag_wilcoxon_test = g08ag

  val g08ah = HypothesisTest.mannWhitneyU
  val nag_mann_whitney = g08ah

  val g08al = HypothesisTest.cochranQTest
  val nag_cochran_q = g08al

  val g08ba = HypothesisTest.moodScaleTest
  val nag_mood_scale = g08ba

  val g08bb = HypothesisTest.siegelTukeyTest
  val nag_siegel_tukey = g08bb

  val g08ca = HypothesisTest.ksTest1Sample
  val nag_ks_1sample = g08ca

  val g08cb = HypothesisTest.ksTest2Sample
  val nag_ks_2sample = g08cb

  val g08cc = HypothesisTest.andersonDarling
  val nag_anderson_darling = g08cc

  val g08cg = HypothesisTest.kruskalWallis
  val nag_kruskal_wallis = g08cg

  val g08da = HypothesisTest.friedmanTest
  val nag_friedman_test = g08da

  val g08db = HypothesisTest.runsTest
  val nag_runs_test = g08db
end
