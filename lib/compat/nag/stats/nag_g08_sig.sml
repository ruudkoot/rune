(* NAG Mark 31.1 Chapter `G08` compatibility facade: sign, Wilcoxon, Mann-Whitney
   U, Cochran's Q, Mood and Siegel-Tukey scale tests, exact 1-/2-sample KS,
   Anderson-Darling, Kruskal-Wallis, Friedman, and runs tests.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G08` (`g08aa`, `g08ag`, `g08ah`, `g08al`,
   `g08ba`, `g08bb`, `g08ca`, `g08cb`, `g08cc`, `g08cg`, `g08da`, `g08db`);
   `HypothesisTest`. *)
signature NAG_G08 =
sig
  (* `g08aa opts xs` performs the exact binomial sign test (`HypothesisTest.signTest`).

     Equivalents: NAG `g08aa` (`nag_sign_test`). *)
  val g08aa : {mu : real, confLevel : real, alternative : HypothesisTest.alternative} -> real vector -> HypothesisTest.test_result

  (* `nag_sign_test opts xs` performs the exact sign test (`g08aa`). *)
  val nag_sign_test : {mu : real, confLevel : real, alternative : HypothesisTest.alternative} -> real vector -> HypothesisTest.test_result

  (* `g08ag opts xs` performs the Wilcoxon signed-rank test (`HypothesisTest.wilcoxonSignedRank`).

     Equivalents: NAG `g08ag` (`nag_wilcoxon_test`). *)
  val g08ag : {
    mu : real, confLevel : real, alternative : HypothesisTest.alternative, exact : bool option, correct : bool
  } -> real vector -> HypothesisTest.test_result

  (* `nag_wilcoxon_test opts xs` performs the Wilcoxon signed-rank test (`g08ag`). *)
  val nag_wilcoxon_test : {
    mu : real, confLevel : real, alternative : HypothesisTest.alternative, exact : bool option, correct : bool
  } -> real vector -> HypothesisTest.test_result

  (* `g08ah opts samples` performs the Mann-Whitney U test (`HypothesisTest.mannWhitneyU`).

     Equivalents: NAG `g08ah` (`nag_mann_whitney`). *)
  val g08ah : {
    confLevel : real, alternative : HypothesisTest.alternative, exact : bool option, correct : bool
  } -> real vector * real vector -> HypothesisTest.test_result

  (* `nag_mann_whitney opts samples` performs the Mann-Whitney U test (`g08ah`). *)
  val nag_mann_whitney : {
    confLevel : real, alternative : HypothesisTest.alternative, exact : bool option, correct : bool
  } -> real vector * real vector -> HypothesisTest.test_result

  (* `g08al blocks` performs Cochran's Q test for matched binary treatments (`HypothesisTest.cochranQTest`). *)
  val g08al : int vector vector -> HypothesisTest.test_result

  (* `nag_cochran_q blocks` performs Cochran's Q test (`g08al`). *)
  val nag_cochran_q : int vector vector -> HypothesisTest.test_result

  (* `g08ba opts samples` performs Mood's two-sample rank scale test (`HypothesisTest.moodScaleTest`).

     Equivalents: NAG `g08ba` (`nag_mood_scale`). *)
  val g08ba : {alternative : HypothesisTest.alternative} -> real vector * real vector -> HypothesisTest.test_result

  (* `nag_mood_scale opts samples` performs Mood's scale test (`g08ba`). *)
  val nag_mood_scale : {alternative : HypothesisTest.alternative} -> real vector * real vector -> HypothesisTest.test_result

  (* `g08bb opts samples` performs the Siegel-Tukey rank scale test (`HypothesisTest.siegelTukeyTest`). *)
  val g08bb : {alternative : HypothesisTest.alternative, exact : bool option, correct : bool} -> real vector * real vector -> HypothesisTest.test_result

  (* `nag_siegel_tukey opts samples` performs the Siegel-Tukey scale test (`g08bb`). *)
  val nag_siegel_tukey : {alternative : HypothesisTest.alternative, exact : bool option, correct : bool} -> real vector * real vector -> HypothesisTest.test_result

  (* `g08ca opts xs` performs the exact one-sample Kolmogorov-Smirnov test (`HypothesisTest.ksTest1Sample`).

     Equivalents: NAG `g08ca` (`nag_ks_1sample`). *)
  val g08ca : {cdf : real -> real, alternative : HypothesisTest.alternative} -> real vector -> HypothesisTest.test_result

  (* `nag_ks_1sample opts xs` performs the one-sample KS test (`g08ca`). *)
  val nag_ks_1sample : {cdf : real -> real, alternative : HypothesisTest.alternative} -> real vector -> HypothesisTest.test_result

  (* `g08cb opts samples` performs the two-sample Kolmogorov-Smirnov test (`HypothesisTest.ksTest2Sample`).

     Equivalents: NAG `g08cb` (`nag_ks_2sample`). *)
  val g08cb : {alternative : HypothesisTest.alternative, exact : bool option} -> real vector * real vector -> HypothesisTest.test_result

  (* `nag_ks_2sample opts samples` performs the two-sample KS test (`g08cb`). *)
  val nag_ks_2sample : {alternative : HypothesisTest.alternative, exact : bool option} -> real vector * real vector -> HypothesisTest.test_result

  (* `g08cc xs` performs the Anderson-Darling normality test (`HypothesisTest.andersonDarling`). *)
  val g08cc : real vector -> HypothesisTest.test_result

  (* `nag_anderson_darling xs` performs the Anderson-Darling normality test (`g08cc`). *)
  val nag_anderson_darling : real vector -> HypothesisTest.test_result

  (* `g08cg groups` performs the Kruskal-Wallis rank-sum test (`HypothesisTest.kruskalWallis`).

     Equivalents: NAG `g08cg` (`nag_kruskal_wallis`). *)
  val g08cg : real vector vector -> HypothesisTest.test_result

  (* `nag_kruskal_wallis groups` performs the Kruskal-Wallis test (`g08cg`). *)
  val nag_kruskal_wallis : real vector vector -> HypothesisTest.test_result

  (* `g08da blocks` performs Friedman's rank-sum test (`HypothesisTest.friedmanTest`).

     Equivalents: NAG `g08da` (`nag_friedman_test`). *)
  val g08da : real vector vector -> HypothesisTest.test_result

  (* `nag_friedman_test blocks` performs Friedman's rank-sum test (`g08da`). *)
  val nag_friedman_test : real vector vector -> HypothesisTest.test_result

  (* `g08db opts xs` performs the Wald-Wolfowitz runs test (`HypothesisTest.runsTest`). *)
  val g08db : {alternative : HypothesisTest.alternative} -> real vector -> HypothesisTest.test_result

  (* `nag_runs_test opts xs` performs the Wald-Wolfowitz runs test (`g08db`). *)
  val nag_runs_test : {alternative : HypothesisTest.alternative} -> real vector -> HypothesisTest.test_result
end
