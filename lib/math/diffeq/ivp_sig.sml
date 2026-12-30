(* Initial-value ODE solvers: explicit RK23/RK45/DOP853, variable-order Adams
   (1-12), stiff BDF (1-5), L-stable RadauIIA5, and symplectic integrators.

   Supports pluggable dense, banded, sparse, and matrix-free Newton-Krylov
   GMRES Jacobians, constant or state-dependent mass matrices `M(t, y) y' =
   f(t, y)`, continuous C1 dense output, and Brent-localized multi-event
   detection.

   Area: Numerical computing and statistics

   Equivalents: NAG Mark 31.1 `D02` (`d02cj`, `d02ej`, `d02nb`, `d02nc`,
   `d02ne`, `d02pe`, `d02pv`, `d02qf`); SciPy `scipy.integrate.solve_ivp`
   (`RK23`, `RK45`, `DOP853`, `BDF`, `Radau`); Hairer-Wanner `DOP853`/`RADAU5`. *)
signature IVP =
sig
  (* ---- Method, Jacobian, mass-matrix, and event types ---- *)

  (* Time-integration algorithm for initial-value problems. *)
  datatype method =
      RK23             (* Bogacki-Shampine 3(2) explicit Runge-Kutta with cubic Hermite dense output. *)
    | RK45             (* Dormand-Prince 5(4) FSAL explicit Runge-Kutta with 4th-order dense output. *)
    | DOP853           (* Hairer-Norsett-Wanner 12-stage 8(5,3) explicit RK with 7th-order dense output and stiffness check. *)
    | Adams            (* Variable-order (1-12) variable-step Adams-Bashforth-Moulton predictor-corrector. *)
    | Bdf              (* Variable-order (1-5) stiff BDF with Jacobian reuse and pluggable linear solvers. *)
    | RadauIIA5        (* Hairer-Wanner 3-stage 5th-order L-stable implicit Radau IIA with complex-block Newton. *)
    | StormerVerlet    (* Second-order symplectic leapfrog integrator for canonical `(q, p)` coordinates. *)
    | Yoshida4         (* Fourth-order Ruth-Forest-Yoshida symplectic integrator for canonical `(q, p)` coordinates. *)
    | ImplicitMidpoint (* Second-order A-stable symplectic implicit midpoint Gauss-Legendre integrator. *)

  (* Structure and evaluation strategy for the RHS Jacobian `df/dy`. *)
  datatype jacobian =
      FiniteDiffDense                                                                         (* Dense column finite-difference Jacobian. *)
    | FiniteDiffBanded of {ml : int, mu : int}                                                (* Curtis-Powell-Reid banded FD Jacobian with bandwidths `(ml, mu)`. *)
    | FiniteDiffSparse of SparseMat.bool_t                                                    (* Graph-colored sparse FD Jacobian over boolean sparsity pattern. *)
    | AnalyticDense of real * RealVector.vector -> Tensor.f64                                 (* User-supplied dense `[n, n]` Jacobian callback. *)
    | AnalyticBanded of {ml : int, mu : int, eval : real * RealVector.vector -> Tensor.f64}   (* User-supplied banded `[ml + mu + 1, n]` Jacobian callback. *)
    | AnalyticSparse of real * RealVector.vector -> SparseMat.f64                             (* User-supplied sparse `n x n` Jacobian callback. *)
    | MatrixFreeJvp of {
        jvp : real * RealVector.vector * RealVector.vector -> RealVector.vector,
        precond : (real * RealVector.vector * real -> RealVector.vector -> RealVector.vector) option
      }                                                                                       (* Matrix-free directional derivative `J(t, y) v` solved via `SparseKrylov.gmres`. *)

  (* Mass matrix `M(t, y)` in `M(t, y) y' = f(t, y)`. *)
  datatype mass_matrix =
      MassIdentity                                              (* Standard explicit form `y' = f(t, y)`. *)
    | MassConstantDense of Tensor.f64                           (* Constant dense `[n, n]` mass matrix `M`. *)
    | MassConstantSparse of SparseMat.f64                       (* Constant sparse `n x n` mass matrix `M`. *)
    | MassStateDense of real * RealVector.vector -> Tensor.f64  (* State-dependent dense `[n, n]` mass matrix `M(t, y)`. *)
    | MassStateSparse of real * RealVector.vector -> SparseMat.f64 (* State-dependent sparse `n x n` mass matrix `M(t, y)`. *)

  (* Zero-crossing direction filter for root/event detection. *)
  datatype event_direction =
      Rising  (* Trigger only when event function crosses from negative to positive. *)
    | Falling (* Trigger only when event function crosses from positive to negative. *)
    | Both    (* Trigger on zero crossings in either direction. *)

  (* Named root/event specification monitored continuously along the trajectory. *)
  type event_spec = {
    name : string,
    g : real * RealVector.vector -> real,
    direction : event_direction,
    terminal : bool
  }

  (* Localized root/event occurrence along the integrated trajectory. *)
  type event_hit = {
    name : string,
    index : int,
    t : real,
    y : RealVector.vector
  }

  (* Termination status of an IVP integration. *)
  datatype status =
      Completed                 (* Integration reached `t1` within tolerances. *)
    | TerminatedByEvent of string (* Integration halted cleanly at a terminal event of the given name. *)
    | StepLimitReached          (* Step budget was exhausted before reaching `t1`. *)
    | StepUnderflow             (* Adaptive step size dropped below `minStep`. *)
    | ConvergenceFailed         (* Implicit Newton or functional corrector failed to converge. *)
    | StiffnessDetected         (* Explicit stiffness detector (`DOP853`) flagged stiffness when `stiffCheck = true`. *)

  (* Execution counters recorded during an IVP solve. *)
  type stats = {
    stepsAccepted : int,
    stepsRejected : int,
    rhsEvals : int,
    jacEvals : int,
    luDecomps : int,
    linearSolves : int
  }

  (* Configuration options for `solve`. *)
  type options = {
    method : method,
    rtol : real,
    atol : real,
    atolVec : RealVector.vector option,
    initialStep : real option,
    minStep : real,
    maxStep : real option,
    maxOrder : int option,
    stiffCheck : bool,
    limits : DiffEqLimits.t option
  }

  (* Immutable trajectory, C1 dense-output interpolant, events, and counters. *)
  type solution = {
    status : status,
    method : method,
    t0 : real,
    tEnd : real,
    ts : RealVector.vector,
    ys : RealVector.vector vector,
    eval : real -> RealVector.vector,
    events : event_hit vector,
    stats : stats
  }

  (* Default IVP options (`RK45`, `rtol = 1e-6`, `atol = 1e-9`, `minStep = 1e-14`, `stiffCheck = false`). *)
  val defaultOptions : options

  (* `methodName m` returns the canonical human-readable name of solver method `m`. *)
  val methodName : method -> string

  (* `statusName s` returns the canonical human-readable name of termination status `s`. *)
  val statusName : status -> string

  (* `solve opts prob` integrates `M(t, y) y' = rhs (t, y)` from `t0` to `t1` starting at `y0`.

     Returns discrete accepted states, a continuous C1 dense-output interpolant
     `eval`, Brent-localized `events`, and diagnostic `stats`.

     Raises: `DiffEqError.Error` on invalid options, mismatched dimensions,
     non-finite inputs, singular Jacobians, or violated `DiffEqLimits.t` bounds. *)
  val solve : options -> {
    rhs : real * RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    y0 : RealVector.vector,
    jacobian : jacobian,
    mass : mass_matrix,
    events : event_spec list
  } -> solution

  (* `solveHamiltonian spec` integrates separable Hamiltonian dynamics `q' = dq p`, `p' = dp q` symplectically.

     Supports `StormerVerlet` (2nd order) and `Yoshida4` (4th order) with fixed
     step size `step` and cubic Hermite C1 dense output.

     Raises: `DiffEqError.Error` if `method` is not symplectic, dimensions
     mismatch, `step <= 0.0`, or resource limits are exceeded. *)
  val solveHamiltonian : {
    dq : RealVector.vector -> RealVector.vector,
    dp : RealVector.vector -> RealVector.vector,
    t0 : real,
    t1 : real,
    q0 : RealVector.vector,
    p0 : RealVector.vector,
    step : real,
    method : method,
    limits : DiffEqLimits.t option
  } -> solution
end
