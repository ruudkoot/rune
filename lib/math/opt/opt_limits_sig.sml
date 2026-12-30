(* Pre-allocation and solver resource bounds shared across `lib/math/opt`
   and `lib/math/opt/io` to guard against oversized models, codec bombs,
   and runaway solver iterations.

   Area: Numerical computing and statistics

   Equivalents: `SparseLimits`; `TensorLimits`.

   See also: `OPT_ERROR` *)
signature OPT_LIMITS =
sig
  (* Pre-allocation and solver iteration bounds for optimization routines. *)
  type t = {
    maxVars : int,         (* Maximum allowed number of decision variables. *)
    maxCons : int,         (* Maximum allowed number of constraints across all classes. *)
    maxNnz : int,          (* Maximum allowed structural nonzeros in constraint or Hessian matrices. *)
    maxSdpDim : int,       (* Maximum allowed dimension of any single semidefinite matrix block. *)
    maxIter : int,         (* Maximum allowed simplex, IPM, active-set, or ADMM iterations. *)
    maxFuncEvals : int,    (* Maximum allowed nonlinear function or derivative evaluations. *)
    maxBbNodes : int,      (* Maximum allowed branch-and-bound tree nodes. *)
    maxBytes : IntInf.int  (* Maximum allowed input or decompressed codec byte length. *)
  }

  (* Default resource bounds suitable for general scientific optimization workloads. *)
  val default : t

  (* Conservative resource bounds safe under tight 16 MiB fixed-heap budgets. *)
  val strict : t

  (* Generous positive resource bounds for trusted large-scale optimization problems. *)
  val unlimited : t

  (* `validate lim` verifies that every field in `lim` is strictly positive.

     Raises: `OptError.Error` with `OptError.LimitExceeded` if any bound is non-positive. *)
  val validate : t -> unit
end
