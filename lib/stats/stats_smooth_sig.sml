(* Statistical smoothing (`G10`): Reinsch `O(n)` banded-Cholesky cubic smoothing
   splines with exact Takahashi effective-df, GCV, and LOOCV selection; Tukey
   compound running medians (`4253H`, `3RSSH`, twicing); and weighted
   Pool-Adjacent-Violators Algorithm (`PAVA`) isotonic regression.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `G10` (`g10ab`, `g10ac`, `g10ca`, `g10za`);
   R `stats::smooth.spline`, `stats::smooth`, `stats::runmed`, `stats::isoreg`;
   Reinsch (1967); Hutchinson & de Hoog (1985); Tukey (1977). *)
signature STATS_SMOOTH =
sig
  (* Smoothing parameter selection strategy for `smoothSpline`. *)
  datatype smooth_criterion =
      SmoothLambda of real (* Explicit roughness penalty `lambda >= 0` in original `x` scale. *)
    | SmoothDf of real     (* Target effective degrees of freedom `df in (2, m]`. *)
    | SmoothGcv            (* Automatic Generalized Cross-Validation (`GCV`) minimization. *)
    | SmoothCv             (* Automatic ordinary Leave-One-Out Cross-Validation (`LOOCV`) minimization. *)

  (* Fitted Reinsch natural cubic smoothing spline (immutable, zero mutable state). *)
  type smooth_spline_fit

  (* Compound running-median smoother specification (`g10ca`). *)
  datatype median_rule =
      Med3          (* Single pass of running medians of span 3 with Tukey endpoint extrapolation. *)
    | Med3R         (* Repeated span-3 running medians iterated to convergence (`3R`). *)
    | Med3RSSH      (* Tukey `3R` followed by flat-pair splitting `S`, `S`, and Hanning `H`. *)
    | Med4253H      (* Velleman compound smoother: span 4, recentering span 2, span 5, span 3, and Hanning `H`. *)
    | Med4253HTwice (* `Med4253H` with Tukey twicing (`smooth(y) + smooth(y - smooth(y))`). *)
    | Med3RSSHTwice (* `Med3RSSH` with Tukey twicing. *)
    | MedSpan of int (* Single running median of odd window length `k >= 3` with constant endpoints. *)

  (* ---- Reinsch O(n) Cubic Smoothing Spline (`G10AB`) ---- *)

  (* `smoothSpline spec` fits a weighted natural cubic smoothing spline in `O(n)` via banded Cholesky and exact Takahashi banded-inverse effective-df.

     Automatically sorts inputs and aggregates duplicate `x` values into weighted means matching R `stats::smooth.spline`.

     Raises: `StatsError.Error` on fewer than 4 distinct `x` values, non-positive weights, invalid `criterion`, non-finite inputs, or limit violation.

     Equivalents: NAG `g10ab` (`nag_smooth_fit_spline`); R `stats::smooth.spline`. *)
  val smoothSpline : {
    limits : StatsLimits.t,
    x : RealVector.vector,
    y : RealVector.vector,
    weights : RealVector.vector option,
    criterion : smooth_criterion
  } -> smooth_spline_fit

  (* `evalSmoothSpline fit xNew` evaluates fitted smoothing spline `fit` at query vector `xNew` with natural linear extrapolation outside the knot range.

     Raises: `StatsError.Error` on non-finite query points. *)
  val evalSmoothSpline : smooth_spline_fit -> RealVector.vector -> RealVector.vector

  (* `derivSmoothSpline fit {xNew, order}` evaluates the `order`-th derivative (`0`, `1`, `2`, or `3`) of `fit` across `xNew`.

     Raises: `StatsError.Error` if `order` is outside `{0, 1, 2, 3}` or `xNew` contains non-finite values. *)
  val derivSmoothSpline : smooth_spline_fit -> {xNew : RealVector.vector, order : int} -> RealVector.vector

  (* `smoothSplineSummary fit` returns sorted unique knots, fitted values at knots, smoother hat leverages, effective df, penalty `lambda`, `gcv`, `cv`, and weighted `rss`. *)
  val smoothSplineSummary : smooth_spline_fit -> {
    knots : RealVector.vector,
    fitted : RealVector.vector,
    leverage : RealVector.vector,
    df : real,
    lambda : real,
    gcv : real,
    cv : real,
    rss : real
  }

  (* ---- Tukey Compound Running Medians (`G10CA`) ---- *)

  (* `runningMedian rule y` smooths time series `y` using Tukey compound running median `rule` and returns smoothed values and rough residuals `y - smooth`.

     Raises: `StatsError.Error` on empty/non-finite `y` or invalid odd window span in `MedSpan`.

     Equivalents: NAG `g10ca` (`nag_smooth_data_running_median`); R `stats::smooth`, `stats::runmed`. *)
  val runningMedian : median_rule -> RealVector.vector -> {
    smooth : RealVector.vector,
    rough : RealVector.vector
  }

  (* ---- Weighted PAVA Isotonic Regression (`G10ZA`) ---- *)

  (* `isotonic spec` computes exact weighted monotone (`increasing = true` non-decreasing, `false` non-increasing) regression via `O(n)` Pool-Adjacent-Violators.

     Handles unsorted and tied `x` values by sorting and pooling identical abscissae before PAVA.

     Raises: `StatsError.Error` on empty/mismatched/non-finite inputs or non-positive weights.

     Equivalents: NAG `g10za`; R `stats::isoreg`; scikit-learn `IsotonicRegression`. *)
  val isotonic : {
    x : RealVector.vector,
    y : RealVector.vector,
    weights : RealVector.vector option,
    increasing : bool
  } -> {
    xSorted : RealVector.vector,
    yFitted : RealVector.vector,
    yFittedOriginalOrder : RealVector.vector,
    rss : real
  }
end
