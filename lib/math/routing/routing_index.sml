(* Multi-depot mapping between user routing nodes and internal variable indices.

   Implements: ROUTING_INDEX *)
structure RoutingIndex :> ROUTING_INDEX =
struct
  structure E = RoutingError
  structure L = RoutingLimits

  type t = {
    numNodes : int,
    numVehicles : int,
    numIndices : int,
    nodeToIndex : int option vector,
    indexToNode : int vector,
    vehicleToStart : int vector,
    vehicleToEnd : int vector,
    isStart : bool vector,
    isEnd : bool vector,
    startVehicle : int option vector,
    endVehicle : int option vector,
    visits : int vector
  }

  fun createWithLimits (lim : L.t)
                       ({numNodes, numVehicles, starts, ends} : {
                         numNodes : int,
                         numVehicles : int,
                         starts : int vector,
                         ends : int vector
                       }) : t =
    let
      val () = L.validate lim
      val () =
        if numNodes <= 0 then
          E.fail (E.InvalidNode, "numNodes must be positive")
        else if numNodes > #maxNodes lim then
          E.fail (E.LimitExceeded, "numNodes exceeds RoutingLimits.maxNodes")
        else ()
      val () =
        if numVehicles <= 0 then
          E.fail (E.InvalidVehicle, "numVehicles must be positive")
        else if numVehicles > #maxVehicles lim then
          E.fail (E.LimitExceeded, "numVehicles exceeds RoutingLimits.maxVehicles")
        else ()
      val () =
        if Vector.length starts <> numVehicles orelse Vector.length ends <> numVehicles then
          E.fail (E.InvalidVehicle, "starts and ends lengths must equal numVehicles")
        else ()

      val isStartNode = Array.array (numNodes, false)
      val isEndNode = Array.array (numNodes, false)
      val isUniqueDepot = Array.array (numNodes, false)
      val uniqueCount = ref 0

      fun checkDepots v =
        if v >= numVehicles then ()
        else
          let
            val s = Vector.sub (starts, v)
            val e = Vector.sub (ends, v)
          in
            if s < 0 orelse s >= numNodes then
              E.fail (E.InvalidNode, "start depot " ^ Int.toString s ^ " out of range")
            else if e < 0 orelse e >= numNodes then
              E.fail (E.InvalidNode, "end depot " ^ Int.toString e ^ " out of range")
            else
              (Array.update (isStartNode, s, true);
               Array.update (isEndNode, e, true);
               if not (Array.sub (isUniqueDepot, s)) then
                 (Array.update (isUniqueDepot, s, true); uniqueCount := !uniqueCount + 1)
               else ();
               if not (Array.sub (isUniqueDepot, e)) then
                 (Array.update (isUniqueDepot, e, true); uniqueCount := !uniqueCount + 1)
               else ();
               checkDepots (v + 1))
          end
      val () = checkDepots 0

      val sizeBeforeEnds = numNodes + numVehicles - !uniqueCount
      val totalIndices = sizeBeforeEnds + numVehicles

      val idxToNodeArr = Array.array (totalIndices, 0)
      val nodeToIdxArr = Array.array (numNodes, NONE : int option)
      val vehToStartArr = Array.array (numVehicles, 0)
      val vehToEndArr = Array.array (numVehicles, 0)
      val isStartArr = Array.array (totalIndices, false)
      val isEndArr = Array.array (totalIndices, false)
      val startVehArr = Array.array (totalIndices, NONE : int option)
      val endVehArr = Array.array (totalIndices, NONE : int option)

      val cursor = ref 0
      fun assignNodes n =
        if n >= numNodes then ()
        else
          (if Array.sub (isStartNode, n) orelse not (Array.sub (isEndNode, n)) then
             let val idx = !cursor
             in
               Array.update (idxToNodeArr, idx, n);
               Array.update (nodeToIdxArr, n, SOME idx);
               cursor := idx + 1
             end
           else ();
           assignNodes (n + 1))
      val () = assignNodes 0

      val seenStartNode = Array.array (numNodes, false)
      fun assignStarts v =
        if v >= numVehicles then ()
        else
          let val s = Vector.sub (starts, v)
          in
            if not (Array.sub (seenStartNode, s)) then
              let
                val () = Array.update (seenStartNode, s, true)
                val idx =
                  case Array.sub (nodeToIdxArr, s) of
                    SOME i => i
                  | NONE => E.fail (E.InvalidModel, "internal error: missing start index")
              in
                Array.update (vehToStartArr, v, idx);
                Array.update (isStartArr, idx, true);
                Array.update (startVehArr, idx, SOME v);
                assignStarts (v + 1)
              end
            else
              let val idx = !cursor
              in
                Array.update (idxToNodeArr, idx, s);
                Array.update (vehToStartArr, v, idx);
                Array.update (isStartArr, idx, true);
                Array.update (startVehArr, idx, SOME v);
                cursor := idx + 1;
                assignStarts (v + 1)
              end
          end
      val () = assignStarts 0

      fun assignEnds v =
        if v >= numVehicles then ()
        else
          let
            val e = Vector.sub (ends, v)
            val idx = !cursor
          in
            Array.update (idxToNodeArr, idx, e);
            Array.update (vehToEndArr, v, idx);
            Array.update (isEndArr, idx, true);
            Array.update (endVehArr, idx, SOME v);
            cursor := idx + 1;
            assignEnds (v + 1)
          end
      val () = assignEnds 0

      val visitsRev = ref ([] : int list)
      fun collectVisits i =
        if i >= totalIndices then ()
        else
          (if not (Array.sub (isStartArr, i)) andalso not (Array.sub (isEndArr, i)) then
             visitsRev := i :: !visitsRev
           else ();
           collectVisits (i + 1))
      val () = collectVisits 0
    in
      {
        numNodes = numNodes,
        numVehicles = numVehicles,
        numIndices = totalIndices,
        nodeToIndex = Array.vector nodeToIdxArr,
        indexToNode = Array.vector idxToNodeArr,
        vehicleToStart = Array.vector vehToStartArr,
        vehicleToEnd = Array.vector vehToEndArr,
        isStart = Array.vector isStartArr,
        isEnd = Array.vector isEndArr,
        startVehicle = Array.vector startVehArr,
        endVehicle = Array.vector endVehArr,
        visits = Vector.fromList (List.rev (!visitsRev))
      }
    end

  fun createWithDepots spec = createWithLimits L.default spec

  fun create {numNodes, numVehicles, depot} =
    createWithLimits L.default {
      numNodes = numNodes,
      numVehicles = numVehicles,
      starts = Vector.tabulate (numVehicles, fn _ => depot),
      ends = Vector.tabulate (numVehicles, fn _ => depot)
    }

  fun numNodes (m : t) = #numNodes m
  fun numVehicles (m : t) = #numVehicles m
  fun numIndices (m : t) = #numIndices m

  fun checkNode (m : t, n : int) =
    if n < 0 orelse n >= #numNodes m then
      E.fail (E.InvalidNode, "node " ^ Int.toString n ^ " out of range [0, " ^ Int.toString (#numNodes m) ^ ")")
    else ()

  fun checkIndex (m : t, i : int) =
    if i < 0 orelse i >= #numIndices m then
      E.fail (E.InvalidNode, "index " ^ Int.toString i ^ " out of range [0, " ^ Int.toString (#numIndices m) ^ ")")
    else ()

  fun checkVehicle (m : t, v : int) =
    if v < 0 orelse v >= #numVehicles m then
      E.fail (E.InvalidVehicle, "vehicle " ^ Int.toString v ^ " out of range [0, " ^ Int.toString (#numVehicles m) ^ ")")
    else ()

  fun nodeToIndex (m, n) = (checkNode (m, n); Vector.sub (#nodeToIndex m, n))
  fun indexToNode (m, i) = (checkIndex (m, i); Vector.sub (#indexToNode m, i))
  fun startOfVehicle (m, v) = (checkVehicle (m, v); Vector.sub (#vehicleToStart m, v))
  fun endOfVehicle (m, v) = (checkVehicle (m, v); Vector.sub (#vehicleToEnd m, v))
  fun isStart (m, i) = (checkIndex (m, i); Vector.sub (#isStart m, i))
  fun isEnd (m, i) = (checkIndex (m, i); Vector.sub (#isEnd m, i))
  fun isVisit (m, i) = (checkIndex (m, i); not (Vector.sub (#isStart m, i)) andalso not (Vector.sub (#isEnd m, i)))
  fun visitIndices (m : t) = #visits m
  fun startVehicle (m, i) = (checkIndex (m, i); Vector.sub (#startVehicle m, i))
  fun endVehicle (m, i) = (checkIndex (m, i); Vector.sub (#endVehicle m, i))
end
