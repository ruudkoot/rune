(* Pre-allocation and solver resource bounds shared across `lib/math/diffeq`
   to guard against blowup ODEs, oversized meshes, and runaway iterations.

   Area: Numerical computing and statistics

   Equivalents: `TensorLimits`; `SparseLimits`.

   See also: `DIFFEQ_ERROR` *)
signature DIFFEQ_LIMITS =
sig
  (* Pre-allocation and iteration bounds for differential and integral solvers. *)
  type t = {
    maxStateDim : int,    (* Maximum allowed state-vector dimension. *)
    maxSteps : int,       (* Maximum allowed integration steps for IVP or DAE solves. *)
    maxMeshNodes : int,   (* Maximum allowed mesh nodes for BVP or Sturm-Liouville solves. *)
    maxNewtonIter : int,  (* Maximum allowed nonlinear Newton iterations per step or mesh. *)
    maxQuadNodes : int,   (* Maximum allowed quadrature or grid nodes for integral equations. *)
    maxBytes : IntInf.int (* Maximum allowed working-memory allocation budget in bytes. *)
  }

  (* Default resource bounds suitable for general scientific computing workloads. *)
  val default : t

  (* Conservative resource bounds safe under tight 16 MiB fixed-heap budgets. *)
  val strict : t

  (* Generous positive resource bounds for trusted large-scale problems. *)
  val unlimited : t

  (* `validate lim` verifies that every field in `lim` is strictly positive.

     Raises: `DiffEqError.Error` with `DiffEqError.LimitExceeded` if any bound is non-positive. *)
  val validate : t -> unit
end
