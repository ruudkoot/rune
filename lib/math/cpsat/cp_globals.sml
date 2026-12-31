(* Explaining global and routing propagators for `lib/math/cpsat`:
   - `AllDifferent`: Hall-interval bounds consistency + Regin Hopcroft-Karp
     bipartite matching and Tarjan SCC domain consistency with minimal
     Hall-set clausal explanations and half-reification.
   - `Element`: general affine `target = exprs[index]` bidirectional domain
     and bounds propagation with relaxed explanations.
   - `Table`: Compact-Table (CT) 64-bit word bitset propagator for allowed
     tuples and negated-table forbidden-tuple propagator with half-reification.
   - `Automaton`: layered forward/backward DFA/NFA transition-graph propagator
     over affine expressions with explanations.
   - `Inverse`: bidirectional channeling, contrapositive hole propagation,
     and implied `AllDifferent`.
   - `Circuit` & `Routes`: incremental subtour elimination, open-path cycle
     blocking, Tarjan SCC / depot reachability cut-set pruning and explanations.

   Private module of `lib/math/cpsat` (not exported). *)
structure CpGlobals =
struct
  val zero : IntInf.int = IntInf.fromInt 0
  val one : IntInf.int = IntInf.fromInt 1
  val negOne : IntInf.int = IntInf.fromInt ~1

  structure InfOrd =
  struct
    type ord_key = IntInf.int
    val compare = IntInf.compare
  end
  structure InfMap = OrdMapFn (InfOrd)
  structure InfSet = OrdSetFn (InfOrd)

  (* Exact integer bound condition: (intVar, isLower, threshold). *)
  type bound_cond = int * bool * IntInf.int

  (* Literal view shared with CpEngine. *)
  datatype lit_ref =
      ConstTrue
    | ConstFalse
    | Lit of int

  (* Half-reification enforcement status. *)
  datatype enf_status =
      EnfActive of int list
    | EnfInactive
    | EnfUnit of int * int list
    | EnfOpen

  (* Engine propagator callback interface (avoids cyclic dependency with CpEngine). *)
  type prop_ctx = {
    getLb : int -> IntInf.int,
    getUb : int -> IntInf.int,
    getInitDom : int -> FdDomain.t,
    getInitLb : int -> IntInf.int,
    getInitUb : int -> IntInf.int,
    litValue : int -> int,
    checkEnfs : int list -> enf_status,
    valInDom : int * IntInf.int -> bool,
    explainNotVal : int * IntInf.int * int list * bound_cond list -> int list * bound_cond list,
    explainDomain : int * int list * bound_cond list -> int list * bound_cond list,
    forbidVal : int * IntInf.int * int list * bound_cond list -> int list option,
    tightenLb : int * IntInf.int * int list * bound_cond list -> int list option,
    tightenUb : int * IntInf.int * int list * bound_cond list -> int list option,
    enqueueFalseLit : int * int list * bound_cond list -> int list option,
    enqueueTrueLit : int * int list * bound_cond list -> int list option,
    conflictBounds : int list * bound_cond list -> int list
  }

  (* ---- Precompiled Compact-Table Data ---- *)

  type compiled_table = {
    arity : int,
    numTuples : int,
    numWords : int,
    lastWordMask : Word64.word,
    (* Per column: sorted (value, supportBitset) vector for fast CT intersection. *)
    colSupports : (IntInf.int * Word64.word vector) vector vector
  }

  val wZero : Word64.word = 0w0
  val wOne : Word64.word = 0w1
  val wAll : Word64.word = Word64.notb (0w0 : Word64.word)

  fun compileTable (arity : int, tuples : IntInf.int vector vector) : compiled_table =
    let
      val nT = Vector.length tuples
      val nW = (nT + 63) div 64
      val remBits = nT mod 64
      val lastMask =
        if nW = 0 then wZero
        else if remBits = 0 then wAll
        else Word64.- (Word64.<< (wOne, Word.fromInt remBits), wOne)
      val colSups =
        Vector.tabulate (arity, fn col =>
          let
            fun collect (r, acc) =
              if r >= nT then acc
              else
                let
                  val v = Vector.sub (Vector.sub (tuples, r), col)
                  val arr =
                    case InfMap.find (acc, v) of
                      SOME a => a
                    | NONE => Array.array (nW, wZero)
                  val wi = r div 64
                  val bi = r mod 64
                  val bit = Word64.<< (wOne, Word.fromInt bi)
                in
                  Array.update (arr, wi, Word64.orb (Array.sub (arr, wi), bit));
                  collect (r + 1, InfMap.insert (acc, v, arr))
                end
            val mp = collect (0, InfMap.empty)
          in
            Vector.fromList (List.map (fn (k, a) => (k, Array.vector a)) (InfMap.toList mp))
          end)
    in
      {arity = arity,
       numTuples = nT,
       numWords = nW,
       lastWordMask = lastMask,
       colSupports = colSups}
    end

  (* ---- Precompiled Automaton Data ---- *)

  type compiled_automaton = {
    startingState : IntInf.int,
    finalSet : InfSet.set,
    (* Maps tail state -> list of (label, headState); supports both DFA and NFA. *)
    outTrans : (IntInf.int * IntInf.int) list InfMap.map
  }

  fun compileAutomaton (startingState : IntInf.int,
                        finalStates : IntInf.int vector,
                        transitionTail : IntInf.int vector,
                        transitionHead : IntInf.int vector,
                        transitionLabel : IntInf.int vector) : compiled_automaton =
    let
      val fSet = Vector.foldl (fn (s, a) => InfSet.add (a, s)) InfSet.empty finalStates
      val nt = Vector.length transitionTail
      fun build (i, acc) =
        if i >= nt then acc
        else
          let
            val tail = Vector.sub (transitionTail, i)
            val head = Vector.sub (transitionHead, i)
            val lbl = Vector.sub (transitionLabel, i)
            val prev = Option.getOpt (InfMap.find (acc, tail), [])
          in
            build (i + 1, InfMap.insert (acc, tail, (lbl, head) :: prev))
          end
    in
      {startingState = startingState,
       finalSet = fSet,
       outTrans = build (0, InfMap.empty)}
    end

  (* ---- Precompiled Circuit / Routes Adjacency ---- *)

  type compiled_graph = {
    numNodes : int,
    nodeList : int vector,
    nodeToDense : int IntMap.map,
    tails : int vector,     (* dense 0..numNodes-1 *)
    heads : int vector,     (* dense 0..numNodes-1 *)
    lits : lit_ref vector,
    outArcs : int vector vector,
    inArcs : int vector vector,
    selfArc : int option vector,
    depotDense : int option (* dense index of original node 0 if present *)
  }

  fun compileGraph (tails : int vector, heads : int vector, lits : lit_ref vector) : compiled_graph =
    let
      val m = Vector.length tails
      val nodeSet =
        let
          fun scan (i, s) =
            if i >= m then s
            else scan (i + 1, IntSet.add (IntSet.add (s, Vector.sub (tails, i)), Vector.sub (heads, i)))
        in scan (0, IntSet.empty) end
      val nodes = Vector.fromList (IntSet.toList nodeSet)
      val n = Vector.length nodes
      val toDense =
        Vector.foldli (fn (idx, u, mp) => IntMap.insert (mp, u, idx)) IntMap.empty nodes
      val dTails = Vector.map (fn u => IntMap.lookup (toDense, u)) tails
      val dHeads = Vector.map (fn u => IntMap.lookup (toDense, u)) heads
      val outArr = Array.array (n, [] : int list)
      val inArr = Array.array (n, [] : int list)
      val selfArr = Array.array (n, NONE : int option)
      val () =
        let
          fun loop e =
            if e >= m then ()
            else
              let
                val t = Vector.sub (dTails, e)
                val h = Vector.sub (dHeads, e)
              in
                Array.update (outArr, t, e :: Array.sub (outArr, t));
                Array.update (inArr, h, e :: Array.sub (inArr, h));
                if t = h then Array.update (selfArr, t, SOME e) else ();
                loop (e + 1)
              end
        in loop 0 end
    in
      {numNodes = n,
       nodeList = nodes,
       nodeToDense = toDense,
       tails = dTails,
       heads = dHeads,
       lits = lits,
       outArcs = Vector.tabulate (n, fn u => Vector.fromList (List.rev (Array.sub (outArr, u)))),
       inArcs = Vector.tabulate (n, fn u => Vector.fromList (List.rev (Array.sub (inArr, u)))),
       selfArc = Array.vector selfArr,
       depotDense = IntMap.find (toDense, 0)}
    end

  (* ---- Small Helpers ---- *)

  fun litRefVal (ctx : prop_ctx, lr : lit_ref) : int =
    case lr of
      ConstTrue => 1
    | ConstFalse => ~1
    | Lit l => #litValue ctx l

  (* Append the currently-FALSE literal justifying `lr` having its current value. *)
  fun explainLitRef (ctx : prop_ctx, lr : lit_ref, acc : int list) : int list =
    case lr of
      ConstTrue => acc
    | ConstFalse => acc
    | Lit l =>
        let val v = #litValue ctx l
        in if v = 1 then (~l) :: acc else if v = ~1 then l :: acc else acc end

  (* Enumerate active domain values of variable `v` if span <= maxSpan. *)
  fun activeDomValues (ctx : prop_ctx, v : int, maxSpan : int) : IntInf.int list option =
    let
      val lo = #getLb ctx v
      val hi = #getUb ctx v
      val span = IntInf.+ (IntInf.- (hi, lo), one)
    in
      if IntInf.> (span, IntInf.fromInt maxSpan) then NONE
      else
        let
          val dom = FdDomain.inter (#getInitDom ctx v,
                                    FdDomain.interval (FdDomain.Finite lo, FdDomain.Finite hi))
        in
          case FdDomain.toList dom of
            NONE => NONE
          | SOME xs => SOME (List.filter (fn x => #valInDom ctx (v, x)) xs)
        end
    end

  (* Explain why `v` must take a value inside `allowedSet` (non-empty finite set):
     bounds `v >= min(allowedSet)`, `v <= max(allowedSet)` plus `explainNotVal`
     for every value in `initDom(v) intersect [minA, maxA] \ allowedSet`. *)
  fun explainInSet (ctx : prop_ctx, v : int, allowed : InfSet.set,
                    minA : IntInf.int, maxA : IntInf.int,
                    fAcc : int list, bAcc : bound_cond list) : int list * bound_cond list =
    let
      val b1 = if IntInf.> (minA, #getInitLb ctx v) then (v, true, minA) :: bAcc else bAcc
      val b2 = if IntInf.< (maxA, #getInitUb ctx v) then (v, false, maxA) :: b1 else b1
      val subDom = FdDomain.inter (#getInitDom ctx v,
                                   FdDomain.interval (FdDomain.Finite minA, FdDomain.Finite maxA))
    in
      case FdDomain.toList subDom of
        NONE => #explainDomain ctx (v, fAcc, b2)
      | SOME vals =>
          List.foldl (fn (val0, (fs, bs)) =>
            if InfSet.member (allowed, val0) then (fs, bs)
            else #explainNotVal ctx (v, val0, fs, bs)) (fAcc, b2) vals
    end

  (* ---- 1. AllDifferent Propagator (Bounds Hall Intervals + Regin Matching/SCC) ---- *)

  fun propAllDiff (ctx : prop_ctx, enfs : int list, xs : int vector) : int list option =
    let
      val n = Vector.length xs

      (* Fast fixed-value duplicate detection & endpoint pruning. *)
      fun fixedPass (enfF : int list, uEnfOpt : int option) : int list option =
        let
          fun scan (i, seen) =
            if i >= n then NONE
            else
              let
                val x = Vector.sub (xs, i)
                val lo = #getLb ctx x
                val hi = #getUb ctx x
              in
                if lo = hi then
                  case InfMap.find (seen, lo) of
                    SOME y =>
                      let val bcs = [(x, true, lo), (x, false, lo), (y, true, lo), (y, false, lo)]
                      in
                        case uEnfOpt of
                          SOME uEnf => #enqueueFalseLit ctx (uEnf, enfF, bcs)
                        | NONE => SOME (#conflictBounds ctx (enfF, bcs))
                      end
                  | NONE =>
                      (case uEnfOpt of
                         SOME _ => scan (i + 1, InfMap.insert (seen, lo, x))
                       | NONE =>
                           let
                             val xBcs = [(x, true, lo), (x, false, lo)]
                             fun prune j =
                               if j >= n then NONE
                               else if j = i then prune (j + 1)
                               else
                                 let val y = Vector.sub (xs, j)
                                 in
                                   if #valInDom ctx (y, lo) then
                                     case #forbidVal ctx (y, lo, enfF, xBcs) of
                                       SOME cf => SOME cf
                                     | NONE => prune (j + 1)
                                   else prune (j + 1)
                                 end
                           in
                             case prune 0 of
                               SOME cf => SOME cf
                             | NONE => scan (i + 1, InfMap.insert (seen, lo, x))
                           end)
                else scan (i + 1, seen)
              end
        in
          scan (0, InfMap.empty)
        end

      (* Bounds-consistency Hall-interval propagator with minimal relaxed explanations. *)
      fun hallIntervalsPass (enfF : int list, uEnfOpt : int option) : int list option =
        if n <= 2 orelse n > 160 then NONE
        else
          let
            val lbs = Vector.tabulate (n, fn i => #getLb ctx (Vector.sub (xs, i)))
            val ubs = Vector.tabulate (n, fn i => #getUb ctx (Vector.sub (xs, i)))
            val byLbDesc =
              Vector.fromList
                (ListSort.sort (fn (i, j) => IntInf.compare (Vector.sub (lbs, j), Vector.sub (lbs, i)))
                  (List.tabulate (n, fn i => i)))
            val uniqUbs =
              ListSort.sortUnique IntInf.compare (List.tabulate (n, fn i => Vector.sub (ubs, i)))

            fun checkUbs [] = NONE
              | checkUbs (rVal :: restUbs) =
                  let
                    (* Scan variables in descending lb order, counting those with ub <= rVal *)
                    fun scanLb (pos, cnt, hallRev) =
                      if pos >= n then NONE
                      else
                        let val idx = Vector.sub (byLbDesc, pos)
                        in
                          if IntInf.> (Vector.sub (ubs, idx), rVal) then
                            scanLb (pos + 1, cnt, hallRev)
                          else
                            let
                              val lVal = Vector.sub (lbs, idx)
                              val cnt' = cnt + 1
                              val hallRev' = idx :: hallRev
                              (* Only inspect Hall condition at end of an equal-lb group *)
                              val nextSameLb =
                                let
                                  fun peek p =
                                    if p >= n then false
                                    else
                                      let val nxt = Vector.sub (byLbDesc, p)
                                      in
                                        if IntInf.> (Vector.sub (ubs, nxt), rVal) then peek (p + 1)
                                        else Vector.sub (lbs, nxt) = lVal
                                      end
                                in peek (pos + 1) end
                            in
                              if nextSameLb then scanLb (pos + 1, cnt', hallRev')
                              else
                                let
                                  val width = IntInf.+ (IntInf.- (rVal, lVal), one)
                                  val cntInf = IntInf.fromInt cnt'
                                in
                                  if IntInf.> (cntInf, width) then
                                    (* Hall interval overload conflict! *)
                                    let
                                      val bcs =
                                        List.foldl (fn (hIdx, acc) =>
                                          let val v = Vector.sub (xs, hIdx)
                                          in (v, true, lVal) :: (v, false, rVal) :: acc end) [] hallRev'
                                    in
                                      case uEnfOpt of
                                        SOME uEnf => #enqueueFalseLit ctx (uEnf, enfF, bcs)
                                      | NONE => SOME (#conflictBounds ctx (enfF, bcs))
                                    end
                                  else if cntInf = width andalso not (isSome uEnfOpt) then
                                    (* Tight Hall interval [lVal, rVal]: push outside vars out! *)
                                    let
                                      val inHall = Array.array (n, false)
                                      val () = List.app (fn hIdx => Array.update (inHall, hIdx, true)) hallRev'
                                      val hallBcs =
                                        List.foldl (fn (hIdx, acc) =>
                                          let val v = Vector.sub (xs, hIdx)
                                          in (v, true, lVal) :: (v, false, rVal) :: acc end) [] hallRev'
                                      fun pushOthers j =
                                        if j >= n then NONE
                                        else if Array.sub (inHall, j) then pushOthers (j + 1)
                                        else
                                          let
                                            val y = Vector.sub (xs, j)
                                            val ly = #getLb ctx y
                                            val uy = #getUb ctx y
                                            val r1 =
                                              if IntInf.>= (ly, lVal) andalso IntInf.<= (ly, rVal) then
                                                #tightenLb ctx (y, IntInf.+ (rVal, one), enfF, (y, true, lVal) :: hallBcs)
                                              else NONE
                                          in
                                            case r1 of
                                              SOME cf => SOME cf
                                            | NONE =>
                                                let
                                                  val r2 =
                                                    if IntInf.>= (uy, lVal) andalso IntInf.<= (uy, rVal) then
                                                      #tightenUb ctx (y, IntInf.- (lVal, one), enfF, (y, false, rVal) :: hallBcs)
                                                    else NONE
                                                in
                                                  case r2 of
                                                    SOME cf => SOME cf
                                                  | NONE => pushOthers (j + 1)
                                                end
                                          end
                                    in
                                      case pushOthers 0 of
                                        SOME cf => SOME cf
                                      | NONE => scanLb (pos + 1, cnt', hallRev')
                                    end
                                  else scanLb (pos + 1, cnt', hallRev')
                                end
                            end
                        end
                  in
                    case scanLb (0, 0, []) of
                      SOME cf => SOME cf
                    | NONE => checkUbs restUbs
                  end
          in
            checkUbs uniqUbs
          end

      (* Regin bipartite matching (Hopcroft-Karp) + Tarjan SCC domain propagator. *)
      fun reginPass (enfF : int list, uEnfOpt : int option) : int list option =
        if n <= 2 orelse n > 64 then NONE
        else
          let
            (* Collect active domains only if all variables have small active span *)
            fun gather (i, acc, valToId, idToValRev, nextId) =
              if i >= n then SOME (Vector.fromList (List.rev acc), Vector.fromList (List.rev idToValRev), nextId)
              else
                case activeDomValues (ctx, Vector.sub (xs, i), 64) of
                  NONE => NONE
                | SOME vals =>
                    let
                      fun mapVals ([], idsRev, mp, revV, nid) =
                            (Vector.fromList (List.rev idsRev), mp, revV, nid)
                        | mapVals (v :: vs, idsRev, mp, revV, nid) =
                            (case InfMap.find (mp, v) of
                               SOME id => mapVals (vs, id :: idsRev, mp, revV, nid)
                             | NONE =>
                                 if nid >= 256 then (Vector.fromList [], mp, revV, 257)
                                 else mapVals (vs, nid :: idsRev, InfMap.insert (mp, v, nid), v :: revV, nid + 1))
                      val (vIds, mp', revV', nid') = mapVals (vals, [], valToId, idToValRev, nextId)
                    in
                      if nid' > 256 then NONE
                      else gather (i + 1, vIds :: acc, mp', revV', nid')
                    end
          in
            case gather (0, [], InfMap.empty, [], 0) of
              NONE => NONE
            | SOME (varAdj, idToVal, m) =>
                let
                  val varToVal = Array.array (n, ~1)
                  val valToVar = Array.array (m, ~1)
                  val dist = Array.array (n, ~1)

                  (* Greedy initial matching *)
                  val matchCnt = ref 0
                  val () =
                    let
                      fun init i =
                        if i >= n then ()
                        else
                          let
                            val adj = Vector.sub (varAdj, i)
                            val k = Vector.length adj
                            fun pick t =
                              if t >= k then ()
                              else
                                let val w = Vector.sub (adj, t)
                                in
                                  if Array.sub (valToVar, w) < 0 then
                                    (Array.update (varToVal, i, w);
                                     Array.update (valToVar, w, i);
                                     matchCnt := !matchCnt + 1)
                                  else pick (t + 1)
                                end
                          in pick 0; init (i + 1) end
                    in init 0 end

                  (* Hopcroft-Karp BFS + DFS *)
                  fun bfs () : bool =
                    let
                      val foundFree = ref false
                      val q = ref (Queue.empty : int Queue.t)
                      fun initQ i =
                        if i >= n then ()
                        else
                          (if Array.sub (varToVal, i) < 0 then
                             (Array.update (dist, i, 0); q := Queue.enqueue (!q, i))
                           else Array.update (dist, i, ~1);
                           initQ (i + 1))
                      val () = initQ 0
                      fun drain () =
                        case Queue.dequeue (!q) of
                          NONE => !foundFree
                        | SOME (u, q') =>
                            let
                              val () = q := q'
                              val du = Array.sub (dist, u)
                              val adj = Vector.sub (varAdj, u)
                              val () = Vector.app (fn w =>
                                let val u2 = Array.sub (valToVar, w)
                                in
                                  if u2 < 0 then foundFree := true
                                  else if Array.sub (dist, u2) < 0 then
                                    (Array.update (dist, u2, du + 1);
                                     q := Queue.enqueue (!q, u2))
                                  else ()
                                end) adj
                            in drain () end
                    in drain () end

                  fun dfs (u : int) : bool =
                    let
                      val du = Array.sub (dist, u)
                      val adj = Vector.sub (varAdj, u)
                      val k = Vector.length adj
                      fun tryIdx t =
                        if t >= k then (Array.update (dist, u, ~1); false)
                        else
                          let
                            val w = Vector.sub (adj, t)
                            val u2 = Array.sub (valToVar, w)
                          in
                            if u2 < 0 orelse (Array.sub (dist, u2) = du + 1 andalso dfs u2) then
                              (Array.update (varToVal, u, w);
                               Array.update (valToVar, w, u);
                               true)
                            else tryIdx (t + 1)
                          end
                    in tryIdx 0 end

                  fun hopcroftKarp () =
                    if !matchCnt >= n then ()
                    else if not (bfs ()) then ()
                    else
                      let
                        fun aug i =
                          if i >= n then ()
                          else
                            (if Array.sub (varToVal, i) < 0 andalso dfs i then
                               matchCnt := !matchCnt + 1
                             else ();
                             aug (i + 1))
                      in aug 0; hopcroftKarp () end

                  val () = hopcroftKarp ()
                in
                  if !matchCnt < n then
                    (* Minimal Hall-set extraction from an unmatched variable via alternating BFS *)
                    let
                      fun findUnmatched i =
                        if i >= n then 0
                        else if Array.sub (varToVal, i) < 0 then i
                        else findUnmatched (i + 1)
                      val u0 = findUnmatched 0
                      val visVar = Array.array (n, false)
                      val visVal = Array.array (m, false)
                      val () = Array.update (visVar, u0, true)
                      val q = ref (Queue.enqueue (Queue.empty, u0))
                      val hVars = ref [u0]
                      val hVals = ref ([] : IntInf.int list)
                      fun collectHall () =
                        case Queue.dequeue (!q) of
                          NONE => ()
                        | SOME (u, q') =>
                            (q := q';
                             Vector.app (fn w =>
                               if not (Array.sub (visVal, w)) then
                                 (Array.update (visVal, w, true);
                                  hVals := Vector.sub (idToVal, w) :: !hVals;
                                  let val u2 = Array.sub (valToVar, w)
                                  in
                                    if u2 >= 0 andalso not (Array.sub (visVar, u2)) then
                                      (Array.update (visVar, u2, true);
                                       hVars := u2 :: !hVars;
                                       q := Queue.enqueue (!q, u2))
                                    else ()
                                  end)
                               else ()) (Vector.sub (varAdj, u));
                             collectHall ())
                      val () = collectHall ()
                      val (fExpl, bExpl) =
                        case !hVals of
                          [] =>
                            let val v0 = Vector.sub (xs, u0)
                            in #explainDomain ctx (v0, enfF, []) end
                        | vFirst :: vRest =>
                            let
                              val valSet = List.foldl (fn (v, s) => InfSet.add (s, v)) InfSet.empty (!hVals)
                              val minH = List.foldl IntInf.min vFirst vRest
                              val maxH = List.foldl IntInf.max vFirst vRest
                            in
                              List.foldl (fn (uIdx, (fs, bs)) =>
                                explainInSet (ctx, Vector.sub (xs, uIdx), valSet, minH, maxH, fs, bs))
                                (enfF, []) (!hVars)
                            end
                    in
                      case uEnfOpt of
                        SOME uEnf => #enqueueFalseLit ctx (uEnf, fExpl, bExpl)
                      | NONE => SOME (#conflictBounds ctx (fExpl, bExpl))
                    end
                  else if isSome uEnfOpt then NONE
                  else
                    (* Maximum matching of size n exists: build Regin residual graph on 0..m-1 *)
                    let
                      val outAdj = Array.array (m, [] : int list)
                      val revAdj = Array.array (m, [] : int list)
                      val () =
                        let
                          fun addVar u =
                            if u >= n then ()
                            else
                              let val mu = Array.sub (varToVal, u)
                              in
                                Vector.app (fn w =>
                                  if w <> mu then
                                    (Array.update (outAdj, mu, w :: Array.sub (outAdj, mu));
                                     Array.update (revAdj, w, mu :: Array.sub (revAdj, w)))
                                  else ()) (Vector.sub (varAdj, u));
                                addVar (u + 1)
                              end
                        in addVar 0 end

                      (* Reverse BFS from all free (unmatched) values *)
                      val reachFree = Array.array (m, false)
                      val qF = ref (Queue.empty : int Queue.t)
                      val () =
                        let
                          fun initFree w =
                            if w >= m then ()
                            else
                              (if Array.sub (valToVar, w) < 0 then
                                 (Array.update (reachFree, w, true);
                                  qF := Queue.enqueue (!qF, w))
                               else ();
                               initFree (w + 1))
                        in initFree 0 end
                      fun bfsFree () =
                        case Queue.dequeue (!qF) of
                          NONE => ()
                        | SOME (w, q') =>
                            (qF := q';
                             List.app (fn prev =>
                               if not (Array.sub (reachFree, prev)) then
                                 (Array.update (reachFree, prev, true);
                                  qF := Queue.enqueue (!qF, prev))
                               else ()) (Array.sub (revAdj, w));
                             bfsFree ())
                      val () = bfsFree ()

                      (* Tarjan SCC on residual graph *)
                      val (_, compOf) = DigraphOrder.sccInt (m, fn w => Array.sub (outAdj, w))

                      (* Compute exact Hall explanation for dead edge (u, w) via forward BFS from w *)
                      fun explainHallFor (wStart : int) : int list * bound_cond list =
                        let
                          val vis = Array.array (m, false)
                          val () = Array.update (vis, wStart, true)
                          val q = ref (Queue.enqueue (Queue.empty, wStart))
                          val rVals = ref [Vector.sub (idToVal, wStart)]
                          val rVars = ref ([] : int list)
                          fun go () =
                            case Queue.dequeue (!q) of
                              NONE => ()
                            | SOME (w, q') =>
                                (q := q';
                                 let val ux = Array.sub (valToVar, w)
                                 in if ux >= 0 then rVars := ux :: !rVars else () end;
                                 List.app (fn nxt =>
                                   if not (Array.sub (vis, nxt)) then
                                     (Array.update (vis, nxt, true);
                                      rVals := Vector.sub (idToVal, nxt) :: !rVals;
                                      q := Queue.enqueue (!q, nxt))
                                   else ()) (Array.sub (outAdj, w));
                                 go ())
                          val () = go ()
                          val vFirst = hd (!rVals)
                          val vRest = tl (!rVals)
                          val valSet = List.foldl (fn (v, s) => InfSet.add (s, v)) InfSet.empty (!rVals)
                          val minH = List.foldl IntInf.min vFirst vRest
                          val maxH = List.foldl IntInf.max vFirst vRest
                        in
                          List.foldl (fn (uIdx, (fs, bs)) =>
                            explainInSet (ctx, Vector.sub (xs, uIdx), valSet, minH, maxH, fs, bs))
                            (enfF, []) (!rVars)
                        end

                      (* Prune every dead non-matching edge (u, w) *)
                      fun pruneVars u =
                        if u >= n then NONE
                        else
                          let
                            val x = Vector.sub (xs, u)
                            val mu = Array.sub (varToVal, u)
                            val cu = Array.sub (compOf, mu)
                            val adj = Vector.sub (varAdj, u)
                            val k = Vector.length adj
                            fun scan t =
                              if t >= k then pruneVars (u + 1)
                              else
                                let val w = Vector.sub (adj, t)
                                in
                                  if w <> mu andalso Array.sub (compOf, w) <> cu
                                     andalso not (Array.sub (reachFree, w)) then
                                    let
                                      val valW = Vector.sub (idToVal, w)
                                      val (fExpl, bExpl) = explainHallFor w
                                    in
                                      case #forbidVal ctx (x, valW, fExpl, bExpl) of
                                        SOME cf => SOME cf
                                      | NONE => scan (t + 1)
                                    end
                                  else scan (t + 1)
                                end
                          in scan 0 end
                    in
                      pruneVars 0
                    end
                end
          end
    in
      if n <= 1 then NONE
      else
        case #checkEnfs ctx enfs of
          EnfInactive => NONE
        | EnfOpen => NONE
        | EnfUnit (uEnf, enfF) =>
            (case fixedPass (enfF, SOME uEnf) of
               SOME cf => SOME cf
             | NONE =>
                 (case hallIntervalsPass (enfF, SOME uEnf) of
                    SOME cf => SOME cf
                  | NONE => reginPass (enfF, SOME uEnf)))
        | EnfActive enfF =>
            (case fixedPass (enfF, NONE) of
               SOME cf => SOME cf
             | NONE =>
                 (case hallIntervalsPass (enfF, NONE) of
                    SOME cf => SOME cf
                  | NONE => reginPass (enfF, NONE)))
    end

  (* ---- 2. Element Propagator: target = exprs[index] ---- *)

  fun propElement (ctx : prop_ctx, enfs : int list, idx : int, tgt : int, xs : int vector)
      : int list option =
    let
      val k = Vector.length xs
      val maxIdx = IntInf.fromInt (k - 1)
    in
      if k = 0 then NONE
      else
        case #checkEnfs ctx enfs of
          EnfInactive => NONE
        | EnfOpen => NONE
        | EnfUnit (uEnf, enfF) =>
            let
              val rawLo = #getLb ctx idx
              val rawHi = #getUb ctx idx
            in
              if IntInf.< (rawHi, zero) then
                #enqueueFalseLit ctx (uEnf, enfF, [(idx, false, rawHi)])
              else if IntInf.> (rawLo, maxIdx) then
                #enqueueFalseLit ctx (uEnf, enfF, [(idx, true, rawLo)])
              else
                let
                  val iLo = IntInf.toInt (IntInf.max (zero, rawLo))
                  val iHi = IntInf.toInt (IntInf.min (maxIdx, rawHi))
                  val lt = #getLb ctx tgt
                  val ut = #getUb ctx tgt
                  fun anyMatch (i, fs, bs) =
                    if i > iHi then (false, fs, bs)
                    else if not (#valInDom ctx (idx, IntInf.fromInt i)) then
                      let val (fs', bs') = #explainNotVal ctx (idx, IntInf.fromInt i, fs, bs)
                      in anyMatch (i + 1, fs', bs') end
                    else
                      let
                        val xv = Vector.sub (xs, i)
                        val lx = #getLb ctx xv
                        val ux = #getUb ctx xv
                      in
                        if IntInf.< (ux, lt) then
                          anyMatch (i + 1, fs, (xv, false, ux) :: (tgt, true, IntInf.+ (ux, one)) :: bs)
                        else if IntInf.> (lx, ut) then
                          anyMatch (i + 1, fs, (xv, true, lx) :: (tgt, false, IntInf.- (lx, one)) :: bs)
                        else (true, fs, bs)
                      end
                  val (ok, fs, bs) = anyMatch (iLo, enfF, [(idx, true, rawLo), (idx, false, rawHi)])
                in
                  if ok then NONE
                  else #enqueueFalseLit ctx (uEnf, fs, bs)
                end
            end
        | EnfActive enfF =>
            let
              val rawLo = #getLb ctx idx
              val rawHi = #getUb ctx idx
            in
              if IntInf.< (rawLo, zero) then #tightenLb ctx (idx, zero, enfF, [])
              else if IntInf.> (rawHi, maxIdx) then #tightenUb ctx (idx, maxIdx, enfF, [])
              else
                let
                  val iLo = IntInf.toInt rawLo
                  val iHi = IntInf.toInt rawHi
                  val lt = #getLb ctx tgt
                  val ut = #getUb ctx tgt

                  (* Pass 1: filter unsupported indices with exact relaxed explanations *)
                  fun filterIdx (i, supRev) =
                    if i > iHi then (NONE, List.rev supRev)
                    else if not (#valInDom ctx (idx, IntInf.fromInt i)) then
                      filterIdx (i + 1, supRev)
                    else
                      let
                        val xv = Vector.sub (xs, i)
                        val lx = #getLb ctx xv
                        val ux = #getUb ctx xv
                      in
                        if IntInf.< (ux, lt) then
                          let val bcs = [(xv, false, ux), (tgt, true, IntInf.+ (ux, one))]
                          in
                            case #forbidVal ctx (idx, IntInf.fromInt i, enfF, bcs) of
                              SOME cf => (SOME cf, [])
                            | NONE => filterIdx (i + 1, supRev)
                          end
                        else if IntInf.> (lx, ut) then
                          let val bcs = [(xv, true, lx), (tgt, false, IntInf.- (lx, one))]
                          in
                            case #forbidVal ctx (idx, IntInf.fromInt i, enfF, bcs) of
                              SOME cf => (SOME cf, [])
                            | NONE => filterIdx (i + 1, supRev)
                          end
                        else
                          (* Domain-level intersection check when xv has small domain *)
                          case activeDomValues (ctx, xv, 32) of
                            SOME xVals =>
                              if List.exists (fn v => #valInDom ctx (tgt, v)) xVals then
                                filterIdx (i + 1, i :: supRev)
                              else
                                let
                                  val (fs1, bs1) = #explainDomain ctx (xv, enfF, [])
                                  val (fs2, bs2) =
                                    List.foldl (fn (v, (fs, bs)) => #explainNotVal ctx (tgt, v, fs, bs))
                                      (fs1, bs1) xVals
                                in
                                  case #forbidVal ctx (idx, IntInf.fromInt i, fs2, bs2) of
                                    SOME cf => (SOME cf, [])
                                  | NONE => filterIdx (i + 1, supRev)
                                end
                          | NONE => filterIdx (i + 1, i :: supRev)
                      end
                in
                  case filterIdx (iLo, []) of
                    (SOME cf, _) => SOME cf
                  | (NONE, []) =>
                      let
                        val (fs, bs) = #explainDomain ctx (idx, enfF, [])
                        val (fs2, bs2) = #explainDomain ctx (tgt, fs, bs)
                        val (fs3, bs3) =
                          let
                            fun addXs (i, fA, bA) =
                              if i > iHi then (fA, bA)
                              else
                                let val (fA', bA') = #explainDomain ctx (Vector.sub (xs, i), fA, bA)
                                in addXs (i + 1, fA', bA') end
                          in addXs (iLo, fs2, bs2) end
                      in
                        SOME (#conflictBounds ctx (fs3, bs3))
                      end
                  | (NONE, supList) =>
                      let
                        (* Tighten target bounds from supported indices *)
                        val firstI = hd supList
                        val lastI = List.last supList
                        val minV =
                          List.foldl (fn (i, m) => IntInf.min (m, #getLb ctx (Vector.sub (xs, i))))
                            (#getLb ctx (Vector.sub (xs, firstI))) (tl supList)
                        val maxV =
                          List.foldl (fn (i, m) => IntInf.max (m, #getUb ctx (Vector.sub (xs, i))))
                            (#getUb ctx (Vector.sub (xs, firstI))) (tl supList)
                        val (idxFs, idxBs) = #explainDomain ctx (idx, enfF, [])
                        val lbBcs =
                          List.foldl (fn (i, acc) => (Vector.sub (xs, i), true, minV) :: acc) idxBs supList
                        val ubBcs =
                          List.foldl (fn (i, acc) => (Vector.sub (xs, i), false, maxV) :: acc) idxBs supList
                      in
                        case #tightenLb ctx (tgt, minV, idxFs, lbBcs) of
                          SOME cf => SOME cf
                        | NONE =>
                            (case #tightenUb ctx (tgt, maxV, idxFs, ubBcs) of
                               SOME cf => SOME cf
                             | NONE =>
                                 if firstI = lastI then
                                   (* Unique supported index: full bidirectional channeling xs[i] = tgt! *)
                                   let
                                     val xv = Vector.sub (xs, firstI)
                                     val iInf = IntInf.fromInt firstI
                                     val eqBs = [(idx, true, iInf), (idx, false, iInf)]
                                     val lt2 = #getLb ctx tgt
                                     val ut2 = #getUb ctx tgt
                                   in
                                     case #tightenLb ctx (xv, lt2, enfF, (tgt, true, lt2) :: eqBs) of
                                       SOME cf => SOME cf
                                     | NONE =>
                                         (case #tightenUb ctx (xv, ut2, enfF, (tgt, false, ut2) :: eqBs) of
                                            SOME cf => SOME cf
                                          | NONE =>
                                              (* Mirror interior domain holes when small *)
                                              let
                                                val r1 =
                                                  case activeDomValues (ctx, xv, 32) of
                                                    NONE => NONE
                                                  | SOME xvs =>
                                                      let
                                                        fun go [] = NONE
                                                          | go (v :: vs) =
                                                              if not (#valInDom ctx (tgt, v)) then
                                                                let val (fs, bs) = #explainNotVal ctx (tgt, v, enfF, eqBs)
                                                                in
                                                                  case #forbidVal ctx (xv, v, fs, bs) of
                                                                    SOME cf => SOME cf
                                                                  | NONE => go vs
                                                                end
                                                              else go vs
                                                      in go xvs end
                                              in
                                                case r1 of
                                                  SOME cf => SOME cf
                                                | NONE =>
                                                    (case activeDomValues (ctx, tgt, 32) of
                                                       NONE => NONE
                                                     | SOME tvs =>
                                                         let
                                                           fun go [] = NONE
                                                             | go (v :: vs) =
                                                                 if not (#valInDom ctx (xv, v)) then
                                                                   let val (fs, bs) = #explainNotVal ctx (xv, v, enfF, eqBs)
                                                                   in
                                                                     case #forbidVal ctx (tgt, v, fs, bs) of
                                                                       SOME cf => SOME cf
                                                                     | NONE => go vs
                                                                   end
                                                                 else go vs
                                                         in go tvs end)
                                              end)
                                   end
                                 else
                                   (* Multiple indices: prune interior target values lacking support in all supList *)
                                   case activeDomValues (ctx, tgt, 32) of
                                     NONE => NONE
                                   | SOME tVals =>
                                       let
                                         fun checkT [] = NONE
                                           | checkT (v :: vs) =
                                               if List.exists (fn i => #valInDom ctx (Vector.sub (xs, i), v)) supList then
                                                 checkT vs
                                               else
                                                 let
                                                   val (fs, bs) =
                                                     List.foldl (fn (i, (fA, bA)) =>
                                                       #explainNotVal ctx (Vector.sub (xs, i), v, fA, bA))
                                                       (idxFs, idxBs) supList
                                                 in
                                                   case #forbidVal ctx (tgt, v, fs, bs) of
                                                     SOME cf => SOME cf
                                                   | NONE => checkT vs
                                                 end
                                       in checkT tVals end)
                      end
                end
            end
    end

  (* ---- 3. Compact-Table (Positive) & Forbidden-Tuple (Negated) Table Propagator ---- *)

  fun explainOtherCols (ctx : prop_ctx, xs : int vector, skipCol : int, enfF : int list)
      : int list * bound_cond list =
    let
      val k = Vector.length xs
      fun go (j, fs, bs) =
        if j >= k then (fs, bs)
        else if j = skipCol then go (j + 1, fs, bs)
        else
          let val (fs', bs') = #explainDomain ctx (Vector.sub (xs, j), fs, bs)
          in go (j + 1, fs', bs') end
    in
      go (0, enfF, [])
    end

  fun explainColsPrefix (ctx : prop_ctx, xs : int vector, upTo : int, enfF : int list)
      : int list * bound_cond list =
    let
      fun go (j, fs, bs) =
        if j > upTo then (fs, bs)
        else
          let val (fs', bs') = #explainDomain ctx (Vector.sub (xs, j), fs, bs)
          in go (j + 1, fs', bs') end
    in
      go (0, enfF, [])
    end

  fun propTable (ctx : prop_ctx,
                 enfs : int list,
                 xs : int vector,
                 tuples : IntInf.int vector vector,
                 ctOpt : compiled_table option,
                 negated : bool) : int list option =
    let
      val k = Vector.length xs
    in
      if k = 0 then NONE
      else
        case #checkEnfs ctx enfs of
          EnfInactive => NONE
        | EnfOpen => NONE
        | EnfUnit (uEnf, enfF) =>
            if negated then
              (* Half-reified negated table: if all fixed and matches a forbidden tuple -> ~uEnf *)
              let
                fun allF j = j >= k orelse (#getLb ctx (Vector.sub (xs, j)) = #getUb ctx (Vector.sub (xs, j)) andalso allF (j + 1))
              in
                if allF 0 then
                  let
                    fun matchRow row =
                      let fun go j = j >= k orelse (#getLb ctx (Vector.sub (xs, j)) = Vector.sub (row, j) andalso go (j + 1))
                      in go 0 end
                  in
                    if Vector.exists matchRow tuples then
                      let
                        val bcs =
                          Vector.foldl (fn (v, a) =>
                            let val x = #getLb ctx v in (v, true, x) :: (v, false, x) :: a end) [] xs
                      in #enqueueFalseLit ctx (uEnf, enfF, bcs) end
                    else NONE
                  end
                else NONE
              end
            else
              (* Half-reified positive table via Compact-Table intersection *)
              (case ctOpt of
                 NONE => NONE
               | SOME ct =>
                   let
                     val nW = #numWords ct
                   in
                     if nW = 0 then #enqueueFalseLit ctx (uEnf, enfF, [])
                     else
                       let
                         val curr = Array.tabulate (nW, fn w => if w = nW - 1 then #lastWordMask ct else wAll)
                         val colMask = Array.array (nW, wZero)
                         fun intersectCol j =
                           if j >= k then NONE
                           else
                             let
                               val v = Vector.sub (xs, j)
                               val () =
                                 let fun clr w = if w >= nW then () else (Array.update (colMask, w, wZero); clr (w + 1))
                                 in clr 0 end
                               val sups = Vector.sub (#colSupports ct, j)
                               val () = Vector.app (fn (val0, bits) =>
                                 if #valInDom ctx (v, val0) then
                                   let fun orW w = if w >= nW then () else (Array.update (colMask, w, Word64.orb (Array.sub (colMask, w), Vector.sub (bits, w))); orW (w + 1))
                                   in orW 0 end
                                 else ()) sups
                               fun andW (w, any) =
                                 if w >= nW then any
                                 else
                                   let val nv = Word64.andb (Array.sub (curr, w), Array.sub (colMask, w))
                                   in Array.update (curr, w, nv); andW (w + 1, any orelse nv <> wZero) end
                             in
                               if andW (0, false) then intersectCol (j + 1)
                               else
                                 let val (fs, bs) = explainColsPrefix (ctx, xs, j, enfF)
                                 in #enqueueFalseLit ctx (uEnf, fs, bs) end
                             end
                       in intersectCol 0 end
                   end)
        | EnfActive enfF =>
            if negated then
              (* Negated Table: detect conflict or unit-1-unfixed forbidden tuple exclusion *)
              let
                val nT = Vector.length tuples
                fun scanRow r =
                  if r >= nT then NONE
                  else
                    let
                      val row = Vector.sub (tuples, r)
                      (* Check each column: already avoided, fixed to row[j], or unfixed containing row[j] *)
                      fun inspect (j, unfixedOpt) =
                        if j >= k then SOME unfixedOpt
                        else
                          let
                            val v = Vector.sub (xs, j)
                            val rv = Vector.sub (row, j)
                          in
                            if not (#valInDom ctx (v, rv)) then NONE (* tuple already avoided *)
                            else if #getLb ctx v = rv andalso #getUb ctx v = rv then
                              inspect (j + 1, unfixedOpt)
                            else
                              case unfixedOpt of
                                NONE => inspect (j + 1, SOME (j, v, rv))
                              | SOME _ => NONE (* >= 2 unfixed columns, cannot propagate yet *)
                          end
                    in
                      case inspect (0, NONE) of
                        NONE => scanRow (r + 1)
                      | SOME NONE =>
                          (* All columns fixed to forbidden tuple -> Conflict! *)
                          let
                            val bcs =
                              Vector.foldli (fn (j, v, acc) =>
                                let val rv = Vector.sub (row, j)
                                in (v, true, rv) :: (v, false, rv) :: acc end) [] xs
                          in SOME (#conflictBounds ctx (enfF, bcs)) end
                      | SOME (SOME (uCol, uVar, uVal)) =>
                          (* Exactly one unfixed column -> forbid uVar <> uVal! *)
                          let
                            val bcs =
                              Vector.foldli (fn (j, v, acc) =>
                                if j = uCol then acc
                                else
                                  let val rv = Vector.sub (row, j)
                                  in (v, true, rv) :: (v, false, rv) :: acc end) [] xs
                          in
                            case #forbidVal ctx (uVar, uVal, enfF, bcs) of
                              SOME cf => SOME cf
                            | NONE => scanRow (r + 1)
                          end
                    end
              in scanRow 0 end
            else
              (* Positive Compact-Table (CT) 64-bit word bitset propagator *)
              (case ctOpt of
                 NONE => NONE
               | SOME ct =>
                   let
                     val nW = #numWords ct
                   in
                     if nW = 0 then SOME (#conflictBounds ctx (enfF, []))
                     else
                       let
                         val curr = Array.tabulate (nW, fn w => if w = nW - 1 then #lastWordMask ct else wAll)
                         val colMask = Array.array (nW, wZero)

                         (* Step 1: intersect active tuple bitset across all columns *)
                         fun intersectCol j =
                           if j >= k then NONE
                           else
                             let
                               val v = Vector.sub (xs, j)
                               val () =
                                 let fun clr w = if w >= nW then () else (Array.update (colMask, w, wZero); clr (w + 1))
                                 in clr 0 end
                               val sups = Vector.sub (#colSupports ct, j)
                               val () = Vector.app (fn (val0, bits) =>
                                 if #valInDom ctx (v, val0) then
                                   let fun orW w = if w >= nW then () else (Array.update (colMask, w, Word64.orb (Array.sub (colMask, w), Vector.sub (bits, w))); orW (w + 1))
                                   in orW 0 end
                                 else ()) sups
                               fun andW (w, any) =
                                 if w >= nW then any
                                 else
                                   let val nv = Word64.andb (Array.sub (curr, w), Array.sub (colMask, w))
                                   in Array.update (curr, w, nv); andW (w + 1, any orelse nv <> wZero) end
                             in
                               if andW (0, false) then intersectCol (j + 1)
                               else
                                 let val (fs, bs) = explainColsPrefix (ctx, xs, j, enfF)
                                 in SOME (#conflictBounds ctx (fs, bs)) end
                             end

                         fun bitsOverlap (bits : Word64.word vector) : bool =
                           let
                             fun go w =
                               if w >= nW then false
                               else if Word64.andb (Array.sub (curr, w), Vector.sub (bits, w)) <> wZero then true
                               else go (w + 1)
                           in go 0 end

                         (* Step 2: filter each column's bounds and interior unsupported values *)
                         fun filterCols j =
                           if j >= k then NONE
                           else
                             let
                               val v = Vector.sub (xs, j)
                               val sups = Vector.sub (#colSupports ct, j)
                               val nSup = Vector.length sups
                               fun scan (idx, firstS, lastS, deadRev) =
                                 if idx >= nSup then (firstS, lastS, List.rev deadRev)
                                 else
                                   let val (val0, bits) = Vector.sub (sups, idx)
                                   in
                                     if not (#valInDom ctx (v, val0)) then
                                       scan (idx + 1, firstS, lastS, deadRev)
                                     else if bitsOverlap bits then
                                       let val f' = case firstS of NONE => SOME val0 | SOME _ => firstS
                                       in scan (idx + 1, f', SOME val0, deadRev) end
                                     else
                                       scan (idx + 1, firstS, lastS, val0 :: deadRev)
                                   end
                               val (firstS, lastS, deadVals) = scan (0, NONE, NONE, [])
                             in
                               case (firstS, lastS) of
                                 (SOME minV, SOME maxV) =>
                                   let
                                     val oldLo = #getLb ctx v
                                     val oldHi = #getUb ctx v
                                     val needLb = IntInf.> (minV, oldLo)
                                     val needUb = IntInf.< (maxV, oldHi)
                                     val needInterior = not (List.null deadVals)
                                   in
                                     if not needLb andalso not needUb andalso not needInterior then
                                       filterCols (j + 1)
                                     else
                                       let
                                         val (otherFs, otherBs) = explainOtherCols (ctx, xs, j, enfF)
                                         val (allFs, allBs) = #explainDomain ctx (v, otherFs, otherBs)
                                         val r1 =
                                           if needLb then #tightenLb ctx (v, minV, allFs, allBs) else NONE
                                       in
                                         case r1 of
                                           SOME cf => SOME cf
                                         | NONE =>
                                             let
                                               val r2 =
                                                 if needUb then #tightenUb ctx (v, maxV, allFs, allBs) else NONE
                                             in
                                               case r2 of
                                                 SOME cf => SOME cf
                                               | NONE =>
                                                   let
                                                     (* Dead values strictly inside (minV, maxV) depend ONLY on other columns! *)
                                                     fun pruneDead [] = NONE
                                                       | pruneDead (dv :: dvs) =
                                                           if IntInf.> (dv, minV) andalso IntInf.< (dv, maxV) then
                                                             case #forbidVal ctx (v, dv, otherFs, otherBs) of
                                                               SOME cf => SOME cf
                                                             | NONE => pruneDead dvs
                                                           else pruneDead dvs
                                                   in
                                                     case pruneDead deadVals of
                                                       SOME cf => SOME cf
                                                     | NONE => filterCols (j + 1)
                                                   end
                                             end
                                       end
                                   end
                               | _ =>
                                   let val (fs, bs) = explainColsPrefix (ctx, xs, k - 1, enfF)
                                   in SOME (#conflictBounds ctx (fs, bs)) end
                             end
                       in
                         case intersectCol 0 of
                           SOME cf => SOME cf
                         | NONE => filterCols 0
                       end
                   end)
    end

  (* ---- 4. Layered Forward/Backward Automaton (DFA/NFA) Propagator ---- *)

  fun propAutomaton (ctx : prop_ctx,
                     enfs : int list,
                     auto : compiled_automaton,
                     xs : int vector) : int list option =
    let
      val n = Vector.length xs
      val startSt = #startingState auto
      val finalSet = #finalSet auto
      val outTrans = #outTrans auto
    in
      case #checkEnfs ctx enfs of
        EnfInactive => NONE
      | EnfOpen => NONE
      | EnfUnit (uEnf, enfF) =>
          if n = 0 then
            if InfSet.member (finalSet, startSt) then NONE
            else #enqueueFalseLit ctx (uEnf, enfF, [])
          else
            let
              fun fwd (i, curStates) =
                if i >= n then
                  if InfSet.isEmpty (InfSet.intersection (curStates, finalSet)) then
                    let val (fs, bs) = explainColsPrefix (ctx, xs, n - 1, enfF)
                    in #enqueueFalseLit ctx (uEnf, fs, bs) end
                  else NONE
                else
                  let
                    val v = Vector.sub (xs, i)
                    val nextStates =
                      InfSet.foldl (fn (st, acc) =>
                        case InfMap.find (outTrans, st) of
                          NONE => acc
                        | SOME edges =>
                            List.foldl (fn ((lbl, hdSt), s) =>
                              if #valInDom ctx (v, lbl) then InfSet.add (s, hdSt) else s) acc edges)
                        InfSet.empty curStates
                  in
                    if InfSet.isEmpty nextStates then
                      let val (fs, bs) = explainColsPrefix (ctx, xs, i, enfF)
                      in #enqueueFalseLit ctx (uEnf, fs, bs) end
                    else fwd (i + 1, nextStates)
                  end
            in fwd (0, InfSet.singleton startSt) end
      | EnfActive enfF =>
          if n = 0 then
            if InfSet.member (finalSet, startSt) then NONE
            else SOME (#conflictBounds ctx (enfF, []))
          else
            let
              val fwdLayers = Array.array (n + 1, InfSet.empty)
              val () = Array.update (fwdLayers, 0, InfSet.singleton startSt)

              fun runFwd i =
                if i >= n then NONE
                else
                  let
                    val v = Vector.sub (xs, i)
                    val curStates = Array.sub (fwdLayers, i)
                    val nextStates =
                      InfSet.foldl (fn (st, acc) =>
                        case InfMap.find (outTrans, st) of
                          NONE => acc
                        | SOME edges =>
                            List.foldl (fn ((lbl, hdSt), s) =>
                              if #valInDom ctx (v, lbl) then InfSet.add (s, hdSt) else s) acc edges)
                        InfSet.empty curStates
                  in
                    if InfSet.isEmpty nextStates then
                      let val (fs, bs) = explainColsPrefix (ctx, xs, i, enfF)
                      in SOME (#conflictBounds ctx (fs, bs)) end
                    else (Array.update (fwdLayers, i + 1, nextStates); runFwd (i + 1))
                  end
            in
              case runFwd 0 of
                SOME cf => SOME cf
              | NONE =>
                  let
                    val accept = InfSet.intersection (Array.sub (fwdLayers, n), finalSet)
                  in
                    if InfSet.isEmpty accept then
                      let val (fs, bs) = explainColsPrefix (ctx, xs, n - 1, enfF)
                      in SOME (#conflictBounds ctx (fs, bs)) end
                    else
                      let
                        val supLabels = Array.array (n, InfSet.empty)
                        fun runBwd (i, bwdStates) =
                          if i < 0 then NONE
                          else
                            let
                              val v = Vector.sub (xs, i)
                              val curFwd = Array.sub (fwdLayers, i)
                              val (prevBwd, lbls) =
                                InfSet.foldl (fn (st, (pAcc, lAcc)) =>
                                  case InfMap.find (outTrans, st) of
                                    NONE => (pAcc, lAcc)
                                  | SOME edges =>
                                      List.foldl (fn ((lbl, hdSt), (pa, la)) =>
                                        if InfSet.member (bwdStates, hdSt) andalso #valInDom ctx (v, lbl) then
                                          (InfSet.add (pa, st), InfSet.add (la, lbl))
                                        else (pa, la)) (pAcc, lAcc) edges)
                                  (InfSet.empty, InfSet.empty) curFwd
                            in
                              if InfSet.isEmpty lbls then
                                let val (fs, bs) = explainColsPrefix (ctx, xs, n - 1, enfF)
                                in SOME (#conflictBounds ctx (fs, bs)) end
                              else
                                (Array.update (supLabels, i, lbls);
                                 runBwd (i - 1, prevBwd))
                            end
                      in
                        case runBwd (n - 1, accept) of
                          SOME cf => SOME cf
                        | NONE =>
                            let
                              fun pruneStep i =
                                if i >= n then NONE
                                else
                                  let
                                    val v = Vector.sub (xs, i)
                                    val lbls = Array.sub (supLabels, i)
                                    val minL = valOf (InfSet.first lbls)
                                    val maxL = valOf (InfSet.last lbls)
                                    val oldLo = #getLb ctx v
                                    val oldHi = #getUb ctx v
                                    val needLb = IntInf.> (minL, oldLo)
                                    val needUb = IntInf.< (maxL, oldHi)
                                    val holesOpt =
                                      case activeDomValues (ctx, v, 64) of
                                        NONE => []
                                      | SOME vals =>
                                          List.filter (fn x =>
                                            IntInf.> (x, minL) andalso IntInf.< (x, maxL)
                                            andalso not (InfSet.member (lbls, x))) vals
                                  in
                                    if not needLb andalso not needUb andalso List.null holesOpt then
                                      pruneStep (i + 1)
                                    else
                                      let
                                        val (otherFs, otherBs) = explainOtherCols (ctx, xs, i, enfF)
                                        val (allFs, allBs) = #explainDomain ctx (v, otherFs, otherBs)
                                        val r1 = if needLb then #tightenLb ctx (v, minL, allFs, allBs) else NONE
                                      in
                                        case r1 of
                                          SOME cf => SOME cf
                                        | NONE =>
                                            let val r2 = if needUb then #tightenUb ctx (v, maxL, allFs, allBs) else NONE
                                            in
                                              case r2 of
                                                SOME cf => SOME cf
                                              | NONE =>
                                                  let
                                                    fun dropHoles [] = NONE
                                                      | dropHoles (h :: hs) =
                                                          (case #forbidVal ctx (v, h, otherFs, otherBs) of
                                                             SOME cf => SOME cf
                                                           | NONE => dropHoles hs)
                                                  in
                                                    case dropHoles holesOpt of
                                                      SOME cf => SOME cf
                                                    | NONE => pruneStep (i + 1)
                                                  end
                                            end
                                      end
                                  end
                            in pruneStep 0 end
                      end
                  end
            end
    end

  (* ---- 5. Inverse Propagator: direct[i] = j <=> inverse[j] = i + AllDifferent ---- *)

  fun propInverse (ctx : prop_ctx, enfs : int list, direct : int vector, inverse : int vector)
      : int list option =
    let
      val k = Vector.length direct
      val maxI = IntInf.fromInt (k - 1)
    in
      if k = 0 then NONE
      else
        case #checkEnfs ctx enfs of
          EnfInactive => NONE
        | EnfOpen => NONE
        | EnfUnit (uEnf, enfF) =>
            let
              fun chkSide (src, dst) i =
                if i >= k then NONE
                else
                  let
                    val v = Vector.sub (src, i)
                    val lo = #getLb ctx v
                    val hi = #getUb ctx v
                  in
                    if IntInf.< (hi, zero) then
                      #enqueueFalseLit ctx (uEnf, enfF, [(v, false, hi)])
                    else if IntInf.> (lo, maxI) then
                      #enqueueFalseLit ctx (uEnf, enfF, [(v, true, lo)])
                    else if lo = hi then
                      let
                        val j = IntInf.toInt lo
                        val w = Vector.sub (dst, j)
                        val iInf = IntInf.fromInt i
                      in
                        if not (#valInDom ctx (w, iInf)) then
                          let val (fs, bs) = #explainNotVal ctx (w, iInf, enfF, [(v, true, lo), (v, false, lo)])
                          in #enqueueFalseLit ctx (uEnf, fs, bs) end
                        else chkSide (src, dst) (i + 1)
                      end
                    else chkSide (src, dst) (i + 1)
                  end
            in
              case chkSide (direct, inverse) 0 of
                SOME cf => SOME cf
              | NONE =>
                  (case chkSide (inverse, direct) 0 of
                     SOME cf => SOME cf
                   | NONE =>
                       (case propAllDiff (ctx, enfs, direct) of
                          SOME cf => SOME cf
                        | NONE => propAllDiff (ctx, enfs, inverse)))
            end
        | EnfActive enfF =>
            let
              fun boundAll i =
                if i >= k then NONE
                else
                  let
                    val d = Vector.sub (direct, i)
                    val inv = Vector.sub (inverse, i)
                  in
                    case #tightenLb ctx (d, zero, enfF, []) of
                      SOME cf => SOME cf
                    | NONE =>
                        (case #tightenUb ctx (d, maxI, enfF, []) of
                           SOME cf => SOME cf
                         | NONE =>
                             (case #tightenLb ctx (inv, zero, enfF, []) of
                                SOME cf => SOME cf
                              | NONE =>
                                  (case #tightenUb ctx (inv, maxI, enfF, []) of
                                     SOME cf => SOME cf
                                   | NONE => boundAll (i + 1))))
                  end

              (* Bidirectional channeling: fixed values AND contrapositive hole propagation *)
              fun channelSide (src, dst) i =
                if i >= k then NONE
                else
                  let
                    val v = Vector.sub (src, i)
                    val lo = #getLb ctx v
                    val hi = #getUb ctx v
                    val iInf = IntInf.fromInt i
                  in
                    if lo = hi then
                      let
                        val j = IntInf.toInt lo
                        val w = Vector.sub (dst, j)
                        val bcs = [(v, true, lo), (v, false, lo)]
                      in
                        case #tightenLb ctx (w, iInf, enfF, bcs) of
                          SOME cf => SOME cf
                        | NONE =>
                            (case #tightenUb ctx (w, iInf, enfF, bcs) of
                               SOME cf => SOME cf
                             | NONE => channelSide (src, dst) (i + 1))
                      end
                    else if k <= 64 then
                      let
                        val jLo = IntInf.toInt lo
                        val jHi = IntInf.toInt hi
                        fun scanJ j =
                          if j > jHi then NONE
                          else
                            let val jInf = IntInf.fromInt j
                            in
                              if #valInDom ctx (v, jInf) then
                                let val w = Vector.sub (dst, j)
                                in
                                  if not (#valInDom ctx (w, iInf)) then
                                    let val (fs, bs) = #explainNotVal ctx (w, iInf, enfF, [])
                                    in
                                      case #forbidVal ctx (v, jInf, fs, bs) of
                                        SOME cf => SOME cf
                                      | NONE => scanJ (j + 1)
                                    end
                                  else scanJ (j + 1)
                                end
                              else scanJ (j + 1)
                            end
                      in
                        case scanJ jLo of
                          SOME cf => SOME cf
                        | NONE => channelSide (src, dst) (i + 1)
                      end
                    else
                      (* Large k: check endpoints lo and hi *)
                      let
                        val wLo = Vector.sub (dst, IntInf.toInt lo)
                        val r1 =
                          if not (#valInDom ctx (wLo, iInf)) then
                            let val (fs, bs) = #explainNotVal ctx (wLo, iInf, enfF, [])
                            in #tightenLb ctx (v, IntInf.+ (lo, one), fs, bs) end
                          else NONE
                      in
                        case r1 of
                          SOME cf => SOME cf
                        | NONE =>
                            let
                              val hi2 = #getUb ctx v
                              val wHi = Vector.sub (dst, IntInf.toInt hi2)
                              val r2 =
                                if not (#valInDom ctx (wHi, iInf)) then
                                  let val (fs, bs) = #explainNotVal ctx (wHi, iInf, enfF, [])
                                  in #tightenUb ctx (v, IntInf.- (hi2, one), fs, bs) end
                                else NONE
                            in
                              case r2 of
                                SOME cf => SOME cf
                              | NONE => channelSide (src, dst) (i + 1)
                            end
                      end
                  end
            in
              case boundAll 0 of
                SOME cf => SOME cf
              | NONE =>
                  (case channelSide (direct, inverse) 0 of
                     SOME cf => SOME cf
                   | NONE =>
                       (case channelSide (inverse, direct) 0 of
                          SOME cf => SOME cf
                        | NONE =>
                            (case propAllDiff (ctx, enfs, direct) of
                               SOME cf => SOME cf
                             | NONE => propAllDiff (ctx, enfs, inverse))))
            end
    end

  (* ---- 6. Circuit Propagator (Degree, Subtour Elimination, Path Blocking, SCC Cut-Sets) ---- *)

  fun propCircuit (ctx : prop_ctx, enfs : int list, g : compiled_graph) : int list option =
    let
      val n = #numNodes g
      val tails = #tails g
      val heads = #heads g
      val lits = #lits g
      val outArcs = #outArcs g
      val inArcs = #inArcs g
      val selfArc = #selfArc g
      val m = Vector.length tails

      (* Find an active (guaranteed non-self-loop) node outside `exclSet`, returning its reason. *)
      fun findMustActiveOutside (exclArr : bool array, trueOutArc : int array, trueInArc : int array)
          : (int * int list) option =
        let
          fun scan u =
            if u >= n then NONE
            else if Array.sub (exclArr, u) then scan (u + 1)
            else
              let
                val toE = Array.sub (trueOutArc, u)
                val tiE = Array.sub (trueInArc, u)
              in
                if toE >= 0 then SOME (u, explainLitRef (ctx, Vector.sub (lits, toE), []))
                else if tiE >= 0 then SOME (u, explainLitRef (ctx, Vector.sub (lits, tiE), []))
                else
                  case Vector.sub (selfArc, u) of
                    NONE => SOME (u, []) (* no self-loop: unconditionally in circuit! *)
                  | SOME se =>
                      if litRefVal (ctx, Vector.sub (lits, se)) = ~1 then
                        SOME (u, explainLitRef (ctx, Vector.sub (lits, se), []))
                      else scan (u + 1)
              end
        in scan 0 end

      fun runCheck (enfF : int list, uEnfOpt : int option) : int list option =
        if n <= 1 then NONE
        else
          let
            val trueOut = Array.array (n, ~1)   (* arc index of TRUE non-self outgoing arc *)
            val trueIn = Array.array (n, ~1)    (* arc index of TRUE non-self incoming arc *)
            val nextNode = Array.array (n, ~1)
            val prevNode = Array.array (n, ~1)

            (* Step 1: check true arcs & degree <= 1 *)
            fun scanArcs e =
              if e >= m then NONE
              else if litRefVal (ctx, Vector.sub (lits, e)) <> 1 then scanArcs (e + 1)
              else
                let
                  val t = Vector.sub (tails, e)
                  val h = Vector.sub (heads, e)
                in
                  if t = h then
                    (* Self-loop is TRUE: check no non-self arc incident to t is also TRUE *)
                    if Array.sub (trueOut, t) >= 0 then
                      let val cf = explainLitRef (ctx, Vector.sub (lits, e),
                                    explainLitRef (ctx, Vector.sub (lits, Array.sub (trueOut, t)), enfF))
                      in
                        case uEnfOpt of SOME u => #enqueueFalseLit ctx (u, cf, []) | NONE => SOME cf
                      end
                    else if Array.sub (trueIn, t) >= 0 then
                      let val cf = explainLitRef (ctx, Vector.sub (lits, e),
                                    explainLitRef (ctx, Vector.sub (lits, Array.sub (trueIn, t)), enfF))
                      in
                        case uEnfOpt of SOME u => #enqueueFalseLit ctx (u, cf, []) | NONE => SOME cf
                      end
                    else scanArcs (e + 1)
                  else
                    let
                      val prevO = Array.sub (trueOut, t)
                      val prevI = Array.sub (trueIn, h)
                      val selfT =
                        case Vector.sub (selfArc, t) of
                          SOME se => if litRefVal (ctx, Vector.sub (lits, se)) = 1 then SOME se else NONE
                        | NONE => NONE
                      val selfH =
                        case Vector.sub (selfArc, h) of
                          SOME se => if litRefVal (ctx, Vector.sub (lits, se)) = 1 then SOME se else NONE
                        | NONE => NONE
                    in
                      if isSome selfT then
                        let val cf = explainLitRef (ctx, Vector.sub (lits, e),
                                      explainLitRef (ctx, Vector.sub (lits, valOf selfT), enfF))
                        in case uEnfOpt of SOME u => #enqueueFalseLit ctx (u, cf, []) | NONE => SOME cf end
                      else if isSome selfH then
                        let val cf = explainLitRef (ctx, Vector.sub (lits, e),
                                      explainLitRef (ctx, Vector.sub (lits, valOf selfH), enfF))
                        in case uEnfOpt of SOME u => #enqueueFalseLit ctx (u, cf, []) | NONE => SOME cf end
                      else if prevO >= 0 then
                        let val cf = explainLitRef (ctx, Vector.sub (lits, e),
                                      explainLitRef (ctx, Vector.sub (lits, prevO), enfF))
                        in
                          case uEnfOpt of SOME u => #enqueueFalseLit ctx (u, cf, []) | NONE => SOME cf
                        end
                      else if prevI >= 0 then
                        let val cf = explainLitRef (ctx, Vector.sub (lits, e),
                                      explainLitRef (ctx, Vector.sub (lits, prevI), enfF))
                        in
                          case uEnfOpt of SOME u => #enqueueFalseLit ctx (u, cf, []) | NONE => SOME cf
                        end
                      else
                        (Array.update (trueOut, t, e);
                         Array.update (trueIn, h, e);
                         Array.update (nextNode, t, h);
                         Array.update (prevNode, h, t);
                         scanArcs (e + 1))
                    end
                end
          in
            case scanArcs 0 of
              SOME cf => SOME cf
            | NONE =>
                let
                  (* Step 2: walk chains & closed cycles of TRUE non-self arcs *)
                  val visited = Array.array (n, false)

                  (* 2a: open chains starting at nodes with prevNode = -1 and nextNode >= 0 *)
                  fun scanOpen u =
                    if u >= n then NONE
                    else if Array.sub (visited, u) orelse Array.sub (nextNode, u) < 0 orelse Array.sub (prevNode, u) >= 0 then
                      scanOpen (u + 1)
                    else
                      let
                        val inChain = Array.array (n, false)
                        fun trace (cur, arcFalses) =
                          let
                            val () = Array.update (visited, cur, true)
                            val () = Array.update (inChain, cur, true)
                            val e = Array.sub (trueOut, cur)
                          in
                            if e < 0 then (cur, arcFalses)
                            else
                              let val nxt = Vector.sub (heads, e)
                              in trace (nxt, explainLitRef (ctx, Vector.sub (lits, e), arcFalses)) end
                          end
                        val (endNode, pathFalses) = trace (u, enfF)
                      in
                        if isSome uEnfOpt then scanOpen (u + 1)
                        else
                          (* If some node outside this chain MUST be in the circuit, forbid closing edge endNode -> u *)
                          case findMustActiveOutside (inChain, trueOut, trueIn) of
                            NONE => scanOpen (u + 1)
                          | SOME (_, actReason) =>
                              let
                                val outs = Vector.sub (outArcs, endNode)
                                val kOut = Vector.length outs
                                fun blockClose idx =
                                  if idx >= kOut then NONE
                                  else
                                    let val e = Vector.sub (outs, idx)
                                    in
                                      if Vector.sub (heads, e) = u then
                                        case Vector.sub (lits, e) of
                                          Lit sl =>
                                            if #litValue ctx sl = 0 then
                                              #enqueueFalseLit ctx (sl, actReason @ pathFalses, [])
                                            else blockClose (idx + 1)
                                        | _ => blockClose (idx + 1)
                                      else blockClose (idx + 1)
                                    end
                              in
                                case blockClose 0 of
                                  SOME cf => SOME cf
                                | NONE => scanOpen (u + 1)
                              end
                      end

                  (* 2b: closed cycles (remaining unvisited nodes with nextNode >= 0) *)
                  fun scanCycles u =
                    if u >= n then NONE
                    else if Array.sub (visited, u) orelse Array.sub (nextNode, u) < 0 then
                      scanCycles (u + 1)
                    else
                      let
                        val inCycle = Array.array (n, false)
                        fun traceC (cur, arcFalses) =
                          if Array.sub (inCycle, cur) then arcFalses
                          else
                            let
                              val () = Array.update (visited, cur, true)
                              val () = Array.update (inCycle, cur, true)
                              val e = Array.sub (trueOut, cur)
                              val nxt = Vector.sub (heads, e)
                            in
                              traceC (nxt, explainLitRef (ctx, Vector.sub (lits, e), arcFalses))
                            end
                        val cycFalses = traceC (u, enfF)
                      in
                        case findMustActiveOutside (inCycle, trueOut, trueIn) of
                          SOME (_, actReason) =>
                            let val cf = actReason @ cycFalses
                            in
                              case uEnfOpt of
                                SOME uEnf => #enqueueFalseLit ctx (uEnf, cf, [])
                              | NONE => SOME cf
                            end
                        | NONE =>
                            if isSome uEnfOpt then scanCycles (u + 1)
                            else
                              (* All nodes outside this cycle must self-loop! *)
                              let
                                fun forceSelfs v =
                                  if v >= n then NONE
                                  else if Array.sub (inCycle, v) then forceSelfs (v + 1)
                                  else
                                    case Vector.sub (selfArc, v) of
                                      NONE => SOME cycFalses
                                    | SOME se =>
                                        (case Vector.sub (lits, se) of
                                           ConstTrue => forceSelfs (v + 1)
                                         | ConstFalse => SOME cycFalses
                                         | Lit sl =>
                                             if #litValue ctx sl = 1 then forceSelfs (v + 1)
                                             else if #litValue ctx sl = ~1 then SOME (sl :: cycFalses)
                                             else
                                               case #enqueueTrueLit ctx (sl, cycFalses, []) of
                                                 SOME cf => SOME cf
                                               | NONE => forceSelfs (v + 1))
                              in
                                case forceSelfs 0 of
                                  SOME cf => SOME cf
                                | NONE => scanCycles (u + 1)
                              end
                      end

                  (* Step 3: Tarjan SCC connectivity check on POSSIBLE non-self arcs *)
                  fun sccCheck () : int list option =
                    let
                      val mustNodes = ref ([] : (int * int list) list)
                      val () =
                        let
                          fun findM u =
                            if u >= n then ()
                            else
                              let
                                val toE = Array.sub (trueOut, u)
                                val tiE = Array.sub (trueIn, u)
                              in
                                if toE >= 0 then
                                  mustNodes := (u, explainLitRef (ctx, Vector.sub (lits, toE), [])) :: !mustNodes
                                else if tiE >= 0 then
                                  mustNodes := (u, explainLitRef (ctx, Vector.sub (lits, tiE), [])) :: !mustNodes
                                else
                                  (case Vector.sub (selfArc, u) of
                                     NONE => mustNodes := (u, []) :: !mustNodes
                                   | SOME se =>
                                       if litRefVal (ctx, Vector.sub (lits, se)) = ~1 then
                                         mustNodes := (u, explainLitRef (ctx, Vector.sub (lits, se), [])) :: !mustNodes
                                       else ());
                                findM (u + 1)
                              end
                        in findM 0 end
                    in
                      case !mustNodes of
                        [] => NONE
                      | [_] => NONE
                      | (u0, r0) :: restMust =>
                          let
                            val possAdj = Array.array (n, [] : int list)
                            val () =
                              let
                                fun addE e =
                                  if e >= m then ()
                                  else
                                    let
                                      val t = Vector.sub (tails, e)
                                      val h = Vector.sub (heads, e)
                                    in
                                      if t <> h andalso litRefVal (ctx, Vector.sub (lits, e)) <> ~1 then
                                        Array.update (possAdj, t, h :: Array.sub (possAdj, t))
                                      else ();
                                      addE (e + 1)
                                    end
                              in addE 0 end
                            val (_, compOf) = DigraphOrder.sccInt (n, fn u => Array.sub (possAdj, u))
                            val c0 = Array.sub (compOf, u0)
                            fun findDiff [] = NONE
                              | findDiff ((v, rv) :: rs) =
                                  if Array.sub (compOf, v) <> c0 then SOME (v, rv) else findDiff rs
                          in
                            case findDiff restMust of
                              NONE => NONE
                            | SOME (vBad, rBad) =>
                                (* Compute exact cut-set separating u0 and vBad! *)
                                let
                                  fun reachFrom src =
                                    let
                                      val vis = Array.array (n, false)
                                      val () = Array.update (vis, src, true)
                                      val q = ref (Queue.enqueue (Queue.empty, src))
                                      fun bfs () =
                                        case Queue.dequeue (!q) of
                                          NONE => vis
                                        | SOME (x, q') =>
                                            (q := q';
                                             List.app (fn y =>
                                               if not (Array.sub (vis, y)) then
                                                 (Array.update (vis, y, true); q := Queue.enqueue (!q, y))
                                               else ()) (Array.sub (possAdj, x));
                                             bfs ())
                                    in bfs () end
                                  val reachU = reachFrom u0
                                  val sideS = if not (Array.sub (reachU, vBad)) then reachU else reachFrom vBad
                                  (* All arcs leaving sideS to V \ sideS are currently FALSE! *)
                                  fun collectCut (e, acc) =
                                    if e >= m then acc
                                    else
                                      let
                                        val t = Vector.sub (tails, e)
                                        val h = Vector.sub (heads, e)
                                      in
                                        if t <> h andalso Array.sub (sideS, t) andalso not (Array.sub (sideS, h)) then
                                          collectCut (e + 1, explainLitRef (ctx, Vector.sub (lits, e), acc))
                                        else collectCut (e + 1, acc)
                                      end
                                  val cf = collectCut (0, r0 @ rBad @ enfF)
                                in
                                  case uEnfOpt of
                                    SOME uEnf => #enqueueFalseLit ctx (uEnf, cf, [])
                                  | NONE => SOME cf
                                end
                          end
                    end
                in
                  case scanOpen 0 of
                    SOME cf => SOME cf
                  | NONE =>
                      (case scanCycles 0 of
                         SOME cf => SOME cf
                       | NONE => sccCheck ())
                end
          end
    in
      case #checkEnfs ctx enfs of
        EnfInactive => NONE
      | EnfOpen => NONE
      | EnfUnit (uEnf, enfF) => runCheck (enfF, SOME uEnf)
      | EnfActive enfF => runCheck (enfF, NONE)
    end

  (* ---- 7. Routes Propagator (Depot-0 Subtour Elimination & Forward/Backward Reachability) ---- *)

  fun propRoutes (ctx : prop_ctx, enfs : int list, g : compiled_graph) : int list option =
    let
      val n = #numNodes g
      val tails = #tails g
      val heads = #heads g
      val lits = #lits g
      val outArcs = #outArcs g
      val selfArc = #selfArc g
      val m = Vector.length tails
      val depot = Option.getOpt (#depotDense g, ~1)

      fun runCheck (enfF : int list, uEnfOpt : int option) : int list option =
        if n <= 1 orelse depot < 0 then NONE
        else
          let
            val trueOut = Array.array (n, ~1)
            val trueIn = Array.array (n, ~1)
            val nextNode = Array.array (n, ~1)
            val prevNode = Array.array (n, ~1)
            val depotOutCnt = ref 0
            val depotInCnt = ref 0

            (* Step 1: check non-depot degrees <= 1 and build TRUE non-depot successor map *)
            fun scanArcs e =
              if e >= m then NONE
              else if litRefVal (ctx, Vector.sub (lits, e)) <> 1 then scanArcs (e + 1)
              else
                let
                  val t = Vector.sub (tails, e)
                  val h = Vector.sub (heads, e)
                in
                  if t = h then
                    if t = depot then
                      let val cf = explainLitRef (ctx, Vector.sub (lits, e), enfF)
                      in case uEnfOpt of SOME u => #enqueueFalseLit ctx (u, cf, []) | NONE => SOME cf end
                    else if Array.sub (trueOut, t) >= 0 then
                      let val cf = explainLitRef (ctx, Vector.sub (lits, e),
                                    explainLitRef (ctx, Vector.sub (lits, Array.sub (trueOut, t)), enfF))
                      in case uEnfOpt of SOME u => #enqueueFalseLit ctx (u, cf, []) | NONE => SOME cf end
                    else if Array.sub (trueIn, t) >= 0 then
                      let val cf = explainLitRef (ctx, Vector.sub (lits, e),
                                    explainLitRef (ctx, Vector.sub (lits, Array.sub (trueIn, t)), enfF))
                      in case uEnfOpt of SOME u => #enqueueFalseLit ctx (u, cf, []) | NONE => SOME cf end
                    else scanArcs (e + 1)
                  else
                    let
                      val dupOut = t <> depot andalso Array.sub (trueOut, t) >= 0
                      val dupIn = h <> depot andalso Array.sub (trueIn, h) >= 0
                      val selfT =
                        if t = depot then NONE
                        else case Vector.sub (selfArc, t) of
                          SOME se => if litRefVal (ctx, Vector.sub (lits, se)) = 1 then SOME se else NONE
                        | NONE => NONE
                      val selfH =
                        if h = depot then NONE
                        else case Vector.sub (selfArc, h) of
                          SOME se => if litRefVal (ctx, Vector.sub (lits, se)) = 1 then SOME se else NONE
                        | NONE => NONE
                    in
                      if isSome selfT then
                        let val cf = explainLitRef (ctx, Vector.sub (lits, e),
                                      explainLitRef (ctx, Vector.sub (lits, valOf selfT), enfF))
                        in case uEnfOpt of SOME u => #enqueueFalseLit ctx (u, cf, []) | NONE => SOME cf end
                      else if isSome selfH then
                        let val cf = explainLitRef (ctx, Vector.sub (lits, e),
                                      explainLitRef (ctx, Vector.sub (lits, valOf selfH), enfF))
                        in case uEnfOpt of SOME u => #enqueueFalseLit ctx (u, cf, []) | NONE => SOME cf end
                      else if dupOut then
                        let val cf = explainLitRef (ctx, Vector.sub (lits, e),
                                      explainLitRef (ctx, Vector.sub (lits, Array.sub (trueOut, t)), enfF))
                        in case uEnfOpt of SOME u => #enqueueFalseLit ctx (u, cf, []) | NONE => SOME cf end
                      else if dupIn then
                        let val cf = explainLitRef (ctx, Vector.sub (lits, e),
                                      explainLitRef (ctx, Vector.sub (lits, Array.sub (trueIn, h)), enfF))
                        in case uEnfOpt of SOME u => #enqueueFalseLit ctx (u, cf, []) | NONE => SOME cf end
                      else
                        (if t = depot then depotOutCnt := !depotOutCnt + 1
                         else (Array.update (trueOut, t, e); Array.update (nextNode, t, h));
                         if h = depot then depotInCnt := !depotInCnt + 1
                         else (Array.update (trueIn, h, e); Array.update (prevNode, h, t));
                         scanArcs (e + 1))
                    end
                end
          in
            case scanArcs 0 of
              SOME cf => SOME cf
            | NONE =>
                let
                  val visited = Array.array (n, false)
                  val () = Array.update (visited, depot, true)

                  (* Step 2a: open non-depot paths -> block closing edge endNode -> startNode *)
                  fun scanOpen u =
                    if u >= n then NONE
                    else if Array.sub (visited, u) orelse Array.sub (nextNode, u) < 0
                            orelse (Array.sub (prevNode, u) >= 0 andalso Array.sub (prevNode, u) <> depot) then
                      scanOpen (u + 1)
                    else
                      let
                        val startedAtDepot = (Array.sub (prevNode, u) = depot)
                        fun trace (cur, arcFalses) =
                          if cur = depot orelse Array.sub (visited, cur) then (cur, arcFalses)
                          else
                            let
                              val () = Array.update (visited, cur, true)
                              val e = Array.sub (trueOut, cur)
                            in
                              if e < 0 then (cur, arcFalses)
                              else
                                let val nxt = Vector.sub (heads, e)
                                in trace (nxt, explainLitRef (ctx, Vector.sub (lits, e), arcFalses)) end
                            end
                        val (endNode, pathFalses) = trace (u, enfF)
                      in
                        if isSome uEnfOpt orelse startedAtDepot orelse endNode = depot then
                          scanOpen (u + 1)
                        else
                          (* Pure non-depot open path u -> ... -> endNode: forbid closing arc endNode -> u! *)
                          let
                            val outs = Vector.sub (outArcs, endNode)
                            val kOut = Vector.length outs
                            fun blockClose idx =
                              if idx >= kOut then NONE
                              else
                                let val e = Vector.sub (outs, idx)
                                in
                                  if Vector.sub (heads, e) = u then
                                    case Vector.sub (lits, e) of
                                      Lit sl =>
                                        if #litValue ctx sl = 0 then
                                          #enqueueFalseLit ctx (sl, pathFalses, [])
                                        else blockClose (idx + 1)
                                    | _ => blockClose (idx + 1)
                                  else blockClose (idx + 1)
                                end
                          in
                            case blockClose 0 of
                              SOME cf => SOME cf
                            | NONE => scanOpen (u + 1)
                          end
                      end

                  (* Step 2b: closed cycles disjoint from depot -> immediate conflict! *)
                  fun scanCycles u =
                    if u >= n then NONE
                    else if Array.sub (visited, u) orelse Array.sub (nextNode, u) < 0 then
                      scanCycles (u + 1)
                    else
                      let
                        val inCyc = Array.array (n, false)
                        fun traceC (cur, arcFalses) =
                          if Array.sub (inCyc, cur) then arcFalses
                          else
                            let
                              val () = Array.update (visited, cur, true)
                              val () = Array.update (inCyc, cur, true)
                              val e = Array.sub (trueOut, cur)
                              val nxt = Vector.sub (heads, e)
                            in traceC (nxt, explainLitRef (ctx, Vector.sub (lits, e), arcFalses)) end
                        val cycFalses = traceC (u, enfF)
                      in
                        case uEnfOpt of
                          SOME uEnf => #enqueueFalseLit ctx (uEnf, cycFalses, [])
                        | NONE => SOME cycFalses
                      end

                  (* Step 3: Forward & backward reachability from depot 0 over POSSIBLE arcs *)
                  fun depotReachCheck () : int list option =
                    let
                      val fwdAdj = Array.array (n, [] : int list)
                      val bwdAdj = Array.array (n, [] : int list)
                      val () =
                        let
                          fun addE e =
                            if e >= m then ()
                            else
                              let
                                val t = Vector.sub (tails, e)
                                val h = Vector.sub (heads, e)
                              in
                                if t <> h andalso litRefVal (ctx, Vector.sub (lits, e)) <> ~1 then
                                  (Array.update (fwdAdj, t, h :: Array.sub (fwdAdj, t));
                                   Array.update (bwdAdj, h, t :: Array.sub (bwdAdj, h)))
                                else ();
                                addE (e + 1)
                              end
                        in addE 0 end

                      fun bfsFrom (adj : int list array) : bool array =
                        let
                          val vis = Array.array (n, false)
                          val () = Array.update (vis, depot, true)
                          val q = ref (Queue.enqueue (Queue.empty, depot))
                          fun go () =
                            case Queue.dequeue (!q) of
                              NONE => vis
                            | SOME (x, q') =>
                                (q := q';
                                 List.app (fn y =>
                                   if not (Array.sub (vis, y)) then
                                     (Array.update (vis, y, true); q := Queue.enqueue (!q, y))
                                   else ()) (Array.sub (adj, x));
                                 go ())
                        in go () end

                      val rFwd = bfsFrom fwdAdj
                      val rBwd = bfsFrom bwdAdj

                      fun cutExpl (inSet : bool array, forwardCut : bool) : int list =
                        let
                          fun scan (e, acc) =
                            if e >= m then acc
                            else
                              let
                                val t = Vector.sub (tails, e)
                                val h = Vector.sub (heads, e)
                                val crosses =
                                  if forwardCut then Array.sub (inSet, t) andalso not (Array.sub (inSet, h))
                                  else not (Array.sub (inSet, t)) andalso Array.sub (inSet, h)
                              in
                                if t <> h andalso crosses then
                                  scan (e + 1, explainLitRef (ctx, Vector.sub (lits, e), acc))
                                else scan (e + 1, acc)
                              end
                        in scan (0, enfF) end

                      fun enforceUnreachable (u : int, cutF : int list) : int list option =
                        case Vector.sub (selfArc, u) of
                          NONE =>
                            (case uEnfOpt of
                               SOME uEnf => #enqueueFalseLit ctx (uEnf, cutF, [])
                             | NONE => SOME cutF)
                        | SOME se =>
                            (case Vector.sub (lits, se) of
                               ConstTrue => NONE
                             | ConstFalse =>
                                 (case uEnfOpt of
                                    SOME uEnf => #enqueueFalseLit ctx (uEnf, cutF, [])
                                  | NONE => SOME cutF)
                             | Lit sl =>
                                 let val sv = #litValue ctx sl
                                 in
                                   if sv = 1 then NONE
                                   else if sv = ~1 then
                                     (case uEnfOpt of
                                        SOME uEnf => #enqueueFalseLit ctx (uEnf, sl :: cutF, [])
                                      | NONE => SOME (sl :: cutF))
                                   else if isSome uEnfOpt then NONE
                                   else #enqueueTrueLit ctx (sl, cutF, [])
                                 end)

                      val fwdCutRef = ref (NONE : int list option)
                      val bwdCutRef = ref (NONE : int list option)
                      fun getFwdCut () =
                        case !fwdCutRef of
                          SOME c => c
                        | NONE => let val c = cutExpl (rFwd, true) in fwdCutRef := SOME c; c end
                      fun getBwdCut () =
                        case !bwdCutRef of
                          SOME c => c
                        | NONE => let val c = cutExpl (rBwd, false) in bwdCutRef := SOME c; c end

                      fun checkNodes u =
                        if u >= n then NONE
                        else if u = depot then checkNodes (u + 1)
                        else if not (Array.sub (rFwd, u)) then
                          (case enforceUnreachable (u, getFwdCut ()) of
                             SOME cf => SOME cf
                           | NONE => checkNodes (u + 1))
                        else if not (Array.sub (rBwd, u)) then
                          (case enforceUnreachable (u, getBwdCut ()) of
                             SOME cf => SOME cf
                           | NONE => checkNodes (u + 1))
                        else checkNodes (u + 1)
                    in
                      checkNodes 0
                    end
                in
                  case scanOpen 0 of
                    SOME cf => SOME cf
                  | NONE =>
                      (case scanCycles 0 of
                         SOME cf => SOME cf
                       | NONE => depotReachCheck ())
                end
          end
    in
      case #checkEnfs ctx enfs of
        EnfInactive => NONE
      | EnfOpen => NONE
      | EnfUnit (uEnf, enfF) => runCheck (enfF, SOME uEnf)
      | EnfActive enfF => runCheck (enfF, NONE)
    end
end
