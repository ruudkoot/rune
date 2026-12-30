(* Differential-algebraic equation (DAE) solvers: Petzold DASSL / SUNDIALS IDA
   variable-order (1-5) BDF, consistent initial-condition Newton projection,
   and RadauIIA5 index-1/2/3 integration.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `D02` (`d02mv`, `d02nb`, `d02nc`, `d02ne`);
   Petzold `DASSL`; SUNDIALS `IDA`; Hairer-Wanner `RADAU5`. *)
signature DAE =
sig
  (* ---- Method, variable classification, and Jacobian types ---- *)

  (* Integration algorithm for implicit and singular mass-matrix DAEs. *)
  datatype method =
      BdfDassl  (* Petzold DASSL / SUNDIALS IDA variable-order (1-5) variable-step BDF. *)
    | RadauIIA5 (* Hairer-Wanner 3-stage 5th-order L-stable Radau IIA with index-k error scaling. *)

  (* Index classification of each state component for error control and IC projection. *)
  datatype var_kind =
      Differential (* Standard differential variable (`y'` appears explicitly; error scaling `1`). *)
    | Algebraic    (* Index-1 algebraic constraint variable (`y'` absent; optionally excluded from error norm). *)
    | Index2       (* Index-2 constraint variable (scaled by `h` in Radau IIA error estimation). *)
    | Index3       (* Index-3 constraint variable (scaled by `h^2` in Radau IIA error estimation). *)

  (* Jacobian pencil `G = dF/dy + cj * dF/dy'` for implicit DAEs `F(t, y, y') = 0`. *)
  datatype jacobian =
      DaeFiniteDiffDense                                                                         (* Dense finite-difference Jacobian pencil. *)
    | DaeFiniteDiffBanded of {ml : int, mu : int}                                                (* Curtis-Powell-Reid banded FD Jacobian pencil. *)
    | DaeFiniteDiffSparse of SparseMat.bool_t                                                    (* Graph-colored sparse FD Jacobian pencil. *)
    | DaeAnalyticDense of real * RealVector.vector * RealVector.vector * real -> Tensor.f64      (* User-supplied dense `[n, n]` pencil `(t, y, yp, cj) -> dF/dy + cj * dF/dy'`. *)
    | DaeAnalyticSparse of real * RealVector.vector * RealVector.vector * real -> SparseMat.f64  (* User-supplied sparse `n x n` pencil `(t, y, yp, cj) -> dF/dy + cj * dF/dy'`. *)

  (* Result of Brown-Hindmarsh-Petzold consistent initial-condition projection. *)
  type ic_result = {
    y0 : RealVector.vector,
    yp0 : RealVector.vector,
    residualNorm : real,
    iterations : int,
    converged : bool
  }

  (* Configuration options for DAE integration. *)
  type options = {
    method : method,
    rtol : real,
    atol : real,
    atolVec : RealVector.vector option,
    initialStep : real option,
    minStep : real,
    maxStep : real option,
    maxOrder : int option,
    excludeAlgebraic : bool,
    computeConsistentIC : bool,
    limits : DiffEqLimits.t option
  }

  (* Immutable DAE trajectory, C1 dense-output state and derivative interpolants, and stats. *)
  type solution = {
    status : Ivp.status,
    method : method,
    t0 : real,
    tEnd : real,
    ts : RealVector.vector,
    ys : RealVector.vector vector,
    yps : RealVector.vector vector,
    eval : real -> RealVector.vector,
    evalDeriv : real -> RealVector.vector,
    events : Ivp.event_hit vector,
    stats : Ivp.stats
  }

  (* Default DAE options (`BdfDassl`, `rtol = 1e-6`, `atol = 1e-9`, `excludeAlgebraic = true`, `computeConsistentIC = true`). *)
  val defaultOptions : options

  (* `methodName m` returns the canonical human-readable name of DAE method `m`. *)
  val methodName : method -> string

  (* `solveConsistentIC spec` projects `(y0, yp0)` onto the consistent manifold `F(t0, y0, yp0) = 0`.

     Holds `Differential` components of `y0` fixed while solving for their
     derivatives `yp0` together with algebraic (`Algebraic`, `Index2`,
     `Index3`) state components via damped Newton iteration.

     Raises: `DiffEqError.Error` on dimension mismatch, non-finite values,
     singular Jacobian, or resource limit violation. *)
  val solveConsistentIC : {
    residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    t0 : real,
    y0 : RealVector.vector,
    yp0 : RealVector.vector,
    varKinds : var_kind vector,
    jacobian : jacobian,
    tol : real,
    limits : DiffEqLimits.t option
  } -> ic_result

  (* `solve opts prob` integrates implicit DAE `F(t, y, y') = 0` from `t0` to `t1`.

     Automatically projects initial conditions when `computeConsistentIC = true`
     and supports dense output and Brent-localized event detection.

     Raises: `DiffEqError.Error` on invalid configuration, inconsistent initial
     state, singular Jacobian, non-finite evaluations, or exceeded limits. *)
  val solve : options -> {
    residual : real * RealVector.vector * RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    yp0 : RealVector.vector,
    varKinds : var_kind vector option,
    jacobian : jacobian,
    events : Ivp.event_spec list
  } -> solution

  (* `solveMassMatrix opts prob` integrates singular mass-matrix DAE `M y' = f(t, y)` of index 1, 2, or 3.

     Supports both `RadauIIA5` (with Hairer-Wanner `h^(k-1)` error scaling on
     `Index2` and `Index3` components) and `BdfDassl`.

     Raises: `DiffEqError.Error` on dimension mismatch, invalid options,
     non-finite inputs, singular iteration pencil, or exceeded limits. *)
  val solveMassMatrix : options -> {
    mass : Tensor.f64,
    rhs : real * RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    varKinds : var_kind vector option,
    jacobian : Ivp.jacobian,
    events : Ivp.event_spec list
  } -> solution
end
