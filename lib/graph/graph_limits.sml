(* Resource caps and solver budgets for `lib/graph`.

   Implements: GRAPH_LIMITS *)
structure GraphLimits :> GRAPH_LIMITS =
struct
  type limits = {
    maxNodes : int,
    maxEdges : int,
    maxCrossings : int,
    maxIsoStates : int,
    exactBudget : {maxNodes : int, maxSteps : int, maxPivots : int}
  }

  type t = limits

  val defaultLimits : limits = {
    maxNodes = 2000000,
    maxEdges = 10000000,
    maxCrossings = 2000000,
    maxIsoStates = 1000000,
    exactBudget = {maxNodes = 100000, maxSteps = 1000000, maxPivots = 100000}
  }

  val default : t = defaultLimits

  val strict : t = {
    maxNodes = 50000,
    maxEdges = 250000,
    maxCrossings = 50000,
    maxIsoStates = 25000,
    exactBudget = {maxNodes = 4096, maxSteps = 50000, maxPivots = 4096}
  }

  val unlimited : t = {
    maxNodes = 200000000,
    maxEdges = 500000000,
    maxCrossings = 200000000,
    maxIsoStates = 100000000,
    exactBudget = {maxNodes = 10000000, maxSteps = 100000000, maxPivots = 10000000}
  }

  fun validate (lim : limits) =
    let
      val eb = #exactBudget lim
    in
      if #maxNodes lim < 0 orelse #maxEdges lim < 0
         orelse #maxCrossings lim < 0 orelse #maxIsoStates lim < 0
         orelse #maxNodes eb < 0 orelse #maxSteps eb < 0 orelse #maxPivots eb < 0
      then GraphError.fail (GraphError.InvalidArgument, "negative graph limit")
      else ()
    end

  fun checkNodes (lim : limits, n : int) =
    let
      val () = validate lim
    in
      if n < 0 then
        GraphError.fail (GraphError.InvalidArgument, "negative node count")
      else if n > #maxNodes lim then
        GraphError.fail (GraphError.LimitExceeded,
          "node count " ^ Int.toString n ^ " exceeds maxNodes " ^ Int.toString (#maxNodes lim))
      else ()
    end

  fun checkEdges (lim : limits, m : int) =
    let
      val () = validate lim
    in
      if m < 0 then
        GraphError.fail (GraphError.InvalidArgument, "negative edge count")
      else if m > #maxEdges lim then
        GraphError.fail (GraphError.LimitExceeded,
          "edge count " ^ Int.toString m ^ " exceeds maxEdges " ^ Int.toString (#maxEdges lim))
      else ()
    end
end
