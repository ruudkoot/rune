(* Convex and indefinite quadratic programming (QP) solvers and constrained
   linear least-squares solvers: null-space active-set QP over `Lapack`,
   sparse Mehrotra primal-dual QP IPM over `SparseLdlt`, OSQP-style ADMM for
   large-scale sparse convex QPs, Lawson-Hanson NNLS, Stark-Parker BVLS, and
   equality/inequality constrained LSEI.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E04` (`e04nf`/`e04nk` QP, `e04nc` constrained
   linear least squares, `e04nq` sparse QP); `OSQP`; `qpOASES`; SciPy
   `scipy.optimize.nnls` / `lsq_linear`.

   See also: `OPT_ERROR`, `OPT_LIMITS`, `OPT_LP`, `SPARSE_LDLT`, `LAPACK` *)
signature OPT_QP =
sig
  (* Solver termination outcome shared with `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization sense shared with `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* Quadratic programming algorithm selector. *)
  datatype method =
      ActiveSet  (* Null-space active-set QP supporting convex and indefinite Hessians. *)
    | Ipm        (* Sparse Mehrotra predictor-corrector primal-dual IPM over `SparseLdlt`. *)
    | Admm       (* OSQP-style over-relaxed ADMM over `SparseLdlt` for sparse convex QPs. *)
    | Auto       (* Automatically selects `ActiveSet`, `Ipm`, or `Admm` by size and sparsity. *)

  (* Two-sided bounded QP: `sense (0.5 x^T H x + c^T x + objOffset)` s.t. `rowLower <= A x <= rowUpper`, `colLower <= x <= colUpper`. *)
  type problem = {
    sense : sense,                (* Optimization direction (`Minimize` or `Maximize`). *)
    h : SparseMat.f64,            (* Symmetric `[n, n]` quadratic Hessian matrix `H`. *)
    c : RealVector.vector,        (* Linear objective coefficients of length `n`. *)
    objOffset : real,             (* Constant additive objective term. *)
    a : SparseMat.f64,            (* Sparse `[m, n]` linear constraint matrix. *)
    rowLower : RealVector.vector, (* Row lower bounds of length `m`. *)
    rowUpper : RealVector.vector, (* Row upper bounds of length `m`. *)
    colLower : RealVector.vector, (* Variable lower bounds of length `n`. *)
    colUpper : RealVector.vector  (* Variable upper bounds of length `n`. *)
  }

  (* Configuration options for QP solvers. *)
  type options = {
    method : method,     (* Algorithm selector (`ActiveSet`, `Ipm`, `Admm`, or `Auto`). *)
    tolFeas : real,      (* Primal feasibility tolerance (`> 0.0`). *)
    tolOpt : real,       (* Dual KKT stationarity tolerance (`> 0.0`). *)
    tolGap : real,       (* Relative duality gap tolerance (`> 0.0`). *)
    maxIter : int,       (* Maximum iterations (`> 0`). *)
    rho : real,          (* Initial ADMM penalty parameter (`> 0.0`). *)
    alpha : real,        (* ADMM over-relaxation parameter in `(0.0, 2.0)`. *)
    limits : OptLimits.t (* Pre-allocation dimension, nonzero, and iteration limits. *)
  }

  (* Primal-dual QP solution record with KKT residuals.

     For `Minimize`, KKT stationarity satisfies `H x + c - A^T y - z = 0`. *)
  type solution = {
    status : status,       (* Solver termination status. *)
    objVal : real,         (* Objective value `0.5 x^T H x + c^T x + objOffset` at `x`. *)
    x : RealVector.vector, (* Optimal primal vector of length `n`. *)
    y : RealVector.vector, (* Row Lagrange multipliers of length `m`. *)
    z : RealVector.vector, (* Variable bound multipliers of length `n`. *)
    primalRes : real,      (* Maximum primal constraint or bound violation. *)
    dualRes : real,        (* Maximum KKT stationarity residual `||H x + c - A^T y - z||_inf`. *)
    dualityGap : real,     (* Complementarity / duality gap measure. *)
    iterations : int       (* Total iterations performed. *)
  }

  (* Constrained linear least-squares solution returned by `nnls`, `bvls`, and `lsei`. *)
  type lsq_solution = {
    status : status,        (* Solver termination status. *)
    x : RealVector.vector,  (* Optimal least-squares parameter vector of length `n`. *)
    dual : RealVector.vector, (* Bound gradient / multiplier vector `A^T (A x - b)` of length `n`. *)
    residualNorm : real,    (* Euclidean residual norm `||A x - b||_2`. *)
    iterations : int        (* Total active-set iterations performed. *)
  }

  (* Default QP options (`Auto`, tolerances `1e~8`, `maxIter = 2000`, `rho = 0.1`, `alpha = 1.6`). *)
  val defaultOptions : options

  (* `solve opts prob` solves sparse or dense quadratic program `prob` under options `opts`.

     Equivalents: NAG `e04nf` / `e04nk` / `e04nq`; `OSQP`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`,
     `NonFiniteInput`, `NonConvexProblem`, or `LimitExceeded`). *)
  val solve : options -> problem -> solution

  (* `nnls spec` solves non-negative least squares `min 0.5 ||A x - b||_2^2` s.t. `x >= 0` via Lawson-Hanson.

     Equivalents: SciPy `scipy.optimize.nnls`; Lawson & Hanson (1974) Chapter 23.

     Raises: `OptError.Error` on invalid shapes, non-finite inputs, options, or limits. *)
  val nnls : {
    a : Tensor.f64,
    b : RealVector.vector,
    tol : real option,
    maxIter : int option,
    limits : OptLimits.t option
  } -> lsq_solution

  (* `bvls spec` solves bounded-variable least squares `min 0.5 ||A x - b||_2^2` s.t. `lower <= x <= upper` via Stark-Parker.

     Equivalents: NAG `e04nc`; SciPy `scipy.optimize.lsq_linear`; Stark & Parker (1995).

     Raises: `OptError.Error` on invalid shapes, bounds, non-finite inputs, or limits. *)
  val bvls : {
    a : Tensor.f64,
    b : RealVector.vector,
    lower : RealVector.vector,
    upper : RealVector.vector,
    tol : real option,
    maxIter : int option,
    limits : OptLimits.t option
  } -> lsq_solution

  (* `lsei spec` solves `min 0.5 ||C x - d||_2^2` subject to `E x = f` and `G x >= h`.

     Equivalents: NAG `e04nc`; Lawson & Hanson (1974) `LSEI`.

     Raises: `OptError.Error` on invalid shapes, non-finite inputs, or limits. *)
  val lsei : {
    c : Tensor.f64,
    d : RealVector.vector,
    e : Tensor.f64,
    f : RealVector.vector,
    g : Tensor.f64,
    h : RealVector.vector,
    tol : real option,
    maxIter : int option,
    limits : OptLimits.t option
  } -> lsq_solution
end
