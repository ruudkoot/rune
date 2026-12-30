(* Bipartite and general graph matching: Hopcroft-Karp, Hungarian, Jonker-Volgenant,
   Edmonds' Blossom (cardinality and max-weight), and Gale-Shapley stable matching.

   Implements: GRAPH_MATCH *)
structure GraphMatch :> GRAPH_MATCH =
struct
  type node_id = GraphCsr.node_id
  type edge_id = GraphCsr.edge_id

  type matching_result = {
    size : int,
    totalWeight : real,
    mate : node_id option vector,
    edges : edge_id list
  }

  datatype assign_goal =
      MinimizeCost
    | MaximizeWeight

  type assignment_result = {
    leftSize : int,
    rightSize : int,
    matchedPairs : (int * int) list,
    rightOfLeft : int option vector,
    leftOfRight : int option vector,
    totalCost : real,
    uDual : real vector,
    vDual : real vector
  }

  type blossom_weight_result = {
    matching : matching_result,
    nodeDuals : real vector,
    blossoms : {nodes : node_id list, dual : real} list
  }

  type stable_result = {
    proposerCount : int,
    receiverCount : int,
    pairs : (int * int) list,
    receiverOfProposer : int option vector,
    proposerOfReceiver : int option vector
  }

  fun activeNodesList (vw : GraphCsr.view) : node_id list =
    let
      val n = GraphCsr.viewNodeCount vw
      fun loop (i, acc) =
        if i < 0 then acc
        else if GraphCsr.viewHasNode (vw, i) then loop (i - 1, i :: acc)
        else loop (i - 1, acc)
    in
      loop (n - 1, [])
    end

  fun checkFiniteReal (x : real, msg : string) : unit =
    if not (Real.isFinite x) then
      GraphError.fail (GraphError.InvalidArgument, msg)
    else ()

  (* Build flat undirected adjacency list over visible nodes/edges (excluding self-loops) *)
  fun buildSimpleUndirAdj (vw : GraphCsr.view, checkBipartite : bool)
      : {
          n : int, m : int,
          activeNodes : node_id list,
          head : int array, toNode : int array, edgeId : edge_id array, nextArc : int array,
          side : int array
        } =
    let
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val m = GraphCsr.viewEdgeCount uvw
      val activeNodes = activeNodesList uvw
      val visEdges = DynArray.new (Int.max (16, m), 0)
      val () =
        let
          fun scan e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (uvw, e) then
                 let val (u, v) = GraphCsr.viewEdgeEndpoints (uvw, e)
                 in
                   if u = v then
                     (if checkBipartite then
                        GraphError.fail (GraphError.InvalidArgument,
                          "self-loop makes graph non-bipartite")
                      else ())
                   else DynArray.push (visEdges, e)
                 end
               else ();
               scan (e + 1))
        in scan 0 end
      val k = DynArray.length visEdges
      val numArcs = 2 * k
      val head = Array.array (n, ~1)
      val toNode = Array.array (numArcs, 0)
      val edgeId = Array.array (numArcs, 0)
      val nextArc = Array.array (numArcs, ~1)
      val () =
        let
          fun add i =
            if i >= k then ()
            else
              let
                val e = DynArray.sub (visEdges, i)
                val (u, v) = GraphCsr.viewEdgeEndpoints (uvw, e)
                val a0 = 2 * i
                val a1 = a0 + 1
              in
                Array.update (toNode, a0, v);
                Array.update (edgeId, a0, e);
                Array.update (nextArc, a0, Array.sub (head, u));
                Array.update (head, u, a0);
                Array.update (toNode, a1, u);
                Array.update (edgeId, a1, e);
                Array.update (nextArc, a1, Array.sub (head, v));
                Array.update (head, v, a1);
                add (i + 1)
              end
        in add 0 end
      val side = Array.array (n, ~1)
      val () =
        if checkBipartite then
          let
            val q = Array.array (n, 0)
            fun bfsFrom start =
              let
                val () = Array.update (side, start, 0)
                val () = Array.update (q, 0, start)
                val tail = ref 1
                fun loop h =
                  if h >= !tail then ()
                  else
                    let
                      val u = Array.sub (q, h)
                      val su = Array.sub (side, u)
                      val svNew = 1 - su
                      fun scan a =
                        if a < 0 then ()
                        else
                          let
                            val v = Array.sub (toNode, a)
                            val sv = Array.sub (side, v)
                          in
                            if sv < 0 then
                              (Array.update (side, v, svNew);
                               Array.update (q, !tail, v);
                               tail := !tail + 1)
                            else if sv = su then
                              GraphError.fail (GraphError.InvalidArgument,
                                "graph contains an odd cycle and is not bipartite")
                            else ();
                            scan (Array.sub (nextArc, a))
                          end
                    in
                      scan (Array.sub (head, u));
                      loop (h + 1)
                    end
              in
                loop 0
              end
          in
            List.app (fn u =>
              if Array.sub (side, u) < 0 then bfsFrom u else ()) activeNodes
          end
        else ()
    in
      {
        n = n, m = m, activeNodes = activeNodes,
        head = head, toNode = toNode, edgeId = edgeId, nextArc = nextArc,
        side = side
      }
    end

  fun buildMatchingResult (vw : GraphCsr.view, n : int,
                           mate : int array, mateEdge : int array) : matching_result =
    let
      val mateVec = Vector.tabulate (n, fn u =>
        let val v = Array.sub (mate, u)
        in if v < 0 then NONE else SOME v end)
      val edgesRev = ref []
      val totalW = ref 0.0
      val cnt = ref 0
      val () =
        let
          fun loop u =
            if u >= n then ()
            else
              let val v = Array.sub (mate, u)
              in
                if v > u then
                  let val e = Array.sub (mateEdge, u)
                  in
                    edgesRev := e :: !edgesRev;
                    totalW := !totalW + GraphCsr.viewEdgeWeight (vw, e);
                    cnt := !cnt + 1
                  end
                else ();
                loop (u + 1)
              end
        in loop 0 end
    in
      {
        size = !cnt,
        totalWeight = !totalW,
        mate = mateVec,
        edges = ListSort.sort Int.compare (!edgesRev)
      }
    end

  (* ---- Hopcroft-Karp O(E sqrt V) iterative bipartite max-cardinality ---- *)

  fun hopcroftKarp (vw : GraphCsr.view) : matching_result =
    let
      val {n, activeNodes, head, toNode, edgeId, nextArc, side, ...} =
        buildSimpleUndirAdj (vw, true)
      val leftNodes = List.filter (fn u => Array.sub (side, u) = 0) activeNodes
      val mate = Array.array (n, ~1)
      val mateEdge = Array.array (n, ~1)
      val dist = Array.array (n, 0)
      val curArc = Array.array (n, ~1)
      val q = Array.array (n, 0)
      val inf = n + 5

      (* Iterative DFS stacks *)
      val stkU = Array.array (n, 0)
      val stkV = Array.array (n, ~1)
      val stkE = Array.array (n, ~1)

      fun bfs () : int =
        let
          val tail = ref 0
          val () = List.app (fn u =>
            if Array.sub (mate, u) < 0 then
              (Array.update (dist, u, 0);
               Array.update (q, !tail, u);
               tail := !tail + 1)
            else
              Array.update (dist, u, inf)) leftNodes
          val foundDist = ref inf
          fun loop h =
            if h >= !tail then ()
            else
              let
                val u = Array.sub (q, h)
                val du = Array.sub (dist, u)
              in
                if du < !foundDist then
                  let
                    fun scan a =
                      if a < 0 then ()
                      else
                        let
                          val v = Array.sub (toNode, a)
                          val mv = Array.sub (mate, v)
                        in
                          if mv < 0 then
                            (if du + 1 < !foundDist then foundDist := du + 1 else ())
                          else if Array.sub (dist, mv) = inf then
                            (Array.update (dist, mv, du + 1);
                             Array.update (q, !tail, mv);
                             tail := !tail + 1)
                          else ();
                          scan (Array.sub (nextArc, a))
                        end
                  in
                    scan (Array.sub (head, u))
                  end
                else ();
                loop (h + 1)
              end
          val () = loop 0
        in
          !foundDist
        end

      fun dfsIter (startU : int, foundDist : int) : bool =
        let
          val sp = ref 1
          val () =
            (Array.update (stkU, 0, startU);
             Array.update (stkV, 0, ~1);
             Array.update (stkE, 0, ~1))
          fun loop () =
            if !sp <= 0 then false
            else
              let
                val top = !sp - 1
                val u = Array.sub (stkU, top)
                val du = Array.sub (dist, u)
                fun nextValid a =
                  if a < 0 then ~1
                  else
                    let
                      val v = Array.sub (toNode, a)
                      val mv = Array.sub (mate, v)
                    in
                      if mv < 0 then
                        (if du + 1 = foundDist then a else nextValid (Array.sub (nextArc, a)))
                      else if Array.sub (dist, mv) = du + 1 then a
                      else nextValid (Array.sub (nextArc, a))
                    end
                val a = nextValid (Array.sub (curArc, u))
              in
                if a < 0 then
                  (Array.update (curArc, u, ~1);
                   Array.update (dist, u, inf);
                   sp := top;
                   loop ())
                else
                  let
                    val () = Array.update (curArc, u, Array.sub (nextArc, a))
                    val v = Array.sub (toNode, a)
                    val e = Array.sub (edgeId, a)
                    val mv = Array.sub (mate, v)
                  in
                    if mv < 0 then
                      (* Augment path along stack + (u, v, e) *)
                      let
                        fun aug k =
                          if k >= top then ()
                          else
                            let
                              val uk = Array.sub (stkU, k)
                              val vk1 = Array.sub (stkV, k + 1)
                              val ek1 = Array.sub (stkE, k + 1)
                            in
                              Array.update (mate, uk, vk1);
                              Array.update (mate, vk1, uk);
                              Array.update (mateEdge, uk, ek1);
                              Array.update (mateEdge, vk1, ek1);
                              aug (k + 1)
                            end
                      in
                        aug 0;
                        Array.update (mate, u, v);
                        Array.update (mate, v, u);
                        Array.update (mateEdge, u, e);
                        Array.update (mateEdge, v, e);
                        true
                      end
                    else
                      (Array.update (stkU, !sp, mv);
                       Array.update (stkV, !sp, v);
                       Array.update (stkE, !sp, e);
                       sp := !sp + 1;
                       loop ())
                  end
              end
        in
          loop ()
        end

      fun phases () =
        let val fd = bfs ()
        in
          if fd >= inf then ()
          else
            (List.app (fn u => Array.update (curArc, u, Array.sub (head, u))) leftNodes;
             List.app (fn u =>
               if Array.sub (mate, u) < 0 then ignore (dfsIter (u, fd))
               else ()) leftNodes;
             phases ())
        end

      val () = phases ()
    in
      buildMatchingResult (vw, n, mate, mateEdge)
    end

  (* ---- Bipartite Assignment: Matrix validation and goal/transpose wrappers ---- *)

  fun validateRectMatrix (mat : real vector vector) : int * int =
    let val r = Vector.length mat
    in
      if r = 0 then (0, 0)
      else
        let
          val c = Vector.length (Vector.sub (mat, 0))
          fun chkRow i =
            if i >= r then ()
            else
              let val row = Vector.sub (mat, i)
              in
                if Vector.length row <> c then
                  GraphError.fail (GraphError.InvalidArgument, "assignment matrix is ragged")
                else
                  let
                    fun chkCol j =
                      if j >= c then ()
                      else (checkFiniteReal (Vector.sub (row, j), "non-finite matrix entry");
                            chkCol (j + 1))
                  in chkCol 0 end;
                chkRow (i + 1)
              end
          val () = chkRow 0
        in
          (r, c)
        end
    end

  fun runAssignment (solveMinRect : int * int * (int * int -> real) ->
                       {rowSol : int array, colSol : int array, u : real array, v : real array})
                    (goal : assign_goal)
                    (mat : real vector vector) : assignment_result =
    let val (nRows, nCols) = validateRectMatrix mat
    in
      if nRows = 0 orelse nCols = 0 then
        {
          leftSize = nRows,
          rightSize = nCols,
          matchedPairs = [],
          rightOfLeft = Vector.tabulate (nRows, fn _ => NONE),
          leftOfRight = Vector.tabulate (nCols, fn _ => NONE),
          totalCost = 0.0,
          uDual = Vector.tabulate (nRows, fn _ => 0.0),
          vDual = Vector.tabulate (nCols, fn _ => 0.0)
        }
      else
        let
          val sign = case goal of MinimizeCost => 1.0 | MaximizeWeight => ~1.0
          val transposed = nRows > nCols
          val (n, m) = if transposed then (nCols, nRows) else (nRows, nCols)
          fun costAt (i, j) =
            let val raw =
              if transposed then Vector.sub (Vector.sub (mat, j), i)
              else Vector.sub (Vector.sub (mat, i), j)
            in sign * raw end
          val {rowSol, colSol, u, v} = solveMinRect (n, m, costAt)
          val (rSolFinal, cSolFinal, uFinal, vFinal) =
            if transposed then (colSol, rowSol, v, u)
            else (rowSol, colSol, u, v)
          val pairsRev = ref []
          val total = ref 0.0
          val () =
            let
              fun collect i =
                if i >= nRows then ()
                else
                  let val j = Array.sub (rSolFinal, i)
                  in
                    if j >= 0 then
                      (pairsRev := (i, j) :: !pairsRev;
                       total := !total + Vector.sub (Vector.sub (mat, i), j))
                    else ();
                    collect (i + 1)
                  end
            in collect 0 end
        in
          {
            leftSize = nRows,
            rightSize = nCols,
            matchedPairs = List.rev (!pairsRev),
            rightOfLeft = Vector.tabulate (nRows, fn i =>
              let val j = Array.sub (rSolFinal, i)
              in if j < 0 then NONE else SOME j end),
            leftOfRight = Vector.tabulate (nCols, fn j =>
              let val i = Array.sub (cSolFinal, j)
              in if i < 0 then NONE else SOME i end),
            totalCost = !total,
            uDual = Vector.tabulate (nRows, fn i => sign * Array.sub (uFinal, i)),
            vDual = Vector.tabulate (nCols, fn j => sign * Array.sub (vFinal, j))
          }
        end
    end

  (* ---- Hungarian O(n^2 m) ---- *)

  fun hungarianMinRect (n : int, m : int, costAt : int * int -> real) =
    let
      (* 1-based arrays u[0..n], v[0..m], p[0..m], way[0..m] *)
      val u = Array.array (n + 1, 0.0)
      val v = Array.array (m + 1, 0.0)
      val p = Array.array (m + 1, 0)
      val way = Array.array (m + 1, 0)
      val minv = Array.array (m + 1, Real.posInf)
      val used = Array.array (m + 1, false)

      fun solveRow i =
        if i > n then ()
        else
          let
            val () = Array.update (p, 0, i)
            val () = Array.modify (fn _ => Real.posInf) minv
            val () = Array.modify (fn _ => false) used
            fun step j0 =
              let
                val () = Array.update (used, j0, true)
                val i0 = Array.sub (p, j0)
                val ui0 = Array.sub (u, i0)
                val deltaRef = ref Real.posInf
                val j1Ref = ref 0
                fun scan j =
                  if j > m then ()
                  else
                    (if not (Array.sub (used, j)) then
                       let
                         val cur = costAt (i0 - 1, j - 1) - ui0 - Array.sub (v, j)
                       in
                         if cur < Array.sub (minv, j) then
                           (Array.update (minv, j, cur);
                            Array.update (way, j, j0))
                         else ();
                         if Array.sub (minv, j) < !deltaRef then
                           (deltaRef := Array.sub (minv, j);
                            j1Ref := j)
                         else ()
                       end
                     else ();
                     scan (j + 1))
                val () = scan 1
                val delta = !deltaRef
                val j1 = !j1Ref
                fun upd j =
                  if j > m then ()
                  else
                    (if Array.sub (used, j) then
                       let val pj = Array.sub (p, j)
                       in
                         Array.update (u, pj, Array.sub (u, pj) + delta);
                         Array.update (v, j, Array.sub (v, j) - delta)
                       end
                     else
                       Array.update (minv, j, Array.sub (minv, j) - delta);
                     upd (j + 1))
                val () = upd 0
              in
                if Array.sub (p, j1) = 0 then j1 else step j1
              end
            val jEnd = step 0
            fun aug j1 =
              let val j0 = Array.sub (way, j1)
              in
                Array.update (p, j1, Array.sub (p, j0));
                if j0 = 0 then () else aug j0
              end
            val () = aug jEnd
          in
            solveRow (i + 1)
          end

      val () = solveRow 1
      val rowSol = Array.array (n, ~1)
      val colSol = Array.array (m, ~1)
      val () =
        let
          fun fill j =
            if j > m then ()
            else
              let val i = Array.sub (p, j)
              in
                if i > 0 then
                  (Array.update (rowSol, i - 1, j - 1);
                   Array.update (colSol, j - 1, i - 1))
                else ();
                fill (j + 1)
              end
        in fill 1 end
      val uOut = Array.tabulate (n, fn i => Array.sub (u, i + 1))
      val vOut = Array.tabulate (m, fn j => Array.sub (v, j + 1))
    in
      {rowSol = rowSol, colSol = colSol, u = uOut, v = vOut}
    end

  fun hungarian goal mat = runAssignment hungarianMinRect goal mat

  (* ---- Jonker-Volgenant (LAPJV) ---- *)

  fun jvMinRect (n : int, m : int, costAt : int * int -> real) =
    let
      val rowSol = Array.array (n, ~1)
      val colSol = Array.array (m, ~1)
      val u = Array.array (n, 0.0)
      val v = Array.array (m, 0.0)
      val matches = Array.array (m, 0)
      val maxCostAbs =
        let
          val mx = ref 0.0
          fun r i =
            if i >= n then ()
            else
              (let fun c j =
                 if j >= m then ()
                 else (mx := Real.max (!mx, Real.abs (costAt (i, j))); c (j + 1))
               in c 0 end;
               r (i + 1))
        in r 0; !mx end
      val eps = if maxCostAbs <= 0.0 then 0.0 else 1.0e~12 * maxCostAbs
      val freeRows = DynArray.new (n, 0)
    in
      if n = m then
        (* Full 4-phase LAPJV for square n x n *)
        let
          (* Phase 1: Column reduction *)
          val () =
            let
              fun colRed j =
                if j < 0 then ()
                else
                  let
                    fun findMin (i, bestI, bestV) =
                      if i >= n then (bestI, bestV)
                      else
                        let val cv = costAt (i, j)
                        in
                          if cv < bestV then findMin (i + 1, i, cv)
                          else findMin (i + 1, bestI, bestV)
                        end
                    val (iMin, minV) = findMin (1, 0, costAt (0, j))
                  in
                    Array.update (v, j, minV);
                    Array.update (matches, iMin, Array.sub (matches, iMin) + 1);
                    if Array.sub (matches, iMin) = 1 then
                      (Array.update (rowSol, iMin, j);
                       Array.update (colSol, j, iMin))
                    else
                      Array.update (colSol, j, ~1);
                    colRed (j - 1)
                  end
            in colRed (n - 1) end

          (* Phase 2: Reduction transfer *)
          val () =
            let
              fun scanRows i =
                if i >= n then ()
                else
                  let val cnt = Array.sub (matches, i)
                  in
                    if cnt = 0 then DynArray.push (freeRows, i)
                    else if cnt = 1 andalso n > 1 then
                      let
                        val j1 = Array.sub (rowSol, i)
                        val min2 =
                          let
                            fun f (j, mn) =
                              if j >= n then mn
                              else if j = j1 then f (j + 1, mn)
                              else
                                let val red = costAt (i, j) - Array.sub (v, j)
                                in f (j + 1, if red < mn then red else mn) end
                          in f (0, Real.posInf) end
                      in
                        Array.update (v, j1, Array.sub (v, j1) - (min2 - (costAt (i, j1) - Array.sub (v, j1))))
                      end
                    else ();
                    scanRows (i + 1)
                  end
            in scanRows 0 end

          (* Phase 3: Augmenting row reduction (2 passes) *)
          val () =
            let
              fun arrPass () =
                let
                  val kRef = ref 0
                  val oldLen = DynArray.length freeRows
                  val nextFree = DynArray.new (oldLen, 0)
                  val steps = ref 0
                  val maxSteps = 4 * n + 16
                  fun proc () =
                    if !kRef >= oldLen then ()
                    else
                      let
                        val () = steps := !steps + 1
                        val i = DynArray.sub (freeRows, !kRef)
                        val () = kRef := !kRef + 1
                        fun findTwo (j, u1, u2, j1, j2) =
                          if j >= n then (u1, u2, j1, j2)
                          else
                            let val h = costAt (i, j) - Array.sub (v, j)
                            in
                              if h < u2 then
                                if h >= u1 then findTwo (j + 1, u1, h, j1, j)
                                else findTwo (j + 1, h, u1, j, j1)
                              else findTwo (j + 1, u1, u2, j1, j2)
                            end
                        val (u1, u2, j1, j2) =
                          let
                            val h0 = costAt (i, 0) - Array.sub (v, 0)
                          in
                            if n = 1 then (h0, h0, 0, 0)
                            else findTwo (1, h0, Real.posInf, 0, 0)
                          end
                        val i0 = Array.sub (colSol, j1)
                      in
                        if u1 < u2 - eps then
                          Array.update (v, j1, Array.sub (v, j1) - (u2 - u1))
                        else ();
                        let
                          val jSel = if i0 >= 0 andalso u1 >= u2 - eps then j2 else j1
                          val iOld = Array.sub (colSol, jSel)
                        in
                          if iOld >= 0 then
                            if u1 < u2 - eps andalso !steps < maxSteps then
                              (DynArray.update (freeRows, !kRef - 1, iOld);
                               kRef := !kRef - 1)
                            else
                              DynArray.push (nextFree, iOld)
                          else ();
                          Array.update (rowSol, i, jSel);
                          Array.update (colSol, jSel, i);
                          proc ()
                        end
                      end
                  val () = proc ()
                  val () = DynArray.clear freeRows
                  val () = DynArray.app (fn x => DynArray.push (freeRows, x)) nextFree
                in () end
            in
              arrPass ();
              arrPass ()
            end
        in () end
      else
        (* Rectangular n < m: row reduction + greedy tight assignment *)
        let
          fun rowRed i =
            if i >= n then ()
            else
              let
                fun minCol (j, mn) =
                  if j >= m then mn
                  else minCol (j + 1, Real.min (mn, costAt (i, j)))
                val mn = minCol (0, Real.posInf)
                fun pickTight j =
                  if j >= m then false
                  else if Array.sub (colSol, j) < 0 andalso costAt (i, j) <= mn + eps then
                    (Array.update (rowSol, i, j);
                     Array.update (colSol, j, i);
                     true)
                  else pickTight (j + 1)
              in
                if not (pickTight 0) then DynArray.push (freeRows, i) else ();
                rowRed (i + 1)
              end
        in
          rowRed 0
        end;

      (* Phase 4: Shortest Augmenting Path *)
      let
        val d = Array.array (m, 0.0)
        val pred = Array.array (m, 0)
        val colList = Array.tabulate (m, fn j => j)
        val freeCnt = DynArray.length freeRows

        fun augRow idx =
          if idx >= freeCnt then ()
          else
            let
              val f = DynArray.sub (freeRows, idx)
              val () =
                let
                  fun init j =
                    if j >= m then ()
                    else
                      (Array.update (d, j, costAt (f, j) - Array.sub (v, j));
                       Array.update (pred, j, f);
                       Array.update (colList, j, j);
                       init (j + 1))
                in init 0 end
              val low = ref 0
              val up = ref 0
              val minRef = ref 0.0
              val endCol = ref ~1

              fun sapLoop () =
                if !endCol >= 0 then ()
                else
                  let
                    val () =
                    if !up = !low then
                      let
                        val last = !low
                        fun findMin (k, mn) =
                          if k >= m then mn
                          else
                            let val dk = Array.sub (d, Array.sub (colList, k))
                            in findMin (k + 1, if dk < mn then dk else mn) end
                        val mn = findMin (last, Real.posInf)
                        val () = minRef := mn
                        fun gather k =
                          if k >= m then ()
                          else
                            let val j = Array.sub (colList, k)
                            in
                              if Array.sub (d, j) <= mn + eps then
                                if Array.sub (colSol, j) < 0 then
                                  endCol := j
                                else
                                  (Array.update (colList, k, Array.sub (colList, !up));
                                   Array.update (colList, !up, j);
                                   up := !up + 1;
                                   gather (k + 1))
                              else gather (k + 1)
                            end
                      in
                        gather last
                      end
                    else ()
                  in
                    if !endCol >= 0 then ()
                    else
                      let
                        val j1 = Array.sub (colList, !low)
                        val () = low := !low + 1
                        val i = Array.sub (colSol, j1)
                        val h = costAt (i, j1) - Array.sub (v, j1) - !minRef
                        fun relax k =
                          if k >= m orelse !endCol >= 0 then ()
                          else
                            let
                              val j2 = Array.sub (colList, k)
                              val v2 = costAt (i, j2) - Array.sub (v, j2) - h
                            in
                              if v2 < Array.sub (d, j2) - eps then
                                (Array.update (pred, j2, i);
                                 if v2 <= !minRef + eps then
                                   if Array.sub (colSol, j2) < 0 then
                                     endCol := j2
                                   else
                                     (Array.update (d, j2, v2);
                                      Array.update (colList, k, Array.sub (colList, !up));
                                      Array.update (colList, !up, j2);
                                      up := !up + 1)
                                 else Array.update (d, j2, v2))
                              else ();
                              relax (k + 1)
                            end
                      in
                        relax (!up);
                        sapLoop ()
                      end
                  end

              val () = sapLoop ()
              val mn = !minRef
              val () =
                let
                  fun updV k =
                    if k >= !low then ()
                    else
                      let val j = Array.sub (colList, k)
                      in
                        Array.update (v, j, Array.sub (v, j) + Array.sub (d, j) - mn);
                        updV (k + 1)
                      end
                in updV 0 end

              fun augBack j =
                let
                  val i = Array.sub (pred, j)
                  val prevJ = Array.sub (rowSol, i)
                in
                  Array.update (colSol, j, i);
                  Array.update (rowSol, i, j);
                  if i = f then () else augBack prevJ
                end
            in
              augBack (!endCol);
              augRow (idx + 1)
            end
        val () = augRow 0

        (* Compute primal-dual row potentials u[i] = costAt(i, rowSol[i]) - v[rowSol[i]] *)
        val () =
          let
            fun compU i =
              if i >= n then ()
              else
                let val j = Array.sub (rowSol, i)
                in
                  Array.update (u, i, costAt (i, j) - Array.sub (v, j));
                  compU (i + 1)
                end
          in compU 0 end
      in
        {rowSol = rowSol, colSol = colSol, u = u, v = v}
      end
    end

  fun jonkerVolgenant goal mat = runAssignment jvMinRect goal mat

  (* ---- Sparse bipartite max-weight and min-cost max-cardinality via Min-Cost Flow ---- *)

  fun bipartiteFlowSolve (vw : GraphCsr.view, maxCard : bool) : matching_result =
    let
      val {n, m, activeNodes, head, toNode, edgeId, nextArc, side, ...} =
        buildSimpleUndirAdj (vw, true)
      val leftNodes = List.filter (fn u => Array.sub (side, u) = 0) activeNodes
      val rightNodes = List.filter (fn u => Array.sub (side, u) = 1) activeNodes
      val maxK =
        if maxCard then #size (hopcroftKarp vw)
        else length leftNodes
    in
      if maxK = 0 then
        {
          size = 0,
          totalWeight = 0.0,
          mate = Vector.tabulate (n, fn _ => NONE),
          edges = []
        }
      else
        let
          (* Build directed flow graph:
             nodes: 0 .. n - 1, S = n, T = n + 1 *)
          val sNode = n
          val tNode = n + 1
          val edgeSpecs = DynArray.new (n + m + 16, {src = 0, dst = 0, weight = 0.0, directed = true})
          val capsDyn = DynArray.new (n + m + 16, 1.0)
          val costsDyn = DynArray.new (n + m + 16, 0.0)
          val origEdgeDyn = DynArray.new (m + 16, ~1)

          fun addArc (u, v, cap, cost, origE) =
            (DynArray.push (edgeSpecs, {src = u, dst = v, weight = cap, directed = true});
             DynArray.push (capsDyn, cap);
             DynArray.push (costsDyn, cost);
             DynArray.push (origEdgeDyn, origE))

          val () = List.app (fn u =>
            (addArc (sNode, u, 1.0, 0.0, ~1);
             if not maxCard then addArc (u, tNode, 1.0, 0.0, ~1) else ();
             let
               fun scan a =
                 if a < 0 then ()
                 else
                   let
                     val v = Array.sub (toNode, a)
                     val e = Array.sub (edgeId, a)
                     val w = GraphCsr.viewEdgeWeight (vw, e)
                     val () = checkFiniteReal (w, "non-finite edge weight")
                   in
                     if maxCard then
                       addArc (u, v, 1.0, w, e)
                     else if w > 0.0 then
                       addArc (u, v, 1.0, ~w, e)
                     else ();
                     scan (Array.sub (nextArc, a))
                   end
             in scan (Array.sub (head, u)) end)) leftNodes
          val () = List.app (fn v => addArc (v, tNode, 1.0, 0.0, ~1)) rightNodes

          val fCsr = GraphCsr.fromEdges {
            direction = GraphCsr.Directed,
            nodeCount = n + 2,
            edges = DynArray.toList edgeSpecs
          }
          val supply = Array.array (n + 2, 0.0)
          val () = Array.update (supply, sNode, Real.fromInt maxK)
          val () = Array.update (supply, tNode, ~(Real.fromInt maxK))

          val mcfRes = GraphFlow.minCostFlowSsp {
            graph = GraphCsr.fullView fCsr,
            supply = Array.vector supply,
            lower = NONE,
            capacity = DynArray.toVector capsDyn,
            cost = DynArray.toVector costsDyn
          }
          val mate = Array.array (n, ~1)
          val mateEdge = Array.array (n, ~1)
          val flows = #edgeFlows mcfRes
          val numF = GraphCsr.edgeCount fCsr
          val () =
            let
              fun collect i =
                if i >= numF then ()
                else
                  let
                    val origE = DynArray.sub (origEdgeDyn, i)
                  in
                    if origE >= 0 andalso Vector.sub (flows, i) > 0.5 then
                      let val (u, v) = GraphCsr.edgeEndpoints (fCsr, i)
                      in
                        Array.update (mate, u, v);
                        Array.update (mate, v, u);
                        Array.update (mateEdge, u, origE);
                        Array.update (mateEdge, v, origE)
                      end
                    else ();
                    collect (i + 1)
                  end
            in collect 0 end
        in
          buildMatchingResult (vw, n, mate, mateEdge)
        end
    end

  fun bipartiteMaxWeightMatching vw = bipartiteFlowSolve (vw, false)
  fun bipartiteMinCostMatching vw = bipartiteFlowSolve (vw, true)

  (* ---- Edmonds' Blossom cardinality matching (iterative with bridge tracking) ---- *)

  fun blossomCardinality (vw : GraphCsr.view) : matching_result =
    let
      val {n, activeNodes, head, toNode, edgeId, nextArc, ...} =
        buildSimpleUndirAdj (vw, false)
      val mate = Array.array (n, ~1)
      val mateEdge = Array.array (n, ~1)
      val state = Array.array (n, 0) (* 0=unvisited, 1=EVEN, 2=ODD *)
      val parent = Array.array (n, ~1)
      val parentEdge = Array.array (n, ~1)
      val bridge = Array.array (n, (NONE : (int * int * edge_id) option))
      val dsuP = Array.array (n, 0)
      val dsuRank = Array.array (n, 0)
      val realBase = Array.array (n, 0)
      val lcaStamp = Array.array (n, 0)
      val lcaId = ref 0
      val q = Array.array (n, 0)
      val qHead = ref 0
      val qTail = ref 0

      fun dsuFind x0 =
        let
          fun loop x =
            let val px = Array.sub (dsuP, x)
            in
              if px = x then x
              else
                let val ppx = Array.sub (dsuP, px)
                in Array.update (dsuP, x, ppx); loop ppx end
            end
        in loop x0 end

      fun findBase u = Array.sub (realBase, dsuFind u)

      fun unionInto (a0, b0, newBase) =
        let
          val ra = dsuFind a0
          val rb = dsuFind b0
        in
          if ra = rb then Array.update (realBase, ra, newBase)
          else
            let
              val rka = Array.sub (dsuRank, ra)
              val rkb = Array.sub (dsuRank, rb)
            in
              if rka < rkb then
                (Array.update (dsuP, ra, rb);
                 Array.update (realBase, rb, newBase))
              else if rka > rkb then
                (Array.update (dsuP, rb, ra);
                 Array.update (realBase, ra, newBase))
              else
                (Array.update (dsuP, rb, ra);
                 Array.update (dsuRank, ra, rka + 1);
                 Array.update (realBase, ra, newBase))
            end
        end

      fun lca (u0 : int, v0 : int) : int =
        let
          val () = lcaId := !lcaId + 1
          val sid = !lcaId
          fun stepUp x =
            let val mx = Array.sub (mate, x)
            in
              if mx < 0 then ~1
              else findBase (Array.sub (parent, mx))
            end
          fun loop (u, v) =
            let
              val foundU =
                if u < 0 then ~1
                else if Array.sub (lcaStamp, u) = sid then u
                else (Array.update (lcaStamp, u, sid); ~1)
            in
              if foundU >= 0 then foundU
              else
                let
                  val foundV =
                    if v < 0 then ~1
                    else if Array.sub (lcaStamp, v) = sid then v
                    else (Array.update (lcaStamp, v, sid); ~1)
                in
                  if foundV >= 0 then foundV
                  else loop (if u >= 0 then stepUp u else ~1,
                             if v >= 0 then stepUp v else ~1)
                end
            end
        in
          loop (findBase u0, findBase v0)
        end

      fun contractSide (startNode : int, b : int, bx : int, by : int, eBridge : edge_id) =
        let
          fun loop x0 =
            let val x = findBase x0
            in
              if x = b then ()
              else
                let
                  val m = Array.sub (mate, x)
                  val pm = Array.sub (parent, m)
                  val nextX = findBase pm
                in
                  if Array.sub (state, m) <> 1 then
                    (Array.update (state, m, 1);
                     Array.update (bridge, m, SOME (bx, by, eBridge));
                     Array.update (q, !qTail, m);
                     qTail := !qTail + 1)
                  else ();
                  unionInto (x, b, b);
                  unionInto (m, b, b);
                  loop nextX
                end
            end
        in
          loop startNode
        end

      (* Iterative alternating path expansion and mate flipping *)
      datatype exp_task =
          Expand of bool * int * int   (* fwd, v, target *)
        | EmitEdge of int * int * edge_id * bool (* u, v, e, isMatchEdge *)

      val taskStk = DynArray.new (64, EmitEdge (0, 0, 0, false))
      val augEdges = DynArray.new (64, (0, 0, 0))

      fun augment (u : int, v : int, eUV : edge_id, root : int) : unit =
        let
          val () = DynArray.clear taskStk
          val () = DynArray.clear augEdges
          val () = DynArray.push (augEdges, (u, v, eUV))
          val () = DynArray.push (taskStk, Expand (true, u, root))
          fun run () =
            case DynArray.pop taskStk of
              NONE => ()
            | SOME (EmitEdge (a, b, e, true)) =>
                run () (* matched edges become unmatched; we only record newly matched edges *)
            | SOME (EmitEdge (a, b, e, false)) =>
                (DynArray.push (augEdges, (a, b, e)); run ())
            | SOME (Expand (fwd, cur0, tgt)) =>
                if cur0 = tgt then run ()
                else
                  case Array.sub (bridge, cur0) of
                    NONE =>
                      let
                        val m = Array.sub (mate, cur0)
                        val p = Array.sub (parent, m)
                        val ep = Array.sub (parentEdge, m)
                      in
                        if fwd then
                          (DynArray.push (taskStk, Expand (true, p, tgt));
                           DynArray.push (taskStk, EmitEdge (m, p, ep, false)))
                        else
                          (DynArray.push (taskStk, EmitEdge (p, m, ep, false));
                           DynArray.push (taskStk, Expand (false, p, tgt)));
                        run ()
                      end
                  | SOME (bx, by, eb) =>
                      let
                        val mv = Array.sub (mate, cur0)
                      in
                        if fwd then
                          (DynArray.push (taskStk, Expand (true, by, tgt));
                           DynArray.push (taskStk, EmitEdge (bx, by, eb, false));
                           DynArray.push (taskStk, Expand (false, bx, mv)))
                        else
                          (DynArray.push (taskStk, Expand (true, bx, mv));
                           DynArray.push (taskStk, EmitEdge (by, bx, eb, false));
                           DynArray.push (taskStk, Expand (false, by, tgt)));
                        run ()
                      end
          val () = run ()
          val numNew = DynArray.length augEdges
          fun apply i =
            if i >= numNew then ()
            else
              let val (a, b, e) = DynArray.sub (augEdges, i)
              in
                Array.update (mate, a, b);
                Array.update (mate, b, a);
                Array.update (mateEdge, a, e);
                Array.update (mateEdge, b, e);
                apply (i + 1)
              end
        in
          apply 0
        end

      fun searchFrom (root : int) : unit =
        let
          val () = List.app (fn u =>
            (Array.update (state, u, 0);
             Array.update (parent, u, ~1);
             Array.update (parentEdge, u, ~1);
             Array.update (bridge, u, NONE);
             Array.update (dsuP, u, u);
             Array.update (dsuRank, u, 0);
             Array.update (realBase, u, u))) activeNodes
          val () = Array.update (state, root, 1)
          val () = (qHead := 0; qTail := 1; Array.update (q, 0, root))

          fun bfs () =
            if !qHead >= !qTail then ()
            else
              let
                val u = Array.sub (q, !qHead)
                val () = qHead := !qHead + 1
                val augDone = ref false
                fun scan a =
                  if a < 0 orelse !augDone then ()
                  else
                    let
                      val v = Array.sub (toNode, a)
                      val e = Array.sub (edgeId, a)
                    in
                      if findBase u = findBase v orelse Array.sub (mate, u) = v then ()
                      else
                        case Array.sub (state, v) of
                          0 =>
                            (Array.update (state, v, 2);
                             Array.update (parent, v, u);
                             Array.update (parentEdge, v, e);
                             let val mv = Array.sub (mate, v)
                             in
                               if mv < 0 then
                                 (augment (u, v, e, root);
                                  augDone := true)
                               else
                                 (Array.update (state, mv, 1);
                                  Array.update (q, !qTail, mv);
                                  qTail := !qTail + 1)
                             end)
                        | 1 =>
                            let val b = lca (u, v)
                            in
                              contractSide (u, b, u, v, e);
                              contractSide (v, b, v, u, e)
                            end
                        | _ => ();
                      scan (Array.sub (nextArc, a))
                    end
              in
                scan (Array.sub (head, u));
                if !augDone then () else bfs ()
              end
        in
          bfs ()
        end

      val () = List.app (fn u =>
        if Array.sub (mate, u) < 0 then searchFrom u else ()) activeNodes
    in
      buildMatchingResult (vw, n, mate, mateEdge)
    end

  (* ---- Edmonds' Primal-Dual Blossom Max-Weight Matching (Van Rantwijk, iterative) ---- *)

  fun blossomMaxWeight (vw : GraphCsr.view) : blossom_weight_result =
    let
      val uvw = GraphCsr.undirectedView vw
      val n = GraphCsr.viewNodeCount uvw
      val m = GraphCsr.viewEdgeCount uvw
      val activeNodes = activeNodesList uvw

      (* Validate all visible edge weights are finite and collect deduplicated positive edges *)
      val edgeListDyn = DynArray.new (Int.max (16, m), (0, 0, 0.0, 0))
      val adjPairs = Array.array (n, ([] : (int * real * edge_id) list))
      val maxWRef = ref 0.0

      val () =
        let
          fun scan e =
            if e >= m then ()
            else
              (if GraphCsr.viewHasEdge (uvw, e) then
                 let
                   val w = GraphCsr.viewEdgeWeight (uvw, e)
                   val () = checkFiniteReal (w, "non-finite edge weight")
                   val (u0, v0) = GraphCsr.viewEdgeEndpoints (uvw, e)
                 in
                   if u0 <> v0 andalso w > 0.0 then
                     let
                       val a = Int.min (u0, v0)
                       val b = Int.max (u0, v0)
                     in
                       Array.update (adjPairs, a, (b, w, e) :: Array.sub (adjPairs, a))
                     end
                   else ()
                 end
               else ();
               scan (e + 1))
        in scan 0 end

      (* Deduplicate parallel edges per u keeping maximum weight *)
      val bestPartnerW = Array.array (n, ~1.0)
      val bestPartnerE = Array.array (n, ~1)
      val stamp = Array.array (n, ~1)
      val touched = DynArray.new (64, 0)

      val () =
        let
          fun dedup u =
            if u >= n then ()
            else
              (DynArray.clear touched;
               List.app (fn (v, w, e) =>
                 if Array.sub (stamp, v) <> u then
                   (Array.update (stamp, v, u);
                    Array.update (bestPartnerW, v, w);
                    Array.update (bestPartnerE, v, e);
                    DynArray.push (touched, v))
                 else if w > Array.sub (bestPartnerW, v) then
                   (Array.update (bestPartnerW, v, w);
                    Array.update (bestPartnerE, v, e))
                 else ()) (Array.sub (adjPairs, u));
               let
                 val tLen = DynArray.length touched
                 fun emit i =
                   if i >= tLen then ()
                   else
                     let
                       val v = DynArray.sub (touched, i)
                       val w = Array.sub (bestPartnerW, v)
                       val e = Array.sub (bestPartnerE, v)
                     in
                       if w > !maxWRef then maxWRef := w else ();
                       DynArray.push (edgeListDyn, (u, v, w, e));
                       emit (i + 1)
                     end
               in emit 0 end;
               dedup (u + 1))
        in dedup 0 end
      val numEdges = DynArray.length edgeListDyn
      val maxW = !maxWRef
    in
      if numEdges = 0 orelse maxW <= 0.0 then
        {
          matching = {
            size = 0,
            totalWeight = 0.0,
            mate = Vector.tabulate (n, fn _ => NONE),
            edges = []
          },
          nodeDuals = Vector.tabulate (n, fn _ => 0.0),
          blossoms = []
        }
      else
        let
          val eps = 1.0e~11 * maxW
          val eU = Array.array (numEdges, 0)
          val eV = Array.array (numEdges, 0)
          val eW = Array.array (numEdges, 0.0)
          val eOrig = Array.array (numEdges, 0)
          val endpoint = Array.array (2 * numEdges, 0)
          val neighEnd = Array.array (n, ([] : int list))

          val () =
            let
              fun load k =
                if k >= numEdges then ()
                else
                  let val (u, v, w, oe) = DynArray.sub (edgeListDyn, k)
                  in
                    Array.update (eU, k, u);
                    Array.update (eV, k, v);
                    Array.update (eW, k, w);
                    Array.update (eOrig, k, oe);
                    Array.update (endpoint, 2 * k, v);
                    Array.update (endpoint, 2 * k + 1, u);
                    Array.update (neighEnd, u, (2 * k) :: Array.sub (neighEnd, u));
                    Array.update (neighEnd, v, (2 * k + 1) :: Array.sub (neighEnd, v));
                    load (k + 1)
                  end
            in load 0 end

          (* State arrays over vertices 0..n-1 and blossoms n..2*n-1 *)
          val nMax = 2 * n
          val mateEnd = Array.array (n, ~1) (* endpoint p entering mate *)
          val mateEdge = Array.array (n, ~1)
          val label = Array.array (nMax, 0) (* 0=free, 1=S, 2=T *)
          val labelEnd = Array.array (nMax, ~1)
          val inBlossom = Array.tabulate (n, fn i => i)
          val blossomParent = Array.array (nMax, ~1)
          val blossomChilds = Array.array (nMax, ([] : int list))
          val blossomBase = Array.tabulate (nMax, fn i => if i < n then i else ~1)
          val blossomEndps = Array.array (nMax, ([] : int list))
          val bestEdge = Array.array (nMax, ~1)
          val blossomBestEdges = Array.array (nMax, ([] : int list))
          val unusedBlossoms = ref (List.tabulate (n, fn i => n + i))
          val dualVar = Array.tabulate (nMax, fn i =>
            if i < n andalso GraphCsr.viewHasNode (uvw, i) then maxW else 0.0)
          val allowEdge = Array.array (numEdges, false)
          val queue = DynArray.new (n, 0)

          fun slack (k : int) : real =
            Array.sub (dualVar, Array.sub (eU, k))
            + Array.sub (dualVar, Array.sub (eV, k))
            - 2.0 * Array.sub (eW, k)

          fun blossomLeaves (b : int) : int list =
            if b < n then [b]
            else
              let
                val acc = ref []
                val stk = DynArray.new (16, 0)
                val () = DynArray.push (stk, b)
                fun loop () =
                  case DynArray.pop stk of
                    NONE => List.rev (!acc)
                  | SOME x =>
                      if x < n then (acc := x :: !acc; loop ())
                      else
                        (List.app (fn c => DynArray.push (stk, c))
                           (List.rev (Array.sub (blossomChilds, x)));
                         loop ())
              in
                loop ()
              end

          fun assignLabel (w : int, t : int, p : int) : unit =
            let val b = Array.sub (inBlossom, w)
            in
              Array.update (label, w, t);
              Array.update (label, b, t);
              Array.update (labelEnd, w, p);
              Array.update (labelEnd, b, p);
              Array.update (bestEdge, w, ~1);
              Array.update (bestEdge, b, ~1);
              if t = 1 then
                List.app (fn x => DynArray.push (queue, x)) (blossomLeaves b)
              else if t = 2 then
                let
                  val base = Array.sub (blossomBase, b)
                  val mp = Array.sub (mateEnd, base)
                  val nxt = Array.sub (endpoint, mp)
                in
                  assignLabel (nxt, 1, if mp mod 2 = 0 then mp + 1 else mp - 1)
                end
              else ()
            end

          fun flipEndp p = if p mod 2 = 0 then p + 1 else p - 1

          fun scanBlossom (v0 : int, w0 : int) : int =
            let
              val path = DynArray.new (32, 0)
              fun loop (v, w) =
                if v < 0 andalso w < 0 then ~1
                else
                  let
                    val b = Array.sub (inBlossom, v)
                  in
                    if Array.sub (label, b) >= 4 then b
                    else
                      (Array.update (label, b, Array.sub (label, b) + 4);
                       DynArray.push (path, b);
                       let
                         val le = Array.sub (labelEnd, b)
                         val vNext =
                           if le < 0 then ~1
                           else
                             let
                               val vTmp = Array.sub (endpoint, le)
                               val bTmp = Array.sub (inBlossom, vTmp)
                               val le2 = Array.sub (labelEnd, bTmp)
                             in
                               if le2 < 0 then ~1 else Array.sub (endpoint, flipEndp le2)
                             end
                       in
                         if w >= 0 then loop (w, vNext) else loop (vNext, w)
                       end)
                  end
              val base = loop (v0, w0)
              val plen = DynArray.length path
              fun restore i =
                if i >= plen then ()
                else
                  let val b = DynArray.sub (path, i)
                  in Array.update (label, b, Array.sub (label, b) - 4); restore (i + 1) end
            in
              restore 0;
              if base < 0 then ~1 else Array.sub (blossomBase, base)
            end

          fun addBlossomExact (base : int, k : int) : unit =
            let
              val vStart = Array.sub (eU, k)
              val wStart = Array.sub (eV, k)
              val bb = Array.sub (inBlossom, base)
              val path1 = ref ([] : int list)
              val endps1 = ref ([] : int list)
              fun loopV (v, b) =
                if b = bb then ()
                else
                  let
                    val le = Array.sub (labelEnd, b)
                    val v1 = Array.sub (endpoint, le)
                    val b1 = Array.sub (inBlossom, v1)
                    val le2 = Array.sub (labelEnd, b1)
                    val v2 = Array.sub (endpoint, flipEndp le2)
                  in
                    path1 := b1 :: b :: !path1;
                    endps1 := le2 :: (flipEndp le) :: !endps1;
                    loopV (v2, Array.sub (inBlossom, v2))
                  end
              val () = loopV (vStart, Array.sub (inBlossom, vStart))
              val p1 = bb :: (!path1)

              val path2 = ref ([] : int list)
              val endps2 = ref ([] : int list)
              fun loopW (w, b) =
                if b = bb then ()
                else
                  let
                    val le = Array.sub (labelEnd, b)
                    val w1 = Array.sub (endpoint, le)
                    val b1 = Array.sub (inBlossom, w1)
                    val le2 = Array.sub (labelEnd, b1)
                    val w2 = Array.sub (endpoint, flipEndp le2)
                  in
                    path2 := b1 :: b :: !path2;
                    endps2 := (flipEndp le2) :: le :: !endps2;
                    loopW (w2, Array.sub (inBlossom, w2))
                  end
              val () = loopW (wStart, Array.sub (inBlossom, wStart))
              val childs = p1 @ (List.rev (!path2))
              val endps = (!endps1) @ [2 * k] @ (List.rev (!endps2))

              val bNew = hd (!unusedBlossoms)
              val () = unusedBlossoms := tl (!unusedBlossoms)
            in
              Array.update (blossomChilds, bNew, childs);
              Array.update (blossomEndps, bNew, endps);
              Array.update (blossomBase, bNew, base);
              Array.update (blossomParent, bNew, ~1);
              List.app (fn c => Array.update (blossomParent, c, bNew)) childs;

              Array.update (label, bNew, 1);
              Array.update (labelEnd, bNew, Array.sub (labelEnd, bb));
              Array.update (dualVar, bNew, 0.0);

              List.app (fn c =>
                let val wasS = Array.sub (label, c) = 1
                in
                  List.app (fn v =>
                    (Array.update (inBlossom, v, bNew);
                     if not wasS then DynArray.push (queue, v) else ()))
                    (blossomLeaves c)
                end) childs;

              (* Compute bestEdge and blossomBestEdges for bNew *)
              let
                val bestEdgeTo = Array.array (nMax, ~1)
                val () = List.app (fn bv =>
                  let
                    val blist =
                      case Array.sub (blossomBestEdges, bv) of
                        [] =>
                          let
                            val acc = ref []
                            val () = List.app (fn v =>
                              List.app (fn p => acc := (p div 2) :: !acc)
                                (Array.sub (neighEnd, v))) (blossomLeaves bv)
                          in !acc end
                      | xs => xs
                  in
                    List.app (fn ek =>
                      let
                        val u0 = Array.sub (eU, ek)
                        val v0 = Array.sub (eV, ek)
                        val bx =
                          if Array.sub (inBlossom, v0) = bNew then Array.sub (inBlossom, u0)
                          else Array.sub (inBlossom, v0)
                      in
                        if bx <> bNew andalso Array.sub (label, bx) = 1 then
                          let val cur = Array.sub (bestEdgeTo, bx)
                          in
                            if cur < 0 orelse slack ek < slack cur then
                              Array.update (bestEdgeTo, bx, ek)
                            else ()
                          end
                        else ()
                      end) blist;
                    Array.update (blossomBestEdges, bv, []);
                    Array.update (bestEdge, bv, ~1)
                  end) childs
                val newBestList = ref []
                val bestE = ref ~1
                val () =
                  let
                    fun scanB bx =
                      if bx >= nMax then ()
                      else
                        let val ek = Array.sub (bestEdgeTo, bx)
                        in
                          if ek >= 0 then
                            (newBestList := ek :: !newBestList;
                             if !bestE < 0 orelse slack ek < slack (!bestE) then
                               bestE := ek
                             else ())
                          else ();
                          scanB (bx + 1)
                        end
                  in scanB 0 end
              in
                Array.update (blossomBestEdges, bNew, !newBestList);
                Array.update (bestEdge, bNew, !bestE)
              end
            end

          (* Iterative expandBlossom *)
          fun expandBlossomClean (bRoot : int, endstage : bool) : unit =
            let
              val stk = DynArray.new (16, 0)
              val () = DynArray.push (stk, bRoot)
              fun run () =
                case DynArray.pop stk of
                  NONE => ()
                | SOME b =>
                    let
                      val childs = Array.sub (blossomChilds, b)
                      val endps = Array.sub (blossomEndps, b)
                      val wasT = Array.sub (label, b) = 2
                      val leB = Array.sub (labelEnd, b)
                    in
                      List.app (fn s =>
                        (Array.update (blossomParent, s, ~1);
                         if s < n then Array.update (inBlossom, s, s)
                         else if endstage andalso Array.sub (dualVar, s) <= eps then
                           DynArray.push (stk, s)
                         else
                           List.app (fn v => Array.update (inBlossom, v, s)) (blossomLeaves s)))
                        childs;

                      List.app (fn c =>
                        (Array.update (label, c, 0);
                         Array.update (labelEnd, c, ~1);
                         List.app (fn v =>
                           (Array.update (label, v, 0);
                            Array.update (labelEnd, v, ~1))) (blossomLeaves c))) childs;

                      if not endstage andalso wasT then
                        let
                          val cVec = Vector.fromList childs
                          val eVec = Vector.fromList endps
                          val mLen = Vector.length cVec
                          val entryV = Array.sub (endpoint, leB)
                          val entryChild = Array.sub (inBlossom, entryV)
                          fun findIdx i =
                            if i >= mLen then 0
                            else if Vector.sub (cVec, i) = entryChild then i
                            else findIdx (i + 1)
                          val j0 = findIdx 0
                          val jStep = if j0 mod 2 = 1 then 1 else ~1
                          val j = ref j0
                          val p = ref leB
                          val () =
                            while !j <> 0 do
                              let
                                val p1 =
                                  if jStep = 1 then Vector.sub (eVec, !j)
                                  else flipEndp (Vector.sub (eVec, (!j - 1 + mLen) mod mLen))
                                val nxtJ = (!j + jStep + mLen) mod mLen
                                val p2 =
                                  if jStep = 1 then Vector.sub (eVec, nxtJ)
                                  else flipEndp (Vector.sub (eVec, (nxtJ - 1 + mLen) mod mLen))
                              in
                                assignLabel (Array.sub (endpoint, !p), 2, !p);
                                Array.update (allowEdge, p1 div 2, true);
                                Array.update (allowEdge, p2 div 2, true);
                                p := p2;
                                j := (nxtJ + jStep + mLen) mod mLen
                              end
                          val baseV = Array.sub (endpoint, !p)
                        in
                          assignLabel (baseV, 2, !p)
                        end
                      else ();

                      Array.update (label, b, ~1);
                      Array.update (labelEnd, b, ~1);
                      Array.update (blossomChilds, b, []);
                      Array.update (blossomEndps, b, []);
                      Array.update (blossomBase, b, ~1);
                      Array.update (blossomBestEdges, b, []);
                      Array.update (bestEdge, b, ~1);
                      unusedBlossoms := b :: (!unusedBlossoms);
                      run ()
                    end
            in
              run ()
            end

          (* Iterative augmentBlossom: rotate base of b (and nested sub-blossoms) to v *)
          fun augmentBlossom (bRoot : int, vRoot : int) : unit =
            let
              val stk = DynArray.new (16, (0, 0))
              val () = DynArray.push (stk, (bRoot, vRoot))
              fun run () =
                case DynArray.pop stk of
                  NONE => ()
                | SOME (b, v) =>
                    let
                      val childs = Array.sub (blossomChilds, b)
                      val endps = Array.sub (blossomEndps, b)
                      val cVec = Vector.fromList childs
                      val eVec = Vector.fromList endps
                      val mLen = Vector.length cVec
                      fun findTop t =
                        let val pt = Array.sub (blossomParent, t)
                        in if pt = b then t else findTop pt end
                      val tEntry = findTop v
                      val () =
                        if tEntry >= n then DynArray.push (stk, (tEntry, v)) else ()
                      fun findIdx i =
                        if i >= mLen then 0
                        else if Vector.sub (cVec, i) = tEntry then i
                        else findIdx (i + 1)
                      val i0 = findIdx 0
                      val jStep = if i0 mod 2 = 1 then 1 else ~1
                      val j = ref i0
                      val () =
                        while !j <> 0 do
                          let
                            val j1 = (!j + jStep + mLen) mod mLen
                            val t1 = Vector.sub (cVec, j1)
                            val j2 = (j1 + jStep + mLen) mod mLen
                            val t2 = Vector.sub (cVec, j2)
                            (* Edge connecting t1 and t2 *)
                            val p =
                              if jStep = 1 then Vector.sub (eVec, j1)
                              else Vector.sub (eVec, j2)
                            val u1 = Array.sub (endpoint, flipEndp p) (* in t1 if jStep=1, in t2 if jStep=-1 *)
                            val u2 = Array.sub (endpoint, p)          (* in t2 if jStep=1, in t1 if jStep=-1 *)
                          in
                            if jStep = 1 then
                              (if t1 >= n then DynArray.push (stk, (t1, u1)) else ();
                               if t2 >= n then DynArray.push (stk, (t2, u2)) else ())
                            else
                              (if t1 >= n then DynArray.push (stk, (t1, u2)) else ();
                               if t2 >= n then DynArray.push (stk, (t2, u1)) else ());
                            Array.update (mateEnd, u1, p);
                            Array.update (mateEnd, u2, flipEndp p);
                            j := j2
                          end
                      val newChilds =
                        List.tabulate (mLen, fn k => Vector.sub (cVec, (i0 + k) mod mLen))
                      val newEndps =
                        List.tabulate (mLen, fn k => Vector.sub (eVec, (i0 + k) mod mLen))
                    in
                      Array.update (blossomChilds, b, newChilds);
                      Array.update (blossomEndps, b, newEndps);
                      Array.update (blossomBase, b, v);
                      run ()
                    end
            in
              run ()
            end

          fun augmentMatching (k : int) : unit =
            let
              val v0 = Array.sub (eU, k)
              val w0 = Array.sub (eV, k)
              fun augSide (s0, p0) =
                let
                  fun loop2 (s, p) =
                    let
                      val bs = Array.sub (inBlossom, s)
                      val () = if bs >= n then augmentBlossom (bs, s) else ()
                      val () = Array.update (mateEnd, s, p)
                    in
                      case Array.sub (labelEnd, bs) of
                        ~1 => ()
                      | le =>
                          let
                            val t = Array.sub (endpoint, le)
                            val bt = Array.sub (inBlossom, t)
                            val le2 = Array.sub (labelEnd, bt)
                            val t2 = Array.sub (endpoint, le2)
                            val sNext = Array.sub (endpoint, flipEndp le2)
                          in
                            if bt >= n then augmentBlossom (bt, t2) else ();
                            Array.update (mateEnd, t2, flipEndp le2);
                            loop2 (sNext, le2)
                          end
                    end
                in
                  loop2 (s0, p0)
                end
            in
              augSide (v0, 2 * k);
              augSide (w0, 2 * k + 1)
            end
          (* Main primal-dual stage loop *)
          fun runStages () : unit =
            let
              fun clearLabels i =
                if i >= nMax then ()
                else
                  (Array.update (label, i, 0);
                   Array.update (bestEdge, i, ~1);
                   if i >= n then Array.update (blossomBestEdges, i, []) else ();
                   clearLabels (i + 1))
              val () = clearLabels 0
              val () = Array.modify (fn _ => false) allowEdge
              val () = DynArray.clear queue
              val () = List.app (fn v =>
                if Array.sub (mateEnd, v) < 0 andalso Array.sub (label, Array.sub (inBlossom, v)) = 0 then
                  assignLabel (v, 1, ~1)
                else ()) activeNodes

              val augmented = ref false
              val stopped = ref false

              fun subStage () =
                if !augmented orelse !stopped then ()
                else
                  let
                    val qIdx = ref 0
                    fun scanQ () =
                      if !qIdx >= DynArray.length queue orelse !augmented then ()
                      else
                        let
                          val v = DynArray.sub (queue, !qIdx)
                          val () = qIdx := !qIdx + 1
                          fun scanNeigh [] = ()
                            | scanNeigh (p :: ps) =
                                if !augmented then ()
                                else
                                  let
                                    val k = p div 2
                                    val w = Array.sub (endpoint, p)
                                    val bv = Array.sub (inBlossom, v)
                                    val bw = Array.sub (inBlossom, w)
                                  in
                                    if bv = bw then scanNeigh ps
                                    else
                                      let
                                        val kSlack =
                                          if Array.sub (allowEdge, k) then 0.0
                                          else
                                            let val s = slack k
                                            in
                                              if s <= eps then (Array.update (allowEdge, k, true); 0.0)
                                              else s
                                            end
                                      in
                                        if Array.sub (allowEdge, k) then
                                          if Array.sub (label, bw) = 0 then
                                            assignLabel (w, 2, p)
                                          else if Array.sub (label, bw) = 1 then
                                            let val base = scanBlossom (v, w)
                                            in
                                              if base >= 0 then
                                                addBlossomExact (base, k)
                                              else
                                                (augmentMatching k;
                                                 augmented := true)
                                            end
                                          else if Array.sub (label, w) = 0 then
                                            (Array.update (label, w, 2);
                                             Array.update (labelEnd, w, p))
                                          else ()
                                        else if Array.sub (label, bw) = 1 then
                                          let val curB = Array.sub (bestEdge, bv)
                                          in
                                            if curB < 0 orelse kSlack < slack curB then
                                              Array.update (bestEdge, bv, k)
                                            else ()
                                          end
                                        else if Array.sub (label, bw) = 0 then
                                          let val curB = Array.sub (bestEdge, w)
                                          in
                                            if curB < 0 orelse kSlack < slack curB then
                                              Array.update (bestEdge, w, k)
                                            else ()
                                          end
                                        else ();
                                        scanNeigh ps
                                      end
                                  end
                        in
                          scanNeigh (Array.sub (neighEnd, v));
                          scanQ ()
                        end
                    val () = scanQ ()
                    val () = DynArray.clear queue
                  in
                    if !augmented then ()
                    else
                      (* Compute dual delta *)
                      let
                        val deltaType = ref 1
                        val delta = ref (Array.sub (dualVar, hd activeNodes))
                        val deltaEdge = ref ~1
                        val deltaBlossom = ref ~1

                        (* delta1: min dualVar[v] among active vertices *)
                        val () = List.app (fn v =>
                          let val dv = Array.sub (dualVar, v)
                          in
                            if dv < !delta then (delta := dv; deltaType := 1) else ()
                          end) activeNodes

                        (* delta2: min slack(k) over S-to-free edges *)
                        val () = List.app (fn v =>
                          if Array.sub (label, Array.sub (inBlossom, v)) = 0
                             andalso Array.sub (bestEdge, v) >= 0 then
                            let
                              val ek = Array.sub (bestEdge, v)
                              val s = slack ek
                            in
                              if s < !delta then
                                (delta := s; deltaType := 2; deltaEdge := ek)
                              else ()
                            end
                          else ()) activeNodes

                        (* delta3: min slack(k) / 2 over S-to-S top-level blossoms *)
                        val () =
                          let
                            fun scanB b =
                              if b >= nMax then ()
                              else
                                (if Array.sub (blossomParent, b) < 0
                                    andalso Array.sub (label, b) = 1
                                    andalso Array.sub (bestEdge, b) >= 0 then
                                   let
                                     val ek = Array.sub (bestEdge, b)
                                     val s = 0.5 * slack ek
                                   in
                                     if s < !delta then
                                       (delta := s; deltaType := 3; deltaEdge := ek)
                                     else ()
                                   end
                                 else ();
                                 scanB (b + 1))
                          in scanB 0 end

                        (* delta4: min dualVar[b] / 2 over T top-level blossoms *)
                        val () =
                          let
                            fun scanB b =
                              if b >= nMax then ()
                              else
                                (if b >= n andalso Array.sub (blossomParent, b) < 0
                                    andalso Array.sub (label, b) = 2 then
                                   let val db = 0.5 * Array.sub (dualVar, b)
                                   in
                                     if db < !delta then
                                       (delta := db; deltaType := 4; deltaBlossom := b)
                                     else ()
                                   end
                                 else ();
                                 scanB (b + 1))
                          in scanB n end

                        val dVal = Real.max (0.0, !delta)
                        val () = List.app (fn v =>
                          let val lb = Array.sub (label, Array.sub (inBlossom, v))
                          in
                            if lb = 1 then
                              Array.update (dualVar, v, Array.sub (dualVar, v) - dVal)
                            else if lb = 2 then
                              Array.update (dualVar, v, Array.sub (dualVar, v) + dVal)
                            else ()
                          end) activeNodes
                        val () =
                          let
                            fun updB b =
                              if b >= nMax then ()
                              else
                                (if Array.sub (blossomParent, b) < 0 then
                                   let val lb = Array.sub (label, b)
                                   in
                                     if lb = 1 then
                                       Array.update (dualVar, b, Array.sub (dualVar, b) + 2.0 * dVal)
                                     else if lb = 2 then
                                       Array.update (dualVar, b, Array.sub (dualVar, b) - 2.0 * dVal)
                                     else ()
                                   end
                                 else ();
                                 updB (b + 1))
                          in updB n end
                      in
                        case !deltaType of
                          1 => stopped := true
                        | 2 =>
                            let
                              val ek = !deltaEdge
                              val u0 = Array.sub (eU, ek)
                              val v0 = Array.sub (eV, ek)
                              val uUse =
                                if Array.sub (label, Array.sub (inBlossom, u0)) = 0 then v0 else u0
                            in
                              Array.update (allowEdge, ek, true);
                              DynArray.push (queue, uUse);
                              subStage ()
                            end
                        | 3 =>
                            let
                              val ek = !deltaEdge
                              val u0 = Array.sub (eU, ek)
                            in
                              Array.update (allowEdge, ek, true);
                              DynArray.push (queue, u0);
                              subStage ()
                            end
                        | _ =>
                            (expandBlossomClean (!deltaBlossom, false);
                             subStage ())
                      end
                  end
              val () = subStage ()
            in
              if !augmented then
                (* Expand any 0-dual blossoms at end of stage *)
                let
                  fun expZero b =
                    if b >= nMax then ()
                    else
                      (if Array.sub (blossomParent, b) < 0 andalso Array.sub (dualVar, b) <= eps then
                         expandBlossomClean (b, true)
                       else ();
                       expZero (b + 1))
                in
                  expZero n;
                  runStages ()
                end
              else ()
            end

          val () = runStages ()

          (* Extract final matching and dual certificate *)
          val mateOut = Array.array (n, ~1)
          val () = List.app (fn v =>
            let val p = Array.sub (mateEnd, v)
            in
              if p >= 0 then
                (Array.update (mateOut, v, Array.sub (endpoint, p));
                 Array.update (mateEdge, v, Array.sub (eOrig, p div 2)))
              else ()
            end) activeNodes

          val nodeDualsVec = Vector.tabulate (n, fn v =>
            Real.max (0.0, 0.5 * Array.sub (dualVar, v)))

          (* Collect all active blossoms (both top-level and nested) with positive dual *)
          val blossomsRev = ref []
          val () =
            let
              fun scanB b =
                if b >= nMax then ()
                else
                  (if not (null (Array.sub (blossomChilds, b))) then
                     let val zb = 0.5 * Array.sub (dualVar, b)
                     in
                       if zb > eps then
                         blossomsRev := {
                           nodes = ListSort.sort Int.compare (blossomLeaves b),
                           dual = zb
                         } :: !blossomsRev
                       else ()
                     end
                   else ();
                   scanB (b + 1))
            in scanB n end
        in
          {
            matching = buildMatchingResult (vw, n, mateOut, mateEdge),
            nodeDuals = nodeDualsVec,
            blossoms = List.rev (!blossomsRev)
          }
        end
    end

  (* ---- Gale-Shapley stable matching ---- *)

  fun galeShapley {proposerPrefs : int list vector,
                   receiverPrefs : int list vector} : stable_result =
    let
      val nP = Vector.length proposerPrefs
      val nR = Vector.length receiverPrefs
      val seenR = Array.array (nR, ~1)
      val () =
        let
          fun chkP p =
            if p >= nP then ()
            else
              (List.app (fn r =>
                 if r < 0 orelse r >= nR then
                   GraphError.fail (GraphError.InvalidArgument,
                     "proposer preference receiver out of range")
                 else if Array.sub (seenR, r) = p then
                   GraphError.fail (GraphError.InvalidArgument,
                     "duplicate receiver in proposer preference list")
                 else Array.update (seenR, r, p)) (Vector.sub (proposerPrefs, p));
               chkP (p + 1))
        in chkP 0 end

      (* Dense rank[r][p] = position in receiver r's list, or ~1 if unacceptable *)
      val rank = Array.tabulate (nR, fn _ => Array.array (nP, ~1))
      val () =
        let
          fun buildR r =
            if r >= nR then ()
            else
              let
                val row = Array.sub (rank, r)
                fun fill ([], _) = ()
                  | fill (p :: ps, k) =
                      if p < 0 orelse p >= nP then
                        GraphError.fail (GraphError.InvalidArgument,
                          "receiver preference proposer out of range")
                      else if Array.sub (row, p) >= 0 then
                        GraphError.fail (GraphError.InvalidArgument,
                          "duplicate proposer in receiver preference list")
                      else (Array.update (row, p, k); fill (ps, k + 1))
              in
                fill (Vector.sub (receiverPrefs, r), 0);
                buildR (r + 1)
              end
        in buildR 0 end

      val nextPref = Array.tabulate (nP, fn p => Vector.sub (proposerPrefs, p))
      val propOfRec = Array.array (nR, ~1)
      val recOfProp = Array.array (nP, ~1)
      val qCap = nP + 1
      val qBuf = Array.array (qCap, 0)
      val qHead = ref 0
      val qTail = ref 0
      fun qPush p =
        let val t = !qTail
        in Array.update (qBuf, t, p); qTail := (t + 1) mod qCap end
      fun qPop () =
        if !qHead = !qTail then NONE
        else
          let
            val h = !qHead
            val p = Array.sub (qBuf, h)
          in
            qHead := (h + 1) mod qCap;
            SOME p
          end
      val () =
        let
          fun initQ p =
            if p >= nP then ()
            else (qPush p; initQ (p + 1))
        in initQ 0 end

      fun loop () =
        case qPop () of
          NONE => ()
        | SOME p =>
            (case Array.sub (nextPref, p) of
               [] => loop ()
             | r :: rest =>
                 let
                   val () = Array.update (nextPref, p, rest)
                   val rnkNew = Array.sub (Array.sub (rank, r), p)
                 in
                   if rnkNew < 0 then
                     (qPush p; loop ())
                   else
                     let val curP = Array.sub (propOfRec, r)
                     in
                       if curP < 0 then
                         (Array.update (propOfRec, r, p);
                          Array.update (recOfProp, p, r);
                          loop ())
                       else
                         let val rnkCur = Array.sub (Array.sub (rank, r), curP)
                         in
                           if rnkNew < rnkCur then
                             (Array.update (recOfProp, curP, ~1);
                              Array.update (propOfRec, r, p);
                              Array.update (recOfProp, p, r);
                              qPush curP;
                              loop ())
                           else
                             (qPush p; loop ())
                         end
                     end
                 end)
      val () = loop ()

      val pairsRev = ref []
      val () =
        let
          fun collect p =
            if p >= nP then ()
            else
              let val r = Array.sub (recOfProp, p)
              in
                if r >= 0 then pairsRev := (p, r) :: !pairsRev else ();
                collect (p + 1)
              end
        in collect 0 end
    in
      {
        proposerCount = nP,
        receiverCount = nR,
        pairs = List.rev (!pairsRev),
        receiverOfProposer = Vector.tabulate (nP, fn p =>
          let val r = Array.sub (recOfProp, p)
          in if r < 0 then NONE else SOME r end),
        proposerOfReceiver = Vector.tabulate (nR, fn r =>
          let val p = Array.sub (propOfRec, r)
          in if p < 0 then NONE else SOME p end)
      }
    end
end
