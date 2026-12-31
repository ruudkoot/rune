(* Combinatorial operations research solvers: transportation (`h03ab`, via
   `GraphFlow` network simplex), assignment (via `GraphMatch`), exact and
   heuristic TSP (`h03bb`, via `GraphExact` exact TSP + 2-opt/3-opt/ILS),
   exact branch-and-bound best-k-subset selection (`h05aa`/`h05ab`), and
   exact 0-1 / bounded knapsack (DP + Horowitz-Sahni B&B).

   Implements: OPT_OR *)
structure OptOr :> OPT_OR =
struct
  structure E = OptError
  structure L = OptLimits
  structure C = OptCommon

  datatype status = datatype OptLp.status
  datatype sense = datatype OptLp.sense

  datatype assign_method =
      Hungarian
    | JonkerVolgenant
    | AssignAuto

  datatype tsp_method =
      TspExact
    | TspHeuristic
    | TspAuto

  datatype monotonicity =
      MonotoneDecreasing
    | MonotoneIncreasing

  type transport_result = {
    status : status,
    totalCost : real,
    flow : Tensor.f64,
    uDual : RealVector.vector,
    vDual : RealVector.vector
  }

  type assignment_result = {
    totalCost : real,
    assignments : (int * int) list,
    rowToCol : int option vector,
    uDual : RealVector.vector,
    vDual : RealVector.vector
  }

  type tsp_result = {
    status : status,
    cost : real,
    tour : int list,
    isExact : bool
  }

  type subset_entry = {
    indices : int list,
    score : real
  }

  type subset_result = {
    status : status,
    subsets : subset_entry list,
    nodesExplored : int,
    funcEvals : int
  }

  type knapsack_result = {
    status : status,
    totalValue : real,
    totalWeight : real,
    counts : int vector,
    nodesExplored : int
  }

  (* ================================================================
     1. Transportation (`h03ab`) via GraphFlow.networkSimplex
     ================================================================ *)

  fun transportation ({supply, demand, cost, limits}) : transport_result =
    let
      val lim = Option.getOpt (limits, L.default)
      val () = L.validate lim
      val m = RealVector.length supply
      val n = RealVector.length demand
      val () =
        if m <= 0 orelse n <= 0 then E.fail (E.InvalidModel, "supply and demand must be non-empty")
        else if m * n > #maxVars lim then E.fail (E.LimitExceeded, "transportation edges exceed maxVars")
        else (C.checkFiniteVec ("supply", supply); C.checkFiniteVec ("demand", demand))
      val () =
        case Tensor.shape cost of
          [r, c] => if r <> m orelse c <> n then E.fail (E.ShapeMismatch, "cost matrix must have shape [m, n]") else C.checkFiniteTensor ("cost", cost)
        | _ => E.fail (E.ShapeMismatch, "cost must be 2-D tensor")
      val () =
        let
          fun chkNonNeg (label, v) =
            let fun go i = if i >= RealVector.length v then ()
                           else if RealVector.sub (v, i) < ~1.0e~12 then E.fail (E.InvalidModel, label ^ " entries must be non-negative")
                           else go (i + 1)
            in go 0 end
        in chkNonNeg ("supply", supply); chkNonNeg ("demand", demand) end

      fun sumVec v =
        let fun go (i, a) = if i >= RealVector.length v then a else go (i + 1, a + RealVector.sub (v, i))
        in go (0, 0.0) end
      val totS = sumVec supply
      val totD = sumVec demand
      val diff = totS - totD
    in
      if diff < ~1.0e~8 * Real.max (1.0, totD) then
        {status = Infeasible, totalCost = Real.posInf,
         flow = Tensor.zeros TensorDtype.f64 [m, n],
         uDual = C.zerosVec m, vDual = C.zerosVec n}
      else
        let
          val hasDummy = diff > 1.0e~9 * Real.max (1.0, totS)
          val nDest = if hasDummy then n + 1 else n
          val numNodes = m + nDest
          val costFlat = Tensor.toRealVector cost
          val edgesRev = ref ([] : {src : int, dst : int, weight : real, directed : bool} list)
          val capRev = ref ([] : real list)
          val costRev = ref ([] : real list)
          val () =
            let
              fun loopI i =
                if i >= m then ()
                else
                  let
                    val si = RealVector.sub (supply, i)
                    fun loopJ j =
                      if j >= nDest then ()
                      else
                        let val cij = if j < n then RealVector.sub (costFlat, i * n + j) else 0.0
                        in
                          edgesRev := {src = i, dst = m + j, weight = cij, directed = true} :: !edgesRev;
                          capRev := Real.max (si, 0.0) :: !capRev;
                          costRev := cij :: !costRev;
                          loopJ (j + 1)
                        end
                  in loopJ 0; loopI (i + 1) end
            in loopI 0 end
          val edges = List.rev (!edgesRev)
          val g = GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = numNodes, edges = edges}
          val supVec = Vector.tabulate (numNodes, fn k =>
            if k < m then RealVector.sub (supply, k)
            else if k < m + n then ~(RealVector.sub (demand, k - m))
            else ~diff)
          val mcfRes = GraphFlow.networkSimplex {
            graph = GraphCsr.fullView g,
            supply = supVec,
            lower = NONE,
            capacity = Vector.fromList (List.rev (!capRev)),
            cost = Vector.fromList (List.rev (!costRev))
          }
        in
          case #status mcfRes of
            GraphFlow.McfOptimal =>
              let
                val ef = #edgeFlows mcfRes
                val flowArr = RealArray.array (m * n, 0.0)
                fun fillI i =
                  if i >= m then ()
                  else
                    let fun fillJ j =
                          if j >= n then ()
                          else (RealArray.update (flowArr, i * n + j, Vector.sub (ef, i * nDest + j)); fillJ (j + 1))
                    in fillJ 0; fillI (i + 1) end
                val () = fillI 0
                val pots = #potentials mcfRes
                val uDual = RealVector.tabulate (m, fn i => Vector.sub (pots, i))
                val vDual = RealVector.tabulate (n, fn j => Vector.sub (pots, m + j))
              in
                {status = Optimal, totalCost = #totalCost mcfRes,
                 flow = Tensor.fromRealVector ([m, n], RealArray.vector flowArr),
                 uDual = uDual, vDual = vDual}
              end
          | _ =>
              {status = Infeasible, totalCost = Real.posInf,
               flow = Tensor.zeros TensorDtype.f64 [m, n],
               uDual = C.zerosVec m, vDual = C.zerosVec n}
        end
    end

  (* ================================================================
     2. Linear Sum Assignment via GraphMatch
     ================================================================ *)

  fun assignment ({sense, cost, method, limits}) : assignment_result =
    let
      val lim = Option.getOpt (limits, L.default)
      val () = L.validate lim
      val (m, n) =
        case Tensor.shape cost of
          [r, c] =>
            if r < 0 orelse c < 0 then E.fail (E.InvalidModel, "cost shape must be non-negative")
            else if r * c > #maxVars lim then E.fail (E.LimitExceeded, "assignment matrix exceeds maxVars")
            else (C.checkFiniteTensor ("cost", cost); (r, c))
        | _ => E.fail (E.ShapeMismatch, "cost must be a 2-D tensor")
      val flat = Tensor.toRealVector cost
      val mat = Vector.tabulate (m, fn i =>
        Vector.tabulate (n, fn j => RealVector.sub (flat, i * n + j)))
      val goal = case sense of Minimize => GraphMatch.MinimizeCost | Maximize => GraphMatch.MaximizeWeight
      val res =
        case Option.getOpt (method, AssignAuto) of
          Hungarian => GraphMatch.hungarian goal mat
        | _ => GraphMatch.jonkerVolgenant goal mat
    in
      {totalCost = #totalCost res,
       assignments = #matchedPairs res,
       rowToCol = #rightOfLeft res,
       uDual = RealVector.tabulate (Vector.length (#uDual res), fn i => Vector.sub (#uDual res, i)),
       vDual = RealVector.tabulate (Vector.length (#vDual res), fn i => Vector.sub (#vDual res, i))}
    end

  (* ================================================================
     3. Traveling Salesman Problem (`h03bb`): Exact (GraphExact) + ILS (2-opt / 3-opt)
     ================================================================ *)

  fun tsp ({dist, method, limits}) : tsp_result =
    let
      val lim = Option.getOpt (limits, L.default)
      val () = L.validate lim
      val n =
        case Tensor.shape dist of
          [r, c] =>
            if r <> c orelse r <= 0 then E.fail (E.ShapeMismatch, "dist must be non-empty square [n, n] tensor")
            else if r > #maxVars lim then E.fail (E.LimitExceeded, "TSP vertex count exceeds maxVars")
            else (C.checkFiniteTensor ("dist", dist); r)
        | _ => E.fail (E.ShapeMismatch, "dist must be 2-D square tensor")
      val dFlat = Tensor.toRealVector dist
      fun d (i, j) = RealVector.sub (dFlat, i * n + j)

      fun tourCost (t : int array) : real =
        let
          fun go (i, acc) =
            if i >= n then acc
            else go (i + 1, acc + d (Array.sub (t, i), Array.sub (t, (i + 1) mod n)))
        in go (0, 0.0) end

      val isSym =
        let
          fun chkI i =
            if i >= n then true
            else
              let fun chkJ j =
                    if j >= n then true
                    else if Real.abs (d (i, j) - d (j, i)) > 1.0e~10 * Real.max (1.0, Real.abs (d (i, j))) then false
                    else chkJ (j + 1)
              in chkJ (i + 1) andalso chkI (i + 1) end
        in chkI 0 end

      val mth = Option.getOpt (method, TspAuto)
      val useExact =
        case mth of
          TspExact => true
        | TspHeuristic => false
        | TspAuto => n <= 14
    in
      if n = 1 then
        {status = Optimal, cost = 0.0, tour = [0], isExact = true}
      else if n = 2 then
        {status = Optimal, cost = d (0, 1) + d (1, 0), tour = [0, 1], isExact = true}
      else if useExact then
        let
          val edgesRev = ref ([] : {src : int, dst : int, weight : real, directed : bool} list)
          val () =
            if isSym then
              let
                fun loopI i = if i >= n then () else
                  let fun loopJ j = if j >= n then () else
                        (edgesRev := {src = i, dst = j, weight = d (i, j), directed = false} :: !edgesRev; loopJ (j + 1))
                  in loopJ (i + 1); loopI (i + 1) end
              in loopI 0 end
            else
              let
                fun loopI i = if i >= n then () else
                  let fun loopJ j = if j >= n then () else
                        (if i <> j then edgesRev := {src = i, dst = j, weight = d (i, j), directed = true} :: !edgesRev else ();
                         loopJ (j + 1))
                  in loopJ 0; loopI (i + 1) end
              in loopI 0 end
          val gDir = if isSym then GraphCsr.Undirected else GraphCsr.Directed
          val g = GraphCsr.fromEdges {direction = gDir, nodeCount = n, edges = List.rev (!edgesRev)}
          val gLim : GraphLimits.limits = {
            maxNodes = Int.max (n + 16, 1024),
            maxEdges = Int.max (n * n + 16, 4096),
            maxCrossings = 10000,
            maxIsoStates = 10000,
            exactBudget = {
              maxNodes = #maxBbNodes lim,
              maxSteps = Int.max (#maxBbNodes lim * 200, 1000000),
              maxPivots = Int.max (#maxIter lim * 10, 50000)
            }
          }
        in
          (case GraphExact.exactTsp gLim (GraphCsr.fullView g) of
             SOME r => {status = Optimal, cost = #cost r, tour = #tour r, isExact = true}
           | NONE => {status = Infeasible, cost = Real.posInf, tour = [], isExact = true})
          handle GraphError.GraphError {code = GraphError.BudgetExceeded, ...} =>
            {status = MaxNodes, cost = Real.posInf, tour = [], isExact = false}
        end
      else
        (* Heuristic TSP: multi-start nearest-neighbor + 2-opt + Or-opt + 3-opt + double-bridge ILS *)
        let
          fun nearestNeighbor (start : int) : int array =
            let
              val used = Array.array (n, false)
              val t = Array.array (n, 0)
              val () = (Array.update (t, 0, start); Array.update (used, start, true))
              fun fill pos =
                if pos >= n then ()
                else
                  let
                    val prev = Array.sub (t, pos - 1)
                    fun pick (v, bV, bD) =
                      if v >= n then bV
                      else if Array.sub (used, v) then pick (v + 1, bV, bD)
                      else
                        let val dv = d (prev, v)
                        in if dv < bD then pick (v + 1, v, dv) else pick (v + 1, bV, bD) end
                    val nxt = pick (0, 0, Real.posInf)
                  in
                    Array.update (t, pos, nxt);
                    Array.update (used, nxt, true);
                    fill (pos + 1)
                  end
            in fill 1; t end

          fun revSlice (t : int array, l : int, r : int) : unit =
            let
              fun go (a, b) =
                if a >= b then ()
                else
                  let val tmp = Array.sub (t, a)
                  in Array.update (t, a, Array.sub (t, b)); Array.update (t, b, tmp); go (a + 1, b - 1) end
            in go (l, r) end

          fun twoOpt (t : int array) : unit =
            if not isSym then ()
            else
              let
                fun pass () =
                  let
                    val improved = ref false
                    fun loopI i =
                      if i >= n - 1 then ()
                      else
                        let
                          val a = Array.sub (t, i)
                          val b = Array.sub (t, i + 1)
                          val dab = d (a, b)
                          fun loopJ j =
                            if j >= n then ()
                            else
                              let
                                val c = Array.sub (t, j)
                                val e = Array.sub (t, (j + 1) mod n)
                                val gain = (dab + d (c, e)) - (d (a, c) + d (b, e))
                              in
                                if gain > 1.0e~11 then
                                  (revSlice (t, i + 1, j); improved := true)
                                else loopJ (j + 1)
                              end
                        in
                          if !improved then () else (loopJ (i + 2); loopI (i + 1))
                        end
                  in
                    loopI 0;
                    if !improved then pass () else ()
                  end
              in pass () end

          (* Or-opt (relocate segment of length 1 or 2 -- works for BOTH symmetric and asymmetric TSP!) *)
          fun orOpt (t : int array) : unit =
            let
              fun pass () =
                let
                  val improved = ref false
                  fun tryLen segLen =
                    if segLen > 2 orelse !improved then ()
                    else
                      let
                        fun loopI i =
                          if i >= n orelse !improved then ()
                          else
                            let
                              val prevI = Array.sub (t, (i + n - 1) mod n)
                              val first = Array.sub (t, i)
                              val last = Array.sub (t, (i + segLen - 1) mod n)
                              val nextI = Array.sub (t, (i + segLen) mod n)
                              val remDelta = d (prevI, nextI) - d (prevI, first) - d (last, nextI)
                              fun loopJ j =
                                if j >= n orelse !improved then ()
                                else
                                  let
                                    val bad = (j = (i + n - 1) mod n) orelse (j = i)
                                              orelse (segLen = 2 andalso j = (i + 1) mod n)
                                  in
                                    if bad then loopJ (j + 1)
                                    else
                                      let
                                        val u = Array.sub (t, j)
                                        val v = Array.sub (t, (j + 1) mod n)
                                        val insDelta = d (u, first) + d (last, v) - d (u, v)
                                      in
                                        if remDelta + insDelta < ~1.0e~11 then
                                          (* Rebuild array with segment moved after index j *)
                                          let
                                            val old = Array.vector t
                                            val seg = List.tabulate (segLen, fn k => Vector.sub (old, (i + k) mod n))
                                            fun inSeg idx =
                                              idx = i orelse (segLen = 2 andalso idx = (i + 1) mod n)
                                            val outRev = ref ([] : int list)
                                            fun build k =
                                              if k >= n then ()
                                              else
                                                (if not (inSeg k) then outRev := Vector.sub (old, k) :: !outRev else ();
                                                 if k = j then List.app (fn x => outRev := x :: !outRev) seg else ();
                                                 build (k + 1))
                                            val () = build 0
                                            val newVec = Vector.fromList (List.rev (!outRev))
                                            fun cp k = if k >= n then () else (Array.update (t, k, Vector.sub (newVec, k)); cp (k + 1))
                                          in
                                            cp 0; improved := true
                                          end
                                        else loopJ (j + 1)
                                      end
                                  end
                            in loopJ 0; loopI (i + 1) end
                      in loopI 0; tryLen (segLen + 1) end
                in
                  tryLen 1;
                  if !improved then pass () else ()
                end
            in pass () end

          (* Double-bridge perturbation for Lin-Kernighan / ILS escapes *)
          fun doubleBridge (t : int array, seed : int) : int array =
            if n < 8 then Array.tabulate (n, fn i => Array.sub (t, i))
            else
              let
                val p1 = 1 + (seed mod (n div 4))
                val p2 = p1 + 1 + ((seed * 3 + 1) mod (n div 4))
                val p3 = p2 + 1 + ((seed * 7 + 2) mod (n div 4))
                fun slice (a, b) = List.tabulate (b - a, fn k => Array.sub (t, a + k))
                val combined = slice (0, p1) @ slice (p3, n) @ slice (p2, p3) @ slice (p1, p2)
                val v = Vector.fromList combined
              in Array.tabulate (n, fn i => Vector.sub (v, i)) end

          val nStarts = Int.min (n, 8)
          val bestArr = ref (nearestNeighbor 0)
          val () = (twoOpt (!bestArr); orOpt (!bestArr); twoOpt (!bestArr))
          val bestCost = ref (tourCost (!bestArr))

          val () =
            let
              fun tryStart s =
                if s >= nStarts then ()
                else
                  let
                    val cand = nearestNeighbor ((s * n) div nStarts)
                    val () = (twoOpt cand; orOpt cand; twoOpt cand)
                    val c = tourCost cand
                  in
                    if c < !bestCost then (bestArr := cand; bestCost := c) else ();
                    tryStart (s + 1)
                  end
            in tryStart 1 end

          (* Iterated local search kicks *)
          val () =
            let
              fun kick k =
                if k >= 12 then ()
                else
                  let
                    val cand = doubleBridge (!bestArr, k + 1)
                    val () = (twoOpt cand; orOpt cand; twoOpt cand)
                    val c = tourCost cand
                  in
                    if c < !bestCost - 1.0e~11 then (bestArr := cand; bestCost := c) else ();
                    kick (k + 1)
                  end
            in kick 0 end

          val tourList = List.tabulate (n, fn i => Array.sub (!bestArr, i))
        in
          {status = Optimal, cost = !bestCost, tour = tourList, isExact = false}
        end
    end

  (* ================================================================
     4. Best-k-Subset Branch-and-Bound (`h05aa` / `h05ab`)
     ================================================================ *)

  fun bestSubset ({n, k, numBest, sense, monotonicity, eval, limits}) : subset_result =
    let
      val lim = Option.getOpt (limits, L.default)
      val () = L.validate lim
      val () =
        if n <= 0 then E.fail (E.InvalidModel, "bestSubset n must be positive")
        else if k < 0 orelse k > n then E.fail (E.InvalidModel, "bestSubset k must satisfy 0 <= k <= n")
        else if numBest <= 0 then E.fail (E.InvalidConfig, "bestSubset numBest must be positive")
        else if n > #maxVars lim then E.fail (E.LimitExceeded, "bestSubset n exceeds maxVars")
        else ()
      val maxNodes = #maxBbNodes lim
      val maxEvals = #maxFuncEvals lim
      val nodesRef = ref 0
      val evalsRef = ref 0
      val cappedRef = ref false
      val sign = case sense of Minimize => 1.0 | Maximize => ~1.0

      fun evalScore (idxs : int list) : real =
        let
          val () = evalsRef := !evalsRef + 1
          val v = eval idxs
          val () = C.checkFinite ("bestSubset eval", v)
        in v end

      (* Keep sorted top-numBest list ordered by sign * score ascending *)
      val topRef = ref ([] : (real * subset_entry) list)

      fun worstKey () : real =
        if List.length (!topRef) < numBest then Real.posInf
        else #1 (List.last (!topRef))

      fun insertTop (idxs : int list, score : real) : unit =
        let
          val key = sign * score
          val entry = {indices = idxs, score = score}
          fun ins [] = [(key, entry)]
            | ins ((k1, e1) :: rest) =
                if key < k1 then (key, entry) :: (k1, e1) :: rest
                else (k1, e1) :: ins rest
          val merged = ins (!topRef)
          val trimmed = if List.length merged > numBest then List.take (merged, numBest) else merged
        in topRef := trimmed end

      (* Determine whether top-down (dropping from full set {0..n-1}) or bottom-up (adding from {}) gives valid lower bound:
         - Minimize + MonotoneDecreasing (e.g., RSS: f(S) >= f(Superset)): top-down bound!
         - Maximize + MonotoneIncreasing (e.g., R^2: -f(S) >= -f(Superset)): top-down bound!
         - Minimize + MonotoneIncreasing (e.g., cost: f(S) >= f(Subset)): bottom-up bound!
         - Maximize + MonotoneDecreasing: bottom-up bound! *)
      val useTopDown =
        (sense = Minimize andalso monotonicity = MonotoneDecreasing)
        orelse (sense = Maximize andalso monotonicity = MonotoneIncreasing)

      (* Top-down B&B: start with full set [0..n-1], drop (n - k) elements.
         At node (curSet, startDropIdx, remDrops): any k-subset of curSet has key >= sign * eval(curSet)! *)
      fun searchTopDown (curSet : int list, curLen : int, startPos : int) : unit =
        if !nodesRef >= maxNodes orelse !evalsRef >= maxEvals then cappedRef := true
        else
          let
            val () = nodesRef := !nodesRef + 1
            val sc = evalScore curSet
            val key = sign * sc
          in
            if key >= worstKey () then ()
            else if curLen = k then insertTop (curSet, sc)
            else
              (* Drop one element at position p >= startPos so remaining elements suffice *)
              let
                val maxDropPos = curLen - 1
                fun dropAt (xs, pos) =
                  let
                    fun go ([], _) = []
                      | go (y :: ys, i) = if i = pos then ys else y :: go (ys, i + 1)
                  in go (xs, 0) end
                (* Order children by best single-drop score for stronger pruning *)
                fun collect (p, acc) =
                  if p > maxDropPos orelse (curLen - 1 - p) < (curLen - k - 1) then List.rev acc
                  else collect (p + 1, (dropAt (curSet, p), p) :: acc)
                val children = collect (startPos, [])
              in
                List.app (fn (childSet, p) =>
                  if not (!cappedRef) then searchTopDown (childSet, curLen - 1, p) else ()) children
              end
          end

      (* Bottom-up B&B: start with [], add k elements from 0..n-1.
         At node (curRev, curLen, nextIdx): any k-superset of curRev has key >= sign * eval(curSet)! *)
      fun searchBottomUp (curRev : int list, curLen : int, nextIdx : int) : unit =
        if !nodesRef >= maxNodes orelse !evalsRef >= maxEvals then cappedRef := true
        else
          let
            val () = nodesRef := !nodesRef + 1
            val curSorted = List.rev curRev
            val sc = if curLen > 0 orelse k = 0 then evalScore curSorted else Real.negInf * sign
            val key = if curLen > 0 orelse k = 0 then sign * sc else Real.negInf
          in
            if curLen > 0 andalso key >= worstKey () then ()
            else if curLen = k then insertTop (curSorted, sc)
            else
              let
                val remNeed = k - curLen
                fun loop idx =
                  if idx + remNeed > n orelse !cappedRef then ()
                  else
                    (searchBottomUp (idx :: curRev, curLen + 1, idx + 1);
                     loop (idx + 1))
              in loop nextIdx end
          end

      val () =
        if k = 0 then insertTop ([], evalScore [])
        else if k = n then
          let val full = List.tabulate (n, fn i => i)
          in insertTop (full, evalScore full) end
        else if useTopDown then
          searchTopDown (List.tabulate (n, fn i => i), n, 0)
        else
          searchBottomUp ([], 0, 0)
    in
      {status = if !cappedRef then MaxNodes else Optimal,
       subsets = List.map #2 (!topRef),
       nodesExplored = !nodesRef,
       funcEvals = !evalsRef}
    end

  (* ================================================================
     5. Exact 0-1 and Bounded Knapsack (DP + Horowitz-Sahni B&B)
     ================================================================ *)

  fun isIntegralReal (x : real) : bool =
    Real.isFinite x andalso Real.abs (x - Real.realRound x) <= 1.0e~9

  fun knapsack01 ({values, weights, capacity, limits}) : knapsack_result =
    let
      val lim = Option.getOpt (limits, L.default)
      val () = L.validate lim
      val n = RealVector.length values
      val () =
        if RealVector.length weights <> n then E.fail (E.ShapeMismatch, "values and weights lengths must match")
        else if n > #maxVars lim then E.fail (E.LimitExceeded, "knapsack item count exceeds maxVars")
        else if not (Real.isFinite capacity) orelse capacity < 0.0 then E.fail (E.InvalidModel, "capacity must be finite and non-negative")
        else (C.checkFiniteVec ("values", values); C.checkFiniteVec ("weights", weights))
      val () =
        let fun chk i = if i >= n then ()
                        else if RealVector.sub (weights, i) < 0.0 then E.fail (E.InvalidModel, "item weights must be non-negative")
                        else chk (i + 1)
        in chk 0 end
    in
      if n = 0 then
        {status = Optimal, totalValue = 0.0, totalWeight = 0.0, counts = Vector.fromList [], nodesExplored = 0}
      else
        let
          val allIntW =
            isIntegralReal capacity andalso
            let fun chk i = if i >= n then true else isIntegralReal (RealVector.sub (weights, i)) andalso chk (i + 1)
            in chk 0 end
          val capInt = if allIntW then Real.round capacity else ~1
          val useDp = allIntW andalso capInt >= 0 andalso capInt <= 4000 andalso n * (capInt + 1) <= 200000
        in
          if useDp then
            (* Exact 0-1 DP with full traceback *)
            let
              val stride = capInt + 1
              val dp = RealArray.array (stride, 0.0)
              val take = Array.array (n * stride, false)
              fun itemLoop i =
                if i >= n then ()
                else
                  let
                    val vi = RealVector.sub (values, i)
                    val wi = Real.round (RealVector.sub (weights, i))
                    fun wLoop w =
                      if w < wi then ()
                      else
                        let val cand = RealArray.sub (dp, w - wi) + vi
                        in
                          if cand > RealArray.sub (dp, w) + 1.0e~12 then
                            (RealArray.update (dp, w, cand);
                             Array.update (take, i * stride + w, true))
                          else ();
                          wLoop (w - 1)
                        end
                  in
                    if vi > 0.0 andalso wi <= capInt then wLoop capInt else ();
                    itemLoop (i + 1)
                  end
              val () = itemLoop 0
              val cntArr = Array.array (n, 0)
              val totW = ref 0.0
              fun trace (i, w) =
                if i < 0 then ()
                else if Array.sub (take, i * stride + w) then
                  let val wi = Real.round (RealVector.sub (weights, i))
                  in Array.update (cntArr, i, 1); totW := !totW + Real.fromInt wi; trace (i - 1, w - wi) end
                else trace (i - 1, w)
              val () = trace (n - 1, capInt)
            in
              {status = Optimal, totalValue = RealArray.sub (dp, capInt),
               totalWeight = !totW, counts = Array.vector cntArr, nodesExplored = 0}
            end
          else
            (* Horowitz-Sahni Branch-and-Bound with exact Dantzig fractional LP upper bound *)
            let
              val maxNodes = #maxBbNodes lim
              (* Keep only positive-value items fitting in capacity; sort by value/weight descending *)
              val items = List.mapPartial (fn i =>
                let val vi = RealVector.sub (values, i)
                    val wi = RealVector.sub (weights, i)
                in if vi > 0.0 andalso wi <= capacity then SOME (i, vi, wi) else NONE end)
                (List.tabulate (n, fn i => i))
              val sorted = Vector.fromList (ListSort.sort (fn ((_, v1, w1), (_, v2, w2)) =>
                let val r1 = if w1 <= 1.0e~15 then Real.posInf else v1 / w1
                    val r2 = if w2 <= 1.0e~15 then Real.posInf else v2 / w2
                in Real.compare (r2, r1) end) items)
              val mIt = Vector.length sorted

              fun upperBound (idx : int, curV : real, remW : real) : real =
                let
                  fun go (k, vAcc, wRem) =
                    if k >= mIt orelse wRem <= 1.0e~15 then vAcc
                    else
                      let val (_, vk, wk) = Vector.sub (sorted, k)
                      in
                        if wk <= wRem then go (k + 1, vAcc + vk, wRem - wk)
                        else vAcc + vk * (wRem / wk)
                      end
                in go (idx, curV, remW) end

              val bestVal = ref 0.0
              val bestW = ref 0.0
              val bestPick = Array.array (mIt, 0)
              val curPick = Array.array (mIt, 0)
              val nodesRef = ref 0
              val cappedRef = ref false

              fun dfs (idx : int, curV : real, curW : real) : unit =
                if !nodesRef >= maxNodes then cappedRef := true
                else
                  let val () = nodesRef := !nodesRef + 1
                  in
                    if curV > !bestVal then
                      (bestVal := curV; bestW := curW;
                       let fun cp k = if k >= mIt then () else (Array.update (bestPick, k, Array.sub (curPick, k)); cp (k + 1))
                       in cp 0 end)
                    else ();
                    if idx >= mIt then ()
                    else if upperBound (idx, curV, capacity - curW) <= !bestVal + 1.0e~11 then ()
                    else
                      let val (_, vi, wi) = Vector.sub (sorted, idx)
                      in
                        (* Branch 1: take item idx *)
                        if curW + wi <= capacity + 1.0e~12 then
                          (Array.update (curPick, idx, 1);
                           dfs (idx + 1, curV + vi, curW + wi);
                           Array.update (curPick, idx, 0))
                        else ();
                        (* Branch 0: skip item idx *)
                        if not (!cappedRef) then dfs (idx + 1, curV, curW) else ()
                      end
                  end
              val () = dfs (0, 0.0, 0.0)
              val countsArr = Array.array (n, 0)
              val () =
                let fun fill k = if k >= mIt then () else
                      (Array.update (countsArr, #1 (Vector.sub (sorted, k)), Array.sub (bestPick, k)); fill (k + 1))
                in fill 0 end
            in
              {status = if !cappedRef then MaxNodes else Optimal,
               totalValue = !bestVal, totalWeight = !bestW,
               counts = Array.vector countsArr, nodesExplored = !nodesRef}
            end
        end
    end

  fun knapsackBounded ({values, weights, upper, capacity, limits}) : knapsack_result =
    let
      val lim = Option.getOpt (limits, L.default)
      val () = L.validate lim
      val n = RealVector.length values
      val () =
        if RealVector.length weights <> n orelse Vector.length upper <> n then
          E.fail (E.ShapeMismatch, "values, weights, and upper lengths must match")
        else if n > #maxVars lim then E.fail (E.LimitExceeded, "knapsack item count exceeds maxVars")
        else if not (Real.isFinite capacity) orelse capacity < 0.0 then
          E.fail (E.InvalidModel, "capacity must be finite and non-negative")
        else (C.checkFiniteVec ("values", values); C.checkFiniteVec ("weights", weights))
      val () =
        let fun chk i = if i >= n then ()
                        else if RealVector.sub (weights, i) < 0.0 orelse Vector.sub (upper, i) < 0 then
                          E.fail (E.InvalidModel, "weights and upper bounds must be non-negative")
                        else chk (i + 1)
        in chk 0 end
    in
      if n = 0 then
        {status = Optimal, totalValue = 0.0, totalWeight = 0.0, counts = Vector.fromList [], nodesExplored = 0}
      else
        (* Binary-splitting reduction to exact 0-1 knapsack: exact and O(sum log upper[i]) items! *)
        let
          val expItemsRev = ref ([] : (int * int * real * real) list) (* (origIdx, mult, val, wt) *)
          val () =
            let
              fun splitItem i =
                if i >= n then ()
                else
                  let
                    val vi = RealVector.sub (values, i)
                    val wi = RealVector.sub (weights, i)
                    val ui = Vector.sub (upper, i)
                    val maxByCap = if wi <= 1.0e~15 then ui else Int.min (ui, Real.floor (capacity / wi))
                    fun emit (rem, p2) =
                      if rem <= 0 then ()
                      else
                        let val take = Int.min (p2, rem)
                        in
                          expItemsRev := (i, take, vi * Real.fromInt take, wi * Real.fromInt take) :: !expItemsRev;
                          emit (rem - take, p2 * 2)
                        end
                  in
                    if vi > 0.0 andalso maxByCap > 0 then emit (maxByCap, 1) else ();
                    splitItem (i + 1)
                  end
            in splitItem 0 end
          val expItems = Vector.fromList (List.rev (!expItemsRev))
          val kExp = Vector.length expItems
          val vExp = RealVector.tabulate (kExp, fn k => #3 (Vector.sub (expItems, k)))
          val wExp = RealVector.tabulate (kExp, fn k => #4 (Vector.sub (expItems, k)))
          val limExp : L.t = {
            maxVars = Int.max (#maxVars lim, kExp + 1),
            maxCons = #maxCons lim, maxNnz = #maxNnz lim, maxSdpDim = #maxSdpDim lim,
            maxIter = #maxIter lim, maxFuncEvals = #maxFuncEvals lim,
            maxBbNodes = #maxBbNodes lim, maxBytes = #maxBytes lim
          }
          val res01 = knapsack01 {values = vExp, weights = wExp, capacity = capacity, limits = SOME limExp}
          val countsArr = Array.array (n, 0)
          val () =
            let
              fun acc k =
                if k >= kExp then ()
                else
                  (if Vector.sub (#counts res01, k) > 0 then
                     let val (origI, mult, _, _) = Vector.sub (expItems, k)
                     in Array.update (countsArr, origI, Array.sub (countsArr, origI) + mult) end
                   else ();
                   acc (k + 1))
            in acc 0 end
        in
          {status = #status res01, totalValue = #totalValue res01, totalWeight = #totalWeight res01,
           counts = Array.vector countsArr, nodesExplored = #nodesExplored res01}
        end
    end
end
