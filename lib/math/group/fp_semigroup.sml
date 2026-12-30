(* Finitely presented semigroups and monoids (Magma V2.30 Chapter `H86`) with
   semigroup Todd-Coxeter enumeration, faithful 0-based right-action
   transformation representations `(i)(a * b) = ((i)a)b`, idempotents,
   regularity, inverse/group predicates, Green's `L`, `R`, `H`, `D`, `J`
   relations via Tarjan SCCs on left/right Cayley graphs, eggbox matrices, and
   exact Schutzenberger permutation groups.

   Implements: FP_SEMIGROUP where type perm_group = PermGroup.t *)
structure FpSemigroup :> FP_SEMIGROUP where type perm_group = PermGroup.t =
struct
  structure E = MathError
  structure PG = PermGroup

  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  type perm_group = PG.t
  type word = int vector

  type t = {
    isMonoid : bool,
    numGens : int,
    rels : (word * word) list
  }

  type trans_elt = int vector

  fun cmpIntVec (a : int vector, b : int vector) : order =
    let
      val la = Vector.length a
      val lb = Vector.length b
    in
      case Int.compare (la, lb) of
        EQUAL =>
          let
            fun go i =
              if i >= la then EQUAL
              else
                case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  structure TransMap = OrdMapFn (struct
    type ord_key = trans_elt
    val compare = cmpIntVec
  end)

  structure TransSet = OrdSetFn (struct
    type ord_key = trans_elt
    val compare = cmpIntVec
  end)

  structure PairMap = OrdMapFn (struct
    type ord_key = int * int
    fun compare ((a1, b1), (a2, b2)) =
      case Int.compare (a1, a2) of
        EQUAL => Int.compare (b1, b2)
      | ord => ord
  end)

  type trans_semigroup = {
    degree : int,
    gens : trans_elt list,
    elements : trans_elt vector,
    elemIndex : int TransMap.map,
    rightCayley : int vector vector,
    leftCayley : int vector vector
  }

  type green_class = {
    rep : trans_elt,
    elements : trans_elt list,
    isRegular : bool
  }

  type green_d_class = {
    rep : trans_elt,
    lClasses : green_class list,
    rClasses : green_class list,
    hClassSize : int,
    isRegular : bool,
    schutzenberger : perm_group
  }

  type green_structure = {
    lClasses : green_class list,
    rClasses : green_class list,
    hClasses : green_class list,
    dClasses : green_d_class list,
    jClasses : green_class list
  }

  (* ---- Presentation construction and inspection ---- *)

  fun checkWord (oper : string, numGens : int, allowEmpty : bool, w : word) : unit =
    let
      val len = Vector.length w
      val () =
        if not allowEmpty andalso len = 0 then
          E.raiseError (E.Domain, oper, "semigroup relation word must be non-empty")
        else ()
      fun go i =
        if i >= len then ()
        else
          let val x = Vector.sub (w, i)
          in
            if x < 1 orelse x > numGens then
              E.raiseError
                (E.Domain, oper,
                 "generator index " ^ Int.toString x
                 ^ " outside range 1.." ^ Int.toString numGens)
            else go (i + 1)
          end
    in
      go 0
    end

  fun makeSemigroup (numGens : int, rels : (word * word) list) : t =
    let
      val () =
        if numGens < 1 then
          E.raiseError
            (E.Domain, "FpSemigroup.makeSemigroup",
             "semigroup must have >= 1 generator, got " ^ Int.toString numGens)
        else ()
      val () =
        List.app
          (fn (u, v) =>
            (checkWord ("FpSemigroup.makeSemigroup", numGens, false, u);
             checkWord ("FpSemigroup.makeSemigroup", numGens, false, v)))
          rels
    in
      {isMonoid = false, numGens = numGens, rels = rels}
    end

  fun makeMonoid (numGens : int, rels : (word * word) list) : t =
    let
      val () =
        if numGens < 0 then
          E.raiseError
            (E.Domain, "FpSemigroup.makeMonoid",
             "monoid generator count must be >= 0, got " ^ Int.toString numGens)
        else ()
      val () =
        List.app
          (fn (u, v) =>
            (checkWord ("FpSemigroup.makeMonoid", numGens, true, u);
             checkWord ("FpSemigroup.makeMonoid", numGens, true, v)))
          rels
    in
      {isMonoid = true, numGens = numGens, rels = rels}
    end

  fun isMonoid (s : t) : bool = #isMonoid s

  fun numGenerators (s : t) : int = #numGens s

  fun relations (s : t) : (word * word) list = #rels s

  (* ---- Transformation arithmetic and closure ---- *)

  fun validateTrans (oper : string, deg : int, x : trans_elt) : unit =
    let
      val () =
        if Vector.length x <> deg then
          E.raiseError
            (E.Domain, oper,
             "transformation length " ^ Int.toString (Vector.length x)
             ^ " does not match degree " ^ Int.toString deg)
        else ()
      fun go i =
        if i >= deg then ()
        else
          let val v = Vector.sub (x, i)
          in
            if v < 0 orelse v >= deg then
              E.raiseError
                (E.Domain, oper,
                 "transformation image " ^ Int.toString v
                 ^ " outside range 0.." ^ Int.toString (deg - 1))
            else go (i + 1)
          end
    in
      go 0
    end

  fun transMul (a : trans_elt, b : trans_elt) : trans_elt =
    let
      val la = Vector.length a
      val lb = Vector.length b
    in
      if la <> lb then
        E.raiseError
          (E.DimensionMismatch, "FpSemigroup.transMul",
           "transformation degree mismatch: " ^ Int.toString la ^ " vs " ^ Int.toString lb)
      else
        Vector.tabulate (la, fn i =>
          let val j = Vector.sub (a, i)
          in
            if j < 0 orelse j >= lb then
              E.raiseError
                (E.Domain, "FpSemigroup.transMul",
                 "transformation image " ^ Int.toString j ^ " out of bounds")
            else Vector.sub (b, j)
          end)
    end

  fun isIdempotentElt (x : trans_elt) : bool =
    let
      val n = Vector.length x
      fun go i =
        if i >= n then true
        else
          let val y = Vector.sub (x, i)
          in Vector.sub (x, y) = y andalso go (i + 1) end
    in
      go 0
    end

  fun fromTransformations (bdg : budget) (deg : int, gens : trans_elt list)
      : (trans_semigroup, int) E.decision =
    let
      val () =
        if deg < 0 then
          E.raiseError
            (E.Domain, "FpSemigroup.fromTransformations",
             "degree must be >= 0, got " ^ Int.toString deg)
        else ()
      val () = List.app (fn g => validateTrans ("FpSemigroup.fromTransformations", deg, g)) gens
      val maxC = #maxCosets bdg
    in
      if maxC < 0 then
        E.Undetermined {reason = "negative maxCosets budget", partial = 0}
      else if List.null gens then
        E.Decided {
          degree = deg,
          gens = [],
          elements = Vector.fromList [],
          elemIndex = TransMap.empty,
          rightCayley = Vector.fromList [],
          leftCayley = Vector.fromList []
        }
      else
        let
          val uniqueGens = ListSort.sortUnique cmpIntVec gens
          val genVec = Vector.fromList uniqueGens
          val numG = Vector.length genVec

          (* Seed BFS with generators *)
          fun seed ([], seen, q, cnt) = SOME (seen, q, cnt)
            | seed (g :: rest, seen, q, cnt) =
                if TransSet.member (seen, g) then seed (rest, seen, q, cnt)
                else if cnt + 1 > maxC then NONE
                else seed (rest, TransSet.add (seen, g), Queue.enqueue (q, g), cnt + 1)

          fun bfs (seen, q, cnt) =
            case Queue.dequeue q of
              NONE => SOME (seen, cnt)
            | SOME (cur, q1) =>
                let
                  fun applyGens (gIdx, sn, qa, ct) =
                    if gIdx >= numG then SOME (sn, qa, ct)
                    else
                      let
                        val prod = transMul (cur, Vector.sub (genVec, gIdx))
                      in
                        if TransSet.member (sn, prod) then
                          applyGens (gIdx + 1, sn, qa, ct)
                        else if ct + 1 > maxC then NONE
                        else
                          applyGens (gIdx + 1, TransSet.add (sn, prod),
                                     Queue.enqueue (qa, prod), ct + 1)
                      end
                in
                  case applyGens (0, seen, q1, cnt) of
                    NONE => NONE
                  | SOME (sn', q2, ct') => bfs (sn', q2, ct')
                end
        in
          case seed (uniqueGens, TransSet.empty, Queue.empty, 0) of
            NONE =>
              E.Undetermined
                {reason = "transformation semigroup exceeded maxCosets budget ("
                          ^ Int.toString maxC ^ ")",
                 partial = maxC}
          | SOME (sn0, q0, cnt0) =>
              (case bfs (sn0, q0, cnt0) of
                 NONE =>
                   E.Undetermined
                     {reason = "transformation semigroup exceeded maxCosets budget ("
                               ^ Int.toString maxC ^ ")",
                      partial = maxC}
               | SOME (allSet, totalN) =>
                   let
                     val elemList = TransSet.toList allSet
                     val elements = Vector.fromList elemList
                     val elemIndex =
                       let
                         fun go (i, mp) =
                           if i >= totalN then mp
                           else go (i + 1, TransMap.insert (mp, Vector.sub (elements, i), i))
                       in
                         go (0, TransMap.empty)
                       end
                     fun idxOf x =
                       case TransMap.find (elemIndex, x) of
                         SOME i => i
                       | NONE => E.raiseError (E.Domain, "FpSemigroup.fromTransformations",
                                               "internal closure inconsistency")
                     val rightCayley =
                       Vector.tabulate (totalN, fn i =>
                         let val ei = Vector.sub (elements, i)
                         in Vector.tabulate (numG, fn gIdx =>
                              idxOf (transMul (ei, Vector.sub (genVec, gIdx))))
                         end)
                     val leftCayley =
                       Vector.tabulate (totalN, fn i =>
                         let val ei = Vector.sub (elements, i)
                         in Vector.tabulate (numG, fn gIdx =>
                              idxOf (transMul (Vector.sub (genVec, gIdx), ei)))
                         end)
                   in
                     E.Decided {
                       degree = deg,
                       gens = uniqueGens,
                       elements = elements,
                       elemIndex = elemIndex,
                       rightCayley = rightCayley,
                       leftCayley = leftCayley
                     }
                   end)
        end
    end

  (* ---- Semigroup / Monoid Todd-Coxeter enumeration ---- *)

  fun toTransformationSemigroup (bdg : budget) (s : t) : (trans_semigroup, int) E.decision =
    let
      val n = #numGens s
      val isMon = #isMonoid s
      val maxC = #maxCosets bdg
    in
      if maxC < 1 then
        E.Undetermined {reason = "maxCosets budget must be >= 1", partial = 0}
      else if n = 0 then
        (* Trivial monoid on 0 generators: single identity element on degree 1 *)
        fromTransformations bdg (1, [Vector.fromList [0]])
      else
        let
          (* Convert 1-based words to 0-based generator index vectors *)
          val rels0 =
            List.map (fn (u, v) =>
              (Vector.map (fn x => x - 1) u, Vector.map (fn x => x - 1) v)) (#rels s)
          val maxTotalDefs = Int.max (4 * maxC, maxC + 1024)
          val initCap = Int.min (Int.max (64, Int.min (maxC + 1, 256)), maxTotalDefs + 1)

          (* stateArr: 0=cap, 1=nextId, 2=active, 3=aborted *)
          val stateArr = Array.array (4, 0)
          val () = Array.update (stateArr, 0, initCap)
          val () = Array.update (stateArr, 1, 1)
          val () = Array.update (stateArr, 2, 1)

          val tblBox = Array.array (1, Array.array (initCap * n, ~1))
          val parBox = Array.array (1, Array.tabulate (initCap, fn i => i))

          fun getT (c, g) = Array.sub (Array.sub (tblBox, 0), c * n + g)
          fun setT (c, g, v) = Array.update (Array.sub (tblBox, 0), c * n + g, v)
          fun getPar c = Array.sub (Array.sub (parBox, 0), c)
          fun setPar (c, v) = Array.update (Array.sub (parBox, 0), c, v)

          fun findRep c =
            let val p = getPar c
            in
              if p = c then c
              else
                let val r = findRep p
                in setPar (c, r); r end
            end

          fun isLive c = getPar c = c

          fun growIfNeeded () : bool =
            let
              val cap = Array.sub (stateArr, 0)
              val nextId = Array.sub (stateArr, 1)
              val active = Array.sub (stateArr, 2)
            in
              if active >= maxC then false
              else if nextId >= maxTotalDefs then false
              else if nextId < cap then true
              else
                let
                  val newCap = Int.min (cap * 2, maxTotalDefs + 1)
                  val oldT = Array.sub (tblBox, 0)
                  val oldP = Array.sub (parBox, 0)
                  val newT = Array.tabulate (newCap * n, fn idx =>
                    if idx < cap * n then Array.sub (oldT, idx) else ~1)
                  val newP = Array.tabulate (newCap, fn i =>
                    if i < cap then Array.sub (oldP, i) else i)
                  val () = Array.update (tblBox, 0, newT)
                  val () = Array.update (parBox, 0, newP)
                  val () = Array.update (stateArr, 0, newCap)
                in
                  true
                end
            end

          fun defineState () : int option =
            if not (growIfNeeded ()) then
              (Array.update (stateArr, 3, 1); NONE)
            else
              let
                val d = Array.sub (stateArr, 1)
                val () = Array.update (stateArr, 1, d + 1)
                val () = Array.update (stateArr, 2, Array.sub (stateArr, 2) + 1)
                val () = setPar (d, d)
              in
                SOME d
              end

          fun merge (c1 : int, c2 : int, q : int Queue.t) : int Queue.t =
            let
              val r1 = findRep c1
              val r2 = findRep c2
            in
              if r1 = r2 then q
              else
                let
                  val (lo, hi) = if r1 < r2 then (r1, r2) else (r2, r1)
                  val () = setPar (hi, lo)
                  val () = Array.update (stateArr, 2, Array.sub (stateArr, 2) - 1)
                in
                  Queue.enqueue (q, hi)
                end
            end

          fun processCoincidences (q : int Queue.t) : unit =
            case Queue.dequeue q of
              NONE => ()
            | SOME (gamma, q1) =>
                let
                  fun scanG (g, qa) =
                    if g >= n then qa
                    else
                      let val delta = getT (gamma, g)
                      in
                        if delta = ~1 then scanG (g + 1, qa)
                        else
                          let
                            val () = setT (gamma, g, ~1)
                            val mu = findRep gamma
                            val nu = findRep delta
                            val tMu = getT (mu, g)
                          in
                            if tMu = ~1 then
                              (setT (mu, g, nu); scanG (g + 1, qa))
                            else
                              scanG (g + 1, merge (tMu, nu, qa))
                          end
                      end
                in
                  processCoincidences (scanG (0, q1))
                end

          fun traceAndDefine (startC : int, w : int vector) : int option =
            let
              val len = Vector.length w
              fun go (i, c) =
                if i >= len then SOME (findRep c)
                else
                  let
                    val rc = findRep c
                    val g = Vector.sub (w, i)
                    val nxt = getT (rc, g)
                  in
                    if nxt <> ~1 then go (i + 1, findRep nxt)
                    else
                      case defineState () of
                        NONE => NONE
                      | SOME d => (setT (rc, g, d); go (i + 1, d))
                  end
            in
              go (0, startC)
            end

          fun applyRel (c : int, u : int vector, v : int vector) : bool =
            case traceAndDefine (c, u) of
              NONE => false
            | SOME eu =>
                (case traceAndDefine (findRep c, v) of
                   NONE => false
                 | SOME ev =>
                     let
                       val ru = findRep eu
                       val rv = findRep ev
                     in
                       if ru <> rv then
                         processCoincidences (merge (ru, rv, Queue.empty))
                       else ();
                       true
                     end)

          fun applyRelsAt (c : int, []) = true
            | applyRelsAt (c, (u, v) :: rest) =
                if not (isLive c) then true
                else applyRel (c, u, v) andalso applyRelsAt (c, rest)

          fun closeRow (c : int, g : int) : bool =
            if g >= n orelse not (isLive c) then true
            else if getT (c, g) <> ~1 then closeRow (c, g + 1)
            else
              case defineState () of
                NONE => false
              | SOME d => (setT (c, g, d); closeRow (c, g + 1))

          fun sweepLoop c =
            if c >= Array.sub (stateArr, 1) then true
            else if not (isLive c) then sweepLoop (c + 1)
            else if not (applyRelsAt (c, rels0)) then false
            else if not (closeRow (c, 0)) then false
            else sweepLoop (c + 1)

          (* Verify closed congruence: repeat sweep until no new states or merges occur. *)
          fun verifyClosed () : bool =
            let
              val prevNext = Array.sub (stateArr, 1)
              val prevAct = Array.sub (stateArr, 2)
            in
              if not (sweepLoop 0) then false
              else if Array.sub (stateArr, 1) = prevNext
                      andalso Array.sub (stateArr, 2) = prevAct then true
              else verifyClosed ()
            end

          val ok = sweepLoop 0 andalso verifyClosed ()
        in
          if not ok orelse Array.sub (stateArr, 3) <> 0 then
            E.Undetermined
              {reason = "semigroup Todd-Coxeter exceeded maxCosets budget ("
                        ^ Int.toString maxC ^ ")",
               partial = Array.sub (stateArr, 2)}
          else
            let
              val nextId = Array.sub (stateArr, 1)
              val remap = Array.array (nextId, ~1)
              fun assign (c, idx) =
                if c >= nextId then idx
                else if isLive c then
                  (Array.update (remap, c, idx); assign (c + 1, idx + 1))
                else assign (c + 1, idx)
              val numSt = assign (0, 0)
              val liveIds = Array.array (numSt, 0)
              fun fillLive c =
                if c >= nextId then ()
                else
                  let val ni = Array.sub (remap, c)
                  in
                    if ni >= 0 then Array.update (liveIds, ni, c) else ();
                    fillLive (c + 1)
                  end
              val () = fillLive 0

              val genTrans =
                List.tabulate (n, fn g =>
                  Vector.tabulate (numSt, fn i =>
                    let val oldC = Array.sub (liveIds, i)
                    in Array.sub (remap, findRep (getT (oldC, g))) end))
              val idTrans = Vector.tabulate (numSt, fn i => i)
              val allGenTrans = if isMon then idTrans :: genTrans else genTrans
            in
              fromTransformations bdg (numSt, allGenTrans)
            end
        end
    end

  (* ---- Basic queries on transformation semigroups ---- *)

  fun transDegree (s : trans_semigroup) : int = #degree s

  fun transOrder (s : trans_semigroup) : int = Vector.length (#elements s)

  fun transElements (s : trans_semigroup) : trans_elt list =
    Vector.foldr (op ::) [] (#elements s)

  fun transMember (s : trans_semigroup, x : trans_elt) : bool =
    Option.isSome (TransMap.find (#elemIndex s, x))

  fun idempotents (s : trans_semigroup) : trans_elt list =
    Vector.foldr
      (fn (e, acc) => if isIdempotentElt e then e :: acc else acc)
      [] (#elements s)

  (* ---- Iterative Tarjan Strongly Connected Components ---- *)

  fun tarjanScc (numV : int, adj : int list vector) : int vector * int =
    if numV = 0 then (Vector.fromList [], 0)
    else
      let
        val indexArr = Array.array (numV, ~1)
        val lowArr = Array.array (numV, 0)
        val onStack = Array.array (numV, false)
        val compOf = Array.array (numV, ~1)
        (* state: 0=nextIdx, 1=numComps *)
        val st = Array.array (2, 0)
        val tarjanStk : int list array = Array.array (1, [])

        fun popComponent (root : int, compId : int) : unit =
          let
            fun go stk =
              case stk of
                [] => Array.update (tarjanStk, 0, [])
              | w :: rest =>
                  (Array.update (onStack, w, false);
                   Array.update (compOf, w, compId);
                   if w = root then Array.update (tarjanStk, 0, rest)
                   else go rest)
          in
            go (Array.sub (tarjanStk, 0))
          end

        fun runDfs (start : int) : unit =
          let
            val idx0 = Array.sub (st, 0)
            val () = Array.update (st, 0, idx0 + 1)
            val () = Array.update (indexArr, start, idx0)
            val () = Array.update (lowArr, start, idx0)
            val () = Array.update (onStack, start, true)
            val () = Array.update (tarjanStk, 0, start :: Array.sub (tarjanStk, 0))

            fun loop [] = ()
              | loop ((u, []) :: callStk) =
                  let
                    val lowU = Array.sub (lowArr, u)
                    val () =
                      if lowU = Array.sub (indexArr, u) then
                        let val cid = Array.sub (st, 1)
                        in Array.update (st, 1, cid + 1); popComponent (u, cid) end
                      else ()
                  in
                    case callStk of
                      [] => ()
                    | (p, pRest) :: pStk =>
                        (if lowU < Array.sub (lowArr, p) then
                           Array.update (lowArr, p, lowU)
                         else ();
                         loop ((p, pRest) :: pStk))
                  end
              | loop ((u, v :: vRest) :: callStk) =
                  if Array.sub (indexArr, v) = ~1 then
                    let
                      val idx = Array.sub (st, 0)
                      val () = Array.update (st, 0, idx + 1)
                      val () = Array.update (indexArr, v, idx)
                      val () = Array.update (lowArr, v, idx)
                      val () = Array.update (onStack, v, true)
                      val () = Array.update (tarjanStk, 0, v :: Array.sub (tarjanStk, 0))
                    in
                      loop ((v, Vector.sub (adj, v)) :: (u, vRest) :: callStk)
                    end
                  else
                    (if Array.sub (onStack, v)
                        andalso Array.sub (indexArr, v) < Array.sub (lowArr, u) then
                       Array.update (lowArr, u, Array.sub (indexArr, v))
                     else ();
                     loop ((u, vRest) :: callStk))
          in
            loop [(start, Vector.sub (adj, start))]
          end

        fun scanAll u =
          if u >= numV then ()
          else
            (if Array.sub (indexArr, u) = ~1 then runDfs u else ();
             scanAll (u + 1))
        val () = scanAll 0
      in
        (Vector.tabulate (numV, fn i => Array.sub (compOf, i)), Array.sub (st, 1))
      end

  fun rowVecToList (v : int vector) : int list =
    Vector.foldr (op ::) [] v

  fun computeSccs (s : trans_semigroup) : {
    rOf : int vector,
    numR : int,
    lOf : int vector,
    numL : int,
    jOf : int vector,
    numJ : int
  } =
    let
      val n = Vector.length (#elements s)
      val rAdj = Vector.map rowVecToList (#rightCayley s)
      val lAdj = Vector.map rowVecToList (#leftCayley s)
      val jAdj =
        Vector.tabulate (n, fn i =>
          rowVecToList (Vector.sub (#rightCayley s, i))
          @ rowVecToList (Vector.sub (#leftCayley s, i)))
      val (rOf, numR) = tarjanScc (n, rAdj)
      val (lOf, numL) = tarjanScc (n, lAdj)
      val (jOf, numJ) = tarjanScc (n, jAdj)
    in
      {rOf = rOf, numR = numR, lOf = lOf, numL = numL, jOf = jOf, numJ = numJ}
    end

  fun cmpGreenClass (c1 : green_class, c2 : green_class) : order =
    cmpIntVec (#rep c1, #rep c2)

  fun buildClassFromIndices (elements : trans_elt vector, idxs : int list) : green_class =
    let
      val elts = ListSort.sort cmpIntVec (List.map (fn i => Vector.sub (elements, i)) idxs)
      val isReg = List.exists isIdempotentElt elts
    in
      {rep = List.hd elts, elements = elts, isRegular = isReg}
    end

  fun groupByComp (elements : trans_elt vector, compOf : int vector, numComps : int) : green_class vector =
    let
      val n = Vector.length elements
      val buckets : int list array = Array.array (numComps, [])
      fun fill i =
        if i >= n then ()
        else
          let val c = Vector.sub (compOf, i)
          in Array.update (buckets, c, i :: Array.sub (buckets, c)); fill (i + 1) end
      val () = fill 0
    in
      Vector.tabulate (numComps, fn c => buildClassFromIndices (elements, Array.sub (buckets, c)))
    end

  (* ---- Regularity, inverse, and group predicates ---- *)

  fun isRegular (s : trans_semigroup) : bool =
    let
      val n = Vector.length (#elements s)
    in
      if n = 0 then true
      else
        let
          val {rOf, numR, ...} = computeSccs s
          val hasIdem = Array.array (numR, false)
          fun scan i =
            if i >= n then ()
            else
              (if isIdempotentElt (Vector.sub (#elements s, i)) then
                 Array.update (hasIdem, Vector.sub (rOf, i), true)
               else ();
               scan (i + 1))
          val () = scan 0
          fun allTrue c =
            if c >= numR then true
            else Array.sub (hasIdem, c) andalso allTrue (c + 1)
        in
          allTrue 0
        end
    end

  fun isInverse (s : trans_semigroup) : bool =
    if not (isRegular s) then false
    else
      let
        val idems = Vector.fromList (idempotents s)
        val k = Vector.length idems
        fun check (i, j) =
          if i >= k then true
          else if j >= k then check (i + 1, i + 2)
          else
            let
              val ei = Vector.sub (idems, i)
              val ej = Vector.sub (idems, j)
            in
              transMul (ei, ej) = transMul (ej, ei) andalso check (i, j + 1)
            end
      in
        check (0, 1)
      end

  fun isGroup (s : trans_semigroup) : bool =
    let
      val n = Vector.length (#elements s)
    in
      if n = 0 then false
      else
        let
          val {rOf, numR, lOf, numL, ...} = computeSccs s
        in
          numR = 1 andalso numL = 1 andalso not (List.null (idempotents s))
          andalso Vector.length rOf = n andalso Vector.length lOf = n
        end
    end

  (* ---- Single-element Green classes and Schutzenberger groups ---- *)

  fun requireMember (oper : string, s : trans_semigroup, x : trans_elt) : int =
    case TransMap.find (#elemIndex s, x) of
      SOME idx => idx
    | NONE =>
        E.raiseError
          (E.Domain, oper,
           "transformation element does not belong to semigroup")

  fun lClass (s : trans_semigroup, x : trans_elt) : green_class =
    let
      val idx = requireMember ("FpSemigroup.lClass", s, x)
      val {lOf, ...} = computeSccs s
      val target = Vector.sub (lOf, idx)
      val n = Vector.length (#elements s)
      fun collect (i, acc) =
        if i >= n then acc
        else if Vector.sub (lOf, i) = target then collect (i + 1, i :: acc)
        else collect (i + 1, acc)
    in
      buildClassFromIndices (#elements s, collect (0, []))
    end

  fun rClass (s : trans_semigroup, x : trans_elt) : green_class =
    let
      val idx = requireMember ("FpSemigroup.rClass", s, x)
      val {rOf, ...} = computeSccs s
      val target = Vector.sub (rOf, idx)
      val n = Vector.length (#elements s)
      fun collect (i, acc) =
        if i >= n then acc
        else if Vector.sub (rOf, i) = target then collect (i + 1, i :: acc)
        else collect (i + 1, acc)
    in
      buildClassFromIndices (#elements s, collect (0, []))
    end

  fun hClass (s : trans_semigroup, x : trans_elt) : green_class =
    let
      val idx = requireMember ("FpSemigroup.hClass", s, x)
      val {rOf, lOf, ...} = computeSccs s
      val tR = Vector.sub (rOf, idx)
      val tL = Vector.sub (lOf, idx)
      val n = Vector.length (#elements s)
      fun collect (i, acc) =
        if i >= n then acc
        else if Vector.sub (rOf, i) = tR andalso Vector.sub (lOf, i) = tL then
          collect (i + 1, i :: acc)
        else collect (i + 1, acc)
    in
      buildClassFromIndices (#elements s, collect (0, []))
    end

  fun schutzenbergerFromHClass (bdg : budget, s : trans_semigroup, hCls : green_class) : perm_group =
    let
      val hVec = Vector.fromList (#elements hCls)
      val k = Vector.length hVec
    in
      if k <= 1 then PG.trivial 1
      else
        let
          val hMap =
            let
              fun go (i, mp) =
                if i >= k then mp
                else go (i + 1, TransMap.insert (mp, Vector.sub (hVec, i), i))
            in
              go (0, TransMap.empty)
            end
          val x0 = Vector.sub (hVec, 0)

          fun buildPermFor (t : trans_elt) : Perm.t =
            Perm.fromImages (Vector.tabulate (k, fn i =>
              case TransMap.find (hMap, transMul (Vector.sub (hVec, i), t)) of
                SOME j => j + 1
              | NONE =>
                  E.raiseError
                    (E.Domain, "FpSemigroup.schutzenbergerGroup",
                     "stabilizer element failed to preserve H-class")))

          val permGens =
            if #isRegular hCls then
              (* Group H-class: H itself acts sharply transitively on H by right multiplication. *)
              List.tabulate (k, fn i => buildPermFor (Vector.sub (hVec, i)))
            else
              let
                (* Non-group H-class: scan S for right stabilizers {t in S : x0 * t in H}.
                   Because Gamma(H) acts sharply transitively on H, at most k-1 non-identity
                   permutations suffice (one per distinct image x0 * t in H). *)
                val seen = Array.array (k, false)
                val () = Array.update (seen, 0, true) (* identity action from 1 in S^1 *)
                val elts = #elements s
                val totalS = Vector.length elts
                fun scan (i, found, acc) =
                  if i >= totalS orelse found >= k then acc
                  else
                    let
                      val t = Vector.sub (elts, i)
                      val img = transMul (x0, t)
                    in
                      case TransMap.find (hMap, img) of
                        NONE => scan (i + 1, found, acc)
                      | SOME j =>
                          if Array.sub (seen, j) then scan (i + 1, found, acc)
                          else
                            (Array.update (seen, j, true);
                             scan (i + 1, found + 1, buildPermFor t :: acc))
                    end
              in
                scan (0, 1, [])
              end
        in
          PG.fromGens bdg (k, permGens)
        end
    end

  fun schutzenbergerGroup (bdg : budget) (s : trans_semigroup, x : trans_elt) : perm_group =
    schutzenbergerFromHClass (bdg, s, hClass (s, x))

  (* ---- Complete Green relations & D-class eggbox structure ---- *)

  fun greenRelations (bdg : budget) (s : trans_semigroup) : green_structure =
    let
      val elements = #elements s
      val n = Vector.length elements
    in
      if n = 0 then
        {lClasses = [], rClasses = [], hClasses = [], dClasses = [], jClasses = []}
      else
        let
          val {rOf, numR, lOf, numL, jOf, numJ} = computeSccs s
          val rVec = groupByComp (elements, rOf, numR)
          val lVec = groupByComp (elements, lOf, numL)
          val jVec = groupByComp (elements, jOf, numJ)

          (* H-classes: partition by (rOf[i], lOf[i]) *)
          val hMap =
            let
              fun go (i, mp) =
                if i >= n then mp
                else
                  let
                    val key = (Vector.sub (rOf, i), Vector.sub (lOf, i))
                    val prev = case PairMap.find (mp, key) of SOME xs => xs | NONE => []
                  in
                    go (i + 1, PairMap.insert (mp, key, i :: prev))
                  end
            in
              go (0, PairMap.empty)
            end

          val hClassList =
            ListSort.sort cmpGreenClass
              (PairMap.foldl
                (fn (idxs, acc) => buildClassFromIndices (elements, idxs) :: acc)
                [] hMap)

          (* D-classes: union-find connecting elements sharing an R-class or an L-class *)
          val par = Array.tabulate (n, fn i => i)
          fun findU i =
            let val p = Array.sub (par, i)
            in if p = i then i else let val r = findU p in Array.update (par, i, r); r end end
          fun unionU (a, b) =
            let val ra = findU a val rb = findU b
            in if ra <> rb then Array.update (par, rb, ra) else () end

          val firstR = Array.array (numR, ~1)
          val firstL = Array.array (numL, ~1)
          fun linkAll i =
            if i >= n then ()
            else
              let
                val rc = Vector.sub (rOf, i)
                val lc = Vector.sub (lOf, i)
                val () =
                  if Array.sub (firstR, rc) = ~1 then Array.update (firstR, rc, i)
                  else unionU (Array.sub (firstR, rc), i)
                val () =
                  if Array.sub (firstL, lc) = ~1 then Array.update (firstL, lc, i)
                  else unionU (Array.sub (firstL, lc), i)
              in
                linkAll (i + 1)
              end
          val () = linkAll 0

          (* Collect D-class members, R-class IDs, and L-class IDs per D-class root *)
          val dBuckets : (int list * IntSet.set * IntSet.set) IntMap.map =
            let
              fun go (i, mp) =
                if i >= n then mp
                else
                  let
                    val root = findU i
                    val rc = Vector.sub (rOf, i)
                    val lc = Vector.sub (lOf, i)
                    val entry =
                      case IntMap.find (mp, root) of
                        NONE => ([i], IntSet.singleton rc, IntSet.singleton lc)
                      | SOME (xs, rs, ls) => (i :: xs, IntSet.add (rs, rc), IntSet.add (ls, lc))
                  in
                    go (i + 1, IntMap.insert (mp, root, entry))
                  end
            in
              go (0, IntMap.empty)
            end

          fun buildDClass (idxs : int list, rSet : IntSet.set, lSet : IntSet.set) : green_d_class =
            let
              val dElts = ListSort.sort cmpIntVec (List.map (fn i => Vector.sub (elements, i)) idxs)
              val dRep = List.hd dElts
              val dReg = List.exists isIdempotentElt dElts
              val dRClasses =
                ListSort.sort cmpGreenClass
                  (List.map (fn rc => Vector.sub (rVec, rc)) (IntSet.toList rSet))
              val dLClasses =
                ListSort.sort cmpGreenClass
                  (List.map (fn lc => Vector.sub (lVec, lc)) (IntSet.toList lSet))
              (* Pick an idempotent if regular so Schutzenberger uses fast group-H-class path *)
              val schutzRep =
                case List.find isIdempotentElt dElts of
                  SOME e => e
                | NONE => dRep
              val schutzIdx =
                case TransMap.find (#elemIndex s, schutzRep) of
                  SOME idx => idx | NONE => List.hd idxs
              val schutzHIdxs =
                case PairMap.find (hMap, (Vector.sub (rOf, schutzIdx), Vector.sub (lOf, schutzIdx))) of
                  SOME xs => xs | NONE => [schutzIdx]
              val schutzH = buildClassFromIndices (elements, schutzHIdxs)
              val schutzGrp = schutzenbergerFromHClass (bdg, s, schutzH)
            in
              {
                rep = dRep,
                lClasses = dLClasses,
                rClasses = dRClasses,
                hClassSize = List.length (#elements schutzH),
                isRegular = dReg,
                schutzenberger = schutzGrp
              }
            end

          val dClassList =
            ListSort.sort (fn (d1, d2) => cmpIntVec (#rep d1, #rep d2))
              (IntMap.foldl (fn (v, acc) => buildDClass v :: acc) [] dBuckets)
        in
          {
            lClasses = ListSort.sort cmpGreenClass (Vector.foldr (op ::) [] lVec),
            rClasses = ListSort.sort cmpGreenClass (Vector.foldr (op ::) [] rVec),
            hClasses = hClassList,
            dClasses = dClassList,
            jClasses = ListSort.sort cmpGreenClass (Vector.foldr (op ::) [] jVec)
          }
        end
    end

  fun dClass (bdg : budget) (s : trans_semigroup, x : trans_elt) : green_d_class =
    let
      val _ = requireMember ("FpSemigroup.dClass", s, x)
      val gs = greenRelations bdg s
      fun containsX (d : green_d_class) : bool =
        List.exists (fn rCls => List.exists (fn e => e = x) (#elements rCls)) (#rClasses d)
    in
      case List.find containsX (#dClasses gs) of
        SOME d => d
      | NONE => E.raiseError (E.Domain, "FpSemigroup.dClass", "element not found in any D-class")
    end

  fun eggboxMatrix (d : green_d_class) : bool vector vector =
    let
      val rVec = Vector.fromList (#rClasses d)
      val lVec = Vector.fromList (#lClasses d)
      val nr = Vector.length rVec
      val nl = Vector.length lVec
      val lIdemSets =
        Vector.map (fn lCls =>
          List.foldl
            (fn (e, st) => if isIdempotentElt e then TransSet.add (st, e) else st)
            TransSet.empty (#elements lCls))
          lVec
    in
      Vector.tabulate (nr, fn rIdx =>
        let
          val rElts = #elements (Vector.sub (rVec, rIdx))
        in
          Vector.tabulate (nl, fn lIdx =>
            let val lIdems = Vector.sub (lIdemSets, lIdx)
            in List.exists (fn e => TransSet.member (lIdems, e)) rElts end)
        end)
    end
end
