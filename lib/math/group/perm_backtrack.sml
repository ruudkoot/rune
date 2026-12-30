(* Leon partition-refinement backtrack search (`H65`) for permutation groups:
   set/partition stabilizers and transporters, element and subgroup
   centralizers, center, normalizers, intersections, element and subgroup
   conjugacy, double cosets, and Kantor/Butler-Cannon Sylow `p`-subgroups.

   Implements: PERM_BACKTRACK where type perm_group = PermGroup.t *)
structure PermBacktrack :> PERM_BACKTRACK where type perm_group = PermGroup.t =
struct
  type budget = GroupBudget.t
  type perm_group = PermGroup.t
  type ordered_partition = int list list

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Ordered partition representation and Leon refinement ---- *)

  type part_state = {
    cells : int list vector,
    cellOf : int vector
  }

  fun buildPartState (n : int, cellsList : int list list) : part_state =
    let
      val cVec = Vector.fromList cellsList
      val arr = Array.array (n, 0)
      val () =
        Vector.appi
          (fn (cid, cell) => List.app (fn pt => Array.update (arr, pt - 1, cid)) cell)
          cVec
    in
      {cells = cVec, cellOf = Array.vector arr}
    end

  fun validateOrderedPartition (oper : string, n : int, part : ordered_partition) : ordered_partition =
    let
      val seen = Array.array (n, false)
      fun checkCell cell =
        case cell of
          [] => MathError.raiseError (MathError.Domain, oper, "partition contains an empty cell")
        | _ =>
            let
              val () =
                List.app
                  (fn pt =>
                    if pt < 1 orelse pt > n then
                      MathError.raiseError
                        (MathError.Domain, oper,
                         "partition point " ^ Int.toString pt ^ " out of range 1.." ^ Int.toString n)
                    else if Array.sub (seen, pt - 1) then
                      MathError.raiseError
                        (MathError.Domain, oper,
                         "duplicate point " ^ Int.toString pt ^ " in partition")
                    else
                      Array.update (seen, pt - 1, true))
                  cell
            in
              ListSort.sort Int.compare cell
            end
      val cleaned = List.map checkCell part
      fun checkAllCovered i =
        if i >= n then ()
        else if not (Array.sub (seen, i)) then
          MathError.raiseError
            (MathError.Domain, oper,
             "point " ^ Int.toString (i + 1) ^ " missing from partition")
        else checkAllCovered (i + 1)
      val () = checkAllCovered 0
    in
      cleaned
    end

  fun trivialPart (n : int) : part_state =
    if n = 0 then {cells = Vector.fromList [], cellOf = Vector.fromList []}
    else buildPartState (n, [List.tabulate (n, fn i => i + 1)])

  (* Split a single cell by integer key into sorted `(key, sortedPoints)` buckets. *)
  fun splitCellByKey (cell : int list, keyFn : int -> int) : (int * int list) list =
    let
      val keyed = List.map (fn pt => (keyFn pt, pt)) cell
      val sorted =
        ListSort.sort
          (fn ((k1, p1), (k2, p2)) =>
            case Int.compare (k1, k2) of
              EQUAL => Int.compare (p1, p2)
            | c => c)
          keyed
      fun group ([], curK, curPts, acc) = List.rev ((curK, List.rev curPts) :: acc)
        | group ((k, p) :: rest, curK, curPts, acc) =
            if k = curK then group (rest, curK, p :: curPts, acc)
            else group (rest, k, [p], (curK, List.rev curPts) :: acc)
    in
      case sorted of
        [] => []
      | (k0, p0) :: rest => group (rest, k0, [p0], [])
    end

  (* Simultaneously refine `(pi, lam)` using invariants `(keyPi, keyLam)`.
     Returns `NONE` if any cell bucket key or size mismatches. *)
  fun refineByKeys (n : int, pi : part_state, lam : part_state,
                    keyPi : int -> int, keyLam : int -> int) : (part_state * part_state) option =
    let
      val numCells = Vector.length (#cells pi)
      fun loop (i : int, piRev : int list list, lamRev : int list list, changed : bool) =
        if i >= numCells then
          if not changed then SOME (pi, lam)
          else SOME (buildPartState (n, List.rev piRev), buildPartState (n, List.rev lamRev))
        else
          let
            val cPi = Vector.sub (#cells pi, i)
            val cLam = Vector.sub (#cells lam, i)
          in
            case (cPi, cLam) of
              ([p], [q]) =>
                if keyPi p = keyLam q then
                  loop (i + 1, cPi :: piRev, cLam :: lamRev, changed)
                else NONE
            | _ =>
                let
                  val bPi = splitCellByKey (cPi, keyPi)
                  val bLam = splitCellByKey (cLam, keyLam)
                  fun matchBuckets ([], [], pAcc, lAcc) = SOME (pAcc, lAcc)
                    | matchBuckets ((k1, ps1) :: r1, (k2, ps2) :: r2, pAcc, lAcc) =
                        if k1 = k2 andalso List.length ps1 = List.length ps2 then
                          matchBuckets (r1, r2, ps1 :: pAcc, ps2 :: lAcc)
                        else NONE
                    | matchBuckets _ = NONE
                in
                  case matchBuckets (bPi, bLam, piRev, lamRev) of
                    NONE => NONE
                  | SOME (pAcc', lAcc') =>
                      let val didSplit = List.length bPi > 1 in
                        loop (i + 1, pAcc', lAcc', changed orelse didSplit)
                      end
                end
          end
    in
      if Vector.length (#cells lam) <> numCells then NONE
      else loop (0, [], [], false)
    end

  fun assignPoint (n : int, pi : part_state, lam : part_state, a : int, b : int)
      : (part_state * part_state) option =
    if Vector.sub (#cellOf pi, a - 1) <> Vector.sub (#cellOf lam, b - 1) then NONE
    else
      refineByKeys
        (n, pi, lam,
         fn p => if p = a then 0 else 1,
         fn q => if q = b then 0 else 1)

  (* Precompute orbit-ID vectors for each level `G^(d)` of a BSGS chain. *)
  fun computeLevelOrbitIds (n : int, ch : Bsgs.t) : int vector vector =
    let
      val baseList = Bsgs.base ch
      val k = List.length baseList
      val sGens = Bsgs.strongGens ch
      val baseVec = Vector.fromList baseList
      fun gensAtLevel d =
        List.filter
          (fn g =>
            let
              fun fixes i =
                if i >= d then true
                else Perm.apply (g, Vector.sub (baseVec, i)) = Vector.sub (baseVec, i)
                     andalso fixes (i + 1)
            in
              fixes 0
            end)
          sGens
      fun orbitIdsFor gens =
        let
          val idArr = Array.array (n, ~1)
          fun mark (start, oid) =
            let
              val () = Array.update (idArr, start - 1, oid)
              fun bfs [] = ()
                | bfs (p :: qs) =
                    let
                      fun step ([], q2) = bfs q2
                        | step (g :: gs, q2) =
                            let val nxt = Perm.apply (g, p) in
                              if Array.sub (idArr, nxt - 1) < 0 then
                                (Array.update (idArr, nxt - 1, oid); step (gs, nxt :: q2))
                              else step (gs, q2)
                            end
                    in
                      step (gens, qs)
                    end
            in
              bfs [start]
            end
          fun go (pt, oid) =
            if pt > n then ()
            else if Array.sub (idArr, pt - 1) >= 0 then go (pt + 1, oid)
            else (mark (pt, oid); go (pt + 1, oid + 1))
          val () = go (1, 0)
        in
          Array.vector idArr
        end
    in
      Vector.tabulate (k + 1, fn d => orbitIdsFor (gensAtLevel d))
    end

  fun refineByLevelOrbits (n : int, orbIds : int vector, curG : Perm.t,
                           pi : part_state, lam : part_state) : (part_state * part_state) option =
    let
      val curGInv = Perm.inv curG
    in
      refineByKeys
        (n, pi, lam,
         fn p => Vector.sub (orbIds, p - 1),
         fn q => Vector.sub (orbIds, Perm.apply (curGInv, q) - 1))
    end

  fun singletonsConsistent (pi : part_state, lam : part_state, x : Perm.t) : bool =
    let
      val cPi = #cells pi
      val cLam = #cells lam
      val m = Vector.length cPi
      fun check i =
        if i >= m then true
        else
          case (Vector.sub (cPi, i), Vector.sub (cLam, i)) of
            ([p], [q]) => Perm.apply (x, p) = q andalso check (i + 1)
          | _ => check (i + 1)
    in
      check 0
    end

  (* ---- Core Leon Partition-Backtrack Engines ---- *)

  (* Type of problem-specific refiner called after each point assignment. *)
  type refiner = int * part_state * part_state * Perm.t -> (part_state * part_state) option

  fun noRefiner (_ : int, pi : part_state, lam : part_state, _ : Perm.t) = SOME (pi, lam)

  (* Find a single element `x in g` satisfying `leafPred x` and mapping `initPi -> initLam`. *)
  fun backtrackTransporter (bdg : budget) (oper : string)
      (g : perm_group, baseOrder : int list,
       initPi : part_state, initLam : part_state,
       refine : refiner,
       leafPred : Perm.t -> bool) : Perm.t option =
    let
      val n = PermGroup.degree g
      val ch = Bsgs.changeBase bdg (PermGroup.bsgs g, baseOrder)
      val baseVec = Vector.fromList (Bsgs.base ch)
      val k = Vector.length baseVec
      val orbIdsVec = computeLevelOrbitIds (n, ch)
      val idN = Perm.identity n
      fun dfs (d : int, curG : Perm.t, pi : part_state, lam : part_state, nodes : int)
          : Perm.t option * int =
        let
          val nodes' = nodes + 1
          val () = GroupBudget.checkBacktrackNodes (bdg, oper, nodes')
        in
          if d >= k then
            if singletonsConsistent (pi, lam, curG) andalso leafPred curG then
              (SOME curG, nodes')
            else (NONE, nodes')
          else
            case refineByLevelOrbits (n, Vector.sub (orbIdsVec, d), curG, pi, lam) of
              NONE => (NONE, nodes')
            | SOME (pi1, lam1) =>
                (case refine (d, pi1, lam1, curG) of
                   NONE => (NONE, nodes')
                 | SOME (pi2, lam2) =>
                     let
                       val bp = Vector.sub (baseVec, d)
                       val bpCell = Vector.sub (#cellOf pi2, bp - 1)
                       val allowed = Vector.sub (#cells lam2, bpCell)
                       val curGInv = Perm.inv curG
                       fun tryAllowed ([], nds) = (NONE, nds)
                         | tryAllowed (gamma :: rest, nds) =
                             let val w = Perm.apply (curGInv, gamma) in
                               case Bsgs.cosetRep (ch, d, w) of
                                 NONE => tryAllowed (rest, nds)
                               | SOME u =>
                                   let val nextG = Perm.compose (u, curG) in
                                     case assignPoint (n, pi2, lam2, bp, gamma) of
                                       NONE => tryAllowed (rest, nds)
                                     | SOME (pi3, lam3) =>
                                         let val (res, nds') = dfs (d + 1, nextG, pi3, lam3, nds) in
                                           case res of
                                             SOME found => (SOME found, nds')
                                           | NONE => tryAllowed (rest, nds')
                                         end
                                   end
                             end
                     in
                       tryAllowed (allowed, nodes')
                     end)
        end
    in
      case refine (0, initPi, initLam, idN) of
        NONE => NONE
      | SOME (pi0, lam0) => #1 (dfs (0, idN, pi0, lam0, 0))
    end

  (* Compute subgroup `P <= g` of all elements preserving `initPi` and satisfying `leafPred`,
     using bottom-up stabilizer-chain search with known-subgroup orbit pruning. *)
  fun backtrackSubgroup (bdg : budget) (oper : string)
      (g : perm_group, baseOrder : int list,
       initPi : part_state, seedKnown : perm_group,
       refine : refiner,
       leafPred : Perm.t -> bool) : perm_group =
    let
      val n = PermGroup.degree g
      val ch = Bsgs.changeBase bdg (PermGroup.bsgs g, baseOrder)
      val baseList = Bsgs.base ch
      val baseVec = Vector.fromList baseList
      val k = Vector.length baseVec
      val orbIdsVec = computeLevelOrbitIds (n, ch)
      val idN = Perm.identity n
      fun prefixPoints d = List.tabulate (d, fn i => Vector.sub (baseVec, i))
      (* Build initial partition with base[0..startLevel-1] fixed as singletons *)
      fun fixPrefix (startLevel : int, pi : part_state, lam : part_state) : (part_state * part_state) option =
        let
          fun go (i, p, l) =
            if i >= startLevel then SOME (p, l)
            else
              let val bp = Vector.sub (baseVec, i) in
                case assignPoint (n, p, l, bp, bp) of
                  NONE => NONE
                | SOME (p', l') => go (i + 1, p', l')
              end
        in
          go (0, pi, lam)
        end

      fun searchLevel (startLevel : int, known : perm_group, nodes : int) : perm_group * int =
        if startLevel < 0 then (known, nodes)
        else
          let
            val bpStart = Vector.sub (baseVec, startLevel)
            val pref = prefixPoints startLevel
          in
            case fixPrefix (startLevel, initPi, initPi) of
              NONE => searchLevel (startLevel - 1, known, nodes)
            | SOME (piPref0, lamPref0) =>
                (case refine (startLevel, piPref0, lamPref0, idN) of
                   NONE => searchLevel (startLevel - 1, known, nodes)
                 | SOME (piPref, lamPref) =>
                     let
                       val bpCell = Vector.sub (#cellOf piPref, bpStart - 1)
                       val rawAllowed = Vector.sub (#cells lamPref, bpCell)
                       (* Filter to points in basicOrbit(ch, startLevel) excluding bpStart *)
                       val candidates =
                         List.filter
                           (fn gamma =>
                             gamma <> bpStart andalso
                             Option.isSome (Bsgs.cosetRep (ch, startLevel, gamma)))
                           rawAllowed
                       (* Find one element in P^(startLevel) sending bpStart -> gamma *)
                       fun findOne (d : int, curG : Perm.t, pi : part_state, lam : part_state, nds : int)
                           : Perm.t option * int =
                         let
                           val nds' = nds + 1
                           val () = GroupBudget.checkBacktrackNodes (bdg, oper, nds')
                         in
                           if d >= k then
                             if singletonsConsistent (pi, lam, curG) andalso leafPred curG then
                               (SOME curG, nds')
                             else (NONE, nds')
                           else
                             case refineByLevelOrbits (n, Vector.sub (orbIdsVec, d), curG, pi, lam) of
                               NONE => (NONE, nds')
                             | SOME (pi1, lam1) =>
                                 (case refine (d, pi1, lam1, curG) of
                                    NONE => (NONE, nds')
                                  | SOME (pi2, lam2) =>
                                      let
                                        val bp = Vector.sub (baseVec, d)
                                        val cIdx = Vector.sub (#cellOf pi2, bp - 1)
                                        val cellLam = Vector.sub (#cells lam2, cIdx)
                                        val curGInv = Perm.inv curG
                                        fun tryCell ([], ns) = (NONE, ns)
                                          | tryCell (gam :: gs, ns) =
                                              let val w = Perm.apply (curGInv, gam) in
                                                case Bsgs.cosetRep (ch, d, w) of
                                                  NONE => tryCell (gs, ns)
                                                | SOME u =>
                                                    let val nextG = Perm.compose (u, curG) in
                                                      case assignPoint (n, pi2, lam2, bp, gam) of
                                                        NONE => tryCell (gs, ns)
                                                      | SOME (pi3, lam3) =>
                                                          let val (r, ns') = findOne (d + 1, nextG, pi3, lam3, ns) in
                                                            case r of
                                                              SOME hit => (SOME hit, ns')
                                                            | NONE => tryCell (gs, ns')
                                                          end
                                                    end
                                              end
                                      in
                                        tryCell (cellLam, nds')
                                      end)
                         end
                       val failed = Array.array (n, false)
                       fun processCands ([], curKnown, curStab, nds) = (curKnown, nds)
                         | processCands (gamma :: rest, curKnown, curStab, nds) =
                             if Array.sub (failed, gamma - 1) then
                               processCands (rest, curKnown, curStab, nds)
                             else
                               let
                                 (* Check if gamma is already in bpStart's orbit under curStab *)
                                 val stabOrbBp = PermGroup.orbit (curStab, bpStart)
                                 val inBpOrb = List.exists (fn p => p = gamma) stabOrbBp
                               in
                                 if inBpOrb then
                                   processCands (rest, curKnown, curStab, nds)
                                 else
                                   case Bsgs.cosetRep (ch, startLevel, gamma) of
                                     NONE => processCands (rest, curKnown, curStab, nds)
                                   | SOME u0 =>
                                       (case assignPoint (n, piPref, lamPref, bpStart, gamma) of
                                          NONE => processCands (rest, curKnown, curStab, nds)
                                        | SOME (pi1, lam1) =>
                                            let val (foundOpt, nds') = findOne (startLevel + 1, u0, pi1, lam1, nds) in
                                              case foundOpt of
                                                SOME x =>
                                                  let
                                                    val known' = PermGroup.fromGens bdg (n, x :: PermGroup.generators curKnown)
                                                    val stab' = PermGroup.fromGens bdg (n, x :: PermGroup.generators curStab)
                                                  in
                                                    processCands (rest, known', stab', nds')
                                                  end
                                              | NONE =>
                                                  (* Mark entire curStab-orbit of gamma as failed *)
                                                  let val gOrb = PermGroup.orbit (curStab, gamma) in
                                                    List.app (fn p => Array.update (failed, p - 1, true)) gOrb;
                                                    processCands (rest, curKnown, curStab, nds')
                                                  end
                                            end)
                               end
                       val initStab = PermGroup.pointwiseStabilizer bdg (known, pref)
                       val (known', nodes') = processCands (candidates, known, initStab, nodes)
                     in
                       searchLevel (startLevel - 1, known', nodes')
                     end)
          end
      val (res, _) = searchLevel (k - 1, seedKnown, 0)
    in
      res
    end

  (* ---- Set and partition stabilizers and transporters ---- *)

  fun validateSet (oper : string, n : int, pts : int list) : int list =
    let
      val () =
        List.app
          (fn p =>
            if p < 1 orelse p > n then
              MathError.raiseError
                (MathError.Domain, oper,
                 "point " ^ Int.toString p ^ " out of range 1.." ^ Int.toString n)
            else ())
          pts
    in
      ListSort.sortUnique Int.compare pts
    end

  fun setToPartition (n : int, s : int list) : ordered_partition =
    let
      val inS = Array.array (n, false)
      val () = List.app (fn p => Array.update (inS, p - 1, true)) s
      fun collectComp (i, acc) =
        if i < 1 then acc
        else if Array.sub (inS, i - 1) then collectComp (i - 1, acc)
        else collectComp (i - 1, i :: acc)
      val comp = collectComp (n, [])
    in
      case (s, comp) of
        ([], []) => []
      | ([], _) => [comp]
      | (_, []) => [s]
      | _ => [s, comp]
    end

  fun orderedBaseFromPart (part : ordered_partition) : int list =
    let
      val sortedCells =
        ListSort.sort (fn (a, b) => Int.compare (List.length a, List.length b)) part
    in
      (* Drop the largest cell since fixing all other cells determines it *)
      case List.rev sortedCells of
        [] => []
      | [_] => []
      | _ :: restRev => List.concat (List.rev restRev)
    end

  fun preservesPartition (part : ordered_partition) (x : Perm.t) : bool =
    List.all
      (fn cell =>
        let val img = ListSort.sort Int.compare (List.map (fn p => Perm.apply (x, p)) cell) in
          img = cell
        end)
      part

  fun mapsPartition (p1 : ordered_partition, p2 : ordered_partition) (x : Perm.t) : bool =
    let
      fun go ([], []) = true
        | go (c1 :: r1, c2 :: r2) =
            let val img = ListSort.sort Int.compare (List.map (fn p => Perm.apply (x, p)) c1) in
              img = c2 andalso go (r1, r2)
            end
        | go _ = false
    in
      go (p1, p2)
    end

  fun partitionStabilizer (bdg : budget) (g : perm_group, part : ordered_partition) : perm_group =
    let
      val n = PermGroup.degree g
      val cleanPart = validateOrderedPartition ("PermBacktrack.partitionStabilizer", n, part)
      val pi = buildPartState (n, cleanPart)
      val baseOrd = orderedBaseFromPart cleanPart
    in
      backtrackSubgroup bdg "PermBacktrack.partitionStabilizer"
        (g, baseOrd, pi, PermGroup.trivial n, noRefiner, preservesPartition cleanPart)
    end

  fun setStabilizer (bdg : budget) (g : perm_group, pts : int list) : perm_group =
    let
      val n = PermGroup.degree g
      val s = validateSet ("PermBacktrack.setStabilizer", n, pts)
    in
      if List.null s orelse List.length s = n then g
      else partitionStabilizer bdg (g, setToPartition (n, s))
    end

  fun partitionTransporter (bdg : budget) (g : perm_group, p1 : ordered_partition, p2 : ordered_partition)
      : Perm.t option =
    let
      val n = PermGroup.degree g
      val cp1 = validateOrderedPartition ("PermBacktrack.partitionTransporter", n, p1)
      val cp2 = validateOrderedPartition ("PermBacktrack.partitionTransporter", n, p2)
    in
      if List.length cp1 <> List.length cp2 then NONE
      else if not (ListPair.all (fn (c1, c2) => List.length c1 = List.length c2) (cp1, cp2)) then NONE
      else
        let
          val pi = buildPartState (n, cp1)
          val lam = buildPartState (n, cp2)
          val baseOrd = orderedBaseFromPart cp1
        in
          backtrackTransporter bdg "PermBacktrack.partitionTransporter"
            (g, baseOrd, pi, lam, noRefiner, mapsPartition (cp1, cp2))
        end
    end

  fun setTransporter (bdg : budget) (g : perm_group, s1 : int list, s2 : int list) : Perm.t option =
    let
      val n = PermGroup.degree g
      val cs1 = validateSet ("PermBacktrack.setTransporter", n, s1)
      val cs2 = validateSet ("PermBacktrack.setTransporter", n, s2)
    in
      if List.length cs1 <> List.length cs2 then NONE
      else if List.null cs1 orelse List.length cs1 = n then SOME (Perm.identity n)
      else partitionTransporter bdg (g, setToPartition (n, cs1), setToPartition (n, cs2))
    end

  (* ---- Centralizers and Conjugacy of Elements (Cycle-Graph Refiner) ---- *)

  fun cycleLengthPartition (n : int, x : Perm.t) : (int * int list) list =
    let
      val cycs = Perm.cycles x
      val pairs =
        List.foldl
          (fn (c, acc) =>
            let val len = List.length c in
              List.foldl (fn (pt, a2) => (len, pt) :: a2) acc c
            end)
          []
          cycs
      val sorted =
        ListSort.sort
          (fn ((l1, p1), (l2, p2)) =>
            case Int.compare (l1, l2) of
              EQUAL => Int.compare (p1, p2)
            | c => c)
          pairs
      fun group ([], curL, pts, acc) = List.rev ((curL, List.rev pts) :: acc)
        | group ((l, p) :: rest, curL, pts, acc) =
            if l = curL then group (rest, curL, p :: pts, acc)
            else group (rest, l, [p], (curL, List.rev pts) :: acc)
    in
      case sorted of
        [] => []
      | (l0, p0) :: rest => group (rest, l0, [p0], [])
    end

  (* Base ordering for centralizer/conjugacy of `a`: one point from each nontrivial cycle, longest first! *)
  fun cycleBaseOrder (a : Perm.t) : int list =
    let
      val nonTriv = List.filter (fn c => List.length c > 1) (Perm.cycles a)
      val cycs =
        ListSort.sort
          (fn (c1, c2) => Int.compare (List.length c2, List.length c1))
          nonTriv
    in
      List.map List.hd cycs
    end

  (* Weisfeiler-Leman / Leon cycle-successor refiner for `c^-1 * a * c = b` (`(p^a)^c = (p^c)^b`). *)
  fun makePermConjugacyRefiner (n : int, a : Perm.t, b : Perm.t) : refiner =
    let
      val aInv = Perm.inv a
      val bInv = Perm.inv b
      fun fixpoint (pi : part_state, lam : part_state) : (part_state * part_state) option =
        let
          val m0 = Vector.length (#cells pi)
          val cPi = #cellOf pi
          val cLam = #cellOf lam
        in
          case refineByKeys
                 (n, pi, lam,
                  fn p => Vector.sub (cPi, Perm.apply (a, p) - 1),
                  fn q => Vector.sub (cLam, Perm.apply (b, q) - 1)) of
            NONE => NONE
          | SOME (pi1, lam1) =>
              let
                val cPi1 = #cellOf pi1
                val cLam1 = #cellOf lam1
              in
                case refineByKeys
                       (n, pi1, lam1,
                        fn p => Vector.sub (cPi1, Perm.apply (aInv, p) - 1),
                        fn q => Vector.sub (cLam1, Perm.apply (bInv, q) - 1)) of
                  NONE => NONE
                | SOME (pi2, lam2) =>
                    if Vector.length (#cells pi2) > m0 then fixpoint (pi2, lam2)
                    else SOME (pi2, lam2)
              end
        end
    in
      fn (_, pi, lam, _) => fixpoint (pi, lam)
    end

  fun centralizerElem (bdg : budget) (g : perm_group, x : Perm.t) : perm_group =
    let
      val n = PermGroup.degree g
    in
      if Perm.degree x <> n then
        MathError.raiseError (MathError.DimensionMismatch, "PermBacktrack.centralizerElem", "degree mismatch")
      else if Perm.isIdentity x then g
      else
        let
          val cycBuckets = cycleLengthPartition (n, x)
          val initCells = List.map #2 cycBuckets
          val pi = buildPartState (n, initCells)
          val seed =
            if PermGroup.member (g, x) then PermGroup.fromGens bdg (n, [x])
            else PermGroup.trivial n
          val refiner = makePermConjugacyRefiner (n, x, x)
          val baseOrd = cycleBaseOrder x
        in
          backtrackSubgroup bdg "PermBacktrack.centralizerElem"
            (g, baseOrd, pi, seed, refiner, fn c => Perm.conjugate (x, c) = x)
        end
    end

  fun centralizerSubgroup (bdg : budget) (g : perm_group, h : perm_group) : perm_group =
    if PermGroup.degree g <> PermGroup.degree h then
      MathError.raiseError (MathError.DimensionMismatch, "PermBacktrack.centralizerSubgroup", "degree mismatch")
    else
      List.foldl (fn (x, cur) => centralizerElem bdg (cur, x)) g (PermGroup.generators h)

  fun center (bdg : budget) (g : perm_group) : perm_group =
    if PermGroup.isAbelian g then g
    else centralizerSubgroup bdg (g, g)

  fun conjugatingElement (bdg : budget) (g : perm_group, x : Perm.t, y : Perm.t) : Perm.t option =
    let val n = PermGroup.degree g in
      if Perm.degree x <> n orelse Perm.degree y <> n then
        MathError.raiseError (MathError.DimensionMismatch, "PermBacktrack.conjugatingElement", "degree mismatch")
      else if x = y then SOME (Perm.identity n)
      else
        let
          val bX = cycleLengthPartition (n, x)
          val bY = cycleLengthPartition (n, y)
          val shapesMatch =
            List.length bX = List.length bY andalso
            ListPair.all (fn ((l1, ps1), (l2, ps2)) => l1 = l2 andalso List.length ps1 = List.length ps2) (bX, bY)
        in
          if not shapesMatch then NONE
          else
            let
              val pi = buildPartState (n, List.map #2 bX)
              val lam = buildPartState (n, List.map #2 bY)
              val refiner = makePermConjugacyRefiner (n, x, y)
              val baseOrd = cycleBaseOrder x
            in
              backtrackTransporter bdg "PermBacktrack.conjugatingElement"
                (g, baseOrd, pi, lam, refiner, fn c => Perm.conjugate (x, c) = y)
            end
        end
    end

  fun isConjugate (bdg : budget) (g : perm_group, x : Perm.t, y : Perm.t) : bool =
    Option.isSome (conjugatingElement bdg (g, x, y))

  (* ---- Normalizer and Subgroup Conjugacy (Orbit-Matching Refiner) ---- *)

  fun orbitSizePartition (h : perm_group) : (int * int list) list * int vector =
    let
      val n = PermGroup.degree h
      val orbs = PermGroup.orbits h
      val orbIdArr = Array.array (n, 0)
      val sizePairs =
        let
          fun go (_, [], acc) = acc
            | go (oid, orb :: rest, acc) =
                let val sz = List.length orb in
                  List.app (fn pt => Array.update (orbIdArr, pt - 1, oid)) orb;
                  go (oid + 1, rest, List.foldl (fn (p, a) => (sz, p) :: a) acc orb)
                end
        in
          go (0, orbs, [])
        end
      val sorted =
        ListSort.sort
          (fn ((s1, p1), (s2, p2)) =>
            case Int.compare (s1, s2) of
              EQUAL => Int.compare (p1, p2)
            | c => c)
          sizePairs
      fun group ([], curS, pts, acc) = List.rev ((curS, List.rev pts) :: acc)
        | group ((s, p) :: rest, curS, pts, acc) =
            if s = curS then group (rest, curS, p :: pts, acc)
            else group (rest, s, [p], (curS, List.rev pts) :: acc)
      val buckets =
        case sorted of
          [] => []
        | (s0, p0) :: rest => group (rest, s0, [p0], [])
    in
      (buckets, Array.vector orbIdArr)
    end

  (* Whenever singleton {p} maps to {q}, the entire H1-orbit of p must map to the H2-orbit of q. *)
  fun makeSubgroupOrbitRefiner (n : int, orbId1 : int vector, orbId2 : int vector) : refiner =
    fn (_, pi, lam, _) =>
      let
        val cellsPi = #cells pi
        val cellsLam = #cells lam
        val m = Vector.length cellsPi
        fun loop (i, curPi, curLam) =
          if i >= m then SOME (curPi, curLam)
          else
            case (Vector.sub (cellsPi, i), Vector.sub (cellsLam, i)) of
              ([p], [q]) =>
                let
                  val o1 = Vector.sub (orbId1, p - 1)
                  val o2 = Vector.sub (orbId2, q - 1)
                in
                  case refineByKeys
                         (n, curPi, curLam,
                          fn x => if Vector.sub (orbId1, x - 1) = o1 then 0 else 1,
                          fn y => if Vector.sub (orbId2, y - 1) = o2 then 0 else 1) of
                    NONE => NONE
                  | SOME (p', l') => loop (i + 1, p', l')
                end
            | _ => loop (i + 1, curPi, curLam)
      in
        loop (0, pi, lam)
      end

  fun normalizer (bdg : budget) (g : perm_group, h : perm_group) : perm_group =
    let val n = PermGroup.degree g in
      if PermGroup.degree h <> n then
        MathError.raiseError (MathError.DimensionMismatch, "PermBacktrack.normalizer", "degree mismatch")
      else if PermGroup.isTrivial h orelse PermGroup.isNormal (h, g) then g
      else
        let
          val (buckets, orbIdH) = orbitSizePartition h
          val pi = buildPartState (n, List.map #2 buckets)
          val hGens = PermGroup.generators h
          val seed =
            if PermGroup.isSubgroup (h, g) then h
            else PermGroup.trivial n
          val refiner = makeSubgroupOrbitRefiner (n, orbIdH, orbIdH)
          val baseOrd = PermGroup.base h
          fun normPred c =
            List.all (fn x => PermGroup.member (h, Perm.conjugate (x, c))) hGens
        in
          backtrackSubgroup bdg "PermBacktrack.normalizer"
            (g, baseOrd, pi, seed, refiner, normPred)
        end
    end

  fun conjugatingSubgroup (bdg : budget) (g : perm_group, h1 : perm_group, h2 : perm_group) : Perm.t option =
    let val n = PermGroup.degree g in
      if PermGroup.degree h1 <> n orelse PermGroup.degree h2 <> n then
        MathError.raiseError (MathError.DimensionMismatch, "PermBacktrack.conjugatingSubgroup", "degree mismatch")
      else if PermGroup.order h1 <> PermGroup.order h2 then NONE
      else if PermGroup.equal (h1, h2) then SOME (Perm.identity n)
      else
        let
          val (b1, orbId1) = orbitSizePartition h1
          val (b2, orbId2) = orbitSizePartition h2
          val shapesMatch =
            List.length b1 = List.length b2 andalso
            ListPair.all (fn ((s1, ps1), (s2, ps2)) => s1 = s2 andalso List.length ps1 = List.length ps2) (b1, b2)
        in
          if not shapesMatch then NONE
          else
            let
              val pi = buildPartState (n, List.map #2 b1)
              val lam = buildPartState (n, List.map #2 b2)
              val h1Gens = PermGroup.generators h1
              val refiner = makeSubgroupOrbitRefiner (n, orbId1, orbId2)
              val baseOrd = PermGroup.base h1
              fun conjPred c =
                List.all (fn x => PermGroup.member (h2, Perm.conjugate (x, c))) h1Gens
            in
              backtrackTransporter bdg "PermBacktrack.conjugatingSubgroup"
                (g, baseOrd, pi, lam, refiner, conjPred)
            end
        end
    end

  fun isConjugateSubgroup (bdg : budget) (g : perm_group, h1 : perm_group, h2 : perm_group) : bool =
    Option.isSome (conjugatingSubgroup bdg (g, h1, h2))

  (* ---- Subgroup Intersection (Dual-BSGS Partition Backtrack) ---- *)

  fun intersection (bdg : budget) (g : perm_group, h : perm_group) : perm_group =
    let val n = PermGroup.degree g in
      if PermGroup.degree h <> n then
        MathError.raiseError (MathError.DimensionMismatch, "PermBacktrack.intersection", "degree mismatch")
      else if PermGroup.isSubgroup (g, h) then g
      else if PermGroup.isSubgroup (h, g) then h
      else if PermGroup.isTrivial g orelse PermGroup.isTrivial h then PermGroup.trivial n
      else
        let
          (* Run intersection with smaller group on the outer BSGS *)
          val (g1, g2) =
            if IntInf.<= (PermGroup.order g, PermGroup.order h) then (g, h) else (h, g)
          val ch1 = PermGroup.bsgs g1
          val base1 = Bsgs.base ch1
          val ch2 = Bsgs.changeBase bdg (PermGroup.bsgs g2, base1)
          val baseVec = Vector.fromList base1
          val k = Vector.length baseVec
          val orbIds1 = computeLevelOrbitIds (n, ch1)
          val orbIds2 = computeLevelOrbitIds (n, ch2)
          val idN = Perm.identity n
          val initPi = trivialPart n
          fun prefixPoints d = List.tabulate (d, fn i => Vector.sub (baseVec, i))

          fun fixPrefix (startLevel : int, pi : part_state, lam : part_state) =
            let
              fun go (i, p, l) =
                if i >= startLevel then SOME (p, l)
                else
                  let val bp = Vector.sub (baseVec, i) in
                    case assignPoint (n, p, l, bp, bp) of
                      NONE => NONE
                    | SOME (p', l') => go (i + 1, p', l')
                  end
            in
              go (0, pi, lam)
            end

          fun searchLevel (startLevel : int, known : perm_group, nodes : int) : perm_group * int =
            if startLevel < 0 then (known, nodes)
            else
              let
                val bpStart = Vector.sub (baseVec, startLevel)
                val pref = prefixPoints startLevel
                val orb1Start = Bsgs.basicOrbit (ch1, startLevel)
                val candidates =
                  List.filter
                    (fn gamma =>
                      gamma <> bpStart andalso
                      Option.isSome (Bsgs.cosetRep (ch2, startLevel, gamma)))
                    orb1Start
                fun findOne (d : int, cur1 : Perm.t, cur2 : Perm.t, pi : part_state, lam : part_state, nds : int)
                    : Perm.t option * int =
                  let
                    val nds' = nds + 1
                    val () = GroupBudget.checkBacktrackNodes (bdg, "PermBacktrack.intersection", nds')
                  in
                    if d >= k then
                      if PermGroup.member (g2, cur1) then (SOME cur1, nds')
                      else (NONE, nds')
                    else
                      case refineByLevelOrbits (n, Vector.sub (orbIds1, d), cur1, pi, lam) of
                        NONE => (NONE, nds')
                      | SOME (pi1, lam1) =>
                          (case refineByLevelOrbits (n, Vector.sub (orbIds2, d), cur2, pi1, lam1) of
                             NONE => (NONE, nds')
                           | SOME (pi2, lam2) =>
                               let
                                 val bp = Vector.sub (baseVec, d)
                                 val cIdx = Vector.sub (#cellOf pi2, bp - 1)
                                 val allowed = Vector.sub (#cells lam2, cIdx)
                                 val cur1Inv = Perm.inv cur1
                                 val cur2Inv = Perm.inv cur2
                                 fun tryPts ([], ns) = (NONE, ns)
                                   | tryPts (gam :: gs, ns) =
                                       let
                                         val w1 = Perm.apply (cur1Inv, gam)
                                         val w2 = Perm.apply (cur2Inv, gam)
                                       in
                                         case (Bsgs.cosetRep (ch1, d, w1), Bsgs.cosetRep (ch2, d, w2)) of
                                           (SOME u1, SOME u2) =>
                                             (case assignPoint (n, pi2, lam2, bp, gam) of
                                                NONE => tryPts (gs, ns)
                                              | SOME (pi3, lam3) =>
                                                  let
                                                    val (r, ns') =
                                                      findOne (d + 1, Perm.compose (u1, cur1), Perm.compose (u2, cur2), pi3, lam3, ns)
                                                  in
                                                    case r of
                                                      SOME hit => (SOME hit, ns')
                                                    | NONE => tryPts (gs, ns')
                                                  end)
                                         | _ => tryPts (gs, ns)
                                       end
                               in
                                 tryPts (allowed, nds')
                               end)
                  end
              in
                case fixPrefix (startLevel, initPi, initPi) of
                  NONE => searchLevel (startLevel - 1, known, nodes)
                | SOME (piPref, lamPref) =>
                    let
                      val failed = Array.array (n, false)
                      fun processCands ([], curKnown, curStab, nds) = (curKnown, nds)
                        | processCands (gamma :: rest, curKnown, curStab, nds) =
                            if Array.sub (failed, gamma - 1) then
                              processCands (rest, curKnown, curStab, nds)
                            else
                              let val inBpOrb = List.exists (fn p => p = gamma) (PermGroup.orbit (curStab, bpStart)) in
                                if inBpOrb then processCands (rest, curKnown, curStab, nds)
                                else
                                  case (Bsgs.cosetRep (ch1, startLevel, gamma), Bsgs.cosetRep (ch2, startLevel, gamma)) of
                                    (SOME u1, SOME u2) =>
                                      (case assignPoint (n, piPref, lamPref, bpStart, gamma) of
                                         NONE => processCands (rest, curKnown, curStab, nds)
                                       | SOME (pi1, lam1) =>
                                           let val (hitOpt, nds') = findOne (startLevel + 1, u1, u2, pi1, lam1, nds) in
                                             case hitOpt of
                                               SOME x =>
                                                 let
                                                   val k' = PermGroup.fromGens bdg (n, x :: PermGroup.generators curKnown)
                                                   val s' = PermGroup.fromGens bdg (n, x :: PermGroup.generators curStab)
                                                 in
                                                   processCands (rest, k', s', nds')
                                                 end
                                             | NONE =>
                                                 (List.app (fn p => Array.update (failed, p - 1, true)) (PermGroup.orbit (curStab, gamma));
                                                  processCands (rest, curKnown, curStab, nds'))
                                           end)
                                  | _ => processCands (rest, curKnown, curStab, nds)
                              end
                      val initStab = PermGroup.pointwiseStabilizer bdg (known, pref)
                      val (known', nodes') = processCands (candidates, known, initStab, nodes)
                    in
                      searchLevel (startLevel - 1, known', nodes')
                    end
              end
          val (res, _) = searchLevel (k - 1, PermGroup.trivial n, 0)
        in
          res
        end
    end

  (* ---- Double Coset Representatives ---- *)

  fun doubleCosetReps (bdg : budget) (g : perm_group, h : perm_group, k : perm_group) : Perm.t list =
    if not (PermGroup.isSubgroup (h, g)) orelse not (PermGroup.isSubgroup (k, g)) then
      MathError.raiseError
        (MathError.Domain, "PermBacktrack.doubleCosetReps",
         "both subgroups must be contained in the parent group")
    else
      let
        val idxH = PermGroup.index (g, h)
        val idxK = PermGroup.index (g, k)
        fun repsViaRightCosets (subLeft : perm_group, subRight : perm_group, invertReps : bool) : Perm.t list =
          let
            val {hom, transversals, ...} = PermGroup.actionOnCosets bdg (g, subLeft)
            val numCos = Vector.length transversals
            val rightImgs =
              List.map (fn s => MathMap.applyHom (hom, s)) (PermGroup.generators subRight)
            val kAction = PermGroup.fromGens bdg (numCos, rightImgs)
            val cosOrbs = PermGroup.orbits kAction
            val rawReps =
              List.map (fn orb => Vector.sub (transversals, List.hd orb - 1)) cosOrbs
          in
            if invertReps then List.map Perm.inv rawReps else rawReps
          end
      in
        if IntInf.<= (idxH, idxK) then
          repsViaRightCosets (h, k, false)
        else
          repsViaRightCosets (k, h, true)
      end

  (* ---- Kantor / Butler-Cannon Sylow `p`-Subgroup ---- *)

  fun pPart (ord : IntInf.int, p : IntInf.int) : IntInf.int * int =
    let
      fun go (cur, pw, e) =
        let val (q, r) = IntInf.quotRem (cur, p) in
          if r = zeroI then go (q, IntInf.* (pw, p), e + 1)
          else (pw, e)
        end
    in
      go (ord, oneI, 0)
    end

  fun liftSubgroup (bdg : budget) (g : perm_group, hom : (Perm.t, Perm.t) MathMap.hom,
                                   kernel : perm_group, imgSub : perm_group) : perm_group =
    let
      val preGens =
        List.map
          (fn y =>
            case MathMap.preimageHom (hom, y) of
              SOME x => x
            | NONE =>
                MathError.raiseError
                  (MathError.Domain, "PermBacktrack.sylowSubgroup",
                   "failed to lift generator through quotient homomorphism"))
          (PermGroup.generators imgSub)
    in
      PermGroup.fromGens bdg (PermGroup.degree g, PermGroup.generators kernel @ preGens)
    end

  fun findElementOfPrimeOrder (bdg : budget) (g : perm_group, p : IntInf.int) : Perm.t =
    let
      fun tryList [] = NONE
        | tryList (x :: xs) =
            let val ox = Perm.order x in
              if IntInf.rem (ox, p) = zeroI then
                SOME (Perm.pow (x, IntInf.quot (ox, p)))
              else tryList xs
            end
    in
      case tryList (PermGroup.generators g @ PermGroup.strongGens g) of
        SOME z => z
      | NONE =>
          let
            val maxDraws = Int.min (20000, #maxIters (#math bdg))
            fun randSearch (0, _) = NONE
              | randSearch (k, rng) =
                  let
                    val (x, rng') = PermGroup.random (g, rng)
                    val ox = Perm.order x
                  in
                    if IntInf.rem (ox, p) = zeroI then
                      SOME (Perm.pow (x, IntInf.quot (ox, p)))
                    else randSearch (k - 1, rng')
                  end
          in
            case randSearch (maxDraws, Random.fromSeed 0wxD1B54A32D192ED03) of
              SOME z => z
            | NONE =>
                (* Deterministic fallback for small groups *)
                (case tryList (PermGroup.elements bdg g) of
                   SOME z => z
                 | NONE =>
                     MathError.raiseError
                       (MathError.Domain, "PermBacktrack.sylowSubgroup",
                        "failed to locate element of prime order " ^ IntInf.toString p))
          end
    end

  fun sylowSubgroup (bdg : budget) (g : perm_group, p : IntInf.int) : perm_group =
    if not (Prime.isPrime p) then
      MathError.raiseError
        (MathError.NotPrime, "PermBacktrack.sylowSubgroup",
         "argument " ^ IntInf.toString p ^ " is not prime")
    else
      let
        fun solvePrimitiveOrAscend (cur : perm_group, n : int, ord : IntInf.int, pa : IntInf.int, a : int) : perm_group =
          if IntInf.rem (IntInf.fromInt n, p) <> zeroI then
            (* p does not divide degree: point stabilizer preserves full p-part! *)
            solve (PermGroup.stabilizer bdg (cur, 1))
          else
            (* p divides degree: Kantor / Butler-Cannon centralizer-normalizer ascent *)
            let val z = findElementOfPrimeOrder bdg (cur, p) in
              if a = 1 then
                PermGroup.fromGens bdg (n, [z])
              else
                let
                  val c = centralizerElem bdg (cur, z)
                  val cOrd = PermGroup.order c
                in
                  if cOrd = ord then
                    (* z is central in cur: quotient by <z> and lift *)
                    let
                      val zSub = PermGroup.fromGens bdg (n, [z])
                      val {quot, hom = qHom} = PermGroup.quotient bdg (cur, zSub)
                      val pQuot = solve quot
                    in
                      liftSubgroup bdg (cur, qHom, zSub, pQuot)
                    end
                  else if IntInf.rem (cOrd, pa) = zeroI then
                    (* C_cur(z) already contains a full Sylow p-subgroup! *)
                    solve c
                  else
                    (* Ascend via normalizer tower using the Normalizer Condition *)
                    let
                      val q0 = solve c
                      fun ascend (q : perm_group) : perm_group =
                        if PermGroup.order q = pa then q
                        else
                          let val normQ = normalizer bdg (cur, q) in
                            if IntInf.< (PermGroup.order normQ, ord) then
                              ascend (solve normQ)
                            else
                              let
                                val {quot, hom = qHom} = PermGroup.quotient bdg (cur, q)
                                val pQuot = solve quot
                              in
                                liftSubgroup bdg (cur, qHom, q, pQuot)
                              end
                          end
                    in
                      ascend q0
                    end
                end
            end

        and solve (cur : perm_group) : perm_group =
          let
            val n = PermGroup.degree cur
            val ord = PermGroup.order cur
            val (pa, a) = pPart (ord, p)
          in
            if a = 0 then PermGroup.trivial n
            else if pa = ord then cur
            else
              let val orbs = PermGroup.orbits cur in
                if List.length orbs > 1 then
                  (* 1. Intransitive reduction: pick an orbit whose image is NOT a p-group *)
                  let
                    fun findNonPOrbit [] = NONE
                      | findNonPOrbit (orb :: rest) =
                          if List.length orb <= 1 then findNonPOrbit rest
                          else
                            let
                              val actRes = PermGroup.actionOnOrbit bdg (cur, orb)
                              val imgOrd = PermGroup.order (#image actRes)
                              val (imgPa, _) = pPart (imgOrd, p)
                            in
                              if imgPa <> imgOrd then SOME actRes
                              else findNonPOrbit rest
                            end
                  in
                    case findNonPOrbit orbs of
                      SOME {image, hom, kernel} =>
                        let
                          val pBar = solve image
                          val lifted = liftSubgroup bdg (cur, hom, kernel, pBar)
                        in
                          solve lifted
                        end
                    | NONE => cur
                  end
                else
                  (* Transitive: check primitivity *)
                  case PermGroup.minimalBlocks cur of
                    bs :: _ =>
                      (* 2. Imprimitive reduction via minimal block system *)
                      let
                        val {image = gBar, hom, kernel = kern} = PermGroup.actionOnBlocks bdg (cur, bs)
                        val barOrd = PermGroup.order gBar
                        val (barPa, _) = pPart (barOrd, p)
                      in
                        if barPa <> barOrd then
                          let
                            val pBar = solve gBar
                            val lifted = liftSubgroup bdg (cur, hom, kern, pBar)
                          in
                            solve lifted
                          end
                        else
                          (* Quotient G/K is a p-group; apply Frattini argument to Sylow_p(K) *)
                          let val qSub = solve kern in
                            if PermGroup.isTrivial qSub then
                              (* K is a normal p'-subgroup (Schur-Zassenhaus): solve via point stab / ascent *)
                              solvePrimitiveOrAscend (cur, n, ord, pa, a)
                            else
                              let val normQ = normalizer bdg (cur, qSub) in
                                if IntInf.< (PermGroup.order normQ, ord) then
                                  solve normQ
                                else
                                  let
                                    val {quot, hom = qHom} = PermGroup.quotient bdg (cur, qSub)
                                    val pQuot = solve quot
                                  in
                                    liftSubgroup bdg (cur, qHom, qSub, pQuot)
                                  end
                              end
                          end
                      end
                  | [] =>
                      (* 3. Primitive reduction *)
                      solvePrimitiveOrAscend (cur, n, ord, pa, a)
              end
          end
      in
        solve g
      end
end
