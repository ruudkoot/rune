(* NAG Mark 31.1 Chapter `D01` 1D and multidimensional quadrature facade.

   Shallow delegation over `Integrate` exposing canonical NAG `D01` short names
   (`d01aj`, `d01ak`, `d01al`, `d01am`, `d01an`, `d01ap`, `d01aq`, `d01da`,
   `d01es`, `d01fc`, `d01ga`, `d01gb`, `d01ra`, `d01rj`, `d01rk`, `d01tb`,
   `d01xb`), descriptive long aliases, and pure immutable step-state
   reverse-communication adapters for `d01ra` and `d01rk`.

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `D01` (`d01aj`, `d01ak`, `d01al`, `d01am`,
   `d01an`, `d01ap`, `d01aq`, `d01da`, `d01es`, `d01fc`, `d01ga`, `d01gb`,
   `d01ra`, `d01rj`, `d01rk`, `d01tb`, `d01xb`); `Integrate`. *)
signature NAG_D01 =
sig
  (* ---- Re-exported domain types and defaults ---- *)

  (* Integration endpoint bound (`Integrate.bound`). *)
  type bound = Integrate.bound

  (* Oscillatory kernel weight (`Integrate.osc_weight`). *)
  type osc_weight = Integrate.osc_weight

  (* Nested 1D rule family for Smolyak sparse grids (`Integrate.sparse_rule`). *)
  type sparse_rule = Integrate.sparse_rule

  (* Adaptive 1D quadrature options (`Integrate.quad_opts`). *)
  type quad_opts = Integrate.quad_opts

  (* Deterministic quadrature result (`Integrate.quad_result`). *)
  type quad_result = Integrate.quad_result

  (* Multidimensional adaptive cubature options (`Integrate.cubature_opts`). *)
  type cubature_opts = Integrate.cubature_opts

  (* Monte Carlo and QMC quadrature result (`Integrate.mc_result`). *)
  type mc_result = Integrate.mc_result

  (* QMC low-discrepancy sequence family (`Qmc.sequence`). *)
  type qmc_sequence = Qmc.sequence

  (* Weight-function selector for `d01tb` (`nag_quad_gauss_weights`). *)
  datatype gauss_rule =
      GaussLegendre              (* Gauss-Legendre rule on `[-1, 1]` for weight `1`. *)
    | GaussHermite               (* Physicists' Gauss-Hermite rule on `(-inf, inf)` for `exp(-x^2)`. *)
    | GaussLaguerre of real      (* Generalized Gauss-Laguerre rule on `[0, inf)` for `x^alpha * exp(-x)`. *)
    | GaussJacobi of real * real (* Gauss-Jacobi rule on `[-1, 1]` for `(1 - x)^alpha * (1 + x)^beta`. *)
    | GaussChebyshev1            (* Gauss-Chebyshev first-kind rule on `[-1, 1]`. *)
    | GaussChebyshev2            (* Gauss-Chebyshev second-kind rule on `[-1, 1]`. *)
    | GaussLobatto               (* Gauss-Lobatto-Legendre rule on `[-1, 1]` including endpoints. *)
    | GaussRadau                 (* Left Gauss-Radau-Legendre rule on `[-1, 1]` including `~1.0`. *)
    | ClenshawCurtis             (* Clenshaw-Curtis quadrature rule on `[-1, 1]`. *)

  (* Default 1D adaptive quadrature options (`Integrate.defaultQuadOpts`). *)
  val defaultQuadOpts : quad_opts

  (* Default multidimensional cubature options (`Integrate.defaultCubatureOpts`). *)
  val defaultCubatureOpts : cubature_opts

  (* ---- Pure immutable reverse-communication types (`d01ra`, `d01rk`) ---- *)

  (* Pure immutable state for vectorized reverse-communication quadrature `d01ra`. *)
  type d01ra_state

  (* Input step passed to `d01ra`. *)
  datatype d01ra_input =
      D01raStart of {
        opts : quad_opts,
        a : bound,
        b : bound
      } (* Start a reverse-communication 1D quadrature over `[a, b]`. *)
    | D01raEval of {
        state : d01ra_state,
        values : RealVector.vector
      } (* Supply integrand values matching the previously requested `points`. *)

  (* Output step returned by `d01ra`. *)
  datatype d01ra_step =
      D01raNeedEval of {
        points : RealVector.vector,
        state : d01ra_state
      } (* Caller should evaluate the integrand at `points` and feed `values` back. *)
    | D01raDone of quad_result (* Quadrature terminated with `quad_result`. *)

  (* Pure immutable state for scalar reverse-communication quadrature `d01rk`. *)
  type d01rk_state

  (* Input step passed to `d01rk`. *)
  datatype d01rk_input =
      D01rkStart of {
        opts : quad_opts,
        a : bound,
        b : bound
      } (* Start a scalar reverse-communication 1D quadrature over `[a, b]`. *)
    | D01rkEval of {
        state : d01rk_state,
        fx : real
      } (* Supply scalar integrand value `fx = f x` for the previously requested `x`. *)

  (* Output step returned by `d01rk`. *)
  datatype d01rk_step =
      D01rkNeedEval of {
        x : real,
        state : d01rk_state
      } (* Caller should evaluate `f x` and pass it back with `state`. *)
    | D01rkDone of quad_result (* Quadrature terminated with `quad_result`. *)

  (* ---- Canonical NAG D01 short names ---- *)

  (* `d01aj opts (f, a, b)` integrates `f` on finite `[a, b]` via adaptive Gauss-Kronrod QAGS.

     Raises: `MathError.Error` on invalid options, non-finite bounds, or non-finite values.

     Equivalents: NAG `d01aj` (`nag_quad_1d_fin_gen`); `Integrate.quad`. *)
  val d01aj : quad_opts -> (real -> real) * real * real -> quad_result

  (* `d01ak opts (f, a, b)` integrates smooth or oscillatory `f` on finite `[a, b]`.

     Raises: `MathError.Error` on invalid options, non-finite bounds, or non-finite values.

     Equivalents: NAG `d01ak` (`nag_quad_1d_osc_gen`); `Integrate.quad`. *)
  val d01ak : quad_opts -> (real -> real) * real * real -> quad_result

  (* `d01al opts (f, a, b, points)` integrates `f` on `[a, b]` splitting at breakpoints `points`.

     Raises: `MathError.Error` on invalid options, bounds, breakpoints, or non-finite values.

     Equivalents: NAG `d01al` (`nag_quad_1d_fin_breakpts`); `Integrate.quadPoints`. *)
  val d01al : quad_opts -> (real -> real) * real * real * RealVector.vector -> quad_result

  (* `d01am opts (f, a, b)` integrates `f` over finite, semi-infinite, or infinite bounds.

     Raises: `MathError.Error` on invalid options, bounds, or non-finite evaluations.

     Equivalents: NAG `d01am` (`nag_quad_1d_inf`); `Integrate.quad`. *)
  val d01am : quad_opts -> (real -> real) * bound * bound -> quad_result

  (* `d01an opts spec` integrates `f(x)` with cosine or sine weight over `[a, b]` (QAWO).

     Raises: `MathError.Error` on invalid options, non-finite parameters, or non-finite values.

     Equivalents: NAG `d01an` (`nag_quad_1d_fin_wt_trig`); `Integrate.quadOsc`. *)
  val d01an : quad_opts -> {
    f : real -> real,
    a : real,
    b : real,
    omega : real,
    weight : osc_weight
  } -> quad_result

  (* `d01ap opts spec` integrates `f(x)` with algebraic-logarithmic endpoint singularities (QAWS).

     Raises: `MathError.Error` on invalid exponents, flags, options, bounds, or values.

     Equivalents: NAG `d01ap` (`nag_quad_1d_fin_wt_alglog`); `Integrate.quadAlgLog`. *)
  val d01ap : quad_opts -> {
    f : real -> real,
    a : real,
    b : real,
    alpha : real,
    beta : real,
    mu : int,
    nu : int
  } -> quad_result

  (* `d01aq opts spec` computes the Cauchy principal value of `f(x) / (x - c)` on `[a, b]` (QAWC).

     Raises: `MathError.Error` if `c` equals `a` or `b`, or on invalid inputs.

     Equivalents: NAG `d01aq` (`nag_quad_1d_fin_wt_cauchy`); `Integrate.quadCauchy`. *)
  val d01aq : quad_opts -> {
    f : real -> real,
    a : real,
    b : real,
    c : real
  } -> quad_result

  (* `d01da opts spec` computes an iterated 2D integral with variable `y` bounds.

     Raises: `MathError.Error` on invalid options, non-finite bounds, or non-finite values.

     Equivalents: NAG `d01da` (`nag_quad_2d_fin`); `Integrate.dblQuad`. *)
  val d01da : quad_opts -> {
    f : real * real -> real,
    xMin : real,
    xMax : real,
    yMin : real -> real,
    yMax : real -> real
  } -> quad_result

  (* `d01es spec` integrates a multivariate function over a hyper-rectangle via Smolyak sparse grids.

     Raises: `MathError.Error` on invalid dimensions, level, bounds, or node budget overflow.

     Equivalents: NAG `d01es` (`nag_quad_md_sgq_multi_vec`); `Integrate.sparseGrid`. *)
  val d01es : {
    f : RealVector.vector -> real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    level : int,
    rule : sparse_rule,
    maxEval : int
  } -> quad_result

  (* `d01fc opts spec` integrates a multivariate function via Genz-Malik adaptive cubature.

     Raises: `MathError.Error` on mismatched dimensions, `dim > 15`, or invalid bounds/options.

     Equivalents: NAG `d01fc` (`nag_quad_md_adapt`); `Integrate.cubature`. *)
  val d01fc : cubature_opts -> {
    f : RealVector.vector -> real,
    lower : RealVector.vector,
    upper : RealVector.vector
  } -> quad_result

  (* `d01ga (xs, ys)` integrates tabulated values `ys` over `xs` via Gill-Miller 4th-order quadrature.

     Raises: `MathError.Error` if lengths differ, `length xs < 4`, or `xs` is not monotonic.

     Equivalents: NAG `d01ga` (`nag_quad_1d_data`); `Integrate.gillMiller`. *)
  val d01ga : RealVector.vector * RealVector.vector -> {value : real, absError : real}

  (* `d01gb spec` integrates a multivariate function over `[lower, upper]` via Monte Carlo sampling.

     Raises: `MathError.Error` on empty/mismatched bounds, `samples < 1`, or non-finite values.

     Equivalents: NAG `d01gb` (`nag_quad_md_mc`); `Integrate.quadMc`. *)
  val d01gb : {
    f : RealVector.vector -> real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    samples : int,
    antithetic : bool,
    rng : Random.gen
  } -> mc_result

  (* `d01ra input` advances a pure step-state vectorized reverse-communication 1D quadrature.

     Delegates every step to `Integrate.quad` via a persistent immutable evaluation table.

     Raises: `MathError.Error` on invalid options/bounds, mismatched `values` length, or non-finite values.

     Equivalents: NAG `d01ra` (`nag_quad_1d_gen_vec_multi_rcomm`). *)
  val d01ra : d01ra_input -> d01ra_step

  (* `d01raInit opts (a, b)` initializes a vectorized reverse-communication 1D quadrature (`d01ra`).

     Raises: `MathError.Error` on invalid options or non-finite finite bounds.

     Equivalents: NAG `d01ra` (`irevcm = 0`). *)
  val d01raInit : quad_opts -> bound * bound -> d01ra_step

  (* `d01raStep (state, values)` advances `d01ra` with integrand evaluations `values`.

     Raises: `MathError.Error` on mismatched vector length or non-finite values.

     Equivalents: NAG `d01ra` (`irevcm = 1`). *)
  val d01raStep : d01ra_state * RealVector.vector -> d01ra_step

  (* `d01rj opts (f, a, b)` integrates `f` over `[a, b]` via general adaptive Gauss-Kronrod quadrature.

     Raises: `MathError.Error` on invalid options, bounds, or non-finite values.

     Equivalents: NAG `d01rj` (`nag_quad_1d_gen`); `Integrate.quad`. *)
  val d01rj : quad_opts -> (real -> real) * bound * bound -> quad_result

  (* `d01rk input` advances a pure step-state scalar reverse-communication 1D quadrature.

     Delegates every step to `Integrate.quad` via a persistent immutable evaluation table.

     Raises: `MathError.Error` on invalid options/bounds or non-finite `fx`.

     Equivalents: NAG `d01rk` (`nag_quad_1d_gen_rcomm`). *)
  val d01rk : d01rk_input -> d01rk_step

  (* `d01rkInit opts (a, b)` initializes a scalar reverse-communication 1D quadrature (`d01rk`).

     Raises: `MathError.Error` on invalid options or non-finite finite bounds.

     Equivalents: NAG `d01rk` (`irevcm = 0`). *)
  val d01rkInit : quad_opts -> bound * bound -> d01rk_step

  (* `d01rkStep (state, fx)` advances `d01rk` with scalar integrand evaluation `fx`.

     Raises: `MathError.Error` on non-finite `fx`.

     Equivalents: NAG `d01rk` (`irevcm = 1`). *)
  val d01rkStep : d01rk_state * real -> d01rk_step

  (* `d01tb (rule, n)` computes `n`-point Gaussian or Clenshaw-Curtis nodes and weights.

     Raises: `MathError.Error` on invalid `n` or weight-function parameters.

     Equivalents: NAG `d01tb` (`nag_quad_gauss_weights`); `Integrate.gaussLegendre`. *)
  val d01tb : gauss_rule * int -> {nodes : RealVector.vector, weights : RealVector.vector}

  (* `d01xb spec` integrates a multivariate function via randomized quasi-Monte Carlo sampling.

     Raises: `MathError.Error` on invalid bounds, `samples < 1`, `shifts < 1`, or non-finite values.

     Equivalents: NAG `d01xb` (`nag_quad_md_qmc`); `Integrate.quadQmc`. *)
  val d01xb : {
    f : RealVector.vector -> real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    samples : int,
    shifts : int,
    sequence : qmc_sequence,
    rng : Random.gen
  } -> mc_result

  (* ---- Descriptive long-name aliases ---- *)

  (* `nag_quad_1d_fin_gen opts (f, a, b)` integrates `f` over finite `[a, b]` (`d01aj`).

     Raises: `MathError.Error` on invalid options, bounds, or non-finite values.

     Equivalents: NAG `d01aj`. *)
  val nag_quad_1d_fin_gen : quad_opts -> (real -> real) * real * real -> quad_result

  (* `nag_quad_1d_osc_gen opts (f, a, b)` integrates smooth or oscillatory `f` on `[a, b]` (`d01ak`).

     Raises: `MathError.Error` on invalid options, bounds, or non-finite values.

     Equivalents: NAG `d01ak`. *)
  val nag_quad_1d_osc_gen : quad_opts -> (real -> real) * real * real -> quad_result

  (* `nag_quad_1d_fin_breakpts opts (f, a, b, points)` integrates `f` with interior breakpoints (`d01al`).

     Raises: `MathError.Error` on invalid options, bounds, breakpoints, or values.

     Equivalents: NAG `d01al`; `Integrate.quadPoints`. *)
  val nag_quad_1d_fin_breakpts : quad_opts -> (real -> real) * real * real * RealVector.vector -> quad_result

  (* `nag_quad_1d_inf opts (f, a, b)` integrates `f` over finite or infinite intervals (`d01am`).

     Raises: `MathError.Error` on invalid options, bounds, or non-finite values.

     Equivalents: NAG `d01am`. *)
  val nag_quad_1d_inf : quad_opts -> (real -> real) * bound * bound -> quad_result

  (* `nag_quad_1d_fin_wt_trig opts spec` integrates `f` with trigonometric weight on `[a, b]` (`d01an`).

     Raises: `MathError.Error` on invalid options, parameters, or values.

     Equivalents: NAG `d01an`. *)
  val nag_quad_1d_fin_wt_trig : quad_opts -> {
    f : real -> real,
    a : real,
    b : real,
    omega : real,
    weight : osc_weight
  } -> quad_result

  (* `nag_quad_1d_inf_wt_trig opts spec` integrates `f` with Fourier weight on `[a, +inf)` (QAWF).

     Raises: `MathError.Error` on invalid options, parameters, or values.

     Equivalents: QUADPACK `QAWF`; `Integrate.quadFourier`. *)
  val nag_quad_1d_inf_wt_trig : quad_opts -> {
    f : real -> real,
    a : real,
    omega : real,
    weight : osc_weight
  } -> quad_result

  (* `nag_quad_1d_fin_wt_alglog opts spec` integrates `f` with algebraic-log endpoint weights (`d01ap`).

     Raises: `MathError.Error` on invalid exponents, flags, options, bounds, or values.

     Equivalents: NAG `d01ap`. *)
  val nag_quad_1d_fin_wt_alglog : quad_opts -> {
    f : real -> real,
    a : real,
    b : real,
    alpha : real,
    beta : real,
    mu : int,
    nu : int
  } -> quad_result

  (* `nag_quad_1d_fin_wt_cauchy opts spec` computes a Cauchy principal value integral (`d01aq`).

     Raises: `MathError.Error` on invalid singularity location, options, bounds, or values.

     Equivalents: NAG `d01aq`. *)
  val nag_quad_1d_fin_wt_cauchy : quad_opts -> {
    f : real -> real,
    a : real,
    b : real,
    c : real
  } -> quad_result

  (* `nag_quad_1d_tanh_sinh opts (f, a, b)` integrates `f` on `[a, b]` via tanh-sinh quadrature.

     Raises: `MathError.Error` on invalid options, bounds, or non-finite values.

     Equivalents: `Integrate.tanhSinh`. *)
  val nag_quad_1d_tanh_sinh : quad_opts -> (real -> real) * real * real -> quad_result

  (* `nag_quad_1d_gen opts (f, a, b)` integrates `f` over `[a, b]` (`d01rj`).

     Raises: `MathError.Error` on invalid options, bounds, or non-finite values.

     Equivalents: NAG `d01rj`. *)
  val nag_quad_1d_gen : quad_opts -> (real -> real) * bound * bound -> quad_result

  (* `nag_quad_1d_gen_vec_multi_rcomm input` advances vectorized reverse-communication quadrature (`d01ra`).

     Raises: `MathError.Error` on invalid options/bounds, mismatched lengths, or non-finite values.

     Equivalents: NAG `d01ra` (`nag_quad_1d_gen_vec_multi_rcomm`). *)
  val nag_quad_1d_gen_vec_multi_rcomm : d01ra_input -> d01ra_step

  (* `nag_quad_1d_gen_rcomm input` advances scalar reverse-communication quadrature (`d01rk`).

     Raises: `MathError.Error` on invalid options/bounds or non-finite values.

     Equivalents: NAG `d01rk`. *)
  val nag_quad_1d_gen_rcomm : d01rk_input -> d01rk_step

  (* `nag_quad_gauss_weights (rule, n)` computes Gaussian or Clenshaw-Curtis nodes and weights (`d01tb`).

     Raises: `MathError.Error` on invalid `n` or rule parameters.

     Equivalents: NAG `d01tb` (`nag_quad_gauss_weights`). *)
  val nag_quad_gauss_weights : gauss_rule * int -> {nodes : RealVector.vector, weights : RealVector.vector}

  (* `nag_quad_1d_data (xs, ys)` integrates tabulated data via Gill-Miller quadrature (`d01ga`).

     Raises: `MathError.Error` on mismatched lengths, too few points, or non-monotonic `xs`.

     Equivalents: NAG `d01ga` (`nag_quad_1d_data`). *)
  val nag_quad_1d_data : RealVector.vector * RealVector.vector -> {value : real, absError : real}

  (* `nag_quad_1d_trapz (xs, ys)` integrates tabulated data via the composite trapezoidal rule.

     Raises: `MathError.Error` on invalid lengths or non-finite inputs.

     Equivalents: `Integrate.trapz`. *)
  val nag_quad_1d_trapz : RealVector.vector * RealVector.vector -> real

  (* `nag_quad_1d_simpson (xs, ys)` integrates tabulated data via composite Simpson's rule.

     Raises: `MathError.Error` on invalid lengths, non-monotonic `xs`, or non-finite inputs.

     Equivalents: `Integrate.simpson`. *)
  val nag_quad_1d_simpson : RealVector.vector * RealVector.vector -> real

  (* `nag_quad_2d_fin opts spec` computes a 2D iterated integral with variable bounds (`d01da`).

     Raises: `MathError.Error` on invalid options, bounds, or non-finite evaluations.

     Equivalents: NAG `d01da`. *)
  val nag_quad_2d_fin : quad_opts -> {
    f : real * real -> real,
    xMin : real,
    xMax : real,
    yMin : real -> real,
    yMax : real -> real
  } -> quad_result

  (* `nag_quad_3d_fin opts spec` computes a 3D iterated integral with variable bounds.

     Raises: `MathError.Error` on invalid options, bounds, or non-finite evaluations.

     Equivalents: `Integrate.tplQuad`. *)
  val nag_quad_3d_fin : quad_opts -> {
    f : real * real * real -> real,
    xMin : real,
    xMax : real,
    yMin : real -> real,
    yMax : real -> real,
    zMin : real * real -> real,
    zMax : real * real -> real
  } -> quad_result

  (* `nag_quad_md_sgq_multi_vec spec` integrates via Smolyak sparse grids (`d01es`).

     Raises: `MathError.Error` on invalid bounds, level, or node budget overflow.

     Equivalents: NAG `d01es` (`nag_quad_md_sgq_multi_vec`). *)
  val nag_quad_md_sgq_multi_vec : {
    f : RealVector.vector -> real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    level : int,
    rule : sparse_rule,
    maxEval : int
  } -> quad_result

  (* `nag_quad_md_adapt opts spec` integrates via Genz-Malik adaptive cubature (`d01fc`).

     Raises: `MathError.Error` on invalid dimensions, options, bounds, or evaluations.

     Equivalents: NAG `d01fc` (`nag_quad_md_adapt`). *)
  val nag_quad_md_adapt : cubature_opts -> {
    f : RealVector.vector -> real,
    lower : RealVector.vector,
    upper : RealVector.vector
  } -> quad_result

  (* `nag_quad_md_mc spec` integrates via Monte Carlo sampling (`d01gb`).

     Raises: `MathError.Error` on invalid bounds, sample count, or non-finite evaluations.

     Equivalents: NAG `d01gb` (`nag_quad_md_mc`). *)
  val nag_quad_md_mc : {
    f : RealVector.vector -> real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    samples : int,
    antithetic : bool,
    rng : Random.gen
  } -> mc_result

  (* `nag_quad_md_qmc spec` integrates via randomized quasi-Monte Carlo sampling (`d01xb`).

     Raises: `MathError.Error` on invalid bounds, sample/shift counts, or non-finite values.

     Equivalents: NAG `d01xb` (`nag_quad_md_qmc`). *)
  val nag_quad_md_qmc : {
    f : RealVector.vector -> real,
    lower : RealVector.vector,
    upper : RealVector.vector,
    samples : int,
    shifts : int,
    sequence : qmc_sequence,
    rng : Random.gen
  } -> mc_result
end
