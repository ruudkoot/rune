(* Internal Iterated Local Search (ILS) engine implementing ruin-and-recreate
   perturbation (`ortools/routing/ils.proto`: SISRs string removal, random walk,
   spatially close routes, worst removal; blink, k-regret, local/global cheapest
   insertion recreate), local search intensification, and deterministic
   acceptance criteria (Greedy/LAHC, Simulated Annealing, Threshold, Record-to-Record). *)
structure RoutingIls =
struct
  structure I = RoutingIndex
  structure M = RoutingModel
  structure S = RoutingSched
  structure F = RoutingFirstSol
  structure Ls = RoutingLs

  val z0 : IntInf.int = IntInf.fromInt 0

  datatype cooling =
      ExponentialCooling
    | LinearCooling

  datatype ruin_strategy =
      SisrRuin of {maxSequenceSize : int, avgRemovedVisits : int, bypassFactor : real}
    | RandomWalkRuin of {numRemovedVisits : int}
    | SpatiallyCloseRoutesRuin of {numRuinedRoutes : int}
    | WorstRemovalRuin of {numRemovedVisits : int}

  datatype recreate_strategy =
      BlinkInsertion of {blinkRate : real}
    | RegretInsertion of {k : int}
    | LocalCheapestRecreate
    | GlobalCheapestRecreate

  datatype acceptance_strategy =
      GreedyAcceptance of {lateAcceptanceWindow : int}
    | SimulatedAnnealingAcceptance of {
        cooling : cooling,
        initialTemp : real,
        finalTemp : real,
        automaticTemp : bool
      }
    | ThresholdAcceptance of {
        cooling : cooling,
        initialThreshold : real,
        finalThreshold : real
      }
    | RecordToRecordAcceptance of {deviation : IntInf.int}

  type ils_config = {
    ruinStrategies : ruin_strategy list,
    recreate : recreate_strategy,
    improvePerturbed : bool,
    acceptance : acceptance_strategy,
    operators : Ls.operators,
    maxIterations : int,
    maxLsSteps : int,
    maxSolutions : int,
    rng : Random.gen
  }

  fun distBetween (mv : M.model_view, u : int, w : int) : IntInf.int =
    let val eval0 = Vector.sub (#arcEvaluators mv, 0)
    in IntInf.+ (eval0 (u, w), eval0 (w, u)) end

  fun allActiveNodes (routes : int list vector) : int list =
    List.concat (List.tabulate (Vector.length routes, fn v => Vector.sub (routes, v)))

  fun expandDropWithPdMates (mv : M.model_view, dropList : int list) : bool array =
    let
      val ni = I.numIndices (#index mv)
      val arr = Array.array (ni, false)
      val () = List.app (fn u => if u >= 0 andalso u < ni then Array.update (arr, u, true) else ()) dropList
      val () =
        Vector.app (fn (pd : M.pickup_delivery) =>
          if Array.sub (arr, #pickup pd) orelse Array.sub (arr, #delivery pd) then
            (Array.update (arr, #pickup pd, true); Array.update (arr, #delivery pd, true))
          else ()) (#pickupDeliveries mv)
    in
      arr
    end

  fun removeMarked (routes : int list vector, dropArr : bool array) : int list vector =
    Vector.map (fn vis => List.filter (fn u => not (Array.sub (dropArr, u))) vis) routes

  fun neighborsSorted (mv : M.model_view, seedU : int, candidates : int list) : int list =
    ListSort.sort (fn (a, b) => IntInf.compare (distBetween (mv, seedU, a), distBetween (mv, seedU, b))) candidates

  (* ---- Ruin Strategies ---- *)

  (* 1. Christiaens & Vanden Berghe (2020) Slack Induction by String Removals (SISR) *)
  fun applySisr (mv : M.model_view, routes : int list vector,
                 maxSeqSize : int, avgRemoved : int, bypassFactor : real,
                 rng0 : Random.gen) : int list vector * Random.gen =
    let
      val active = allActiveNodes routes
      val nAct = List.length active
    in
      if nAct <= 1 then (routes, rng0)
      else
        let
          val nv = Vector.length routes
          val nonEmptyCnt = Vector.foldl (fn (r, c) => if List.null r then c else c + 1) 0 routes
          val avgRouteLen = Real.fromInt nAct / Real.fromInt (Int.max (1, nonEmptyCnt))
          val lMax = Real.min (Real.fromInt (Int.max (1, maxSeqSize)), avgRouteLen)
          val kMax = (4.0 * Real.fromInt (Int.max (1, avgRemoved))) / (1.0 + lMax) + 1.0
          val (u0, g1) = Random.real rng0
          val kRoutes = Int.max (1, Int.min (nonEmptyCnt, Real.floor (1.0 + u0 * kMax)))
          val (seedPos, g2) = Random.int (0, nAct - 1) g1
          val seedU = List.nth (active, seedPos)
          val ni = I.numIndices (#index mv)
          val vehOf = Array.array (ni, ~1)
          val () =
            Vector.appi (fn (v, vis) => List.app (fn u => Array.update (vehOf, u, v)) vis) routes

          val ruinedVeh = Array.array (nv, false)
          val dropRev = ref ([] : int list)
          val rngRef = ref g2
          val ruinedCount = ref 0

          fun ruinRouteWithSeed (v : int, sNode : int) : unit =
            let
              val r = Vector.sub (routes, v)
              val rLen = List.length r
              val maxR = Int.max (1, Int.min (rLen, Real.floor lMax))
              val (u1, ga) = Random.real (!rngRef)
              val numRem = Int.max (1, Int.min (rLen, Real.floor (1.0 + u1 * Real.fromInt maxR)))
              val (useSplit, gb) = Random.bool ga
              val () = rngRef := gb
              fun findIdx (xs, i) =
                case xs of [] => 0 | h :: t => if h = sNode then i else findIdx (t, i + 1)
              val sPos = findIdx (r, 0)
            in
              if not useSplit orelse numRem >= rLen then
                (* Contiguous sequence removal containing sNode *)
                let
                  val loStart = Int.max (0, sPos - numRem + 1)
                  val hiStart = Int.min (sPos, rLen - numRem)
                  val (st, gc) = Random.int (loStart, Int.max (loStart, hiStart)) (!rngRef)
                  val () = rngRef := gc
                  val (_, seg, _) = Ls.sliceRange (r, st, numRem)
                in
                  List.app (fn u => dropRev := u :: !dropRev) seg
                end
              else
                (* Split-sequence removal preserving numBypassed contiguous interior nodes *)
                let
                  val maxBypass = rLen - numRem
                  fun drawBypass cur =
                    if cur >= maxBypass then maxBypass
                    else
                      let
                        val (ra, gd) = Random.real (!rngRef)
                        val (rb, ge) = Random.real gd
                        val () = rngRef := ge
                      in
                        if ra < bypassFactor * rb then cur
                        else drawBypass (cur + 1)
                      end
                  val nBypass = drawBypass 1
                  val totalWin = Int.min (rLen, numRem + nBypass)
                  val loStart = Int.max (0, sPos - totalWin + 1)
                  val hiStart = Int.min (sPos, rLen - totalWin)
                  val (st, gc) = Random.int (loStart, Int.max (loStart, hiStart)) (!rngRef)
                  val (bOff, gd) = Random.int (0, Int.max (0, totalWin - nBypass)) gc
                  val () = rngRef := gd
                  val (_, seg, _) = Ls.sliceRange (r, st, totalWin)
                  fun collect (k, []) = ()
                    | collect (k, u :: us) =
                        (if k < bOff orelse k >= bOff + nBypass then dropRev := u :: !dropRev else ();
                         collect (k + 1, us))
                in
                  collect (0, seg)
                end
            end

          val sortedNbrs = seedU :: neighborsSorted (mv, seedU, List.filter (fn x => x <> seedU) active)
          val () =
            List.app (fn u =>
              if !ruinedCount >= kRoutes then ()
              else
                let val v = Array.sub (vehOf, u)
                in
                  if v >= 0 andalso not (Array.sub (ruinedVeh, v)) then
                    (Array.update (ruinedVeh, v, true);
                     ruinedCount := !ruinedCount + 1;
                     ruinRouteWithSeed (v, u))
                  else ()
                end) sortedNbrs
          val dropArr = expandDropWithPdMates (mv, !dropRev)
        in
          (removeMarked (routes, dropArr), !rngRef)
        end
    end

  (* 2. RandomWalkRuin *)
  fun applyRandomWalk (mv : M.model_view, routes : int list vector,
                       numRem : int, rng0 : Random.gen) : int list vector * Random.gen =
    let
      val active = allActiveNodes routes
      val nAct = List.length active
    in
      if nAct <= 1 then (routes, rng0)
      else
        let
          val target = Int.max (1, Int.min (nAct - 1, numRem))
          val (seedIdx, g1) = Random.int (0, nAct - 1) rng0
          val rngRef = ref g1
          val ni = I.numIndices (#index mv)
          val nextInRoute = Array.array (ni, ~1)
          val () =
            Vector.app (fn vis =>
              let
                fun link (a :: b :: rest) = (Array.update (nextInRoute, a, b); link (b :: rest))
                  | link _ = ()
              in link vis end) routes
          val visited = Array.array (ni, false)
          val dropRev = ref ([] : int list)
          fun walk (curU, cnt) =
            if cnt >= target then ()
            else
              let
                val () =
                  if not (Array.sub (visited, curU)) then
                    (Array.update (visited, curU, true); dropRev := curU :: !dropRev)
                  else ()
                val (jump, ga) = Random.bool (!rngRef)
                val () = rngRef := ga
                val nxt = Array.sub (nextInRoute, curU)
                val nextU =
                  if not jump andalso nxt >= 0 andalso not (Array.sub (visited, nxt)) then nxt
                  else
                    let
                      val rem = List.filter (fn u => not (Array.sub (visited, u))) active
                    in
                      if List.null rem then ~1
                      else
                        let
                          val nbrs = neighborsSorted (mv, curU, rem)
                          val topK = Int.min (4, List.length nbrs)
                          val (pick, gb) = Random.int (0, topK - 1) (!rngRef)
                          val () = rngRef := gb
                        in List.nth (nbrs, pick) end
                    end
              in
                if nextU < 0 then () else walk (nextU, cnt + 1)
              end
          val () = walk (List.nth (active, seedIdx), 0)
          val dropArr = expandDropWithPdMates (mv, !dropRev)
        in
          (removeMarked (routes, dropArr), !rngRef)
        end
    end

  (* 3. SpatiallyCloseRoutesRuin *)
  fun applyCloseRoutes (mv : M.model_view, routes : int list vector,
                        numRuined : int, rng0 : Random.gen) : int list vector * Random.gen =
    let
      val active = allActiveNodes routes
      val nAct = List.length active
    in
      if nAct = 0 then (routes, rng0)
      else
        let
          val nv = Vector.length routes
          val ni = I.numIndices (#index mv)
          val vehOf = Array.array (ni, ~1)
          val () = Vector.appi (fn (v, vis) => List.app (fn u => Array.update (vehOf, u, v)) vis) routes
          val (seedIdx, g1) = Random.int (0, nAct - 1) rng0
          val seedU = List.nth (active, seedIdx)
          val sortedNbrs = seedU :: neighborsSorted (mv, seedU, List.filter (fn x => x <> seedU) active)
          val ruined = Array.array (nv, false)
          val cnt = ref 0
          val kMax = Int.max (1, Int.min (nv, numRuined))
          val dropRev = ref ([] : int list)
          val () =
            List.app (fn u =>
              if !cnt >= kMax then ()
              else
                let val v = Array.sub (vehOf, u)
                in
                  if v >= 0 andalso not (Array.sub (ruined, v)) then
                    (Array.update (ruined, v, true);
                     cnt := !cnt + 1;
                     List.app (fn x => dropRev := x :: !dropRev) (Vector.sub (routes, v)))
                  else ()
                end) sortedNbrs
          val dropArr = expandDropWithPdMates (mv, !dropRev)
        in
          (removeMarked (routes, dropArr), g1)
        end
    end

  (* 4. WorstRemovalRuin (randomized detour-cost removal) *)
  fun applyWorstRemoval (mv : M.model_view, routes : int list vector,
                         numRem : int, rng0 : Random.gen) : int list vector * Random.gen =
    let
      val idx = #index mv
      val scoredRev = ref ([] : (IntInf.int * int) list)
      val () =
        Vector.appi (fn (v, vis) =>
          let
            val evalV = Vector.sub (#arcEvaluators mv, v)
            val sV = I.startOfVehicle (idx, v)
            val eV = I.endOfVehicle (idx, v)
            fun walk (prev, []) = ()
              | walk (prev, [u]) =
                  let val sav = IntInf.- (IntInf.+ (evalV (prev, u), evalV (u, eV)), evalV (prev, eV))
                  in scoredRev := (sav, u) :: !scoredRev end
              | walk (prev, u :: nxt :: rest) =
                  let val sav = IntInf.- (IntInf.+ (evalV (prev, u), evalV (u, nxt)), evalV (prev, nxt))
                  in scoredRev := (sav, u) :: !scoredRev; walk (u, nxt :: rest) end
          in walk (sV, vis) end) routes
      val sorted = ListSort.sort (fn ((s1, _), (s2, _)) => IntInf.compare (s2, s1)) (!scoredRev)
      val nAct = List.length sorted
    in
      if nAct <= 1 then (routes, rng0)
      else
        let
          val target = Int.max (1, Int.min (nAct - 1, numRem))
          val rngRef = ref rng0
          val chosenRev = ref ([] : int list)
          val arr = Array.fromList (List.map #2 sorted)
          val avail = ref nAct
          fun pickLoop c =
            if c >= target orelse !avail <= 0 then ()
            else
              let
                val (u, g1) = Random.real (!rngRef)
                val () = rngRef := g1
                (* Power-law bias toward worst savings (p = 3) *)
                val pos = Int.min (!avail - 1, Real.floor (u * u * u * Real.fromInt (!avail)))
                val node = Array.sub (arr, pos)
                val () = chosenRev := node :: !chosenRev
                fun shift j =
                  if j >= !avail - 1 then ()
                  else (Array.update (arr, j, Array.sub (arr, j + 1)); shift (j + 1))
                val () = shift pos
                val () = avail := !avail - 1
              in pickLoop (c + 1) end
          val () = pickLoop 0
          val dropArr = expandDropWithPdMates (mv, !chosenRev)
        in
          (removeMarked (routes, dropArr), !rngRef)
        end
    end

  fun applyRuin (mv : M.model_view, routes : int list vector, strat : ruin_strategy, rng : Random.gen)
      : int list vector * Random.gen =
    case strat of
      SisrRuin {maxSequenceSize, avgRemovedVisits, bypassFactor} =>
        applySisr (mv, routes, maxSequenceSize, avgRemovedVisits, bypassFactor, rng)
    | RandomWalkRuin {numRemovedVisits} =>
        applyRandomWalk (mv, routes, numRemovedVisits, rng)
    | SpatiallyCloseRoutesRuin {numRuinedRoutes} =>
        applyCloseRoutes (mv, routes, numRuinedRoutes, rng)
    | WorstRemovalRuin {numRemovedVisits} =>
        applyWorstRemoval (mv, routes, numRemovedVisits, rng)

  (* ---- Recreate Strategies ---- *)

  fun shuffleList (xs : 'a list, rng0 : Random.gen) : 'a list * Random.gen =
    let
      val arr = Array.fromList xs
      val n = Array.length arr
      fun lp (i, g) =
        if i <= 0 then (Array.foldr (op ::) [] arr, g)
        else
          let
            val (j, g1) = Random.int (0, i) g
            val tmp = Array.sub (arr, i)
            val () = Array.update (arr, i, Array.sub (arr, j))
            val () = Array.update (arr, j, tmp)
          in lp (i - 1, g1) end
    in
      if n <= 1 then (xs, rng0) else lp (n - 1, rng0)
    end

  fun bestInsertWithBlink (mv : M.model_view, v : int, route : int list, r : F.req,
                           blinkRate : real, rngRef : Random.gen ref) : (int list * IntInf.int) option =
    if not (F.reqAllowedOnVehicle (mv, r, v)) then NONE
    else
      let
        val len = List.length route
        fun shouldBlink () =
          if blinkRate <= 0.0 then false
          else
            let val (u, g1) = Random.real (!rngRef)
            in rngRef := g1; u < blinkRate end
      in
        case r of
          F.SingleReq u =>
            let
              fun tryPos (pos, bestOpt) =
                if pos > len then bestOpt
                else if Option.isSome bestOpt andalso shouldBlink () then tryPos (pos + 1, bestOpt)
                else
                  let val cand = F.listInsertAt (route, pos, u)
                  in
                    if S.isSingleRouteFeasible (mv, v, cand) then
                      let
                        val delta = F.arcInsertionDelta (mv, v, route, cand)
                        val nb =
                          case bestOpt of
                            NONE => SOME (cand, delta)
                          | SOME (_, bd) => if IntInf.< (delta, bd) then SOME (cand, delta) else bestOpt
                      in tryPos (pos + 1, nb) end
                    else tryPos (pos + 1, bestOpt)
                  end
            in tryPos (0, NONE) end
        | F.PairReq _ => F.bestInsertIntoVehicle (mv, false, v, route, r)
      end

  fun applyRecreate (mv : M.model_view, partialRoutes : int list vector,
                     strat : recreate_strategy, rng0 : Random.gen) : int list vector * Random.gen =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val reqs = F.buildRequests mv
      val nr = Vector.length reqs
      val di = F.analyzeDisjunctions mv
      val routesArr = Array.tabulate (nv, fn v => Vector.sub (partialRoutes, v))
      val activeArr = Array.array (ni, false)
      val () = Vector.app (fn vis => List.app (fn u => Array.update (activeArr, u, true)) vis) partialRoutes
      val inserted =
        Array.tabulate (nr, fn ri =>
          List.all (fn u => Array.sub (activeArr, u)) (F.reqNodes (Vector.sub (reqs, ri))))
      val rngRef = ref rng0
    in
      case strat of
        LocalCheapestRecreate =>
          (F.insertRemaining (mv, di, false, reqs, inserted, activeArr, routesArr);
           (Array.vector routesArr, !rngRef))
      | GlobalCheapestRecreate =>
          (F.insertRemaining (mv, di, true, reqs, inserted, activeArr, routesArr);
           (Array.vector routesArr, !rngRef))
      | BlinkInsertion {blinkRate} =>
          let
            val missing =
              List.filter (fn ri => not (Array.sub (inserted, ri))) (List.tabulate (nr, fn i => i))
            val (order, g1) = shuffleList (missing, !rngRef)
            val () = rngRef := g1
            fun insertOne ri =
              let val r = Vector.sub (reqs, ri)
              in
                case F.checkDisjInsert (mv, di, activeArr, r) of
                  NONE => ()
                | SOME (savedPen, isMand) =>
                    let
                      fun scanV (v, bestOpt) =
                        if v >= nv then bestOpt
                        else
                          case bestInsertWithBlink (mv, v, Array.sub (routesArr, v), r, blinkRate, rngRef) of
                            NONE => scanV (v + 1, bestOpt)
                          | SOME (cand, delta) =>
                              let val net = IntInf.- (delta, savedPen)
                              in
                                case bestOpt of
                                  NONE => scanV (v + 1, SOME (v, cand, net))
                                | SOME (_, _, bd) =>
                                    scanV (v + 1, if IntInf.< (net, bd) then SOME (v, cand, net) else bestOpt)
                              end
                    in
                      case scanV (0, NONE) of
                        NONE => ()
                      | SOME (v, cand, net) =>
                          if isMand orelse IntInf.< (net, z0) then
                            (Array.update (routesArr, v, cand);
                             Array.update (inserted, ri, true);
                             F.markActive (activeArr, r, true))
                          else ()
                    end
              end
            val () = List.app insertOne order
            val () = F.insertRemaining (mv, di, false, reqs, inserted, activeArr, routesArr)
          in
            (Array.vector routesArr, !rngRef)
          end
      | RegretInsertion {k} =>
          let
            val kReg = Int.max (2, k)
            fun round () =
              let
                val chosen = ref (NONE : (int * int * int list * IntInf.int * IntInf.int * bool) option)
                fun scanR ri =
                  if ri >= nr then ()
                  else if Array.sub (inserted, ri) then scanR (ri + 1)
                  else
                    let val r = Vector.sub (reqs, ri)
                    in
                      (case F.checkDisjInsert (mv, di, activeArr, r) of
                         NONE => ()
                       | SOME (savedPen, isMand) =>
                           let
                             val vehOptsRev = ref ([] : (IntInf.int * int * int list) list)
                             fun scanV v =
                               if v >= nv then ()
                               else
                                 (case F.bestInsertIntoVehicle (mv, false, v, Array.sub (routesArr, v), r) of
                                    NONE => ()
                                  | SOME (cand, delta) =>
                                      let val net = IntInf.- (delta, savedPen)
                                      in
                                        if isMand orelse IntInf.< (net, z0) then
                                          vehOptsRev := (net, v, cand) :: !vehOptsRev
                                        else ()
                                      end;
                                  scanV (v + 1))
                             val () = scanV 0
                             val sorted =
                               ListSort.sort (fn ((c1, _, _), (c2, _, _)) => IntInf.compare (c1, c2)) (!vehOptsRev)
                           in
                             case sorted of
                               [] => ()
                             | (bestNet, bestV, bestCand) :: rest =>
                                 let
                                   val topOthers = List.take (rest, Int.min (kReg - 1, List.length rest))
                                   val regret =
                                     if List.null topOthers then
                                       IntInf.pow (IntInf.fromInt 10, 12)
                                     else
                                       List.foldl (fn ((c, _, _), acc) =>
                                         IntInf.+ (acc, IntInf.- (c, bestNet))) z0 topOthers
                                   val better =
                                     case !chosen of
                                       NONE => true
                                     | SOME (_, _, _, bReg, bNet, bMand) =>
                                         (isMand andalso not bMand)
                                         orelse (isMand = bMand
                                                 andalso (IntInf.> (regret, bReg)
                                                          orelse (regret = bReg andalso IntInf.< (bestNet, bNet))))
                                 in
                                   if better then
                                     chosen := SOME (ri, bestV, bestCand, regret, bestNet, isMand)
                                   else ()
                                 end
                           end);
                      scanR (ri + 1)
                    end
                val () = scanR 0
              in
                case !chosen of
                  NONE => ()
                | SOME (ri, v, cand, _, _, _) =>
                    (Array.update (inserted, ri, true);
                     F.markActive (activeArr, Vector.sub (reqs, ri), true);
                     Array.update (routesArr, v, cand);
                     round ())
              end
            val () = round ()
          in
            (Array.vector routesArr, !rngRef)
          end
    end

  (* ---- Cooling & Acceptance ---- *)

  fun coolingVal (c : cooling, v0 : real, v1 : real, progress : real) : real =
    let val p = Real.max (0.0, Real.min (1.0, progress))
    in
      case c of
        ExponentialCooling =>
          if v0 <= 0.0 orelse v1 <= 0.0 then v0 - p * (v0 - v1)
          else v0 * Math.pow (v1 / v0, p)
      | LinearCooling => v0 - p * (v0 - v1)
    end

  fun run (mv : M.model_view, cfg : ils_config,
           initRoutes : int list vector, initEval : S.eval_solution) : Ls.ls_result =
    let
      val maxIters = Int.max (1, #maxIterations cfg)
      val maxSteps = #maxLsSteps cfg
      val maxSols = #maxSolutions cfg
      val ruins =
        if List.null (#ruinStrategies cfg) then
          [SisrRuin {maxSequenceSize = 8, avgRemovedVisits = 6, bypassFactor = 0.01}]
        else #ruinStrategies cfg
      val ruinVec = Vector.fromList ruins
      val nRuins = Vector.length ruinVec

      (* Initial greedy polish *)
      val polish0 =
        if #improvePerturbed cfg then
          Ls.runGreedyWithPenalties
            (mv, #operators cfg, IntMap.empty, z0, initRoutes, initEval,
             Int.max (1, maxSteps div 3), maxSols, #rng cfg)
        else
          {routes = initRoutes, eval = initEval, steps = 0, solutionsFound = 1,
           reachedLocalOpt = false, rng = #rng cfg}

      val refRoutes = ref (#routes polish0)
      val refEval = ref (#eval polish0)
      val bestRoutes = ref (#routes polish0)
      val bestEval = ref (#eval polish0)
      val totalSteps = ref (#steps polish0)
      val totalSols = ref (#solutionsFound polish0)
      val rngRef = ref (#rng polish0)

      val avgArc = Ls.averageArcCost (mv, !bestRoutes)
      (* Late-acceptance history ring buffer *)
      val lahcWin =
        case #acceptance cfg of
          GreedyAcceptance {lateAcceptanceWindow} => Int.max (1, lateAcceptanceWindow)
        | _ => 1
      val lahcHist = Array.array (lahcWin, #totalCost (!refEval))

      fun acceptCandidate (iter : int, candCost : IntInf.int, refCost : IntInf.int, bestCost : IntInf.int) : bool =
        let val progress = Real.fromInt iter / Real.fromInt maxIters
        in
          case #acceptance cfg of
            GreedyAcceptance {lateAcceptanceWindow} =>
              if lateAcceptanceWindow <= 1 then IntInf.< (candCost, refCost)
              else
                let val histVal = Array.sub (lahcHist, iter mod lahcWin)
                in IntInf.< (candCost, refCost) orelse IntInf.<= (candCost, histVal) end
          | SimulatedAnnealingAcceptance {cooling, initialTemp, finalTemp, automaticTemp} =>
              if IntInf.< (candCost, refCost) then true
              else
                let
                  val t0 = if automaticTemp then Real.max (1.0, 0.1 * avgArc) else initialTemp
                  val t1 = if automaticTemp then Real.max (0.01, 0.001 * avgArc) else finalTemp
                  val t = Real.max (1.0e~9, coolingVal (cooling, t0, t1, progress))
                  val (u, g1) = Random.real (!rngRef)
                  val () = rngRef := g1
                  val lhs = Real.fromLargeInt candCost + t * Math.ln (Real.max (1.0e~12, u))
                in
                  lhs < Real.fromLargeInt refCost
                end
          | ThresholdAcceptance {cooling, initialThreshold, finalThreshold} =>
              let val thr = coolingVal (cooling, initialThreshold, finalThreshold, progress)
              in Real.fromLargeInt (IntInf.- (candCost, refCost)) <= thr end
          | RecordToRecordAcceptance {deviation} =>
              IntInf.<= (candCost, IntInf.+ (bestCost, deviation))
        end

      fun ilsLoop iter =
        if iter >= maxIters orelse !totalSteps >= maxSteps orelse !totalSols >= maxSols then ()
        else
          let
            val rStrat = Vector.sub (ruinVec, iter mod nRuins)
            val (ruined, g1) = applyRuin (mv, !refRoutes, rStrat, !rngRef)
            val (recreated, g2) = applyRecreate (mv, ruined, #recreate cfg, g1)
            val () = rngRef := g2
            val () = totalSteps := !totalSteps + 1
          in
            (case S.evaluateSolution (mv, recreated) of
               NONE => ()
             | SOME ev0 =>
                 let
                   val (candRoutes, candEval) =
                     if #improvePerturbed cfg andalso !totalSteps < maxSteps then
                       let
                         val perIterBudget = Int.max (16, (maxSteps - !totalSteps) div Int.max (1, maxIters - iter))
                         val imp =
                           Ls.runGreedyWithPenalties
                             (mv, #operators cfg, IntMap.empty, z0, recreated, ev0,
                              perIterBudget, Int.max (2, maxSols - !totalSols + 1), !rngRef)
                       in
                         totalSteps := !totalSteps + #steps imp;
                         rngRef := #rng imp;
                         (#routes imp, #eval imp)
                       end
                     else (recreated, ev0)
                   val cCost = #totalCost candEval
                 in
                   if IntInf.< (cCost, #totalCost (!bestEval)) then
                     (bestRoutes := candRoutes;
                      bestEval := candEval;
                      totalSols := !totalSols + 1)
                   else ();
                   if acceptCandidate (iter, cCost, #totalCost (!refEval), #totalCost (!bestEval)) then
                     (refRoutes := candRoutes;
                      refEval := candEval)
                   else ();
                   Array.update (lahcHist, iter mod lahcWin, #totalCost (!refEval))
                 end);
            ilsLoop (iter + 1)
          end
      val () = ilsLoop 0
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
end
