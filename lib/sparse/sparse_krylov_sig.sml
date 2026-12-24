(* Matrix-free Krylov iterative solvers for SPD, symmetric/Hermitian indefinite,
   general non-symmetric, and rectangular damped least-squares systems over
   `'a LinearOp.t` across `F64`, `F32`, `C128`, and `C64`.

   External equivalents: SciPy scipy.sparse.linalg (`cg`, `minres`, `gmres`,
   `lgmres`, `bicgstab`, `qmr`, `tfqmr`, `cgs`, `lsqr`, `lsmr`), PETSc KSP,
   Julia Krylov.jl, Trilinos Belos.

   Area: Mathematics, time, and finance *)
signature SPARSE_KRYLOV =
sig
  (* Termination status reported in `'a solve_result`. *)
  datatype stop_reason =
      Converged           (* Residual tolerance reached (`||r||_2 <= max(rtol * ||b||_2, atol)`). *)
    | MaxIterReached      (* Maximum iteration budget exhausted without reaching target tolerance. *)
    | Breakdown of string (* Krylov recurrence encountered zero pivot, orthogonalization, or breakdown. *)
    | Stagnated           (* Solver step length or residual update stalled without further progress. *)
    | NonFinite           (* Operator or preconditioner evaluation produced non-finite values. *)

  (* Result record returned by all Krylov linear and least-squares solvers. *)
  type 'a solve_result = {
    solution : 'a Tensor.t,   (* Final solution vector `[n]`. *)
    residualNorm : real,      (* Final Euclidean residual norm `||b - A x||_2`. *)
    relativeResidual : real,  (* Final relative residual `||b - A x||_2 / ||b||_2` (`0.0` if `b = 0`). *)
    iterations : int,         (* Total iterations or matrix-vector cycles performed. *)
    converged : bool,         (* `true` iff `reason = Converged`. *)
    reason : stop_reason,     (* Structured termination reason. *)
    history : real vector     (* Residual norm trace recorded at initial state and each iteration. *)
  }

  (* Side on which an optional preconditioner `M^-1` is applied. *)
  datatype precond_side =
      Left   (* Solve `M^-1 A x = M^-1 b`. *)
    | Right  (* Solve `A M^-1 u = b`, `x = M^-1 u`. *)
    | Split  (* Apply split preconditioning when supported, else left preconditioning. *)

  (* Solver configuration options controlling tolerances, restarts, subspaces, damping, and callbacks. *)
  type options = {
    rtol : real,                        (* Relative residual tolerance `>= 0.0`. *)
    atol : real,                        (* Absolute residual tolerance `>= 0.0`. *)
    maxIter : int,                      (* Maximum iteration limit `>= 0`. *)
    restart : int,                      (* Restart Krylov subspace dimension `m >= 1` for GMRES/FGMRES/LGMRES. *)
    outerK : int,                       (* Number of error-approximation vectors `>= 0` retained by LGMRES. *)
    s : int,                            (* Shadow space dimension `s >= 1` for `idrS`. *)
    ell : int,                          (* Polynomial degree `ell >= 1` for `bicgstabL`. *)
    damp : real,                        (* Tikhonov damping parameter `>= 0.0` for `lsqr` and `lsmr`. *)
    btol : real,                        (* Data error tolerance `>= 0.0` for `lsqr` and `lsmr`. *)
    conlim : real,                      (* Condition-number limit `>= 0.0` for `lsqr` and `lsmr`. *)
    precondSide : precond_side,         (* Preconditioning side (`Left`, `Right`, or `Split`). *)
    callback : (int * real -> unit) option (* Optional per-iteration `(iter, residualNorm)` monitor. *)
  }

  (* Default solver options (`rtol = 1e-8`, `atol = 0.0`, `maxIter = 1000`, `restart = 30`, `outerK = 3`, `s = 4`, `ell = 2`). *)
  val defaultOptions : options

  (* ---- Symmetric / Hermitian Solvers ---- *)

  (* `cg opts args` solves SPD or HPD system `A x = b` via Preconditioned Conjugate Gradient.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val cg : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `minres opts args` solves symmetric or Hermitian indefinite system `A x = b` via MINRES.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val minres : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `symmlq opts args` solves symmetric or Hermitian indefinite system `A x = b` via SYMMLQ.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val symmlq : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* ---- General Non-Symmetric Solvers ---- *)

  (* `gmres opts args` solves general `A x = b` via restarted Arnoldi GMRES with 2-pass MGS reorthogonalization.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val gmres : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `fgmres opts args` solves `A x = b` via Flexible GMRES supporting variable right preconditioners.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val fgmres : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `lgmres opts args` solves `A x = b` via LGMRES augmenting restart subspaces with `outerK` error vectors.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val lgmres : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `bicgstab opts args` solves `A x = b` via Van der Vorst BiCGSTAB.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val bicgstab : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `bicgstabL opts args` solves `A x = b` via Sleijpen-Fokkema BiCGSTAB(ell) for `ell >= 1`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val bicgstabL : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `tfqmr opts args` solves `A x = b` via transpose-free QMR (`TFQMR`).

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val tfqmr : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `qmr opts args` solves `A x = b` via two-sided Lanczos QMR requiring `LinearOp.rmatvec`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, `NonFiniteInput`, or `UnsupportedOperation`). *)
  val qmr : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `idrS opts args` solves `A x = b` via Induced Dimension Reduction `IDR(s)` for `s >= 1`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val idrS : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `cgs opts args` solves `A x = b` via Conjugate Gradient Squared (`CGS`).

     Raises: `SparseError.SparseError` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val cgs : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* ---- Least-Squares & Rectangular Solvers ---- *)

  (* `lsqr opts args` solves damped least-squares `min ||A x - b||_2^2 + damp^2 ||x||_2^2` via Golub-Kahan.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, `InvalidOption`,
     `NonFiniteInput`, or `UnsupportedOperation`). *)
  val lsqr : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result

  (* `lsqrWithStats opts args` runs `lsqr` and also returns column standard errors, `anorm`, `acond`, and `xnorm`.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, `InvalidOption`,
     `NonFiniteInput`, or `UnsupportedOperation`). *)
  val lsqrWithStats : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> {
    result : 'a solve_result,
    stdError : Tensor.f64,
    anorm : real,
    acond : real,
    xnorm : real
  }

  (* `lsmr opts args` solves damped least-squares minimizing `||A^H r||_2` monotonically.

     Raises: `SparseError.SparseError` (`InvalidDtype`, `DimensionMismatch`, `InvalidOption`,
     `NonFiniteInput`, or `UnsupportedOperation`). *)
  val lsmr : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a solve_result
end
