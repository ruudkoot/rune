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

  val defaultLimits : limits = {
    maxNodes = 2000000,
    maxEdges = 10000000,
    maxCrossings = 2000000,
    maxIsoStates = 1000000,
    exactBudget = {maxNodes = 100000, maxSteps = 1000000, maxPivots = 100000}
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
