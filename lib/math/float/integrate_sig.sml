(* 1D QUADPACK adaptive quadrature, Gaussian/Clenshaw-Curtis/tanh-sinh and
   tabular rules, iterated 2D/3D quadrature, Genz-Malik cubature, Smolyak
   sparse grids, and Monte Carlo / QMC integration.

   Preserves all original `INTEGRATE` exports and extends them to full NAG
   Mark 31.1 Chapter `D01` coverage over unboxed `RealVector.vector` with zero
   `lib/tensor` dependencies.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `D01` (`d01aj`, `d01ak`, `d01am`, `d01an`,
   `d01ap`, `d01aq`, `d01da`, `d01es`, `d01fc`, `d01ga`, `d01gb`, `d01rj`,
   `d01tb`, `d01xb`); QUADPACK (`QAGS`, `QAGI`, `QAGP`, `QAWO`, `QAWF`,
   `QAWC`, `QAWS`); SciPy `scipy.integrate`. *)
signature INTEGRATE =
sig
  (* ---- Types and defaults ---- *)

  (* Endpoint specification for definite integrals over finite, semi-infinite, or infinite domains. *)
  datatype bound =
      Finite of real (* Finite integration endpoint. *)
    | NegInf         (* Negative infinity `-inf`. *)
    | PosInf         (* Positive infinity `+inf`. *)

  (* Oscillatory kernel weight for `quadOsc` (`QAWO`) and `quadFourier` (`QAWF`). *)
  datatype osc_weight =
      CosWeight      (* Cosine oscillatory weight `cos(omega * x)`. *)
    | SinWeight      (* Sine oscillatory weight `sin(omega * x)`. *)

  (* Nested 1D quadrature rule family for Smolyak `sparseGrid`. *)
  datatype sparse_rule =
      NestedClenshawCurtis (* Nested Clenshaw-Curtis rule (`1, 3, 5, 9, 17, 33, ...` nodes). *)
    | KronrodPatterson     (* Nested Gauss-Kronrod-Patterson rule (`1, 3, 7, 15, 31` nodes, exact up to degree 47). *)

  (* Configuration for adaptive Gauss-Kronrod quadrature (`quad`). *)
  type quad_opts = {
    absTol : real,
    relTol : real,
    maxSubdivisions : int
  }

  (* Result returned by deterministic quadrature routines, including estimated error and evaluation count. *)
  type quad_result = {
    value : real,
    absError : real,
    evaluations : int,
    converged : bool
  }

  (* Configuration for multidimensional adaptive Genz-Malik `cubature`. *)
  type cubature_opts = {
    absTol : real,
    relTol : real,
    maxEval : int
  }

  (* Result returned by stochastic Monte Carlo (`quadMc`) and randomized QMC (`quadQmc`) integration. *)
  type mc_result = {
    value : real,
    absError : real,
    evaluations : int,
    rng : Random.gen
  }

  (* Default quadrature options (`absTol = 1.0e~10`, `relTol = 1.0e~10`, `maxSubdivisions = 100`). *)
  val defaultQuadOpts : quad_opts

  (* Default multidimensional cubature options (`absTol = 1.0e~8`, `relTol = 1.0e~8`, `maxEval = 100000`). *)
  val defaultCubatureOpts : cubature_opts

  (* ---- 1D adaptive QUADPACK quadrature (`QAGS`, `QAGI`, `QAGP`, `QAWO`, `QAWF`, `QAWC`, `QAWS`) ---- *)

  (* `quad opts (f, a, b)` integrates `f` from `a` to `b` via adaptive 21-point Gauss-Kronrod with Wynn epsilon extrapolation.

     Raises: `MathError.Error` with `MathError.Domain` if tolerances are negative, `maxSubdivisions <= 0`, a finite bound is non-finite, or `f` returns a non-finite value.

     Example: `let val r = quad defaultQuadOpts (fn x => x * x, Finite 0.0, Finite 1.0) in #converged r andalso Real.abs (#value r - 1.0 / 3.0) < 1.0e~12 end`

     Equivalents: NAG `d01aj`, `d01am`, `d01rj`; QUADPACK `QAGS`/`QAGI`; SciPy `scipy.integrate.quad`. *)
  val quad : quad_opts -> (real -> real) * bound * bound -> quad_result

  (* `quadPoints opts (f, a, b, points)` integrates `f` over `[a, b]` splitting initially at user-supplied interior breakpoints `points`.

     Raises: `MathError.Error` with `MathError.Domain` on invalid options, non-finite bounds or breakpoints, or non-finite integrand values.

     Equivalents: NAG `d01al`; QUADPACK `QAGP`; SciPy `scipy.integrate.quad(..., points=...)`. *)
  val quadPoints : quad_opts -> (real -> real) * real * real * RealVector.vector -> quad_result

  (* `quadOsc opts spec` integrates `f(x) * cos(omega * x)` or `f(x) * sin(omega * x)` over `[a, b]` via Clenshaw-Curtis modified moments.

     Raises: `MathError.Error` with `MathError.Domain` on invalid options, non-finite `a`, `b`, or `omega`, or non-finite integrand values.

     Equivalents: NAG `d01an`; QUADPACK `QAWO`; SciPy `scipy.integrate.quad(..., weight="cos"|"sin")`. *)
  val quadOsc : quad_opts -> {
    f : real -> real,
    a : real,
    b : real,
    omega : real,
    weight : osc_weight
  } -> quad_result

  (* `quadFourier opts spec` integrates `f(x) * cos(omega * x)` or `f(x) * sin(omega * x)` over `[a, +inf)` via cycle-wise `quadOsc` accelerated by Wynn epsilon.

     Raises: `MathError.Error` with `MathError.Domain` on invalid options, non-finite `a` or `omega`, or non-finite integrand values.

     Equivalents: NAG `d01am`/`d01an` Fourier extension; QUADPACK `QAWF`. *)
  val quadFourier : quad_opts -> {
    f : real -> real,
    a : real,
    omega : real,
    weight : osc_weight
  } -> quad_result

  (* `quadCauchy opts spec` computes the Cauchy principal value `P.V. integral_a^b f(x) / (x - c) dx` via Chebyshev modified moments.

     Raises: `MathError.Error` with `MathError.Domain` if `c` equals `a` or `b`, options or bounds are invalid, or `f` returns non-finite values.

     Equivalents: NAG `d01aq`; QUADPACK `QAWC`; SciPy `scipy.integrate.quad(..., weight="cauchy")`. *)
  val quadCauchy : quad_opts -> {
    f : real -> real,
    a : real,
    b : real,
    c : real
  } -> quad_result

  (* `quadAlgLog opts spec` integrates `f(x) * (x - a)^alpha * (b - x)^beta * ln^mu(x - a) * ln^nu(b - x)` over `[a, b]`.

     Requires `alpha > ~1.0`, `beta > ~1.0`, `mu in {0, 1}`, and `nu in {0, 1}` via Clenshaw-Curtis algebraic-logarithmic modified moments.

     Raises: `MathError.Error` with `MathError.Domain` on invalid exponents, `mu`/`nu`, options, bounds, or non-finite integrand values.

     Equivalents: NAG `d01ap`; QUADPACK `QAWS`; SciPy `scipy.integrate.quad(..., weight="alg"|"alg-loga"|"alg-logb"|"alg-log")`. *)
  val quadAlgLog : quad_opts -> {
    f : real -> real,
    a : real,
    b : real,
    alpha : real,
    beta : real,
    mu : int,
    nu : int
  } -> quad_result

  (* ---- Gaussian, Clenshaw-Curtis, double-exponential, and tabular rules (`D01TB`, `D01GA`) ---- *)

  (* `gaussLegendre n` returns ascending `n`-point Gauss-Legendre nodes and weights on `[-1, 1]` for weight `w(x) = 1`.

     Raises: `MathError.Error` with `MathError.Domain` if `n <= 0`.

     Example: `let val {nodes, weights} = gaussLegendre 2 in RealVector.length nodes = 2 andalso Real.abs (RealVector.sub (weights, 0) - 1.0) < 1.0e~14 end`

     Equivalents: NAG `d01tb` (`Gauss-Legendre`); SciPy `scipy.special.roots_legendre`. *)
  val gaussLegendre : int -> {nodes : RealVector.vector, weights : RealVector.vector}

  (* `gaussHermite n` returns ascending `n`-point physicists' Gauss-Hermite nodes and weights on `(-inf, inf)` for `w(x) = exp(-x^2)`.

     Raises: `MathError.Error` with `MathError.Domain` if `n <= 0`.

     Example: `let val {weights, ...} = gaussHermite 2 in Real.abs (RealVector.sub (weights, 0) + RealVector.sub (weights, 1) - Math.sqrt Math.pi) < 1.0e~14 end`

     Equivalents: NAG `d01tb` (`Gauss-Hermite`); SciPy `scipy.special.roots_hermite`. *)
  val gaussHermite : int -> {nodes : RealVector.vector, weights : RealVector.vector}

  (* `gaussLaguerre (n, alpha)` returns ascending `n`-point generalized Gauss-Laguerre nodes and weights on `[0, inf)` for `x^alpha * exp(-x)`.

     Raises: `MathError.Error` with `MathError.Domain` if `n <= 0`, `alpha <= ~1.0`, or `alpha` is non-finite.

     Example: `let val {nodes, weights} = gaussLaguerre (1, 0.0) in Real.abs (RealVector.sub (nodes, 0) - 1.0) < 1.0e~14 andalso Real.abs (RealVector.sub (weights, 0) - 1.0) < 1.0e~14 end`

     Equivalents: NAG `d01tb` (`Gauss-Laguerre`); SciPy `scipy.special.roots_genlaguerre`. *)
  val gaussLaguerre : int * real -> {nodes : RealVector.vector, weights : RealVector.vector}

  (* `gaussJacobi (n, alpha, beta)` returns ascending `n`-point Gauss-Jacobi nodes and weights on `[-1, 1]` for `(1 - x)^alpha * (1 + x)^beta`.

     Raises: `MathError.Error` with `MathError.Domain` if `n <= 0`, `alpha <= ~1.0`, `beta <= ~1.0`, or either parameter is non-finite.

     Equivalents: NAG `d01tb` (`Gauss-Jacobi`); SciPy `scipy.special.roots_jacobi`. *)
  val gaussJacobi : int * real * real -> {nodes : RealVector.vector, weights : RealVector.vector}

  (* `gaussChebyshev1 n` returns ascending `n`-point Gauss-Chebyshev first-kind nodes and weights on `[-1, 1]` for `w(x) = 1 / sqrt(1 - x^2)`.

     Raises: `MathError.Error` with `MathError.Domain` if `n <= 0`.

     Equivalents: SciPy `scipy.special.roots_chebyt`. *)
  val gaussChebyshev1 : int -> {nodes : RealVector.vector, weights : RealVector.vector}

  (* `gaussChebyshev2 n` returns ascending `n`-point Gauss-Chebyshev second-kind nodes and weights on `[-1, 1]` for `w(x) = sqrt(1 - x^2)`.

     Raises: `MathError.Error` with `MathError.Domain` if `n <= 0`.

     Equivalents: SciPy `scipy.special.roots_chebyu`. *)
  val gaussChebyshev2 : int -> {nodes : RealVector.vector, weights : RealVector.vector}

  (* `gaussLobatto n` returns ascending `n`-point Gauss-Lobatto-Legendre nodes and weights on `[-1, 1]` including both endpoints `~1.0` and `1.0`.

     Raises: `MathError.Error` with `MathError.Domain` if `n < 2`. *)
  val gaussLobatto : int -> {nodes : RealVector.vector, weights : RealVector.vector}

  (* `gaussRadau n` returns ascending `n`-point left Gauss-Radau-Legendre nodes and weights on `[-1, 1]` including `~1.0`.

     Raises: `MathError.Error` with `MathError.Domain` if `n <= 0`. *)
  val gaussRadau : int -> {nodes : RealVector.vector, weights : RealVector.vector}

  (* `clenshawCurtis n` returns ascending `n`-point Clenshaw-Curtis nodes and weights on `[-1, 1]` for weight `w(x) = 1`.

     Raises: `MathError.Error` with `MathError.Domain` if `n <= 0`. *)
  val clenshawCurtis : int -> {nodes : RealVector.vector, weights : RealVector.vector}

  (* `tanhSinh opts (f, a, b)` integrates `f` over `[a, b]` using Takahasi-Mori double-exponential tanh-sinh quadrature.

     Particularly accurate for algebraic or logarithmic endpoint singularities.

     Raises: `MathError.Error` with `MathError.Domain` on invalid options, non-finite bounds, or non-finite integrand values. *)
  val tanhSinh : quad_opts -> (real -> real) * real * real -> quad_result

  (* `trapz (xs, ys)` integrates tabulated values `ys` over abscissae `xs` via the composite trapezoidal rule.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` if lengths differ, `length xs < 2`, or entries are non-finite.

     Equivalents: NumPy `numpy.trapezoid`; SciPy `scipy.integrate.trapezoid`. *)
  val trapz : RealVector.vector * RealVector.vector -> real

  (* `simpson (xs, ys)` integrates tabulated values `ys` over strictly monotonic abscissae `xs` via composite Simpson's rule.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` if lengths differ, `length xs < 2`, `xs` is not strictly monotonic, or entries are non-finite.

     Equivalents: SciPy `scipy.integrate.simpson`. *)
  val simpson : RealVector.vector * RealVector.vector -> real

  (* `gillMiller (xs, ys)` integrates tabulated values `ys` over strictly monotonic abscissae `xs` (`n >= 4`) via Gill-Miller 4th-order cubic finite-difference quadrature.

     Returns both the integral estimate and the Gill-Miller truncation error estimate.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` if lengths differ, `length xs < 4`, `xs` is not strictly monotonic, or entries are non-finite.

     Equivalents: NAG `d01ga` (`nag_1d_quad_vals`); Gill & Miller (1972). *)
  val gillMiller : RealVector.vector * RealVector.vector -> {value : real, absError : real}

  (* ---- Multidimensional quadrature (`D01DA`, `D01FC`, `D01ES`, `D01GB`, `D01XB`) ---- *)

  (* `dblQuad opts spec` computes the iterated 2D integral over `x in [xMin, xMax]` and `y in [yMin x, yMax x]`.

     Raises: `MathError.Error` with `MathError.Domain` on invalid options, non-finite bounds, or non-finite evaluations.

     Equivalents: NAG `d01da` (`nag_2d_quad`); SciPy `scipy.integrate.dblquad`. *)
  val dblQuad : quad_opts -> {
    f : real * real -> real,
    xMin : real,
    xMax : real,
    yMin : real -> real,
    yMax : real -> real
  } -> quad_result

  (* `tplQuad opts spec` computes the iterated 3D integral over `x in [xMin, xMax]`, `y in [yMin x, yMax x]`, and `z in [zMin (x, y), zMax (x, y)]`.

     Raises: `MathError.Error` with `MathError.Domain` on invalid options, non-finite bounds, or non-finite evaluations.

     Equivalents: SciPy `scipy.integrate.tplquad`. *)
  val tplQuad : quad_opts -> {
    f : real * real * real -> real,
    xMin : real,
    xMax : real,
    yMin : real -> real,
    yMax : real -> real,
    zMin : real * real -> real,
    zMax : real * real -> real
  } -> quad_result

  (* `cubature opts spec` integrates `f` over a hyper-rectangle `[lower, upper]` (`1 <= dim <= 15`) via Genz-Malik degree-7 adaptive cubature.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` if dimensions mismatch, `dim < 1` or `dim > 15`, bounds or options are invalid, or `f` returns non-finite values.

     Equivalents: NAG `d01fc` (`nag_multid_quad_adapt`); Genz & Malik (1980) `DCUHRE`. *)
  val cubature : cubature_opts -> {
    f : RealVector.vector -> real,
    lower : RealVector.vector,
    upper : RealVector.vector
  } -> quad_result

  (* `sparseGrid spec` integrates `f` over a hyper-rectangle `[lower, upper]` via Smolyak sparse-grid quadrature over nested 1D rules.

     Verifies the exact unique node count against `maxEval` before allocating or evaluating `f`.

     Raises: `MathError.Error` with `MathError.Domain`, `MathError.DimensionMismatch`, or `MathError.Budget` on invalid bounds/level, unsupported level, or node budget overflow.

     Equivalents: NAG `d01es` (`nag_quad_md_sgq_multi_vec`); Smolyak (1963). *)
  val sparseGrid : {
    f : RealVector.vector -> real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    level : int,
    rule : sparse_rule,
    maxEval : int
  } -> quad_result

  (* `quadMc spec` integrates `f` over `[lower, upper]` via explicit-RNG Monte Carlo sampling with optional antithetic variates.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` on empty/mismatched bounds, `samples < 1`, or non-finite values.

     Equivalents: NAG `d01gb` (`nag_multid_quad_monte_carlo`). *)
  val quadMc : {
    f : RealVector.vector -> real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    samples : int,
    antithetic : bool,
    rng : Random.gen
  } -> mc_result

  (* `quadQmc spec` integrates `f` over `[lower, upper]` via randomized quasi-Monte Carlo over `Qmc.sequence` with `shifts` independent randomizations.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` on empty/mismatched bounds, `samples < 1`, `shifts < 1`, or non-finite values.

     Equivalents: NAG `d01xb` (`nag_quad_md_qmc`). *)
  val quadQmc : {
    f : RealVector.vector -> real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    samples : int,
    shifts : int,
    sequence : Qmc.sequence,
    rng : Random.gen
  } -> mc_result
end
