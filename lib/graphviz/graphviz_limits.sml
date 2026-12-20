(* Resource caps and numerical tolerances for `lib/graphviz` layout,
   routing, overlap-removal, and rendering engines.

   Implements: GRAPHVIZ_LIMITS *)
structure GraphVizLimits :> GRAPHVIZ_LIMITS =
struct
  type limits = {
    maxNodes : int,
    maxEdges : int,
    maxDummyNodes : int,
    maxQuadtreeDepth : int,
    maxCrossings : int,
    maxIterations : int,
    minSoftening : real
  }

  val defaultLimits : limits = {
    maxNodes = 200000,
    maxEdges = 2000000,
    maxDummyNodes = 500000,
    maxQuadtreeDepth = 32,
    maxCrossings = 2000000,
    maxIterations = 10000,
    minSoftening = 1.0e~4
  }

  fun validate (lim : limits) : unit =
    if #maxNodes lim < 0
       orelse #maxEdges lim < 0
       orelse #maxDummyNodes lim < 0
       orelse #maxQuadtreeDepth lim < 0
       orelse #maxCrossings lim < 0
       orelse #maxIterations lim < 0
       orelse not (Real.isFinite (#minSoftening lim))
       orelse #minSoftening lim <= 0.0
    then GraphError.fail (GraphError.InvalidArgument, "invalid graphviz limit or softening")
    else ()

  fun checkNodes (lim : limits, n : int) : unit =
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

  fun checkEdges (lim : limits, m : int) : unit =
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

  fun checkDummyNodes (lim : limits, d : int) : unit =
    let
      val () = validate lim
    in
      if d < 0 then
        GraphError.fail (GraphError.InvalidArgument, "negative dummy node count")
      else if d > #maxDummyNodes lim then
        GraphError.fail (GraphError.LimitExceeded,
          "dummy node count " ^ Int.toString d ^ " exceeds maxDummyNodes " ^ Int.toString (#maxDummyNodes lim))
      else ()
    end
end
