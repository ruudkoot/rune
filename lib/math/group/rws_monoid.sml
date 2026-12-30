(* Dedicated KBMAG-style free-monoid string rewriting systems (Magma V2.30
   Chapter `H87`) with ShortLex, WtLex, WreathProd, and Recursive orderings,
   Aho-Corasick trie reduction, bounded interreduced Knuth-Bendix completion,
   exact confluence verification, and automaton-based order/enumeration.

   Implements: RWS_MONOID *)
structure RwsMonoid :> RWS_MONOID =
struct
  structure E = MathError

  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  type word = int vector

  datatype ordering =
      ShortLex
    | WtLex of int vector
    | WreathProd of int vector
    | Recursive

  type rule = {
    lhs : word,
    rhs : word
  }

  type automaton = {
    go : int IntMap.map vector,
    fail : int vector,
    out : (word * word) option vector
  }

  type t = {
    numGens : int,
    ord : ordering,
    rules : rule list,
    confluent : bool,
    auto : automaton
  }

  type partial_rws = {
    system : t,
    processedPairs : int
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val identity : word = Vector.fromList []

  (* ---- Validation and word utilities ---- *)

  fun checkWord (oper : string, numGens : int, w : word) : unit =
    let
      val len = Vector.length w
      fun go i =
        if i >= len then ()
        else
          let val x = Vector.sub (w, i)
          in
            if x < 1 orelse x > numGens then
              E.raiseError
                (E.Domain, oper,
                 "generator symbol " ^ Int.toString x
                 ^ " outside range 1.." ^ Int.toString numGens)
            else go (i + 1)
          end
    in
      go 0
    end

  fun checkOrdering (oper : string, numGens : int, ord : ordering) : unit =
    case ord of
      ShortLex => ()
    | Recursive => ()
    | WtLex ws =>
        let
          val () =
            if Vector.length ws <> numGens then
              E.raiseError
                (E.Domain, oper,
                 "WtLex weights length " ^ Int.toString (Vector.length ws)
                 ^ " does not match generator count " ^ Int.toString numGens)
            else ()
          fun go i =
            if i >= numGens then ()
            else if Vector.sub (ws, i) < 1 then
              E.raiseError
                (E.Domain, oper,
                 "WtLex weight at index " ^ Int.toString i ^ " must be >= 1")
            else go (i + 1)
        in
          go 0
        end
    | WreathProd lv =>
        let
          val () =
            if Vector.length lv <> numGens then
              E.raiseError
                (E.Domain, oper,
                 "WreathProd levels length " ^ Int.toString (Vector.length lv)
                 ^ " does not match generator count " ^ Int.toString numGens)
            else ()
          fun go i =
            if i >= numGens then ()
            else if Vector.sub (lv, i) < 0 then
              E.raiseError
                (E.Domain, oper,
                 "WreathProd level at index " ^ Int.toString i ^ " must be >= 0")
            else go (i + 1)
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

  fun sliceWord (w : word, start : int, len : int) : word =
    Vector.tabulate (len, fn i => Vector.sub (w, start + i))

  fun equalSubstr (a : word, offA : int, b : word, offB : int, len : int) : bool =
    let
      fun go i =
        if i >= len then true
        else Vector.sub (a, offA + i) = Vector.sub (b, offB + i) andalso go (i + 1)
    in
      go 0
    end

  fun containsSubstr (haystack : word, needle : word) : bool =
    let
      val lh = Vector.length haystack
      val ln = Vector.length needle
    in
      if ln = 0 then true
      else if ln > lh then false
      else
        let
          val limit = lh - ln
          fun go pos =
            if pos > limit then false
            else if equalSubstr (haystack, pos, needle, 0, ln) then true
            else go (pos + 1)
        in
          go 0
        end
    end

  (* ---- Admissible reduction orderings ---- *)

  fun cmpShortLex (u : word, v : word) : order =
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
                case Int.compare (Vector.sub (u, i), Vector.sub (v, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun cmpShortLexList (xs : int list, ys : int list) : order =
    case Int.compare (List.length xs, List.length ys) of
      EQUAL =>
        let
          fun go ([], []) = EQUAL
            | go (a :: ra, b :: rb) =
                (case Int.compare (a, b) of
                   EQUAL => go (ra, rb)
                 | ord => ord)
            | go _ = EQUAL
        in
          go (xs, ys)
        end
    | ord => ord

  fun cmpWtLex (ws : int vector) (u : word, v : word) : order =
    let
      fun weight w =
        Vector.foldl
          (fn (x, acc) => IntInf.+ (acc, IntInf.fromInt (Vector.sub (ws, x - 1))))
          zeroI w
    in
      case IntInf.compare (weight u, weight v) of
        EQUAL =>
          let
            val lu = Vector.length u
            val lv = Vector.length v
            val m = if lu < lv then lu else lv
            fun go i =
              if i >= m then Int.compare (lu, lv)
              else
                case Int.compare (Vector.sub (u, i), Vector.sub (v, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  (* Left-to-right Sims recursive path ordering: O(|u| + |v|), well-founded and translation-invariant. *)
  fun cmpRecursive (u : word, v : word) : order =
    let
      val lu = Vector.length u
      val lv = Vector.length v
      fun go (i, j) =
        if i = lu andalso j = lv then EQUAL
        else if i = lu then LESS
        else if j = lv then GREATER
        else
          let
            val a = Vector.sub (u, i)
            val b = Vector.sub (v, j)
          in
            if a = b then go (i + 1, j + 1)
            else if a > b then
              case go (i, j + 1) of
                GREATER => GREATER
              | _ => LESS
            else
              case go (i + 1, j) of
                LESS => LESS
              | _ => GREATER
          end
    in
      go (0, 0)
    end

  (* Sims / KBMAG wreath-product ordering with right-to-left lower-level block comparison. *)
  fun cmpWreathProd (lv : int vector) (u : word, v : word) : order =
    let
      fun cmpLists (xs : int list, ys : int list) : order =
        let
          fun maxLevel ws =
            List.foldl (fn (x, m) => Int.max (m, Vector.sub (lv, x - 1))) ~1 ws
          val maxL = Int.max (maxLevel xs, maxLevel ys)
        in
          if maxL < 0 then EQUAL
          else
            let
              fun splitAtLevel ([], curBlock, topsRev, blocksRev) =
                    (List.rev topsRev, List.rev (List.rev curBlock :: blocksRev))
                | splitAtLevel (a :: rest, curBlock, topsRev, blocksRev) =
                    if Vector.sub (lv, a - 1) = maxL then
                      splitAtLevel (rest, [], a :: topsRev, List.rev curBlock :: blocksRev)
                    else
                      splitAtLevel (rest, a :: curBlock, topsRev, blocksRev)
              val (topX, blocksX) = splitAtLevel (xs, [], [], [])
              val (topY, blocksY) = splitAtLevel (ys, [], [], [])
            in
              case cmpShortLexList (topX, topY) of
                EQUAL =>
                  let
                    fun cmpBlocks ([], []) = EQUAL
                      | cmpBlocks (bx :: rbx, by :: rby) =
                          (case cmpLists (bx, by) of
                             EQUAL => cmpBlocks (rbx, rby)
                           | ord => ord)
                      | cmpBlocks _ = EQUAL
                  in
                    cmpBlocks (List.rev blocksX, List.rev blocksY)
                  end
              | ord => ord
            end
        end
    in
      cmpLists (Vector.foldr (op ::) [] u, Vector.foldr (op ::) [] v)
    end

  fun compareWords (ord : ordering) (u : word, v : word) : order =
    case ord of
      ShortLex => cmpShortLex (u, v)
    | WtLex ws => cmpWtLex ws (u, v)
    | WreathProd lv => cmpWreathProd lv (u, v)
    | Recursive => cmpRecursive (u, v)

  fun compareRule (r1 : rule, r2 : rule) : order =
    case cmpShortLex (#lhs r1, #lhs r2) of
      EQUAL => cmpShortLex (#rhs r1, #rhs r2)
    | ord => ord

  (* ---- Immutable Aho-Corasick prefix trie automaton for O(1)/char reduction ---- *)

  fun buildAutomaton (rules : rule list) : automaton =
    let
      (* First count upper bound on trie nodes = 1 + sum |lhs| *)
      val maxNodes =
        1 + List.foldl (fn (r, acc) => acc + Vector.length (#lhs r)) 0 rules
      val goArr : int IntMap.map array = Array.array (maxNodes, IntMap.empty)
      val outArr : (word * word) option array = Array.array (maxNodes, NONE)

      fun insertRule ({lhs, rhs} : rule, nextNode : int) : int =
        let
          val len = Vector.length lhs
          fun walk (i, cur, nn) =
            if i >= len then
              let
                val () =
                  case Array.sub (outArr, cur) of
                    NONE => Array.update (outArr, cur, SOME (lhs, rhs))
                  | SOME _ => ()
              in
                nn
              end
            else
              let
                val sym = Vector.sub (lhs, i)
                val edges = Array.sub (goArr, cur)
              in
                case IntMap.find (edges, sym) of
                  SOME nxt => walk (i + 1, nxt, nn)
                | NONE =>
                    let
                      val nxt = nn
                      val () = Array.update (goArr, cur, IntMap.insert (edges, sym, nxt))
                    in
                      walk (i + 1, nxt, nn + 1)
                    end
              end
        in
          if len = 0 then nextNode else walk (0, 0, nextNode)
        end

      val numNodes = List.foldl insertRule 1 rules
      val failArr = Array.array (numNodes, 0)

      (* BFS to compute Aho-Corasick failure links and propagate output matches *)
      val initQ =
        IntMap.foldl
          (fn (v, q) => (Array.update (failArr, v, 0); Queue.enqueue (q, v)))
          Queue.empty
          (Array.sub (goArr, 0))

      fun buildFail q =
        case Queue.dequeue q of
          NONE => ()
        | SOME (u, q1) =>
            let
              val q2 =
                IntMap.foldli
                  (fn (sym, v, qa) =>
                    let
                      fun findFail f =
                        case IntMap.find (Array.sub (goArr, f), sym) of
                          SOME target => target
                        | NONE => if f = 0 then 0 else findFail (Array.sub (failArr, f))
                      val fv = findFail (Array.sub (failArr, u))
                      val () = Array.update (failArr, v, fv)
                      val () =
                        case (Array.sub (outArr, v), Array.sub (outArr, fv)) of
                          (NONE, SOME r) => Array.update (outArr, v, SOME r)
                        | _ => ()
                    in
                      Queue.enqueue (qa, v)
                    end)
                  q1
                  (Array.sub (goArr, u))
            in
              buildFail q2
            end

      val () = buildFail initQ
    in
      {
        go = Vector.tabulate (numNodes, fn i => Array.sub (goArr, i)),
        fail = Vector.tabulate (numNodes, fn i => Array.sub (failArr, i)),
        out = Vector.tabulate (numNodes, fn i => Array.sub (outArr, i))
      }
    end

  fun stepAuto (auto : automaton, state : int, sym : int) : int =
    let
      val goVec = #go auto
      val failVec = #fail auto
      fun follow s =
        case IntMap.find (Vector.sub (goVec, s), sym) of
          SOME nxt => nxt
        | NONE => if s = 0 then 0 else follow (Vector.sub (failVec, s))
    in
      follow state
    end

  fun reduceWithAuto (auto : automaton, w : word) : word =
    let
      val outVec = #out auto
      fun dropN (0, xs) = xs
        | dropN (_, []) = []
        | dropN (k, _ :: rest) = dropN (k - 1, rest)
      fun prependWord (v : word, tail : int list) : int list =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else go (i - 1, Vector.sub (v, i) :: acc)
        in
          go (Vector.length v - 1, tail)
        end
      fun loop ([], stk) =
            Vector.fromList (List.rev (List.map #1 stk))
        | loop (sym :: rest, stk) =
            let
              val curState =
                case stk of
                  [] => 0
                | (_, st) :: _ => st
              val nxtState = stepAuto (auto, curState, sym)
            in
              case Vector.sub (outVec, nxtState) of
                NONE => loop (rest, (sym, nxtState) :: stk)
              | SOME (lhs, rhs) =>
                  let
                    val stk' = dropN (Vector.length lhs - 1, stk)
                    val rest' = prependWord (rhs, rest)
                  in
                    loop (rest', stk')
                  end
            end
    in
      loop (Vector.foldr (op ::) [] w, [])
    end

  (* ---- Construction and queries ---- *)

  fun fromRelations (numGens : int, ord : ordering, rels : (word * word) list) : t =
    let
      val () =
        if numGens < 0 then
          E.raiseError
            (E.Domain, "RwsMonoid.fromRelations",
             "number of generators must be >= 0, got " ^ Int.toString numGens)
        else ()
      val () = checkOrdering ("RwsMonoid.fromRelations", numGens, ord)
      val cmp = compareWords ord
      fun orient ((u, v), acc) =
        let
          val () = checkWord ("RwsMonoid.fromRelations", numGens, u)
          val () = checkWord ("RwsMonoid.fromRelations", numGens, v)
        in
          case cmp (u, v) of
            EQUAL => acc
          | GREATER => {lhs = u, rhs = v} :: acc
          | LESS => {lhs = v, rhs = u} :: acc
        end
      val rawRules = ListSort.sortUnique compareRule (List.foldl orient [] rels)
      val auto = buildAutomaton rawRules
    in
      {
        numGens = numGens,
        ord = ord,
        rules = rawRules,
        confluent = List.null rawRules,
        auto = auto
      }
    end

  fun numGenerators (rws : t) : int = #numGens rws

  fun orderingKind (rws : t) : ordering = #ord rws

  fun rules (rws : t) : rule list = #rules rws

  fun numRules (rws : t) : int = List.length (#rules rws)

  fun isConfluent (rws : t) : bool = #confluent rws

  fun reduce (rws : t, w : word) : word =
    (checkWord ("RwsMonoid.reduce", #numGens rws, w);
     reduceWithAuto (#auto rws, w))

  fun mul (rws : t, u : word, v : word) : word =
    (checkWord ("RwsMonoid.mul", #numGens rws, u);
     checkWord ("RwsMonoid.mul", #numGens rws, v);
     reduceWithAuto (#auto rws, concatWords (u, v)))

  fun equalWord (rws : t, u : word, v : word) : bool =
    (checkWord ("RwsMonoid.equalWord", #numGens rws, u);
     checkWord ("RwsMonoid.equalWord", #numGens rws, v);
     reduceWithAuto (#auto rws, u) = reduceWithAuto (#auto rws, v))

  (* ---- Critical-pair overlap generation and independent confluence check ---- *)

  (* All proper suffix-prefix critical pairs between r1 (on left) and r2 (on right). *)
  fun suffixPrefixPairs (r1 : rule, r2 : rule) : (word * word) list =
    let
      val l1 = #lhs r1
      val l2 = #lhs r2
      val n1 = Vector.length l1
      val n2 = Vector.length l2
      val maxK = Int.min (n1, n2) - 1
      fun go (k, acc) =
        if k > maxK then acc
        else if equalSubstr (l1, n1 - k, l2, 0, k) then
          let
            val w1 = concatWords (#rhs r1, sliceWord (l2, k, n2 - k))
            val w2 = concatWords (sliceWord (l1, 0, n1 - k), #rhs r2)
          in
            go (k + 1, (w1, w2) :: acc)
          end
        else
          go (k + 1, acc)
    in
      if maxK < 1 then [] else go (1, [])
    end

  (* All substring inclusion critical pairs where r2.lhs occurs inside r1.lhs. *)
  fun inclusionPairs (sameRule : bool, r1 : rule, r2 : rule) : (word * word) list =
    let
      val l1 = #lhs r1
      val l2 = #lhs r2
      val n1 = Vector.length l1
      val n2 = Vector.length l2
    in
      if n2 = 0 orelse n2 > n1 then []
      else
        let
          val limit = n1 - n2
          fun go (pos, acc) =
            if pos > limit then acc
            else if sameRule andalso pos = 0 andalso n1 = n2 then
              go (pos + 1, acc)
            else if equalSubstr (l1, pos, l2, 0, n2) then
              let
                val pre = sliceWord (l1, 0, pos)
                val suf = sliceWord (l1, pos + n2, n1 - pos - n2)
                val w2 = concatWords (concatWords (pre, #rhs r2), suf)
              in
                go (pos + 1, (#rhs r1, w2) :: acc)
              end
            else
              go (pos + 1, acc)
        in
          go (0, [])
        end
    end

  fun verifyConfluent (bdg : budget) (rws : t) : bool =
    let
      val maxIters = #maxIters (#math bdg)
      val () =
        if maxIters < 0 then
          E.raiseError (E.Budget, "RwsMonoid.verifyConfluent", "negative maxIters budget")
        else ()
      val ruleVec = Vector.fromList (#rules rws)
      val m = Vector.length ruleVec
      val auto = #auto rws

      fun checkPairs ([], checks) = (true, checks)
        | checkPairs ((w1, w2) :: rest, checks) =
            if checks >= maxIters then
              E.raiseError
                (E.Budget, "RwsMonoid.verifyConfluent",
                 "confluence check exceeded maxIters budget (" ^ Int.toString maxIters ^ ")")
            else if reduceWithAuto (auto, w1) = reduceWithAuto (auto, w2) then
              checkPairs (rest, checks + 1)
            else
              (false, checks + 1)

      fun loopPairs (i, j, checks) =
        if i >= m then true
        else if j >= m then loopPairs (i + 1, 0, checks)
        else
          let
            val r1 = Vector.sub (ruleVec, i)
            val r2 = Vector.sub (ruleVec, j)
            val cp1 = suffixPrefixPairs (r1, r2)
            val cp2 = inclusionPairs (i = j, r1, r2)
            val (ok, checks') = checkPairs (cp1 @ cp2, checks)
          in
            ok andalso loopPairs (i, j + 1, checks')
          end
    in
      loopPairs (0, 0, 0)
    end

  (* ---- Bounded interreduced Knuth-Bendix completion ---- *)

  fun cmpPairItem ((cost1, a1, b1), (cost2, a2, b2)) : order =
    case Int.compare (cost1, cost2) of
      EQUAL =>
        (case Int.compare (a1, a2) of
           EQUAL => Int.compare (b1, b2)
         | ord => ord)
    | ord => ord

  fun knuthBendix (bdg : budget) (rws : t) : (t, partial_rws) E.decision =
    if #confluent rws then E.Decided rws
    else
      let
        val maxRules = #maxRewriteRules bdg
        val maxIters = #maxIters (#math bdg)
        val numGens = #numGens rws
        val ord = #ord rws
        val cmp = compareWords ord

        fun buildSystem (conf : bool, active : rule IntMap.map) : t =
          let
            val rs = ListSort.sort compareRule (IntMap.values active)
          in
            {
              numGens = numGens,
              ord = ord,
              rules = rs,
              confluent = conf,
              auto = buildAutomaton rs
            }
          end

        fun ensureAuto (active : rule IntMap.map, autoOpt : automaton option) : automaton =
          case autoOpt of
            SOME a => a
          | NONE => buildAutomaton (IntMap.values active)

        val pairQ : (int * int * int) PriorityQueue.t = PriorityQueue.new cmpPairItem

        fun enqueueOverlapsFor (newId : int, newRule : rule, active : rule IntMap.map) : unit =
          let
            val newLen = Vector.length (#lhs newRule)
            val () = PriorityQueue.push (pairQ, (newLen + newLen, newId, newId))
          in
            IntMap.appi (fn (oldId, oldRule) =>
              if oldId = newId then ()
              else
                let
                  val cost = newLen + Vector.length (#lhs oldRule)
                in
                  PriorityQueue.push (pairQ, (cost, newId, oldId));
                  PriorityQueue.push (pairQ, (cost, oldId, newId))
                end) active
          end

        fun makePartial (active, processed) =
          {
            system = buildSystem (false, active),
            processedPairs = processed
          }

        (* Main completion loop: drain pending equations with full interreduction, then pop next overlap pair. *)
        fun loop
            (active : rule IntMap.map,
             autoOpt : automaton option,
             nextId : int,
             pending : (word * word) list,
             processed : int) : (t, partial_rws) E.decision =
          if processed > maxIters then
            E.Undetermined
              {reason = "Knuth-Bendix exceeded maxIters budget",
               partial = makePartial (active, processed)}
          else
            case pending of
              (u, v) :: pRest =>
                let
                  val auto = ensureAuto (active, autoOpt)
                  val u' = reduceWithAuto (auto, u)
                  val v' = reduceWithAuto (auto, v)
                in
                  if u' = v' then
                    loop (active, SOME auto, nextId, pRest, processed)
                  else
                    let
                      val (lhs, rhs) =
                        case cmp (u', v') of
                          GREATER => (u', v')
                        | _ => (v', u')
                      val newRule = {lhs = lhs, rhs = rhs}
                      (* Interreduce existing active rules against newRule *)
                      val (keptActive, extraPending) =
                        IntMap.foldli
                          (fn (rid, r, (actAcc, pendAcc)) =>
                            if containsSubstr (#lhs r, lhs) then
                              (actAcc, (#lhs r, #rhs r) :: pendAcc)
                            else
                              (IntMap.insert (actAcc, rid, r), pendAcc))
                          (IntMap.empty, pRest)
                          active
                      val activeWithNew = IntMap.insert (keptActive, nextId, newRule)
                    in
                      if IntMap.size activeWithNew > maxRules then
                        E.Undetermined
                          {reason = "Knuth-Bendix exceeded maxRewriteRules budget ("
                                    ^ Int.toString maxRules ^ ")",
                           partial = makePartial (active, processed)}
                      else
                        let
                          val newAuto = buildAutomaton (IntMap.values activeWithNew)
                          (* Reduce all existing RHSes using the updated automaton *)
                          val reducedActive =
                            IntMap.map
                              (fn r => {lhs = #lhs r, rhs = reduceWithAuto (newAuto, #rhs r)})
                              activeWithNew
                          val finalAuto = buildAutomaton (IntMap.values reducedActive)
                          val () = enqueueOverlapsFor (nextId, newRule, reducedActive)
                        in
                          loop (reducedActive, SOME finalAuto, nextId + 1, extraPending, processed)
                        end
                    end
                end
            | [] =>
                (case PriorityQueue.pop pairQ of
                   NONE => E.Decided (buildSystem (true, active))
                 | SOME (_, id1, id2) =>
                     (case (IntMap.find (active, id1), IntMap.find (active, id2)) of
                        (SOME r1, SOME r2) =>
                          let
                            val cps = suffixPrefixPairs (r1, r2)
                          in
                            loop (active, autoOpt, nextId, cps, processed + 1)
                          end
                      | _ =>
                          (* One or both rules were deleted during interreduction *)
                          loop (active, autoOpt, nextId, [], processed)))

        val initPending = List.map (fn r => (#lhs r, #rhs r)) (#rules rws)
      in
        if maxRules < 0 then
          E.raiseError (E.Budget, "RwsMonoid.knuthBendix", "negative maxRewriteRules budget")
        else if maxIters < 0 then
          E.raiseError (E.Budget, "RwsMonoid.knuthBendix", "negative maxIters budget")
        else
          loop (IntMap.empty, NONE, 0, initPending, 0)
      end

  (* ---- Exact cardinality via irreducible-word Aho-Corasick DFA ---- *)

  fun orderFromConfluent (bdg : budget, rws : t) : (IntInf.int option, int) E.decision =
    let
      val maxStates = #maxFsaStates bdg
      val numGens = #numGens rws
      val auto = #auto rws
      val outVec = #out auto
      val totalAutoStates = Vector.length outVec
    in
      if numGens = 0 then
        E.Decided (SOME oneI)
      else if maxStates < 1 then
        E.Undetermined {reason = "maxFsaStates budget < 1", partial = 0}
      else
        let
          (* Discover reachable accepting states from 0 with iterative BFS *)
          val visited = Array.array (totalAutoStates, false)
          val () = Array.update (visited, 0, true)
          val adj : int list array = Array.array (totalAutoStates, [])

          fun discover (q, count) =
            case Queue.dequeue q of
              NONE => SOME count
            | SOME (u, q1) =>
                let
                  fun scanGen (a, qa, cnt, nexts) =
                    if a > numGens then
                      (Array.update (adj, u, List.rev nexts);
                       discover (qa, cnt))
                    else
                      let
                        val v = stepAuto (auto, u, a)
                      in
                        case Vector.sub (outVec, v) of
                          SOME _ => scanGen (a + 1, qa, cnt, nexts)
                        | NONE =>
                            if Array.sub (visited, v) then
                              scanGen (a + 1, qa, cnt, v :: nexts)
                            else if cnt + 1 > maxStates then
                              NONE
                            else
                              (Array.update (visited, v, true);
                               scanGen (a + 1, Queue.enqueue (qa, v), cnt + 1, v :: nexts))
                      end
                in
                  scanGen (1, q1, count, [])
                end
        in
          case discover (Queue.enqueue (Queue.empty, 0), 1) of
            NONE =>
              E.Undetermined
                {reason = "irreducible-word automaton exceeded maxFsaStates budget",
                 partial = maxStates}
          | SOME _ =>
              (* Iterative 3-color DFS from 0: detect any cycle -> infinite; else DAG DP path count *)
              let
                (* 0 = unvisited, 1 = on stack, 2 = finished *)
                val color = Array.array (totalAutoStates, 0)
                val paths = Array.array (totalAutoStates, zeroI)

                fun dfs [] = E.Decided (SOME (Array.sub (paths, 0)))
                  | dfs ((u, edgesLeft, acc) :: stk) =
                      case edgesLeft of
                        [] =>
                          (Array.update (color, u, 2);
                           Array.update (paths, u, acc);
                           case stk of
                             [] => E.Decided (SOME acc)
                           | (p, pRest, pAcc) :: pStk =>
                               dfs ((p, pRest, IntInf.+ (pAcc, acc)) :: pStk))
                      | v :: vRest =>
                          let
                            val c = Array.sub (color, v)
                          in
                            if c = 1 then
                              (* Back-edge to an active ancestor => infinite irreducible language *)
                              E.Decided NONE
                            else if c = 2 then
                              dfs ((u, vRest, IntInf.+ (acc, Array.sub (paths, v))) :: stk)
                            else
                              (Array.update (color, v, 1);
                               dfs ((v, Array.sub (adj, v), oneI) :: (u, vRest, acc) :: stk))
                          end

                val () = Array.update (color, 0, 1)
              in
                dfs [(0, Array.sub (adj, 0), oneI)]
              end
        end
    end

  fun orderOpt (bdg : budget) (rws : t) : (IntInf.int option, int) E.decision =
    if #confluent rws then
      orderFromConfluent (bdg, rws)
    else
      case knuthBendix bdg rws of
        E.Undetermined {reason, partial} =>
          E.Undetermined {reason = reason, partial = #processedPairs partial}
      | E.Decided confRws =>
          orderFromConfluent (bdg, confRws)

  (* ---- Enumeration of irreducible words up to maxLen ---- *)

  fun enumerateWords (bdg : budget) (rws : t, maxLen : int) : word list =
    if maxLen < 0 then
      E.raiseError
        (E.Domain, "RwsMonoid.enumerateWords",
         "maxLen must be >= 0, got " ^ Int.toString maxLen)
    else
      let
        val maxCount = #maxCosets bdg
        val () =
          if maxCount < 1 then
            E.raiseError
              (E.Budget, "RwsMonoid.enumerateWords",
               "word count exceeds maxCosets budget (" ^ Int.toString maxCount ^ ")")
          else ()
        val numGens = #numGens rws
        val auto = #auto rws
        val outVec = #out auto

        fun expandLevel (curLevel : (int * int list) list, count : int) : (int * int list) list * int =
          let
            fun expandItems ([], accRev, cnt) = (List.rev accRev, cnt)
              | expandItems ((st, revW) :: rest, accRev, cnt) =
                  let
                    fun tryGen (a, ar, c) =
                      if a > numGens then expandItems (rest, ar, c)
                      else
                        let
                          val nxt = stepAuto (auto, st, a)
                        in
                          case Vector.sub (outVec, nxt) of
                            SOME _ => tryGen (a + 1, ar, c)
                          | NONE =>
                              let
                                val c' = c + 1
                                val () =
                                  if c' > maxCount then
                                    E.raiseError
                                      (E.Budget, "RwsMonoid.enumerateWords",
                                       "enumerated irreducible words exceed maxCosets budget ("
                                       ^ Int.toString maxCount ^ ")")
                                  else ()
                              in
                                tryGen (a + 1, (nxt, a :: revW) :: ar, c')
                              end
                        end
                  in
                    tryGen (1, accRev, cnt)
                  end
          in
            expandItems (curLevel, [], count)
          end

        fun bfsLevels (len : int, level : (int * int list) list, count : int, accLevels : word list list) : word list =
          if len >= maxLen orelse List.null level then
            List.concat (List.rev accLevels)
          else
            let
              val (nextLevel, count') = expandLevel (level, count)
              val nextWords = List.map (fn (_, rw) => Vector.fromList (List.rev rw)) nextLevel
            in
              bfsLevels (len + 1, nextLevel, count', nextWords :: accLevels)
            end
      in
        bfsLevels (0, [(0, [])], 1, [[identity]])
      end
end
