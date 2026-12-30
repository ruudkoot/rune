(* Automatic and hyperbolic groups (Magma V2.30 Chapter `H84`): Holt-Epstein
   shortlex automatic structures with word-difference DFAs, minimized word
   acceptors, generator multipliers, axiom verification, exact rational growth
   series via transfer-matrix characteristic polynomials, and Lyndon-Schupp
   small-cancellation `C'(1/6)` / Dehn hyperbolicity certification.

   Implements: AUTO_HYP_GROUP where type fp_group = FpGroup.t and type rws_group = RwsGroup.t *)
structure AutoHypGroup :>
  AUTO_HYP_GROUP
    where type fp_group = FpGroup.t
    and type rws_group = RwsGroup.t =
struct
  structure E = MathError
  structure FG = FreeGroup
  structure FPG = FpGroup
  structure RWS = RwsGroup
  structure AG = AbelianGroup
  structure Q = Rational
  structure IP = IntPoly
  structure PC = PolyCtx
  structure RF = RatFunc
  structure IM = IntMat
  structure RC = RingCtx

  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  type fp_group = FPG.t
  type rws_group = RWS.t
  type word = int vector

  type dfa = {
    numGens : int,
    numStates : int,
    accept : bool vector,
    trans : int vector vector
  }

  type growth_series = {
    num : IntInf.int vector,
    den : IntInf.int vector
  }

  type wd_dfa = {
    numGens : int,
    diffs : word vector,
    trans : int IntMap.map vector
  }

  type mult_dfa = {
    numGens : int,
    numStates : int,
    startState : int,
    accept : bool vector,
    trans : int IntMap.map vector
  }

  type t = {
    numGens : int,
    wordAcceptor : dfa,
    wordDiff : wd_dfa,
    eqMultiplier : mult_dfa,
    genMultipliers : mult_dfa vector,
    rws : RWS.t
  }

  type small_cancel_cert = {
    pieceBound : Q.t,
    isCPrimeOneSixth : bool,
    dehnRules : (word * word) list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val emptyWord : word = Vector.fromList []

  (* ---- Alphabet & word helpers ---- *)

  fun absInt (x : int) : int = if x < 0 then ~x else x

  (* +1 -> 0, ~1 -> 1, +2 -> 2, ~2 -> 3, ... *)
  fun symToCol (x : int) : int =
    if x > 0 then 2 * (x - 1) else 2 * (~x - 1) + 1

  fun colToSym (c : int) : int =
    if c mod 2 = 0 then (c div 2) + 1 else ~((c div 2) + 1)

  (* Padded alphabet: 0 = pad, 1..2n = colToSym(k - 1). *)
  fun padToSym (p : int) : int = colToSym (p - 1)

  fun pairKey (padAlpha : int, a : int, b : int) : int = a * padAlpha + b

  fun checkWord (oper : string, numGens : int, w : word) : unit =
    let
      val len = Vector.length w
      fun go i =
        if i >= len then ()
        else
          let val x = Vector.sub (w, i)
          in
            if x = 0 orelse x < ~numGens orelse x > numGens then
              E.raiseError
                (E.Domain, oper,
                 "generator letter " ^ Int.toString x
                 ^ " outside [-" ^ Int.toString numGens ^ ", "
                 ^ Int.toString numGens ^ "] \\ {0}")
            else go (i + 1)
          end
    in
      go 0
    end

  fun concatWords (u : word, v : word) : word =
    let
      val lu = Vector.length u
      val lv = Vector.length v
    in
      Vector.tabulate (lu + lv, fn i =>
        if i < lu then Vector.sub (u, i) else Vector.sub (v, i - lu))
    end

  fun invertWord (w : word) : word =
    let
      val len = Vector.length w
    in
      Vector.tabulate (len, fn i => ~(Vector.sub (w, len - 1 - i)))
    end

  fun sliceWord (w : word, start : int, len : int) : word =
    Vector.tabulate (len, fn i => Vector.sub (w, start + i))

  fun freeReduce (w : word) : word =
    let
      val len = Vector.length w
      fun go (i, stk) =
        if i >= len then Vector.fromList (List.rev stk)
        else
          let val x = Vector.sub (w, i)
          in
            case stk of
              top :: rest => if top + x = 0 then go (i + 1, rest) else go (i + 1, x :: stk)
            | [] => go (i + 1, [x])
          end
    in
      go (0, [])
    end

  fun cyclicReduce (w : word) : word =
    let
      val r = freeReduce w
      val n = Vector.length r
      val half = n div 2
      fun cancel k =
        if k >= half then k
        else if Vector.sub (r, k) + Vector.sub (r, n - 1 - k) = 0 then cancel (k + 1)
        else k
      val k = cancel 0
    in
      Vector.tabulate (n - 2 * k, fn i => Vector.sub (r, k + i))
    end

  fun rotateWord (w : word, shift : int) : word =
    let
      val n = Vector.length w
    in
      Vector.tabulate (n, fn i => Vector.sub (w, (i + shift) mod n))
    end

  fun cmpWordShortLex (u : word, v : word) : order =
    let
      val lu = Vector.length u
      val lv = Vector.length v
    in
      case Int.compare (lu, lv) of
        EQUAL =>
          let
            fun go i =
              if i >= lu then EQUAL
              else
                case Int.compare (symToCol (Vector.sub (u, i)), symToCol (Vector.sub (v, i))) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  structure WordMap = OrdMapFn (struct
    type ord_key = word
    val compare = cmpWordShortLex
  end)

  structure IntPairMap = OrdMapFn (struct
    type ord_key = int * int
    fun compare ((a1, b1), (a2, b2)) =
      case Int.compare (a1, a2) of
        EQUAL => Int.compare (b1, b2)
      | ord => ord
  end)

  structure TripleMap = OrdMapFn (struct
    type ord_key = int * int * int
    fun compare ((a1, b1, c1), (a2, b2, c2)) =
      case Int.compare (a1, a2) of
        EQUAL =>
          (case Int.compare (b1, b2) of
             EQUAL => Int.compare (c1, c2)
           | ord => ord)
      | ord => ord
  end)

  structure IntListMap = OrdMapFn (struct
    type ord_key = int list
    fun compare ([], []) = EQUAL
      | compare ([], _ :: _) = LESS
      | compare (_ :: _, []) = GREATER
      | compare (a :: ra, b :: rb) =
          case Int.compare (a, b) of
            EQUAL => compare (ra, rb)
          | ord => ord
  end)

  structure TagPairListMap = OrdMapFn (struct
    type ord_key = (int * int) list
    fun cmpP ((a1, b1), (a2, b2)) =
      case Int.compare (a1, a2) of
        EQUAL => Int.compare (b1, b2)
      | ord => ord
    fun compare ([], []) = EQUAL
      | compare ([], _ :: _) = LESS
      | compare (_ :: _, []) = GREATER
      | compare (x :: rx, y :: ry) =
          case cmpP (x, y) of
            EQUAL => compare (rx, ry)
          | ord => ord
  end)

  (* ---- DFA queries, trimming, and Moore minimization ---- *)

  fun dfaNumStates (d : dfa) : int = #numStates d

  fun dfaAccepts (d : dfa, w : word) : bool =
    let
      val n = #numGens d
      val len = Vector.length w
      val trans = #trans d
      fun go (i, st) =
        if i >= len then Vector.sub (#accept d, st)
        else
          let
            val x = Vector.sub (w, i)
          in
            if x = 0 orelse x < ~n orelse x > n then false
            else
              let
                val nxt = Vector.sub (Vector.sub (trans, st), symToCol x)
              in
                if nxt < 0 then false else go (i + 1, nxt)
              end
          end
    in
      if #numStates d <= 0 then false else go (0, 0)
    end

  fun dfaLanguageSize (d : dfa) : IntInf.int option =
    let
      val m = #numStates d
      val alpha = 2 * #numGens d
      val accept = #accept d
      val trans = #trans d
    in
      if m <= 0 then SOME zeroI
      else
        let
          (* Step 1: Reachable states from 0 *)
          val reach = Array.array (m, false)
          val () = Array.update (reach, 0, true)
          fun bfsF q =
            case Queue.dequeue q of
              NONE => ()
            | SOME (u, q1) =>
                let
                  val row = Vector.sub (trans, u)
                  fun scan (c, qa) =
                    if c >= alpha then qa
                    else
                      let val v = Vector.sub (row, c)
                      in
                        if v >= 0 andalso not (Array.sub (reach, v)) then
                          (Array.update (reach, v, true); scan (c + 1, Queue.enqueue (qa, v)))
                        else scan (c + 1, qa)
                      end
                in
                  bfsF (scan (0, q1))
                end
          val () = bfsF (Queue.enqueue (Queue.empty, 0))

          (* Step 2: Reverse edges and co-reachable states from accepting reachable states *)
          val revAdj : int list array = Array.array (m, [])
          fun buildRev u =
            if u >= m then ()
            else if not (Array.sub (reach, u)) then buildRev (u + 1)
            else
              let
                val row = Vector.sub (trans, u)
                fun scan c =
                  if c >= alpha then ()
                  else
                    let val v = Vector.sub (row, c)
                    in
                      if v >= 0 then Array.update (revAdj, v, u :: Array.sub (revAdj, v)) else ();
                      scan (c + 1)
                    end
              in
                scan 0; buildRev (u + 1)
              end
          val () = buildRev 0

          val coreach = Array.array (m, false)
          val initQ =
            let
              fun go (u, q) =
                if u >= m then q
                else if Array.sub (reach, u) andalso Vector.sub (accept, u) then
                  (Array.update (coreach, u, true); go (u + 1, Queue.enqueue (q, u)))
                else go (u + 1, q)
            in
              go (0, Queue.empty)
            end

          fun bfsB q =
            case Queue.dequeue q of
              NONE => ()
            | SOME (v, q1) =>
                let
                  val q2 =
                    List.foldl (fn (u, qa) =>
                      if not (Array.sub (coreach, u)) then
                        (Array.update (coreach, u, true); Queue.enqueue (qa, u))
                      else qa) q1 (Array.sub (revAdj, v))
                in
                  bfsB q2
                end
          val () = bfsB initQ
        in
          if not (Array.sub (coreach, 0)) then SOME zeroI
          else
            let
              (* Step 3: 3-color iterative DFS on live (reach and coreach) subgraph *)
              val color = Array.array (m, 0)
              val paths = Array.array (m, zeroI)
              fun liveOut u =
                let
                  val row = Vector.sub (trans, u)
                  fun go (c, acc) =
                    if c >= alpha then List.rev acc
                    else
                      let val v = Vector.sub (row, c)
                      in
                        if v >= 0 andalso Array.sub (coreach, v) then go (c + 1, v :: acc)
                        else go (c + 1, acc)
                      end
                in
                  go (0, [])
                end
              fun initCount u = if Vector.sub (accept, u) then oneI else zeroI
              fun dfs [] = SOME (Array.sub (paths, 0))
                | dfs ((u, edgesLeft, acc) :: stk) =
                    case edgesLeft of
                      [] =>
                        (Array.update (color, u, 2);
                         Array.update (paths, u, acc);
                         case stk of
                           [] => SOME acc
                         | (p, pRest, pAcc) :: pStk =>
                             dfs ((p, pRest, IntInf.+ (pAcc, acc)) :: pStk))
                    | v :: vRest =>
                        let val c = Array.sub (color, v)
                        in
                          if c = 1 then NONE
                          else if c = 2 then
                            dfs ((u, vRest, IntInf.+ (acc, Array.sub (paths, v))) :: stk)
                          else
                            (Array.update (color, v, 1);
                             dfs ((v, liveOut v, initCount v) :: (u, vRest, acc) :: stk))
                        end
              val () = Array.update (color, 0, 1)
            in
              dfs [(0, liveOut 0, initCount 0)]
            end
        end
    end

  fun minimizeDfa (d : dfa) : dfa =
    let
      val n = #numGens d
      val alpha = 2 * n
      val m = #numStates d
      val accept = #accept d
      val trans = #trans d
      (* Step 1: Trim to reachable & co-reachable states *)
      val reach = Array.array (m, false)
      val () = if m > 0 then Array.update (reach, 0, true) else ()
      fun bfsF q =
        case Queue.dequeue q of
          NONE => ()
        | SOME (u, q1) =>
            let
              val row = Vector.sub (trans, u)
              fun scan (c, qa) =
                if c >= alpha then qa
                else
                  let val v = Vector.sub (row, c)
                  in
                    if v >= 0 andalso not (Array.sub (reach, v)) then
                      (Array.update (reach, v, true); scan (c + 1, Queue.enqueue (qa, v)))
                    else scan (c + 1, qa)
                  end
            in
              bfsF (scan (0, q1))
            end
      val () = if m > 0 then bfsF (Queue.enqueue (Queue.empty, 0)) else ()

      val revAdj : int list array = Array.array (m, [])
      fun buildRev u =
        if u >= m then ()
        else if not (Array.sub (reach, u)) then buildRev (u + 1)
        else
          let
            val row = Vector.sub (trans, u)
            fun scan c =
              if c >= alpha then ()
              else
                let val v = Vector.sub (row, c)
                in
                  if v >= 0 then Array.update (revAdj, v, u :: Array.sub (revAdj, v)) else ();
                  scan (c + 1)
                end
          in
            scan 0; buildRev (u + 1)
          end
      val () = buildRev 0

      val coreach = Array.array (m, false)
      val initQ =
        let
          fun go (u, q) =
            if u >= m then q
            else if Array.sub (reach, u) andalso Vector.sub (accept, u) then
              (Array.update (coreach, u, true); go (u + 1, Queue.enqueue (q, u)))
            else go (u + 1, q)
        in
          go (0, Queue.empty)
        end
      fun bfsB q =
        case Queue.dequeue q of
          NONE => ()
        | SOME (v, q1) =>
            let
              val q2 =
                List.foldl (fn (u, qa) =>
                  if not (Array.sub (coreach, u)) then
                    (Array.update (coreach, u, true); Queue.enqueue (qa, u))
                  else qa) q1 (Array.sub (revAdj, v))
            in
              bfsB q2
            end
      val () = bfsB initQ
    in
      if m <= 0 orelse not (Array.sub (coreach, 0)) then
        {
          numGens = n,
          numStates = 1,
          accept = Vector.fromList [false],
          trans = Vector.fromList [Vector.tabulate (alpha, fn _ => ~1)]
        }
      else
        let
          val remap = Array.array (m, ~1)
          val () = Array.update (remap, 0, 0)
          fun assign (u, nid) =
            if u >= m then nid
            else if u <> 0 andalso Array.sub (coreach, u) then
              (Array.update (remap, u, nid); assign (u + 1, nid + 1))
            else assign (u + 1, nid)
          val liveN = assign (0, 1)
          val invRemap = Array.array (liveN, 0)
          fun fillInv u =
            if u >= m then ()
            else
              let val nu = Array.sub (remap, u)
              in
                if nu >= 0 then Array.update (invRemap, nu, u) else ();
                fillInv (u + 1)
              end
          val () = fillInv 0

          val tAcc = Vector.tabulate (liveN, fn i => Vector.sub (accept, Array.sub (invRemap, i)))
          val tTrans =
            Vector.tabulate (liveN, fn i =>
              let val u = Array.sub (invRemap, i)
              in Vector.tabulate (alpha, fn c =>
                   let val v = Vector.sub (Vector.sub (trans, u), c)
                   in if v < 0 then ~1 else Array.sub (remap, v) end)
              end)

          (* Step 2: Moore partition refinement *)
          val initBlock =
            Vector.tabulate (liveN, fn i => if Vector.sub (tAcc, i) then 1 else 0)
          fun countDistinct (v : int vector) : int =
            let
              val s = Vector.foldl (fn (x, acc) => IntSet.add (acc, x)) IntSet.empty v
            in
              IntSet.size s
            end

          fun refine (blocks : int vector, numBlocks : int) : int vector * int =
            let
              fun sigOf (i : int) : int list =
                let
                  val row = Vector.sub (tTrans, i)
                  val accTag = if Vector.sub (tAcc, i) then 1 else 0
                  val curB = Vector.sub (blocks, i)
                  fun collect (c, acc) =
                    if c < 0 then curB :: accTag :: acc
                    else
                      let
                        val v = Vector.sub (row, c)
                        val vb = if v < 0 then ~1 else Vector.sub (blocks, v)
                      in
                        collect (c - 1, vb :: acc)
                      end
                in
                  collect (alpha - 1, [])
                end
              fun assignNew (i, sigMap, nextB, newArr) =
                if i >= liveN then (Vector.tabulate (liveN, fn k => Array.sub (newArr, k)), nextB)
                else
                  let
                    val sg = sigOf i
                  in
                    case IntListMap.find (sigMap, sg) of
                      SOME bid =>
                        (Array.update (newArr, i, bid);
                         assignNew (i + 1, sigMap, nextB, newArr))
                    | NONE =>
                        (Array.update (newArr, i, nextB);
                         assignNew (i + 1, IntListMap.insert (sigMap, sg, nextB), nextB + 1, newArr))
                  end
              val (blocks', numBlocks') =
                assignNew (0, IntListMap.empty, 0, Array.array (liveN, 0))
            in
              if numBlocks' = numBlocks then (blocks', numBlocks')
              else refine (blocks', numBlocks')
            end

          val (finalBlocks, numFinal) = refine (initBlock, countDistinct initBlock)
          (* Ensure block of state 0 is state 0 *)
          val b0 = Vector.sub (finalBlocks, 0)
          fun permBlock b =
            if b = b0 then 0
            else if b = 0 then b0
            else b
          val repOfBlock = Array.array (numFinal, ~1)
          fun fillReps i =
            if i >= liveN then ()
            else
              let val pb = permBlock (Vector.sub (finalBlocks, i))
              in
                if Array.sub (repOfBlock, pb) = ~1 then Array.update (repOfBlock, pb, i) else ();
                fillReps (i + 1)
              end
          val () = fillReps 0

          val minAcc =
            Vector.tabulate (numFinal, fn b => Vector.sub (tAcc, Array.sub (repOfBlock, b)))
          val minTrans =
            Vector.tabulate (numFinal, fn b =>
              let val r = Array.sub (repOfBlock, b)
              in Vector.tabulate (alpha, fn c =>
                   let val v = Vector.sub (Vector.sub (tTrans, r), c)
                   in if v < 0 then ~1 else permBlock (Vector.sub (finalBlocks, v)) end)
              end)
        in
          {
            numGens = n,
            numStates = numFinal,
            accept = minAcc,
            trans = minTrans
          }
        end
    end

  (* ---- Word-acceptor construction from confluent RWS (Aho-Corasick) ---- *)

  fun buildWordAcceptorFromConfluent (bdg : budget, rws : RWS.t) : dfa option =
    let
      val n = RWS.numGenerators rws
      val alpha = 2 * n
      val maxStates = #maxFsaStates bdg
      val rules = RWS.rules rws
      val maxNodes =
        1 + List.foldl (fn (r, acc) => acc + Vector.length (#lhs r)) 0 rules
      val goArr : int IntMap.map array = Array.array (maxNodes, IntMap.empty)
      val outArr = Array.array (maxNodes, false)

      fun insertRule ({lhs, ...} : RWS.rule, nn) =
        let
          val len = Vector.length lhs
          fun walk (i, cur, nextN) =
            if i >= len then (Array.update (outArr, cur, true); nextN)
            else
              let
                val sym = Vector.sub (lhs, i)
                val edges = Array.sub (goArr, cur)
              in
                case IntMap.find (edges, sym) of
                  SOME nxt => walk (i + 1, nxt, nextN)
                | NONE =>
                    (Array.update (goArr, cur, IntMap.insert (edges, sym, nextN));
                     walk (i + 1, nextN, nextN + 1))
              end
        in
          if len = 0 then nn else walk (0, 0, nn)
        end
      val numNodes = List.foldl insertRule 1 rules
      val failArr = Array.array (numNodes, 0)
      val initQ =
        IntMap.foldl
          (fn (v, q) => (Array.update (failArr, v, 0); Queue.enqueue (q, v)))
          Queue.empty (Array.sub (goArr, 0))
      fun buildFail q =
        case Queue.dequeue q of
          NONE => ()
        | SOME (u, q1) =>
            let
              val q2 =
                IntMap.foldli
                  (fn (sym, v, qa) =>
                    let
                      fun findF f =
                        case IntMap.find (Array.sub (goArr, f), sym) of
                          SOME target => target
                        | NONE => if f = 0 then 0 else findF (Array.sub (failArr, f))
                      val fv = findF (Array.sub (failArr, u))
                      val () = Array.update (failArr, v, fv)
                      val () =
                        if Array.sub (outArr, fv) then Array.update (outArr, v, true) else ()
                    in
                      Queue.enqueue (qa, v)
                    end)
                  q1 (Array.sub (goArr, u))
            in
              buildFail q2
            end
      val () = buildFail initQ

      fun stepAC (st, sym) =
        let
          fun follow s =
            case IntMap.find (Array.sub (goArr, s), sym) of
              SOME nxt => nxt
            | NONE => if s = 0 then 0 else follow (Array.sub (failArr, s))
        in
          follow st
        end

      val remap = Array.array (numNodes, ~1)
      val () = Array.update (remap, 0, 0)
      val revNodes : int list array = Array.array (1, [0])
      fun bfs (q, count) =
        case Queue.dequeue q of
          NONE => SOME count
        | SOME (u, q1) =>
            let
              fun scan (c, qa, cnt) =
                if c >= alpha then (qa, cnt)
                else
                  let
                    val v = stepAC (u, colToSym c)
                  in
                    if Array.sub (outArr, v) then scan (c + 1, qa, cnt)
                    else if Array.sub (remap, v) <> ~1 then scan (c + 1, qa, cnt)
                    else if cnt + 1 > maxStates then (qa, ~1)
                    else
                      (Array.update (remap, v, cnt);
                       Array.update (revNodes, 0, v :: Array.sub (revNodes, 0));
                       scan (c + 1, Queue.enqueue (qa, v), cnt + 1))
                  end
              val (q2, count') = scan (0, q1, count)
            in
              if count' < 0 then NONE else bfs (q2, count')
            end
    in
      if maxStates < 1 then NONE
      else
        case bfs (Queue.enqueue (Queue.empty, 0), 1) of
          NONE => NONE
        | SOME numSt =>
            let
              val nodeVec = Vector.fromList (List.rev (Array.sub (revNodes, 0)))
              val trans =
                Vector.tabulate (numSt, fn i =>
                  let val u = Vector.sub (nodeVec, i)
                  in Vector.tabulate (alpha, fn c =>
                       let val v = stepAC (u, colToSym c)
                       in if Array.sub (outArr, v) then ~1 else Array.sub (remap, v) end)
                  end)
              val rawDfa : dfa = {
                numGens = n,
                numStates = numSt,
                accept = Vector.tabulate (numSt, fn _ => true),
                trans = trans
              }
            in
              SOME (minimizeDfa rawDfa)
            end
    end

  (* ---- Holt-Epstein word-difference DFA, fsawa word acceptor, and multipliers ---- *)

  fun buildWordDiff (bdg : budget, rws : RWS.t, extraRelators : word list) : wd_dfa option =
    let
      val n = RWS.numGenerators rws
      val alpha = 2 * n
      val padAlpha = alpha + 1
      val maxStates = #maxFsaStates bdg

      fun addDiff (w : word, (dm, acc, cnt)) =
        if cnt < 0 then (dm, acc, ~1)
        else
          let
            val rw = RWS.reduce (rws, w)
          in
            case WordMap.find (dm, rw) of
              SOME _ => (dm, acc, cnt)
            | NONE =>
                if cnt + 1 > maxStates then (dm, acc, ~1)
                else (WordMap.insert (dm, rw, cnt), rw :: acc, cnt + 1)
          end

      fun addWithInv (w : word, st) =
        let
          val st1 = addDiff (w, st)
        in
          addDiff (invertWord w, st1)
        end

      (* 1. Identity and all single generators / inverses *)
      val st0 = addDiff (emptyWord, (WordMap.empty, [], 0))
      val st1 =
        let
          fun go (c, st) =
            if c >= alpha then st
            else go (c + 1, addDiff (Vector.fromList [colToSym c], st))
        in
          go (0, st0)
        end

      (* 2. Prefix word differences of every rewrite rule *)
      val st2 =
        List.foldl
          (fn ({lhs, rhs}, st) =>
            let
              val ll = Vector.length lhs
              val lr = Vector.length rhs
              val mLen = Int.max (ll, lr)
              fun go (k, s) =
                if k > mLen then s
                else
                  let
                    val pL = sliceWord (lhs, 0, Int.min (k, ll))
                    val pR = sliceWord (rhs, 0, Int.min (k, lr))
                    val d = concatWords (invertWord pL, pR)
                  in
                    go (k + 1, addWithInv (d, s))
                  end
            in
              go (1, st)
            end)
          st1 (RWS.rules rws)

      (* 3. Prefix word differences of cyclic shifts of defining relators *)
      val (diffMap, diffsRev, numDiffs) =
        List.foldl
          (fn (rel, st) =>
            let
              val cr = cyclicReduce rel
              val len = Vector.length cr
              val icr = invertWord cr
              val half = (len div 2) + 1
              fun addShifts (src, sh, s) =
                if sh >= len then s
                else
                  let
                    val rot = rotateWord (src, sh)
                    fun addP (k, sAcc) =
                      if k > half then sAcc
                      else addP (k + 1, addWithInv (sliceWord (rot, 0, k), sAcc))
                  in
                    addShifts (src, sh + 1, addP (1, s))
                  end
            in
              if len = 0 then st
              else addShifts (icr, 0, addShifts (cr, 0, st))
            end)
          st2 extraRelators
    in
      if numDiffs < 0 then NONE
      else
        let
          val diffs = Vector.fromList (List.rev diffsRev)
          val trans =
            Vector.tabulate (numDiffs, fn dIdx =>
              let
                val d = Vector.sub (diffs, dIdx)
                fun scanA (a, mp) =
                  if a >= padAlpha then mp
                  else
                    let
                      val pre =
                        if a = 0 then d
                        else concatWords (Vector.fromList [~(padToSym a)], d)
                      fun scanB (b, m2) =
                        if b >= padAlpha then m2
                        else if a = 0 andalso b = 0 then scanB (b + 1, m2)
                        else
                          let
                            val cand =
                              if b = 0 then pre
                              else concatWords (pre, Vector.fromList [padToSym b])
                            val red = RWS.reduce (rws, cand)
                          in
                            case WordMap.find (diffMap, red) of
                              NONE => scanB (b + 1, m2)
                            | SOME tgt =>
                                scanB (b + 1, IntMap.insert (m2, pairKey (padAlpha, a, b), tgt))
                          end
                    in
                      scanA (a + 1, scanB (0, mp))
                    end
              in
                scanA (0, IntMap.empty)
              end)
        in
          SOME {numGens = n, diffs = diffs, trans = trans}
        end
    end

  (* Holt-Epstein `fsawa`: subset construction building the shortlex word acceptor from `WD`. *)
  fun buildWordAcceptorFromWD (bdg : budget, wd : wd_dfa) : dfa option =
    let
      val n = #numGens wd
      val alpha = 2 * n
      val padAlpha = alpha + 1
      val maxStates = #maxFsaStates bdg
      val wdTrans = #trans wd

      fun cmpTag ((d1, t1), (d2, t2)) =
        case Int.compare (d1, d2) of
          EQUAL => Int.compare (t1, t2)
        | ord => ord

      fun stepSet (st : (int * int) list, aPad : int) : (int * int) list option =
        let
          fun lookup (d, a, b) = IntMap.find (Vector.sub (wdTrans, d), pairKey (padAlpha, a, b))
          (* Check (0, EQ) transitions *)
          fun fromId (b, acc) =
            if b >= aPad then SOME acc
            else
              case lookup (0, aPad, b) of
                NONE => fromId (b + 1, acc)
              | SOME 0 => NONE (* Identity reached via strictly smaller word => reject! *)
              | SOME d' =>
                  let val tag = if b = 0 then 0 else 1
                  in fromId (b + 1, (d', tag) :: acc) end

          fun fromExisting ([], acc) = SOME acc
            | fromExisting ((d, tag) :: rest, acc) =
                if tag = 0 then
                  (* Shorter word: tape 2 must stay padded (b = 0) *)
                  (case lookup (d, aPad, 0) of
                     NONE => fromExisting (rest, acc)
                   | SOME 0 => NONE
                   | SOME d' => fromExisting (rest, (d', 0) :: acc))
                else
                  (* Equal-length strictly lex-smaller word: tape 2 can be 0 or any 1..alpha *)
                  let
                    fun tryB (b, a2) =
                      if b >= padAlpha then SOME a2
                      else
                        case lookup (d, aPad, b) of
                          NONE => tryB (b + 1, a2)
                        | SOME 0 => NONE
                        | SOME d' =>
                            let val tag' = if b = 0 then 0 else 1
                            in tryB (b + 1, (d', tag') :: a2) end
                  in
                    case tryB (0, acc) of
                      NONE => NONE
                    | SOME acc' => fromExisting (rest, acc')
                  end
        in
          case fromId (0, []) of
            NONE => NONE
          | SOME acc1 =>
              (case fromExisting (st, acc1) of
                 NONE => NONE
               | SOME acc2 => SOME (ListSort.sortUnique cmpTag acc2))
        end

      fun bfs (q, stateMap, statesRev, transRev, count) =
        case Queue.dequeue q of
          NONE => SOME (count, List.rev transRev)
        | SOME ((sid, st), q1) =>
            let
              fun scanCol (c, qa, sm, sr, cnt, rowRev) =
                if c >= alpha then
                  (qa, sm, sr, cnt, Vector.fromList (List.rev rowRev))
                else
                  case stepSet (st, c + 1) of
                    NONE => scanCol (c + 1, qa, sm, sr, cnt, ~1 :: rowRev)
                  | SOME nxtSt =>
                      (case TagPairListMap.find (sm, nxtSt) of
                         SOME nxtId => scanCol (c + 1, qa, sm, sr, cnt, nxtId :: rowRev)
                       | NONE =>
                           if cnt + 1 > maxStates then (qa, sm, sr, ~1, Vector.fromList [])
                           else
                             let
                               val nxtId = cnt
                               val sm' = TagPairListMap.insert (sm, nxtSt, nxtId)
                               val qa' = Queue.enqueue (qa, (nxtId, nxtSt))
                             in
                               scanCol (c + 1, qa', sm', nxtSt :: sr, cnt + 1, nxtId :: rowRev)
                             end)
              val (q2, sm2, sr2, cnt2, row) = scanCol (0, q1, stateMap, statesRev, count, [])
            in
              if cnt2 < 0 then NONE
              else bfs (q2, sm2, sr2, row :: transRev, cnt2)
            end
    in
      if maxStates < 1 then NONE
      else
        let
          val initMap = TagPairListMap.insert (TagPairListMap.empty, [], 0)
        in
          case bfs (Queue.enqueue (Queue.empty, (0, [])), initMap, [[]], [], 1) of
            NONE => NONE
          | SOME (numSt, rows) =>
              SOME (minimizeDfa {
                numGens = n,
                numStates = numSt,
                accept = Vector.tabulate (numSt, fn _ => true),
                trans = Vector.fromList rows
              })
        end
    end

  (* Build shared 2-tape product graph W x W x WD (with pad-at-most-1) and trim per target diff. *)
  fun buildMultipliers (bdg : budget, wa : dfa, wd : wd_dfa, rws : RWS.t)
      : (mult_dfa * mult_dfa vector) option =
    let
      val n = #numGens wa
      val alpha = 2 * n
      val padAlpha = alpha + 1
      val numW = #numStates wa
      val padState = numW
      val maxStates = #maxFsaStates bdg
      val waAcc = #accept wa
      val waTrans = #trans wa
      val wdTrans = #trans wd
      val diffs = #diffs wd
      val numDiffs = Vector.length diffs

      val diffToIdx =
        let
          fun go (i, mp) =
            if i >= numDiffs then mp
            else go (i + 1, WordMap.insert (mp, Vector.sub (diffs, i), i))
        in
          go (0, WordMap.empty)
        end

      fun stepTape (s : int, symPad : int) : int =
        if symPad = 0 then
          (* Pad allowed only ONCE at end of word (s < numW and accepting) *)
          if s < numW andalso Vector.sub (waAcc, s) then padState else ~1
        else
          if s < numW then Vector.sub (Vector.sub (waTrans, s), symPad - 1) else ~1

      fun isAcceptTape (s : int) : bool =
        s = padState orelse (s < numW andalso Vector.sub (waAcc, s))

      (* BFS reachable product states (s1, s2, dIdx) *)
      fun bfs (q, sm, nodesRev, transRev, cnt) =
        case Queue.dequeue q of
          NONE => SOME (cnt, Vector.fromList (List.rev nodesRev), Vector.fromList (List.rev transRev))
        | SOME ((_, (s1, s2, dIdx)), q1) =>
            if s1 = padState orelse s2 = padState then
              (* At most one pad symbol allowed on either tape *)
              bfs (q1, sm, nodesRev, IntMap.empty :: transRev, cnt)
            else
              let
                val wdEdges = Vector.sub (wdTrans, dIdx)
                val (q2, sm2, nr2, cnt2, rowMap) =
                  IntMap.foldli
                    (fn (key, dNext, (qa, sma, nra, c, rm)) =>
                      if c < 0 then (qa, sma, nra, ~1, rm)
                      else
                        let
                          val a = key div padAlpha
                          val b = key mod padAlpha
                          val s1' = stepTape (s1, a)
                          val s2' = stepTape (s2, b)
                        in
                          if s1' < 0 orelse s2' < 0 then (qa, sma, nra, c, rm)
                          else
                            let
                              val nxtTuple = (s1', s2', dNext)
                            in
                              case TripleMap.find (sma, nxtTuple) of
                                SOME nxtId =>
                                  (qa, sma, nra, c, IntMap.insert (rm, key, nxtId))
                              | NONE =>
                                  if c + 1 > maxStates then (qa, sma, nra, ~1, rm)
                                  else
                                    (Queue.enqueue (qa, (c, nxtTuple)),
                                     TripleMap.insert (sma, nxtTuple, c),
                                     nxtTuple :: nra,
                                     c + 1,
                                     IntMap.insert (rm, key, c))
                            end
                        end)
                    (q1, sm, nodesRev, cnt, IntMap.empty) wdEdges
              in
                if cnt2 < 0 then NONE
                else bfs (q2, sm2, nr2, rowMap :: transRev, cnt2)
              end

      fun trimMultiplier (numP : int, nodes : (int * int * int) vector,
                          pTrans : int IntMap.map vector, targetDiff : int) : mult_dfa =
        let
          val revAdj : int list array = Array.array (numP, [])
          fun buildRev u =
            if u >= numP then ()
            else
              (IntMap.app (fn v => Array.update (revAdj, v, u :: Array.sub (revAdj, v)))
                 (Vector.sub (pTrans, u));
               buildRev (u + 1))
          val () = buildRev 0

          val coreach = Array.array (numP, false)
          val initQ =
            let
              fun go (u, q) =
                if u >= numP then q
                else
                  let val (s1, s2, d) = Vector.sub (nodes, u)
                  in
                    if d = targetDiff andalso isAcceptTape s1 andalso isAcceptTape s2 then
                      (Array.update (coreach, u, true); go (u + 1, Queue.enqueue (q, u)))
                    else go (u + 1, q)
                  end
            in
              go (0, Queue.empty)
            end

          fun bfsB q =
            case Queue.dequeue q of
              NONE => ()
            | SOME (v, q1) =>
                let
                  val q2 =
                    List.foldl (fn (u, qa) =>
                      if not (Array.sub (coreach, u)) then
                        (Array.update (coreach, u, true); Queue.enqueue (qa, u))
                      else qa) q1 (Array.sub (revAdj, v))
                in
                  bfsB q2
                end
          val () = bfsB initQ
        in
          if not (Array.sub (coreach, 0)) then
            {
              numGens = n,
              numStates = 1,
              startState = 0,
              accept = Vector.fromList [false],
              trans = Vector.fromList [IntMap.empty]
            }
          else
            let
              val remap = Array.array (numP, ~1)
              val () = Array.update (remap, 0, 0)
              fun assign (u, nid) =
                if u >= numP then nid
                else if u <> 0 andalso Array.sub (coreach, u) then
                  (Array.update (remap, u, nid); assign (u + 1, nid + 1))
                else assign (u + 1, nid)
              val liveN = assign (0, 1)
              val invRemap = Array.array (liveN, 0)
              fun fillInv u =
                if u >= numP then ()
                else
                  let val nu = Array.sub (remap, u)
                  in
                    if nu >= 0 then Array.update (invRemap, nu, u) else ();
                    fillInv (u + 1)
                  end
              val () = fillInv 0

              val accVec =
                Vector.tabulate (liveN, fn i =>
                  let val (s1, s2, d) = Vector.sub (nodes, Array.sub (invRemap, i))
                  in d = targetDiff andalso isAcceptTape s1 andalso isAcceptTape s2 end)
              val trVec =
                Vector.tabulate (liveN, fn i =>
                  let val u = Array.sub (invRemap, i)
                  in
                    IntMap.foldli
                      (fn (k, v, mp) =>
                        let val nv = Array.sub (remap, v)
                        in if nv >= 0 then IntMap.insert (mp, k, nv) else mp end)
                      IntMap.empty (Vector.sub (pTrans, u))
                  end)
            in
              {
                numGens = n,
                numStates = liveN,
                startState = 0,
                accept = accVec,
                trans = trVec
              }
            end
        end

      val initTuple = (0, 0, 0)
      val initSm = TripleMap.insert (TripleMap.empty, initTuple, 0)
    in
      if maxStates < 1 then NONE
      else
        case bfs (Queue.enqueue (Queue.empty, (0, initTuple)), initSm, [initTuple], [], 1) of
          NONE => NONE
        | SOME (numP, nodes, pTrans) =>
            let
              val eqMult = trimMultiplier (numP, nodes, pTrans, 0)
              fun makeGenMults (c, acc) =
                if c >= alpha then SOME (eqMult, Vector.fromList (List.rev acc))
                else
                  let
                    val xRed = RWS.reduce (rws, Vector.fromList [colToSym c])
                  in
                    case WordMap.find (diffToIdx, xRed) of
                      NONE => NONE
                    | SOME dIdx =>
                        makeGenMults (c + 1, trimMultiplier (numP, nodes, pTrans, dIdx) :: acc)
                  end
            in
              makeGenMults (0, [])
            end
    end

  (* ---- Holt-Epstein Axiom Verification ---- *)

  (* Verify proj_1(L(M)) = L(W) via bounded subset construction of tape-1 projection. *)
  fun verifyTape1Total (bdg : budget, wa : dfa, m : mult_dfa) : bool =
    let
      val n = #numGens wa
      val alpha = 2 * n
      val padAlpha = alpha + 1
      val maxStates = #maxFsaStates bdg
      val mTrans = #trans m
      val mAcc = #accept m
      val waTrans = #trans wa
      val waAcc = #accept wa

      fun stateCanAcceptTape1 (q : int) : bool =
        Vector.sub (mAcc, q) orelse
        let
          val edges = Vector.sub (mTrans, q)
          fun tryPadB b =
            if b >= padAlpha then false
            else
              case IntMap.find (edges, pairKey (padAlpha, 0, b)) of
                SOME q' => Vector.sub (mAcc, q') orelse tryPadB (b + 1)
              | NONE => tryPadB (b + 1)
        in
          tryPadB 1
        end

      fun stepSubset (qs : int list, aPad : int) : int list =
        let
          val targets =
            List.foldl
              (fn (q, acc) =>
                let
                  val edges = Vector.sub (mTrans, q)
                  fun scanB (b, a2) =
                    if b >= padAlpha then a2
                    else
                      case IntMap.find (edges, pairKey (padAlpha, aPad, b)) of
                        SOME q' => scanB (b + 1, q' :: a2)
                      | NONE => scanB (b + 1, a2)
                in
                  scanB (0, acc)
                end)
              [] qs
        in
          ListSort.sortUnique Int.compare targets
        end

      (* Synchronized product BFS of (W_state, subset_of_M_states) *)
      fun bfs (q, seen, cnt) =
        case Queue.dequeue q of
          NONE => true
        | SOME ((wSt, mSet), q1) =>
            let
              val wAccept = wSt >= 0 andalso Vector.sub (waAcc, wSt)
              val mAccept = List.exists stateCanAcceptTape1 mSet
            in
              if wAccept <> mAccept then false
              else
                let
                  fun scanCol (c, qa, sn, ct) =
                    if c >= alpha then SOME (qa, sn, ct)
                    else
                      let
                        val wNxt = if wSt < 0 then ~1 else Vector.sub (Vector.sub (waTrans, wSt), c)
                        val mNxt = stepSubset (mSet, c + 1)
                      in
                        if wNxt < 0 andalso List.null mNxt then
                          scanCol (c + 1, qa, sn, ct)
                        else
                          let
                            val key = wNxt :: mNxt
                          in
                            case IntListMap.find (sn, key) of
                              SOME () => scanCol (c + 1, qa, sn, ct)
                            | NONE =>
                                if ct + 1 > maxStates then NONE
                                else
                                  scanCol (c + 1, Queue.enqueue (qa, (wNxt, mNxt)),
                                           IntListMap.insert (sn, key, ()), ct + 1)
                          end
                      end
                in
                  case scanCol (0, q1, seen, cnt) of
                    NONE => false
                  | SOME (q2, seen2, cnt2) => bfs (q2, seen2, cnt2)
                end
            end

      val initSet = [#startState m]
      val initSeen = IntListMap.insert (IntListMap.empty, 0 :: initSet, ())
    in
      bfs (Queue.enqueue (Queue.empty, (0, initSet)), initSeen, 1)
    end

  (* Verify functionality of 2-tape multiplier M: no u has two distinct v1 <> v2 in L(M). *)
  fun verifyFunctional (bdg : budget, m : mult_dfa) : bool =
    let
      val padAlpha = 2 * #numGens m + 1
      val maxStates = #maxFsaStates bdg
      val mTrans = #trans m
      val mAcc = #accept m

      (* Product states (q1, q2, diffFlag: 0 or 1) *)
      fun bfs (q, seen, cnt) =
        case Queue.dequeue q of
          NONE => true
        | SOME ((q1, q2, diff), qRest) =>
            if diff = 1 andalso Vector.sub (mAcc, q1) andalso Vector.sub (mAcc, q2) then
              false
            else
              let
                val e1 = Vector.sub (mTrans, q1)
                val e2 = Vector.sub (mTrans, q2)
                val res =
                  IntMap.foldli
                    (fn (k1, n1, accOpt) =>
                      case accOpt of
                        NONE => NONE
                      | SOME (qa, sn, ct) =>
                          let
                            val a = k1 div padAlpha
                            val b1 = k1 mod padAlpha
                            fun tryB2 (b2, qa2, sn2, ct2) =
                              if b2 >= padAlpha then SOME (qa2, sn2, ct2)
                              else
                                case IntMap.find (e2, pairKey (padAlpha, a, b2)) of
                                  NONE => tryB2 (b2 + 1, qa2, sn2, ct2)
                                | SOME n2 =>
                                    let
                                      val diff' = if diff = 1 orelse b1 <> b2 then 1 else 0
                                      val key = (n1, n2, diff')
                                    in
                                      case TripleMap.find (sn2, key) of
                                        SOME () => tryB2 (b2 + 1, qa2, sn2, ct2)
                                      | NONE =>
                                          if ct2 + 1 > maxStates then NONE
                                          else
                                            tryB2 (b2 + 1, Queue.enqueue (qa2, key),
                                                   TripleMap.insert (sn2, key, ()), ct2 + 1)
                                    end
                          in
                            tryB2 (0, qa, sn, ct)
                          end)
                    (SOME (qRest, seen, cnt)) e1
              in
                case res of
                  NONE => false
                | SOME (qNext, seenNext, cntNext) => bfs (qNext, seenNext, cntNext)
              end

      val s0 = #startState m
      val initKey = (s0, s0, 0)
      val initSeen = TripleMap.insert (TripleMap.empty, initKey, ())
    in
      bfs (Queue.enqueue (Queue.empty, initKey), initSeen, 1)
    end

  (* Verify M_= accepts only diagonal pairs (u, u) and accepts all of L(W). *)
  fun verifyEqMultiplier (bdg : budget, wa : dfa, eqM : mult_dfa) : bool =
    let
      val padAlpha = 2 * #numGens wa + 1
      val mTrans = #trans eqM
      val numSt = #numStates eqM
      fun allDiagonal s =
        if s >= numSt then true
        else
          IntMap.foldli
            (fn (key, _, ok) =>
              ok andalso (key div padAlpha) = (key mod padAlpha))
            true (Vector.sub (mTrans, s))
          andalso allDiagonal (s + 1)
    in
      dfaAccepts (wa, emptyWord)
      andalso allDiagonal 0
      andalso verifyTape1Total (bdg, wa, eqM)
    end

  (* Verify L(transpose(m1)) = L(m2) on deterministic 2-tape automata. *)
  fun verifyTransposeEqual (bdg : budget, m1 : mult_dfa, m2 : mult_dfa) : bool =
    let
      val padAlpha = 2 * #numGens m1 + 1
      val maxStates = #maxFsaStates bdg
      val t1 = #trans m1
      val a1 = #accept m1
      val t2 = #trans m2
      val a2 = #accept m2

      fun bfs (q, seen, cnt) =
        case Queue.dequeue q of
          NONE => true
        | SOME ((s1, s2), qRest) =>
            let
              val acc1 = s1 >= 0 andalso Vector.sub (a1, s1)
              val acc2 = s2 >= 0 andalso Vector.sub (a2, s2)
            in
              if acc1 <> acc2 then false
              else
                let
                  val e1 = if s1 < 0 then IntMap.empty else Vector.sub (t1, s1)
                  val e2 = if s2 < 0 then IntMap.empty else Vector.sub (t2, s2)
                  (* Check all keys in transpose(e1) and e2 *)
                  val allKeys =
                    IntMap.foldli
                      (fn (k, _, s) =>
                        let val a = k div padAlpha val b = k mod padAlpha
                        in IntSet.add (s, pairKey (padAlpha, b, a)) end)
                      (IntMap.foldli (fn (k, _, s) => IntSet.add (s, k)) IntSet.empty e2)
                      e1
                  val res =
                    IntSet.foldl
                      (fn (k, accOpt) =>
                        case accOpt of
                          NONE => NONE
                        | SOME (qa, sn, ct) =>
                            let
                              val a = k div padAlpha
                              val b = k mod padAlpha
                              val n1 =
                                case IntMap.find (e1, pairKey (padAlpha, b, a)) of
                                  SOME v => v | NONE => ~1
                              val n2 =
                                case IntMap.find (e2, k) of
                                  SOME v => v | NONE => ~1
                              val pair = (n1, n2)
                            in
                              case IntPairMap.find (sn, pair) of
                                SOME () => SOME (qa, sn, ct)
                              | NONE =>
                                  if ct + 1 > maxStates then NONE
                                  else SOME (Queue.enqueue (qa, pair),
                                             IntPairMap.insert (sn, pair, ()), ct + 1)
                            end)
                      (SOME (qRest, seen, cnt)) allKeys
                in
                  case res of
                    NONE => false
                  | SOME (qN, snN, ctN) => bfs (qN, snN, ctN)
                end
            end

      val init = (#startState m1, #startState m2)
      val initSeen = IntPairMap.insert (IntPairMap.empty, init, ())
    in
      bfs (Queue.enqueue (Queue.empty, init), initSeen, 1)
    end

  (* Compose two deterministic 2-tape multipliers via bounded NFA composition + determinization. *)
  fun composeMultipliers (bdg : budget, m1 : mult_dfa, m2 : mult_dfa) : mult_dfa option =
    let
      val n = #numGens m1
      val padAlpha = 2 * n + 1
      val maxStates = #maxFsaStates bdg
      val t1 = #trans m1
      val a1 = #accept m1
      val t2 = #trans m2
      val a2 = #accept m2

      (* Encode pair (s1, s2) as single int for subset sets *)
      val stride = #numStates m2 + 1
      fun enc (s1, s2) = s1 * stride + s2
      fun dec code = (code div stride, code mod stride)

      fun isAccSet (set : int list) : bool =
        List.exists (fn code =>
          let val (s1, s2) = dec code
          in Vector.sub (a1, s1) andalso Vector.sub (a2, s2) end) set

      (* Close a product state set under (0, 0) intermediate-tape epsilon moves:
         (s1, s2) -> (n1, n2) whenever s1 --(0, b)--> n1 in m1 and s2 --(b, 0)--> n2 in m2. *)
      fun epsClose (init : int list) : int list =
        let
          val initSet = List.foldl (fn (x, s) => IntSet.add (s, x)) IntSet.empty init
          val initQ = List.foldl (fn (x, q) => Queue.enqueue (q, x)) Queue.empty init
          fun go (q, seen) =
            case Queue.dequeue q of
              NONE => IntSet.toList seen
            | SOME (code, q1) =>
                let
                  val (s1, s2) = dec code
                  val e1 = Vector.sub (t1, s1)
                  val e2 = Vector.sub (t2, s2)
                  fun tryB (b, qa, sn) =
                    if b >= padAlpha then (qa, sn)
                    else
                      case (IntMap.find (e1, pairKey (padAlpha, 0, b)),
                            IntMap.find (e2, pairKey (padAlpha, b, 0))) of
                        (SOME n1, SOME n2) =>
                          let val c' = enc (n1, n2)
                          in
                            if IntSet.member (sn, c') then tryB (b + 1, qa, sn)
                            else tryB (b + 1, Queue.enqueue (qa, c'), IntSet.add (sn, c'))
                          end
                      | _ => tryB (b + 1, qa, sn)
                  val (q2, seen2) = tryB (1, q1, seen)
                in
                  go (q2, seen2)
                end
        in
          go (initQ, initSet)
        end

      fun stepSet (set : int list) : (int * int list) list =
        let
          val byKey =
            List.foldl
              (fn (code, mp) =>
                let
                  val (s1, s2) = dec code
                  val e1 = Vector.sub (t1, s1)
                  val e2 = Vector.sub (t2, s2)
                in
                  IntMap.foldli
                    (fn (k1, n1, mAcc) =>
                      let
                        val a = k1 div padAlpha
                        val b = k1 mod padAlpha
                        fun scanC (c, ma) =
                          if c >= padAlpha then ma
                          else if a = 0 andalso c = 0 then scanC (c + 1, ma)
                          else
                            case IntMap.find (e2, pairKey (padAlpha, b, c)) of
                              NONE => scanC (c + 1, ma)
                            | SOME n2 =>
                                let
                                  val outKey = pairKey (padAlpha, a, c)
                                  val tgt = enc (n1, n2)
                                  val prev =
                                    case IntMap.find (ma, outKey) of
                                      SOME lst => lst | NONE => []
                                in
                                  scanC (c + 1, IntMap.insert (ma, outKey, tgt :: prev))
                                end
                      in
                        scanC (0, mAcc)
                      end)
                    mp e1
                end)
              IntMap.empty set
        in
          IntMap.foldli
            (fn (k, lst, acc) => (k, epsClose lst) :: acc)
            [] byKey
        end

      fun bfs (q, sm, accRev, transRev, cnt) =
        case Queue.dequeue q of
          NONE =>
            SOME {
              numGens = n,
              numStates = cnt,
              startState = 0,
              accept = Vector.fromList (List.rev accRev),
              trans = Vector.fromList (List.rev transRev)
            }
        | SOME ((_, set), q1) =>
            let
              val edges = stepSet set
              val res =
                List.foldl
                  (fn ((k, nxtSet), stOpt) =>
                    case stOpt of
                      NONE => NONE
                    | SOME (qa, sma, ar, rm, ct) =>
                        case IntListMap.find (sma, nxtSet) of
                          SOME nid => SOME (qa, sma, ar, IntMap.insert (rm, k, nid), ct)
                        | NONE =>
                            if ct + 1 > maxStates then NONE
                            else
                              SOME (Queue.enqueue (qa, (ct, nxtSet)),
                                    IntListMap.insert (sma, nxtSet, ct),
                                    isAccSet nxtSet :: ar,
                                    IntMap.insert (rm, k, ct),
                                    ct + 1))
                  (SOME (q1, sm, accRev, IntMap.empty, cnt)) edges
            in
              case res of
                NONE => NONE
              | SOME (q2, sm2, acc2, rowMap, cnt2) =>
                  bfs (q2, sm2, acc2, rowMap :: transRev, cnt2)
            end

      val initSet = epsClose [enc (#startState m1, #startState m2)]
      val initSm = IntListMap.insert (IntListMap.empty, initSet, 0)
    in
      if maxStates < 1 then NONE
      else bfs (Queue.enqueue (Queue.empty, (0, initSet)), initSm, [isAccSet initSet], [], 1)
    end

  fun verifyMultEqual (bdg : budget, m1 : mult_dfa, m2 : mult_dfa) : bool =
    let
      val maxStates = #maxFsaStates bdg
      val t1 = #trans m1
      val a1 = #accept m1
      val t2 = #trans m2
      val a2 = #accept m2

      fun bfs (q, seen, cnt) =
        case Queue.dequeue q of
          NONE => true
        | SOME ((s1, s2), qRest) =>
            let
              val acc1 = s1 >= 0 andalso Vector.sub (a1, s1)
              val acc2 = s2 >= 0 andalso Vector.sub (a2, s2)
            in
              if acc1 <> acc2 then false
              else
                let
                  val e1 = if s1 < 0 then IntMap.empty else Vector.sub (t1, s1)
                  val e2 = if s2 < 0 then IntMap.empty else Vector.sub (t2, s2)
                  val keys =
                    IntMap.foldli (fn (k, _, s) => IntSet.add (s, k))
                      (IntMap.foldli (fn (k, _, s) => IntSet.add (s, k)) IntSet.empty e2)
                      e1
                  val res =
                    IntSet.foldl
                      (fn (k, accOpt) =>
                        case accOpt of
                          NONE => NONE
                        | SOME (qa, sn, ct) =>
                            let
                              val n1 = case IntMap.find (e1, k) of SOME v => v | NONE => ~1
                              val n2 = case IntMap.find (e2, k) of SOME v => v | NONE => ~1
                              val pair = (n1, n2)
                            in
                              case IntPairMap.find (sn, pair) of
                                SOME () => SOME (qa, sn, ct)
                              | NONE =>
                                  if ct + 1 > maxStates then NONE
                                  else SOME (Queue.enqueue (qa, pair),
                                             IntPairMap.insert (sn, pair, ()), ct + 1)
                            end)
                      (SOME (qRest, seen, cnt)) keys
                in
                  case res of
                    NONE => false
                  | SOME (qN, snN, ctN) => bfs (qN, snN, ctN)
                end
            end

      val init = (#startState m1, #startState m2)
      val initSeen = IntPairMap.insert (IntPairMap.empty, init, ())
    in
      bfs (Queue.enqueue (Queue.empty, init), initSeen, 1)
    end

  fun verifyWordMultiplierRelator (bdg : budget, eqM : mult_dfa, genM : mult_dfa vector, r : word) : bool =
    let
      fun buildWordMult (w : word) : mult_dfa option =
        let
          val len = Vector.length w
          fun go (i, cur) =
            if i >= len then SOME cur
            else
              let
                val mStep = Vector.sub (genM, symToCol (Vector.sub (w, i)))
              in
                case composeMultipliers (bdg, cur, mStep) of
                  NONE => NONE
                | SOME nextM => go (i + 1, nextM)
              end
        in
          if len = 0 then SOME eqM
          else go (1, Vector.sub (genM, symToCol (Vector.sub (w, 0))))
        end
      val len = Vector.length r
      val half = len div 2
      val leftW = sliceWord (r, 0, half)
      val rightInvW = invertWord (sliceWord (r, half, len - half))
    in
      case (buildWordMult leftW, buildWordMult rightInvW) of
        (SOME mL, SOME mR) => verifyMultEqual (bdg, mL, mR)
      | _ => false
    end

  fun verifyAllAxioms
      (bdg : budget, wa : dfa, eqM : mult_dfa, genM : mult_dfa vector,
       rws : RWS.t, relators : word list) : bool =
    let
      val alpha = 2 * #numGens wa
      fun checkGen c =
        if c >= alpha then true
        else
          let
            val mx = Vector.sub (genM, c)
            val invC = if c mod 2 = 0 then c + 1 else c - 1
            val mxInv = Vector.sub (genM, invC)
          in
            verifyTape1Total (bdg, wa, mx)
            andalso verifyFunctional (bdg, mx)
            andalso verifyTransposeEqual (bdg, mx, mxInv)
            andalso checkGen (c + 1)
          end
      val basicOk = verifyEqMultiplier (bdg, wa, eqM) andalso checkGen 0
    in
      if not basicOk then false
      else if RWS.isConfluent rws andalso RWS.verifyConfluent bdg rws
              andalso List.all (fn r => Vector.length (RWS.reduce (rws, r)) = 0) relators then
        true
      else
        List.all (fn r => verifyWordMultiplierRelator (bdg, eqM, genM, r)) relators
    end

  (* ---- Public automatic structure builders ---- *)

  fun buildAutomaticCore (bdg : budget, initRws : RWS.t, relators : word list) : (t, int) E.decision =
    let
      val n = RWS.numGenerators initRws
      val rwsSL =
        case RWS.orderingKind initRws of
          RWS.ShortLex => initRws
        | _ => RWS.fromRules (n, RWS.ShortLex, RWS.rules initRws)
      val curRws =
        if RWS.isConfluent rwsSL then rwsSL
        else
          case RWS.knuthBendix bdg rwsSL of
            E.Decided conf => conf
          | E.Undetermined {partial, ...} => #system partial
      val relsToCheck =
        if List.null relators then
          List.map (fn {lhs, rhs} => concatWords (lhs, invertWord rhs)) (RWS.rules curRws)
        else relators
    in
      case buildWordDiff (bdg, curRws, relators) of
        NONE =>
          E.Undetermined
            {reason = "word-difference automaton exceeded maxFsaStates budget",
             partial = #maxFsaStates bdg}
      | SOME wd =>
          let
            val waOpt =
              if RWS.isConfluent curRws then buildWordAcceptorFromConfluent (bdg, curRws)
              else buildWordAcceptorFromWD (bdg, wd)
          in
            case waOpt of
              NONE =>
                E.Undetermined
                  {reason = "word-acceptor DFA exceeded maxFsaStates budget",
                   partial = #maxFsaStates bdg}
            | SOME wa =>
                (case buildMultipliers (bdg, wa, wd, curRws) of
                   NONE =>
                     E.Undetermined
                       {reason = "multiplier automaton construction exceeded maxFsaStates budget",
                        partial = #maxFsaStates bdg}
                 | SOME (eqM, genM) =>
                     if verifyAllAxioms (bdg, wa, eqM, genM, curRws, relsToCheck) then
                       E.Decided {
                         numGens = n,
                         wordAcceptor = wa,
                         wordDiff = wd,
                         eqMultiplier = eqM,
                         genMultipliers = genM,
                         rws = curRws
                       }
                     else
                       E.Undetermined
                         {reason = "Holt-Epstein shortlex automatic axioms failed or exceeded FSA budget",
                          partial = dfaNumStates wa})
          end
    end

  fun automaticStructure (bdg : budget) (g : fp_group) : (t, int) E.decision =
    let
      val rws = RWS.fromFpGroup (g, RWS.ShortLex)
      val rels = List.map FG.toRaw (FPG.relators g)
    in
      buildAutomaticCore (bdg, rws, rels)
    end

  fun fromRwsGroup (bdg : budget) (rws : rws_group) : (t, int) E.decision =
    buildAutomaticCore (bdg, rws, [])

  (* ---- Word problem and inspection ---- *)

  fun wordAcceptor (ag : t) : dfa = #wordAcceptor ag

  (* Step one letter x via deterministic multiplier M_x: find unique v in L(W) with (u, v) in L(M_x). *)
  fun applyMultiplier (m : mult_dfa, u : word) : word =
    let
      val padAlpha = 2 * #numGens m + 1
      val mTrans = #trans m
      val mAcc = #accept m
      val lu = Vector.length u

      (* DFS over tape-1 positions 0..lu (at pos = lu, allow optional single pad step a = 0). *)
      fun search (pos : int, st : int, revOut : int list) : word option =
        if pos = lu then
          if Vector.sub (mAcc, st) then
            SOME (Vector.fromList (List.rev revOut))
          else
            let
              val edges = Vector.sub (mTrans, st)
              fun tryPadB b =
                if b >= padAlpha then NONE
                else
                  case IntMap.find (edges, pairKey (padAlpha, 0, b)) of
                    SOME nxt =>
                      if Vector.sub (mAcc, nxt) then
                        SOME (Vector.fromList (List.rev (padToSym b :: revOut)))
                      else tryPadB (b + 1)
                  | NONE => tryPadB (b + 1)
            in
              tryPadB 1
            end
        else
          let
            val aPad = symToCol (Vector.sub (u, pos)) + 1
            val edges = Vector.sub (mTrans, st)
            fun tryB b =
              if b >= padAlpha then NONE
              else
                case IntMap.find (edges, pairKey (padAlpha, aPad, b)) of
                  NONE => tryB (b + 1)
                | SOME nxt =>
                    let
                      val out' = if b = 0 then revOut else padToSym b :: revOut
                    in
                      case search (pos + 1, nxt, out') of
                        SOME res => SOME res
                      | NONE => tryB (b + 1)
                    end
          in
            tryB 0
          end
    in
      case search (0, #startState m, []) of
        SOME v => v
      | NONE =>
          E.raiseError
            (E.Domain, "AutoHypGroup.reduce",
             "multiplier automaton failed to find normal-form image")
    end

  fun reduce (ag : t, w : word) : word =
    let
      val () = checkWord ("AutoHypGroup.reduce", #numGens ag, w)
    in
      if RWS.isConfluent (#rws ag) then
        RWS.reduce (#rws ag, w)
      else
        let
          val genM = #genMultipliers ag
          val len = Vector.length w
          fun go (i, cur) =
            if i >= len then cur
            else
              let
                val col = symToCol (Vector.sub (w, i))
                val nxt = applyMultiplier (Vector.sub (genM, col), cur)
              in
                go (i + 1, nxt)
              end
        in
          go (0, emptyWord)
        end
    end

  fun equalWord (ag : t, u : word, v : word) : bool =
    let
      val () = checkWord ("AutoHypGroup.equalWord", #numGens ag, u)
      val () = checkWord ("AutoHypGroup.equalWord", #numGens ag, v)
    in
      reduce (ag, u) = reduce (ag, v)
    end

  fun orderOpt (ag : t) : IntInf.int option =
    dfaLanguageSize (#wordAcceptor ag)

  (* ---- Exact rational growth series via transfer matrix ---- *)

  fun growthCoeffsFromDfa (d : dfa, maxLen : int) : IntInf.int vector =
    let
      val m = #numStates d
      val alpha = 2 * #numGens d
      val trans = #trans d
      val acc = #accept d
    in
      if m <= 0 then Vector.tabulate (maxLen + 1, fn _ => zeroI)
      else
        let
          val initV = Vector.tabulate (m, fn i => if Vector.sub (acc, i) then oneI else zeroI)
          fun stepV (v : IntInf.int vector) : IntInf.int vector =
            Vector.tabulate (m, fn i =>
              let
                val row = Vector.sub (trans, i)
                fun sum (c, s) =
                  if c >= alpha then s
                  else
                    let val j = Vector.sub (row, c)
                    in
                      if j < 0 then sum (c + 1, s)
                      else sum (c + 1, IntInf.+ (s, Vector.sub (v, j)))
                    end
              in
                sum (0, zeroI)
              end)
          fun go (k, v, revAcc) =
            if k > maxLen then Vector.fromList (List.rev revAcc)
            else go (k + 1, stepV v, Vector.sub (v, 0) :: revAcc)
        in
          go (0, initV, [])
        end
    end

  fun growthCoeffs (ag : t, maxLen : int) : IntInf.int vector =
    if maxLen < 0 then
      E.raiseError
        (E.Domain, "AutoHypGroup.growthCoeffs",
         "maxLen must be >= 0, got " ^ Int.toString maxLen)
    else
      growthCoeffsFromDfa (#wordAcceptor ag, maxLen)

  fun growthSeries (ag : t) : growth_series =
    let
      val d = #wordAcceptor ag
      val m = #numStates d
      val alpha = 2 * #numGens d
      val trans = #trans d
    in
      if m <= 0 then
        {num = Vector.fromList [], den = Vector.fromList [oneI]}
      else
        let
          (* Adjacency matrix A (m x m) where A[i][j] = #{c : trans[i][c] = j}. *)
          val adjRows =
            Vector.tabulate (m, fn i =>
              let
                val counts = Array.array (m, zeroI)
                val row = Vector.sub (trans, i)
                fun fill c =
                  if c >= alpha then ()
                  else
                    let val j = Vector.sub (row, c)
                    in
                      if j >= 0 then Array.update (counts, j, IntInf.+ (Array.sub (counts, j), oneI))
                      else ();
                      fill (c + 1)
                    end
                val () = fill 0
              in
                Vector.tabulate (m, fn j => Array.sub (counts, j))
              end)
          val aMat = IM.fromRows adjRows
          (* charPoly(A) = det(t*I - A) = sum_{j=0}^m c_j t^j;
             det(I - x*A) = x^m * charPoly(1/x) = sum_{k=0}^m c_{m-k} x^k. *)
          val cp = IM.charPoly aMat
          val qCoeffs = Vector.tabulate (m + 1, fn k => IP.coeff (cp, m - k))
          val qPoly = IP.fromCoeffs qCoeffs
          (* First m growth coefficients g_0, ..., g_{m-1} determine P(x) = Q(x)*G(x) mod x^m exactly. *)
          val gVec = growthCoeffsFromDfa (d, m - 1)
          val pCoeffs =
            Vector.tabulate (m, fn k =>
              let
                fun conv (j, acc) =
                  if j > k then acc
                  else
                    let
                      val qj = Vector.sub (qCoeffs, j)
                      val gj = Vector.sub (gVec, k - j)
                    in
                      conv (j + 1, IntInf.+ (acc, IntInf.* (qj, gj)))
                    end
              in
                conv (0, zeroI)
              end)
          val pPoly = IP.fromCoeffs pCoeffs
        in
          if IP.isZero pPoly then
            {num = Vector.fromList [], den = Vector.fromList [oneI]}
          else
            let
              val gPoly = IP.gcd (pPoly, qPoly)
              val pRed =
                case IP.exactDiv (pPoly, gPoly) of
                  SOME p => p | NONE => pPoly
              val qRed =
                case IP.exactDiv (qPoly, gPoly) of
                  SOME q => q | NONE => qPoly
              val (pNorm, qNorm) =
                if IntInf.< (IP.coeff (qRed, 0), zeroI) then
                  (IP.neg pRed, IP.neg qRed)
                else
                  (pRed, qRed)
            in
              {num = IP.toCoeffs pNorm, den = IP.toCoeffs qNorm}
            end
        end
    end

  fun growthRatFunc (ag : t) : Q.t RF.rfrac =
    let
      val {num, den} = growthSeries ag
      val numQ = PC.normalize (#ring RC.ratFieldCtx) (Vector.map Q.fromIntInf num)
      val denQ = PC.normalize (#ring RC.ratFieldCtx) (Vector.map Q.fromIntInf den)
    in
      RF.make RC.ratFieldCtx (numQ, denQ)
    end

  fun enumerateWords (bdg : budget) (ag : t, maxLen : int) : word list =
    if maxLen < 0 then
      E.raiseError
        (E.Domain, "AutoHypGroup.enumerateWords",
         "maxLen must be >= 0, got " ^ Int.toString maxLen)
    else
      let
        val maxCount = #maxCosets bdg
        val d = #wordAcceptor ag
        val alpha = 2 * #numGens d
        val trans = #trans d
        val acc = #accept d

        fun expandLevel (level : (int * int list) list, count : int)
            : (int * int list) list * word list * int =
          let
            fun goItems ([], nxtRev, wordsRev, cnt) =
                  (List.rev nxtRev, List.rev wordsRev, cnt)
              | goItems ((st, revW) :: rest, nxtRev, wordsRev, cnt) =
                  let
                    val row = Vector.sub (trans, st)
                    fun tryCol (c, nr, wr, ct) =
                      if c >= alpha then goItems (rest, nr, wr, ct)
                      else
                        let val nxt = Vector.sub (row, c)
                        in
                          if nxt < 0 then tryCol (c + 1, nr, wr, ct)
                          else
                            let
                              val sym = colToSym c
                              val rw' = sym :: revW
                            in
                              if Vector.sub (acc, nxt) then
                                let
                                  val ct' = ct + 1
                                  val () =
                                    if ct' > maxCount then
                                      E.raiseError
                                        (E.Budget, "AutoHypGroup.enumerateWords",
                                         "enumerated words exceed maxCosets budget ("
                                         ^ Int.toString maxCount ^ ")")
                                    else ()
                                in
                                  tryCol (c + 1, (nxt, rw') :: nr,
                                          Vector.fromList (List.rev rw') :: wr, ct')
                                end
                              else
                                tryCol (c + 1, (nxt, rw') :: nr, wr, ct)
                            end
                        end
                  in
                    tryCol (0, nxtRev, wordsRev, cnt)
                  end
          in
            goItems (level, [], [], count)
          end

        val (initWords, initCnt) =
          if #numStates d > 0 andalso Vector.sub (acc, 0) then
            if maxCount < 1 then
              E.raiseError
                (E.Budget, "AutoHypGroup.enumerateWords",
                 "word count exceeds maxCosets budget (" ^ Int.toString maxCount ^ ")")
            else ([emptyWord], 1)
          else ([], 0)

        fun bfs (len, level, cnt, accLevels) =
          if len >= maxLen orelse List.null level then
            List.concat (List.rev accLevels)
          else
            let
              val (nxtLevel, nxtWords, cnt') = expandLevel (level, cnt)
            in
              bfs (len + 1, nxtLevel, cnt', nxtWords :: accLevels)
            end
      in
        if #numStates d <= 0 then []
        else bfs (0, [(0, [])], initCnt, [initWords])
      end

  (* ---- Small cancellation C'(1/6), Dehn's algorithm, and Gromov hyperbolicity ---- *)

  fun lcpLen (u : word, v : word) : int =
    let
      val m = Int.min (Vector.length u, Vector.length v)
      fun go i =
        if i >= m then m
        else if Vector.sub (u, i) = Vector.sub (v, i) then go (i + 1)
        else i
    in
      go 0
    end

  fun testSmallCancellation (g : fp_group) : small_cancel_cert =
    let
      val rels = FPG.relators g
      (* Build symmetrized closure R*: all distinct cyclic shifts of cyclically reduced r and r^-1. *)
      val symClosure =
        let
          fun addCyclic (w : word, acc : word list) : word list =
            let
              val cr = cyclicReduce w
              val len = Vector.length cr
              val icr = invertWord cr
              fun shifts (src, i, a) =
                if i >= len then a
                else shifts (src, i + 1, rotateWord (src, i) :: a)
            in
              if len = 0 then acc
              else shifts (icr, 0, shifts (cr, 0, acc))
            end
          val raw = List.foldl (fn (r, acc) => addCyclic (FG.toRaw r, acc)) [] rels
        in
          Vector.fromList (ListSort.sortUnique cmpWordShortLex raw)
        end

      val numSym = Vector.length symClosure
      val maxRatio =
        let
          fun outer (i, best) =
            if i >= numSym then best
            else
              let
                val ui = Vector.sub (symClosure, i)
                val li = Vector.length ui
                fun inner (j, b) =
                  if j >= numSym then b
                  else
                    let
                      val vj = Vector.sub (symClosure, j)
                      val lj = Vector.length vj
                      val p = lcpLen (ui, vj)
                    in
                      if p = 0 then inner (j + 1, b)
                      else
                        let
                          val minL = Int.min (li, lj)
                          val ratio = Q.make (IntInf.fromInt p, IntInf.fromInt minL)
                        in
                          inner (j + 1, Q.max (b, ratio))
                        end
                    end
              in
                outer (i + 1, inner (i + 1, best))
              end
        in
          outer (0, Q.zero)
        end

      val oneSixth = Q.make (oneI, IntInf.fromInt 6)
      val isCPrime = Q.< (maxRatio, oneSixth)

      fun cmpRulePair ((u1, v1), (u2, v2)) =
        case cmpWordShortLex (u1, u2) of
          EQUAL => cmpWordShortLex (v1, v2)
        | ord => ord

      val dehnRules =
        let
          fun collect (i, acc) =
            if i >= numSym then acc
            else
              let
                val r = Vector.sub (symClosure, i)
                val len = Vector.length r
                val cut = (len div 2) + 1
                val lhs = sliceWord (r, 0, cut)
                val rhs = invertWord (sliceWord (r, cut, len - cut))
              in
                collect (i + 1, (lhs, rhs) :: acc)
              end
        in
          ListSort.sortUnique cmpRulePair (collect (0, []))
        end
    in
      {
        pieceBound = maxRatio,
        isCPrimeOneSixth = isCPrime,
        dehnRules = dehnRules
      }
    end

  fun findSubword (haystack : word, needle : word) : int option =
    let
      val lh = Vector.length haystack
      val ln = Vector.length needle
    in
      if ln = 0 orelse ln > lh then NONE
      else
        let
          val limit = lh - ln
          fun matchAt (pos, k) =
            if k >= ln then true
            else Vector.sub (haystack, pos + k) = Vector.sub (needle, k) andalso matchAt (pos, k + 1)
          fun scan pos =
            if pos > limit then NONE
            else if matchAt (pos, 0) then SOME pos
            else scan (pos + 1)
        in
          scan 0
        end
    end

  fun dehnReduce (cert : small_cancel_cert, w : word) : word =
    let
      val rules = #dehnRules cert
      fun replaceAt (src : word, pos : int, delLen : int, repl : word) : word =
        let
          val ls = Vector.length src
          val lr = Vector.length repl
          val newLen = ls - delLen + lr
        in
          Vector.tabulate (newLen, fn i =>
            if i < pos then Vector.sub (src, i)
            else if i < pos + lr then Vector.sub (repl, i - pos)
            else Vector.sub (src, i - lr + delLen))
        end
      fun loop (cur : word) : word =
        let
          val fr = freeReduce cur
          fun tryRules [] = fr
            | tryRules ((lhs, rhs) :: rest) =
                case findSubword (fr, lhs) of
                  NONE => tryRules rest
                | SOME pos => loop (replaceAt (fr, pos, Vector.length lhs, rhs))
        in
          tryRules rules
        end
    in
      loop w
    end

  (* Prove a Z^2 obstruction: find two generators whose commutator is trivial in G and whose images
     in the torsion-free abelianization Z^r are Z-linearly independent (rank 2). *)
  fun hasZ2Obstruction (bdg : budget, g : fp_group) : bool =
    let
      val n = FPG.numGenerators g
      val rels = FPG.relators g
      val rows =
        Vector.fromList
          (List.map
            (fn r => Vector.tabulate (n, fn j => FG.exponentSum (r, j + 1)))
            rels)
      val {group = ab, project, ...} = AG.fromRelations (n, rows)
      val freeR = AG.freeRank ab
    in
      if freeR < 2 then false
      else
        let
          (* Map each generator i (0..n-1) to its Z^freeR free-part image vector. *)
          val genFree =
            Vector.tabulate (n, fn i =>
              let
                val e = Vector.tabulate (n, fn j => if i = j then oneI else zeroI)
                val coords = AG.toCoords (project e)
              in
                Vector.tabulate (freeR, fn k => Vector.sub (coords, k))
              end)
          fun linearlyIndep (v1 : IntInf.int vector, v2 : IntInf.int vector) : bool =
            let
              fun scan (a, b) =
                if a >= freeR then false
                else if b >= freeR then scan (a + 1, a + 2)
                else
                  let
                    val det2 =
                      IntInf.- (IntInf.* (Vector.sub (v1, a), Vector.sub (v2, b)),
                                IntInf.* (Vector.sub (v1, b), Vector.sub (v2, a)))
                  in
                    det2 <> zeroI orelse scan (a, b + 1)
                  end
            in
              scan (0, 1)
            end

          (* Bounded RWS to prove [g_i, g_j] = 1 in G (sound even when partial!) *)
          val smallBdg : budget = {
            math = #math bdg,
            maxCosets = Int.min (#maxCosets bdg, 1024),
            maxBacktrackNodes = #maxBacktrackNodes bdg,
            maxRewriteRules = Int.min (#maxRewriteRules bdg, 128),
            maxFsaStates = #maxFsaStates bdg,
            maxSubgroups = #maxSubgroups bdg,
            maxCompTreeDepth = #maxCompTreeDepth bdg
          }
          val rws =
            case RWS.knuthBendix smallBdg (RWS.fromFpGroup (g, RWS.ShortLex)) of
              E.Decided c => c
            | E.Undetermined {partial, ...} => #system partial

          fun provesCommute (i : int, j : int) : bool =
            let
              val a = i + 1
              val b = j + 1
              val w1 = Vector.fromList [a, b]
              val w2 = Vector.fromList [b, a]
              val comm = Vector.fromList [~a, ~b, a, b]
            in
              RWS.equalWord (rws, w1, w2) orelse Vector.length (RWS.reduce (rws, comm)) = 0
            end

          fun checkPairs (i, j) =
            if i >= n then false
            else if j >= n then checkPairs (i + 1, i + 2)
            else if linearlyIndep (Vector.sub (genFree, i), Vector.sub (genFree, j))
                    andalso provesCommute (i, j) then true
            else checkPairs (i, j + 1)
        in
          checkPairs (0, 1)
        end
    end

  fun isHyperbolic (bdg : budget) (g : fp_group) : (bool, small_cancel_cert) E.decision =
    let
      val cert = testSmallCancellation g
    in
      if #isCPrimeOneSixth cert then E.Decided true
      else
        let
          val simpG = #group (FPG.simplify bdg g)
          val simpCert = testSmallCancellation simpG
        in
          if #isCPrimeOneSixth simpCert then E.Decided true
          else
            let
              val finBdg : budget = {
                math = #math bdg,
                maxCosets = Int.min (#maxCosets bdg, 2048),
                maxBacktrackNodes = #maxBacktrackNodes bdg,
                maxRewriteRules = #maxRewriteRules bdg,
                maxFsaStates = #maxFsaStates bdg,
                maxSubgroups = #maxSubgroups bdg,
                maxCompTreeDepth = #maxCompTreeDepth bdg
              }
            in
              case FPG.order finBdg simpG of
                E.Decided _ => E.Decided true
              | E.Undetermined _ =>
                  if hasZ2Obstruction (bdg, g) orelse hasZ2Obstruction (bdg, simpG) then
                    E.Decided false
                  else
                    E.Undetermined
                      {reason = "neither C'(1/6)/finite hyperbolicity nor Z^2 obstruction certified",
                       partial = cert}
            end
        end
    end
end
