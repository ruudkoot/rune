(* Pre-allocation and solver resource bounds shared across `lib/math/pde`
   to guard against oversized 2D/3D grids, runaway refinement, and heap bombs.

   Area: Numerical computing and statistics

   Equivalents: `DiffEqLimits`; `SparseLimits`; `TensorLimits`.

   See also: `PDE_ERROR` *)
signature PDE_LIMITS =
sig
  (* Pre-allocation and iteration bounds for partial differential equation solvers. *)
  type t = {
    maxGridNodes : int,        (* Maximum allowed spatial grid nodes or DOFs. *)
    maxElements : int,         (* Maximum allowed finite elements or cells. *)
    maxTimeSteps : int,        (* Maximum allowed time steps or solver iterations. *)
    maxRefinementLevels : int, (* Maximum allowed adaptive mesh or multigrid levels. *)
    maxComponents : int,       (* Maximum allowed coupled PDE or ODE state components. *)
    maxBytes : IntInf.int      (* Maximum allowed working-memory allocation budget in bytes. *)
  }

  (* Default resource bounds suitable for general scientific computing workloads. *)
  val default : t

  (* Conservative resource bounds safe under tight 16 MiB fixed-heap budgets. *)
  val strict : t

  (* Generous positive resource bounds for trusted large-scale problems. *)
  val unlimited : t

  (* `validate lim` verifies that every field in `lim` is strictly positive.

     Raises: `PdeError.Error` with `PdeError.LimitExceeded` if any bound is non-positive. *)
  val validate : t -> unit
end
