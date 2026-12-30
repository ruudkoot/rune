(* Parametric, non-parametric, contingency, goodness-of-fit, post-hoc, and
   multiple-testing hypothesis tests with exact p-values and confidence intervals.

   Area: Numerical computing and statistics *)
signature HYPOTHESIS_TEST =
sig
  (* Alternative hypothesis direction for one- and two-sided tests. *)
  datatype alternative =
      TwoSided (* Two-sided alternative hypothesis (`theta <> theta0`). *)
    | Less     (* Lower-tail one-sided alternative (`theta < theta0`). *)
    | Greater  (* Upper-tail one-sided alternative (`theta > theta0`). *)

  (* Sum-of-squares decomposition rule for factorial ANOVA. *)
  datatype anova_ss_type =
      TypeI   (* Sequential (hierarchical) sums of squares. *)
    | TypeII  (* Marginality-respecting partial sums of squares. *)
    | TypeIII (* Orthogonal sum-to-zero partial sums of squares. *)

  (* Centering statistic for Levene homogeneity-of-variance tests. *)
  datatype levene_center =
      LeveneMean   (* Classic Levene test centered at group sample means. *)
    | LeveneMedian (* Brown-Forsythe test centered at group sample medians. *)

  (* Confidence interval method for binomial proportions. *)
  datatype prop_ci_method =
      Wilson         (* Wilson score interval. *)
    | AgrestiCoull   (* Agresti-Coull adjusted Wald interval. *)
    | ClopperPearson (* Exact Clopper-Pearson beta quantile interval. *)
    | Wald           (* Asymptotic normal Wald interval. *)

  (* Correlation coefficient family for `corTest`. *)
  datatype cor_method =
      Pearson     (* Pearson product-moment correlation `r`. *)
    | Spearman    (* Spearman rank-order correlation `rho`. *)
    | KendallTauB (* Kendall's `tau-b` accounting for ties. *)
    | KendallTauC (* Stuart-Kendall's `tau-c` for rectangular/tied tables. *)

  (* Multiple-testing p-value adjustment and FDR control method. *)
  datatype adjust_method =
      Bonferroni        (* Bonferroni FWER adjustment `min(1, m * p)`. *)
    | Holm              (* Holm-Bonferroni step-down FWER adjustment. *)
    | Hochberg          (* Hochberg step-up FWER adjustment. *)
    | Hommel            (* Hommel closed-testing FWER adjustment. *)
    | Sidak             (* Dunn-Sidak FWER adjustment `1 - (1 - p)^m`. *)
    | BenjaminiHochberg (* Benjamini-Hochberg step-up FDR control. *)
    | BenjaminiYekutieli (* Benjamini-Yekutieli step-up FDR under arbitrary dependence. *)
    | StoreyQ           (* Storey-Tibshirani adaptive q-value FDR estimate. *)

  (* Unified result record returned by hypothesis test procedures. *)
  type test_result = {
    method : string,
    statistic : real,
    df : real option,
    pValue : real,
    ci : (real * real) option,
    estimate : real option,
    nullValue : real,
    alternative : alternative
  }

  (* Single term row in a factorial ANOVA table. *)
  type factorial_row = {
    term : string,
    df : int,
    sumSq : real,
    meanSq : real,
    fStat : real,
    pValue : real
  }

  (* Full factorial ANOVA decomposition including residual sum of squares. *)
  type factorial_anova_result = {
    rows : factorial_row vector,
    residualDf : int,
    residualSs : real,
    residualMs : real,
    ssType : anova_ss_type
  }

  (* Repeated-measures one-way ANOVA result with Greenhouse-Geisser and Huynh-Feldt corrections. *)
  type rm_anova_result = {
    fStat : real,
    dfNum : real,
    dfDen : real,
    pValue : real,
    ggEpsilon : real,
    ggDfNum : real,
    ggDfDen : real,
    ggPValue : real,
    hfEpsilon : real,
    hfDfNum : real,
    hfDfDen : real,
    hfPValue : real
  }

  (* Pairwise or many-to-one post-hoc comparison entry. *)
  type posthoc_pair = {
    group1 : int,
    group2 : int,
    diff : real,
    se : real,
    statistic : real,
    df : real option,
    ci : (real * real) option,
    pValue : real
  }

  (* ---- Parametric Location, Scale & ANOVA Tests ---- *)

  (* `tTestOneSample opts xs` performs a one-sample Student's t-test against `#mu opts`.

     Raises: `StatsError.Error` if `xs` has fewer than 2 points, zero variance, non-finite inputs, or invalid `opts`.

     Example: `Real.abs (#pValue (tTestOneSample {mu = 2.0, confLevel = 0.95, alternative = TwoSided} (Vector.fromList [1.0, 2.0, 3.0])) - 1.0) < 1.0e~12` *)
  val tTestOneSample : {mu : real, confLevel : real, alternative : alternative} -> real vector -> test_result

  (* `tTestTwoSample opts (xs, ys)` performs a two-sample Student (`equalVar = true`) or Welch (`equalVar = false`) t-test.

     Raises: `StatsError.Error` if either sample has fewer than 2 points, zero pooled/combined variance, non-finite inputs, or invalid `opts`. *)
  val tTestTwoSample : {mu : real, equalVar : bool, confLevel : real, alternative : alternative} -> real vector * real vector -> test_result

  (* `tTestPaired opts (xs, ys)` performs a paired-sample Student's t-test on `xs - ys`.

     Raises: `StatsError.Error` if lengths differ, fewer than 2 pairs exist, difference variance is zero, or inputs are invalid. *)
  val tTestPaired : {mu : real, confLevel : real, alternative : alternative} -> real vector * real vector -> test_result

  (* `zTestOneSample opts xs` performs a one-sample Gaussian z-test with known standard deviation `#sigma opts`.

     Raises: `StatsError.Error` if `xs` is empty, contains non-finite values, or `#sigma opts <= 0`. *)
  val zTestOneSample : {mu : real, sigma : real, confLevel : real, alternative : alternative} -> real vector -> test_result

  (* `zTestTwoSample opts (xs, ys)` performs a two-sample Gaussian z-test with known standard deviations.

     Raises: `StatsError.Error` if either sample is empty, contains non-finite values, or standard deviations are non-positive. *)
  val zTestTwoSample : {mu : real, sigmaX : real, sigmaY : real, confLevel : real, alternative : alternative} -> real vector * real vector -> test_result

  (* `anovaOneWay groups` performs classical equal-variance one-way ANOVA across two or more groups.

     Raises: `StatsError.Error` if fewer than 2 groups exist, any group is empty, within-group MS is zero, or values are non-finite. *)
  val anovaOneWay : real vector vector -> test_result

  (* `anovaWelch groups` performs Welch's heteroscedastic one-way ANOVA across two or more groups.

     Raises: `StatsError.Error` if fewer than 2 groups exist, any group has fewer than 2 points or zero variance, or values are non-finite. *)
  val anovaWelch : real vector vector -> test_result

  (* `anovaFactorial opts data` computes Type I, II, or III factorial ANOVA across integer-coded factor columns.

     Raises: `StatsError.Error` if factors are empty, lengths mismatch, residual df is 0, or inputs are invalid. *)
  val anovaFactorial : {ssType : anova_ss_type} -> {y : real vector, factors : int vector vector} -> factorial_anova_result

  (* `anovaRepeatedMeasures subjects` runs one-way within-subjects repeated-measures ANOVA on a `[nSubjects, kConditions]` table.

     Raises: `StatsError.Error` if fewer than 2 subjects or 2 conditions exist, rows differ in length, or values are non-finite. *)
  val anovaRepeatedMeasures : real vector vector -> rm_anova_result

  (* `tukeyHsd opts groups` computes Tukey-Kramer HSD all-pairs comparisons with exact Studentized range p-values and CIs.

     Raises: `StatsError.Error` if fewer than 2 groups exist, any group is empty, MSE is zero, or `confLevel` is invalid. *)
  val tukeyHsd : {confLevel : real} -> real vector vector -> posthoc_pair vector

  (* `dunnettTest opts groups` compares each treatment group against control group index `#control opts`.

     Raises: `StatsError.Error` if `#control opts` is out of bounds, fewer than 2 groups exist, MSE is zero, or `opts` are invalid. *)
  val dunnettTest : {control : int, confLevel : real, alternative : alternative} -> real vector vector -> posthoc_pair vector

  (* `gamesHowell opts groups` performs Games-Howell unequal-variance pairwise comparisons using Welch df and Studentized range q.

     Raises: `StatsError.Error` if fewer than 2 groups exist, any group has `< 2` points or zero variance, or `confLevel` is invalid. *)
  val gamesHowell : {confLevel : real} -> real vector vector -> posthoc_pair vector

  (* `fTestVar opts (xs, ys)` tests equality of variance ratio `var(xs) / var(ys)` against `#ratio opts`.

     Raises: `StatsError.Error` if either sample has `< 2` points, zero variance, non-finite values, or invalid `opts`. *)
  val fTestVar : {ratio : real, confLevel : real, alternative : alternative} -> real vector * real vector -> test_result

  (* `leveneTest opts groups` tests homogeneity of variance across groups using mean or median (Brown-Forsythe) centering.

     Raises: `StatsError.Error` if fewer than 2 groups exist, total points are insufficient, or values are non-finite. *)
  val leveneTest : {center : levene_center} -> real vector vector -> test_result

  (* `bartlettTest groups` performs Bartlett's chi-square test of homogeneity of variances across groups.

     Raises: `StatsError.Error` if fewer than 2 groups exist, any group has `< 2` points or zero variance, or values are non-finite. *)
  val bartlettTest : real vector vector -> test_result

  (* `flignerKilleenTest groups` performs the non-parametric median-centered Fligner-Killeen test of equal variances.

     Raises: `StatsError.Error` if fewer than 2 groups exist, total points are insufficient, or values are non-finite. *)
  val flignerKilleenTest : real vector vector -> test_result

  (* `propTest opts (successes, trials)` performs an asymptotic one-sample proportion score test with Wilson CI.

     Raises: `StatsError.Error` if `trials <= 0`, `successes` is outside `[0, trials]`, or `opts` are invalid. *)
  val propTest : {p0 : real, confLevel : real, alternative : alternative, correct : bool} -> int * int -> test_result

  (* `propTestTwoSample opts ((x1, n1), (x2, n2))` tests equality of two binomial proportions with optional Yates continuity correction.

     Raises: `StatsError.Error` if counts are out of range, sample sizes are non-positive, or `confLevel` is invalid. *)
  val propTestTwoSample : {confLevel : real, alternative : alternative, correct : bool} -> (int * int) * (int * int) -> test_result

  (* `binomTestExact opts (successes, trials)` runs an exact two-sided or one-sided binomial test with Clopper-Pearson CI.

     Raises: `StatsError.Error` if `trials <= 0`, `successes` is outside `[0, trials]`, or `opts` are invalid. *)
  val binomTestExact : {p : real, confLevel : real, alternative : alternative} -> int * int -> test_result

  (* `propCi method opts (successes, trials)` computes a binomial proportion confidence interval `(lo, hi)`.

     Raises: `StatsError.Error` if `trials <= 0`, `successes` is outside `[0, trials]`, or `confLevel` is outside `(0, 1)`. *)
  val propCi : prop_ci_method -> {confLevel : real} -> int * int -> real * real

  (* `corTest opts (xs, ys)` tests correlation between `xs` and `ys` under Pearson, Spearman, Kendall tau-b, or tau-c.

     Raises: `StatsError.Error` if lengths differ, sample size is too small, vectors are constant, or values are non-finite. *)
  val corTest : {method : cor_method, confLevel : real, alternative : alternative} -> real vector * real vector -> test_result

  (* ---- Contingency Tables & Goodness-of-Fit ---- *)

  (* `chiSqTest opts counts` performs a one-way Pearson chi-square goodness-of-fit test against `#probs opts` (uniform when `NONE`).

     Raises: `StatsError.Error` if `counts` is empty, has negative counts, sums to 0, or `probs` is invalid. *)
  val chiSqTest : {probs : real vector option} -> int vector -> test_result

  (* `chiSqCont opts table` performs a Pearson chi-square independence test on an `r x c` count table, with optional Yates or Monte Carlo p-value.

     Raises: `StatsError.Error` if `table` is smaller than `2 x 2`, ragged, negative, has zero marginals, or `nSim` exceeds limits. *)
  val chiSqCont : {correct : bool, simulatePValue : bool, nSim : int, seed : Word64.word} -> int vector vector -> test_result

  (* `gTest opts table` performs a log-likelihood ratio G-test of independence on an `r x c` table with optional Williams' correction.

     Raises: `StatsError.Error` if `table` is smaller than `2 x 2`, ragged, negative, or has zero marginals. *)
  val gTest : {williams : bool} -> int vector vector -> test_result

  (* `fisherExact2x2 opts ((a, b), (c, d))` runs Fisher's exact 2x2 test matching R `stats::fisher.test` ordering, conditional MLE OR, and exact CI.

     Raises: `StatsError.Error` if any cell is negative, marginals are zero, or `opts` are invalid. *)
  val fisherExact2x2 : {orNull : real, confLevel : real, alternative : alternative} -> (int * int) * (int * int) -> test_result

  (* `fisherExactRxC opts table` runs Freeman-Halton exact Fisher test for small tables or deterministic Monte Carlo Patefield simulation above `defaultLimits`.

     Raises: `StatsError.Error` if `table` is smaller than `2 x 2`, ragged, negative, or has zero marginals. *)
  val fisherExactRxC : {seed : Word64.word} -> int vector vector -> test_result

  (* `fisherExactRxCWithLimits lim opts table` runs Freeman-Halton exact or Monte Carlo Fisher test on `table` under budget `lim`.

     When `exactOnly = true` and exact states exceed `#maxExactStates lim`, it raises `StatsError.LimitExceeded` before allocation.

     Raises: `StatsError.Error` (`LimitExceeded`, `InvalidInput`, or `ShapeMismatch`) on invalid table or exceeded exact state budget. *)
  val fisherExactRxCWithLimits : StatsLimits.t -> {exactOnly : bool, seed : Word64.word} -> int vector vector -> test_result

  (* `mcnemarTest opts ((a, b), (c, d))` tests marginal homogeneity in a paired 2x2 table with optional Edwards continuity correction.

     Raises: `StatsError.Error` if any cell count is negative. *)
  val mcnemarTest : {correct : bool} -> (int * int) * (int * int) -> test_result

  (* `cochranMantelHaenszel opts strata` runs the Cochran-Mantel-Haenszel stratified 2x2 test and Mantel-Haenszel common odds ratio.

     Raises: `StatsError.Error` if `strata` is empty, any cell is negative, or total informative variance is zero. *)
  val cochranMantelHaenszel : {correct : bool, confLevel : real, alternative : alternative} -> ((int * int) * (int * int)) vector -> test_result

  (* `shapiroWilk xs` performs the Royston AS R94 Shapiro-Wilk normality test for `3 <= n <= 5000`.

     Raises: `StatsError.Error` if `n < 3`, `n > 5000`, `xs` is constant, or `xs` contains non-finite values. *)
  val shapiroWilk : real vector -> test_result

  (* `andersonDarling xs` performs the Stephens-corrected Anderson-Darling normality test.

     Raises: `StatsError.Error` if `n < 4`, `xs` has zero variance, or `xs` contains non-finite values. *)
  val andersonDarling : real vector -> test_result

  (* `jarqueBera xs` performs the Jarque-Bera skewness-kurtosis normality test.

     Raises: `StatsError.Error` if `n < 3`, `xs` has zero variance, or `xs` contains non-finite values. *)
  val jarqueBera : real vector -> test_result

  (* `dagostinoPearson xs` performs the D'Agostino-Pearson `K^2` omnibus normality test.

     Raises: `StatsError.Error` if `n < 8`, `xs` has zero variance, or `xs` contains non-finite values. *)
  val dagostinoPearson : real vector -> test_result

  (* `lilliefors xs` performs the Lilliefors (Kolmogorov-Smirnov with estimated mean/sd) normality test.

     Raises: `StatsError.Error` if `n < 5`, `xs` has zero variance, or `xs` contains non-finite values. *)
  val lilliefors : real vector -> test_result

  (* `ksTest1Sample opts xs` performs an exact Marsaglia-Tsang-Wang (two-sided) or Birnbaum-Tingey (one-sided) one-sample Kolmogorov-Smirnov test.

     Raises: `StatsError.Error` if `xs` is empty, contains non-finite values, or `cdf` returns non-finite or out-of-range values. *)
  val ksTest1Sample : {cdf : real -> real, alternative : alternative} -> real vector -> test_result

  (* `ksTest2Sample opts (xs, ys)` performs a two-sample Kolmogorov-Smirnov test using Kim-Jennrich exact DP when tie-free or asymptotic series.

     Raises: `StatsError.Error` if either sample is empty or contains non-finite values. *)
  val ksTest2Sample : {alternative : alternative, exact : bool option} -> real vector * real vector -> test_result

  (* `cramerVonMises opts xs` performs a one-sample Cramer-von Mises goodness-of-fit test against continuous `#cdf opts`.

     Raises: `StatsError.Error` if `xs` is empty, contains non-finite values, or `cdf` returns invalid values. *)
  val cramerVonMises : {cdf : real -> real} -> real vector -> test_result

  (* ---- Non-Parametric & Multiple Testing ---- *)

  (* `mannWhitneyU opts (xs, ys)` computes the Mann-Whitney U test (exact DP for `n1 + n2 <= 60` tie-free) and Hodges-Lehmann location shift & CI.

     Raises: `StatsError.Error` if either sample is empty, contains non-finite values, or `confLevel` is invalid. *)
  val mannWhitneyU : {confLevel : real, alternative : alternative, exact : bool option, correct : bool} -> real vector * real vector -> test_result

  (* `wilcoxonSignedRank opts xs` runs the one-sample Wilcoxon signed-rank test around `#mu opts` with Hodges-Lehmann pseudomedian & CI.

     Raises: `StatsError.Error` if `xs` is empty, all values equal `#mu opts`, or inputs are non-finite or invalid. *)
  val wilcoxonSignedRank : {mu : real, confLevel : real, alternative : alternative, exact : bool option, correct : bool} -> real vector -> test_result

  (* `wilcoxonSignedRankPaired opts (xs, ys)` runs the paired Wilcoxon signed-rank test on `xs - ys`.

     Raises: `StatsError.Error` if lengths differ, samples are empty, all differences equal `#mu opts`, or inputs are invalid. *)
  val wilcoxonSignedRankPaired : {mu : real, confLevel : real, alternative : alternative, exact : bool option, correct : bool} -> real vector * real vector -> test_result

  (* `kruskalWallis groups` performs the tie-corrected Kruskal-Wallis rank-sum test across two or more groups.

     Raises: `StatsError.Error` if fewer than 2 groups exist, any group is empty, all values are tied, or inputs are non-finite. *)
  val kruskalWallis : real vector vector -> test_result

  (* `dunnTest opts groups` performs Dunn's tie-corrected pairwise post-hoc rank-sum comparisons with `pAdjust` correction.

     Raises: `StatsError.Error` if fewer than 2 groups exist, any group is empty, all values are tied, or inputs are non-finite. *)
  val dunnTest : {adjust : adjust_method} -> real vector vector -> posthoc_pair vector

  (* `friedmanTest blocks` performs Friedman's rank-sum test across `nBlocks >= 2` rows and `kTreatments >= 2` columns.

     Raises: `StatsError.Error` if fewer than 2 blocks or 2 treatments exist, rows differ in length, or values are non-finite. *)
  val friedmanTest : real vector vector -> test_result

  (* `signTest opts xs` performs an exact binomial sign test for the median around `#mu opts`.

     Raises: `StatsError.Error` if `xs` is empty, contains non-finite values, or `#confLevel opts` is invalid. *)
  val signTest : {mu : real, confLevel : real, alternative : alternative} -> real vector -> test_result

  (* `runsTest opts xs` performs the Wald-Wolfowitz runs test around the sample median.

     Raises: `StatsError.Error` if fewer than 2 observations exist above/below the median or inputs are non-finite. *)
  val runsTest : {alternative : alternative} -> real vector -> test_result

  (* `moodsMedianTest groups` performs Mood's median chi-square test across two or more groups.

     Raises: `StatsError.Error` if fewer than 2 groups exist, any group is empty, or values are non-finite. *)
  val moodsMedianTest : real vector vector -> test_result

  (* `pAdjust method ps` adjusts a vector of raw p-values in `[0, 1]` for multiple testing under `method`.

     Raises: `StatsError.Error` if any p-value is non-finite or outside `[0, 1]`.

     Example: `Real.abs (Vector.sub (pAdjust Bonferroni (Vector.fromList [0.01, 0.04]), 0) - 0.02) < 1.0e~14` *)
  val pAdjust : adjust_method -> real vector -> real vector

  (* ---- Outliers, Exact Durbin-Watson & Additional Non-Parametric Tests (`G01`, `G08`) ---- *)

  (* `grubbsTest opts xs` performs Grubbs' test for a single outlier in a normal sample (`TwoSided`, `Greater` max, or `Less` min).

     Raises: `StatsError.Error` if `n < 3`, variance is zero, or inputs contain non-finite values.

     Equivalents: NAG `g01*`; R `outliers::grubbs.test`. *)
  val grubbsTest : {alternative : alternative} -> real vector -> {
    statistic : real,
    pValue : real,
    outlierIndex : int,
    outlierValue : real,
    alternative : alternative
  }

  (* `durbinWatsonExact opts` computes the Durbin-Watson statistic and exact Imhof characteristic-function p-value for OLS residuals on design matrix `x`.

     Raises: `StatsError.Error` on shape mismatch, insufficient df (`n <= rank(x)`), zero residual norm, or non-finite inputs.

     Equivalents: NAG `g01ep`; Imhof (1961); R `lmtest::dwtest(..., exact = TRUE)`. *)
  val durbinWatsonExact : {
    x : Tensor.f64,
    residuals : RealVector.vector,
    alternative : alternative
  } -> {
    statistic : real,
    pValue : real,
    pValueLower : real,
    pValueUpper : real,
    eigenvalues : RealVector.vector
  }

  (* `moodScaleTest opts (xs, ys)` performs Mood's two-sample non-parametric rank test for equality of scale matching R `stats::mood.test`.

     Raises: `StatsError.Error` if either sample is empty, total sample size `< 3`, variance is zero, or values are non-finite.

     Equivalents: NAG `g08ba`; R `stats::mood.test`. *)
  val moodScaleTest : {alternative : alternative} -> real vector * real vector -> test_result

  (* `siegelTukeyTest opts (xs, ys)` performs the Siegel-Tukey interleaved-rank two-sample test for equality of scale.

     Uses exact small-sample Mann-Whitney DP when tie-free and `n1 + n2 <= 60`, otherwise tie-corrected normal approximation.

     Raises: `StatsError.Error` if either sample is empty, values are constant, or inputs are non-finite.

     Equivalents: NAG `g08*`; Siegel & Tukey (1960). *)
  val siegelTukeyTest : {alternative : alternative, exact : bool option, correct : bool} -> real vector * real vector -> test_result

  (* `cochranQTest blocks` performs Cochran's Q test for `k >= 2` matched binary (`0` or `1`) treatments across `b >= 2` blocks.

     Raises: `StatsError.Error` if `blocks` is ragged, has `< 2` blocks or treatments, contains non-binary values, or has zero informative blocks.

     Equivalents: NAG `g08*`; Cochran (1950). *)
  val cochranQTest : int vector vector -> test_result

  (* `mannWhitneyExactCdf {n1, n2, u}` computes the exact tie-free Mann-Whitney `U` CDF `P(U <= u)` and SF `P(U >= u)` by dynamic programming.

     Raises: `StatsError.Error` on `n1 < 1`, `n2 < 1`, or `n1 * n2` exceeding `StatsLimits.default`. *)
  val mannWhitneyExactCdf : {n1 : int, n2 : int, u : int} -> {cdf : real, sf : real, pmf : real}

  (* `wilcoxonSignedRankExactCdf {n, w}` computes the exact tie-free Wilcoxon signed-rank `W+` CDF `P(W+ <= w)` and SF `P(W+ >= w)` by DP.

     Raises: `StatsError.Error` on `n < 1` or `n * (n + 1) div 2` exceeding `StatsLimits.default`. *)
  val wilcoxonSignedRankExactCdf : {n : int, w : int} -> {cdf : real, sf : real, pmf : real}
end
