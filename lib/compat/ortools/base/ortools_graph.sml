(* Shallow vendor-isolated Google OR-Tools v10.0 graph compatibility facade
   delegating strictly to `GraphFlowInt` and `GraphMatchInt` with signed 64-bit
   boundary validation.

   Implements: ORTOOLS_GRAPH *)
structure OrToolsGraph :> ORTOOLS_GRAPH =
struct
  datatype max_flow_status =
      MaxFlowOptimal
    | MaxFlowPossibleOverflow
    | MaxFlowBadInput
    | MaxFlowBadResult

  datatype mcf_status =
      McfNotSolved
    | McfOptimal
    | McfFeasible
    | McfInfeasible
    | McfUnbalanced
    | McfBadResult
    | McfBadCostRange

  datatype assign_status =
      AssignOptimal
    | AssignInfeasible
    | AssignPossibleOverflow

  type max_flow_model = {
    numNodes : int,
    numArcs : int,
    arcsRev : GraphFlowInt.flow_arc list,
    badInput : bool,
    capOverflow : bool
  }

  type min_cost_flow_model = {
    numNodes : int,
    numArcs : int,
    arcsRev : GraphFlowInt.mcf_arc list,
    suppliesRev : (int * IntInf.int) list,
    badInput : bool
  }

  type assignment_model = {
    numNodes : int,
    numArcs : int,
    arcsRev : GraphMatchInt.assign_arc list,
    badInput : bool
  }

  local
    val z0 : IntInf.int = IntInf.fromInt 0
    val z1 : IntInf.int = IntInf.fromInt 1
    val z2 : IntInf.int = IntInf.fromInt 2
    val int64Max : IntInf.int = IntInf.- (IntInf.pow (z2, 63), z1)
    val int64Min : IntInf.int = IntInf.~ (IntInf.pow (z2, 63))

    fun fitsInt64 (x : IntInf.int) : bool =
      IntInf.>= (x, int64Min) andalso IntInf.<= (x, int64Max)

    fun computeShippedFlow (n : int, supply : IntInf.int vector,
                            arcs : GraphFlowInt.mcf_arc vector,
                            flows : IntInf.int vector) : IntInf.int =
      let
        val netOut = Array.array (n, z0)
        val m = Vector.length arcs
        fun accum e =
          if e >= m then ()
          else
            let
              val {src, dst, ...} = Vector.sub (arcs, e)
              val f = Vector.sub (flows, e)
            in
              Array.update (netOut, src, IntInf.+ (Array.sub (netOut, src), f));
              Array.update (netOut, dst, IntInf.- (Array.sub (netOut, dst), f));
              accum (e + 1)
            end
        val () = accum 0
        fun sumPos (u, acc) =
          if u >= n then acc
          else if IntInf.> (Vector.sub (supply, u), z0) then
            sumPos (u + 1, IntInf.+ (acc, Array.sub (netOut, u)))
          else
            sumPos (u + 1, acc)
      in
        sumPos (0, z0)
      end

    fun solveMcfCore (allowMaxFlow : bool) (m : min_cost_flow_model) : {
      status : mcf_status,
      optimalCost : IntInf.int,
      maximumFlow : IntInf.int,
      flows : IntInf.int vector
    } =
      let
        val numArcs = #numArcs m
        val zeroFlows = Vector.tabulate (numArcs, fn _ => z0)
        fun failWith st =
          {status = st, optimalCost = z0, maximumFlow = z0, flows = zeroFlows}
      in
        if #badInput m then
          failWith McfBadResult
        else
          let
            val n = #numNodes m
            val arcsVec = Vector.fromList (List.rev (#arcsRev m))
            val supArr = Array.array (n, z0)
            val () = List.app (fn (u, s) => Array.update (supArr, u, s))
                              (List.rev (#suppliesRev m))
            val supVec = Array.vector supArr

            val capBad =
              Vector.exists (fn {capacity, ...} => IntInf.> (capacity, int64Max)) arcsVec

            val (supBad, posSup, negDem) =
              Vector.foldl (fn (s, (bad, pos, neg)) =>
                if bad orelse not (fitsInt64 s) then (true, pos, neg)
                else if IntInf.> (s, z0) then
                  let val pos' = IntInf.+ (pos, s)
                  in (IntInf.> (pos', int64Max), pos', neg) end
                else if IntInf.< (s, z0) then
                  let val neg' = IntInf.+ (neg, IntInf.~ s)
                  in (IntInf.> (neg', int64Max), pos, neg') end
                else (false, pos, neg)) (false, z0, z0) supVec

            val scaleNodes = if allowMaxFlow then n + 2 else n
            val costThreshold =
              IntInf.div (int64Max, IntInf.fromInt (2 * (scaleNodes + 1)))
            val costBad =
              Vector.exists (fn {unitCost, ...} =>
                not (fitsInt64 unitCost)
                orelse IntInf.> (IntInf.abs unitCost, costThreshold)) arcsVec
          in
            if capBad orelse supBad then
              failWith McfBadResult
            else if not allowMaxFlow andalso posSup <> negDem then
              failWith McfUnbalanced
            else if costBad then
              failWith McfBadCostRange
            else
              let
                val res =
                  GraphFlowInt.minCostFlow GraphLimits.default {
                    nodeCount = n,
                    arcs = arcsVec,
                    supply = supVec,
                    allowMaxFlow = allowMaxFlow
                  }
              in
                case #status res of
                  GraphFlowInt.Optimal =>
                    let
                      val totalCost = #totalCost res
                      val shipped = computeShippedFlow (n, supVec, arcsVec, #arcFlows res)
                    in
                      if not (fitsInt64 totalCost) then
                        failWith McfBadCostRange
                      else if IntInf.> (shipped, int64Max) then
                        failWith McfBadResult
                      else
                        {status = McfOptimal,
                         optimalCost = totalCost,
                         maximumFlow = shipped,
                         flows = #arcFlows res}
                    end
                | GraphFlowInt.Infeasible => failWith McfInfeasible
                | GraphFlowInt.Unbalanced => failWith McfUnbalanced
                | GraphFlowInt.BadCostRange => failWith McfBadCostRange
              end
              handle GraphError.GraphError _ => failWith McfBadResult
          end
      end
  in
    (* ---- SimpleMaxFlow ---- *)

    fun emptyMaxFlow () : max_flow_model =
      {numNodes = 0, numArcs = 0, arcsRev = [], badInput = false, capOverflow = false}

    fun addArcWithCapacity (tail : int, head : int, capacity : IntInf.int)
                           (m : max_flow_model) : int * max_flow_model =
      let
        val arcId = #numArcs m
        val bad = tail < 0 orelse head < 0 orelse IntInf.< (capacity, z0)
        val ovf = IntInf.> (capacity, int64Max)
        val n' =
          if tail >= 0 andalso head >= 0 then
            Int.max (#numNodes m, Int.max (tail, head) + 1)
          else #numNodes m
        val arc : GraphFlowInt.flow_arc = {src = tail, dst = head, capacity = capacity}
      in
        (arcId,
         {numNodes = n',
          numArcs = arcId + 1,
          arcsRev = arc :: #arcsRev m,
          badInput = #badInput m orelse bad,
          capOverflow = #capOverflow m orelse ovf})
      end

    fun solveMaxFlow (source : int, sink : int) (m : max_flow_model) : {
      status : max_flow_status,
      optimalFlow : IntInf.int,
      flows : IntInf.int vector,
      sourceSideMinCut : int list,
      sinkSideMinCut : int list
    } =
      let
        val zeroFlows = Vector.tabulate (#numArcs m, fn _ => z0)
        fun failWith st =
          {status = st, optimalFlow = z0, flows = zeroFlows,
           sourceSideMinCut = [], sinkSideMinCut = []}
      in
        if source < 0 orelse sink < 0 orelse source = sink orelse #badInput m then
          failWith MaxFlowBadInput
        else if #capOverflow m then
          failWith MaxFlowPossibleOverflow
        else
          let
            val n = Int.max (#numNodes m, Int.max (source, sink) + 1)
            val arcsVec = Vector.fromList (List.rev (#arcsRev m))
          in
            if (source >= #numNodes m orelse sink >= #numNodes m)
               andalso n > #maxNodes GraphLimits.default then
              {status = MaxFlowOptimal, optimalFlow = z0, flows = zeroFlows,
               sourceSideMinCut = [source], sinkSideMinCut = [sink]}
            else
              let
                val spec = {nodeCount = n, arcs = arcsVec, source = source, sink = sink}
                val flowRes = GraphFlowInt.maxFlowPushRelabel GraphLimits.default spec
              in
                if IntInf.> (#maxFlow flowRes, int64Max) then
                  {status = MaxFlowPossibleOverflow,
                   optimalFlow = int64Max,
                   flows = #arcFlows flowRes,
                   sourceSideMinCut = [],
                   sinkSideMinCut = []}
                else
                  let
                    val cutRes = GraphFlowInt.minStCut GraphLimits.default spec
                  in
                    {status = MaxFlowOptimal,
                     optimalFlow = #maxFlow flowRes,
                     flows = #arcFlows flowRes,
                     sourceSideMinCut = #sourceSide cutRes,
                     sinkSideMinCut = #sinkSide cutRes}
                  end
              end
              handle GraphError.GraphError {code, ...} =>
                (case code of
                   GraphError.InvalidNode => failWith MaxFlowBadInput
                 | GraphError.InvalidArgument => failWith MaxFlowBadInput
                 | _ => failWith MaxFlowBadResult)
          end
      end

    (* ---- SimpleMinCostFlow ---- *)

    fun emptyMinCostFlow () : min_cost_flow_model =
      {numNodes = 0, numArcs = 0, arcsRev = [], suppliesRev = [], badInput = false}

    fun addArcWithCapacityAndUnitCost (tail : int, head : int, cap : IntInf.int, cost : IntInf.int)
                                      (m : min_cost_flow_model) : int * min_cost_flow_model =
      let
        val arcId = #numArcs m
        val bad = tail < 0 orelse head < 0 orelse IntInf.< (cap, z0)
        val n' =
          if tail >= 0 andalso head >= 0 then
            Int.max (#numNodes m, Int.max (tail, head) + 1)
          else #numNodes m
        val arc : GraphFlowInt.mcf_arc =
          {src = tail, dst = head, capacity = cap, unitCost = cost}
      in
        (arcId,
         {numNodes = n',
          numArcs = arcId + 1,
          arcsRev = arc :: #arcsRev m,
          suppliesRev = #suppliesRev m,
          badInput = #badInput m orelse bad})
      end

    fun setNodeSupply (node : int, supply : IntInf.int)
                      (m : min_cost_flow_model) : min_cost_flow_model =
      if node < 0 then
        {numNodes = #numNodes m,
         numArcs = #numArcs m,
         arcsRev = #arcsRev m,
         suppliesRev = #suppliesRev m,
         badInput = true}
      else
        {numNodes = Int.max (#numNodes m, node + 1),
         numArcs = #numArcs m,
         arcsRev = #arcsRev m,
         suppliesRev = (node, supply) :: #suppliesRev m,
         badInput = #badInput m}

    val solveMinCostFlow = solveMcfCore false
    val solveMaxFlowWithMinCost = solveMcfCore true

    (* ---- SimpleLinearSumAssignment ---- *)

    fun emptyLinearSumAssignment () : assignment_model =
      {numNodes = 0, numArcs = 0, arcsRev = [], badInput = false}

    fun addAssignmentArc (left : int, right : int, cost : IntInf.int)
                         (m : assignment_model) : int * assignment_model =
      let
        val arcId = #numArcs m
        val bad = left < 0 orelse right < 0
        val n' =
          if bad then #numNodes m
          else Int.max (#numNodes m, Int.max (left, right) + 1)
        val arc : GraphMatchInt.assign_arc = {left = left, right = right, cost = cost}
      in
        (arcId,
         {numNodes = n',
          numArcs = arcId + 1,
          arcsRev = arc :: #arcsRev m,
          badInput = #badInput m orelse bad})
      end

    fun solveLinearSumAssignment (m : assignment_model) : {
      status : assign_status,
      optimalCost : IntInf.int,
      rightMate : int option vector
    } =
      let
        val n = #numNodes m
        fun emptyResult st =
          {status = st, optimalCost = z0, rightMate = Vector.tabulate (n, fn _ => NONE)}
      in
        if #badInput m then
          {status = AssignInfeasible, optimalCost = z0, rightMate = Vector.fromList []}
        else if n = 0 then
          {status = AssignOptimal, optimalCost = z0, rightMate = Vector.fromList []}
        else
          let
            val arcsVec = Vector.fromList (List.rev (#arcsRev m))
            val maxSupportedCost = IntInf.div (int64Max, IntInf.fromInt (n + 1))
            val costOverflow =
              Vector.exists (fn {cost, ...} =>
                not (fitsInt64 cost)
                orelse IntInf.> (IntInf.abs cost, maxSupportedCost)) arcsVec
          in
            if costOverflow then
              emptyResult AssignPossibleOverflow
            else
              let
                val res =
                  GraphMatchInt.linearSumAssignment GraphLimits.default {
                    nodeCount = n,
                    arcs = arcsVec
                  }
              in
                case #status res of
                  GraphMatchInt.Infeasible => emptyResult AssignInfeasible
                | GraphMatchInt.Optimal =>
                    if not (fitsInt64 (#totalCost res)) then
                      emptyResult AssignPossibleOverflow
                    else
                      {status = AssignOptimal,
                       optimalCost = #totalCost res,
                       rightMate = #rightOfLeft res}
              end
              handle GraphError.GraphError _ => emptyResult AssignInfeasible
          end
      end
  end
end
