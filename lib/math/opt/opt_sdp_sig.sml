(* Semidefinite programming (SDP) and bilinear matrix inequality (BMI-SDP)
   solvers: primal-dual symmetric-cone Mehrotra predictor-corrector IPM with
   HKM and Nesterov-Todd directions over `Lapack`, dual-form LMI solver, and
   PENNON-style generalized augmented Lagrangian solver (Stingl-Kocvara) for
   linear and bilinear matrix inequalities.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `E04` (`e04sv` SDP and BMI-SDP via PENNON);
   `SDPA`; `SDPT3`; `CSDP`; `PENLAB` / `PENNON`.

   See also: `OPT_ERROR`, `OPT_LIMITS`, `OPT_LP`, `LAPACK` *)
signature OPT_SDP =
sig
  (* Solver termination outcome shared with `OptLp.status`. *)
  datatype status = datatype OptLp.status

  (* Optimization sense shared with `OptLp.sense`. *)
  datatype sense = datatype OptLp.sense

  (* Search direction scaling for primal-dual symmetric-cone SDP IPM. *)
  datatype direction =
      Hkm          (* Helmberg-Rendl-Vanderbei-Wolkowicz / Kojima-Shindoh-Hara-Monteiro direction. *)
    | NesterovTodd (* Symmetric Nesterov-Todd primal-dual scaling direction. *)

  (* Block structure descriptor matching SDPA block-diagonal SDP convention. *)
  datatype block_spec =
      PsdBlock of int  (* Symmetric positive semidefinite `d x d` matrix block (`d >= 1`). *)
    | DiagBlock of int (* Nonnegative diagonal vector block of length `d` (`d >= 1`). *)

  (* Standard block-diagonal SDP matching the SDPA format.

     Primal: `min sum_k <C_k, X_k>` s.t. `sum_k <A_{i,k}, X_k> = b_i`, `X_k >= 0`.
     Dual: `max b^T y` s.t. `sum_i y_i A_{i,k} + Z_k = C_k`, `Z_k >= 0`. *)
  type problem = {
    blockStruct : block_spec list,        (* Diagonal block specifications `[B_0, ..., B_{K-1}]`. *)
    b : RealVector.vector,                (* RHS vector `b` of length `m`. *)
    cBlocks : Tensor.f64 list,            (* Objective block matrices `C_k` (`[d, d]` for `PsdBlock`, `[d]` for `DiagBlock`). *)
    aBlocks : (int * int * Tensor.f64) list (* Constraint blocks `(constraintIdx, blockIdx, A_{i,k})`. *)
  }

  (* Dual-form LMI constraint `F_0 + sum_i x_i F_i >= 0` (PSD) on decision vector `x`. *)
  type lmi_con = {
    dim : int,                      (* Symmetric matrix dimension `d >= 1`. *)
    f0 : Tensor.f64,                (* Constant symmetric `[d, d]` matrix `F_0`. *)
    fi : (int * Tensor.f64) list    (* Linear symmetric `[d, d]` coefficient matrices `(varIdx, F_i)`. *)
  }

  (* Bilinear matrix inequality `F_0 + sum_i x_i F_i + sum_{i,j} x_i x_j B_{ij} >= 0` (PSD). *)
  type bmi_con = {
    dim : int,                            (* Symmetric matrix dimension `d >= 1`. *)
    f0 : Tensor.f64,                      (* Constant symmetric `[d, d]` matrix `F_0`. *)
    fi : (int * Tensor.f64) list,         (* Linear symmetric `[d, d]` matrices `(varIdx, F_i)`. *)
    bij : (int * int * Tensor.f64) list   (* Bilinear symmetric `[d, d]` matrices `(i, j, B_{ij})`. *)
  }

  (* Dual-form LMI-SDP problem: `sense (c^T x + objOffset)` s.t. LMIs, linear bounds, and box bounds. *)
  type lmi_problem = {
    sense : sense,                        (* Optimization direction (`Minimize` or `Maximize`). *)
    c : RealVector.vector,                (* Linear objective vector of length `n`. *)
    objOffset : real,                     (* Constant additive objective term. *)
    lmis : lmi_con list,                  (* List of linear matrix inequality constraints `G_k(x) >= 0`. *)
    a : SparseMat.f64 option,             (* Optional linear constraint matrix `A`. *)
    rowLower : RealVector.vector option,  (* Optional row lower bounds. *)
    rowUpper : RealVector.vector option,  (* Optional row upper bounds. *)
    colLower : RealVector.vector,         (* Variable lower bounds of length `n`. *)
    colUpper : RealVector.vector          (* Variable upper bounds of length `n`. *)
  }

  (* General BMI-SDP problem solved by PENNON-style generalized augmented Lagrangian. *)
  type bmi_problem = {
    sense : sense,                        (* Optimization direction (`Minimize` or `Maximize`). *)
    h : SparseMat.f64 option,             (* Optional quadratic objective Hessian `H` (`0.5 x^T H x`). *)
    c : RealVector.vector,                (* Linear objective vector of length `n`. *)
    objOffset : real,                     (* Constant additive objective term. *)
    bmis : bmi_con list,                  (* List of linear or bilinear matrix inequalities `G_k(x) >= 0`. *)
    a : SparseMat.f64 option,             (* Optional linear constraint matrix `A`. *)
    rowLower : RealVector.vector option,  (* Optional row lower bounds. *)
    rowUpper : RealVector.vector option,  (* Optional row upper bounds. *)
    colLower : RealVector.vector,         (* Variable lower bounds of length `n`. *)
    colUpper : RealVector.vector,         (* Variable upper bounds of length `n`. *)
    x0 : RealVector.vector option         (* Optional initial point `x0` (defaults to midpoint/zero). *)
  }

  (* Configuration options for primal-dual SDP IPM and PENNON BMI-SDP solvers. *)
  type options = {
    direction : direction, (* IPM search direction (`Hkm` or `NesterovTodd`). *)
    tolFeas : real,        (* Primal and dual feasibility tolerance (`> 0.0`). *)
    tolGap : real,         (* Relative primal-dual gap / complementarity tolerance (`> 0.0`). *)
    maxIter : int,         (* Maximum IPM or PENNON outer iterations (`> 0`). *)
    initPenalty : real,    (* Initial PENNON matrix barrier penalty `p > 0.0`. *)
    limits : OptLimits.t   (* Pre-allocation dimension, SDP block, and iteration limits. *)
  }

  (* Primal-dual solution of a standard block-diagonal SDP with exact PSD certificates. *)
  type solution = {
    status : status,          (* Solver termination status. *)
    primalObj : real,         (* Primal objective `sum_k <C_k, X_k>`. *)
    dualObj : real,           (* Dual objective `b^T y`. *)
    xBlocks : Tensor.f64 list,(* Primal PSD/diagonal blocks `X_k`. *)
    y : RealVector.vector,    (* Dual multiplier vector `y` of length `m`. *)
    zBlocks : Tensor.f64 list,(* Dual slack PSD/diagonal blocks `Z_k`. *)
    primalRes : real,         (* Relative primal equality residual `||b - A(X)|| / (1 + ||b||)`. *)
    dualRes : real,           (* Relative dual slack residual `||C - Z - A^*(y)||_F / (1 + ||C||_F)`. *)
    dualityGap : real,        (* Relative primal-dual objective gap. *)
    minEigX : real,           (* Minimum eigenvalue across all primal blocks `X_k`. *)
    minEigZ : real,           (* Minimum eigenvalue across all dual blocks `Z_k`. *)
    iterations : int          (* Total IPM iterations performed. *)
  }

  (* Solution record for dual-form LMI-SDP (`solveLmi`) and BMI-SDP (`solveBmi`). *)
  type bmi_solution = {
    status : status,            (* Solver termination status. *)
    objVal : real,              (* Objective value at `x`. *)
    x : RealVector.vector,      (* Optimal decision vector of length `n`. *)
    matrixSlacks : Tensor.f64 list, (* Evaluated matrix constraints `G_k(x)` at `x`. *)
    matrixDuals : Tensor.f64 list,  (* Dual PSD multiplier matrices `U_k >= 0` for each `G_k(x) >= 0`. *)
    minEig : real,              (* Minimum eigenvalue across all `G_k(x)` (`>= -tol` at feasibility). *)
    primalRes : real,           (* Primal constraint/eigenvalue feasibility violation. *)
    dualRes : real,             (* Lagrangian gradient stationarity residual. *)
    dualityGap : real,          (* Matrix complementarity `sum_k |<U_k, G_k(x)>| / (1 + |objVal|)`. *)
    iterations : int            (* Total solver iterations performed. *)
  }

  (* Default SDP options (`NesterovTodd`, `tolFeas = 1e~7`, `tolGap = 1e~7`, `maxIter = 100`, `initPenalty = 1.0`). *)
  val defaultOptions : options

  (* `solve opts prob` solves standard block-diagonal SDP `prob` via primal-dual HKM or Nesterov-Todd IPM.

     Equivalents: NAG `e04sv`; `SDPA`; `SDPT3`.

     Raises: `OptError.Error` (`InvalidConfig`, `InvalidModel`, `ShapeMismatch`, `NonFiniteInput`, or `LimitExceeded`). *)
  val solve : options -> problem -> solution

  (* `solveLmi opts prob` converts dual-form LMI-SDP `prob` into standard block-diagonal SDP and solves it via `solve`.

     Equivalents: NAG `e04sv`.

     Raises: `OptError.Error` on invalid shapes, bounds, non-finite inputs, or limits. *)
  val solveLmi : options -> lmi_problem -> bmi_solution

  (* `solveBmi opts prob` solves linear or bilinear matrix inequality problem `prob` via PENNON augmented Lagrangian.

     Equivalents: NAG `e04sv` (Stingl-Kocvara PENNON).

     Raises: `OptError.Error` on invalid shapes, bounds, non-finite inputs, or limits. *)
  val solveBmi : options -> bmi_problem -> bmi_solution
end
