(* Resource caps and solver budgets for `lib/graph`.

   Area: Mathematics, time, and finance *)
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

  (* Default resource limits permitting large networks while bounding runaway allocations.

     Example: `#maxNodes defaultLimits > 0 andalso #maxEdges defaultLimits > 0` *)
  val defaultLimits : limits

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
