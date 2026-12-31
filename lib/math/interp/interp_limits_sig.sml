(* Pre-allocation and solver resource bounds shared across `lib/math/interp`
   to guard against oversized grids, knot bombs, and runaway iterations.

   Area: Numerical computing and statistics

   Equivalents: `TensorLimits`; `SparseLimits`.

   See also: `INTERP_ERROR` *)
signature INTERP_LIMITS =
sig
  (* Pre-allocation and iteration bounds for interpolation and fitting routines. *)
  type t = {
    maxNodes : int,        (* Maximum allowed number of sample nodes or sites. *)
    maxDim : int,          (* Maximum allowed spatial dimension for gridded or scattered data. *)
    maxDegree : int,       (* Maximum allowed polynomial, spline, or rational degree. *)
    maxKnots : int,        (* Maximum allowed number of spline knots per axis. *)
    maxIter : int,         (* Maximum allowed iterations for smoothing, Remez, AAA, or QP solvers. *)
    maxCells : IntInf.int  (* Maximum allowed total grid cells or tensor entries. *)
  }

  (* Default resource bounds suitable for general scientific computing workloads. *)
  val default : t

  (* Conservative resource bounds safe under tight 16 MiB fixed-heap budgets. *)
  val strict : t

  (* Generous positive resource bounds for trusted large-scale problems. *)
  val unlimited : t

  (* `validate lim` verifies that every field in `lim` is strictly positive.

     Raises: `InterpError.Error` with `InterpError.LimitExceeded` if any bound is non-positive. *)
  val validate : t -> unit
end
