(* Multi-way contingency tables, cross-tabulation, marginalization,
   Deming-Stephan Iterative Proportional Fitting (`loglin`) log-linear models,
   and binary / ordered latent-variable probit models (`G11`).

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `G11` (`g11aa`, `g11ba`, `g11ca`, `g11sa`);
   R `stats::loglin`, `MASS::polr(method = "probit")`. *)
signature CONTINGENCY =
sig
  (* Immutable multi-way contingency table of non-negative cell counts. *)
  type table

  (* Result of Deming-Stephan Iterative Proportional Fitting log-linear model (`loglin`). *)
  type loglin_result = {
    fitted : table,
    lrt : real,
    pearson : real,
    df : int,
    lrtPValue : real,
    pearsonPValue : real,
    iterations : int,
    maxMarginDiff : real,
    converged : bool
  }

  (* Fitted binary latent-variable probit model. *)
  type probit_fit = {
    coef : Tensor.f64,
    se : Tensor.f64,
    zStats : Tensor.f64,
    pValues : Tensor.f64,
    fittedProbs : Tensor.f64,
    logLik : real,
    nullLogLik : real,
    deviance : real,
    aic : real,
    bic : real,
    iterations : int,
    converged : bool
  }

  (* Fitted McKelvey-Zavoina ordered probit model for `K >= 3` ordinal classes `0..K-1`. *)
  type ordered_probit_fit = {
    slopes : Tensor.f64,
    thresholds : Tensor.f64,
    slopeSe : Tensor.f64,
    thresholdSe : Tensor.f64,
    fittedProbs : Tensor.f64,
    logLik : real,
    aic : real,
    bic : real,
    nClasses : int,
    iterations : int,
    converged : bool
  }

  (* ---- Multi-Way Contingency Table Construction & Marginalization ---- *)

  (* `fromCounts {dims, counts}` constructs a multi-way contingency table from axis lengths `dims` and row-major non-negative `counts`.

     Raises: `StatsError.Error` on invalid `dims`, length mismatch, negative or non-finite counts, or size limit violation. *)
  val fromCounts : {dims : int vector, counts : RealVector.vector} -> table

  (* `crosstab {dims, observations}` tabulates an `[n, k]` integer observation matrix into a `k`-way table with axis sizes `dims`.

     Raises: `StatsError.Error` on shape mismatch, out-of-range category codes, or size limit violation.

     Equivalents: NAG `g11ba`. *)
  val crosstab : {dims : int vector, observations : Tensor.i64} -> table

  (* `tableDims tbl` returns the axis dimensions `[d_0, ..., d_{k-1}]` of `tbl`. *)
  val tableDims : table -> int vector

  (* `tableCounts tbl` returns the row-major flat count vector of `tbl`. *)
  val tableCounts : table -> RealVector.vector

  (* `totalCount tbl` returns the sum of all cell counts in `tbl`. *)
  val totalCount : table -> real

  (* `marginal tbl axes` sums `tbl` over all dimensions not listed in `axes`, preserving the axis order of `axes`.

     Raises: `StatsError.Error` on empty, duplicate, or out-of-bounds axis indices. *)
  val marginal : table -> int list -> table

  (* ---- Iterative Proportional Fitting Log-Linear Models (`G11`) ---- *)

  (* `loglin spec` fits a hierarchical log-linear model matching every marginal clique in `margins` via Deming-Stephan IPF.

     Raises: `StatsError.Error` on empty/invalid `margins`, invalid `maxIter`/`tol`, or limit violation.

     Equivalents: NAG `g11ca`; R `stats::loglin`; Deming & Stephan (1940). *)
  val loglin : {
    limits : StatsLimits.t,
    table : table,
    margins : int list list,
    maxIter : int,
    tol : real
  } -> loglin_result

  (* ---- Latent-Variable Binary & Ordered Probit Models (`G11`) ---- *)

  (* `fitProbit spec` fits a binary latent-variable probit model `P(Y = 1 | x) = Phi(x^T beta)` by Newton-Raphson MLE.

     Raises: `StatsError.Error` on shape mismatch, non-binary `y`, rank deficiency, non-finite inputs, or limit violation.

     Equivalents: NAG `g11aa`; R `glm(..., family = binomial(link = "probit"))`. *)
  val fitProbit : {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.i64,
    maxIter : int,
    tol : real
  } -> probit_fit

  (* `fitOrderedProbit spec` fits a McKelvey-Zavoina ordered probit model for ordinal outcomes `0..K-1` (`K >= 3`) without intercept in `x`.

     Raises: `StatsError.Error` on shape mismatch, fewer than 3 outcome levels, non-finite inputs, or limit violation.

     Equivalents: NAG `g11aa`; R `MASS::polr(..., method = "probit")`. *)
  val fitOrderedProbit : {
    limits : StatsLimits.t,
    x : Tensor.f64,
    y : Tensor.i64,
    maxIter : int,
    tol : real
  } -> ordered_probit_fit
end
