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

  fun greedyCliqueFrom (g : simple_undir, startU : int) : int list =
    let
      val adjSets = #adjSets g
      val deg = #deg g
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
      loop (Vector.sub (#adjLists g, startU), [startU])
    end

  fun findBestGreedyClique (g : simple_undir) : int list =
    let
      val k = #k g
      val deg = #deg g
    in
      if k = 0 then []
      else
        let
          val order = ListSort.sort (fn (a, b) => Int.compare (Vector.sub (deg, b), Vector.sub (deg, a)))
            (List.tabulate (k, fn i => i))
          val tries = Int.min (k, 8)
          fun go (_, [], best) = best
            | go (0, _, best) = best
            | go (rem, u :: us, best) =
                let val q = greedyCliqueFrom (g, u)
                in
                  if length q > length best then go (rem - 1, us, q)
                  else go (rem - 1, us, best)
                end
        in
          go (tries, order, [])
        end
    end

  (* ---- 1. Exact Maximum Clique (Tomita MCQ/MCS Branch-and-Bound) ---- *)

  datatype clique_frame =
      CliqueFrame of {
        revColored : (int * int) list,
        remCands : IntSet.set,
        current : int list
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

          (* Order vertices in descending degree *)
          val initOrder =
            ListSort.sort (fn (a, b) => Int.compare (Vector.sub (deg, b), Vector.sub (deg, a)))
              (List.tabulate (k, fn i => i))

          (* Tomita NUMBER-SORT greedy coloring of candidate list P *)
          fun colorSort (pList : int list) : (int * int) list =
            let
              (* Color classes: list of (colorNum, IntSet.set of vertices in that color) *)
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
            | search (CliqueFrame {revColored, remCands, current} :: rest) =
                case revColored of
                  [] => search rest
                | (v, colBound) :: more =>
                    let
                      val () = tickStep ()
                      val curLen = length current
                    in
                      if curLen + colBound <= !bestSize then
                        (* Prune remaining candidates in this frame *)
                        search rest
                      else
                        let
                          val () = tickNode ()
                          val rem' = IntSet.remove (remCands, v)
                          val nextCurrent = v :: current
                          val nextSet = IntSet.intersection (rem', Vector.sub (adjSets, v))
                          val parentFrame = CliqueFrame {
                            revColored = more,
                            remCands = rem',
                            current = current
                          }
                        in
                          if IntSet.isEmpty nextSet then
                            (if curLen + 1 > !bestSize then
                               (bestSize := curLen + 1;
                                bestNodes := nextCurrent)
                             else ();
                             search (parentFrame :: rest))
                          else if curLen + 1 + IntSet.size nextSet <= !bestSize then
                            search (parentFrame :: rest)
                          else
                            let
                              (* Preserve descending-degree order for child coloring *)
                              val nextList = List.filter (fn w => IntSet.member (nextSet, w)) initOrder
                              val childColored = colorSort nextList
                              val childFrame = CliqueFrame {
                                revColored = childColored,
                                remCands = nextSet,
                                current = nextCurrent
                              }
                            in
                              search (childFrame :: parentFrame :: rest)
                            end
                        end
                    end

          val () =
            if !bestSize < k then
              search [CliqueFrame {revColored = rootColored, remCands = rootCands, current = []}]
            else ()

          val origNodes =
            ListSort.sort Int.compare
              (List.map (fn u => Vector.sub (#denseToOrig g, u)) (!bestNodes))
        in
          {size = !bestSize, nodes = origNodes}
        end
    end

  (* ---- 2. Exact Chromatic Coloring (DSATUR B&B + FdSolver) ---- *)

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
          (* Upper bound from DSATUR heuristic *)
          val ds = GraphStruct.dsaturColor vw
          val ub = ref (#numColors ds)
          val bestFullColors = ref (#colors ds)

          (* Lower bound from greedy clique *)
          val clique = findBestGreedyClique g
          val lb = length clique
        in
          if lb >= !ub then
            {numColors = !ub, colors = !bestFullColors}
          else
            let
              val adjLists = #adjLists g
              val deg = #deg g

              (* Try FdSolver to check kColorability at lower bound `lb` *)
              fun solveWithFd (targetK : int) : int vector option =
                let
                  val st = FdSolver.create ()
                  val dom = FdDomain.interval (FdDomain.Finite 0, FdDomain.Finite (IntInf.fromInt (targetK - 1)))
                  val vars = Vector.tabulate (k, fn _ => FdSolver.freshVar (st, dom))
                  (* Fix greedy clique vertices to 0 .. lb - 1 *)
                  fun fixClique ([], _) = true
                    | fixClique (u :: us, c) =
                        FdSolver.constrainDomain (st, Vector.sub (vars, u),
                          FdDomain.singleton (IntInf.fromInt c))
                        andalso fixClique (us, c + 1)
                  val ok0 = fixClique (clique, 0)
                  val ok1 =
                    ok0 andalso
                    (if length clique >= 2 then
                       FdSolver.allDistinct (st, List.map (fn u => Vector.sub (vars, u)) clique)
                     else true)
                  val ok2 =
                    ok1 andalso
                    List.all (fn (u, v) =>
                      FdSolver.linear (st, [(1, Vector.sub (vars, u)), (~1, Vector.sub (vars, v))],
                        FdSolver.Neq, 0)) (#edgePairs g)
                  val fdBud = {maxPropSteps = maxSteps, maxSearchNodes = maxNodes}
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
                        handle FdSolver.BudgetExceeded msg =>
                          GraphError.fail (GraphError.BudgetExceeded, msg)
                    in
                      case !solRef of
                        NONE => NONE
                      | SOME sol =>
                          let
                            val arr = Array.array (k, 0)
                            val () = List.app (fn (v, c) => Array.update (arr, v, IntInf.toInt c)) sol
                          in
                            SOME (Array.vector arr)
                          end
                    end
                end

              val fdHitOpt = if k <= 32 then solveWithFd lb else NONE
            in
              case fdHitOpt of
                SOME denseCols =>
                  {
                    numColors = lb,
                    colors = Vector.tabulate (n, fn u =>
                      let val du = Vector.sub (#origToDense g, u)
                      in if du < 0 then ~1 else Vector.sub (denseCols, du) end)
                  }
              | NONE =>
                  let
                    val minPossible = if k <= 32 then lb + 1 else lb
                  in
                    if minPossible >= !ub then
                      {numColors = !ub, colors = !bestFullColors}
                    else
                      (* Iterative DSATUR branch-and-bound *)
                      let
                        val curColor = Array.array (k, ~1)
                        val isCliqueFixed = Array.array (k, false)
                        val () =
                          let
                            fun fixInit ([], _) = ()
                              | fixInit (u :: us, c) =
                                  (Array.update (curColor, u, c);
                                   Array.update (isCliqueFixed, u, true);
                                   fixInit (us, c + 1))
                          in fixInit (clique, 0) end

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

                        (* Pick uncolored vertex with highest saturation degree, tie-break by degree *)
                        fun pickNextVertex () : int * int list =
                          let
                            fun scan (u, bestU, bestSat, bestDeg, bestAvail) =
                              if u >= k then (bestU, bestAvail)
                              else if Array.sub (curColor, u) >= 0 then
                                scan (u + 1, bestU, bestSat, bestDeg, bestAvail)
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
                                    scan (u + 1, u, sat, dv, IntSet.toList used)
                                  else
                                    scan (u + 1, bestU, bestSat, bestDeg, bestAvail)
                                end
                            val (u, usedList) = scan (0, ~1, ~1, ~1, [])
                          in
                            if u < 0 then (~1, [])
                            else
                              let
                                val maxUsed =
                                  Array.foldl (fn (c, acc) => Int.max (c, acc)) ~1 curColor
                                val limitC = Int.min (!ub - 2, maxUsed + 1)
                                val usedSet = IntSet.fromList usedList
                                fun avail (c, acc) =
                                  if c > limitC then List.rev acc
                                  else if IntSet.member (usedSet, c) then avail (c + 1, acc)
                                  else avail (c + 1, c :: acc)
                              in
                                (u, avail (0, []))
                              end
                          end

                        datatype col_frame =
                            ColFrame of {
                              u : int,
                              cands : int list,
                              maxUsedBefore : int,
                              assigned : bool
                            }

                        fun snapshotBest (numC : int) =
                          (ub := numC;
                           bestFullColors := Vector.tabulate (n, fn u =>
                             let val du = Vector.sub (#origToDense g, u)
                             in if du < 0 then ~1 else Array.sub (curColor, du) end))

                        val (u0, cands0) = pickNextVertex ()
                        val initMax = lb - 1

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
                                            val (nextU, nextCands) = pickNextVertex ()
                                          in
                                            if nextU < 0 then
                                              (if newMax + 1 < !ub then snapshotBest (newMax + 1) else ();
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
                        {numColors = !ub, colors = !bestFullColors}
                      end
                  end
            end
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
          (* Collect best edge(s) per ordered pair (u, v) *)
          val bestArc = Array.array (k * k, NONE : (real * edge_id * bool) option)
          val allArcs = DynArray.new (Int.max (8, m), {u = 0, v = 0, w = 0.0, e = 0, undir = false})

          fun considerArc (u, v, w, e, undir) =
            let
              val idx = u * k + v
              val () = DynArray.push (allArcs, {u = u, v = v, w = w, e = e, undir = undir})
            in
              case Array.sub (bestArc, idx) of
                NONE => Array.update (bestArc, idx, SOME (w, e, undir))
              | SOME (bw, _, _) =>
                  if w < bw then Array.update (bestArc, idx, SOME (w, e, undir)) else ()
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
                     if k = 1 then considerArc (0, 0, w, e, not isD) else ()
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
            (case Array.sub (bestArc, 0) of
               NONE => NONE
             | SOME (w, e, _) => SOME {tour = [Vector.sub (denseToOrig, 0)], edges = [e], cost = w})
          else if k = 2 then
            (* Need two distinct edges (0->1) and (1->0) *)
            let
              val na = DynArray.length allArcs
              val best = ref (NONE : (real * edge_id * edge_id) option)
              fun loop01 i =
                if i >= na then ()
                else
                  let val a1 = DynArray.sub (allArcs, i)
                  in
                    if #u a1 = 0 andalso #v a1 = 1 then
                      let
                        fun loop10 j =
                          if j >= na then ()
                          else
                            let val a2 = DynArray.sub (allArcs, j)
                            in
                              if #u a2 = 1 andalso #v a2 = 0 andalso #e a2 <> #e a1 then
                                let val c = #w a1 + #w a2
                                in
                                  case !best of
                                    NONE => best := SOME (c, #e a1, #e a2)
                                  | SOME (bc, _, _) => if c < bc then best := SOME (c, #e a1, #e a2) else ()
                                end
                              else ();
                              loop10 (j + 1)
                            end
                      in loop10 0 end
                    else ();
                    loop01 (i + 1)
                  end
              val () = loop01 0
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
          else if k <= 14 then
            (* Held-Karp DP with fixed start vertex 0 *)
            let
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

              fun getW (u, v) =
                case Array.sub (bestArc, u * k + v) of
                  NONE => Real.posInf
                | SOME (w, _, _) => w

              (* Base case: mask = {i}, path 0 -> (i+1) *)
              val () =
                let
                  fun init i =
                    if i >= numRest then ()
                    else
                      let
                        val m1 = Word.toInt (Word.<< (0w1, Word.fromInt i))
                        val w0 = getW (0, i + 1)
                      in
                        tick ();
                        if Real.isFinite w0 then
                          (Array.update (dp, m1 * numRest + i, w0);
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
                              if Word.andb (wMask, bitL) <> 0w0 then
                                let val curCost = Array.sub (dp, mask * numRest + last)
                                in
                                  if Real.isFinite curCost then
                                    let
                                      fun nxtLoop nxt =
                                        if nxt >= numRest then ()
                                        else
                                          let val bitN = Word.<< (0w1, Word.fromInt nxt)
                                          in
                                            if Word.andb (wMask, bitN) = 0w0 then
                                              let
                                                val () = tick ()
                                                val w = getW (last + 1, nxt + 1)
                                              in
                                                if Real.isFinite w then
                                                  let
                                                    val nMask = Word.toInt (Word.orb (wMask, bitN))
                                                    val idx = nMask * numRest + nxt
                                                    val cand = curCost + w
                                                  in
                                                    if cand < Array.sub (dp, idx) then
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
                                  else ()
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
              val (bestLast, bestCost) =
                let
                  fun scan (last, bL, bC) =
                    if last >= numRest then (bL, bC)
                    else
                      let
                        val c1 = Array.sub (dp, allMask * numRest + last)
                        val wBack = getW (last + 1, 0)
                      in
                        if Real.isFinite c1 andalso Real.isFinite wBack then
                          let val tot = c1 + wBack
                          in if tot < bC then scan (last + 1, last, tot) else scan (last + 1, bL, bC) end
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
                      #2 (valOf (Array.sub (bestArc, u * k + v)))
                    end)
                in
                  SOME {tour = origTour, edges = edgesList, cost = bestCost}
                end
            end
          else
            (* Subtour-elimination cutting-plane ILP via FloatSimplex for k >= 15 *)
            let
              val st = FloatSimplex.create ()
              val arcInfo = DynArray.new (k * k, {u = 0, v = 0, w = 0.0, e = 0, undir = false, var = 0})
              val outVars = Array.array (k, [] : int list)
              val inVars = Array.array (k, [] : int list)
              val varMap = Array.array (k * k, ~1)
              val intVars = ref []
              val objTerms = ref []
              val sBudget = {
                maxPivots = maxPivots,
                maxNodes = maxNodes,
                maxIneqs = Int.max (1000, maxSteps)
              }

              fun assertC (lin, rel) =
                (if not (FloatSimplex.addConstraintWithBudget sBudget (st, lin, rel)) then
                   false
                 else true)
                handle FloatSimplex.BudgetExceeded msg =>
                  GraphError.fail (GraphError.BudgetExceeded, msg)

              (* Create binary arc variables for each valid ordered pair (u, v) *)
              val okBounds = ref true
              val () =
                let
                  fun loopU u =
                    if u >= k then ()
                    else
                      let
                        fun loopV v =
                          if v >= k then ()
                          else
                            (if u <> v then
                               case Array.sub (bestArc, u * k + v) of
                                 NONE => ()
                               | SOME (w, e, undir) =>
                                   let
                                     val vr = FloatSimplex.freshVar st
                                     val () = Array.update (varMap, u * k + v, vr)
                                     val () = intVars := vr :: !intVars
                                     val () = objTerms := (w, vr) :: !objTerms
                                     val () = Array.update (outVars, u, vr :: Array.sub (outVars, u))
                                     val () = Array.update (inVars, v, vr :: Array.sub (inVars, v))
                                     val () = DynArray.push (arcInfo, {u = u, v = v, w = w, e = e, undir = undir, var = vr})
                                     val b1 = assertC (([(1.0, vr)], 0.0), FloatSimplex.Ge)
                                     val b2 = assertC (([(1.0, vr)], ~1.0), FloatSimplex.Le)
                                   in
                                     if not (b1 andalso b2) then okBounds := false else ()
                                   end
                             else ();
                             loopV (v + 1))
                      in
                        loopV 0;
                        loopU (u + 1)
                      end
                in loopU 0 end

              (* Degree = 1 in/out constraints and no undirected 2-cycles *)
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
                        if #undir a andalso #u a < #v a then
                          let val revV = Array.sub (varMap, #v a * k + #u a)
                          in
                            if revV >= 0 then
                              assertC (([(1.0, #var a), (1.0, revV)], ~1.0), FloatSimplex.Le)
                              andalso lp (i + 1)
                            else lp (i + 1)
                          end
                        else lp (i + 1)
                      end
                in lp 0 end
            in
              if not okNo2 then NONE
              else
                let
                  val objLin = (List.rev (!objTerms), 0.0)
                  val allVars = List.rev (!intVars)
                  val varToArc = Array.array (List.length allVars + 1, {u = 0, v = 0, e = 0})
                  val () =
                    let
                      val na = DynArray.length arcInfo
                      fun lp i =
                        if i >= na then ()
                        else
                          let val a = DynArray.sub (arcInfo, i)
                          in Array.update (varToArc, #var a, {u = #u a, v = #v a, e = #e a}); lp (i + 1) end
                    in lp 0 end

                  fun solveLoop step =
                    if step > maxSteps then
                      GraphError.fail (GraphError.BudgetExceeded,
                        "exactTsp exceeded maxSteps " ^ Int.toString maxSteps)
                    else
                      let
                        val solOpt =
                          FloatSimplex.bbInfWithBudget sBudget (st, allVars, objLin, 1.0e~7)
                          handle FloatSimplex.BudgetExceeded msg =>
                            GraphError.fail (GraphError.BudgetExceeded, msg)
                      in
                        case solOpt of
                          NONE => NONE
                        | SOME (cost, assign) =>
                            let
                              val succ = Array.array (k, ~1)
                              val succEdge = Array.array (k, ~1)
                              val () = List.app (fn (vr, vl) =>
                                if vl > 0.5 then
                                  let val {u, v, e} = Array.sub (varToArc, vr)
                                  in Array.update (succ, u, v); Array.update (succEdge, u, e) end
                                else ()) assign
                              (* Find subtours *)
                              val seen = Array.array (k, false)
                              val cycles = ref []
                              fun collectCycles u =
                                if u >= k then ()
                                else if Array.sub (seen, u) then collectCycles (u + 1)
                                else
                                  let
                                    fun walk (x, acc) =
                                      if Array.sub (seen, x) then List.rev acc
                                      else (Array.update (seen, x, true); walk (Array.sub (succ, x), x :: acc))
                                  in
                                    cycles := walk (u, []) :: !cycles;
                                    collectCycles (u + 1)
                                  end
                              val () = collectCycles 0
                            in
                              case !cycles of
                                [singleTour] =>
                                  let
                                    val origTour = List.map (fn u => Vector.sub (denseToOrig, u)) singleTour
                                    val edgesList = List.map (fn u => Array.sub (succEdge, u)) singleTour
                                  in
                                    SOME {tour = origTour, edges = edgesList, cost = cost}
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

  (* ---- 4. Exact Minimum Feedback Arc Set (SCC + Cycle-Cut ILP via FloatSimplex) ---- *)

  fun exactMinFas (lim : GraphLimits.limits) (vw : GraphCsr.view) : fas_result =
    let
      val () = GraphLimits.validate lim
      val eb = #exactBudget lim
      val maxNodes = #maxNodes eb
      val maxSteps = #maxSteps eb
      val maxPivots = #maxPivots eb
      val n = GraphCsr.viewNodeCount vw
      val m = GraphCsr.viewEdgeCount vw

      val selfLoops = ref []
      val selfWeight = ref 0.0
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
                 (selfLoops := e :: !selfLoops;
                  selfWeight := !selfWeight + w)
               else
                 DynArray.push (dirEdges, (u, v, w, e))
             end
           else ();
           validateEdges (e + 1))
      val () = validateEdges 0

      (* Build no-self-loop CSR view for SCC decomposition *)
      val sccRes = GraphTraverse.sccTarjan vw
      val numScc = #count sccRes
      val compOf = #componentOf sccRes
      val comps = #components sccRes

      (* Map SCCs in topological order (Tarjan outputs reverse topological order!) *)
      val totalRemoved = ref (!selfLoops)
      val totalWeight = ref (!selfWeight)

      val sBudget = {
        maxPivots = maxPivots,
        maxNodes = maxNodes,
        maxIneqs = Int.max (1000, maxSteps)
      }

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
              fun gather i =
                if i >= nd then ()
                else
                  let
                    val (u, v, w, e) = DynArray.sub (dirEdges, i)
                    val lu = Array.sub (origToLocal, u)
                    val lv = Array.sub (origToLocal, v)
                  in
                    if lu >= 0 andalso lv >= 0 then
                      DynArray.push (sccEdges, {u = lu, v = lv, w = w, origE = e})
                    else ();
                    gather (i + 1)
                  end
              val () = gather 0

              val mScc = DynArray.length sccEdges
              val sccEdgeList = List.tabulate (mScc, fn i =>
                let val r = DynArray.sub (sccEdges, i)
                in {src = #u r, dst = #v r, weight = #w r, directed = true} end)
              val sccCsr = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = s, edges = sccEdgeList}

              (* Build cycle-cut ILP in FloatSimplex *)
              val st = FloatSimplex.create ()
              fun assertC (lin, rel) =
                (if not (FloatSimplex.addConstraintWithBudget sBudget (st, lin, rel)) then
                   GraphError.fail (GraphError.InvalidArgument, "infeasible FAS ILP")
                 else ())
                handle FloatSimplex.BudgetExceeded msg =>
                  GraphError.fail (GraphError.BudgetExceeded, msg)

              val vars = List.tabulate (mScc, fn _ =>
                let val vr = FloatSimplex.freshVar st
                in
                  assertC (([(1.0, vr)], 0.0), FloatSimplex.Ge);
                  assertC (([(1.0, vr)], ~1.0), FloatSimplex.Le);
                  vr
                end)
              val varVec = Vector.fromList vars
              val objLin = (List.tabulate (mScc, fn i => (#w (DynArray.sub (sccEdges, i)), Vector.sub (varVec, i))), 0.0)

              (* Seed initial cycle cuts for shortest cycle through each edge *)
              val () =
                let
                  val adj = Array.array (s, [] : (int * int) list)
                  fun addA i =
                    if i >= mScc then ()
                    else
                      let val r = DynArray.sub (sccEdges, i)
                      in Array.update (adj, #u r, (#v r, i) :: Array.sub (adj, #u r)); addA (i + 1) end
                  val () = addA 0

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
                                if x = start then (1.0, Vector.sub (varVec, i)) :: acc
                                else
                                  let val ei = Array.sub (parEdge, x)
                                  in collect (Array.sub (parNode, x), (1.0, Vector.sub (varVec, ei)) :: acc) end
                              val terms = collect (goal, [])
                            in
                              assertC ((terms, ~1.0), FloatSimplex.Ge)
                            end
                          else ()
                      in
                        seedEdge (i + 1)
                      end
                in
                  seedEdge 0
                end

              fun solveCutLoop step =
                if step > maxSteps then
                  GraphError.fail (GraphError.BudgetExceeded,
                    "exactMinFas exceeded maxSteps " ^ Int.toString maxSteps)
                else
                  let
                    val solOpt =
                      FloatSimplex.bbInfWithBudget sBudget (st, vars, objLin, 1.0e~7)
                      handle FloatSimplex.BudgetExceeded msg =>
                        GraphError.fail (GraphError.BudgetExceeded, msg)
                  in
                    case solOpt of
                      NONE => GraphError.fail (GraphError.InvalidArgument, "infeasible FAS solution")
                    | SOME (wCost, assign) =>
                        let
                          val keepArr = Array.array (mScc, true)
                          val () = List.app (fn (vr, vl) =>
                            if vl > 0.5 then Array.update (keepArr, vr, false) else ()) assign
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
                                totalRemoved := gatherRemoved (0, !totalRemoved);
                                totalWeight := !totalWeight + wCost
                              end
                          | GraphTraverse.TopoCycle {edges = cycEdges, ...} =>
                              let
                                val terms = List.map (fn ei => (1.0, Vector.sub (varVec, ei))) cycEdges
                              in
                                assertC ((terms, ~1.0), FloatSimplex.Ge);
                                solveCutLoop (step + 1)
                              end
                        end
                  end
            in
              solveCutLoop 1
            end
        end

      val () =
        let
          fun loop i =
            if i >= numScc then ()
            else (solveScc i; loop (i + 1))
        in loop 0 end

      val removedArr = Array.array (m, false)
      val () = List.app (fn e => Array.update (removedArr, e, true)) (!totalRemoved)
      val dagVw = GraphCsr.filterEdges (fn e => not (Array.sub (removedArr, e))) vw
      val topoOrder =
        case GraphTraverse.topoSort dagVw of
          GraphTraverse.TopoOrder ord => ord
        | GraphTraverse.TopoCycle _ =>
            GraphError.fail (GraphError.InvalidArgument, "exactMinFas internal cycle remains")
    in
      {
        order = topoOrder,
        removedEdges = ListSort.sort Int.compare (!totalRemoved),
        removedWeight = !totalWeight
      }
    end
end
