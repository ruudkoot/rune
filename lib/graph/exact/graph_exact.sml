(* Budget-guarded exact branch-and-bound and ILP/FD combinatorial solvers for
   maximum clique, chromatic coloring, traveling salesman, and minimum FAS.

   Implements: GRAPH_EXACT *)
structure GraphExact :> GRAPH_EXACT =
struct
  type node_id = GraphCsr.node_id
  type edge_id = GraphCsr.edge_id

  type clique_result = {
    size : int,
    nodes : node_id list
  }

  type coloring_result = {
    numColors : int,
    colors : int vector
  }

  type tsp_result = {
    tour : node_id list,
    edges : edge_id list,
    cost : real
  }

  type fas_result = {
    order : node_id list,
    removedEdges : edge_id list,
    removedWeight : real
  }

  (* ---- Shared simple undirected active subgraph helper ---- *)

  type simple_undir = {
    origN : int,
    k : int,
    denseToOrig : node_id vector,
    origToDense : int vector,
    adjSets : IntSet.set vector,
    adjLists : int list vector,
    deg : int vector,
    edgePairs : (int * int) list
  }

  fun extractSimpleUndir (vw : GraphCsr.view) : simple_undir =
    let
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw
      val origToDenseArr = Array.array (n, ~1)
      val denseDyn = DynArray.new (Int.max (4, n), 0)
      fun scanN u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, u) then
             (Array.update (origToDenseArr, u, DynArray.length denseDyn);
              DynArray.push (denseDyn, u))
           else ();
           scanN (u + 1))
      val () = scanN 0
      val k = DynArray.length denseDyn
      val denseToOrig = DynArray.toVector denseDyn
      val origToDense = Array.vector origToDenseArr

      val adjArr = Array.array (k, IntSet.empty)
      val pairs = ref []
      fun scanE e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val (ou, ov) = GraphCsr.viewEdgeEndpoints (vw, e)
               val u = Array.sub (origToDenseArr, ou)
               val v = Array.sub (origToDenseArr, ov)
             in
               if u <> v andalso not (IntSet.member (Array.sub (adjArr, u), v)) then
                 (Array.update (adjArr, u, IntSet.add (Array.sub (adjArr, u), v));
                  Array.update (adjArr, v, IntSet.add (Array.sub (adjArr, v), u));
                  pairs := (if u < v then (u, v) else (v, u)) :: !pairs)
               else ()
             end
           else ();
           scanE (e + 1))
      val () = scanE 0
      val adjSets = Array.vector adjArr
      val adjLists = Vector.tabulate (k, fn u => IntSet.toList (Vector.sub (adjSets, u)))
      val deg = Vector.tabulate (k, fn u => IntSet.size (Vector.sub (adjSets, u)))
    in
      {
        origN = n,
        k = k,
        denseToOrig = denseToOrig,
        origToDense = origToDense,
        adjSets = adjSets,
        adjLists = adjLists,
        deg = deg,
        edgePairs = List.rev (!pairs)
      }
    end

  fun greedyCliqueFrom (adjSets : IntSet.set vector, adjLists : int list vector, deg : int vector, startU : int) : int list =
    let
      fun loop (cands, acc) =
        case cands of
          [] => List.rev acc
        | _ =>
            let
              (* Pick candidate with highest degree inside cands *)
              val candSet = IntSet.fromList cands
              val (bestV, _) =
                List.foldl (fn (v, (bv, bd)) =>
                  let
                    val d = IntSet.size (IntSet.intersection (Vector.sub (adjSets, v), candSet))
                    val dv = Vector.sub (deg, v)
                  in
                    if bv < 0 orelse d > bd orelse (d = bd andalso dv > Vector.sub (deg, bv)) then
                      (v, d)
                    else (bv, bd)
                  end) (~1, ~1) cands
              val nextCands = List.filter (fn w => IntSet.member (Vector.sub (adjSets, bestV), w)) cands
            in
              loop (nextCands, bestV :: acc)
            end
    in
      loop (Vector.sub (adjLists, startU), [startU])
    end

  fun findBestGreedyCliqueRaw (k : int, adjSets : IntSet.set vector, adjLists : int list vector, deg : int vector) : int list =
    if k = 0 then []
    else
      let
        val order = ListSort.sort (fn (a, b) => Int.compare (Vector.sub (deg, b), Vector.sub (deg, a)))
          (List.tabulate (k, fn i => i))
        val tries = Int.min (k, 8)
        fun go (_, [], best) = best
          | go (0, _, best) = best
          | go (rem, u :: us, best) =
              let val q = greedyCliqueFrom (adjSets, adjLists, deg, u)
              in
                if length q > length best then go (rem - 1, us, q)
                else go (rem - 1, us, best)
              end
      in
        go (tries, order, [])
      end

  fun findBestGreedyClique (g : simple_undir) : int list =
    findBestGreedyCliqueRaw (#k g, #adjSets g, #adjLists g, #deg g)

  (* ---- 1. Exact Maximum Clique (Tomita MCQ/MCS Branch-and-Bound) ---- *)

  datatype clique_frame =
      CliqueFrame of {
        revColored : (int * int) list,
        remCands : IntSet.set,
        current : int list,
        curLen : int
      }

  fun maxClique (lim : GraphLimits.limits) (vw : GraphCsr.view) : clique_result =
    let
      val () = GraphLimits.validate lim
      val eb = #exactBudget lim
      val maxNodes = #maxNodes eb
      val maxSteps = #maxSteps eb
      val g = extractSimpleUndir vw
      val k = #k g
    in
      if k = 0 then {size = 0, nodes = []}
      else
        let
          val adjSets = #adjSets g
          val deg = #deg g
          val initClique = findBestGreedyClique g
          val bestSize = ref (length initClique)
          val bestNodes = ref initClique

          (* Order vertices in descending degree and record inverse rank *)
          val initOrder =
            ListSort.sort (fn (a, b) => Int.compare (Vector.sub (deg, b), Vector.sub (deg, a)))
              (List.tabulate (k, fn i => i))
          val rankArr = Array.array (k, 0)
          val () =
            let
              fun fill ([], _) = ()
                | fill (v :: vs, i) = (Array.update (rankArr, v, i); fill (vs, i + 1))
            in fill (initOrder, 0) end
          val rank = Array.vector rankArr

          (* Tomita NUMBER-SORT greedy coloring of candidate list P *)
          fun colorSort (pList : int list) : (int * int) list =
            let
              val colorSets : IntSet.set DynArray.t = DynArray.new (16, IntSet.empty)
              val buckets : int list DynArray.t = DynArray.new (16, [])
              val () = List.app (fn v =>
                let
                  val nV = Vector.sub (adjSets, v)
                  val numC = DynArray.length colorSets
                  fun findC c =
                    if c >= numC then
                      (DynArray.push (colorSets, IntSet.singleton v);
                       DynArray.push (buckets, [v]))
                    else if IntSet.disjoint (DynArray.sub (colorSets, c), nV) then
                      (DynArray.update (colorSets, c, IntSet.add (DynArray.sub (colorSets, c), v));
                       DynArray.update (buckets, c, v :: DynArray.sub (buckets, c)))
                    else findC (c + 1)
                in
                  findC 0
                end) pList
              val numC = DynArray.length buckets
              (* Return reversed list (highest color first) so we pop largest color first *)
              fun collect (c, acc) =
                if c >= numC then acc
                else
                  let
                    val vs = List.rev (DynArray.sub (buckets, c))
                    val acc' = List.foldl (fn (v, a) => (v, c + 1) :: a) acc vs
                  in
                    collect (c + 1, acc')
                  end
            in
              collect (0, [])
            end

          val nodesVisited = ref 0
          val steps = ref 0

          fun tickStep () =
            (steps := !steps + 1;
             if !steps > maxSteps then
               GraphError.fail (GraphError.BudgetExceeded,
                 "maxClique exceeded maxSteps " ^ Int.toString maxSteps)
             else ())

          fun tickNode () =
            (nodesVisited := !nodesVisited + 1;
             if !nodesVisited > maxNodes then
               GraphError.fail (GraphError.BudgetExceeded,
                 "maxClique exceeded maxNodes " ^ Int.toString maxNodes)
             else ())

          val rootColored = colorSort initOrder
          val rootCands = IntSet.fromList initOrder

          fun search [] = ()
            | search (CliqueFrame {revColored, remCands, current, curLen} :: rest) =
                case revColored of
                  [] => search rest
                | (v, colBound) :: more =>
                    let
                      val () = tickStep ()
                    in
                      if curLen + colBound <= !bestSize then
                        (* Prune remaining candidates in this frame *)
                        search rest
                      else
                        let
                          val () = tickNode ()
                          val rem' = IntSet.remove (remCands, v)
                          val nextCurrent = v :: current
                          val nextCurLen = curLen + 1
                          val nextSet = IntSet.intersection (rem', Vector.sub (adjSets, v))
                          val parentFrame = CliqueFrame {
                            revColored = more,
                            remCands = rem',
                            current = current,
                            curLen = curLen
                          }
                        in
                          if IntSet.isEmpty nextSet then
                            (if nextCurLen > !bestSize then
                               (bestSize := nextCurLen;
                                bestNodes := nextCurrent)
                             else ();
                             search (parentFrame :: rest))
                          else if nextCurLen + IntSet.size nextSet <= !bestSize then
                            search (parentFrame :: rest)
                          else
                            let
                              (* Preserve descending-degree order for child coloring without O(k) scan on small sets *)
                              val nextList =
                                if IntSet.size nextSet * 4 < k then
                                  ListSort.sort
                                    (fn (a, b) => Int.compare (Vector.sub (rank, a), Vector.sub (rank, b)))
                                    (IntSet.toList nextSet)
                                else
                                  List.filter (fn w => IntSet.member (nextSet, w)) initOrder
                              val childColored = colorSort nextList
                              val childFrame = CliqueFrame {
                                revColored = childColored,
                                remCands = nextSet,
                                current = nextCurrent,
                                curLen = nextCurLen
                              }
                            in
                              search (childFrame :: parentFrame :: rest)
                            end
                        end
                    end

          val () =
            if !bestSize < k then
              search [CliqueFrame {revColored = rootColored, remCands = rootCands, current = [], curLen = 0}]
            else ()

          val origNodes =
            ListSort.sort Int.compare
              (List.map (fn u => Vector.sub (#denseToOrig g, u)) (!bestNodes))
        in
          {size = !bestSize, nodes = origNodes}
        end
    end

  (* ---- 2. Exact Chromatic Coloring (Component Decomposition + DSATUR B&B + FdSolver) ---- *)

  fun dsaturLocal (compK : int, adjLists : int list vector, deg : int vector) : int * int vector =
    let
      val colors = Array.array (compK, ~1)
      val satSets = Array.array (compK, IntSet.empty)
      val sat = Array.array (compK, 0)
      val uncolDeg = Array.tabulate (compK, fn u => Vector.sub (deg, u))
      fun cmpItem ((s1, d1, u1), (s2, d2, u2)) =
        case Int.compare (s2, s1) of
          EQUAL =>
            (case Int.compare (d2, d1) of
               EQUAL => Int.compare (u1, u2)
             | o2 => o2)
        | o1 => o1
      val pq = PriorityQueue.new cmpItem
      fun seed u =
        if u >= compK then ()
        else (PriorityQueue.push (pq, (0, Array.sub (uncolDeg, u), u)); seed (u + 1))
      val () = seed 0
      val maxColor = ref ~1

      fun findFree (usedSet, c) =
        if IntSet.member (usedSet, c) then findFree (usedSet, c + 1)
        else c

      fun loop () =
        case PriorityQueue.pop pq of
          NONE => ()
        | SOME (sVal, dVal, u) =>
            if Array.sub (colors, u) >= 0
               orelse sVal <> Array.sub (sat, u)
               orelse dVal <> Array.sub (uncolDeg, u)
            then
              loop ()
            else
              let
                val chosen = findFree (Array.sub (satSets, u), 0)
                val () = Array.update (colors, u, chosen)
                val () = if chosen > !maxColor then maxColor := chosen else ()
                val () =
                  List.app (fn v =>
                    if Array.sub (colors, v) < 0 then
                      let
                        val nd = Array.sub (uncolDeg, v) - 1
                        val () = Array.update (uncolDeg, v, nd)
                        val ns = Array.sub (satSets, v)
                      in
                        if not (IntSet.member (ns, chosen)) then
                          let
                            val ns' = IntSet.add (ns, chosen)
                            val newSat = IntSet.size ns'
                          in
                            Array.update (satSets, v, ns');
                            Array.update (sat, v, newSat);
                            PriorityQueue.push (pq, (newSat, nd, v))
                          end
                        else
                          PriorityQueue.push (pq, (Array.sub (sat, v), nd, v))
                      end
                    else ()) (Vector.sub (adjLists, u))
              in
                loop ()
              end
      val () = loop ()
    in
      (!maxColor + 1, Array.vector colors)
    end

  fun exactColoring (lim : GraphLimits.limits) (vw : GraphCsr.view) : coloring_result =
    let
      val () = GraphLimits.validate lim
      val eb = #exactBudget lim
      val maxNodes = #maxNodes eb
      val maxSteps = #maxSteps eb
      val g = extractSimpleUndir vw
      val n = #origN g
      val k = #k g
    in
      if k = 0 then
        {numColors = 0, colors = Vector.tabulate (n, fn _ => ~1)}
      else if null (#edgePairs g) then
        {numColors = 1, colors = Vector.tabulate (n, fn u => if Vector.sub (#origToDense g, u) >= 0 then 0 else ~1)}
      else
        let
          val gAdjLists = #adjLists g
          val finalDenseCols = Array.array (k, 0)
          val globalChi = ref 1

          (* Decompose into connected components *)
          val visited = Array.array (k, false)
          val localIdx = Array.array (k, ~1)
          type comp_info = {
            nodes : int vector,
            compK : int,
            adjSets : IntSet.set vector,
            adjLists : int list vector,
            deg : int vector,
            edgePairs : (int * int) list,
            edgeCount : int,
            clique : int list,
            lb : int
          }
          val multiComps = ref ([] : comp_info list)

          fun bfsComp startU =
            let
              val compDyn = DynArray.new (8, 0)
              val () = Array.update (visited, startU, true)
              val q = ref (Queue.enqueue (Queue.empty, startU))
              fun go () =
                case Queue.dequeue (!q) of
                  NONE => ()
                | SOME (u, qRest) =>
                    (q := qRest;
                     DynArray.push (compDyn, u);
                     List.app (fn v =>
                       if not (Array.sub (visited, v)) then
                         (Array.update (visited, v, true);
                          q := Queue.enqueue (!q, v))
                       else ()) (Vector.sub (gAdjLists, u));
                     go ())
              val () = go ()
              val ck = DynArray.length compDyn
            in
              if ck <= 1 then
                Array.update (finalDenseCols, startU, 0)
              else
                let
                  val nodesVec = DynArray.toVector compDyn
                  val () = Vector.appi (fn (i, u) => Array.update (localIdx, u, i)) nodesVec
                  val cAdjSets = Array.array (ck, IntSet.empty)
                  val cPairs = ref []
                  val cEdgeCnt = ref 0
                  val () = Vector.appi (fn (li, u) =>
                    List.app (fn v =>
                      let val lv = Array.sub (localIdx, v)
                      in
                        Array.update (cAdjSets, li, IntSet.add (Array.sub (cAdjSets, li), lv));
                        if li < lv then
                          (cPairs := (li, lv) :: !cPairs;
                           cEdgeCnt := !cEdgeCnt + 1)
                        else ()
                      end) (Vector.sub (gAdjLists, u))) nodesVec
                  val () = Vector.app (fn u => Array.update (localIdx, u, ~1)) nodesVec
                  val adjSetsV = Array.vector cAdjSets
                  val adjListsV = Vector.tabulate (ck, fn i => IntSet.toList (Vector.sub (adjSetsV, i)))
                  val degV = Vector.tabulate (ck, fn i => IntSet.size (Vector.sub (adjSetsV, i)))
                  val clq = findBestGreedyCliqueRaw (ck, adjSetsV, adjListsV, degV)
                in
                  multiComps := {
                    nodes = nodesVec,
                    compK = ck,
                    adjSets = adjSetsV,
                    adjLists = adjListsV,
                    deg = degV,
                    edgePairs = List.rev (!cPairs),
                    edgeCount = !cEdgeCnt,
                    clique = clq,
                    lb = length clq
                  } :: !multiComps
                end
            end

          fun scanComps u =
            if u >= k then ()
            else
              (if not (Array.sub (visited, u)) then bfsComp u else ();
               scanComps (u + 1))
          val () = scanComps 0

          (* Solve components with largest lower bound first so globalChi rises quickly *)
          val sortedComps =
            ListSort.sort (fn (a : comp_info, b : comp_info) =>
              case Int.compare (#lb b, #lb a) of
                EQUAL => Int.compare (#compK b, #compK a)
              | ord => ord) (!multiComps)

          val nodesVisited = ref 0
          val steps = ref 0

          fun tickStep () =
            (steps := !steps + 1;
             if !steps > maxSteps then
               GraphError.fail (GraphError.BudgetExceeded,
                 "exactColoring exceeded maxSteps " ^ Int.toString maxSteps)
             else ())

          fun tickNode () =
            (nodesVisited := !nodesVisited + 1;
             if !nodesVisited > maxNodes then
               GraphError.fail (GraphError.BudgetExceeded,
                 "exactColoring exceeded maxNodes " ^ Int.toString maxNodes)
             else ())

          fun writeCompCols (nodesVec : int vector, localCols : int vector) =
            Vector.appi (fn (li, denseU) =>
              Array.update (finalDenseCols, denseU, Vector.sub (localCols, li))) nodesVec

          datatype col_frame =
              ColFrame of {
                u : int,
                cands : int list,
                maxUsedBefore : int,
                assigned : bool
              }

          fun solveComponent (comp : comp_info) : unit =
            let
              val compK = #compK comp
              val adjLists = #adjLists comp
              val deg = #deg comp
              val clique = #clique comp
              val lb = #lb comp
              val (ub0, initCols) = dsaturLocal (compK, adjLists, deg)
            in
              if ub0 <= !globalChi then
                writeCompCols (#nodes comp, initCols)
              else
                let
                  val targetLb = Int.max (lb, !globalChi)
                in
                  if targetLb >= ub0 then
                    (globalChi := ub0;
                     writeCompCols (#nodes comp, initCols))
                  else
                    let
                      val remSteps = Int.max (0, maxSteps - !steps)
                      val remNodes = Int.max (0, maxNodes - !nodesVisited)
                      val canUseFd =
                        compK <= 32
                        andalso remSteps >= #edgeCount comp
                        andalso remNodes >= 1

                      fun solveWithFd (targetK : int) : int vector option =
                        (let
                           val st = FdSolver.create ()
                           val dom = FdDomain.interval
                             (FdDomain.Finite 0, FdDomain.Finite (IntInf.fromInt (targetK - 1)))
                           val vars = Vector.tabulate (compK, fn _ => FdSolver.freshVar (st, dom))
                           fun fixClique ([], _) = true
                             | fixClique (u :: us, c) =
                                 FdSolver.constrainDomain (st, Vector.sub (vars, u),
                                   FdDomain.singleton (IntInf.fromInt c))
                                 andalso fixClique (us, c + 1)
                           val ok0 = fixClique (clique, 0)
                           val ok1 =
                             ok0 andalso
                             (if lb >= 2 then
                                FdSolver.allDistinct (st, List.map (fn u => Vector.sub (vars, u)) clique)
                              else true)
                           val ok2 =
                             ok1 andalso
                             List.all (fn (u, v) =>
                               FdSolver.linear (st, [(1, Vector.sub (vars, u)), (~1, Vector.sub (vars, v))],
                                 FdSolver.Neq, 0)) (#edgePairs comp)
                           val fdBud = {maxPropSteps = remSteps, maxSearchNodes = remNodes}
                         in
                           if not ok2 then NONE
                           else
                             let
                               val solRef : (FdSolver.var * IntInf.int) list option ref = ref NONE
                               val () =
                                 FdSolver.labelWithBudget fdBud
                                   (st, {
                                     vars = Vector.foldr (op ::) [] vars,
                                     sel = FdSolver.FirstFailConstrained,
                                     ord = FdSolver.Up,
                                     obj = FdSolver.NoObj
                                   })
                                   (fn sol => (solRef := SOME sol; false))
                             in
                               case !solRef of
                                 NONE => NONE
                               | SOME sol =>
                                   let
                                     val arr = Array.array (compK, 0)
                                     val () = List.app (fn (v, c) => Array.update (arr, v, IntInf.toInt c)) sol
                                   in
                                     SOME (Array.vector arr)
                                   end
                             end
                         end)
                        handle FdSolver.BudgetExceeded msg =>
                          GraphError.fail (GraphError.BudgetExceeded, msg)

                      val fdHitOpt = if canUseFd then solveWithFd targetLb else NONE
                    in
                      case fdHitOpt of
                        SOME localCols =>
                          (globalChi := Int.max (!globalChi, targetLb);
                           writeCompCols (#nodes comp, localCols))
                      | NONE =>
                          let
                            val minPossible = if canUseFd then targetLb + 1 else targetLb
                          in
                            if minPossible >= ub0 then
                              (globalChi := Int.max (!globalChi, ub0);
                               writeCompCols (#nodes comp, initCols))
                            else
                              let
                                val ub = ref ub0
                                val bestLocalCols = ref initCols
                                val curColor = Array.array (compK, ~1)
                                val () =
                                  let
                                    fun fixInit ([], _) = ()
                                      | fixInit (u :: us, c) =
                                          (Array.update (curColor, u, c);
                                           fixInit (us, c + 1))
                                  in fixInit (clique, 0) end

                                fun pickNextVertex (maxUsed : int) : int * int list =
                                  let
                                    fun scan (u, bestU, bestSat, bestDeg, bestUsed) =
                                      if u >= compK then (bestU, bestUsed)
                                      else if Array.sub (curColor, u) >= 0 then
                                        scan (u + 1, bestU, bestSat, bestDeg, bestUsed)
                                      else
                                        let
                                          val nbrs = Vector.sub (adjLists, u)
                                          val used = List.foldl (fn (v, s) =>
                                            let val cv = Array.sub (curColor, v)
                                            in if cv >= 0 then IntSet.add (s, cv) else s end) IntSet.empty nbrs
                                          val sat = IntSet.size used
                                          val dv = Vector.sub (deg, u)
                                        in
                                          if bestU < 0 orelse sat > bestSat orelse (sat = bestSat andalso dv > bestDeg) then
                                            scan (u + 1, u, sat, dv, used)
                                          else
                                            scan (u + 1, bestU, bestSat, bestDeg, bestUsed)
                                        end
                                    val (u, usedSet) = scan (0, ~1, ~1, ~1, IntSet.empty)
                                  in
                                    if u < 0 then (~1, [])
                                    else
                                      let
                                        val limitC = Int.min (!ub - 2, maxUsed + 1)
                                        fun avail (c, acc) =
                                          if c > limitC then List.rev acc
                                          else if IntSet.member (usedSet, c) then avail (c + 1, acc)
                                          else avail (c + 1, c :: acc)
                                      in
                                        (u, avail (0, []))
                                      end
                                  end

                                val initMax = lb - 1
                                val (u0, cands0) = pickNextVertex initMax

                                fun search [] = ()
                                  | search (ColFrame {u, cands, maxUsedBefore, assigned} :: rest) =
                                      let
                                        val () = if assigned then Array.update (curColor, u, ~1) else ()
                                      in
                                        if maxUsedBefore + 1 >= !ub then
                                          search rest
                                        else
                                          case cands of
                                            [] => search rest
                                          | c :: more =>
                                              let
                                                val () = tickStep ()
                                              in
                                                if c >= !ub - 1 then
                                                  search rest
                                                else
                                                  let
                                                    val () = tickNode ()
                                                    val () = Array.update (curColor, u, c)
                                                    val newMax = Int.max (maxUsedBefore, c)
                                                    val parent = ColFrame {
                                                      u = u, cands = more,
                                                      maxUsedBefore = maxUsedBefore, assigned = true
                                                    }
                                                    val (nextU, nextCands) = pickNextVertex newMax
                                                  in
                                                    if nextU < 0 then
                                                      (if newMax + 1 < !ub then
                                                         (ub := newMax + 1;
                                                          bestLocalCols := Array.vector curColor)
                                                       else ();
                                                       if !ub <= minPossible then ()
                                                       else search (parent :: rest))
                                                    else if null nextCands then
                                                      search (parent :: rest)
                                                    else
                                                      let
                                                        val child = ColFrame {
                                                          u = nextU, cands = nextCands,
                                                          maxUsedBefore = newMax, assigned = false
                                                        }
                                                      in
                                                        search (child :: parent :: rest)
                                                      end
                                                  end
                                              end
                                      end

                                val () =
                                  if u0 >= 0 andalso not (null cands0) then
                                    search [ColFrame {u = u0, cands = cands0, maxUsedBefore = initMax, assigned = false}]
                                  else ()
                              in
                                globalChi := Int.max (!globalChi, !ub);
                                writeCompCols (#nodes comp, !bestLocalCols)
                              end
                          end
                    end
                end
            end

          val () = List.app solveComponent sortedComps
        in
          {
            numColors = !globalChi,
            colors = Vector.tabulate (n, fn u =>
              let val du = Vector.sub (#origToDense g, u)
              in if du < 0 then ~1 else Array.sub (finalDenseCols, du) end)
          }
        end
    end

  (* ---- 3. Exact TSP (Held-Karp DP for n <= 14 + Simplex Subtour-Cut B&B) ---- *)

  fun exactTsp (lim : GraphLimits.limits) (vw : GraphCsr.view) : tsp_result option =
    let
      val () = GraphLimits.validate lim
      val eb = #exactBudget lim
      val maxNodes = #maxNodes eb
      val maxSteps = #maxSteps eb
      val maxPivots = #maxPivots eb
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw

      val origToDenseArr = Array.array (n, ~1)
      val denseDyn = DynArray.new (Int.max (4, n), 0)
      fun scanN u =
        if u >= n then ()
        else
          (if GraphCsr.viewHasNode (vw, u) then
             (Array.update (origToDenseArr, u, DynArray.length denseDyn);
              DynArray.push (denseDyn, u))
           else ();
           scanN (u + 1))
      val () = scanN 0
      val k = DynArray.length denseDyn
      val denseToOrig = DynArray.toVector denseDyn
    in
      if k = 0 then SOME {tour = [], edges = [], cost = 0.0}
      else
        let
          (* Sparse best arc map per vertex u: v -> (weight, edge_id, undir) *)
          val bestOut = Array.array (k, IntMap.empty : (real * edge_id * bool) IntMap.map)
          val bestLoop = ref (NONE : (real * edge_id) option)
          val top01 = ref ([] : (real * edge_id) list)
          val top10 = ref ([] : (real * edge_id) list)

          fun insertTop2 (item as (w : real, _ : edge_id), xs : (real * edge_id) list) =
            case xs of
              [] => [item]
            | [a as (wa, _)] => if w < wa then [item, a] else [a, item]
            | [a as (wa, _), b as (wb, _)] =>
                if w < wa then [item, a]
                else if w < wb then [a, item]
                else [a, b]
            | _ => xs

          fun considerArc (u, v, w, e, undir) =
            let
              val mp = Array.sub (bestOut, u)
            in
              if k = 2 then
                if u = 0 andalso v = 1 then top01 := insertTop2 ((w, e), !top01)
                else if u = 1 andalso v = 0 then top10 := insertTop2 ((w, e), !top10)
                else ()
              else ();
              case IntMap.find (mp, v) of
                NONE => Array.update (bestOut, u, IntMap.insert (mp, v, (w, e, undir)))
              | SOME (bw, _, _) =>
                  if w < bw then
                    Array.update (bestOut, u, IntMap.insert (mp, v, (w, e, undir)))
                  else ()
            end

          fun scanE e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (vw, e) then
                 let
                   val w = GraphCsr.viewEdgeWeight (vw, e)
                   val () =
                     if not (Real.isFinite w) then
                       GraphError.fail (GraphError.InvalidArgument, "exactTsp encountered non-finite weight")
                     else ()
                   val (ou, ov) = GraphCsr.viewEdgeEndpoints (vw, e)
                   val u = Array.sub (origToDenseArr, ou)
                   val v = Array.sub (origToDenseArr, ov)
                   val isD = GraphCsr.viewEdgeDirected (vw, e)
                 in
                   if u = v then
                     if k = 1 then
                       (case !bestLoop of
                          NONE => bestLoop := SOME (w, e)
                        | SOME (bw, _) => if w < bw then bestLoop := SOME (w, e) else ())
                     else ()
                   else if isD then
                     considerArc (u, v, w, e, false)
                   else
                     (considerArc (u, v, w, e, true);
                      considerArc (v, u, w, e, true))
                 end
               else ();
               scanE (e + 1))
          val () = scanE 0
        in
          if k = 1 then
            (case !bestLoop of
               NONE => NONE
             | SOME (w, e) => SOME {tour = [Vector.sub (denseToOrig, 0)], edges = [e], cost = w})
          else if k = 2 then
            (* O(m) optimal pair of distinct edges (0->1) and (1->0) *)
            let
              val best = ref (NONE : (real * edge_id * edge_id) option)
              val () =
                List.app (fn (w1, e1) =>
                  List.app (fn (w2, e2) =>
                    if e1 <> e2 then
                      let val c = w1 + w2
                      in
                        case !best of
                          NONE => best := SOME (c, e1, e2)
                        | SOME (bc, _, _) => if c < bc then best := SOME (c, e1, e2) else ()
                      end
                    else ()) (!top10)) (!top01)
            in
              case !best of
                NONE => NONE
              | SOME (c, e01, e10) =>
                  SOME {
                    tour = [Vector.sub (denseToOrig, 0), Vector.sub (denseToOrig, 1)],
                    edges = [e01, e10],
                    cost = c
                  }
            end
          else
            (* Necessary O(k + m) feasibility check: degrees >= 1, no forced 2-cycle leaf, strongly connected *)
            let
              val revAdj = Array.array (k, [] : int list)
              val inDeg = Array.array (k, 0)
              val () =
                let
                  fun buildRev u =
                    if u >= k then ()
                    else
                      (IntMap.appi (fn (v, _) =>
                         (Array.update (revAdj, v, u :: Array.sub (revAdj, v));
                          Array.update (inDeg, v, Array.sub (inDeg, v) + 1))) (Array.sub (bestOut, u));
                       buildRev (u + 1))
                in buildRev 0 end

              fun degOk u =
                if u >= k then true
                else
                  let
                    val outMp = Array.sub (bestOut, u)
                    val od = IntMap.size outMp
                    val id = Array.sub (inDeg, u)
                  in
                    if od = 0 orelse id = 0 then false
                    else if od = 1 andalso id = 1 then
                      let
                        val onlyOut = #1 (valOf (IntMap.firsti outMp))
                        val onlyIn = hd (Array.sub (revAdj, u))
                      in
                        onlyOut <> onlyIn andalso degOk (u + 1)
                      end
                    else degOk (u + 1)
                  end

              fun bfsFwd () =
                let
                  val seen = Array.array (k, false)
                  val () = Array.update (seen, 0, true)
                  val q = ref (Queue.enqueue (Queue.empty, 0))
                  val cnt = ref 1
                  fun go () =
                    case Queue.dequeue (!q) of
                      NONE => !cnt = k
                    | SOME (u, qRest) =>
                        (q := qRest;
                         IntMap.appi (fn (v, _) =>
                           if not (Array.sub (seen, v)) then
                             (Array.update (seen, v, true);
                              cnt := !cnt + 1;
                              q := Queue.enqueue (!q, v))
                           else ()) (Array.sub (bestOut, u));
                         go ())
                in go () end

              fun bfsBwd () =
                let
                  val seen = Array.array (k, false)
                  val () = Array.update (seen, 0, true)
                  val q = ref (Queue.enqueue (Queue.empty, 0))
                  val cnt = ref 1
                  fun go () =
                    case Queue.dequeue (!q) of
                      NONE => !cnt = k
                    | SOME (u, qRest) =>
                        (q := qRest;
                         List.app (fn v =>
                           if not (Array.sub (seen, v)) then
                             (Array.update (seen, v, true);
                              cnt := !cnt + 1;
                              q := Queue.enqueue (!q, v))
                           else ()) (Array.sub (revAdj, u));
                         go ())
                in go () end
            in
              if not (degOk 0 andalso bfsFwd () andalso bfsBwd ()) then NONE
              else if k <= 14 then
                (* Held-Karp DP with fixed start vertex 0 *)
                let
                  val minW = ref Real.posInf
                  val maxW = ref Real.negInf
                  val maxAbsW = ref 0.0
                  val () =
                    let
                      fun scanU u =
                        if u >= k then ()
                        else
                          (IntMap.app (fn (w, _, _) =>
                             (if w < !minW then minW := w else ();
                              if w > !maxW then maxW := w else ();
                              if Real.abs w > !maxAbsW then maxAbsW := Real.abs w else ()))
                             (Array.sub (bestOut, u));
                           scanU (u + 1))
                    in scanU 0 end

                  val needScale = !maxAbsW > 1.0e300
                  fun dpWeight w =
                    if not needScale then w
                    else if !maxW <= !minW then 0.0
                    else
                      let val span = !maxW - !minW
                      in
                        if Real.isFinite span then (w - !minW) / span
                        else
                          let
                            val halfMin = !minW * 0.5
                            val halfSpan = !maxW * 0.5 - halfMin
                          in
                            (w * 0.5 - halfMin) / halfSpan
                          end
                      end

                  val arcEdge = Array.array (k * k, ~1)
                  val arcW = Array.array (k * k, 0.0)
                  val () =
                    let
                      fun fillU u =
                        if u >= k then ()
                        else
                          (IntMap.appi (fn (v, (w, e, _)) =>
                             (Array.update (arcEdge, u * k + v, e);
                              Array.update (arcW, u * k + v, dpWeight w)))
                             (Array.sub (bestOut, u));
                           fillU (u + 1))
                    in fillU 0 end

                  val numRest = k - 1
                  val fullMask = Word.toInt (Word.<< (0w1, Word.fromInt numRest))
                  val dpSize = fullMask * numRest
                  val dp = Array.array (dpSize, Real.posInf)
                  val prev = Array.array (dpSize, ~1)
                  val steps = ref 0

                  fun tick () =
                    (steps := !steps + 1;
                     if !steps > maxSteps then
                       GraphError.fail (GraphError.BudgetExceeded,
                         "exactTsp Held-Karp exceeded maxSteps " ^ Int.toString maxSteps)
                     else ())

                  (* Base case: mask = {i}, path 0 -> (i+1) *)
                  val () =
                    let
                      fun init i =
                        if i >= numRest then ()
                        else
                          let
                            val m1 = Word.toInt (Word.<< (0w1, Word.fromInt i))
                            val e0 = Array.sub (arcEdge, i + 1)
                          in
                            tick ();
                            if e0 >= 0 then
                              (Array.update (dp, m1 * numRest + i, Array.sub (arcW, i + 1));
                               Array.update (prev, m1 * numRest + i, 0))
                            else ();
                            init (i + 1)
                          end
                    in init 0 end

                  (* Transitions over subset masks *)
                  val () =
                    let
                      fun maskLoop mask =
                        if mask >= fullMask then ()
                        else
                          let
                            val wMask = Word.fromInt mask
                            fun lastLoop last =
                              if last >= numRest then ()
                              else
                                let
                                  val bitL = Word.<< (0w1, Word.fromInt last)
                                in
                                  if Word.andb (wMask, bitL) <> 0w0
                                     andalso Array.sub (prev, mask * numRest + last) >= 0 then
                                    let val curCost = Array.sub (dp, mask * numRest + last)
                                    in
                                      let
                                        fun nxtLoop nxt =
                                          if nxt >= numRest then ()
                                          else
                                            let val bitN = Word.<< (0w1, Word.fromInt nxt)
                                            in
                                              if Word.andb (wMask, bitN) = 0w0 then
                                                let
                                                  val () = tick ()
                                                  val aIdx = (last + 1) * k + (nxt + 1)
                                                in
                                                  if Array.sub (arcEdge, aIdx) >= 0 then
                                                    let
                                                      val nMask = Word.toInt (Word.orb (wMask, bitN))
                                                      val idx = nMask * numRest + nxt
                                                      val cand = curCost + Array.sub (arcW, aIdx)
                                                    in
                                                      if Array.sub (prev, idx) < 0 orelse cand < Array.sub (dp, idx) then
                                                        (Array.update (dp, idx, cand);
                                                         Array.update (prev, idx, last + 1))
                                                      else ()
                                                    end
                                                  else ()
                                                end
                                              else ();
                                              nxtLoop (nxt + 1)
                                            end
                                      in nxtLoop 0 end
                                    end
                                  else ();
                                  lastLoop (last + 1)
                                end
                          in
                            lastLoop 0;
                            maskLoop (mask + 1)
                          end
                    in maskLoop 1 end

                  val allMask = fullMask - 1
                  val (bestLast, _) =
                    let
                      fun scan (last, bL, bC) =
                        if last >= numRest then (bL, bC)
                        else
                          let
                            val dpIdx = allMask * numRest + last
                            val backIdx = (last + 1) * k
                          in
                            if Array.sub (prev, dpIdx) >= 0 andalso Array.sub (arcEdge, backIdx) >= 0 then
                              let val tot = Array.sub (dp, dpIdx) + Array.sub (arcW, backIdx)
                              in
                                if bL < 0 orelse tot < bC then scan (last + 1, last, tot)
                                else scan (last + 1, bL, bC)
                              end
                            else scan (last + 1, bL, bC)
                          end
                    in scan (0, ~1, Real.posInf) end
                in
                  if bestLast < 0 then NONE
                  else
                    let
                      fun reconstruct (mask, last, acc) =
                        let
                          val v = last + 1
                          val p = Array.sub (prev, mask * numRest + last)
                        in
                          if p = 0 then 0 :: v :: acc
                          else
                            let
                              val bitL = Word.<< (0w1, Word.fromInt last)
                              val prevMask = Word.toInt (Word.andb (Word.fromInt mask, Word.notb bitL))
                            in
                              reconstruct (prevMask, p - 1, v :: acc)
                            end
                        end
                      val denseTour = reconstruct (allMask, bestLast, [])
                      val tourArr = Vector.fromList denseTour
                      val origTour = List.map (fn u => Vector.sub (denseToOrig, u)) denseTour
                      val edgesList = List.tabulate (k, fn i =>
                        let
                          val u = Vector.sub (tourArr, i)
                          val v = Vector.sub (tourArr, (i + 1) mod k)
                        in
                          Array.sub (arcEdge, u * k + v)
                        end)
                      val exactCost =
                        List.foldl (fn (e, acc) => acc + GraphCsr.viewEdgeWeight (vw, e)) 0.0 edgesList
                    in
                      SOME {tour = origTour, edges = edgesList, cost = exactCost}
                    end
                end
              else
                (* Subtour-elimination cutting-plane ILP via FloatSimplex for k >= 15 *)
                let
                  val minW = ref Real.posInf
                  val maxW = ref Real.negInf
                  val () =
                    let
                      fun scanU u =
                        if u >= k then ()
                        else
                          (IntMap.app (fn (w, _, _) =>
                             (if w < !minW then minW := w else ();
                              if w > !maxW then maxW := w else ()))
                             (Array.sub (bestOut, u));
                           scanU (u + 1))
                    in scanU 0 end

                  (* Affinely scale weights into [0.0, 1000.0] so FloatSimplex never drops small
                     weights as zero, overflows huge weights, or cancels large constant offsets. *)
                  fun scaleW w =
                    if !maxW <= !minW then 0.0
                    else
                      let val span = !maxW - !minW
                      in
                        if Real.isFinite span then ((w - !minW) / span) * 1000.0
                        else
                          let
                            val halfMin = !minW * 0.5
                            val halfSpan = !maxW * 0.5 - halfMin
                          in
                            ((w * 0.5 - halfMin) / halfSpan) * 1000.0
                          end
                      end

                  val st = FloatSimplex.create ()
                  val arcInfo = DynArray.new (Int.max (16, 2 * k), {u = 0, v = 0, w = 0.0, e = 0, var = 0})
                  val outVars = Array.array (k, [] : int list)
                  val inVars = Array.array (k, [] : int list)
                  val varMap = Array.array (k, IntMap.empty : int IntMap.map)
                  val intVars = ref []
                  val objTerms = ref []
                  val maxVarId = ref ~1
                  val sBudget = {
                    maxPivots = maxPivots,
                    maxNodes = maxNodes,
                    maxIneqs = Int.max (1000, maxSteps)
                  }

                  fun assertC (lin, rel) =
                    FloatSimplex.addConstraintWithBudget sBudget (st, lin, rel)
                    handle FloatSimplex.BudgetExceeded msg =>
                      GraphError.fail (GraphError.BudgetExceeded, msg)

                  (* Create binary arc variables for each sparse ordered pair (u, v) *)
                  val okBounds = ref true
                  val () =
                    let
                      fun loopU u =
                        if u >= k then ()
                        else
                          (IntMap.appi (fn (v, (w, e, _)) =>
                             if !okBounds then
                               let
                                 val vr = FloatSimplex.freshVar st
                                 val () = if vr > !maxVarId then maxVarId := vr else ()
                                 val () = Array.update (varMap, u, IntMap.insert (Array.sub (varMap, u), v, vr))
                                 val () = intVars := vr :: !intVars
                                 val sw = scaleW w
                                 val () = objTerms := (sw, vr) :: !objTerms
                                 val () = Array.update (outVars, u, vr :: Array.sub (outVars, u))
                                 val () = Array.update (inVars, v, vr :: Array.sub (inVars, v))
                                 val () = DynArray.push (arcInfo, {u = u, v = v, w = w, e = e, var = vr})
                                 val b1 = assertC (([(1.0, vr)], 0.0), FloatSimplex.Ge)
                                 val b2 = assertC (([(1.0, vr)], ~1.0), FloatSimplex.Le)
                               in
                                 if not (b1 andalso b2) then okBounds := false else ()
                               end
                             else ()) (Array.sub (bestOut, u));
                           loopU (u + 1))
                    in loopU 0 end

                  (* Degree = 1 in/out constraints and 2-cycle elimination for all bidirectional pairs *)
                  val okDegs =
                    !okBounds andalso
                    let
                      fun checkV u =
                        if u >= k then true
                        else
                          let
                            val ov = Array.sub (outVars, u)
                            val iv = Array.sub (inVars, u)
                          in
                            if null ov orelse null iv then false
                            else
                              assertC ((List.map (fn v => (1.0, v)) ov, ~1.0), FloatSimplex.Eq)
                              andalso assertC ((List.map (fn v => (1.0, v)) iv, ~1.0), FloatSimplex.Eq)
                              andalso checkV (u + 1)
                          end
                    in checkV 0 end

                  val okNo2 =
                    okDegs andalso
                    let
                      val na = DynArray.length arcInfo
                      fun lp i =
                        if i >= na then true
                        else
                          let val a = DynArray.sub (arcInfo, i)
                          in
                            if #u a < #v a then
                              case IntMap.find (Array.sub (varMap, #v a), #u a) of
                                SOME revV =>
                                  assertC (([(1.0, #var a), (1.0, revV)], ~1.0), FloatSimplex.Le)
                                  andalso lp (i + 1)
                              | NONE => lp (i + 1)
                            else lp (i + 1)
                          end
                    in lp 0 end
                in
                  if not okNo2 then NONE
                  else
                    let
                      val objLin = (List.rev (!objTerms), 0.0)
                      val allVars = List.rev (!intVars)
                      val varToArc = Array.array (!maxVarId + 1, {u = ~1, v = ~1, e = ~1, w = 0.0})
                      val () =
                        let
                          val na = DynArray.length arcInfo
                          fun lp i =
                            if i >= na then ()
                            else
                              let val a = DynArray.sub (arcInfo, i)
                              in
                                Array.update (varToArc, #var a, {u = #u a, v = #v a, e = #e a, w = #w a});
                                lp (i + 1)
                              end
                        in lp 0 end

                      fun solveLoop step =
                        if step > maxSteps then
                          GraphError.fail (GraphError.BudgetExceeded,
                            "exactTsp exceeded maxSteps " ^ Int.toString maxSteps)
                        else
                          let
                            val solOpt =
                              FloatSimplex.bbInfWithBudget sBudget (st, allVars, objLin, 0.0)
                              handle FloatSimplex.BudgetExceeded msg =>
                                GraphError.fail (GraphError.BudgetExceeded, msg)
                          in
                            case solOpt of
                              NONE => NONE
                            | SOME (_, assign) =>
                                let
                                  val succ = Array.array (k, ~1)
                                  val succEdge = Array.array (k, ~1)
                                  val succW = Array.array (k, 0.0)
                                  val () = List.app (fn (vr, vl) =>
                                    if vl > 0.5 andalso vr >= 0 andalso vr <= !maxVarId then
                                      let val {u, v, e, w} = Array.sub (varToArc, vr)
                                      in
                                        if u >= 0 then
                                          (Array.update (succ, u, v);
                                           Array.update (succEdge, u, e);
                                           Array.update (succW, u, w))
                                        else ()
                                      end
                                    else ()) assign
                                  (* Find subtours *)
                                  val seen = Array.array (k, false)
                                  val cycles = ref []
                                  val validCycles = ref true
                                  fun collectCycles u =
                                    if u >= k then ()
                                    else if Array.sub (seen, u) then collectCycles (u + 1)
                                    else
                                      let
                                        fun walk (x, acc) =
                                          if x < 0 then (validCycles := false; List.rev acc)
                                          else if Array.sub (seen, x) then List.rev acc
                                          else (Array.update (seen, x, true); walk (Array.sub (succ, x), x :: acc))
                                      in
                                        cycles := walk (u, []) :: !cycles;
                                        collectCycles (u + 1)
                                      end
                                  val () = collectCycles 0
                                in
                                  if not (!validCycles) then NONE
                                  else
                                    case !cycles of
                                      [singleTour] =>
                                        let
                                          val origTour = List.map (fn u => Vector.sub (denseToOrig, u)) singleTour
                                          val edgesList = List.map (fn u => Array.sub (succEdge, u)) singleTour
                                          val exactCost = List.foldl (fn (u, acc) => acc + Array.sub (succW, u)) 0.0 singleTour
                                        in
                                          SOME {tour = origTour, edges = edgesList, cost = exactCost}
                                        end
                                    | multi =>
                                        (* Add subtour elimination cut for every cycle S *)
                                        let
                                          val okCuts = List.all (fn cyc =>
                                            let
                                              val inS = Array.array (k, false)
                                              val () = List.app (fn u => Array.update (inS, u, true)) cyc
                                              val cutTerms = ref []
                                              val na = DynArray.length arcInfo
                                              fun scan i =
                                                if i >= na then ()
                                                else
                                                  let val a = DynArray.sub (arcInfo, i)
                                                  in
                                                    if Array.sub (inS, #u a) andalso not (Array.sub (inS, #v a)) then
                                                      cutTerms := (1.0, #var a) :: !cutTerms
                                                    else ();
                                                    scan (i + 1)
                                                  end
                                              val () = scan 0
                                            in
                                              assertC ((!cutTerms, ~1.0), FloatSimplex.Ge)
                                            end) multi
                                        in
                                          if not okCuts then NONE else solveLoop (step + 1)
                                        end
                                end
                          end
                    in
                      solveLoop 1
                    end
                end
            end
        end
    end

  (* ---- 4. Exact Minimum Feedback Arc Set (SCC + Cycle-Cut ILP via FloatSimplex) ---- *)

  fun exactMinFas (lim : GraphLimits.limits) (vw : GraphCsr.view) : fas_result =
    let
      val () = GraphLimits.validate lim
      val () =
        case GraphCsr.viewDirection vw of
          GraphCsr.Undirected =>
            GraphError.fail (GraphError.InvalidArgument,
              "exactMinFas requires a directed graph view")
        | _ => ()
      val eb = #exactBudget lim
      val maxNodes = #maxNodes eb
      val maxSteps = #maxSteps eb
      val maxPivots = #maxPivots eb
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw

      val selfLoops = ref []
      val dirEdges = DynArray.new (Int.max (4, m), (0, 0, 0.0, 0))

      fun validateEdges e =
        if e >= m then ()
        else
          (if GraphCsr.viewHasEdge (vw, e) then
             let
               val isD = GraphCsr.viewEdgeDirected (vw, e)
               val w = GraphCsr.viewEdgeWeight (vw, e)
               val (u, v) = GraphCsr.viewEdgeEndpoints (vw, e)
             in
               if not isD then
                 GraphError.fail (GraphError.InvalidArgument,
                   "exactMinFas requires a directed graph view")
               else if not (Real.isFinite w) orelse w < 0.0 then
                 GraphError.fail (GraphError.InvalidArgument,
                   "exactMinFas requires non-negative finite edge weights")
               else if u = v then
                 selfLoops := e :: !selfLoops
               else
                 DynArray.push (dirEdges, (u, v, w, e))
             end
           else ();
           validateEdges (e + 1))
      val () = validateEdges 0

      val sccRes = GraphTraverse.sccTarjan vw
      val numScc = #count sccRes
      val comps = #components sccRes

      val totalRemoved = ref (!selfLoops)
      val totalSteps = ref 0

      fun tickStep () =
        (totalSteps := !totalSteps + 1;
         if !totalSteps > maxSteps then
           GraphError.fail (GraphError.BudgetExceeded,
             "exactMinFas exceeded maxSteps " ^ Int.toString maxSteps)
         else ())

      val sBudget = {
        maxPivots = maxPivots,
        maxNodes = maxNodes,
        maxIneqs = Int.max (1000, maxSteps)
      }

      fun cycleKey (edgeIds : int list) : string =
        String.concatWith "," (List.map Int.toString (ListSort.sort Int.compare edgeIds))

      fun solveScc (sccIdx : int) : unit =
        let
          val nodesList = Vector.sub (comps, sccIdx)
          val s = length nodesList
        in
          if s <= 1 then ()
          else
            let
              (* Dense re-indexing for this SCC *)
              val origToLocal = Array.array (n, ~1)
              val localToOrig = Vector.fromList nodesList
              val () = Vector.appi (fn (i, u) => Array.update (origToLocal, u, i)) localToOrig

              (* Collect edges strictly within this SCC *)
              val sccEdges = DynArray.new (16, {u = 0, v = 0, w = 0.0, origE = 0})
              val nd = DynArray.length dirEdges
              val maxSccW = ref 0.0
              fun gather i =
                if i >= nd then ()
                else
                  let
                    val (u, v, w, e) = DynArray.sub (dirEdges, i)
                    val lu = Array.sub (origToLocal, u)
                    val lv = Array.sub (origToLocal, v)
                  in
                    if lu >= 0 andalso lv >= 0 then
                      (DynArray.push (sccEdges, {u = lu, v = lv, w = w, origE = e});
                       if w > !maxSccW then maxSccW := w else ())
                    else ();
                    gather (i + 1)
                  end
              val () = gather 0

              val mScc = DynArray.length sccEdges
              val sccEdgeList = List.tabulate (mScc, fn i =>
                let val r = DynArray.sub (sccEdges, i)
                in {src = #u r, dst = #v r, weight = #w r, directed = true} end)
              val sccCsr = GraphCsr.fromEdgesWithLimits GraphLimits.unlimited
                {direction = GraphCsr.Directed, nodeCount = s, edges = sccEdgeList}

              (* Build cycle-cut ILP in FloatSimplex with objective scaled into [0.0, 1000.0] *)
              val st = FloatSimplex.create ()
              fun assertC (lin, rel) =
                (if not (FloatSimplex.addConstraintWithBudget sBudget (st, lin, rel)) then
                   GraphError.fail (GraphError.InvalidArgument, "infeasible FAS ILP")
                 else ())
                handle FloatSimplex.BudgetExceeded msg =>
                  GraphError.fail (GraphError.BudgetExceeded, msg)

              val maxVarId = ref ~1
              val vars = List.tabulate (mScc, fn _ =>
                let
                  val vr = FloatSimplex.freshVar st
                  val () = if vr > !maxVarId then maxVarId := vr else ()
                in
                  assertC (([(1.0, vr)], 0.0), FloatSimplex.Ge);
                  assertC (([(1.0, vr)], ~1.0), FloatSimplex.Le);
                  vr
                end)
              val varVec = Vector.fromList vars
              val varToEdge = Array.array (!maxVarId + 1, ~1)
              val () = Vector.appi (fn (ei, vr) => Array.update (varToEdge, vr, ei)) varVec

              val scaleMax = !maxSccW
              fun scaleW w =
                if scaleMax > 0.0 then (w / scaleMax) * 1000.0 else 0.0
              val objLin = (List.tabulate (mScc, fn i =>
                (scaleW (#w (DynArray.sub (sccEdges, i))), Vector.sub (varVec, i))), 0.0)

              (* Seed deduplicated initial cycle cuts for shortest cycle through each edge *)
              val () =
                let
                  val adj = Array.array (s, [] : (int * int) list)
                  fun addA i =
                    if i >= mScc then ()
                    else
                      let val r = DynArray.sub (sccEdges, i)
                      in Array.update (adj, #u r, (#v r, i) :: Array.sub (adj, #u r)); addA (i + 1) end
                  val () = addA 0
                  val seenCycles = ref StringSet.empty

                  fun seedEdge i =
                    if i >= mScc then ()
                    else
                      let
                        val r = DynArray.sub (sccEdges, i)
                        val start = #v r
                        val goal = #u r
                        val parNode = Array.array (s, ~1)
                        val parEdge = Array.array (s, ~1)
                        val q = ref (Queue.enqueue (Queue.empty, start))
                        val () = Array.update (parNode, start, start)
                        fun bfs () =
                          case Queue.dequeue (!q) of
                            NONE => false
                          | SOME (x, qRest) =>
                              (q := qRest;
                               if x = goal then true
                               else
                                 (List.app (fn (y, ei) =>
                                   if Array.sub (parNode, y) < 0 then
                                     (Array.update (parNode, y, x);
                                      Array.update (parEdge, y, ei);
                                      q := Queue.enqueue (!q, y))
                                   else ()) (Array.sub (adj, x));
                                  bfs ()))
                        val () =
                          if bfs () then
                            let
                              fun collect (x, acc) =
                                if x = start then i :: acc
                                else
                                  let val ei = Array.sub (parEdge, x)
                                  in collect (Array.sub (parNode, x), ei :: acc) end
                              val cycIds = collect (goal, [])
                              val key = cycleKey cycIds
                            in
                              if not (StringSet.member (!seenCycles, key)) then
                                (seenCycles := StringSet.add (!seenCycles, key);
                                 assertC ((List.map (fn ei => (1.0, Vector.sub (varVec, ei))) cycIds, ~1.0),
                                   FloatSimplex.Ge))
                              else ()
                            end
                          else ()
                      in
                        seedEdge (i + 1)
                      end
                in
                  seedEdge 0
                end

              fun solveCutLoop () =
                let
                  val () = tickStep ()
                  val solOpt =
                    FloatSimplex.bbInfWithBudget sBudget (st, vars, objLin, 0.0)
                    handle FloatSimplex.BudgetExceeded msg =>
                      GraphError.fail (GraphError.BudgetExceeded, msg)
                in
                  case solOpt of
                    NONE => GraphError.fail (GraphError.InvalidArgument, "infeasible FAS solution")
                  | SOME (_, assign) =>
                      let
                        val keepArr = Array.array (mScc, true)
                        val () = List.app (fn (vr, vl) =>
                          if vl > 0.5 andalso vr >= 0 andalso vr <= !maxVarId then
                            let val ei = Array.sub (varToEdge, vr)
                            in if ei >= 0 then Array.update (keepArr, ei, false) else () end
                          else ()) assign
                        val remVw = GraphCsr.filterEdges (fn ei => Array.sub (keepArr, ei)) (GraphCsr.fullView sccCsr)
                      in
                        case GraphTraverse.topoSort remVw of
                          GraphTraverse.TopoOrder _ =>
                            let
                              fun gatherRemoved (i, acc) =
                                if i >= mScc then acc
                                else if Array.sub (keepArr, i) then gatherRemoved (i + 1, acc)
                                else gatherRemoved (i + 1, #origE (DynArray.sub (sccEdges, i)) :: acc)
                            in
                              totalRemoved := gatherRemoved (0, !totalRemoved)
                            end
                        | GraphTraverse.TopoCycle {edges = cycEdges, ...} =>
                            let
                              val terms = List.map (fn ei => (1.0, Vector.sub (varVec, ei))) cycEdges
                            in
                              assertC ((terms, ~1.0), FloatSimplex.Ge);
                              solveCutLoop ()
                            end
                      end
                end
            in
              solveCutLoop ()
            end
        end

      val () =
        let
          fun loop i =
            if i >= numScc then ()
            else (solveScc i; loop (i + 1))
        in loop 0 end

      val removedSorted = ListSort.sort Int.compare (!totalRemoved)
      val totalWeight =
        List.foldl (fn (e, acc) => acc + GraphCsr.viewEdgeWeight (vw, e)) 0.0 removedSorted
      val removedArr = Array.array (m, false)
      val () = List.app (fn e => Array.update (removedArr, e, true)) removedSorted
      val dagVw = GraphCsr.filterEdges (fn e => not (Array.sub (removedArr, e))) vw
      val topoOrder =
        case GraphTraverse.topoSort dagVw of
          GraphTraverse.TopoOrder ord => ord
        | GraphTraverse.TopoCycle _ =>
            GraphError.fail (GraphError.InvalidArgument, "exactMinFas internal cycle remains")
    in
      {
        order = topoOrder,
        removedEdges = removedSorted,
        removedWeight = totalWeight
      }
    end
end
