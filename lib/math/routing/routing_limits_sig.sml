(* Pre-allocation and solver resource limits for vehicle routing workloads.

   Guards model builders, parsers, local search loops, and ILS iterations
   against oversized inputs and runaway memory or compute usage.

   Area: Numerical computing and statistics

   Equivalents: `OptLimits`; `GraphLimits`.

   See also: `ROUTING_ERROR` *)
signature ROUTING_LIMITS =
sig
  (* Resource bounds enforced by routing models, codecs, and solvers. *)
  type t = {
    maxNodes : int,        (* Maximum allowed number of user routing nodes. *)
    maxVehicles : int,     (* Maximum allowed number of fleet vehicles. *)
    maxDimensions : int,   (* Maximum allowed number of cumulative dimensions. *)
    maxDisjunctions : int, (* Maximum allowed number of disjunction constraints. *)
    maxLsSteps : int,      (* Maximum allowed local search move evaluations or steps. *)
    maxSolutions : int,    (* Maximum allowed improving solutions collected in a solve. *)
    maxIlsIters : int,     (* Maximum allowed iterated local search perturbation iterations. *)
    maxBytes : IntInf.int  (* Maximum allowed input or decompressed codec byte length. *)
  }

  (* Default workstation resource bounds for general routing instances. *)
  val default : t

  (* Conservative resource bounds proven safe inside a 16 MiB fixed-heap VM. *)
  val strict : t

  (* Generous positive resource bounds for trusted large-scale routing workloads. *)
  val unlimited : t

  (* `validate lim` verifies that every numeric cap in `lim` is strictly positive.

     Raises: `RoutingError.Error` with `LimitExceeded` if any cap is non-positive. *)
  val validate : t -> unit
end
