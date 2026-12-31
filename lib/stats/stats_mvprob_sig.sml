(* Exact bivariate Normal CDF, Genz QMC multivariate Normal and Student-t
   rectangle probabilities, Studentized range (Tukey q), exact Marsaglia
   Kolmogorov-Smirnov, and Marsaglia-Marsaglia Anderson-Darling distributions.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `G01` (`g01ha`, `g01hb`, `g01hc`, `g01em`,
   `g01fm`, `g01ey`, `g01ez`); R `mvtnorm::pmvnorm`, `mvtnorm::pmvt`,
   `stats::ptukey`, `stats::qtukey`; Genz (1992, 1999, 2004); Marsaglia,
   Tsang & Wang (2003); Marsaglia & Marsaglia (2004). *)
signature STATS_MVPROB =
sig
  (* Certified randomized-QMC multivariate probability estimate. *)
  type mv_prob_result = {
    probability : real,
    stdError : real,
    evaluations : int,
    rng : Random.gen
  }

  (* ---- Bivariate & Multivariate Normal / Student-t CDF (`G01HA`-`G01HC`) ---- *)

  (* `bivNormalCdf {x, y, rho}` evaluates the standard bivariate normal CDF `P(X <= x, Y <= y)` to `< 1e~14` via Genz (2004) Gauss-Legendre quadrature.

     Supports `Real.negInf` and `Real.posInf` bounds and `rho in [~1.0, 1.0]`.

     Raises: `StatsError.Error` if `x` or `y` is `NaN`, or `rho` is non-finite or outside `[~1.0, 1.0]`.

     Equivalents: NAG `g01ha` (`nag_prob_bivariate_normal`); Genz (2004) `BVND`. *)
  val bivNormalCdf : {x : real, y : real, rho : real} -> real

  (* `bivNormalRectCdf spec` evaluates exact bivariate normal rectangle probability `P(lower <= X <= upper)` for general `mean` and SPD `cov`.

     Raises: `StatsError.Error` on invalid bounds, non-SPD covariance, or shape mismatch.

     Equivalents: NAG `g01ha`. *)
  val bivNormalRectCdf : {
    lower : real * real,
    upper : real * real,
    mean : real * real,
    cov : (real * real) * (real * real)
  } -> real

  (* `mvNormalCdf spec` computes `P(lower <= X <= upper)` for `X ~ N(mean, cov)` via Genz Cholesky reordering and randomized `Qmc.Sobol` integration.

     Returns exact values with `stdError = 0.0` for `d = 1` and `d = 2`.

     Raises: `StatsError.Error` on shape mismatch, non-SPD covariance, invalid bounds, or limit violation.

     Equivalents: NAG `g01hb` (`nag_prob_multi_normal`); R `mvtnorm::pmvnorm`; Genz (1992). *)
  val mvNormalCdf : {
    limits : StatsLimits.t,
    lower : RealVector.vector,
    upper : RealVector.vector,
    mean : RealVector.vector,
    cov : Tensor.f64,
    nSamples : int,
    nShifts : int,
    rng : Random.gen
  } -> mv_prob_result

  (* `mvStudentTCdf spec` computes `P(lower <= T <= upper)` for multivariate Student-t `(df, mean, scale)` via Genz-Bretz QMC integration.

     Raises: `StatsError.Error` on `df <= 0`, shape mismatch, non-SPD `scale`, invalid bounds, or limit violation.

     Equivalents: NAG `g01hc` (`nag_prob_multi_students_t`); R `mvtnorm::pmvt`; Genz & Bretz (1999). *)
  val mvStudentTCdf : {
    limits : StatsLimits.t,
    df : real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    mean : RealVector.vector,
    scale : Tensor.f64,
    nSamples : int,
    nShifts : int,
    rng : Random.gen
  } -> mv_prob_result

  (* ---- Studentized Range, Kolmogorov-Smirnov & Anderson-Darling (`G01`) ---- *)

  (* `studentizedRangeCdf {q, nGroups, df}` evaluates the Studentized range CDF `P(Q <= q)` via Copenhaver-Holland Gauss-Legendre quadrature.

     `df = Real.posInf` evaluates the asymptotic Gaussian range distribution.

     Raises: `StatsError.Error` if `q` is `NaN`, `nGroups < 2`, or `df <= 0`.

     Equivalents: NAG `g01em` (`nag_prob_studentized_range`); R `stats::ptukey`. *)
  val studentizedRangeCdf : {q : real, nGroups : int, df : real} -> real

  (* `studentizedRangeQuantile {p, nGroups, df}` computes the inverse Studentized range CDF at probability `p in [0, 1]`.

     Raises: `StatsError.Error` if `p` is outside `[0, 1]`, `nGroups < 2`, or `df <= 0`.

     Equivalents: NAG `g01fm` (`nag_deviates_studentized_range`); R `stats::qtukey`. *)
  val studentizedRangeQuantile : {p : real, nGroups : int, df : real} -> real

  (* `ksDistCdf {n, d}` evaluates the exact finite-sample one-sample two-sided Kolmogorov-Smirnov CDF `P(D_n <= d)` via Marsaglia-Tsang-Wang (2003).

     Raises: `StatsError.Error` if `n < 1` or `d` is `NaN`.

     Equivalents: NAG `g01ey`; Marsaglia, Tsang & Wang (2003). *)
  val ksDistCdf : {n : int, d : real} -> real

  (* `ksDistSf {n, d}` evaluates the upper-tail probability `P(D_n >= d) = 1 - ksDistCdf {n, d}`.

     Raises: `StatsError.Error` if `n < 1` or `d` is `NaN`. *)
  val ksDistSf : {n : int, d : real} -> real

  (* `ksDistOneSidedCdf {n, d}` evaluates the exact one-sample one-sided Kolmogorov-Smirnov CDF `P(D_n^+ <= d)` via Birnbaum-Tingey.

     Raises: `StatsError.Error` if `n < 1` or `d` is `NaN`. *)
  val ksDistOneSidedCdf : {n : int, d : real} -> real

  (* `ksDistOneSidedSf {n, d}` evaluates the upper-tail one-sided Kolmogorov-Smirnov probability `P(D_n^+ >= d)`.

     Raises: `StatsError.Error` if `n < 1` or `d` is `NaN`. *)
  val ksDistOneSidedSf : {n : int, d : real} -> real

  (* `andersonDarlingCdf {n, a2}` evaluates the Anderson-Darling distribution CDF `P(A_n^2 <= a2)` via Marsaglia-Marsaglia (2004).

     When `n = NONE`, evaluates the exact asymptotic distribution `ADinf(a2)`; when `n = SOME m`, applies the exact finite-sample correction.

     Raises: `StatsError.Error` if `m < 1` or `a2` is `NaN`.

     Equivalents: Marsaglia & Marsaglia (2004); R `goftest::pAD`. *)
  val andersonDarlingCdf : {n : int option, a2 : real} -> real

  (* `andersonDarlingSf {n, a2}` evaluates the upper-tail Anderson-Darling probability `P(A_n^2 >= a2)`.

     Raises: `StatsError.Error` if `m < 1` or `a2` is `NaN`. *)
  val andersonDarlingSf : {n : int option, a2 : real} -> real
end
