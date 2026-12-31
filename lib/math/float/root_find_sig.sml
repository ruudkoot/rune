(* Scalar root-finding and dense multivariate nonlinear system solvers.

   Provides bracketed 1D root solvers (automatic geometric bracketing, Brent,
   Alefeld-Potra-Shi TOMS 748, safeguarded Newton, and safeguarded Halley) and
   zero-tensor dense nD solvers over unboxed `RealVector.vector` (MINPACK
   Powell hybrid dogleg `hybrd`/`hybrj`, Armijo damped Newton, Good/Bad
   Broyden, and Type-I/II Anderson acceleration).

   Area: Mathematics

   Equivalents: NAG Mark 31.1 `C05` (`c05ay`, `c05qb`, `c05qc`, `c05rb`,
   `c05rc`); SciPy `scipy.optimize` (`brentq`, `toms748`, `root`). *)
signature ROOT_FIND =
sig
  (* ---- Result types and algorithm selectors ---- *)

  (* Result of a scalar 1D root solve (matches `Optimize.root_result`). *)
  type root_result = {
    root : real,
    value : real,
    iterations : int,
    converged : bool
  }

  (* Result of a sign-changing bracket search (`bracket`). *)
  type bracket_result = {
    a : real,
    b : real,
    fa : real,
    fb : real
  }

  (* Result of a dense multivariate nonlinear system or fixed-point solve. *)
  type sys_result = {
    x : RealVector.vector,
    residual : RealVector.vector,
    residualNorm : real,
    iterations : int,
    evaluations : int,
    converged : bool
  }

  (* Quasi-Newton update variant for `broyden`. *)
  datatype broyden_kind =
      GoodBroyden  (* Sherman-Morrison rank-1 update minimizing Frobenius change in the Jacobian approximation. *)
    | BadBroyden   (* Rank-1 update directly minimizing Frobenius change in the inverse Jacobian approximation. *)

  (* Projection variant for `anderson` fixed-point acceleration. *)
  datatype anderson_kind =
      TypeI        (* Multisecant Type-I projection solving `(dX^T dF) gamma = dX^T f`. *)
    | TypeII       (* Walker-Ni Type-II least-squares minimization `min ||dF gamma - f||_2`. *)

  (* ---- 1D scalar root finding (`C05AY`) ---- *)

  (* `bracket spec` expands `[a, b]` geometrically by `factor > 1.0` until `f` changes sign or vanishes at an endpoint.

     Returns `NONE` if no bracket is found within `maxIter` expansions.

     Raises: `MathError.Error` with `MathError.Domain` if bounds are non-finite or equal, `factor <= 1.0`, `maxIter < 0`, or `f` returns non-finite values. *)
  val bracket : {
    f : real -> real,
    a : real,
    b : real,
    factor : real,
    maxIter : int
  } -> bracket_result option

  (* `brent spec` finds a root of `f` inside sign-changing bracket `[a, b]` via safeguarded Brent-Dekker iteration.

     Raises: `MathError.Error` with `MathError.Domain` if `[a, b]` does not bracket a root, options are invalid, or `f` returns non-finite values.

     Equivalents: NAG `c05ay` (`nag_zero_cont_func_bd_1`); SciPy `scipy.optimize.brentq`. *)
  val brent : {
    f : real -> real,
    a : real,
    b : real,
    tol : real,
    maxIter : int
  } -> root_result

  (* `toms748 spec` finds a root inside sign-changing bracket `[a, b]` using Alefeld-Potra-Shi Algorithm 748 cubic and quadratic enclosures.

     Stops when `|b - a| <= absTol + relTol * max(|a|, |b|)` or `f(x) = 0`.

     Raises: `MathError.Error` with `MathError.Domain` if `[a, b]` does not bracket a root, tolerances or `maxIter` are invalid, or `f` returns non-finite values.

     Equivalents: ACM TOMS Algorithm 748; SciPy `scipy.optimize.toms748`. *)
  val toms748 : {
    f : real -> real,
    a : real,
    b : real,
    absTol : real,
    relTol : real,
    maxIter : int
  } -> root_result

  (* `newton1d spec` finds a root of `f` from `x0` using Newton-Raphson iteration, safeguarded by bisection when `bracket` is provided.

     Raises: `MathError.Error` with `MathError.Domain` on invalid tolerances, `maxIter < 0`, non-bracketing `bracket`, or non-finite evaluations. *)
  val newton1d : {
    f : real -> real,
    df : real -> real,
    x0 : real,
    bracket : (real * real) option,
    absTol : real,
    relTol : real,
    maxIter : int
  } -> root_result

  (* `halley1d spec` finds a root of `f` from `x0` using cubic-order Halley iteration, safeguarded by bisection when `bracket` is provided.

     Raises: `MathError.Error` with `MathError.Domain` on invalid tolerances, `maxIter < 0`, non-bracketing `bracket`, or non-finite evaluations. *)
  val halley1d : {
    f : real -> real,
    df : real -> real,
    d2f : real -> real,
    x0 : real,
    bracket : (real * real) option,
    absTol : real,
    relTol : real,
    maxIter : int
  } -> root_result

  (* ---- Dense nD nonlinear systems (`C05QB`, `C05QC`, `C05RB`, `C05RC`) ---- *)

  (* `powellHybrid spec` solves `f x = 0` via MINPACK Powell hybrid trust-region dogleg with QR Givens rank-1 Broyden updates and column scaling.

     Uses analytic Jacobian rows `J[i][j] = dF_i/dx_j` when `jac = SOME j`, or forward finite differences when `jac = NONE`.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` on empty `x0`, mismatched system/Jacobian dimensions, invalid options, or non-finite values.

     Equivalents: NAG `c05qb`, `c05qc`, `c05rb`, `c05rc`; MINPACK `hybrd`/`hybrj`; SciPy `scipy.optimize.root(method="hybr")`. *)
  val powellHybrid : {
    f : RealVector.vector -> RealVector.vector,
    jac : (RealVector.vector -> RealVector.vector vector) option,
    x0 : RealVector.vector,
    tol : real,
    maxEval : int
  } -> sys_result

  (* `dampedNewton spec` solves `f x = 0` via Newton's method with Armijo backtracking line search on `0.5 * ||f x||_2^2`.

     Uses analytic Jacobian rows when `jac = SOME j`, or central finite differences when `jac = NONE`.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` on empty `x0`, mismatched dimensions, invalid options, or non-finite values. *)
  val dampedNewton : {
    f : RealVector.vector -> RealVector.vector,
    jac : (RealVector.vector -> RealVector.vector vector) option,
    x0 : RealVector.vector,
    tol : real,
    maxIter : int
  } -> sys_result

  (* `broyden spec` solves `f x = 0` via Good or Bad Broyden quasi-Newton inverse-Jacobian rank-1 updates with line search.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` on empty `x0`, mismatched dimensions, invalid options, or non-finite values.

     Equivalents: SciPy `scipy.optimize.root(method="broyden1"|"broyden2")`. *)
  val broyden : {
    f : RealVector.vector -> RealVector.vector,
    x0 : RealVector.vector,
    kind : broyden_kind,
    tol : real,
    maxIter : int
  } -> sys_result

  (* `anderson spec` finds a fixed point `g x = x` using Type-I or Type-II Anderson acceleration with history depth `m` and mixing `beta`.

     Reports residual `g x - x` and its Euclidean norm.

     Raises: `MathError.Error` with `MathError.Domain` or `MathError.DimensionMismatch` on empty `x0`, `m < 1`, non-positive `beta`, invalid `tol`/`maxIter`, mismatched lengths, or non-finite values.

     Equivalents: SciPy `scipy.optimize.root(method="anderson")`; Walker-Ni (2011). *)
  val anderson : {
    g : RealVector.vector -> RealVector.vector,
    x0 : RealVector.vector,
    kind : anderson_kind,
    m : int,
    beta : real,
    tol : real,
    maxIter : int
  } -> sys_result
end
