(* Resource caps and solver budgets for `lib/graph`.

   Area: Mathematics, time, and finance

   Equivalents: `NetworkX` / `igraph` graph size guards; `Boost.Graph` resource bounds. *)
signature GRAPH_LIMITS =
sig
  (* Resource limits enforced by graph constructors, planarizers, and solvers. *)
  type limits = {
    maxNodes : int,
    maxEdges : int,
    maxCrossings : int,
    maxIsoStates : int,
    exactBudget : {maxNodes : int, maxSteps : int, maxPivots : int}
  }

  (* Canonical alias for `limits` matching `<Lib>Limits.t`. *)
  type t = limits

  (* Default resource limits permitting large networks while bounding runaway allocations.

     Example: `#maxNodes defaultLimits > 0 andalso #maxEdges defaultLimits > 0` *)
  val defaultLimits : limits

  (* Canonical default resource limits (`defaultLimits`). *)
  val default : t

  (* Tighter resource limits suitable for untrusted inputs or small-heap VMs. *)
  val strict : t

  (* Generous resource limits for large trusted graphs. *)
  val unlimited : t

  (* `validate lim` verifies that every field in `lim` is non-negative.

     Raises: `GraphError.GraphError` with `InvalidArgument` if any cap is negative. *)
  val validate : limits -> unit

  (* `checkNodes (lim, n)` verifies `0 <= n <= #maxNodes lim`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0` or `LimitExceeded` if `n > #maxNodes lim`. *)
  val checkNodes : limits * int -> unit

  (* `checkEdges (lim, m)` verifies `0 <= m <= #maxEdges lim`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `m < 0` or `LimitExceeded` if `m > #maxEdges lim`. *)
  val checkEdges : limits * int -> unit
end
