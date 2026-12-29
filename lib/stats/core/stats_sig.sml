(* Descriptive statistics, quantiles, KDE, ECDF, Q-Q plots, OLS/polynomial fits,
   Cleveland LOESS, and correlation/covariance matrices in `lib/stats/core`.

   Zero-tensor and zero-`LinAlg` implementation providing Hyndman-Fan `R1`..`R9`
   quantiles, Tukey notched boxplots, histograms, 1D/2D KDE, ECDF with DKW
   bands, Q-Q plots, correlation and covariance matrices over
   `RealVector.vector vector`, simple OLS/polynomial fits, and Cleveland LOESS.

   Area: Numerical computing and statistics

   Equivalents: R `stats` (`quantile`, `density`, `ecdf`, `cov`, `cor`, `loess`);
   NumPy `percentile`/`histogram`/`cov`; SciPy `scipy.stats`. *)
signature STATS_DESC =
sig
  (* Hyndman and Fan (1996) sample quantile estimator definitions (`R1`..`R9`). *)
  datatype quantile_type =
      R1  (* Inverse empirical distribution function (NumPy `inverted_cdf`). *)
    | R2  (* Inverse empirical distribution function with averaging at discontinuities (`averaged_inverted_cdf`). *)
    | R3  (* Closest observation with ties rounded to even 0-based index (`closest_observation`). *)
    | R4  (* Linear interpolation of the empirical CDF (`interpolated_inverted_cdf`). *)
    | R5  (* Piecewise linear Hazen estimator (`hazen`, `m = 1/2`). *)
    | R6  (* Piecewise linear Weibull estimator (`weibull`, `m = p`). *)
    | R7  (* R and NumPy default piecewise linear estimator (`linear`, `m = 1 - p`). *)
    | R8  (* Median-unbiased piecewise linear estimator (`median_unbiased`, `m = (p + 1)/3`). *)
    | R9  (* Approximately normal-unbiased piecewise linear estimator (`normal_unbiased`, `m = p/4 + 3/8`). *)

  (* Histogram bin-width or edge-selection strategy. *)
  datatype bin_rule =
      FreedmanDiaconis              (* Freedman-Diaconis rule `h = 2 * IQR * n^(-1/3)`. *)
    | Scott                         (* Scott's normal reference rule `h = 3.49 * sd * n^(-1/3)`. *)
    | Sturges                       (* Sturges' rule `k = ceil(log2 n + 1)`. *)
    | Doane                         (* Doane's skewness-adjusted extension of Sturges' rule. *)
    | FixedBins of int              (* Explicit number of equal-width bins (`>= 1`). *)
    | ExplicitEdges of real vector  (* User-supplied strictly increasing bin edges (length `>= 2`). *)

  (* Kernel function for one-dimensional kernel density estimation. *)
  datatype kernel =
      GaussianKernel      (* Standard normal kernel `(1 / sqrt(2*pi)) * exp(-u^2 / 2)`. *)
    | EpanechnikovKernel  (* Parabolic Epanechnikov kernel `0.75 * (1 - u^2)` on `[-1, 1]`. *)
    | TriangularKernel    (* Triangular tent kernel `1 - |u|` on `[-1, 1]`. *)
    | CosineKernel        (* Raised-cosine kernel `(pi / 4) * cos(pi * u / 2)` on `[-1, 1]`. *)

  (* Bandwidth selection strategy for one-dimensional kernel density estimation. *)
  datatype bw_rule =
      Silverman          (* Silverman's rule of thumb `0.9 * min(sd, IQR / 1.34) * n^(-1/5)`. *)
    | SheatherJones      (* Sheather-Jones (1991) solve-the-equation plug-in bandwidth. *)
    | ScottBw            (* Scott's rule `1.06 * sd * n^(-1/5)`. *)
    | FixedBw of real    (* Explicit positive bandwidth. *)

  (* Comprehensive univariate descriptive summary statistics.

     `variance` uses the `n - 1` denominator; `skewness` and excess `kurtosis` are population sample moments; `mad` is the raw median absolute deviation. *)
  type summary = {
    n : int,
    mean : real,
    variance : real,
    sd : real,
    skewness : real,
    kurtosis : real,
    min : real,
    q25 : real,
    median : real,
    q75 : real,
    max : real,
    iqr : real,
    mad : real
  }

  (* Tukey five-number summary, 1.5*IQR retracted whiskers, 95% median notches (`median +/- 1.58 * IQR / sqrt n`), and sorted outliers. *)
  type boxplot_stats = {
    n : int,
    loWhisker : real,
    q25 : real,
    median : real,
    q75 : real,
    hiWhisker : real,
    notchLo : real,
    notchHi : real,
    outliers : real vector
  }

  (* Simple ordinary least-squares linear regression fit with inference statistics and 95% confidence/prediction interval predictor. *)
  type ols_fit = {
    intercept : real,
    slope : real,
    rSquared : real,
    adjRSquared : real,
    residualSe : real,
    df : int,
    slopeSe : real,
    slopeTStat : real,
    slopePValue : real,
    predict : real -> {
      mean : real,
      ci95Lo : real,
      ci95Hi : real,
      pi95Lo : real,
      pi95Hi : real
    }
  }

  (* Polynomial least-squares regression fit with monomial coefficients `[c0, c1, ..., cd]` and 95% confidence band predictor. *)
  type poly_fit = {
    degree : int,
    coeffs : real vector,
    rSquared : real,
    residualSe : real,
    predict : real -> {mean : real, ci95Lo : real, ci95Hi : real}
  }

  (* Cleveland (1979) locally weighted scatterplot smoothing fit with pointwise prediction and standard error. *)
  type loess_fit = {
    span : real,
    degree : int,
    robustIters : int,
    eval : real -> {mean : real, se : real}
  }

  (* `summarize xs` computes Welford-centered moments, quartiles, IQR, and MAD of `xs`.

     Raises: `StatsError.Error` with `StatsError.EmptyData` or `StatsError.NonFiniteInput`.

     Example: `Real.abs (#mean (summarize (Vector.fromList [1.0, 2.0, 3.0, 4.0])) - 2.5) < 1.0e~14` *)
  val summarize : real vector -> summary

  (* `quantile kind (xs, p)` computes the Hyndman-Fan `kind` sample quantile of `xs` at probability `p in [0, 1]`.

     Raises: `StatsError.Error` with `StatsError.EmptyData`, `StatsError.NonFiniteInput`, or `StatsError.InvalidInput`.

     Example: `Real.abs (quantile R7 (Vector.fromList [1.0, 2.0, 3.0, 4.0], 0.5) - 2.5) < 1.0e~14` *)
  val quantile : quantile_type -> real vector * real -> real

  (* `quantiles kind (xs, ps)` computes the Hyndman-Fan `kind` sample quantiles of `xs` at all probabilities in `ps` in one sort pass.

     Raises: `StatsError.Error` with `StatsError.EmptyData`, `StatsError.NonFiniteInput`, or `StatsError.InvalidInput`. *)
  val quantiles : quantile_type -> real vector * real vector -> real vector

  (* `boxplot xs` computes Tukey boxplot whiskers, 95% notches, and sorted outliers of `xs`.

     Raises: `StatsError.Error` with `StatsError.EmptyData` or `StatsError.NonFiniteInput`. *)
  val boxplot : real vector -> boxplot_stats

  (* `histogram rule xs` bins `xs` according to `rule` and returns bin edges, integer counts, and unit-area densities.

     Bins cover half-open intervals `[e_i, e_{i+1})` with the final bin closed on the right.

     Raises: `StatsError.Error` with `StatsError.EmptyData`, `StatsError.NonFiniteInput`, or `StatsError.InvalidInput`. *)
  val histogram : bin_rule -> real vector -> {
    edges : real vector,
    counts : int vector,
    densities : real vector
  }

  (* `kde1d cfg xs` computes a one-dimensional kernel density estimate of `xs` on an evenly spaced grid of size `#gridSize cfg`.

     Raises: `StatsError.Error` on invalid `cfg` parameters, empty/insufficient sample, or non-finite values. *)
  val kde1d : {
    kernel : kernel,
    bandwidth : bw_rule,
    gridSize : int,
    range : (real * real) option
  } -> real vector -> {xs : real vector, densities : real vector, bw : real}

  (* `kde2d cfg (xs, ys)` computes a two-dimensional product Gaussian kernel density estimate using Scott's `n^(-1/6)` bandwidths.

     The returned `z` vector is stored in row-major order where index `iy * gridX + ix` corresponds to `(xs[ix], ys[iy])`.

     Raises: `StatsError.Error` on unequal lengths, fewer than 2 points, non-finite values, or invalid grid/range settings. *)
  val kde2d : {
    gridX : int,
    gridY : int,
    xRange : (real * real) option,
    yRange : (real * real) option
  } -> real vector * real vector -> {
    xs : real vector,
    ys : real vector,
    z : real vector,
    bwX : real,
    bwY : real
  }

  (* `ecdf xs` computes the right-continuous empirical cumulative distribution function of `xs` and its 95% DKW band half-width.

     Evaluates at the unique sorted values of `xs` with band half-width `sqrt(ln(2 / 0.05) / (2n))`.

     Raises: `StatsError.Error` with `StatsError.EmptyData` or `StatsError.NonFiniteInput`. *)
  val ecdf : real vector -> {
    xs : real vector,
    ps : real vector,
    dkwBand95 : real
  }

  (* `qqNormal xs` computes Blom normal Q-Q plotting coordinates, the quartile reference line, and the pointwise 95% order-statistic standard-error envelope.

     Raises: `StatsError.Error` with `StatsError.EmptyData`, `StatsError.InsufficientData`, or `StatsError.NonFiniteInput`. *)
  val qqNormal : real vector -> {
    theoretical : real vector,
    sample : real vector,
    intercept : real,
    slope : real,
    ci95Lo : real vector,
    ci95Hi : real vector
  }

  (* `qqDist d xs` computes Blom Q-Q plotting coordinates and the quartile reference line against continuous distribution `d`.

     Raises: `StatsError.Error` with `StatsError.EmptyData`, `StatsError.InsufficientData`, `StatsError.NonFiniteInput`, or `StatsError.InvalidDistribution`. *)
  val qqDist : Dist.t -> real vector -> {
    theoretical : real vector,
    sample : real vector,
    intercept : real,
    slope : real
  }

  (* `ols (xs, ys)` fits a simple linear model `y = intercept + slope * x` via centered and scaled Householder QR.

     Includes inference statistics and exact Student-t 95% confidence and prediction intervals.

     Raises: `StatsError.Error` on shape mismatch, fewer than 3 points, non-finite values, or constant `xs`.

     Example: `Real.abs (#slope (ols (Vector.fromList [1.0, 2.0, 3.0, 4.0], Vector.fromList [3.0, 5.0, 7.0, 9.0])) - 2.0) < 1.0e~12` *)
  val ols : real vector * real vector -> ols_fit

  (* `polyFit deg (xs, ys)` fits a degree-`deg` polynomial via centered Chebyshev-basis Householder QR.

     Returns monomial coefficients `[c0, ..., cd]` and a 95% confidence-band predictor evaluated in the orthogonal basis.

     Raises: `StatsError.Error` on invalid `deg`, unequal length, fewer than `deg + 1` points, non-finite values, or rank-deficient design. *)
  val polyFit : int -> real vector * real vector -> poly_fit

  (* `loess cfg (xs, ys)` fits a Cleveland (1979) tricube locally weighted polynomial smoother of degree `0`, `1`, or `2`.

     Performs `#robustIters cfg` bisquare robustness reweighting passes and computes local hat-weight standard errors.

     Raises: `StatsError.Error` on invalid `cfg`, mismatched/non-finite inputs, or insufficient observations. *)
  val loess : {span : real, degree : int, robustIters : int} -> real vector * real vector -> loess_fit

  (* `corPearson (xs, ys)` computes the Pearson product-moment correlation coefficient in `[-1, 1]`.

     Raises: `StatsError.Error` on shape mismatch, fewer than 2 points, non-finite values, or zero variance. *)
  val corPearson : real vector * real vector -> real

  (* `corSpearman (xs, ys)` computes the Spearman rank correlation coefficient with average midranks for ties.

     Raises: `StatsError.Error` on shape mismatch, fewer than 2 points, non-finite values, or zero rank variance. *)
  val corSpearman : real vector * real vector -> real

  (* `covMatrix series` computes the `p`-by-`p` unbiased (`n - 1` denominator) sample covariance matrix of `series`.

     Requires `p >= 1` equal-length variable vectors, each of length `n >= 2`.
     Returns a `p`-element vector of `p`-element row `RealVector.vector`s without requiring `Tensor` or `LinAlg`.

     Raises: `StatsError.Error` with `StatsError.EmptyData`, `StatsError.ShapeMismatch`, `StatsError.InsufficientData`, or `StatsError.NonFiniteInput`. *)
  val covMatrix : real vector vector -> RealVector.vector vector

  (* `corMatrix series` computes the `p`-by-`p` sample Pearson correlation matrix across `p` equal-length variable vectors `series`, each of length `n >= 2`.

     Returns a `p`-element vector of `p`-element row `RealVector.vector`s with `1.0` on the diagonal.

     Raises: `StatsError.Error` with `StatsError.EmptyData`, `StatsError.ShapeMismatch`, `StatsError.InsufficientData`, `StatsError.NonFiniteInput`, or `StatsError.InvalidInput` (zero-variance column). *)
  val corMatrix : real vector vector -> RealVector.vector vector
end
