(* Pretty-printing and structured summary tables for routing models,
   solutions, and checker reports via `lib/pretty`.

   Implements: ROUTING_PRETTY *)
structure RoutingPretty :> ROUTING_PRETTY =
struct
  structure I = RoutingIndex
  structure M = RoutingModel
  structure C = RoutingChecker
  structure S = RoutingSolver

  type print_options = {
    maxRoutes : int,
    maxStops : int,
    lineWidth : int
  }

  val defaultOptions : print_options = {
    maxRoutes = 12,
    maxStops = 24,
    lineWidth = 80
  }

  fun linesDoc (ds : unit Pretty.doc list) : unit Pretty.doc =
    case ds of
      [] => Pretty.empty
    | [d] => d
    | d :: rest => Pretty.concat (d :: List.concat (List.map (fn x => [Pretty.hardline, x]) rest))

  fun kv (k : string, v : string) : unit Pretty.doc =
    Pretty.text ("  " ^ k ^ ": " ^ v)

  fun modelDoc (_ : print_options) (m : M.t) : unit Pretty.doc =
    let
      val s = M.summary m
      val header = Pretty.text ("RoutingModel \"" ^ #name s ^ "\"")
      val l1 = kv ("fleet",
        Int.toString (#numVehicles s) ^ " vehicles, "
        ^ Int.toString (#numNodes s) ^ " nodes ("
        ^ Int.toString (#numVisits s) ^ " visits, "
        ^ Int.toString (#numIndices s) ^ " indices)")
      val l2 = kv ("constraints",
        "dims=" ^ Int.toString (#numDimensions s)
        ^ ", pdPairs=" ^ Int.toString (#numPickupDeliveries s)
        ^ ", disjunctions=" ^ Int.toString (#numDisjunctions s)
        ^ ", breaks=" ^ (if #hasBreaks s then "yes" else "no"))
    in
      linesDoc [header, l1, l2]
    end

  fun formatRouteLine (opts : print_options, idx : I.t, v : int, vis : int list) : unit Pretty.doc =
    let
      val sNode = I.indexToNode (idx, I.startOfVehicle (idx, v))
      val eNode = I.indexToNode (idx, I.endOfVehicle (idx, v))
      val cap = Int.max (1, #maxStops opts)
      val len = List.length vis
      val shown =
        if len <= cap then
          List.map (fn i => Int.toString (I.indexToNode (idx, i))) vis
        else
          let
            val h = Int.max (1, cap div 2)
            val t = Int.max (1, cap - h)
          in
            List.map (fn i => Int.toString (I.indexToNode (idx, i))) (List.take (vis, h))
            @ ["..."]
            @ List.map (fn i => Int.toString (I.indexToNode (idx, i))) (List.drop (vis, len - t))
          end
      val chain = String.concatWith " -> " (Int.toString sNode :: shown @ [Int.toString eNode])
    in
      Pretty.text ("    veh " ^ Int.toString v ^ ": " ^ chain)
    end

  fun solutionDoc (opts : print_options) (m : M.t, sol : S.solution) : unit Pretty.doc =
    let
      val idx = M.index m
      val cb = #costs sol
      val header = Pretty.text ("RoutingSolver.solution [status=" ^ S.statusToString (#status sol) ^ "]")
      val l1 = kv ("totalCost",
        IntInf.toString (#totalCost sol)
        ^ " (arc=" ^ IntInf.toString (#arcCost cb)
        ^ ", fixed=" ^ IntInf.toString (#fixedCost cb)
        ^ ", disj=" ^ IntInf.toString (#disjunctionPenalty cb)
        ^ ", span=" ^ IntInf.toString (#spanCost cb)
        ^ ", gspan=" ^ IntInf.toString (#globalSpanCost cb)
        ^ ", soft=" ^ IntInf.toString (#softBoundCost cb)
        ^ ", pwl=" ^ IntInf.toString (#piecewiseCost cb) ^ ")")
      val l2 = kv ("search",
        "lsSteps=" ^ Int.toString (#lsSteps sol)
        ^ ", solutionsFound=" ^ Int.toString (#solutionsFound sol)
        ^ ", unperformed=" ^ Int.toString (List.length (#unperformed sol)))
      val routes = #routes sol
      val nv = Vector.length routes
      val active =
        List.mapPartial (fn v =>
          let val vis = Vector.sub (routes, v)
          in if List.null vis then NONE else SOME (v, vis) end) (List.tabulate (nv, fn v => v))
      val maxR = Int.max (1, #maxRoutes opts)
      val routeLines =
        if List.length active <= maxR then
          List.map (fn (v, vis) => formatRouteLine (opts, idx, v, vis)) active
        else
          List.map (fn (v, vis) => formatRouteLine (opts, idx, v, vis)) (List.take (active, maxR))
          @ [Pretty.text ("    ... (" ^ Int.toString (List.length active - maxR) ^ " more active routes)")]
    in
      linesDoc (header :: l1 :: l2 :: Pretty.text ("  routes (" ^ Int.toString (List.length active) ^ " active):") :: routeLines)
    end

  fun reportDoc (_ : print_options) (rep : C.report) : unit Pretty.doc =
    let
      val header = Pretty.text ("RoutingChecker.report [feasible=" ^ Bool.toString (#feasible rep) ^ "]")
    in
      case #costs rep of
        SOME cb =>
          linesDoc [
            header,
            kv ("totalCost", IntInf.toString (#totalCost cb)),
            kv ("schedules", Int.toString (List.length (#schedules rep)) ^ " dimensions")
          ]
      | NONE =>
          linesDoc (header :: List.map (fn v => Pretty.text ("  violation: " ^ v)) (#violations rep))
    end

  fun modelToStringWith opts m = Pretty.render (Int.max (20, #lineWidth opts)) (modelDoc opts m)
  fun modelToString m = modelToStringWith defaultOptions m
  fun solutionToStringWith opts ms = Pretty.render (Int.max (20, #lineWidth opts)) (solutionDoc opts ms)
  fun solutionToString ms = solutionToStringWith defaultOptions ms
end
