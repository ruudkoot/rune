(* Internal implementation of all 16 Google OR-Tools First-Solution Strategies
   (plus `Automatic`), bridging `GraphExact.christofides` and exact `RoutingSched`
   route feasibility checks. *)
structure RoutingFirstSol =
struct
  structure I = RoutingIndex
  structure M = RoutingModel
  structure S = RoutingSched

  val z0 : IntInf.int = IntInf.fromInt 0
  val bigCost : IntInf.int = IntInf.pow (IntInf.fromInt 10, 18)

  datatype strategy =
      Automatic
    | PathCheapestArc
    | PathMostConstrainedArc
    | EvaluatorStrategy
    | Savings
    | ParallelSavings
    | Sweep
    | Christofides
    | AllUnperformed
    | BestInsertion
    | ParallelCheapestInsertion
    | SequentialCheapestInsertion
    | LocalCheapestInsertion
    | LocalCheapestCostInsertion
    | GlobalCheapestArc
    | LocalCheapestArc
    | FirstUnboundMinValue

  datatype req =
      SingleReq of int
    | PairReq of int * int

  fun reqNodes (SingleReq u) = [u]
    | reqNodes (PairReq (p, d)) = [p, d]

  fun reqHead (SingleReq u) = u
    | reqHead (PairReq (p, _)) = p

  fun listInsertAt (xs : 'a list, pos : int, x : 'a) : 'a list =
    if pos <= 0 then x :: xs
    else
      case xs of
        [] => [x]
      | h :: t => h :: listInsertAt (t, pos - 1, x)

  fun insertPairAt (xs : int list, posP : int, p : int, posD : int, d : int) : int list =
    (* posP <= posD; first insert p at posP, then insert d at posD + 1 *)
    let val withP = listInsertAt (xs, posP, p)
    in listInsertAt (withP, posD + 1, d) end

  fun vecUpdate (v : 'a vector, i : int, x : 'a) : 'a vector =
    Vector.tabulate (Vector.length v, fn k => if k = i then x else Vector.sub (v, k))

  (* Build atomic requests (grouping P&D pairs, singles for the rest) *)
  fun buildRequests (mv : M.model_view) : req vector =
    let
      val idx = #index mv
      val ni = I.numIndices idx
      val visits = I.visitIndices idx
      val pds = #pickupDeliveries mv
      val usedInPair = Array.array (ni, false)
      val reqsRev = ref ([] : req list)
      val () =
        Vector.app (fn (pd : M.pickup_delivery) =>
          let val p = #pickup pd val d = #delivery pd
          in
            if not (Array.sub (usedInPair, p)) andalso not (Array.sub (usedInPair, d)) then
              (Array.update (usedInPair, p, true);
               Array.update (usedInPair, d, true);
               reqsRev := PairReq (p, d) :: !reqsRev)
            else ()
          end) pds
      val () =
        Vector.app (fn u =>
          if not (Array.sub (usedInPair, u)) then
            reqsRev := SingleReq u :: !reqsRev
          else ()) visits
    in
      Vector.fromList (List.rev (!reqsRev))
    end

  (* Precompute disjunction membership for O(1) lookup *)
  type disj_info = {
    disjOfNode : int list vector,
    isOptional : bool vector,
    dropPenalty : IntInf.int option vector
  }

  fun analyzeDisjunctions (mv : M.model_view) : disj_info =
    let
      val ni = I.numIndices (#index mv)
      val disjs = #disjunctions mv
      val nd = Vector.length disjs
      val lists = Array.array (ni, [] : int list)
      val () =
        let
          fun loop d =
            if d >= nd then ()
            else
              let val dj = Vector.sub (disjs, d)
              in
                List.app (fn u => Array.update (lists, u, d :: Array.sub (lists, u))) (#indices dj);
                loop (d + 1)
              end
        in loop 0 end
      val optArr = Array.array (ni, false)
      val penArr = Array.array (ni, NONE : IntInf.int option)
      val () =
        let
          fun loop u =
            if u >= ni then ()
            else
              let val ds = Array.sub (lists, u)
              in
                if List.null ds then ()
                else
                  let
                    (* A node is optional if every disjunction containing it has either
                       a finite penalty OR > 1 member *)
                    val canSkip =
                      List.all (fn d =>
                        let val dj = Vector.sub (disjs, d)
                        in Option.isSome (#penalty dj) orelse List.length (#indices dj) > 1 end) ds
                    val penSum =
                      List.foldl (fn (d, accOpt) =>
                        case (accOpt, #penalty (Vector.sub (disjs, d))) of
                          (SOME acc, SOME p) => SOME (IntInf.+ (acc, p))
                        | _ => NONE) (SOME z0) ds
                  in
                    Array.update (optArr, u, canSkip);
                    Array.update (penArr, u, penSum)
                  end;
                loop (u + 1)
              end
        in loop 0 end
    in
      {
        disjOfNode = Array.vector lists,
        isOptional = Array.vector optArr,
        dropPenalty = Array.vector penArr
      }
    end

  fun reqIsOptional (di : disj_info, r : req) : bool =
    List.all (fn u => Vector.sub (#isOptional di, u)) (reqNodes r)

  (* Check whether adding all nodes in `r` to current `activeArr` respects every disjunction's maxCardinality,
     returning `(savedPenalty, satisfiesMandatoryDisj)` where `satisfiesMandatoryDisj` is `true`
     when `r` is mandatory or activates an unsatisfied penalty-free disjunction. *)
  fun checkDisjInsert (mv : M.model_view, di : disj_info, activeArr : bool array, r : req)
      : (IntInf.int * bool) option =
    let
      val nodes = reqNodes r
      val disjs = #disjunctions mv
      val touched =
        ListSort.sortUnique Int.compare
          (List.concat (List.map (fn u => Vector.sub (#disjOfNode di, u)) nodes))
      val baseMand = not (reqIsOptional (di, r))
      fun checkAll ([], savedAcc, mandAcc) = SOME (savedAcc, mandAcc)
        | checkAll (d :: ds, savedAcc, mandAcc) =
            let
              val dj = Vector.sub (disjs, d)
              val beforeCnt =
                List.foldl (fn (u, c) => if Array.sub (activeArr, u) then c + 1 else c) 0 (#indices dj)
              val addCnt =
                List.foldl (fn (u, c) =>
                  if List.exists (fn x => x = u) (#indices dj) andalso not (Array.sub (activeArr, u)) then c + 1
                  else c) 0 nodes
            in
              if beforeCnt + addCnt > #maxCardinality dj then NONE
              else
                let
                  val (saved, needsMand) =
                    if beforeCnt = 0 andalso addCnt > 0 then
                      (case #penalty dj of
                         SOME p => (p, false)
                       | NONE => (z0, true))
                    else (z0, false)
                in
                  checkAll (ds, IntInf.+ (savedAcc, saved), mandAcc orelse needsMand)
                end
            end
    in
      checkAll (touched, z0, baseMand)
    end

  fun markActive (activeArr : bool array, r : req, flag : bool) : unit =
    List.app (fn u => Array.update (activeArr, u, flag)) (reqNodes r)

  fun reqAllowedOnVehicle (mv : M.model_view, r : req, v : int) : bool =
    List.all (fn u => S.vehicleAllowed (mv, u, v)) (reqNodes r)

  fun allowedCount (mv : M.model_view, r : req) : int =
    let
      val nv = I.numVehicles (#index mv)
      fun count (v, acc) =
        if v >= nv then acc
        else count (v + 1, if reqAllowedOnVehicle (mv, r, v) then acc + 1 else acc)
    in
      count (0, 0)
    end

  fun arcInsertionDelta (mv : M.model_view, v : int, route : int list, newRoute : int list) : IntInf.int =
    let
      val oldArc = S.routeArcCost (mv, v, route)
      val newArc = S.routeArcCost (mv, v, newRoute)
      val fixDelta =
        if List.null route andalso not (List.null newRoute) then
          Vector.sub (#vehicleFixedCosts mv, v)
        else z0
    in
      IntInf.+ (IntInf.- (newArc, oldArc), fixDelta)
    end

  (* Find best feasible insertion of request `r` into vehicle `v`'s route.
     When `useFullCost = true`, uses `routeTotalLocalCost`; otherwise uses arc+fixed delta. *)
  fun bestInsertIntoVehicle (mv : M.model_view, useFullCost : bool, v : int, route : int list, r : req)
      : (int list * IntInf.int) option =
    if not (reqAllowedOnVehicle (mv, r, v)) then NONE
    else
      let
        val len = List.length route
        val baseFull =
          if useFullCost then
            (case S.routeTotalLocalCost (mv, v, route) of SOME c => c | NONE => z0)
          else z0
        fun evalCand (cand : int list) : IntInf.int option =
          if useFullCost then
            (case S.routeTotalLocalCost (mv, v, cand) of
               NONE => NONE
             | SOME c => SOME (IntInf.- (c, baseFull)))
          else if S.isSingleRouteFeasible (mv, v, cand) then
            SOME (arcInsertionDelta (mv, v, route, cand))
          else NONE
      in
        case r of
          SingleReq u =>
            let
              fun tryPos (pos, bestOpt) =
                if pos > len then bestOpt
                else
                  let val cand = listInsertAt (route, pos, u)
                  in
                    case evalCand cand of
                      NONE => tryPos (pos + 1, bestOpt)
                    | SOME delta =>
                        let
                          val nextBest =
                            case bestOpt of
                              NONE => SOME (cand, delta)
                            | SOME (_, bd) => if IntInf.< (delta, bd) then SOME (cand, delta) else bestOpt
                        in
                          tryPos (pos + 1, nextBest)
                        end
                  end
            in
              tryPos (0, NONE)
            end
        | PairReq (p, d) =>
            let
              fun tryP (posP, bestOpt) =
                if posP > len then bestOpt
                else
                  let
                    fun tryD (posD, bOpt) =
                      if posD > len then bOpt
                      else
                        let val cand = insertPairAt (route, posP, p, posD, d)
                        in
                          case evalCand cand of
                            NONE => tryD (posD + 1, bOpt)
                          | SOME delta =>
                              let
                                val nb =
                                  case bOpt of
                                    NONE => SOME (cand, delta)
                                  | SOME (_, bd) => if IntInf.< (delta, bd) then SOME (cand, delta) else bOpt
                              in
                                tryD (posD + 1, nb)
                              end
                        end
                  in
                    tryP (posP + 1, tryD (posP, bestOpt))
                  end
            in
              tryP (0, NONE)
            end
      end

  (* Insert remaining uninserted requests across routesArr using cheapest insertion. *)
  fun insertRemaining (mv : M.model_view, di : disj_info, useFullCost : bool,
                       reqs : req vector, inserted : bool array, activeArr : bool array,
                       routesArr : int list array) : unit =
    let
      val nv = I.numVehicles (#index mv)
      val nr = Vector.length reqs
      fun round () =
        let
          (* Prioritize mandatory requests over optional ones *)
          val best = ref (NONE : (int * int * int list * IntInf.int * bool) option)
          fun consider (ri, v, cand, netDelta, isMand) =
            case !best of
              NONE => best := SOME (ri, v, cand, netDelta, isMand)
            | SOME (_, _, _, bd, bMand) =>
                if (isMand andalso not bMand)
                   orelse (isMand = bMand andalso IntInf.< (netDelta, bd)) then
                  best := SOME (ri, v, cand, netDelta, isMand)
                else ()
          fun scanR ri =
            if ri >= nr then ()
            else if Array.sub (inserted, ri) then scanR (ri + 1)
            else
              let
                val r = Vector.sub (reqs, ri)
              in
                case checkDisjInsert (mv, di, activeArr, r) of
                  NONE => scanR (ri + 1)
                | SOME (savedPen, isMand) =>
                    let
                      fun scanV v =
                        if v >= nv then ()
                        else
                          (case bestInsertIntoVehicle (mv, useFullCost, v, Array.sub (routesArr, v), r) of
                             NONE => ()
                           | SOME (cand, delta) =>
                               let val net = IntInf.- (delta, savedPen)
                               in
                                 if isMand orelse IntInf.< (net, z0) then
                                   consider (ri, v, cand, net, isMand)
                                 else ()
                               end;
                           scanV (v + 1))
                    in
                      scanV 0;
                      scanR (ri + 1)
                    end
              end
          val () = scanR 0
        in
          case !best of
            NONE => ()
          | SOME (ri, v, cand, _, _) =>
              (Array.update (inserted, ri, true);
               markActive (activeArr, Vector.sub (reqs, ri), true);
               Array.update (routesArr, v, cand);
               round ())
        end
    in
      round ()
    end

  (* ---- Strategy 1, 2, 3: PathCheapestArc / PathMostConstrainedArc / EvaluatorStrategy ---- *)

  fun runPathExtend (mv : M.model_view, mode : int) : int list vector =
    (* mode = 0: PathCheapestArc, 1: PathMostConstrainedArc, 2: EvaluatorStrategy *)
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val reqs = buildRequests mv
      val nr = Vector.length reqs
      val di = analyzeDisjunctions mv
      val inserted = Array.array (nr, false)
      val activeArr = Array.array (ni, false)
      val routesArr = Array.array (nv, [] : int list)

      fun scoreNode (v : int, lastIdx : int, r : req) : IntInf.int * IntInf.int =
        let
          val head = reqHead r
          val evalFn =
            if mode = 2 then
              (case #firstSolutionEvaluator mv of
                 SOME f => f
               | NONE => Vector.sub (#arcEvaluators mv, v))
            else Vector.sub (#arcEvaluators mv, v)
          val arcC = evalFn (lastIdx, head)
          val primary =
            if mode = 1 then
              (* Favor fewest allowed vehicles and tightest cumulative windows *)
              let
                val ac = IntInf.fromInt (allowedCount (mv, r))
                val winSpan =
                  Vector.foldl (fn (dim : M.dimension_view, acc) =>
                    let val (lo, hi) = Vector.sub (#cumulWindows dim, head)
                    in IntInf.+ (acc, IntInf.- (hi, lo)) end) z0 (#dimensions mv)
              in
                IntInf.+ (IntInf.* (ac, IntInf.fromInt 1000000), winSpan)
              end
            else arcC
        in
          (primary, arcC)
        end

      fun extendVehicle v =
        if v >= nv then ()
        else
          let
            val sIdx = I.startOfVehicle (idx, v)
            fun step (curRoute : int list, lastIdx : int) =
              let
                val best = ref (NONE : (int * int list * IntInf.int * IntInf.int) option)
                fun scan ri =
                  if ri >= nr then ()
                  else if Array.sub (inserted, ri) then scan (ri + 1)
                  else
                    let
                      val r = Vector.sub (reqs, ri)
                    in
                      if not (reqAllowedOnVehicle (mv, r, v)) then scan (ri + 1)
                      else
                        case checkDisjInsert (mv, di, activeArr, r) of
                          NONE => scan (ri + 1)
                        | SOME (savedPen, isMand) =>
                            let
                              val candOpt =
                                case r of
                                  SingleReq u =>
                                    let val c = curRoute @ [u]
                                    in if S.isSingleRouteFeasible (mv, v, c) then SOME c else NONE end
                                | PairReq (p, d) =>
                                    let val c1 = curRoute @ [p, d]
                                    in
                                      if S.isSingleRouteFeasible (mv, v, c1) then SOME c1
                                      else
                                        (case bestInsertIntoVehicle (mv, false, v, curRoute, r) of
                                           SOME (c2, _) => SOME c2
                                         | NONE => NONE)
                                    end
                            in
                              (case candOpt of
                                 NONE => ()
                               | SOME cand =>
                                   let
                                     val delta = arcInsertionDelta (mv, v, curRoute, cand)
                                     val net = IntInf.- (delta, savedPen)
                                   in
                                     if isMand orelse IntInf.< (net, z0) then
                                       let val (k1, k2) = scoreNode (v, lastIdx, r)
                                       in
                                         case !best of
                                           NONE => best := SOME (ri, cand, k1, k2)
                                         | SOME (_, _, bk1, bk2) =>
                                             if IntInf.< (k1, bk1) orelse (k1 = bk1 andalso IntInf.< (k2, bk2)) then
                                               best := SOME (ri, cand, k1, k2)
                                             else ()
                                       end
                                     else ()
                                   end);
                              scan (ri + 1)
                            end
                    end
                val () = scan 0
              in
                case !best of
                  NONE => Array.update (routesArr, v, curRoute)
                | SOME (ri, cand, _, _) =>
                    (Array.update (inserted, ri, true);
                     markActive (activeArr, Vector.sub (reqs, ri), true);
                     step (cand, List.last cand))
              end
          in
            step ([], sIdx);
            extendVehicle (v + 1)
          end
      val () = extendVehicle 0
      val () = insertRemaining (mv, di, false, reqs, inserted, activeArr, routesArr)
    in
      Array.vector routesArr
    end

  (* ---- Strategy 4 & 5: Clarke-Wright Savings & ParallelSavings ---- *)

  fun runSavings (mv : M.model_view, parallel : bool) : int list vector =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val reqs = buildRequests mv
      val nr = Vector.length reqs
      val di = analyzeDisjunctions mv
      val s0 = I.startOfVehicle (idx, 0)
      val e0 = I.endOfVehicle (idx, 0)
      val eval0 = Vector.sub (#arcEvaluators mv, 0)

      (* Initial singleton routes (one per request that can be served by at least one vehicle) *)
      val pool = Array.tabulate (nr, fn ri => SOME (reqNodes (Vector.sub (reqs, ri))))
      fun firstFeasVeh (vis : int list) : int option =
        let
          fun loop v =
            if v >= nv then NONE
            else if S.isSingleRouteFeasible (mv, v, vis) then SOME v
            else loop (v + 1)
        in loop 0 end

      (* Compute all pairwise savings s(i, j) = cost(tail_i, e0) + cost(s0, head_j) - cost(tail_i, head_j) *)
      val savListRev = ref ([] : (IntInf.int * int * int) list)
      val () =
        let
          fun lpI i =
            if i >= nr then ()
            else
              let
                val tailI = List.last (reqNodes (Vector.sub (reqs, i)))
                val ciEnd = eval0 (tailI, e0)
                fun lpJ j =
                  if j >= nr then ()
                  else
                    (if i <> j then
                       let
                         val headJ = reqHead (Vector.sub (reqs, j))
                         val sav = IntInf.- (IntInf.+ (ciEnd, eval0 (s0, headJ)), eval0 (tailI, headJ))
                       in
                         savListRev := (sav, i, j) :: !savListRev
                       end
                     else ();
                     lpJ (j + 1))
              in
                lpJ 0;
                lpI (i + 1)
              end
        in lpI 0 end

      val sortedSavings =
        ListSort.sort (fn ((s1, _, _), (s2, _, _)) => IntInf.compare (s2, s1)) (!savListRev)

      (* Route membership tracking for endpoint merges *)
      val owner = Array.tabulate (nr, fn i => i)
      val isHead = Array.array (nr, true)
      val isTail = Array.array (nr, true)

      fun tryMerge (i : int, j : int) : bool =
        let
          val ri = Array.sub (owner, i)
          val rj = Array.sub (owner, j)
        in
          if ri = rj orelse not (Array.sub (isTail, i)) orelse not (Array.sub (isHead, j)) then false
          else
            case (Array.sub (pool, ri), Array.sub (pool, rj)) of
              (SOME l1, SOME l2) =>
                let val merged = l1 @ l2
                in
                  case firstFeasVeh merged of
                    NONE => false
                  | SOME _ =>
                      (Array.update (pool, ri, SOME merged);
                       Array.update (pool, rj, NONE);
                       Array.update (isTail, i, false);
                       Array.update (isHead, j, false);
                       (* Update owners of all requests previously in rj *)
                       let
                         fun upd k =
                           if k >= nr then ()
                           else (if Array.sub (owner, k) = rj then Array.update (owner, k, ri) else ();
                                 upd (k + 1))
                       in upd 0 end;
                       true)
                end
            | _ => false
        end

      val () =
        if parallel then
          List.app (fn (sav, i, j) =>
            if IntInf.>= (sav, z0) then ignore (tryMerge (i, j)) else ()) sortedSavings
        else
          (* Sequential savings: grow one active route completely before moving to next *)
          let
            val locked = Array.array (nr, false)
            fun growRoute seed =
              let
                fun findAndMerge [] = false
                  | findAndMerge ((sav, i, j) :: rest) =
                      if IntInf.< (sav, z0) then false
                      else if (Array.sub (owner, i) = seed andalso not (Array.sub (locked, Array.sub (owner, j)))
                               andalso tryMerge (i, j)) then true
                      else if (Array.sub (owner, j) = seed andalso not (Array.sub (locked, Array.sub (owner, i)))
                               andalso tryMerge (i, j)) then true
                      else findAndMerge rest
              in
                if findAndMerge sortedSavings then growRoute seed else ()
              end
            fun loop k =
              if k >= nr then ()
              else
                (if Option.isSome (Array.sub (pool, k)) andalso not (Array.sub (locked, k)) then
                   (growRoute k; Array.update (locked, k, true))
                 else ();
                 loop (k + 1))
          in loop 0 end

      (* Pack surviving pool routes onto vehicles 0..nv-1 (largest first), then insert leftovers *)
      val surviving =
        ListSort.sort (fn (a, b) => Int.compare (List.length b, List.length a))
          (List.mapPartial (fn i => Array.sub (pool, i)) (List.tabulate (nr, fn i => i)))

      val routesArr = Array.array (nv, [] : int list)
      val activeArr = Array.array (ni, false)
      val inserted = Array.array (nr, false)
      val reqOfNode = Array.array (ni, ~1)
      val () =
        let
          fun markR ri =
            if ri >= nr then ()
            else (List.app (fn u => Array.update (reqOfNode, u, ri)) (reqNodes (Vector.sub (reqs, ri)));
                  markR (ri + 1))
        in markR 0 end

      fun assignPoolRoute vis =
        (* Check disjunction cardinality for whole route *)
        let
          fun findBestV (v, bestOpt) =
            if v >= nv then bestOpt
            else if not (List.null (Array.sub (routesArr, v))) then findBestV (v + 1, bestOpt)
            else if not (S.isSingleRouteFeasible (mv, v, vis)) then findBestV (v + 1, bestOpt)
            else
              let val c = IntInf.+ (S.routeArcCost (mv, v, vis), Vector.sub (#vehicleFixedCosts mv, v))
              in
                case bestOpt of
                  NONE => findBestV (v + 1, SOME (v, c))
                | SOME (_, bc) => findBestV (v + 1, if IntInf.< (c, bc) then SOME (v, c) else bestOpt)
              end
        in
          case findBestV (0, NONE) of
            NONE => ()
          | SOME (v, _) =>
              (* Verify every request in vis satisfies disjunctions *)
              let
                val backup = Array.tabulate (ni, fn i => Array.sub (activeArr, i))
                fun markAll [] = true
                  | markAll (u :: us) =
                      let val ri = Array.sub (reqOfNode, u)
                      in
                        if Array.sub (activeArr, u) then markAll us
                        else
                          let val r = Vector.sub (reqs, ri)
                          in
                            case checkDisjInsert (mv, di, activeArr, r) of
                              NONE => false
                            | SOME _ => (markActive (activeArr, r, true); markAll us)
                          end
                      end
              in
                if markAll vis then
                  (Array.update (routesArr, v, vis);
                   List.app (fn u =>
                     let val ri = Array.sub (reqOfNode, u)
                     in if ri >= 0 then Array.update (inserted, ri, true) else () end) vis)
                else
                  Array.appi (fn (i, b) => Array.update (activeArr, i, b)) backup
              end
        end
      val () = List.app assignPoolRoute surviving
      val () = insertRemaining (mv, di, false, reqs, inserted, activeArr, routesArr)
    in
      Array.vector routesArr
    end

  (* ---- Strategy 6: Wren-Holliday Polar Sweep ---- *)

  fun runSweep (mv : M.model_view) : int list vector =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val reqs = buildRequests mv
      val nr = Vector.length reqs
      val di = analyzeDisjunctions mv
      val s0 = I.startOfVehicle (idx, 0)
      val depotNode = I.indexToNode (idx, s0)

      fun angleOfReq (ri : int) : real =
        let val u = reqHead (Vector.sub (reqs, ri))
        in
          case #coordinates mv of
            SOME coords =>
              let
                val (dx, dy) = Vector.sub (coords, depotNode)
                val (ux, uy) = Vector.sub (coords, I.indexToNode (idx, u))
              in
                Math.atan2 (uy - dy, ux - dx)
              end
          | NONE =>
              (* Fallback angular ordering from arc costs relative to depot and first visit *)
              let
                val eval0 = Vector.sub (#arcEvaluators mv, 0)
                val d0 = Real.fromLargeInt (eval0 (s0, u))
                val refU = if nr > 0 then reqHead (Vector.sub (reqs, 0)) else s0
                val d1 = Real.fromLargeInt (eval0 (refU, u))
              in
                Math.atan2 (d1 - d0, d0 + 1.0)
              end
        end

      val order =
        ListSort.sort (fn ((a1, _), (a2, _)) => Real.compare (a1, a2))
          (List.tabulate (nr, fn ri => (angleOfReq ri, ri)))

      val routesArr = Array.array (nv, [] : int list)
      val inserted = Array.array (nr, false)
      val activeArr = Array.array (ni, false)
      val curVeh = ref 0

      fun place (_, ri) =
        let
          val r = Vector.sub (reqs, ri)
        in
          case checkDisjInsert (mv, di, activeArr, r) of
            NONE => ()
          | SOME (savedPen, isMand) =>
              let
                fun tryFrom v =
                  if v >= nv then ()
                  else
                    case bestInsertIntoVehicle (mv, false, v, Array.sub (routesArr, v), r) of
                      SOME (cand, delta) =>
                        if isMand orelse IntInf.< (IntInf.- (delta, savedPen), z0) then
                          (Array.update (routesArr, v, cand);
                           Array.update (inserted, ri, true);
                           markActive (activeArr, r, true);
                           curVeh := v)
                        else ()
                    | NONE => tryFrom (v + 1)
              in
                tryFrom (!curVeh)
              end
        end
      val () = List.app place order
      val () = insertRemaining (mv, di, false, reqs, inserted, activeArr, routesArr)
    in
      Array.vector routesArr
    end

  (* ---- Strategy 7: Christofides (bridging GraphExact.christofides + Prins split) ---- *)

  fun runChristofides (mv : M.model_view, useMinMatching : bool) : int list vector =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val reqs = buildRequests mv
      val nr = Vector.length reqs
      val di = analyzeDisjunctions mv
      val s0 = I.startOfVehicle (idx, 0)
      val eval0 = Vector.sub (#arcEvaluators mv, 0)
      val k = nr + 1
      (* Node 0 = depot s0; nodes 1..nr = request heads *)
      fun idxOfLocal i = if i = 0 then s0 else reqHead (Vector.sub (reqs, i - 1))
      (* Shift distances so all pairs are non-negative for GraphExact.christofides *)
      val minD = ref z0
      val () =
        let
          fun lpI i =
            if i >= k then ()
            else
              let
                val ui = idxOfLocal i
                fun lpJ j =
                  if j >= k then ()
                  else
                    (if i <> j then
                       let
                         val uj = idxOfLocal j
                         val d = IntInf.+ (eval0 (ui, uj), eval0 (uj, ui))
                       in
                         if IntInf.< (d, !minD) then minD := d else ()
                       end
                     else ();
                     lpJ (j + 1))
              in lpJ (i + 1); lpI (i + 1) end
        in lpI 0 end
      val shift = if IntInf.< (!minD, z0) then IntInf.~ (!minD) else z0
      fun symDist (i : int, j : int) : real =
        if i = j then 0.0
        else
          let
            val ui = idxOfLocal i
            val uj = idxOfLocal j
            val d = IntInf.+ (IntInf.+ (eval0 (ui, uj), eval0 (uj, ui)), shift)
          in
            Real.fromLargeInt d / 2.0
          end

      val graphLim : GraphLimits.limits = {
        maxNodes = Int.max (k + 4, #maxNodes GraphLimits.default),
        maxEdges = Int.max (k * k + 4, #maxEdges GraphLimits.default),
        maxCrossings = #maxCrossings GraphLimits.default,
        maxIsoStates = #maxIsoStates GraphLimits.default,
        exactBudget = #exactBudget GraphLimits.default
      }
      val tourOrder =
        let
          val {tour, ...} = GraphExact.christofides graphLim {useMinMatching = useMinMatching} (k, symDist)
          (* Rotate tour so 0 (depot) is first, then drop 0 *)
          fun splitAtZero ([], acc) = List.rev acc
            | splitAtZero (0 :: rest, acc) = rest @ List.rev acc
            | splitAtZero (x :: rest, acc) = splitAtZero (rest, x :: acc)
        in
          List.map (fn x => x - 1) (splitAtZero (tour, []))
        end handle GraphError.GraphError _ => List.tabulate (nr, fn i => i)

      val routesArr = Array.array (nv, [] : int list)
      val inserted = Array.array (nr, false)
      val activeArr = Array.array (ni, false)

      (* Pack giant tour into vehicles using Prins-style DP split for pure single-visit models,
         or sequential feasible packing with fallback cheapest insertion *)
      val curV = ref 0
      fun packOne ri =
        if ri < 0 orelse ri >= nr orelse Array.sub (inserted, ri) then ()
        else
          let
            val r = Vector.sub (reqs, ri)
          in
            case checkDisjInsert (mv, di, activeArr, r) of
              NONE => ()
            | SOME (savedPen, isMand) =>
                let
                  fun tryAppend v =
                    if v >= nv then ()
                    else
                      let
                        val curR = Array.sub (routesArr, v)
                        val candOpt =
                          case r of
                            SingleReq u =>
                              let val c = curR @ [u]
                              in if S.isSingleRouteFeasible (mv, v, c) then SOME (c, arcInsertionDelta (mv, v, curR, c)) else NONE end
                          | PairReq _ => bestInsertIntoVehicle (mv, false, v, curR, r)
                      in
                        case candOpt of
                          SOME (cand, delta) =>
                            if isMand orelse IntInf.< (IntInf.- (delta, savedPen), z0) then
                              (Array.update (routesArr, v, cand);
                               Array.update (inserted, ri, true);
                               markActive (activeArr, r, true);
                               curV := v)
                            else ()
                        | NONE => tryAppend (v + 1)
                      end
                in
                  tryAppend (!curV)
                end
          end
      val () = List.app packOne tourOrder
      val () = insertRemaining (mv, di, false, reqs, inserted, activeArr, routesArr)
    in
      Array.vector routesArr
    end

  (* ---- Strategy 8: AllUnperformed ---- *)

  fun runAllUnperformed (mv : M.model_view) : int list vector =
    Vector.tabulate (I.numVehicles (#index mv), fn _ => [])

  (* ---- Strategy 9: BestInsertion (global full-model cost) ---- *)

  fun runBestInsertion (mv : M.model_view) : int list vector =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val reqs = buildRequests mv
      val nr = Vector.length reqs
      val di = analyzeDisjunctions mv
      val routesArr = Array.array (nv, [] : int list)
      val inserted = Array.array (nr, false)
      val activeArr = Array.array (ni, false)
      val () = insertRemaining (mv, di, true, reqs, inserted, activeArr, routesArr)
    in
      Array.vector routesArr
    end

  (* ---- Strategy 10: ParallelCheapestInsertion ---- *)

  fun runParallelCheapestInsertion (mv : M.model_view) : int list vector =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val reqs = buildRequests mv
      val nr = Vector.length reqs
      val di = analyzeDisjunctions mv
      val routesArr = Array.array (nv, [] : int list)
      val inserted = Array.array (nr, false)
      val activeArr = Array.array (ni, false)
      val () = insertRemaining (mv, di, false, reqs, inserted, activeArr, routesArr)
    in
      Array.vector routesArr
    end

  (* ---- Strategy 11: SequentialCheapestInsertion ---- *)

  fun runSequentialCheapestInsertion (mv : M.model_view) : int list vector =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val reqs = buildRequests mv
      val nr = Vector.length reqs
      val di = analyzeDisjunctions mv
      val routesArr = Array.array (nv, [] : int list)
      val inserted = Array.array (nr, false)
      val activeArr = Array.array (ni, false)

      fun fillVehicle v =
        if v >= nv then ()
        else
          let
            fun step () =
              let
                val best = ref (NONE : (int * int list * IntInf.int * bool) option)
                fun scan ri =
                  if ri >= nr then ()
                  else if Array.sub (inserted, ri) then scan (ri + 1)
                  else
                    let
                      val r = Vector.sub (reqs, ri)
                    in
                      (case checkDisjInsert (mv, di, activeArr, r) of
                         NONE => ()
                       | SOME (savedPen, isMand) =>
                           (case bestInsertIntoVehicle (mv, false, v, Array.sub (routesArr, v), r) of
                              NONE => ()
                            | SOME (cand, delta) =>
                                let val net = IntInf.- (delta, savedPen)
                                in
                                  if isMand orelse IntInf.< (net, z0) then
                                    case !best of
                                      NONE => best := SOME (ri, cand, net, isMand)
                                    | SOME (_, _, bd, bMand) =>
                                        if (isMand andalso not bMand)
                                           orelse (isMand = bMand andalso IntInf.< (net, bd)) then
                                          best := SOME (ri, cand, net, isMand)
                                        else ()
                                  else ()
                                end));
                      scan (ri + 1)
                    end
                val () = scan 0
              in
                case !best of
                  NONE => ()
                | SOME (ri, cand, _, _) =>
                    (Array.update (inserted, ri, true);
                     markActive (activeArr, Vector.sub (reqs, ri), true);
                     Array.update (routesArr, v, cand);
                     step ())
              end
          in
            step ();
            fillVehicle (v + 1)
          end
      val () = fillVehicle 0
      val () = insertRemaining (mv, di, false, reqs, inserted, activeArr, routesArr)
    in
      Array.vector routesArr
    end

  (* ---- Strategy 12 & 13: LocalCheapestInsertion & LocalCheapestCostInsertion ---- *)

  fun runLocalCheapestInsertion (mv : M.model_view, useFullCost : bool) : int list vector =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val reqs = buildRequests mv
      val nr = Vector.length reqs
      val di = analyzeDisjunctions mv

      fun avgDepotDist (r : req) : IntInf.int =
        let
          val u = reqHead r
          fun sumV (v, acc) =
            if v >= nv then acc
            else
              let
                val ev = Vector.sub (#arcEvaluators mv, v)
                val s = I.startOfVehicle (idx, v)
                val e = I.endOfVehicle (idx, v)
              in
                sumV (v + 1, IntInf.+ (acc, IntInf.+ (ev (s, u), ev (u, e))))
              end
        in
          sumV (0, z0)
        end

      fun reqPenalty (r : req) : IntInf.int =
        case Vector.sub (#dropPenalty di, reqHead r) of
          SOME p => p
        | NONE => bigCost

      (* OR-Tools priority: mandatory first, fewest allowed vehicles, highest penalty, farthest from depots *)
      fun cmpReq (ri1 : int, ri2 : int) : order =
        let
          val r1 = Vector.sub (reqs, ri1)
          val r2 = Vector.sub (reqs, ri2)
          val opt1 = reqIsOptional (di, r1)
          val opt2 = reqIsOptional (di, r2)
        in
          if opt1 <> opt2 then (if opt1 then GREATER else LESS)
          else
            case Int.compare (allowedCount (mv, r1), allowedCount (mv, r2)) of
              EQUAL =>
                (case IntInf.compare (reqPenalty r2, reqPenalty r1) of
                   EQUAL => IntInf.compare (avgDepotDist r2, avgDepotDist r1)
                 | ord => ord)
            | ord => ord
        end

      val order = ListSort.sort cmpReq (List.tabulate (nr, fn i => i))
      val routesArr = Array.array (nv, [] : int list)
      val activeArr = Array.array (ni, false)
      val inserted = Array.array (nr, false)

      fun insertOne ri =
        let
          val r = Vector.sub (reqs, ri)
        in
          case checkDisjInsert (mv, di, activeArr, r) of
            NONE => ()
          | SOME (savedPen, isMand) =>
              let
                fun scanV (v, bestOpt) =
                  if v >= nv then bestOpt
                  else
                    case bestInsertIntoVehicle (mv, useFullCost, v, Array.sub (routesArr, v), r) of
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
                       markActive (activeArr, r, true))
                    else ()
              end
        end
      val () = List.app insertOne order
      val () = insertRemaining (mv, di, useFullCost, reqs, inserted, activeArr, routesArr)
    in
      Array.vector routesArr
    end

  (* ---- Strategy 14, 15, 16: GlobalCheapestArc / LocalCheapestArc / FirstUnboundMinValue ---- *)

  fun runGlobalCheapestArc (mv : M.model_view) : int list vector =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val reqs = buildRequests mv
      val nr = Vector.length reqs
      val di = analyzeDisjunctions mv
      val eval0 = Vector.sub (#arcEvaluators mv, 0)

      (* Build fragments from globally cheapest arcs (a -> b) avoiding premature cycles *)
      val fragOf = Array.tabulate (nr, fn i => i)
      val frags = Array.tabulate (nr, fn i => SOME (reqNodes (Vector.sub (reqs, i))))
      val isStartFrag = Array.array (nr, true)
      val isEndFrag = Array.array (nr, true)

      val arcsRev = ref ([] : (IntInf.int * int * int) list)
      val () =
        let
          fun lpI i =
            if i >= nr then ()
            else
              let
                val tailI = List.last (reqNodes (Vector.sub (reqs, i)))
                fun lpJ j =
                  if j >= nr then ()
                  else
                    (if i <> j then
                       arcsRev := (eval0 (tailI, reqHead (Vector.sub (reqs, j))), i, j) :: !arcsRev
                     else ();
                     lpJ (j + 1))
              in lpJ 0; lpI (i + 1) end
        in lpI 0 end

      val sortedArcs = ListSort.sort (fn ((c1, _, _), (c2, _, _)) => IntInf.compare (c1, c2)) (!arcsRev)
      fun anyVehFeas vis =
        let fun lp v = if v >= nv then false else S.isSingleRouteFeasible (mv, v, vis) orelse lp (v + 1)
        in lp 0 end

      val () =
        List.app (fn (_, i, j) =>
          let
            val fi = Array.sub (fragOf, i)
            val fj = Array.sub (fragOf, j)
          in
            if fi <> fj andalso Array.sub (isEndFrag, i) andalso Array.sub (isStartFrag, j) then
              case (Array.sub (frags, fi), Array.sub (frags, fj)) of
                (SOME l1, SOME l2) =>
                  let val merged = l1 @ l2
                  in
                    if anyVehFeas merged then
                      (Array.update (frags, fi, SOME merged);
                       Array.update (frags, fj, NONE);
                       Array.update (isEndFrag, i, false);
                       Array.update (isStartFrag, j, false);
                       let
                         fun upd k =
                           if k >= nr then ()
                           else (if Array.sub (fragOf, k) = fj then Array.update (fragOf, k, fi) else ();
                                 upd (k + 1))
                       in upd 0 end)
                    else ()
                  end
              | _ => ()
            else ()
          end) sortedArcs

      val routesArr = Array.array (nv, [] : int list)
      val inserted = Array.array (nr, false)
      val activeArr = Array.array (ni, false)
      val reqOfNode = Array.array (ni, ~1)
      val () =
        let
          fun markR ri =
            if ri >= nr then ()
            else (List.app (fn u => Array.update (reqOfNode, u, ri)) (reqNodes (Vector.sub (reqs, ri)));
                  markR (ri + 1))
        in markR 0 end

      val chains =
        ListSort.sort (fn (a, b) => Int.compare (List.length b, List.length a))
          (List.mapPartial (fn i => Array.sub (frags, i)) (List.tabulate (nr, fn i => i)))
      val () =
        List.app (fn vis =>
          let
            fun findV v =
              if v >= nv then NONE
              else if List.null (Array.sub (routesArr, v)) andalso S.isSingleRouteFeasible (mv, v, vis) then SOME v
              else findV (v + 1)
          in
            case findV 0 of
              NONE => ()
            | SOME v =>
                let
                  val backup = Array.tabulate (ni, fn i => Array.sub (activeArr, i))
                  fun okAll [] = true
                    | okAll (u :: us) =
                        if Array.sub (activeArr, u) then okAll us
                        else
                          let val r = Vector.sub (reqs, Array.sub (reqOfNode, u))
                          in
                            case checkDisjInsert (mv, di, activeArr, r) of
                              NONE => false
                            | SOME _ => (markActive (activeArr, r, true); okAll us)
                          end
                in
                  if okAll vis then
                    (Array.update (routesArr, v, vis);
                     List.app (fn u =>
                       let val ri = Array.sub (reqOfNode, u)
                       in if ri >= 0 then Array.update (inserted, ri, true) else () end) vis)
                  else
                    Array.appi (fn (i, b) => Array.update (activeArr, i, b)) backup
                end
          end) chains
      val () = insertRemaining (mv, di, false, reqs, inserted, activeArr, routesArr)
    in
      Array.vector routesArr
    end

  fun runLocalCheapestArc (mv : M.model_view) : int list vector =
    (* Assign each unbound request in ascending index order to the vehicle where
       appending after its current tail has minimum arc cost *)
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val reqs = buildRequests mv
      val nr = Vector.length reqs
      val di = analyzeDisjunctions mv
      val order =
        ListSort.sort (fn (a, b) => Int.compare (reqHead (Vector.sub (reqs, a)), reqHead (Vector.sub (reqs, b))))
          (List.tabulate (nr, fn i => i))
      val routesArr = Array.array (nv, [] : int list)
      val inserted = Array.array (nr, false)
      val activeArr = Array.array (ni, false)

      fun place ri =
        let
          val r = Vector.sub (reqs, ri)
        in
          case checkDisjInsert (mv, di, activeArr, r) of
            NONE => ()
          | SOME (savedPen, isMand) =>
              let
                fun tryV (v, bestOpt) =
                  if v >= nv then bestOpt
                  else
                    let
                      val cur = Array.sub (routesArr, v)
                      val lastIdx = if List.null cur then I.startOfVehicle (idx, v) else List.last cur
                      val candOpt =
                        case r of
                          SingleReq u =>
                            let val c = cur @ [u]
                            in if S.isSingleRouteFeasible (mv, v, c) then SOME c else NONE end
                        | PairReq _ =>
                            Option.map #1 (bestInsertIntoVehicle (mv, false, v, cur, r))
                    in
                      case candOpt of
                        NONE => tryV (v + 1, bestOpt)
                      | SOME cand =>
                          let
                            val arcC = Vector.sub (#arcEvaluators mv, v) (lastIdx, reqHead r)
                            val net = IntInf.- (arcInsertionDelta (mv, v, cur, cand), savedPen)
                          in
                            if isMand orelse IntInf.< (net, z0) then
                              case bestOpt of
                                NONE => tryV (v + 1, SOME (v, cand, arcC))
                              | SOME (_, _, bc) =>
                                  tryV (v + 1, if IntInf.< (arcC, bc) then SOME (v, cand, arcC) else bestOpt)
                            else tryV (v + 1, bestOpt)
                          end
                    end
              in
                case tryV (0, NONE) of
                  NONE => ()
                | SOME (v, cand, _) =>
                    (Array.update (routesArr, v, cand);
                     Array.update (inserted, ri, true);
                     markActive (activeArr, r, true))
              end
        end
      val () = List.app place order
      val () = insertRemaining (mv, di, false, reqs, inserted, activeArr, routesArr)
    in
      Array.vector routesArr
    end

  fun runFirstUnboundMinValue (mv : M.model_view) : int list vector =
    let
      val idx = #index mv
      val nv = I.numVehicles idx
      val ni = I.numIndices idx
      val reqs = buildRequests mv
      val nr = Vector.length reqs
      val di = analyzeDisjunctions mv
      val order =
        ListSort.sort (fn (a, b) => Int.compare (reqHead (Vector.sub (reqs, a)), reqHead (Vector.sub (reqs, b))))
          (List.tabulate (nr, fn i => i))
      val routesArr = Array.array (nv, [] : int list)
      val inserted = Array.array (nr, false)
      val activeArr = Array.array (ni, false)

      fun place ri =
        let
          val r = Vector.sub (reqs, ri)
        in
          case checkDisjInsert (mv, di, activeArr, r) of
            NONE => ()
          | SOME (savedPen, isMand) =>
              let
                fun firstV v =
                  if v >= nv then ()
                  else
                    let
                      val cur = Array.sub (routesArr, v)
                      val candOpt =
                        case r of
                          SingleReq u =>
                            let val c = cur @ [u]
                            in if S.isSingleRouteFeasible (mv, v, c) then SOME c else NONE end
                        | PairReq _ =>
                            Option.map #1 (bestInsertIntoVehicle (mv, false, v, cur, r))
                    in
                      case candOpt of
                        SOME cand =>
                          let val net = IntInf.- (arcInsertionDelta (mv, v, cur, cand), savedPen)
                          in
                            if isMand orelse IntInf.< (net, z0) then
                              (Array.update (routesArr, v, cand);
                               Array.update (inserted, ri, true);
                               markActive (activeArr, r, true))
                            else ()
                          end
                      | NONE => firstV (v + 1)
                    end
              in
                firstV 0
              end
        end
      val () = List.app place order
      val () = insertRemaining (mv, di, false, reqs, inserted, activeArr, routesArr)
    in
      Array.vector routesArr
    end

  (* ---- Dispatcher ---- *)

  fun runOne (mv : M.model_view, useMinMatching : bool, strat : strategy) : (int list vector * S.eval_solution) option =
    let
      val routes =
        case strat of
          Automatic => runPathExtend (mv, 0)
        | PathCheapestArc => runPathExtend (mv, 0)
        | PathMostConstrainedArc => runPathExtend (mv, 1)
        | EvaluatorStrategy => runPathExtend (mv, 2)
        | Savings => runSavings (mv, false)
        | ParallelSavings => runSavings (mv, true)
        | Sweep => runSweep mv
        | Christofides => runChristofides (mv, useMinMatching)
        | AllUnperformed => runAllUnperformed mv
        | BestInsertion => runBestInsertion mv
        | ParallelCheapestInsertion => runParallelCheapestInsertion mv
        | SequentialCheapestInsertion => runSequentialCheapestInsertion mv
        | LocalCheapestInsertion => runLocalCheapestInsertion (mv, false)
        | LocalCheapestCostInsertion => runLocalCheapestInsertion (mv, true)
        | GlobalCheapestArc => runGlobalCheapestArc mv
        | LocalCheapestArc => runLocalCheapestArc mv
        | FirstUnboundMinValue => runFirstUnboundMinValue mv
    in
      case S.evaluateSolution (mv, routes) of
        SOME ev => SOME (routes, ev)
      | NONE => NONE
    end

  fun solve (mv : M.model_view, useMinMatching : bool, strat : strategy) : (int list vector * S.eval_solution) option =
    case strat of
      Automatic =>
        let
          val idx = #index mv
          val nv = I.numVehicles idx
          val nVis = Vector.length (I.visitIndices idx)
          val hasPd = Vector.length (#pickupDeliveries mv) > 0
          val hasDims = Vector.length (#dimensions mv) > 0
          val hasDisj = Vector.length (#disjunctions mv) > 0
          val candidates =
            if nv = 1 andalso not hasPd andalso not hasDims andalso not hasDisj andalso nVis <= 150 then
              [Christofides, PathCheapestArc, ParallelCheapestInsertion]
            else if hasPd orelse hasDims then
              [ParallelCheapestInsertion, LocalCheapestInsertion, PathCheapestArc,
               LocalCheapestCostInsertion, SequentialCheapestInsertion, FirstUnboundMinValue]
            else
              [PathCheapestArc, ParallelCheapestInsertion, Savings, LocalCheapestInsertion, FirstUnboundMinValue]
          fun pickBest ([], bestOpt) = bestOpt
            | pickBest (st :: rest, bestOpt) =
                (case runOne (mv, useMinMatching, st) of
                   NONE => pickBest (rest, bestOpt)
                 | SOME (rs, ev) =>
                     (case bestOpt of
                        NONE =>
                          (* For Automatic, try at most the first two fast candidates to compare *)
                          if List.length rest >= 1 andalso not hasPd andalso nVis <= 80 then
                            pickBest ([hd rest], SOME (rs, ev))
                          else SOME (rs, ev)
                      | SOME (_, bev) =>
                          if IntInf.< (#totalCost ev, #totalCost bev) then SOME (rs, ev)
                          else bestOpt))
        in
          pickBest (candidates, NONE)
        end
    | _ => runOne (mv, useMinMatching, strat)
end
