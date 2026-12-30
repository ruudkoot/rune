(* Design of Experiments (`DoE`): orthogonal Latin squares, split-plot strata
   ANOVA, Balanced Incomplete Block Designs (BIBD), `2^(k-p)` fractional
   factorials with defining relations and aliasing, Central Composite and
   Box-Behnken response-surface designs, Fedorov D-optimal designs, and
   Newman-Keuls, Duncan, Scheffe, and linear contrast comparisons (`G04`).

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `G04` (`g04bb`, `g04bc`, `g04ca`, `g04da`,
   `g04db`, `g04ea`); R `stats::aov`, `agricolae`, `AlgDesign`, `FrF2`, `rsm`. *)
signature DOE =
sig
  (* Single ANOVA stratum or factor source row. *)
  type anova_row = {
    source : string,
    df : int,
    sumSq : real,
    meanSq : real,
    fStat : real option,
    pValue : real option
  }

  (* Latin square ANOVA table (`row`, `col`, `treatment`, `residual`). *)
  type latin_anova_result = {
    rows : anova_row vector,
    treatmentMeans : RealVector.vector,
    grandMean : real,
    residualMs : real,
    residualDf : int
  }

  (* Two-stratum split-plot ANOVA table (`wholePlot` and `subPlot` strata). *)
  type split_plot_result = {
    wholePlotStratum : anova_row vector,
    subPlotStratum : anova_row vector,
    wholePlotErrorMs : real,
    wholePlotErrorDf : int,
    subPlotErrorMs : real,
    subPlotErrorDf : int
  }

  (* Constructed Balanced Incomplete Block Design `(v, b, r, k, lambda)`. *)
  type bibd_design = {
    v : int,
    b : int,
    r : int,
    k : int,
    lambda : int,
    efficiency : real,
    blocks : int vector vector,
    incidence : Tensor.i64
  }

  (* Intra-block BIBD ANOVA result with adjusted treatment effects and efficiency factor. *)
  type bibd_anova_result = {
    rows : anova_row vector,
    adjustedMeans : RealVector.vector,
    efficiency : real,
    residualMs : real,
    residualDf : int
  }

  (* `2^(k-p)` fractional factorial design with defining relation, resolution, and alias chains. *)
  type frac_factorial_result = {
    design : Tensor.f64,
    k : int,
    p : int,
    nRuns : int,
    resolution : int,
    definingRelation : string vector,
    aliases : (string * string list) vector
  }

  (* Fedorov coordinate-exchange D-optimal experimental design result. *)
  type d_optimal_result = {
    selectedIndices : int vector,
    design : Tensor.f64,
    logDet : real,
    dEfficiency : real,
    iterations : int
  }

  (* Pairwise multiple-comparison entry for Newman-Keuls, Duncan, or Scheffe tests. *)
  type range_pair = {
    group1 : int,
    group2 : int,
    diff : real,
    se : real,
    statistic : real,
    criticalValue : real,
    pValue : real option,
    ci : (real * real) option,
    significant : bool
  }

  (* ---- Latin Squares, Split-Plot & BIBD (`G04BB`, `G04BC`) ---- *)

  (* `latinSquare {n, seed}` generates a randomized `n x n` Latin square with entries in `0..n-1`.

     Raises: `StatsError.Error` if `n < 1` or `n > 256`. *)
  val latinSquare : {n : int, seed : Word64.word} -> Tensor.i64

  (* `mutuallyOrthogonalLatinSquares {n}` constructs `n - 1` mutually orthogonal Latin squares for prime or supported prime-power order `n`.

     Supports all primes `n >= 3` and prime powers `4, 8, 9, 16, 25, 27`.

     Raises: `StatsError.Error` if `n` is `< 3`, unsupported, or `n = 6` (Euler's impossible order). *)
  val mutuallyOrthogonalLatinSquares : {n : int} -> Tensor.i64 vector

  (* `anovaLatinSquare spec` computes the complete Latin square ANOVA table for `row`, `col`, and `treatment`.

     Raises: `StatsError.Error` on shape mismatch, non-Latin design, insufficient df (`n < 3`), or non-finite responses.

     Equivalents: NAG `g04bb`; R `aov(y ~ row + col + trt)`. *)
  val anovaLatinSquare : {
    y : real vector,
    row : int vector,
    col : int vector,
    treatment : int vector
  } -> latin_anova_result

  (* `anovaSplitPlot spec` computes exact multi-stratum split-plot ANOVA with whole-plot (`block:wholePlot`) and subplot error terms.

     Raises: `StatsError.Error` on length mismatch, unbalanced/insufficient cells, zero error df, or non-finite values.

     Equivalents: NAG `g04bc`; R `aov(y ~ block + A * B + Error(block / A))`. *)
  val anovaSplitPlot : {
    y : real vector,
    block : int vector,
    wholePlot : int vector,
    subPlot : int vector
  } -> split_plot_result

  (* `bibdDesign {v, k, r}` constructs a Balanced Incomplete Block Design with `v` treatments, block size `k`, and replication `r`.

     Raises: `StatsError.Error` if parameters fail necessary divisibility conditions or no construction is available. *)
  val bibdDesign : {v : int, k : int, r : int} -> bibd_design

  (* `anovaBibd spec` computes intra-block BIBD ANOVA with adjusted treatment sums of squares and adjusted means.

     Raises: `StatsError.Error` on shape mismatch, insufficient treatments/blocks, disconnected design, or non-finite values.

     Equivalents: NAG `g04bb`. *)
  val anovaBibd : {
    y : real vector,
    treatment : int vector,
    block : int vector
  } -> bibd_anova_result

  (* ---- Fractional Factorials, Response Surface & D-Optimal Designs ---- *)

  (* `fractionalFactorial {k, generators}` constructs a `2^(k-p)` fractional factorial design, defining relation, resolution, and alias table.

     Each entry `(col, baseCols)` in `generators` sets factor `col` equal to the product of factors in `baseCols`.

     Raises: `StatsError.Error` on invalid `k`, duplicate/cyclic generators, or run count exceeding limits. *)
  val fractionalFactorial : {
    k : int,
    generators : (int * int list) list
  } -> frac_factorial_result

  (* `centralComposite {k, alpha, centerPoints}` constructs a `k`-factor Central Composite Design (`2^k` factorial + `2k` axial + center runs).

     When `alpha = NONE`, uses the rotatable axial distance `2^(k / 4)`.

     Raises: `StatsError.Error` on `k < 2`, `k > 10`, invalid `alpha <= 0`, or negative `centerPoints`. *)
  val centralComposite : {
    k : int,
    alpha : real option,
    centerPoints : int
  } -> Tensor.f64

  (* `boxBehnken {k, centerPoints}` constructs a `k`-factor 3-level Box-Behnken response-surface design (`k >= 3`).

     Raises: `StatsError.Error` on `k < 3`, `k > 12`, or negative `centerPoints`. *)
  val boxBehnken : {k : int, centerPoints : int} -> Tensor.f64

  (* `dOptimalDesign spec` selects `nRuns` rows from `[N, p]` candidate model matrix `candidates` maximizing `log det(X^T X)` via Fedorov exchange.

     Raises: `StatsError.Error` on rank-deficient candidate set, `nRuns < p`, `nRuns > N`, or limit violation.

     Equivalents: Fedorov (1972); R `AlgDesign::optFederov`. *)
  val dOptimalDesign : {
    limits : StatsLimits.t,
    candidates : Tensor.f64,
    nRuns : int,
    maxIter : int,
    nRestarts : int,
    rng : Random.gen
  } -> d_optimal_result * Random.gen

  (* ---- Multiple Comparisons & Linear Contrasts (`G04DB`) ---- *)

  (* `newmanKeuls {alpha} groups` performs the Student-Newman-Keuls step-down multiple-range test across group samples.

     Raises: `StatsError.Error` if fewer than 2 groups exist, MSE is zero, `alpha` is outside `(0, 1)`, or inputs are non-finite.

     Equivalents: NAG `g04db` (`nag_anova_confid_interval`); Student-Newman-Keuls. *)
  val newmanKeuls : {alpha : real} -> real vector vector -> range_pair vector

  (* `duncanTest {alpha} groups` performs Duncan's multiple-range test with adaptive protection levels `1 - (1 - alpha)^(r - 1)`.

     Raises: `StatsError.Error` if fewer than 2 groups exist, MSE is zero, `alpha` is outside `(0, 1)`, or inputs are non-finite.

     Equivalents: NAG `g04db`; Duncan (1955). *)
  val duncanTest : {alpha : real} -> real vector vector -> range_pair vector

  (* `scheffeTest {confLevel} groups` performs Scheffe's simultaneous all-pairs comparison with exact F-based p-values and CIs.

     Raises: `StatsError.Error` if fewer than 2 groups exist, MSE is zero, `confLevel` is outside `(0, 1)`, or inputs are non-finite.

     Equivalents: NAG `g04db`; Scheffe (1953). *)
  val scheffeTest : {confLevel : real} -> real vector vector -> range_pair vector

  (* `linearContrast {contrast, confLevel} groups` tests linear contrast `sum c_i * mu_i = 0` returning t-test, t CI, and Scheffe simultaneous CI.

     Raises: `StatsError.Error` on length mismatch, all-zero contrast, zero MSE, invalid `confLevel`, or non-finite inputs.

     Equivalents: NAG `g04da`. *)
  val linearContrast : {contrast : real vector, confLevel : real} -> real vector vector -> {
    estimate : real,
    se : real,
    tStat : real,
    df : int,
    pValue : real,
    tCi : real * real,
    scheffeCi : real * real,
    scheffePValue : real
  }
end
