(* NAG Mark 31.1 Chapter `G04` compatibility facade: Latin squares, MOLS,
   split-plot and BIBD ANOVA, fractional factorials, CCD/Box-Behnken, Fedorov
   D-optimal designs, multiple comparisons, and linear contrasts.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `G04` (`g04bb`, `g04bc`, `g04ca`, `g04da`,
   `g04db`, `g04ea`); `Doe`, `HypothesisTest`. *)
signature NAG_G04 =
sig
  (* `g04bb args` performs Latin square ANOVA (`Doe.anovaLatinSquare`).

     Equivalents: NAG `g04bb` (`nag_anova_latin_square`). *)
  val g04bb : {y : real vector, row : int vector, col : int vector, treatment : int vector} -> Doe.latin_anova_result

  (* `nag_anova_latin_square args` performs Latin square ANOVA (`g04bb`). *)
  val nag_anova_latin_square : {y : real vector, row : int vector, col : int vector, treatment : int vector} -> Doe.latin_anova_result

  (* `g04bc args` performs two-stratum split-plot ANOVA (`Doe.anovaSplitPlot`).

     Equivalents: NAG `g04bc` (`nag_anova_split_plot`). *)
  val g04bc : {y : real vector, block : int vector, wholePlot : int vector, subPlot : int vector} -> Doe.split_plot_result

  (* `nag_anova_split_plot args` performs split-plot ANOVA (`g04bc`). *)
  val nag_anova_split_plot : {y : real vector, block : int vector, wholePlot : int vector, subPlot : int vector} -> Doe.split_plot_result

  (* `g04bd args` performs intra-block BIBD ANOVA (`Doe.anovaBibd`). *)
  val g04bd : {y : real vector, treatment : int vector, block : int vector} -> Doe.bibd_anova_result

  (* `nag_anova_bibd args` performs intra-block BIBD ANOVA (`g04bd`). *)
  val nag_anova_bibd : {y : real vector, treatment : int vector, block : int vector} -> Doe.bibd_anova_result

  (* `g04ca opts data` performs factorial ANOVA (`HypothesisTest.anovaFactorial`).

     Equivalents: NAG `g04ca` (`nag_anova_factorial`). *)
  val g04ca : {ssType : HypothesisTest.anova_ss_type} -> {y : real vector, factors : int vector vector} -> HypothesisTest.factorial_anova_result

  (* `nag_anova_factorial opts data` performs factorial ANOVA (`g04ca`). *)
  val nag_anova_factorial : {ssType : HypothesisTest.anova_ss_type} -> {y : real vector, factors : int vector vector} -> HypothesisTest.factorial_anova_result

  (* `g04da opts groups` tests a linear contrast across groups (`Doe.linearContrast`).

     Equivalents: NAG `g04da` (`nag_anova_contrast`). *)
  val g04da : {contrast : real vector, confLevel : real} -> real vector vector -> {
    estimate : real, se : real, tStat : real, df : int, pValue : real,
    tCi : real * real, scheffeCi : real * real, scheffePValue : real
  }

  (* `nag_anova_contrast opts groups` tests a linear contrast (`g04da`). *)
  val nag_anova_contrast : {contrast : real vector, confLevel : real} -> real vector vector -> {
    estimate : real, se : real, tStat : real, df : int, pValue : real,
    tCi : real * real, scheffeCi : real * real, scheffePValue : real
  }

  (* `g04db opts groups` computes Tukey-Kramer HSD simultaneous intervals (`HypothesisTest.tukeyHsd`).

     Equivalents: NAG `g04db` (`nag_anova_confid_interval`). *)
  val g04db : {confLevel : real} -> real vector vector -> HypothesisTest.posthoc_pair vector

  (* `nag_anova_confid_interval opts groups` computes Tukey-Kramer HSD intervals (`g04db`). *)
  val nag_anova_confid_interval : {confLevel : real} -> real vector vector -> HypothesisTest.posthoc_pair vector

  (* `g04dc opts groups` performs Student-Newman-Keuls comparisons (`Doe.newmanKeuls`). *)
  val g04dc : {alpha : real} -> real vector vector -> Doe.range_pair vector

  (* `nag_anova_newman_keuls opts groups` performs Student-Newman-Keuls comparisons (`g04dc`). *)
  val nag_anova_newman_keuls : {alpha : real} -> real vector vector -> Doe.range_pair vector

  (* `g04dd opts groups` performs Duncan's multiple-range test (`Doe.duncanTest`). *)
  val g04dd : {alpha : real} -> real vector vector -> Doe.range_pair vector

  (* `nag_anova_duncan opts groups` performs Duncan's multiple-range test (`g04dd`). *)
  val nag_anova_duncan : {alpha : real} -> real vector vector -> Doe.range_pair vector

  (* `g04de opts groups` performs Scheffe's simultaneous all-pairs comparisons (`Doe.scheffeTest`). *)
  val g04de : {confLevel : real} -> real vector vector -> Doe.range_pair vector

  (* `nag_anova_scheffe opts groups` performs Scheffe's all-pairs comparisons (`g04de`). *)
  val nag_anova_scheffe : {confLevel : real} -> real vector vector -> Doe.range_pair vector

  (* `g04ea args` generates a randomized Latin square (`Doe.latinSquare`). *)
  val g04ea : {n : int, seed : Word64.word} -> Tensor.i64

  (* `nag_doe_latin_square args` generates a randomized Latin square (`g04ea`). *)
  val nag_doe_latin_square : {n : int, seed : Word64.word} -> Tensor.i64

  (* `g04eb args` constructs mutually orthogonal Latin squares (`Doe.mutuallyOrthogonalLatinSquares`). *)
  val g04eb : {n : int} -> Tensor.i64 vector

  (* `nag_doe_mols args` constructs mutually orthogonal Latin squares (`g04eb`). *)
  val nag_doe_mols : {n : int} -> Tensor.i64 vector

  (* `g04ec args` constructs a Balanced Incomplete Block Design (`Doe.bibdDesign`). *)
  val g04ec : {v : int, k : int, r : int} -> Doe.bibd_design

  (* `nag_doe_bibd args` constructs a Balanced Incomplete Block Design (`g04ec`). *)
  val nag_doe_bibd : {v : int, k : int, r : int} -> Doe.bibd_design

  (* `g04ed args` constructs a `2^(k-p)` fractional factorial design (`Doe.fractionalFactorial`). *)
  val g04ed : {k : int, generators : (int * int list) list} -> Doe.frac_factorial_result

  (* `nag_doe_frac_factorial args` constructs a fractional factorial design (`g04ed`). *)
  val nag_doe_frac_factorial : {k : int, generators : (int * int list) list} -> Doe.frac_factorial_result

  (* `g04ee args` constructs a Central Composite Design (`Doe.centralComposite`). *)
  val g04ee : {k : int, alpha : real option, centerPoints : int} -> Tensor.f64

  (* `nag_doe_ccd args` constructs a Central Composite Design (`g04ee`). *)
  val nag_doe_ccd : {k : int, alpha : real option, centerPoints : int} -> Tensor.f64

  (* `g04ef args` constructs a Box-Behnken response-surface design (`Doe.boxBehnken`). *)
  val g04ef : {k : int, centerPoints : int} -> Tensor.f64

  (* `nag_doe_box_behnken args` constructs a Box-Behnken design (`g04ef`). *)
  val nag_doe_box_behnken : {k : int, centerPoints : int} -> Tensor.f64

  (* `g04eg args` computes a Fedorov D-optimal experimental design (`Doe.dOptimalDesign`). *)
  val g04eg : {
    limits : StatsLimits.t, candidates : Tensor.f64, nRuns : int,
    maxIter : int, nRestarts : int, rng : Random.gen
  } -> Doe.d_optimal_result * Random.gen

  (* `nag_doe_d_optimal args` computes a Fedorov D-optimal design (`g04eg`). *)
  val nag_doe_d_optimal : {
    limits : StatsLimits.t, candidates : Tensor.f64, nRuns : int,
    maxIter : int, nRestarts : int, rng : Random.gen
  } -> Doe.d_optimal_result * Random.gen
end
