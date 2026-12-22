(* Resource caps and numerical tolerances for `lib/graphviz` layout,
   routing, overlap-removal, and rendering engines.

   Area: Graphics *)
signature GRAPHVIZ_LIMITS =
sig
  (* ---- Types ---- *)

  (* Resource limits and numerical tolerances enforced across graph layout engines. *)
  type limits = {
    maxNodes : int,
    maxEdges : int,
    maxDummyNodes : int,
    maxQuadtreeDepth : int,
    maxCrossings : int,
    maxIterations : int,
    minSoftening : real
  }

  (* ---- Defaults and validation ---- *)

  (* Default resource limits permitting large layouts while preventing unbounded work.

     Example: `#maxQuadtreeDepth defaultLimits = 32 andalso Real.== (#minSoftening defaultLimits, 1.0e~4)` *)
  val defaultLimits : limits

  (* `validate lim` checks that all integer limits are non-negative and `minSoftening` is finite and positive.

     Raises: `GraphError.GraphError` with `InvalidArgument` if any limit or tolerance is invalid.

     Example: `(validate defaultLimits; true)` *)
  val validate : limits -> unit

  (* `checkNodes (lim, n)` verifies `0 <= n <= #maxNodes lim`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `n < 0` or `LimitExceeded` if `n > #maxNodes lim`.

     Example: `(checkNodes (defaultLimits, 10); true)` *)
  val checkNodes : limits * int -> unit

  (* `checkEdges (lim, m)` verifies `0 <= m <= #maxEdges lim`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `m < 0` or `LimitExceeded` if `m > #maxEdges lim`.

     Example: `(checkEdges (defaultLimits, 20); true)` *)
  val checkEdges : limits * int -> unit

  (* `checkDummyNodes (lim, d)` verifies `0 <= d <= #maxDummyNodes lim`.

     Raises: `GraphError.GraphError` with `InvalidArgument` if `d < 0` or `LimitExceeded` if `d > #maxDummyNodes lim`.

     Example: `(checkDummyNodes (defaultLimits, 5); true)` *)
  val checkDummyNodes : limits * int -> unit
end
