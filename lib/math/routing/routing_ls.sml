(* Internal local search engine implementing 26 neighborhood operators
   (bridging `GraphExact.exactHamiltonianPath` for `TspOpt`) and four
   deterministic metaheuristics: Greedy Descent, Guided Local Search (GLS),
   Simulated Annealing (SA), and Tabu Search. *)
structure RoutingLs =
struct
  structure I = RoutingIndex
  structure M = RoutingModel
  structure S = RoutingSched
  structure F = RoutingFirstSol

  val z0 : IntInf.int = IntInf.fromInt 0
  val z1 : IntInf.int = IntInf.fromInt 1

  type operators = {
    relocate : bool,
    relocatePair : bool,
    lightRelocatePair : bool,
    relocateNeighbors : bool,
    relocateSubtrip : bool,
    exchange : bool,
    exchangePair : bool,
    exchangeSubtrip : bool,
    cross : bool,
    relocateExpensiveChain : bool,
    twoOpt : bool,
    orOpt : bool,
    linKernighan : bool,
    tspOpt : bool,
    makeActive : bool,
    relocateAndMakeActive : bool,
    makeInactive : bool,
    makeChainInactive : bool,
    swapActive : bool,
    swapActiveChain : bool,
    extendedSwapActive : bool,
    pathLns : bool,
    fullPathLns : bool,
    inactiveLns : bool,
    insertionLns : bool,
    globalCheapestInsertionLns : bool
  }

  val defaultOperators : operators = {
    relocate = true,
    relocatePair = true,
    lightRelocatePair = true,
    relocateNeighbors = true,
    relocateSubtrip = true,
    exchange = true,
    exchangePair = true,
    exchangeSubtrip = true,
    cross = true,
    relocateExpensiveChain = true,
    twoOpt = true,
    orOpt = true,
    linKernighan = true,
    tspOpt = true,
    makeActive = true,
    relocateAndMakeActive = true,
    makeInactive = true,
    makeChainInactive = true,
    swapActive = true,
    swapActiveChain = true,
    extendedSwapActive = true,
    pathLns = true,
    fullPathLns = true,
    inactiveLns = true,
    insertionLns = true,
    globalCheapestInsertionLns = true
  }

  val allOperatorsOff : operators = {
    relocate = false,
    relocatePair = false,
    lightRelocatePair = false,
    relocateNeighbors = false,
    relocateSubtrip = false,
    exchange = false,
    exchangePair = false,
    exchangeSubtrip = false,
    cross = false,
    relocateExpensiveChain = false,
    twoOpt = false,
    orOpt = false,
    linKernighan = false,
    tspOpt = false,
    makeActive = false,
    relocateAndMakeActive = false,
    makeInactive = false,
    makeChainInactive = false,
    swapActive = false,
    swapActiveChain = false,
    extendedSwapActive = false,
    pathLns = false,
    fullPathLns = false,
    inactiveLns = false,
    insertionLns = false,
    globalCheapestInsertionLns = false
  }

  datatype meta =
      GreedyDescent
    | GuidedLocalSearch
    | SimulatedAnnealing
    | TabuSearch

  type ls_config = {
    meta : meta,
    operators : operators,
    glsLambda : real,
    glsResetOnNewBest : bool,
    saInitialTemp : real,
    saFinalTemp : real,
    tabuTenure : int,
    maxSteps : int,
    maxSolutions : int,
    rng : Random.gen
  }

  type ls_result = {
    routes : int list vector,
    eval : S.eval_solution,
    steps : int,
    solutionsFound : int,
    reachedLocalOpt : bool,
    rng : Random.gen
  }

  (* ---- List / Route Slice Helpers ---- *)

  fun splitAt (xs : 'a list, k : int) : 'a list * 'a list =
    let
      fun loop (0, acc, ys) = (List.rev acc, ys)
        | loop (_, acc, []) = (List.rev acc, [])
        | loop (n, acc, y :: ys) = loop (n - 1, y :: acc, ys)
    in
      if k <= 0 then ([], xs) else loop (k, [], xs)
    end

  fun sliceRange (xs : 'a list, i : int, len : int) : 'a list * 'a list * 'a list =
    let
      val (pre, rest) = splitAt (xs, i)
      val (mid, suf) = splitAt (rest, len)
    in
      (pre, mid, suf)
    end

  fun removeAt (xs : 'a list, i : int) : 'a * 'a list =
    let val (pre, rest) = splitAt (xs, i)
    in
      case rest of
        x :: suf => (x, pre @ suf)
      | [] => raise Subscript
    end

  fun replaceAt (xs : 'a list, i : int, x : 'a) : 'a list =
    let val (pre, rest) = splitAt (xs, i)
    in
      case rest of
        _ :: suf => pre @ (x :: suf)
      | [] => pre
    end

  fun removeNodes (xs : int list, targets : int list) : int list =
    List.filter (fn u => not (List.exists (fn t => t = u) targets)) xs

  fun vecUpdate (v : 'a vector, i : int, x : 'a) : 'a vector =
    Vector.tabulate (Vector.length v, fn k => if k = i then x else Vector.sub (v, k))

  fun vecUpdate2 (v : 'a vector, i : int, x : 'a, j : int, y : 'a) : 'a vector =
    Vector.tabulate (Vector.length v, fn k =>
      if k = i then x else if k = j then y else Vector.sub (v, k))

  (* ---- GLS Arc Penalty Weighting ---- *)

  fun arcKey (ni : int, u : int, w : int) : int = u * ni + w

  fun routeArcs (mv : M.model_view, v : int, vis : int list) : (int * int) list =
    case vis of
      [] => []
    | h :: t =>
        let
          val idx = #index mv
          val s = I.startOfVehicle (idx, v)
          val e = I.endOfVehicle (idx, v)
          fun walk (prev, [], acc) = List.rev ((prev, e) :: acc)
            | walk (prev, u :: us, acc) = walk (u, us, (prev, u) :: acc)
        in
          walk (h, t, [(s, h)])
        end

  fun glsPenaltyOfRoutes (mv : M.model_view, penMap : int IntMap.map,
                          penUnit : IntInf.int, routes : int list vector) : IntInf.int =
    if IntMap.isEmpty penMap orelse penUnit = z0 then z0
    else
      let
        val ni = I.numIndices (#index mv)
        val nv = Vector.length routes
        fun sumV (v, acc) =
          if v >= nv then acc
          else
            let
              val arcs = routeArcs (mv, v, Vector.sub (routes, v))
              val add =
                List.foldl (fn ((a, b), c) =>
                  case IntMap.find (penMap, arcKey (ni, a, b)) of
                    NONE => c
                  | SOME p => IntInf.+ (c, IntInf.* (IntInf.fromInt p, penUnit))) z0 arcs
            in
              sumV (v + 1, IntInf.+ (acc, add))
            end
      in
        sumV (0, z0)
      end

  fun glsPenaltyOfSingleRoute (mv : M.model_view, penMap : int IntMap.map,
                               penUnit : IntInf.int, v : int, vis : int list) : IntInf.int =
    if IntMap.isEmpty penMap orelse penUnit = z0 then z0
    else
      let
        val ni = I.numIndices (#index mv)
      in
        List.foldl (fn ((a, b), c) =>
          case IntMap.find (penMap, arcKey (ni, a, b)) of
            NONE => c
          | SOME p => IntInf.+ (c, IntInf.* (IntInf.fromInt p, penUnit))) z0 (routeArcs (mv, v, vis))
      end

  (* ---- Subtrip Extraction for P&D-Closed Contiguous Segments ---- *)

  fun extractClosedSubtrips (mv : M.model_view, route : int list) : (int * int) list =
    (* Returns (startPos, length) of minimal/closed subtrips where every P&D pair
       has either both endpoints inside the subtrip or both outside. *)
    let
      val arr = Vector.fromList route
      val len = Vector.length arr
      val pds = #pickupDeliveries mv
      val npd = Vector.length pds
    in
      if len < 2 orelse npd = 0 then []
      else
        let
          val ni = I.numIndices (#index mv)
          val posArr = Array.array (ni, ~1)
          val () = Vector.appi (fn (p, u) => Array.update (posArr, u, p)) arr
          val matePos = Array.array (len, ~1)
          val () =
            Vector.app (fn (pd : M.pickup_delivery) =>
              let
                val pp = Array.sub (posArr, #pickup pd)
                val dp = Array.sub (posArr, #delivery pd)
              in
                if pp >= 0 andalso dp >= 0 then
                  (Array.update (matePos, pp, dp); Array.update (matePos, dp, pp))
                else ()
              end) pds
          val subsRev = ref ([] : (int * int) list)
          fun startLoop i =
            if i >= len then ()
            else
              let
                val mp = Array.sub (matePos, i)
              in
                if mp > i then
                  let
                    (* Expand right endpoint until all internal mates lie in [i, r] *)
                    fun expand (cur, r) =
                      if cur > r then SOME r
                      else
                        let val m = Array.sub (matePos, cur)
                        in
                          if m >= 0 andalso m < i then NONE
                          else expand (cur + 1, if m > r then m else r)
                        end
                  in
                    case expand (i, mp) of
                      SOME r =>
                        if r - i + 1 < len then
                          subsRev := (i, r - i + 1) :: !subsRev
                        else ()
                    | NONE => ()
                  end
                else ();
                startLoop (i + 1)
              end
          val () = startLoop 0
        in
          List.rev (!subsRev)
        end
    end

  (* ---- Candidate Move Evaluation Callback Interface ---- *)

  (* Every neighborhood generator feeds candidate solutions `(newRoutes, touchedOpt)`
     to `consider : int list vector * (int * int) option -> bool` which returns `true`
     to abort scanning early (first-improvement / budget hit). *)

  fun generateNeighborhood
        (mv : M.model_view,
         ops : operators,
         curRoutes : int list vector,
         curUnperf : int list,
         rngRef : Random.gen ref,
         consider : int list vector * (int * int) option -> bool) : unit =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val pds = #pickupDeliveries mv
      val npd = Vector.length pds
      val stop = ref false
      fun emit (rs, touched) =
        if !stop then ()
        else if consider (rs, touched) then stop := true
        else ()

      val routeLens = Vector.map List.length curRoutes
      (* Precompute node -> (veh, pos) *)
      val nodeVeh = Array.array (ni, ~1)
      val nodePos = Array.array (ni, ~1)
      val () =
        Vector.appi (fn (v, vis) =>
          let
            fun walk (p, []) = ()
              | walk (p, u :: us) =
                  (Array.update (nodeVeh, u, v); Array.update (nodePos, u, p); walk (p + 1, us))
          in walk (0, vis) end) curRoutes

      val isPdNode = Array.array (ni, false)
      val () =
        Vector.app (fn (pd : M.pickup_delivery) =>
          (Array.update (isPdNode, #pickup pd, true);
           Array.update (isPdNode, #delivery pd, true))) pds

      (* 1. Intra-route TwoOpt *)
      val () =
        if !stop orelse not (#twoOpt ops) then ()
        else
          let
            fun lpV v =
              if v >= nv orelse !stop then ()
              else
                let
                  val r = Vector.sub (curRoutes, v)
                  val len = Vector.sub (routeLens, v)
                  fun lpI i =
                    if i >= len - 1 orelse !stop then ()
                    else
                      let
                        fun lpJ j =
                          if j >= len orelse !stop then ()
                          else
                            let
                              val (pre, mid, suf) = sliceRange (r, i, j - i + 1)
                              val nr = pre @ List.rev mid @ suf
                            in
                              emit (vecUpdate (curRoutes, v, nr), SOME (v, v));
                              lpJ (j + 1)
                            end
                      in lpJ (i + 1); lpI (i + 1) end
                in lpI 0; lpV (v + 1) end
          in lpV 0 end

      (* 2. Intra-route OrOpt (chains of length 1, 2, 3) *)
      val () =
        if !stop orelse not (#orOpt ops) then ()
        else
          let
            fun lpV v =
              if v >= nv orelse !stop then ()
              else
                let
                  val r = Vector.sub (curRoutes, v)
                  val len = Vector.sub (routeLens, v)
                  fun lpSegLen sl =
                    if sl > 3 orelse sl >= len orelse !stop then ()
                    else
                      let
                        fun lpI i =
                          if i + sl > len orelse !stop then ()
                          else
                            let
                              val (pre, seg, suf) = sliceRange (r, i, sl)
                              val rem = pre @ suf
                              val remLen = len - sl
                              fun lpPos p =
                                if p > remLen orelse !stop then ()
                                else
                                  (if p <> i then
                                     let
                                       val (p1, p2) = splitAt (rem, p)
                                       val nr = p1 @ seg @ p2
                                     in
                                       emit (vecUpdate (curRoutes, v, nr), SOME (v, v))
                                     end
                                   else ();
                                   lpPos (p + 1))
                            in lpPos 0; lpI (i + 1) end
                      in lpI 0; lpSegLen (sl + 1) end
                in lpSegLen 1; lpV (v + 1) end
          in lpV 0 end

      (* 3. Inter- & intra-route Relocate (single node) *)
      val () =
        if !stop orelse not (#relocate ops) then ()
        else
          let
            fun lpV1 v1 =
              if v1 >= nv orelse !stop then ()
              else
                let
                  val r1 = Vector.sub (curRoutes, v1)
                  val len1 = Vector.sub (routeLens, v1)
                  fun lpI i =
                    if i >= len1 orelse !stop then ()
                    else
                      let val (u, r1Without) = removeAt (r1, i)
                      in
                        let
                          fun lpV2 v2 =
                            if v2 >= nv orelse !stop then ()
                            else if v2 <> v1 andalso Array.sub (isPdNode, u) then lpV2 (v2 + 1)
                            else if not (S.vehicleAllowed (mv, u, v2)) then lpV2 (v2 + 1)
                            else
                              let
                                val base2 = if v2 = v1 then r1Without else Vector.sub (curRoutes, v2)
                                val len2 = List.length base2
                                fun lpP p =
                                  if p > len2 orelse !stop then ()
                                  else
                                    (if v2 = v1 andalso p = i then ()
                                     else
                                       let
                                         val nr2 = F.listInsertAt (base2, p, u)
                                         val nextRs =
                                           if v2 = v1 then vecUpdate (curRoutes, v1, nr2)
                                           else vecUpdate2 (curRoutes, v1, r1Without, v2, nr2)
                                       in
                                         emit (nextRs, SOME (v1, v2))
                                       end;
                                     lpP (p + 1))
                              in lpP 0; lpV2 (v2 + 1) end
                        in lpV2 0; lpI (i + 1) end
                      end
                in lpI 0; lpV1 (v1 + 1) end
          in lpV1 0 end

      (* 4. Inter- & intra-route Exchange (swap two single nodes) *)
      val () =
        if !stop orelse not (#exchange ops) then ()
        else
          let
            fun lpV1 v1 =
              if v1 >= nv orelse !stop then ()
              else
                let
                  val r1 = Vector.sub (curRoutes, v1)
                  val len1 = Vector.sub (routeLens, v1)
                  fun lpI i =
                    if i >= len1 orelse !stop then ()
                    else
                      let
                        val u1 = List.nth (r1, i)
                        fun lpV2 v2 =
                          if v2 >= nv orelse !stop then ()
                          else if v2 <> v1 andalso Array.sub (isPdNode, u1) then lpV2 (v2 + 1)
                          else if not (S.vehicleAllowed (mv, u1, v2)) then lpV2 (v2 + 1)
                          else
                            let
                              val r2 = Vector.sub (curRoutes, v2)
                              val len2 = Vector.sub (routeLens, v2)
                              val jStart = if v2 = v1 then i + 1 else 0
                              fun lpJ j =
                                if j >= len2 orelse !stop then ()
                                else
                                  let val u2 = List.nth (r2, j)
                                  in
                                    if (v2 = v1 orelse not (Array.sub (isPdNode, u2)))
                                       andalso S.vehicleAllowed (mv, u2, v1) then
                                      let
                                        val nextRs =
                                          if v2 = v1 then
                                            vecUpdate (curRoutes, v1, replaceAt (replaceAt (r1, i, u2), j, u1))
                                          else
                                            vecUpdate2 (curRoutes, v1, replaceAt (r1, i, u2), v2, replaceAt (r2, j, u1))
                                      in
                                        emit (nextRs, SOME (v1, v2))
                                      end
                                    else ();
                                    lpJ (j + 1)
                                  end
                            in lpJ jStart; lpV2 (v2 + 1) end
                      in lpV2 v1; lpI (i + 1) end
                in lpI 0; lpV1 (v1 + 1) end
          in lpV1 0 end

      (* 5. Cross (inter-route 2-opt* prefix/suffix exchange) *)
      val () =
        if !stop orelse not (#cross ops) orelse nv < 2 then ()
        else
          let
            fun lpV1 v1 =
              if v1 >= nv - 1 orelse !stop then ()
              else
                let
                  val r1 = Vector.sub (curRoutes, v1)
                  val len1 = Vector.sub (routeLens, v1)
                  fun lpV2 v2 =
                    if v2 >= nv orelse !stop then ()
                    else
                      let
                        val r2 = Vector.sub (curRoutes, v2)
                        val len2 = Vector.sub (routeLens, v2)
                        fun lpI i =
                          if i > len1 orelse !stop then ()
                          else
                            let
                              val (pre1, suf1) = splitAt (r1, i)
                              fun lpJ j =
                                if j > len2 orelse !stop then ()
                                else
                                  (if (i = 0 andalso j = 0) orelse (i = len1 andalso j = len2) then ()
                                   else
                                     let
                                       val (pre2, suf2) = splitAt (r2, j)
                                       val nr1 = pre1 @ suf2
                                       val nr2 = pre2 @ suf1
                                     in
                                       emit (vecUpdate2 (curRoutes, v1, nr1, v2, nr2), SOME (v1, v2))
                                     end;
                                   lpJ (j + 1))
                            in lpJ 0; lpI (i + 1) end
                      in lpI 0; lpV2 (v2 + 1) end
                in lpV2 (v1 + 1); lpV1 (v1 + 1) end
          in lpV1 0 end

      (* 6. RelocatePair (move P&D pair to any valid (posP, posD) on any vehicle) *)
      val () =
        if !stop orelse not (#relocatePair ops) orelse npd = 0 then ()
        else
          let
            fun lpPd k =
              if k >= npd orelse !stop then ()
              else
                let
                  val pd = Vector.sub (pds, k)
                  val p = #pickup pd
                  val d = #delivery pd
                  val v1 = Array.sub (nodeVeh, p)
                in
                  if v1 < 0 then lpPd (k + 1)
                  else
                    let
                      val r1Rem = removeNodes (Vector.sub (curRoutes, v1), [p, d])
                      fun lpV2 v2 =
                        if v2 >= nv orelse !stop then ()
                        else if not (S.vehicleAllowed (mv, p, v2) andalso S.vehicleAllowed (mv, d, v2)) then
                          lpV2 (v2 + 1)
                        else
                          let
                            val base2 = if v2 = v1 then r1Rem else Vector.sub (curRoutes, v2)
                            val len2 = List.length base2
                            fun lpP posP =
                              if posP > len2 orelse !stop then ()
                              else
                                let
                                  fun lpD posD =
                                    if posD > len2 orelse !stop then ()
                                    else
                                      let
                                        val nr2 = F.insertPairAt (base2, posP, p, posD, d)
                                        val nextRs =
                                          if v2 = v1 then vecUpdate (curRoutes, v1, nr2)
                                          else vecUpdate2 (curRoutes, v1, r1Rem, v2, nr2)
                                      in
                                        emit (nextRs, SOME (v1, v2));
                                        lpD (posD + 1)
                                      end
                                in lpD posP; lpP (posP + 1) end
                          in lpP 0; lpV2 (v2 + 1) end
                    in lpV2 0; lpPd (k + 1) end
                end
          in lpPd 0 end

      (* 7. LightRelocatePair (relocate P&D pair directly after another pair's pickup/delivery) *)
      val () =
        if !stop orelse not (#lightRelocatePair ops) orelse npd < 2 then ()
        else
          let
            fun lpK1 k1 =
              if k1 >= npd orelse !stop then ()
              else
                let
                  val pd1 = Vector.sub (pds, k1)
                  val p1 = #pickup pd1
                  val d1 = #delivery pd1
                  val v1 = Array.sub (nodeVeh, p1)
                in
                  if v1 < 0 then lpK1 (k1 + 1)
                  else
                    let
                      val r1Rem = removeNodes (Vector.sub (curRoutes, v1), [p1, d1])
                      fun lpK2 k2 =
                        if k2 >= npd orelse !stop then ()
                        else if k2 = k1 then lpK2 (k2 + 1)
                        else
                          let
                            val pd2 = Vector.sub (pds, k2)
                            val p2 = #pickup pd2
                            val d2 = #delivery pd2
                            val v2 = Array.sub (nodeVeh, p2)
                          in
                            if v2 < 0 orelse not (S.vehicleAllowed (mv, p1, v2) andalso S.vehicleAllowed (mv, d1, v2)) then
                              lpK2 (k2 + 1)
                            else
                              let
                                val base2 = if v2 = v1 then r1Rem else Vector.sub (curRoutes, v2)
                                fun findPos (target, xs, idxP) =
                                  case xs of
                                    [] => ~1
                                  | h :: t => if h = target then idxP else findPos (target, t, idxP + 1)
                                val posP2 = findPos (p2, base2, 0)
                                val posD2 = findPos (d2, base2, 0)
                              in
                                if posP2 >= 0 andalso posD2 >= posP2 then
                                  let
                                    val nr2 = F.insertPairAt (base2, posP2 + 1, p1, posD2 + 1, d1)
                                    val nextRs =
                                      if v2 = v1 then vecUpdate (curRoutes, v1, nr2)
                                      else vecUpdate2 (curRoutes, v1, r1Rem, v2, nr2)
                                  in
                                    emit (nextRs, SOME (v1, v2))
                                  end
                                else ();
                                lpK2 (k2 + 1)
                              end
                          end
                    in lpK2 0; lpK1 (k1 + 1) end
                end
          in lpK1 0 end

      (* 8. RelocateNeighbors (relocate chain starting at n after m while successor arc < cost(m, n)) *)
      val () =
        if !stop orelse not (#relocateNeighbors ops) then ()
        else
          let
            fun lpV1 v1 =
              if v1 >= nv orelse !stop then ()
              else
                let
                  val r1 = Vector.sub (curRoutes, v1)
                  val len1 = Vector.sub (routeLens, v1)
                  val eval1 = Vector.sub (#arcEvaluators mv, v1)
                  fun lpI i =
                    if i >= len1 orelse !stop then ()
                    else
                      let
                        val u = List.nth (r1, i)
                        fun lpV2 v2 =
                          if v2 >= nv orelse !stop then ()
                          else
                            let
                              val r2 = Vector.sub (curRoutes, v2)
                              val len2 = Vector.sub (routeLens, v2)
                              val eval2 = Vector.sub (#arcEvaluators mv, v2)
                              fun lpJ j =
                                if j >= len2 orelse !stop then ()
                                else if v2 = v1 andalso j = i then lpJ (j + 1)
                                else
                                  let
                                    val mNode = List.nth (r2, j)
                                    val thresh = eval2 (mNode, u)
                                    (* Extend chain from i while arc cost < thresh (up to 4 nodes) *)
                                    fun grow (curEnd, prevN) =
                                      if curEnd >= len1 orelse curEnd - i >= 4 then curEnd
                                      else if v2 = v1 andalso curEnd = j then curEnd
                                      else
                                        let val nxt = List.nth (r1, curEnd)
                                        in
                                          if IntInf.< (eval1 (prevN, nxt), thresh) then grow (curEnd + 1, nxt)
                                          else curEnd
                                        end
                                    val endPos = grow (i + 1, u)
                                    val segLen = endPos - i
                                  in
                                    if segLen >= 2 then
                                      let
                                        val (pre1, seg, suf1) = sliceRange (r1, i, segLen)
                                        val r1Rem = pre1 @ suf1
                                        val nextRsOpt =
                                          if v2 = v1 then
                                            let val adjJ = if j > i then j - segLen else j
                                            in
                                              if adjJ >= 0 andalso adjJ < List.length r1Rem then
                                                let val (pA, pB) = splitAt (r1Rem, adjJ + 1)
                                                in SOME (vecUpdate (curRoutes, v1, pA @ seg @ pB)) end
                                              else NONE
                                            end
                                          else
                                            let val (pA, pB) = splitAt (r2, j + 1)
                                            in SOME (vecUpdate2 (curRoutes, v1, r1Rem, v2, pA @ seg @ pB)) end
                                      in
                                        case nextRsOpt of
                                          SOME nextRs => emit (nextRs, SOME (v1, v2))
                                        | NONE => ()
                                      end
                                    else ();
                                    lpJ (j + 1)
                                  end
                            in lpJ 0; lpV2 (v2 + 1) end
                      in lpV2 0; lpI (i + 1) end
                in lpI 0; lpV1 (v1 + 1) end
          in lpV1 0 end

      (* 9. RelocateSubtrip (move P&D-closed subtrip to another position or vehicle) *)
      val () =
        if !stop orelse not (#relocateSubtrip ops) orelse npd = 0 then ()
        else
          let
            fun lpV1 v1 =
              if v1 >= nv orelse !stop then ()
              else
                let
                  val r1 = Vector.sub (curRoutes, v1)
                  val subs = extractClosedSubtrips (mv, r1)
                in
                  List.app (fn (i, sl) =>
                    if !stop then ()
                    else
                      let
                        val (pre, seg, suf) = sliceRange (r1, i, sl)
                        val r1Rem = pre @ suf
                        fun lpV2 v2 =
                          if v2 >= nv orelse !stop then ()
                          else
                            let
                              val base2 = if v2 = v1 then r1Rem else Vector.sub (curRoutes, v2)
                              val len2 = List.length base2
                              fun lpP p =
                                if p > len2 orelse !stop then ()
                                else
                                  (if v2 = v1 andalso p = i then ()
                                   else
                                     let
                                       val (pA, pB) = splitAt (base2, p)
                                       val nr2 = pA @ seg @ pB
                                       val nextRs =
                                         if v2 = v1 then vecUpdate (curRoutes, v1, nr2)
                                         else vecUpdate2 (curRoutes, v1, r1Rem, v2, nr2)
                                     in emit (nextRs, SOME (v1, v2)) end;
                                   lpP (p + 1))
                            in lpP 0; lpV2 (v2 + 1) end
                      in lpV2 0 end) subs;
                  lpV1 (v1 + 1)
                end
          in lpV1 0 end

      (* 10. ExchangePair (swap two active P&D pairs) *)
      val () =
        if !stop orelse not (#exchangePair ops) orelse npd < 2 then ()
        else
          let
            fun lpK1 k1 =
              if k1 >= npd - 1 orelse !stop then ()
              else
                let
                  val pd1 = Vector.sub (pds, k1)
                  val p1 = #pickup pd1 val d1 = #delivery pd1
                  val v1 = Array.sub (nodeVeh, p1)
                in
                  if v1 < 0 then lpK1 (k1 + 1)
                  else
                    let
                      fun lpK2 k2 =
                        if k2 >= npd orelse !stop then ()
                        else
                          let
                            val pd2 = Vector.sub (pds, k2)
                            val p2 = #pickup pd2 val d2 = #delivery pd2
                            val v2 = Array.sub (nodeVeh, p2)
                          in
                            if v2 < 0 orelse v2 = v1 then lpK2 (k2 + 1)
                            else
                              let
                                val r1 = Vector.sub (curRoutes, v1)
                                val r2 = Vector.sub (curRoutes, v2)
                                val nr1 = List.map (fn u => if u = p1 then p2 else if u = d1 then d2 else u) r1
                                val nr2 = List.map (fn u => if u = p2 then p1 else if u = d2 then d1 else u) r2
                              in
                                emit (vecUpdate2 (curRoutes, v1, nr1, v2, nr2), SOME (v1, v2));
                                lpK2 (k2 + 1)
                              end
                          end
                    in lpK2 (k1 + 1); lpK1 (k1 + 1) end
                end
          in lpK1 0 end

      (* 11. ExchangeSubtrip (swap two P&D-closed subtrips between routes) *)
      val () =
        if !stop orelse not (#exchangeSubtrip ops) orelse npd < 2 orelse nv < 2 then ()
        else
          let
            val allSubs = Vector.tabulate (nv, fn v => extractClosedSubtrips (mv, Vector.sub (curRoutes, v)))
            fun lpV1 v1 =
              if v1 >= nv - 1 orelse !stop then ()
              else
                let
                  val r1 = Vector.sub (curRoutes, v1)
                  val s1s = Vector.sub (allSubs, v1)
                  fun lpV2 v2 =
                    if v2 >= nv orelse !stop then ()
                    else
                      let
                        val r2 = Vector.sub (curRoutes, v2)
                        val s2s = Vector.sub (allSubs, v2)
                      in
                        List.app (fn (i1, l1) =>
                          List.app (fn (i2, l2) =>
                            if !stop then ()
                            else
                              let
                                val (a1, m1, b1) = sliceRange (r1, i1, l1)
                                val (a2, m2, b2) = sliceRange (r2, i2, l2)
                              in
                                emit (vecUpdate2 (curRoutes, v1, a1 @ m2 @ b1, v2, a2 @ m1 @ b2), SOME (v1, v2))
                              end) s2s) s1s;
                        lpV2 (v2 + 1)
                      end
                in lpV2 (v1 + 1); lpV1 (v1 + 1) end
          in lpV1 0 end

      (* 12. RelocateExpensiveChain (cut pairs among top-K expensive arcs and relocate enclosed chain) *)
      val () =
        if !stop orelse not (#relocateExpensiveChain ops) then ()
        else
          let
            fun lpV1 v1 =
              if v1 >= nv orelse !stop then ()
              else
                let
                  val r1 = Vector.sub (curRoutes, v1)
                  val len1 = Vector.sub (routeLens, v1)
                in
                  if len1 < 2 then lpV1 (v1 + 1)
                  else
                    let
                      val s1 = I.startOfVehicle (idx, v1)
                      val e1 = I.endOfVehicle (idx, v1)
                      val eval1 = Vector.sub (#arcEvaluators mv, v1)
                      val arr1 = Vector.fromList r1
                      (* Position k in 0..len1 represents arc before index k (k=0: s1->r[0], k=len1: r[len1-1]->e1) *)
                      val arcCosts =
                        List.tabulate (len1 + 1, fn k =>
                          let
                            val u = if k = 0 then s1 else Vector.sub (arr1, k - 1)
                            val w = if k = len1 then e1 else Vector.sub (arr1, k)
                          in (eval1 (u, w), k) end)
                      val topK =
                        let
                          val sorted = ListSort.sort (fn ((c1, _), (c2, _)) => IntInf.compare (c2, c1)) arcCosts
                        in List.take (sorted, Int.min (4, List.length sorted)) end
                      val cuts = ListSort.sort Int.compare (List.map #2 topK)
                      fun tryPairs [] = ()
                        | tryPairs (c1 :: rest) =
                            (List.app (fn c2 =>
                               if !stop orelse c2 <= c1 orelse c2 - c1 >= len1 then ()
                               else
                                 let
                                   val (pre, seg, suf) = sliceRange (r1, c1, c2 - c1)
                                   val r1Rem = pre @ suf
                                   fun lpV2 v2 =
                                     if v2 >= nv orelse !stop then ()
                                     else
                                       let
                                         val base2 = if v2 = v1 then r1Rem else Vector.sub (curRoutes, v2)
                                         val len2 = List.length base2
                                         fun lpP p =
                                           if p > len2 orelse !stop then ()
                                           else
                                             (if v2 = v1 andalso p = c1 then ()
                                              else
                                                let
                                                  val (pA, pB) = splitAt (base2, p)
                                                  val nr2 = pA @ seg @ pB
                                                  val nextRs =
                                                    if v2 = v1 then vecUpdate (curRoutes, v1, nr2)
                                                    else vecUpdate2 (curRoutes, v1, r1Rem, v2, nr2)
                                                in emit (nextRs, SOME (v1, v2)) end;
                                              lpP (p + 1))
                                       in lpP 0; lpV2 (v2 + 1) end
                                 in lpV2 0 end) rest;
                             tryPairs rest)
                    in
                      tryPairs cuts;
                      lpV1 (v1 + 1)
                    end
                end
          in lpV1 0 end

      (* 13. LinKernighan (intra-route 3-opt & sequential 2-opt gain chains) *)
      val () =
        if !stop orelse not (#linKernighan ops) then ()
        else
          let
            fun lpV v =
              if v >= nv orelse !stop then ()
              else
                let
                  val r = Vector.sub (curRoutes, v)
                  val len = Vector.sub (routeLens, v)
                in
                  if len < 5 then lpV (v + 1)
                  else
                    let
                      val step = Int.max (1, len div 8)
                      fun lpI i =
                        if i >= len - 3 orelse !stop then ()
                        else
                          let
                            fun lpJ j =
                              if j >= len - 1 orelse !stop then ()
                              else
                                let
                                  fun lpK k =
                                    if k >= len orelse !stop then ()
                                    else
                                      let
                                        val (a, rest1) = splitAt (r, i)
                                        val (b, rest2) = splitAt (rest1, j - i)
                                        val (c, d) = splitAt (rest2, k - j)
                                        (* 3-opt reconnections that are not simple 2-opt *)
                                        val cands = [
                                          a @ List.rev b @ List.rev c @ d,
                                          a @ c @ b @ d,
                                          a @ c @ List.rev b @ d,
                                          a @ List.rev c @ b @ d
                                        ]
                                      in
                                        List.app (fn nr => emit (vecUpdate (curRoutes, v, nr), SOME (v, v))) cands;
                                        lpK (k + step)
                                      end
                                in lpK (j + 1); lpJ (j + step) end
                          in lpJ (i + 1); lpI (i + step) end
                    in lpI 0; lpV (v + 1) end
                end
          in lpV 0 end

      (* 14. TspOpt (sliding exact Held-Karp DP via GraphExact.exactHamiltonianPath) *)
      val () =
        if !stop orelse not (#tspOpt ops) then ()
        else
          let
            val graphLim : GraphLimits.limits = {
              maxNodes = 32,
              maxEdges = 1024,
              maxCrossings = #maxCrossings GraphLimits.default,
              maxIsoStates = #maxIsoStates GraphLimits.default,
              exactBudget = {maxNodes = 32, maxSteps = 20000, maxPivots = 1000}
            }
            fun lpV v =
              if v >= nv orelse !stop then ()
              else
                let
                  val r = Vector.sub (curRoutes, v)
                  val len = Vector.sub (routeLens, v)
                  val win = Int.min (len, 7)
                in
                  if win < 4 then lpV (v + 1)
                  else
                    let
                      val sV = I.startOfVehicle (idx, v)
                      val eV = I.endOfVehicle (idx, v)
                      val evalV = Vector.sub (#arcEvaluators mv, v)
                      val arr = Vector.fromList r
                      val stride = Int.max (1, win div 2)
                      fun slide i =
                        if i + win > len orelse !stop then ()
                        else
                          let
                            val prevNode = if i = 0 then sV else Vector.sub (arr, i - 1)
                            val nextNode = if i + win = len then eV else Vector.sub (arr, i + win)
                            val k = win + 2
                            fun localToIdx loc =
                              if loc = 0 then prevNode
                              else if loc = k - 1 then nextNode
                              else Vector.sub (arr, i + loc - 1)
                            val edgesRev = ref ([] : {src : int, dst : int, weight : real, directed : bool} list)
                            val () =
                              let
                                fun addE a =
                                  if a >= k - 1 then ()
                                  else
                                    let
                                      fun addB b =
                                        if b >= k then ()
                                        else
                                          (if a <> b andalso not (a = 0 andalso b = k - 1) andalso b <> 0 then
                                             edgesRev := {
                                               src = a, dst = b,
                                               weight = Real.fromLargeInt (evalV (localToIdx a, localToIdx b)),
                                               directed = true
                                             } :: !edgesRev
                                           else ();
                                           addB (b + 1))
                                    in addB 1; addE (a + 1) end
                              in addE 0 end
                            val g = GraphCsr.fromEdges {
                              direction = GraphCsr.Directed,
                              nodeCount = k,
                              edges = !edgesRev
                            }
                            val resOpt =
                              GraphExact.exactHamiltonianPath graphLim (GraphCsr.fullView g, SOME 0, SOME (k - 1))
                              handle GraphError.GraphError _ => NONE
                          in
                            (case resOpt of
                               NONE => ()
                             | SOME {path, ...} =>
                                 let
                                   val inner = List.mapPartial (fn loc =>
                                     if loc > 0 andalso loc < k - 1 then SOME (localToIdx loc) else NONE) path
                                 in
                                   if List.length inner = win then
                                     let
                                       val (pre, _, suf) = sliceRange (r, i, win)
                                       val nr = pre @ inner @ suf
                                     in
                                       if nr <> r then emit (vecUpdate (curRoutes, v, nr), SOME (v, v))
                                       else ()
                                     end
                                   else ()
                                 end);
                            slide (i + stride)
                          end
                    in slide 0; lpV (v + 1) end
                end
          in lpV 0 end

      (* ---- Inactive / Disjunction Operators (15..21) ---- *)

      val hasDisj = Vector.length (#disjunctions mv) > 0

      (* 15. MakeActive *)
      val () =
        if !stop orelse not (#makeActive ops) orelse List.null curUnperf then ()
        else
          let
            val handled = Array.array (ni, false)
            fun tryU u =
              if !stop orelse Array.sub (handled, u) then ()
              else
                let
                  val pdOpt =
                    Vector.find (fn (pd : M.pickup_delivery) => #pickup pd = u orelse #delivery pd = u) pds
                in
                  case pdOpt of
                    NONE =>
                      (Array.update (handled, u, true);
                       let
                         fun lpV v =
                           if v >= nv orelse !stop then ()
                           else if not (S.vehicleAllowed (mv, u, v)) then lpV (v + 1)
                           else
                             let
                               val r = Vector.sub (curRoutes, v)
                               val len = Vector.sub (routeLens, v)
                               fun lpP p =
                                 if p > len orelse !stop then ()
                                 else (emit (vecUpdate (curRoutes, v, F.listInsertAt (r, p, u)), NONE); lpP (p + 1))
                             in lpP 0; lpV (v + 1) end
                       in lpV 0 end)
                  | SOME pd =>
                      let val pp = #pickup pd val dd = #delivery pd
                      in
                        Array.update (handled, pp, true);
                        Array.update (handled, dd, true);
                        let
                          fun lpV v =
                            if v >= nv orelse !stop then ()
                            else if not (S.vehicleAllowed (mv, pp, v) andalso S.vehicleAllowed (mv, dd, v)) then lpV (v + 1)
                            else
                              let
                                val r = Vector.sub (curRoutes, v)
                                val len = Vector.sub (routeLens, v)
                                fun lpP posP =
                                  if posP > len orelse !stop then ()
                                  else
                                    let
                                      fun lpD posD =
                                        if posD > len orelse !stop then ()
                                        else
                                          (emit (vecUpdate (curRoutes, v, F.insertPairAt (r, posP, pp, posD, dd)), NONE);
                                           lpD (posD + 1))
                                    in lpD posP; lpP (posP + 1) end
                              in lpP 0; lpV (v + 1) end
                        in lpV 0 end
                      end
                end
          in List.app tryU curUnperf end

      (* 16. MakeInactive *)
      val () =
        if !stop orelse not (#makeInactive ops) orelse not hasDisj then ()
        else
          let
            fun lpV v =
              if v >= nv orelse !stop then ()
              else
                let
                  val r = Vector.sub (curRoutes, v)
                  val len = Vector.sub (routeLens, v)
                  fun lpI i =
                    if i >= len orelse !stop then ()
                    else
                      let val u = List.nth (r, i)
                      in
                        if not (Array.sub (isPdNode, u)) then
                          emit (vecUpdate (curRoutes, v, #2 (removeAt (r, i))), NONE)
                        else
                          (case Vector.find (fn (pd : M.pickup_delivery) => #pickup pd = u) pds of
                             SOME pd =>
                               emit (vecUpdate (curRoutes, v, removeNodes (r, [#pickup pd, #delivery pd])), NONE)
                           | NONE => ());
                        lpI (i + 1)
                      end
                in lpI 0; lpV (v + 1) end
          in lpV 0 end

      (* 17. MakeChainInactive *)
      val () =
        if !stop orelse not (#makeChainInactive ops) orelse not hasDisj then ()
        else
          let
            fun lpV v =
              if v >= nv orelse !stop then ()
              else
                let
                  val r = Vector.sub (curRoutes, v)
                  val len = Vector.sub (routeLens, v)
                  fun lpSl sl =
                    if sl > 3 orelse sl > len orelse !stop then ()
                    else
                      let
                        fun lpI i =
                          if i + sl > len orelse !stop then ()
                          else
                            let val (pre, _, suf) = sliceRange (r, i, sl)
                            in emit (vecUpdate (curRoutes, v, pre @ suf), NONE); lpI (i + 1) end
                      in lpI 0; lpSl (sl + 1) end
                in lpSl 2; lpV (v + 1) end
          in lpV 0 end

      (* 18. SwapActive *)
      val () =
        if !stop orelse not (#swapActive ops) orelse List.null curUnperf then ()
        else
          List.app (fn uInact =>
            if !stop orelse Array.sub (isPdNode, uInact) then ()
            else
              let
                fun lpV v =
                  if v >= nv orelse !stop then ()
                  else if not (S.vehicleAllowed (mv, uInact, v)) then lpV (v + 1)
                  else
                    let
                      val r = Vector.sub (curRoutes, v)
                      val len = Vector.sub (routeLens, v)
                      fun lpI i =
                        if i >= len orelse !stop then ()
                        else
                          let val uAct = List.nth (r, i)
                          in
                            if not (Array.sub (isPdNode, uAct)) then
                              emit (vecUpdate (curRoutes, v, replaceAt (r, i, uInact)), NONE)
                            else ();
                            lpI (i + 1)
                          end
                    in lpI 0; lpV (v + 1) end
              in lpV 0 end) curUnperf

      (* 19. SwapActiveChain *)
      val () =
        if !stop orelse not (#swapActiveChain ops) orelse List.null curUnperf then ()
        else
          List.app (fn uInact =>
            if !stop orelse Array.sub (isPdNode, uInact) then ()
            else
              let
                fun lpV v =
                  if v >= nv orelse !stop then ()
                  else if not (S.vehicleAllowed (mv, uInact, v)) then lpV (v + 1)
                  else
                    let
                      val r = Vector.sub (curRoutes, v)
                      val len = Vector.sub (routeLens, v)
                      fun lpSl sl =
                        if sl > 3 orelse sl > len orelse !stop then ()
                        else
                          let
                            fun lpI i =
                              if i + sl > len orelse !stop then ()
                              else
                                let val (pre, _, suf) = sliceRange (r, i, sl)
                                in emit (vecUpdate (curRoutes, v, pre @ (uInact :: suf)), NONE); lpI (i + 1) end
                          in lpI 0; lpSl (sl + 1) end
                    in lpSl 2; lpV (v + 1) end
              in lpV 0 end) curUnperf

      (* 20. ExtendedSwapActive *)
      val () =
        if !stop orelse not (#extendedSwapActive ops) orelse List.null curUnperf then ()
        else
          List.app (fn uInact =>
            if !stop orelse Array.sub (isPdNode, uInact) then ()
            else
              let
                fun lpV1 v1 =
                  if v1 >= nv orelse !stop then ()
                  else
                    let
                      val r1 = Vector.sub (curRoutes, v1)
                      val len1 = Vector.sub (routeLens, v1)
                      fun lpI i =
                        if i >= len1 orelse !stop then ()
                        else
                          let val (uAct, r1Rem) = removeAt (r1, i)
                          in
                            if Array.sub (isPdNode, uAct) then lpI (i + 1)
                            else
                              let
                                fun lpV2 v2 =
                                  if v2 >= nv orelse !stop then ()
                                  else if not (S.vehicleAllowed (mv, uInact, v2)) then lpV2 (v2 + 1)
                                  else
                                    let
                                      val base2 = if v2 = v1 then r1Rem else Vector.sub (curRoutes, v2)
                                      val len2 = List.length base2
                                      fun lpP p =
                                        if p > len2 orelse !stop then ()
                                        else
                                          let
                                            val nr2 = F.listInsertAt (base2, p, uInact)
                                            val nextRs =
                                              if v2 = v1 then vecUpdate (curRoutes, v1, nr2)
                                              else vecUpdate2 (curRoutes, v1, r1Rem, v2, nr2)
                                          in emit (nextRs, NONE); lpP (p + 1) end
                                    in lpP 0; lpV2 (v2 + 1) end
                              in lpV2 0; lpI (i + 1) end
                          end
                    in lpI 0; lpV1 (v1 + 1) end
              in lpV1 0 end) curUnperf

      (* 21. RelocateAndMakeActive *)
      val () =
        if !stop orelse not (#relocateAndMakeActive ops) orelse List.null curUnperf then ()
        else
          List.app (fn uInact =>
            if !stop orelse Array.sub (isPdNode, uInact) then ()
            else
              let
                fun lpV1 v1 =
                  if v1 >= nv orelse !stop then ()
                  else if not (S.vehicleAllowed (mv, uInact, v1)) then lpV1 (v1 + 1)
                  else
                    let
                      val r1 = Vector.sub (curRoutes, v1)
                      val len1 = Vector.sub (routeLens, v1)
                      fun lpI i =
                        if i >= len1 orelse !stop then ()
                        else
                          let val uAct = List.nth (r1, i)
                          in
                            if Array.sub (isPdNode, uAct) then lpI (i + 1)
                            else
                              let
                                val r1Replaced = replaceAt (r1, i, uInact)
                                fun lpV2 v2 =
                                  if v2 >= nv orelse !stop then ()
                                  else if v2 = v1 orelse not (S.vehicleAllowed (mv, uAct, v2)) then lpV2 (v2 + 1)
                                  else
                                    let
                                      val r2 = Vector.sub (curRoutes, v2)
                                      val len2 = Vector.sub (routeLens, v2)
                                      fun lpP p =
                                        if p > len2 orelse !stop then ()
                                        else
                                          (emit (vecUpdate2 (curRoutes, v1, r1Replaced, v2, F.listInsertAt (r2, p, uAct)), NONE);
                                           lpP (p + 1))
                                    in lpP 0; lpV2 (v2 + 1) end
                              in lpV2 0; lpI (i + 1) end
                          end
                    in lpI 0; lpV1 (v1 + 1) end
              in lpV1 0 end) curUnperf

      (* ---- Large Neighborhood Search (LNS) Operators (22..26) ---- *)

      fun lnsReinsert (partialRoutes : int list vector, useFullCost : bool) : int list vector =
        let
          val reqs = F.buildRequests mv
          val nr = Vector.length reqs
          val di = F.analyzeDisjunctions mv
          val routesArr = Array.tabulate (nv, fn v => Vector.sub (partialRoutes, v))
          val activeArr = Array.array (ni, false)
          val () =
            Vector.app (fn vis => List.app (fn u => Array.update (activeArr, u, true)) vis) partialRoutes
          val inserted =
            Array.tabulate (nr, fn ri =>
              List.all (fn u => Array.sub (activeArr, u)) (F.reqNodes (Vector.sub (reqs, ri))))
          val () = F.insertRemaining (mv, di, useFullCost, reqs, inserted, activeArr, routesArr)
        in
          Array.vector routesArr
        end

      fun stripWithMates (rs : int list vector, toDrop : int list) : int list vector =
        let
          val dropSet = Array.array (ni, false)
          val () = List.app (fn u => Array.update (dropSet, u, true)) toDrop
          val () =
            Vector.app (fn (pd : M.pickup_delivery) =>
              if Array.sub (dropSet, #pickup pd) orelse Array.sub (dropSet, #delivery pd) then
                (Array.update (dropSet, #pickup pd, true); Array.update (dropSet, #delivery pd, true))
              else ()) pds
        in
          Vector.map (fn vis => List.filter (fn u => not (Array.sub (dropSet, u))) vis) rs
        end

      (* 22. PathLns *)
      val () =
        if !stop orelse not (#pathLns ops) then ()
        else
          let
            fun lpV v =
              if v >= nv orelse !stop then ()
              else
                let
                  val r = Vector.sub (curRoutes, v)
                  val len = Vector.sub (routeLens, v)
                in
                  if len < 2 then lpV (v + 1)
                  else
                    let
                      val chunk = Int.min (len, Int.max (2, len div 3))
                      val (pos, g1) = Random.int (0, len - chunk) (!rngRef)
                      val () = rngRef := g1
                      val (_, mid, _) = sliceRange (r, pos, chunk)
                      val cand = lnsReinsert (stripWithMates (curRoutes, mid), false)
                    in
                      emit (cand, NONE);
                      lpV (v + 1)
                    end
                end
          in lpV 0 end

      (* 23. FullPathLns *)
      val () =
        if !stop orelse not (#fullPathLns ops) orelse nv < 2 then ()
        else
          let
            fun lpV v =
              if v >= nv orelse !stop then ()
              else
                let val r = Vector.sub (curRoutes, v)
                in
                  if not (List.null r) then
                    let val cand = lnsReinsert (stripWithMates (curRoutes, r), false)
                    in emit (cand, NONE) end
                  else ();
                  lpV (v + 1)
                end
          in lpV 0 end

      (* 24. InactiveLns *)
      val () =
        if !stop orelse not (#inactiveLns ops) orelse List.null curUnperf then ()
        else
          let
            val eval0 = Vector.sub (#arcEvaluators mv, 0)
            val seedU = hd curUnperf
            val activeNodes = List.concat (List.tabulate (nv, fn v => Vector.sub (curRoutes, v)))
            val closeNodes =
              let
                val sorted =
                  ListSort.sort (fn (a, b) => IntInf.compare (eval0 (seedU, a), eval0 (seedU, b))) activeNodes
              in List.take (sorted, Int.min (4, List.length sorted)) end
            val cand = lnsReinsert (stripWithMates (curRoutes, closeNodes), true)
          in
            emit (cand, NONE)
          end

      (* 25. InsertionLns (remove random cluster of close nodes and reinsert) *)
      val () =
        if !stop orelse not (#insertionLns ops) then ()
        else
          let
            val activeNodes = List.concat (List.tabulate (nv, fn v => Vector.sub (curRoutes, v)))
            val nAct = List.length activeNodes
          in
            if nAct >= 3 then
              let
                val (pickIdx, g1) = Random.int (0, nAct - 1) (!rngRef)
                val () = rngRef := g1
                val seedU = List.nth (activeNodes, pickIdx)
                val eval0 = Vector.sub (#arcEvaluators mv, 0)
                val kRem = Int.min (nAct, Int.max (2, Int.min (6, nAct div 3)))
                val sorted =
                  ListSort.sort (fn (a, b) => IntInf.compare (eval0 (seedU, a), eval0 (seedU, b))) activeNodes
                val toDrop = List.take (sorted, kRem)
                val cand = lnsReinsert (stripWithMates (curRoutes, toDrop), false)
              in
                emit (cand, NONE)
              end
            else ()
          end

      (* 26. GlobalCheapestInsertionLns (remove most expensive arc endpoints and reinsert with full cost) *)
      val () =
        if !stop orelse not (#globalCheapestInsertionLns ops) then ()
        else
          let
            val scoredRev = ref ([] : (IntInf.int * int) list)
            val () =
              Vector.appi (fn (v, vis) =>
                let
                  val evalV = Vector.sub (#arcEvaluators mv, v)
                  val sV = I.startOfVehicle (idx, v)
                  val eV = I.endOfVehicle (idx, v)
                  fun walk (prev, []) = ()
                    | walk (prev, [u]) =
                        scoredRev := (IntInf.+ (evalV (prev, u), evalV (u, eV)), u) :: !scoredRev
                    | walk (prev, u :: nxt :: rest) =
                        (scoredRev := (IntInf.+ (evalV (prev, u), evalV (u, nxt)), u) :: !scoredRev;
                         walk (u, nxt :: rest))
                in walk (sV, vis) end) curRoutes
            val sorted = ListSort.sort (fn ((c1, _), (c2, _)) => IntInf.compare (c2, c1)) (!scoredRev)
            val nAct = List.length sorted
          in
            if nAct >= 2 then
              let
                val kRem = Int.min (nAct, Int.max (2, Int.min (5, nAct div 3)))
                val toDrop = List.map #2 (List.take (sorted, kRem))
                val cand = lnsReinsert (stripWithMates (curRoutes, toDrop), true)
              in
                emit (cand, NONE)
              end
            else ()
          end
    in
      ()
    end

  (* ---- Fast Candidate Evaluation (O(route_len) Delta When Possible) ---- *)

  fun evalCandidateDelta
        (mv : M.model_view,
         hasGlobalSpan : bool,
         penMap : int IntMap.map,
         penUnit : IntInf.int,
         curRoutes : int list vector,
         curTrueCost : IntInf.int,
         curLocalCosts : IntInf.int array,
         candRoutes : int list vector,
         touchedOpt : (int * int) option) : (IntInf.int * IntInf.int * S.eval_solution option) option =
    case touchedOpt of
      SOME (v1, v2) =>
        if hasGlobalSpan then
          (case S.evaluateSolution (mv, candRoutes) of
             NONE => NONE
           | SOME ev =>
               let val pen = glsPenaltyOfRoutes (mv, penMap, penUnit, candRoutes)
               in SOME (#totalCost ev, IntInf.+ (#totalCost ev, pen), SOME ev) end)
        else if v1 = v2 then
          let val nr1 = Vector.sub (candRoutes, v1)
          in
            case S.routeTotalLocalCost (mv, v1, nr1) of
              NONE => NONE
            | SOME newLoc1 =>
                let
                  val trueDelta = IntInf.- (newLoc1, Array.sub (curLocalCosts, v1))
                  val newTrue = IntInf.+ (curTrueCost, trueDelta)
                  val oldPen1 = glsPenaltyOfSingleRoute (mv, penMap, penUnit, v1, Vector.sub (curRoutes, v1))
                  val newPen1 = glsPenaltyOfSingleRoute (mv, penMap, penUnit, v1, nr1)
                  val penDelta = IntInf.- (newPen1, oldPen1)
                  val curPenAll = glsPenaltyOfRoutes (mv, penMap, penUnit, curRoutes)
                in
                  SOME (newTrue, IntInf.+ (newTrue, IntInf.+ (curPenAll, penDelta)), NONE)
                end
          end
        else
          let
            val nr1 = Vector.sub (candRoutes, v1)
            val nr2 = Vector.sub (candRoutes, v2)
          in
            case S.routeTotalLocalCost (mv, v1, nr1) of
              NONE => NONE
            | SOME newLoc1 =>
                (case S.routeTotalLocalCost (mv, v2, nr2) of
                   NONE => NONE
                 | SOME newLoc2 =>
                     let
                       val trueDelta =
                         IntInf.- (IntInf.+ (newLoc1, newLoc2),
                                   IntInf.+ (Array.sub (curLocalCosts, v1), Array.sub (curLocalCosts, v2)))
                       val newTrue = IntInf.+ (curTrueCost, trueDelta)
                       val oldP =
                         IntInf.+ (glsPenaltyOfSingleRoute (mv, penMap, penUnit, v1, Vector.sub (curRoutes, v1)),
                                   glsPenaltyOfSingleRoute (mv, penMap, penUnit, v2, Vector.sub (curRoutes, v2)))
                       val newP =
                         IntInf.+ (glsPenaltyOfSingleRoute (mv, penMap, penUnit, v1, nr1),
                                   glsPenaltyOfSingleRoute (mv, penMap, penUnit, v2, nr2))
                       val curPenAll = glsPenaltyOfRoutes (mv, penMap, penUnit, curRoutes)
                     in
                       SOME (newTrue, IntInf.+ (newTrue, IntInf.+ (curPenAll, IntInf.- (newP, oldP))), NONE)
                     end)
          end
    | NONE =>
        (case S.evaluateSolution (mv, candRoutes) of
           NONE => NONE
         | SOME ev =>
             let val pen = glsPenaltyOfRoutes (mv, penMap, penUnit, candRoutes)
             in SOME (#totalCost ev, IntInf.+ (#totalCost ev, pen), SOME ev) end)

  fun computeLocalCosts (mv : M.model_view, routes : int list vector) : IntInf.int array =
    Array.tabulate (Vector.length routes, fn v =>
      case S.routeTotalLocalCost (mv, v, Vector.sub (routes, v)) of
        SOME c => c
      | NONE => z0)

  fun averageArcCost (mv : M.model_view, routes : int list vector) : real =
    let
      val nv = Vector.length routes
      val sumC = ref z0
      val cnt = ref 0
      fun lp v =
        if v >= nv then ()
        else
          let
            val evalV = Vector.sub (#arcEvaluators mv, v)
            val arcs = routeArcs (mv, v, Vector.sub (routes, v))
          in
            List.app (fn (a, b) =>
              (sumC := IntInf.+ (!sumC, IntInf.abs (evalV (a, b))); cnt := !cnt + 1)) arcs;
            lp (v + 1)
          end
      val () = lp 0
    in
      if !cnt = 0 then 1.0
      else Real.max (1.0, Real.fromLargeInt (!sumC) / Real.fromInt (!cnt))
    end

  (* ---- Metaheuristic 1: Greedy Descent (Also Used as Intensifier by GLS & ILS) ---- *)

  fun runGreedyWithPenalties
        (mv : M.model_view,
         ops : operators,
         penMap : int IntMap.map,
         penUnit : IntInf.int,
         initRoutes : int list vector,
         initEval : S.eval_solution,
         maxSteps : int,
         maxSolutions : int,
         rng0 : Random.gen) : ls_result =
    let
      val hasGlobalSpan = Vector.exists (fn (d : M.dimension_view) => #globalSpanCostCoeff d <> z0) (#dimensions mv)
      val curRoutes = ref initRoutes
      val curEval = ref initEval
      val curTrueCost = ref (#totalCost initEval)
      val curAugCost = ref (IntInf.+ (#totalCost initEval, glsPenaltyOfRoutes (mv, penMap, penUnit, initRoutes)))
      val curLocal = ref (computeLocalCosts (mv, initRoutes))
      val steps = ref 0
      val sols = ref 1
      val rngRef = ref rng0
      val localOpt = ref false

      fun outerLoop () =
        if !steps >= maxSteps orelse !sols >= maxSolutions then ()
        else
          let
            val improved = ref false
            fun consider (candRoutes, touchedOpt) =
              if !steps >= maxSteps orelse !sols >= maxSolutions then true
              else
                (steps := !steps + 1;
                 case evalCandidateDelta (mv, hasGlobalSpan, penMap, penUnit,
                                          !curRoutes, !curTrueCost, !curLocal, candRoutes, touchedOpt) of
                   NONE => false
                 | SOME (newTrue, newAug, evOpt) =>
                     if IntInf.< (newAug, !curAugCost)
                        orelse (newAug = !curAugCost andalso IntInf.< (newTrue, !curTrueCost)) then
                       let
                         val finalEvOpt =
                           case evOpt of
                             SOME ev => SOME ev
                           | NONE => S.evaluateSolution (mv, candRoutes)
                       in
                         case finalEvOpt of
                           NONE => false
                         | SOME ev =>
                             (curRoutes := candRoutes;
                              curEval := ev;
                              curTrueCost := #totalCost ev;
                              curAugCost := IntInf.+ (#totalCost ev, glsPenaltyOfRoutes (mv, penMap, penUnit, candRoutes));
                              curLocal := computeLocalCosts (mv, candRoutes);
                              sols := !sols + 1;
                              improved := true;
                              true)
                       end
                     else false)
            val () = generateNeighborhood (mv, ops, !curRoutes, #unperformed (!curEval), rngRef, consider)
          in
            if !improved then outerLoop ()
            else if !steps < maxSteps andalso !sols < maxSolutions then localOpt := true
            else ()
          end
      val () = outerLoop ()
    in
      {
        routes = !curRoutes,
        eval = !curEval,
        steps = !steps,
        solutionsFound = !sols,
        reachedLocalOpt = !localOpt,
        rng = !rngRef
      }
    end

  (* ---- Metaheuristic 2: Guided Local Search (GLS) ---- *)

  fun runGls (mv : M.model_view, cfg : ls_config, initRoutes : int list vector, initEval : S.eval_solution) : ls_result =
    let
      val ni = I.numIndices (#index mv)
      val nv = I.numVehicles (#index mv)
      val avgArc = averageArcCost (mv, initRoutes)
      val lambda = if Real.isFinite (#glsLambda cfg) andalso #glsLambda cfg > 0.0 then #glsLambda cfg else 0.1
      val penUnit =
        let val p = Real.toLargeInt IEEEReal.TO_NEAREST (Real.max (1.0, lambda * avgArc))
        in if IntInf.< (p, z1) then z1 else p end
      val penMap = ref (IntMap.empty : int IntMap.map)
      val curRoutes = ref initRoutes
      val curEval = ref initEval
      val bestRoutes = ref initRoutes
      val bestEval = ref initEval
      val totalSteps = ref 0
      val totalSols = ref 1
      val rngRef = ref (#rng cfg)
      val maxSteps = #maxSteps cfg
      val maxSols = #maxSolutions cfg

      fun penalizeMaxUtility (rs : int list vector) : unit =
        let
          val maxUtil = ref ~1.0
          val maxKeys = ref ([] : int list)
          fun scanV v =
            if v >= nv then ()
            else
              let
                val evalV = Vector.sub (#arcEvaluators mv, v)
                val arcs = routeArcs (mv, v, Vector.sub (rs, v))
              in
                List.app (fn (a, b) =>
                  let
                    val k = arcKey (ni, a, b)
                    val p = case IntMap.find (!penMap, k) of SOME c => c | NONE => 0
                    val costR = Real.fromLargeInt (evalV (a, b))
                    val util = costR / Real.fromInt (1 + p)
                  in
                    if util > !maxUtil + 1.0e~9 then
                      (maxUtil := util; maxKeys := [k])
                    else if Real.abs (util - !maxUtil) <= 1.0e~9 then
                      maxKeys := k :: !maxKeys
                    else ()
                  end) arcs;
                scanV (v + 1)
              end
          val () = scanV 0
        in
          List.app (fn k =>
            let val p = case IntMap.find (!penMap, k) of SOME c => c | NONE => 0
            in penMap := IntMap.insert (!penMap, k, p + 1) end) (!maxKeys)
        end

      fun glsLoop iters =
        if !totalSteps >= maxSteps orelse !totalSols >= maxSols orelse iters >= 40 then ()
        else
          let
            val remSteps = maxSteps - !totalSteps
            val remSols = maxSols - !totalSols + 1
            val res =
              runGreedyWithPenalties
                (mv, #operators cfg, !penMap, penUnit, !curRoutes, !curEval, remSteps, remSols, !rngRef)
            val () = totalSteps := !totalSteps + #steps res
            val () = totalSols := !totalSols + Int.max (0, #solutionsFound res - 1)
            val () = rngRef := #rng res
            val () = curRoutes := #routes res
            val () = curEval := #eval res
            val () =
              if IntInf.< (#totalCost (#eval res), #totalCost (!bestEval)) then
                (bestRoutes := #routes res;
                 bestEval := #eval res;
                 if #glsResetOnNewBest cfg then penMap := IntMap.empty else ())
              else ()
          in
            if !totalSteps >= maxSteps orelse !totalSols >= maxSols then ()
            else
              (penalizeMaxUtility (!curRoutes);
               totalSteps := !totalSteps + 1;
               glsLoop (iters + 1))
          end
      val () = glsLoop 0
    in
      {
        routes = !bestRoutes,
        eval = !bestEval,
        steps = !totalSteps,
        solutionsFound = !totalSols,
        reachedLocalOpt = true,
        rng = !rngRef
      }
    end

  (* ---- Metaheuristic 3: Simulated Annealing (SA) ---- *)

  fun runSa (mv : M.model_view, cfg : ls_config, initRoutes : int list vector, initEval : S.eval_solution) : ls_result =
    let
      val hasGlobalSpan = Vector.exists (fn (d : M.dimension_view) => #globalSpanCostCoeff d <> z0) (#dimensions mv)
      val avgArc = averageArcCost (mv, initRoutes)
      val t0 =
        if Real.isFinite (#saInitialTemp cfg) andalso #saInitialTemp cfg > 0.0 then #saInitialTemp cfg
        else Real.max (1.0, 0.5 * avgArc)
      val t1 =
        if Real.isFinite (#saFinalTemp cfg) andalso #saFinalTemp cfg > 0.0 andalso #saFinalTemp cfg < t0 then
          #saFinalTemp cfg
        else Real.max (0.001, t0 * 0.01)
      val maxSteps = #maxSteps cfg
      val maxSols = #maxSolutions cfg

      val curRoutes = ref initRoutes
      val curEval = ref initEval
      val curLocal = ref (computeLocalCosts (mv, initRoutes))
      val bestRoutes = ref initRoutes
      val bestEval = ref initEval
      val steps = ref 0
      val sols = ref 1
      val rngRef = ref (#rng cfg)

      fun currentTemp () : real =
        let val p = Real.min (1.0, Real.fromInt (!steps) / Real.fromInt (Int.max (1, maxSteps)))
        in t0 * Math.pow (t1 / t0, p) end

      fun saLoop epochs =
        if !steps >= maxSteps orelse !sols >= maxSols orelse epochs >= 60 then ()
        else
          let
            val accepted = ref false
            fun consider (candRoutes, touchedOpt) =
              if !steps >= maxSteps orelse !sols >= maxSols then true
              else
                (steps := !steps + 1;
                 case evalCandidateDelta (mv, hasGlobalSpan, IntMap.empty, z0,
                                          !curRoutes, #totalCost (!curEval), !curLocal, candRoutes, touchedOpt) of
                   NONE => false
                 | SOME (newTrue, _, evOpt) =>
                     let
                       val delta = IntInf.- (newTrue, #totalCost (!curEval))
                       val accept =
                         if IntInf.< (delta, z0) then true
                         else if delta = z0 then false
                         else
                           let
                             val temp = currentTemp ()
                             val (u, g1) = Random.real (!rngRef)
                             val () = rngRef := g1
                             val prob = Math.exp (~(Real.fromLargeInt delta) / Real.max (1.0e~9, temp))
                           in u < prob end
                     in
                       if accept then
                         let
                           val finalEvOpt =
                             case evOpt of SOME ev => SOME ev | NONE => S.evaluateSolution (mv, candRoutes)
                         in
                           case finalEvOpt of
                             NONE => false
                           | SOME ev =>
                               (curRoutes := candRoutes;
                                curEval := ev;
                                curLocal := computeLocalCosts (mv, candRoutes);
                                accepted := true;
                                if IntInf.< (#totalCost ev, #totalCost (!bestEval)) then
                                  (bestRoutes := candRoutes;
                                   bestEval := ev;
                                   sols := !sols + 1)
                                else ();
                                true)
                         end
                       else false
                     end)
            val () = generateNeighborhood (mv, #operators cfg, !curRoutes, #unperformed (!curEval), rngRef, consider)
          in
            if !accepted then saLoop (epochs + 1) else ()
          end
      val () = saLoop 0
      (* Final greedy polish from best found if budget remains *)
      val finalRes =
        if !steps < maxSteps andalso !sols < maxSols then
          let
            val pol =
              runGreedyWithPenalties
                (mv, #operators cfg, IntMap.empty, z0, !bestRoutes, !bestEval,
                 maxSteps - !steps, maxSols - !sols + 1, !rngRef)
          in
            {
              routes = #routes pol,
              eval = #eval pol,
              steps = !steps + #steps pol,
              solutionsFound = !sols + Int.max (0, #solutionsFound pol - 1),
              reachedLocalOpt = #reachedLocalOpt pol,
              rng = #rng pol
            }
          end
        else
          {
            routes = !bestRoutes,
            eval = !bestEval,
            steps = !steps,
            solutionsFound = !sols,
            reachedLocalOpt = false,
            rng = !rngRef
          }
    in
      finalRes
    end

  (* ---- Metaheuristic 4: Tabu Search ---- *)

  fun runTabu (mv : M.model_view, cfg : ls_config, initRoutes : int list vector, initEval : S.eval_solution) : ls_result =
    let
      val ni = I.numIndices (#index mv)
      val nv = I.numVehicles (#index mv)
      val hasGlobalSpan = Vector.exists (fn (d : M.dimension_view) => #globalSpanCostCoeff d <> z0) (#dimensions mv)
      val tenure = Int.max (3, #tabuTenure cfg)
      val maxSteps = #maxSteps cfg
      val maxSols = #maxSolutions cfg

      val curRoutes = ref initRoutes
      val curEval = ref initEval
      val curLocal = ref (computeLocalCosts (mv, initRoutes))
      val bestRoutes = ref initRoutes
      val bestEval = ref initEval
      val steps = ref 0
      val sols = ref 1
      val rngRef = ref (#rng cfg)
      val tabuUntil = ref (IntMap.empty : int IntMap.map)

      fun addedArcKeys (oldRs : int list vector, newRs : int list vector) : int list =
        let
          val oldSet = ref IntSet.empty
          val () =
            Vector.appi (fn (v, vis) =>
              List.app (fn (a, b) => oldSet := IntSet.add (!oldSet, arcKey (ni, a, b)))
                (routeArcs (mv, v, vis))) oldRs
          val addedRev = ref ([] : int list)
          val () =
            Vector.appi (fn (v, vis) =>
              List.app (fn (a, b) =>
                let val k = arcKey (ni, a, b)
                in if not (IntSet.member (!oldSet, k)) then addedRev := k :: !addedRev else () end)
                (routeArcs (mv, v, vis))) newRs
        in
          !addedRev
        end

      fun isMoveTabu (iter : int, keys : int list) : bool =
        List.exists (fn k =>
          case IntMap.find (!tabuUntil, k) of
            NONE => false
          | SOME exp => iter < exp) keys

      fun tabuLoop iter =
        if !steps >= maxSteps orelse !sols >= maxSols orelse iter >= 40 then ()
        else
          let
            val bestMove = ref (NONE : (int list vector * IntInf.int * S.eval_solution option) option)
            val evalsThisIter = ref 0
            val perIterCap = Int.max (64, Int.min (500, maxSteps - !steps))
            fun consider (candRoutes, touchedOpt) =
              if !steps >= maxSteps orelse !evalsThisIter >= perIterCap then true
              else
                (steps := !steps + 1;
                 evalsThisIter := !evalsThisIter + 1;
                 case evalCandidateDelta (mv, hasGlobalSpan, IntMap.empty, z0,
                                          !curRoutes, #totalCost (!curEval), !curLocal, candRoutes, touchedOpt) of
                   NONE => false
                 | SOME (newTrue, _, evOpt) =>
                     let
                       val isAspiration = IntInf.< (newTrue, #totalCost (!bestEval))
                       val added = if isAspiration then [] else addedArcKeys (!curRoutes, candRoutes)
                       val allowed = isAspiration orelse not (isMoveTabu (iter, added))
                     in
                       if not allowed then false
                       else
                         let
                           val better =
                             case !bestMove of
                               NONE => true
                             | SOME (_, bc, _) => IntInf.< (newTrue, bc)
                         in
                           if better then bestMove := SOME (candRoutes, newTrue, evOpt) else ();
                           isAspiration
                         end
                     end)
            val () = generateNeighborhood (mv, #operators cfg, !curRoutes, #unperformed (!curEval), rngRef, consider)
          in
            case !bestMove of
              NONE => ()
            | SOME (nextRs, _, evOpt) =>
                let
                  val finalEvOpt =
                    case evOpt of SOME ev => SOME ev | NONE => S.evaluateSolution (mv, nextRs)
                in
                  case finalEvOpt of
                    NONE => ()
                  | SOME ev =>
                      let
                        (* Mark removed arcs as tabu so we don't immediately reverse the move *)
                        val broken = addedArcKeys (nextRs, !curRoutes)
                      in
                        List.app (fn k => tabuUntil := IntMap.insert (!tabuUntil, k, iter + tenure)) broken;
                        curRoutes := nextRs;
                        curEval := ev;
                        curLocal := computeLocalCosts (mv, nextRs);
                        if IntInf.< (#totalCost ev, #totalCost (!bestEval)) then
                          (bestRoutes := nextRs;
                           bestEval := ev;
                           sols := !sols + 1)
                        else ();
                        tabuLoop (iter + 1)
                      end
                end
          end
      val () = tabuLoop 0
    in
      {
        routes = !bestRoutes,
        eval = !bestEval,
        steps = !steps,
        solutionsFound = !sols,
        reachedLocalOpt = true,
        rng = !rngRef
      }
    end

  fun improve (mv : M.model_view, cfg : ls_config, initRoutes : int list vector, initEval : S.eval_solution) : ls_result =
    case #meta cfg of
      GreedyDescent =>
        runGreedyWithPenalties
          (mv, #operators cfg, IntMap.empty, z0, initRoutes, initEval, #maxSteps cfg, #maxSolutions cfg, #rng cfg)
    | GuidedLocalSearch => runGls (mv, cfg, initRoutes, initEval)
    | SimulatedAnnealing => runSa (mv, cfg, initRoutes, initEval)
    | TabuSearch => runTabu (mv, cfg, initRoutes, initEval)
end
