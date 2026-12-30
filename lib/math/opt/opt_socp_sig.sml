(* Sparse second-order cone programming (SOCP) and convex quadratically
   constrained quadratic programming (QCQP) solver using a homogeneous
   self-dual embedding (HSDE) primal-dual interior-point method with
   Nesterov-Todd scaling over `SparseLdlt`.

   Supports zero (equality) cones, nonnegative orthants, standard Lorentz
   second-order cones `Q_k`, and rotated quadratic cones `Q_k^r`, with exact
   primal/dual infeasibility certificates and epigraph/SOC QCQP lifting.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E04` (`e04pt` SOCP/QCQP); `ECOS`; `Clarabel`;
   `CVXOPT` cone programming.

   See also: `OPT_ERROR`, `OPT_LIMITS`, `OPT_LP`, `OPT_QP`, `SPARSE_LDLT` *)
signature OPT_SOCP =
sig
  (* Solver termination outcome shared with `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization sense shared with `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* Elementary symmetric cone block specification in `K = K_1 x ... x K_B`. *)
  datatype cone =
      Zero of int        (* Equality cone `{0}^k` (`k >= 1`). *)
    | NonNeg of int      (* Nonnegative orthant `R_+^k` (`k >= 1`). *)
    | Soc of int         (* Second-order cone `{(t, u) in R x R^{k-1} : t >= ||u||_2}` (`k >= 2`). *)
    | RotatedSoc of int  (* Rotated quadratic cone `{(u, v, w) : u >= 0, v >= 0, 2 u v >= ||w||_2^2}` (`k >= 3`). *)

  (* Standard conic SOCP: `sense (c^T x + objOffset)` s.t. `A x = b`, `G x + s = h`, `s in K`. *)
  type problem = {
    sense : sense,            (* Optimization direction (`Minimize` or `Maximize`). *)
    c : RealVector.vector,    (* Objective vector of length `n`. *)
    objOffset : real,         (* Constant additive objective offset. *)
    a : SparseMat.f64 option, (* Optional `[p, n]` linear equality matrix `A`. *)
    b : RealVector.vector option, (* Optional equality RHS vector `b` of length `p`. *)
    g : SparseMat.f64,        (* Conic constraint matrix `G` of shape `[m, n]`. *)
    h : RealVector.vector,    (* Conic RHS vector `h` of length `m` matching `sum(dim cones)`. *)
    cones : cone list         (* Ordered cone partition summing to `m`. *)
  }

  (* Convex quadratic constraint `0.5 x^T P x + q^T x + r <= 0` with PSD `P`. *)
  type quad_ineq = {
    p : SparseMat.f64,     (* Symmetric PSD `[n, n]` quadratic matrix. *)
    q : RealVector.vector, (* Linear coefficient vector of length `n`. *)
    r : real               (* Scalar constant term. *)
  }

  (* Convex QCQP specification lifted automatically to an exact rotated-SOCP. *)
  type qcqp_problem = {
    sense : sense,                 (* Optimization direction (`Minimize` or `Maximize`). *)
    p0 : SparseMat.f64 option,     (* Optional symmetric PSD `[n, n]` objective Hessian `P_0`. *)
    c : RealVector.vector,         (* Linear objective vector of length `n`. *)
    objOffset : real,              (* Constant additive objective offset. *)
    quadCons : quad_ineq list,     (* List of convex quadratic inequality constraints. *)
    a : SparseMat.f64 option,      (* Optional `[m, n]` linear constraint matrix `A`. *)
    rowLower : RealVector.vector option, (* Optional row lower bounds of length `m`. *)
    rowUpper : RealVector.vector option, (* Optional row upper bounds of length `m`. *)
    colLower : RealVector.vector,  (* Variable lower bounds of length `n`. *)
    colUpper : RealVector.vector   (* Variable upper bounds of length `n`. *)
  }

  (* Configuration options for the HSDE Nesterov-Todd SOCP interior-point solver. *)
  type options = {
    tolFeas : real,      (* Primal and dual residual tolerance (`> 0.0`). *)
    tolGap : real,       (* Relative duality gap tolerance (`> 0.0`). *)
    tolInfeas : real,    (* Certificate tolerance for primal/dual infeasibility (`> 0.0`). *)
    maxIter : int,       (* Maximum interior-point iterations (`> 0`). *)
    limits : OptLimits.t (* Pre-allocation dimension, nonzero, and iteration limits. *)
  }

  (* Complete conic primal-dual solution with strong-duality diagnostics and certificates. *)
  type solution = {
    status : status,                      (* Solver termination status. *)
    objVal : real,                        (* Primal objective value `c^T x + objOffset`. *)
    dualObjVal : real,                    (* Dual objective value `-b^T y - h^T z + objOffset` (for `Minimize`). *)
    x : RealVector.vector,                (* Primal decision vector of length `n`. *)
    y : RealVector.vector,                (* Equality constraint dual vector of length `p`. *)
    z : RealVector.vector,                (* Conic dual vector `z in K` of length `m`. *)
    s : RealVector.vector,                (* Conic slack vector `s = h - G x in K` of length `m`. *)
    primalRes : real,                     (* Relative primal feasibility residual. *)
    dualRes : real,                       (* Relative dual stationarity residual. *)
    dualityGap : real,                    (* Relative primal-dual objective gap. *)
    iterations : int,                     (* Total interior-point iterations performed. *)
    infeasibleCert : RealVector.vector option, (* Dual Farkas certificate `z` when `Infeasible`. *)
    unboundedCert : RealVector.vector option   (* Primal recession certificate `x` when `Unbounded`. *)
  }

  (* Default SOCP options (`tolFeas = 1e~8`, `tolGap = 1e~8`, `tolInfeas = 1e~8`, `maxIter = 150`). *)
  val defaultOptions : options

  (* `solve opts prob` solves sparse conic SOCP `prob` via homogeneous self-dual Nesterov-Todd IPM.

     Equivalents: NAG `e04pt`; `ECOS`; `Clarabel`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val solve : options -> problem -> solution

  (* `solveQcqp opts prob` lifts convex QCQP `prob` into an exact SOCP and solves it via `solve`.

     Verifies positive semidefiniteness of `p0` and every quadratic constraint matrix via symmetric eigendecomposition.

     Equivalents: NAG `e04pt`.

     Raises: `OptError.Error` (`NonConvexProblem`, `InvalidConfig`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val solveQcqp : options -> qcqp_problem -> solution
end
