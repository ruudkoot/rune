(* Pure immutable step-state reverse-communication Krylov linear solvers
   matching NAG Mark 31.1 Chapter `F11` (`f11bd`/`f11be`/`f11bf`,
   `f11gd`/`f11ge`/`f11gf`, `f11br`/`f11bs`, `f11gr`/`f11gs`).

   Provides resumable, mutation-free state machines for `Cg`, `Symmlq`,
   `Minres`, `Rgmres`, `Cgs`, `BiCgStabL`, and `Tfqmr` across `F64`, `F32`,
   `C128`, and `C64` with NAG monitoring and configurable termination norms.

   Equivalents: NAG Mark 31.1 `F11` (`f11bd`, `f11be`, `f11bf`, `f11gd`,
   `f11ge`, `f11gf`); `SparseKrylov`.

   Area: Numerical computing and statistics *)
signature SPARSE_KRYLOV_REV =
sig
  (* Iterative Krylov algorithm selected for reverse-communication stepping. *)
  datatype method =
      Cg         (* Preconditioned Conjugate Gradient for SPD / HPD systems (`f11gd`). *)
    | Symmlq     (* Preconditioned SYMMLQ for symmetric / Hermitian indefinite systems (`f11gd`). *)
    | Minres     (* Preconditioned MINRES for symmetric / Hermitian indefinite systems. *)
    | Rgmres     (* Restarted GMRES(`restart`) for general non-symmetric systems (`f11bd`). *)
    | Cgs        (* Conjugate Gradient Squared for general non-symmetric systems (`f11bd`). *)
    | BiCgStabL  (* Sleijpen-Fokkema Bi-CGSTAB(`ell`) for general non-symmetric systems (`f11bd`). *)
    | Tfqmr      (* Transpose-Free Quasi-Minimal Residual for general non-symmetric systems (`f11bd`). *)

  (* Termination norm selector matching NAG `F11` `inorm` choices. *)
  datatype norm_type =
      NormL1    (* `l1` vector norm `||r||_1`. *)
    | NormL2    (* Euclidean `l2` vector norm `||r||_2` (default). *)
    | NormLInf  (* Maximum `linf` vector norm `||r||_inf`. *)

  (* Configuration record controlling reverse-communication Krylov stepping. *)
  type options = {
    method : method,                         (* Krylov method (`Cg`, `Symmlq`, `Minres`, `Rgmres`, `Cgs`, `BiCgStabL`, or `Tfqmr`). *)
    rtol : real,                             (* Relative residual tolerance `>= 0.0`. *)
    atol : real,                             (* Absolute residual tolerance `>= 0.0`. *)
    maxIter : int,                           (* Maximum iteration budget `>= 0`. *)
    restart : int,                           (* Restart Krylov dimension `>= 1` for `Rgmres`. *)
    ell : int,                               (* Polynomial degree `>= 1` for `BiCgStabL`. *)
    usePrecond : bool,                       (* If `true`, emit `NeedPrecond` actions for `M^-1`. *)
    precondSide : SparseKrylov.precond_side, (* Preconditioning side (`Left`, `Right`, or `Split`). *)
    normType : norm_type,                    (* Norm used for convergence testing (`NormL1`, `NormL2`, or `NormLInf`). *)
    anorm : real option,                     (* Optional matrix norm `||A||` enabling NAG bound `||r|| <= rtol * (||b|| + ||A|| * ||x||)`. *)
    monitor : bool                           (* If `true`, emit `Monitor` action at each iteration (NAG `irevcm = 3`). *)
  }

  (* Opaque immutable reverse-communication solver state with zero hidden mutable globals. *)
  type 'a state

  (* Action requested of the caller by `init` and `step` (maps to NAG `irevcm`). *)
  datatype 'a action =
      NeedMatVec of {
        state : 'a state,    (* Next immutable state awaiting `MatVecResult`. *)
        input : 'a Tensor.t  (* Vector `u` for which the caller computes `v = A * u`. *)
      }
    | NeedPrecond of {
        state : 'a state,    (* Next immutable state awaiting `PrecondResult`. *)
        input : 'a Tensor.t  (* Vector `u` for which the caller computes `v = M^-1 * u`. *)
      }
    | Monitor of {
        state : 'a state,        (* Next immutable state awaiting `Continue` or `StopNow`. *)
        iteration : int,         (* Completed iteration count. *)
        solution : 'a Tensor.t,  (* Current approximate solution vector `x`. *)
        residualNorm : real      (* Current residual norm in the configured `normType`. *)
      }
    | Done of 'a SparseKrylov.solve_result  (* Terminated result record (NAG `irevcm = 4`). *)

  (* Caller response fulfilling the preceding `'a action`. *)
  datatype 'a response =
      MatVecResult of 'a Tensor.t   (* Result `v = A * u` answering `NeedMatVec`. *)
    | PrecondResult of 'a Tensor.t  (* Result `v = M^-1 * u` answering `NeedPrecond`. *)
    | Continue                      (* Resume stepping after `Monitor`. *)
    | StopNow                       (* Stop cleanly at the current iterate after `Monitor`. *)

  (* `defaultOptions m` returns default reverse-communication options for method `m`.

     Uses `rtol = 1e-8`, `atol = 0.0`, `maxIter = 1000`, `restart = 30`,
     `ell = 2`, `usePrecond = false`, `Left`, `NormL2`, `anorm = NONE`, and
     `monitor = false`. *)
  val defaultOptions : method -> options

  (* `init opts {b, x0}` validates inputs and returns the first reverse-communication action.

     Supports `F64`, `F32`, `C128`, and `C64` 1-D right-hand side vectors `b`
     and optional initial guess `x0`.

     Raises: `SparseError.Error` (`InvalidDtype`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val init : options -> {b : 'a Tensor.t, x0 : 'a Tensor.t option} -> 'a action

  (* `step st resp` advances immutable state `st` with caller response `resp` to the next action.

     Raises: `SparseError.Error` (`InvalidOption`, `InvalidDtype`, or `DimensionMismatch`)
     if `resp` does not match the pending action or has incompatible shape or dtype. *)
  val step : 'a state -> 'a response -> 'a action

  (* `run opts {a, b, x0, precond}` drives `init` and `step` to completion using `LinearOp.t` operators.

     Automatically enables `usePrecond` when `precond = SOME _`.

     Raises: `SparseError.Error` (`InvalidDtype`, `NotSquare`, `DimensionMismatch`,
     `InvalidOption`, or `NonFiniteInput`). *)
  val run : options -> {a : 'a LinearOp.t, b : 'a Tensor.t, x0 : 'a Tensor.t option, precond : 'a LinearOp.t option} -> 'a SparseKrylov.solve_result

  (* `currentIteration st` returns the current completed iteration count stored in `st`. *)
  val currentIteration : 'a state -> int

  (* `currentSolution st` returns the current approximate solution vector stored in `st`. *)
  val currentSolution : 'a state -> 'a Tensor.t

  (* `currentResidualNorm st` returns the latest residual norm recorded in `st`. *)
  val currentResidualNorm : 'a state -> real

  (* `methodOf st` returns the Krylov `method` associated with `st`. *)
  val methodOf : 'a state -> method
end
