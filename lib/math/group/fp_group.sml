(* Finitely presented groups (Magma V2.30 Chapters `H79`-`H80`): presentations
   `<X | R>`, abelianization, Tietze simplification with exact word maps,
   Reidemeister-Schreier subgroup rewriting, direct and free products,
   quotients, and bounded semi-decidable order, triviality, and regular
   permutation representation procedures.

   Implements: FP_GROUP where type free_group = FreeGroup.t and type word = FreeGroup.word and type perm_group = PermGroup.t *)
structure FpGroup :>
  FP_GROUP
    where type free_group = FreeGroup.t
    and type word = FreeGroup.word
    and type perm_group = PermGroup.t =
struct
  structure E = MathError
  structure MM = MathMap
  structure FG = FreeGroup
  structure AG = AbelianGroup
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

  type free_group = FG.t
  type word = FG.word
  type perm_group = PG.t

  type t = {
    fg : FG.t,
    rels : word list
  }

  type tietze_result = {
    group : t,
    forward : word -> word,
    backward : word -> word
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  fun absInt (x : int) : int = if x < 0 then ~x else x

  fun validateWord (oper : string, fg : FG.t, w : word) : word =
    (FG.fromRaw (fg, FG.toRaw w))
    handle E.Error {kind, msg, ...} => E.raiseError (kind, oper, msg)

  fun validateRelators (oper : string, fg : FG.t, rs : word list) : word list =
    List.foldr
      (fn (r, acc) =>
        let
          val rv = validateWord (oper, fg, r)
        in
          if FG.isIdentity rv then acc else rv :: acc
        end)
      [] rs

  (* ---- Construction and inspection ---- *)

  fun make (fg : free_group, rels : word list) : t =
    {
      fg = fg,
      rels = validateRelators ("FpGroup.make", fg, rels)
    }

  fun fromRelators (numGens : int, rawRelators : int vector list) : t =
    let
      val fg =
        (FG.make numGens)
        handle E.Error {kind, msg, ...} => E.raiseError (kind, "FpGroup.fromRelators", msg)
      val rels =
        List.foldr
          (fn (raw, acc) =>
            let
              val w =
                (FG.fromRaw (fg, raw))
                handle E.Error {kind, msg, ...} =>
                  E.raiseError (kind, "FpGroup.fromRelators", msg)
            in
              if FG.isIdentity w then acc else w :: acc
            end)
          [] rawRelators
    in
      {fg = fg, rels = rels}
    end

  fun fromEquations (fg : free_group, eqns : (word * word) list) : t =
    let
      val rels =
        List.foldr
          (fn ((u, v), acc) =>
            let
              val uv = validateWord ("FpGroup.fromEquations", fg, u)
              val vv = validateWord ("FpGroup.fromEquations", fg, v)
              val r = FG.mul (uv, FG.inv vv)
            in
              if FG.isIdentity r then acc else r :: acc
            end)
          [] eqns
    in
      {fg = fg, rels = rels}
    end

  fun freeGroup (g : t) : free_group = #fg g

  fun numGenerators (g : t) : int = FG.rank (#fg g)

  fun generators (g : t) : word list = FG.generators (#fg g)

  fun relators (g : t) : word list = #rels g

  fun toString (g : t) : string =
    let
      val fg = #fg g
      val genNames = Vector.foldr (op ::) [] (FG.generatorNames fg)
      val genStr = String.concatWith ", " genNames
      val relStr =
        String.concatWith ", " (List.map (fn r => FG.toString (fg, r)) (#rels g))
    in
      "<" ^ genStr ^ " | " ^ relStr ^ ">"
    end

  (* ---- Abelianization ---- *)

  fun abelianInvariants (g : t) : AG.t =
    let
      val n = FG.rank (#fg g)
      val rows =
        Vector.fromList
          (List.map
            (fn r => Vector.tabulate (n, fn j => FG.exponentSum (r, j + 1)))
            (#rels g))
    in
      #group (AG.fromRelations (n, rows))
    end

  (* ---- Generators, relators, quotients, and products ---- *)

  fun shiftWord (offset : int, w : word) : int vector =
    Vector.map (fn x => if x > 0 then x + offset else x - offset) (FG.toRaw w)

  fun addGenerator (g : t, name : string, defWord : word) : t =
    let
      val fg = #fg g
      val defV = validateWord ("FpGroup.addGenerator", fg, defWord)
      val oldNames = Vector.foldr (op ::) [] (FG.generatorNames fg)
      val fg' =
        (FG.makeNamed (oldNames @ [name]))
        handle E.Error {kind, msg, ...} => E.raiseError (kind, "FpGroup.addGenerator", msg)
      val newGen = FG.generator (fg', FG.rank fg')
      val defInNew = FG.fromRaw (fg', FG.toRaw defV)
      val defRel = FG.mul (FG.inv newGen, defInNew)
      val oldRels = List.map (fn r => FG.fromRaw (fg', FG.toRaw r)) (#rels g)
    in
      {fg = fg', rels = oldRels @ [defRel]}
    end

  fun addRelators (g : t, extraRels : word list) : t =
    let
      val fg = #fg g
      val valid = validateRelators ("FpGroup.addRelators", fg, extraRels)
    in
      {fg = fg, rels = #rels g @ valid}
    end

  fun quotient (g : t, rels : word list) : {quot : t, hom : (word, word) MM.hom} =
    let
      val fg = #fg g
      val valid = validateRelators ("FpGroup.quotient", fg, rels)
      val q = {fg = fg, rels = #rels g @ valid}
      val m =
        MM.totalMap {
          domainName = toString g,
          codomainName = toString q,
          apply = fn w => validateWord ("FpGroup.quotient.hom", fg, w),
          preimageOpt = SOME (fn w => SOME (validateWord ("FpGroup.quotient.preimage", fg, w)))
        }
      val h =
        MM.makeHom {
          kind = MM.GroupHom,
          map = m,
          isInjectiveOpt = if List.null valid then SOME true else NONE,
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME valid,
          imageGensOpt = SOME (FG.generators fg)
        }
    in
      {quot = q, hom = h}
    end

  fun mergeFreeGroups (fg1 : FG.t, fg2 : FG.t) : FG.t =
    let
      val n1 = FG.rank fg1
      val n2 = FG.rank fg2
      val names1 = Vector.foldr (op ::) [] (FG.generatorNames fg1)
      val names2 = Vector.foldr (op ::) [] (FG.generatorNames fg2)
      val allNames = names1 @ names2
      fun allDistinct ([], _) = true
        | allDistinct (s :: rest, seen) =
            if StringSet.member (seen, s) then false
            else allDistinct (rest, StringSet.add (seen, s))
    in
      if allDistinct (allNames, StringSet.empty) then
        FG.makeNamed allNames
      else
        FG.make (n1 + n2)
    end

  fun freeProduct (g1 : t, g2 : t) : t =
    let
      val n1 = FG.rank (#fg g1)
      val fg = mergeFreeGroups (#fg g1, #fg g2)
      val rels1 = List.map (fn r => FG.fromRaw (fg, FG.toRaw r)) (#rels g1)
      val rels2 = List.map (fn r => FG.fromRaw (fg, shiftWord (n1, r))) (#rels g2)
    in
      {fg = fg, rels = rels1 @ rels2}
    end

  fun directProduct (g1 : t, g2 : t) : t =
    let
      val n1 = FG.rank (#fg g1)
      val n2 = FG.rank (#fg g2)
      val fg = mergeFreeGroups (#fg g1, #fg g2)
      val rels1 = List.map (fn r => FG.fromRaw (fg, FG.toRaw r)) (#rels g1)
      val rels2 = List.map (fn r => FG.fromRaw (fg, shiftWord (n1, r))) (#rels g2)
      fun makeComm (i, j, acc) =
        if i > n1 then List.rev acc
        else if j > n2 then makeComm (i + 1, 1, acc)
        else
          let
            val gi = FG.generator (fg, i)
            val gj = FG.generator (fg, n1 + j)
            val comm = FG.commutator (gi, gj)
          in
            makeComm (i, j + 1, comm :: acc)
          end
    in
      {fg = fg, rels = rels1 @ rels2 @ makeComm (1, 1, [])}
    end

  (* ---- Tietze simplification with exact forward / backward word maps ---- *)

  fun letterKey (x : int) : int =
    if x > 0 then 2 * x - 1 else 2 * (~x)

  fun cmpRawShortLex (u : int vector, v : int vector) : order =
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
                case Int.compare (letterKey (Vector.sub (u, i)), letterKey (Vector.sub (v, i))) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun rotateRaw (v : int vector, shift : int) : int vector =
    let
      val n = Vector.length v
    in
      Vector.tabulate (n, fn i => Vector.sub (v, (i + shift) mod n))
    end

  fun invertRaw (v : int vector) : int vector =
    let
      val n = Vector.length v
    in
      Vector.tabulate (n, fn i => ~(Vector.sub (v, n - 1 - i)))
    end

  fun reduceRaw (v : int vector) : int vector =
    let
      val n = Vector.length v
      fun go (i, stk) =
        if i >= n then Vector.fromList (List.rev stk)
        else
          let
            val x = Vector.sub (v, i)
          in
            case stk of
              top :: rest =>
                if top + x = 0 then go (i + 1, rest)
                else go (i + 1, x :: stk)
            | [] => go (i + 1, [x])
          end
    in
      go (0, [])
    end

  fun cyclicReduceRaw (v : int vector) : int vector =
    let
      val r = reduceRaw v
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

  fun canonicalCyclicRelator (v : int vector) : int vector =
    let
      val r = cyclicReduceRaw v
      val n = Vector.length r
    in
      if n = 0 then r
      else
        let
          val ir = invertRaw r
          fun bestShift (src, i, best) =
            if i >= n then best
            else
              let
                val cand = rotateRaw (src, i)
              in
                case cmpRawShortLex (cand, best) of
                  LESS => bestShift (src, i + 1, cand)
                | _ => bestShift (src, i + 1, best)
              end
          val b1 = bestShift (r, 1, r)
        in
          bestShift (ir, 0, b1)
        end
    end

  fun normalizeRelators (rs : int vector list) : int vector list =
    let
      val mapped =
        List.foldl
          (fn (r, acc) =>
            let val c = canonicalCyclicRelator r
            in if Vector.length c = 0 then acc else c :: acc end)
          [] rs
    in
      ListSort.sortUnique cmpRawShortLex mapped
    end

  fun substAndRenumberRaw (elimGen : int, subWord : int vector, w : int vector) : int vector =
    let
      val subInv = invertRaw subWord
      fun ren x =
        let
          val ax = absInt x
          val ax' = if ax > elimGen then ax - 1 else ax
        in
          if x > 0 then ax' else ~ax'
        end
      val subRen = Vector.map ren subWord
      val subInvRen = Vector.map ren subInv
      val len = Vector.length w
      fun pushVec (v : int vector, stk : int list) : int list =
        let
          val lv = Vector.length v
          fun go (i, s) =
            if i >= lv then s
            else
              let val x = Vector.sub (v, i)
              in
                case s of
                  top :: rest => if top + x = 0 then go (i + 1, rest) else go (i + 1, x :: s)
                | [] => go (i + 1, [x])
              end
        in
          go (0, stk)
        end
      fun loop (i, stk) =
        if i >= len then Vector.fromList (List.rev stk)
        else
          let
            val x = Vector.sub (w, i)
          in
            if x = elimGen then loop (i + 1, pushVec (subRen, stk))
            else if x = ~elimGen then loop (i + 1, pushVec (subInvRen, stk))
            else
              let
                val y = ren x
              in
                case stk of
                  top :: rest =>
                    if top + y = 0 then loop (i + 1, rest)
                    else loop (i + 1, y :: stk)
                | [] => loop (i + 1, [y])
              end
          end
    in
      loop (0, [])
    end

  fun countGenInWord (gen : int, w : int vector) : int * int =
    let
      val len = Vector.length w
      fun go (i, cnt, pos) =
        if i >= len then (cnt, pos)
        else if absInt (Vector.sub (w, i)) = gen then go (i + 1, cnt + 1, i)
        else go (i + 1, cnt, pos)
    in
      go (0, 0, ~1)
    end

  fun totalGenOccurrences (gen : int, rs : int vector list) : int =
    List.foldl (fn (r, acc) => acc + #1 (countGenInWord (gen, r))) 0 rs

  fun totalRelLength (rs : int vector list) : int =
    List.foldl (fn (r, acc) => acc + Vector.length r) 0 rs

  fun findElimination (curRank : int, rs : int vector list) : (int * int vector * int vector list) option =
    let
      val totalLen = totalRelLength rs
      val maxNewLen = Int.max (2 * totalLen + 32, 128)

      (* Extract substitution word for generator k occurring once at position pos in relator r *)
      fun extractDef (r : int vector, pos : int) : int vector =
        let
          val rot = rotateRaw (r, pos)
          val first = Vector.sub (rot, 0)
          val rest = Vector.tabulate (Vector.length rot - 1, fn i => Vector.sub (rot, i + 1))
        in
          if first > 0 then invertRaw rest else rest
        end

      (* Priority 1: length-1 relators *)
      fun findLen1 ([], _) = NONE
        | findLen1 (r :: rest, prefix) =
            if Vector.length r = 1 then
              SOME (absInt (Vector.sub (r, 0)), Vector.fromList [], List.rev prefix @ rest)
            else
              findLen1 (rest, r :: prefix)

      (* Priority 2: best isolated-occurrence elimination minimizing growth *)
      fun findIsolated ([], _, best) = best
        | findIsolated (r :: rest, prefix, best) =
            let
              val lr = Vector.length r
              val others = List.rev prefix @ rest
              fun tryGen (k, curBest) =
                if k > curRank then curBest
                else
                  let
                    val (cnt, pos) = countGenInWord (k, r)
                  in
                    if cnt <> 1 then tryGen (k + 1, curBest)
                    else
                      let
                        val defLen = lr - 1
                        val otherOcc = totalGenOccurrences (k, others)
                        val estDelta = otherOcc * (defLen - 1) - lr
                        val allow =
                          defLen <= 1 orelse otherOcc = 0
                          orelse (estDelta <= 12 andalso totalLen + estDelta <= maxNewLen)
                      in
                        if not allow then tryGen (k + 1, curBest)
                        else
                          case curBest of
                            NONE => tryGen (k + 1, SOME (estDelta, k, extractDef (r, pos), others))
                          | SOME (bestD, _, _, _) =>
                              if estDelta < bestD then
                                tryGen (k + 1, SOME (estDelta, k, extractDef (r, pos), others))
                              else
                                tryGen (k + 1, curBest)
                      end
                  end
              val nextBest = tryGen (1, best)
            in
              findIsolated (rest, r :: prefix, nextBest)
            end
    in
      case findLen1 (rs, []) of
        SOME res => SOME res
      | NONE =>
          (case findIsolated (rs, [], NONE) of
             NONE => NONE
           | SOME (_, k, subW, others) => SOME (k, subW, others))
    end

  (* Cyclic substring reduction: replace any subword of r matching > half of a shorter relator s. *)
  fun reduceOneByShort (r : int vector, s : int vector) : int vector option =
    let
      val lr = Vector.length r
      val ls = Vector.length s
      val need = (ls div 2) + 1
    in
      if ls < 2 orelse lr < need then NONE
      else
        let
          val is = invertRaw s
          fun matchAt (srcS : int vector, shiftS : int, posR : int) : int =
            let
              fun go k =
                if k >= ls orelse k >= lr then k
                else if Vector.sub (r, (posR + k) mod lr) = Vector.sub (srcS, (shiftS + k) mod ls) then
                  go (k + 1)
                else k
            in
              go 0
            end

          fun tryShifts (srcS : int vector, shiftS : int, posR : int) : int vector option =
            if posR >= lr then NONE
            else if shiftS >= ls then tryShifts (srcS, 0, posR + 1)
            else
              let
                val matched = matchAt (srcS, shiftS, posR)
              in
                if matched >= need then
                  let
                    (* r rotated to posR starts with matched letters of srcS rotated to shiftS;
                       replace those matched letters with the inverse of the remaining (ls - matched) letters of srcS. *)
                    val remLen = ls - matched
                    val repl =
                      Vector.tabulate (remLen, fn i =>
                        ~(Vector.sub (srcS, (shiftS + ls - 1 - i) mod ls)))
                    val keepLen = lr - matched
                    val newR =
                      Vector.tabulate (remLen + keepLen, fn i =>
                        if i < remLen then Vector.sub (repl, i)
                        else Vector.sub (r, (posR + matched + (i - remLen)) mod lr))
                  in
                    SOME (cyclicReduceRaw newR)
                  end
                else
                  tryShifts (srcS, shiftS + 1, posR)
              end
        in
          case tryShifts (s, 0, 0) of
            SOME v => SOME v
          | NONE => tryShifts (is, 0, 0)
        end
    end

  fun substringReducePass (rs : int vector list) : int vector list * bool =
    let
      val arr = Array.fromList rs
      val m = Array.length arr
      (* Strictly sequential Tietze move: reduce r_i using a current other relator r_j
         and immediately update arr[i] in place before touching any other relator,
         so we never simultaneously reduce r_i by r_j and r_j by r_i. *)
      fun tryReduceOne (i : int, j : int) : bool =
        if j >= m then false
        else if j = i then tryReduceOne (i, j + 1)
        else
          let
            val ri = Array.sub (arr, i)
            val rj = Array.sub (arr, j)
          in
            if Vector.length ri = 0 orelse Vector.length rj = 0
               orelse Vector.length rj > Vector.length ri then
              tryReduceOne (i, j + 1)
            else
              case reduceOneByShort (ri, rj) of
                SOME ri' =>
                  (Array.update (arr, i, ri');
                   true)
              | NONE => tryReduceOne (i, j + 1)
          end
      fun loop (i, changed) =
        if i >= m then
          (normalizeRelators (Array.foldr (op ::) [] arr), changed)
        else
          let
            val ch = tryReduceOne (i, 0)
          in
            loop (i + 1, changed orelse ch)
          end
    in
      loop (0, false)
    end

  fun dropIndex (idx : int, xs : 'a list) : 'a list =
    let
      fun go (_, [], acc) = List.rev acc
        | go (i, x :: rest, acc) =
            if i = idx then List.rev acc @ rest
            else go (i + 1, rest, x :: acc)
    in
      go (0, xs, [])
    end

  fun simplify (bdg : budget) (g : t) : tietze_result =
    let
      val origFg = #fg g
      val origRank = FG.rank origFg
      val origNames = Vector.foldr (op ::) [] (FG.generatorNames origFg)
      val maxIters = Int.max (1, #maxIters (#math bdg))
      val initFwd = Vector.tabulate (origRank, fn i => Vector.fromList [i + 1])
      val initBwd = List.tabulate (origRank, fn i => Vector.fromList [i + 1])
      val initRels = normalizeRelators (List.map FG.toRaw (#rels g))

      fun step (rank : int, names : string list, rels : int vector list,
                fwd : int vector vector, bwd : int vector list, iters : int) =
        if iters >= maxIters then
          (rank, names, rels, fwd, bwd)
        else
          case findElimination (rank, rels) of
            SOME (elimGen, subWord, remainingRels) =>
              let
                val rels' =
                  normalizeRelators
                    (List.map (fn r => substAndRenumberRaw (elimGen, subWord, r)) remainingRels)
                val fwd' =
                  Vector.map (fn w => substAndRenumberRaw (elimGen, subWord, w)) fwd
                val bwd' = dropIndex (elimGen - 1, bwd)
                val names' = dropIndex (elimGen - 1, names)
              in
                step (rank - 1, names', rels', fwd', bwd', iters + 1)
              end
          | NONE =>
              let
                val (rels', changed) = substringReducePass rels
              in
                if changed then
                  step (rank, names, rels', fwd, bwd, iters + 1)
                else
                  (rank, names, rels, fwd, bwd)
              end

      val (finalRank, finalNames, finalRelsRaw, finalFwdRaw, finalBwdRaw) =
        step (origRank, origNames, initRels, initFwd, initBwd, 0)
      val finalFg =
        if finalRank = 0 then FG.make 0
        else FG.makeNamed finalNames
      val finalRels = List.map (fn r => FG.fromRaw (finalFg, r)) finalRelsRaw
      val finalGroup : t = {fg = finalFg, rels = finalRels}
      val fwdWords = Vector.map (fn r => FG.fromRaw (finalFg, r)) finalFwdRaw
      val bwdWords = Vector.fromList (List.map (fn r => FG.fromRaw (origFg, r)) finalBwdRaw)
      val finalCtx = FG.groupCtx finalFg
      val origCtx = FG.groupCtx origFg

      fun forward (w : word) : word =
        let
          val wv = validateWord ("FpGroup.simplify.forward", origFg, w)
        in
          FG.evalIn finalCtx (wv, fwdWords)
        end

      fun backward (w : word) : word =
        let
          val wv = validateWord ("FpGroup.simplify.backward", finalFg, w)
        in
          FG.evalIn origCtx (wv, bwdWords)
        end
    in
      {group = finalGroup, forward = forward, backward = backward}
    end

  (* ---- Internal bounded Todd-Coxeter coset enumeration (HLT + coincidence) ---- *)

  type tc_table = {
    numCosets : int,
    numGens : int,
    image : int vector vector,
    invImage : int vector vector
  }

  fun letterToCol (x : int) : int =
    if x > 0 then 2 * (x - 1) else 2 * (~x - 1) + 1

  fun invCol (c : int) : int =
    if c mod 2 = 0 then c + 1 else c - 1

  fun wordToCols (w : word) : int vector =
    Vector.map letterToCol (FG.toRaw w)

  fun runInternalTC (bdg : budget, g : t, subGens : word list) : (tc_table, int) E.decision =
    let
      val fg = #fg g
      val n = FG.rank fg
      val maxC = #maxCosets bdg
      val () = List.app (fn h => ignore (validateWord ("FpGroup.toddCoxeter", fg, h))) subGens
    in
      if maxC < 1 then
        E.Undetermined {reason = "maxCosets budget must be >= 1", partial = 0}
      else if n = 0 then
        E.Decided {
          numCosets = 1,
          numGens = 0,
          image = Vector.fromList [Vector.fromList []],
          invImage = Vector.fromList [Vector.fromList []]
        }
      else
        let
          val cols = 2 * n
          val relCols =
            List.map (fn r => Vector.map letterToCol (cyclicReduceRaw (FG.toRaw r)))
              (List.filter (fn r => not (FG.isIdentity r)) (#rels g))
          val subCols =
            List.map wordToCols (List.filter (fn h => not (FG.isIdentity h)) subGens)
          val maxTotalDefs = Int.max (4 * maxC, maxC + 1024)

          val initCap = Int.min (Int.max (64, Int.min (maxC + 1, 256)), maxTotalDefs + 1)
          (* Mutable local arrays inside this call only; zero refs or escaped state. *)
          val stateArr = Array.array (5, 0)
          (* stateArr indices: 0=cap, 1=nextId, 2=active, 3=totalDefs, 4=aborted *)
          val () = Array.update (stateArr, 0, initCap)
          val () = Array.update (stateArr, 1, 1)
          val () = Array.update (stateArr, 2, 1)
          val () = Array.update (stateArr, 3, 1)

          val tblBox = Array.array (1, Array.array (initCap * cols, ~1))
          val parBox = Array.array (1, Array.tabulate (initCap, fn i => i))

          fun getT (c, col) = Array.sub (Array.sub (tblBox, 0), c * cols + col)
          fun setT (c, col, v) = Array.update (Array.sub (tblBox, 0), c * cols + col, v)
          fun getPar c = Array.sub (Array.sub (parBox, 0), c)
          fun setPar (c, v) = Array.update (Array.sub (parBox, 0), c, v)

          fun findRep c =
            let
              val p = getPar c
            in
              if p = c then c
              else
                let
                  val r = findRep p
                  val () = setPar (c, r)
                in
                  r
                end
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
                  val newT = Array.tabulate (newCap * cols, fn idx =>
                    if idx < cap * cols then Array.sub (oldT, idx) else ~1)
                  val newP = Array.tabulate (newCap, fn i =>
                    if i < cap then Array.sub (oldP, i) else i)
                  val () = Array.update (tblBox, 0, newT)
                  val () = Array.update (parBox, 0, newP)
                  val () = Array.update (stateArr, 0, newCap)
                in
                  true
                end
            end

          fun defineCoset () : int option =
            if not (growIfNeeded ()) then
              (Array.update (stateArr, 4, 1); NONE)
            else
              let
                val d = Array.sub (stateArr, 1)
                val () = Array.update (stateArr, 1, d + 1)
                val () = Array.update (stateArr, 2, Array.sub (stateArr, 2) + 1)
                val () = Array.update (stateArr, 3, Array.sub (stateArr, 3) + 1)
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
                  fun scanCol (x, qa) =
                    if x >= cols then qa
                    else
                      let
                        val delta = getT (gamma, x)
                      in
                        if delta = ~1 then scanCol (x + 1, qa)
                        else
                          let
                            val ix = invCol x
                            val () = setT (gamma, x, ~1)
                            val () = setT (delta, ix, ~1)
                            val mu = findRep gamma
                            val nu = findRep delta
                            val tMu = getT (mu, x)
                          in
                            if tMu <> ~1 then
                              scanCol (x + 1, merge (tMu, nu, qa))
                            else
                              let
                                val tNu = getT (nu, ix)
                              in
                                if tNu <> ~1 then
                                  scanCol (x + 1, merge (tNu, mu, qa))
                                else
                                  (setT (mu, x, nu);
                                   setT (nu, ix, mu);
                                   scanCol (x + 1, qa))
                              end
                          end
                      end
                  val q2 = scanCol (0, q1)
                in
                  processCoincidences q2
                end

          fun scanAndFill (startC : int, w : int vector) : bool =
            let
              val len = Vector.length w
              fun loop (c0 : int) : bool =
                if len = 0 then true
                else
                  let
                    fun fwd (i, f) =
                      if i >= len then (i, f)
                      else
                        let val nxt = getT (f, Vector.sub (w, i))
                        in if nxt = ~1 then (i, f) else fwd (i + 1, nxt) end
                    val (i, f) = fwd (0, c0)
                  in
                    if i = len then
                      if f <> c0 then
                        (processCoincidences (merge (f, c0, Queue.empty)); true)
                      else true
                    else
                      let
                        fun bwd (j, b) =
                          if j < i then (j, b)
                          else
                            let val nxt = getT (b, invCol (Vector.sub (w, j)))
                            in if nxt = ~1 then (j, b) else bwd (j - 1, nxt) end
                        val (j, b) = bwd (len - 1, c0)
                      in
                        if j < i then
                          (processCoincidences (merge (f, b, Queue.empty)); true)
                        else if j = i then
                          let
                            val col = Vector.sub (w, i)
                            val () = setT (f, col, b)
                            val () = setT (b, invCol col, f)
                          in
                            true
                          end
                        else
                          case defineCoset () of
                            NONE => false
                          | SOME d =>
                              let
                                val col = Vector.sub (w, i)
                                val () = setT (f, col, d)
                                val () = setT (d, invCol col, f)
                              in
                                loop (findRep c0)
                              end
                      end
                  end
            in
              loop (findRep startC)
            end

          fun scanAllSub [] = true
            | scanAllSub (h :: rest) =
                scanAndFill (0, h) andalso scanAllSub rest

          fun scanRelsAt (c : int, []) = true
            | scanRelsAt (c, r :: rest) =
                if not (isLive c) then true
                else scanAndFill (c, r) andalso scanRelsAt (c, rest)

          fun closeRow (c : int, col : int) : bool =
            if col >= cols orelse not (isLive c) then true
            else if getT (c, col) <> ~1 then closeRow (c, col + 1)
            else
              case defineCoset () of
                NONE => false
              | SOME d =>
                  (setT (c, col, d);
                   setT (d, invCol col, c);
                   closeRow (c, col + 1))

          fun mainLoop c =
            if c >= Array.sub (stateArr, 1) then true
            else if not (isLive c) then mainLoop (c + 1)
            else if not (scanRelsAt (c, relCols)) then false
            else if not (closeRow (c, 0)) then false
            else mainLoop (c + 1)

          val ok = scanAllSub subCols andalso mainLoop 0
        in
          if not ok orelse Array.sub (stateArr, 4) <> 0 then
            E.Undetermined
              {reason = "coset enumeration exceeded maxCosets budget ("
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
              val numC = assign (0, 0)
              val liveIds = Array.array (numC, 0)
              fun fillLive c =
                if c >= nextId then ()
                else
                  let val ni = Array.sub (remap, c)
                  in
                    if ni >= 0 then Array.update (liveIds, ni, c) else ();
                    fillLive (c + 1)
                  end
              val () = fillLive 0
              val img =
                Vector.tabulate (numC, fn i =>
                  let val oldC = Array.sub (liveIds, i)
                  in Vector.tabulate (n, fn gIdx =>
                       Array.sub (remap, findRep (getT (oldC, 2 * gIdx))))
                  end)
              val invImg =
                Vector.tabulate (numC, fn i =>
                  let val oldC = Array.sub (liveIds, i)
                  in Vector.tabulate (n, fn gIdx =>
                       Array.sub (remap, findRep (getT (oldC, 2 * gIdx + 1))))
                  end)
            in
              E.Decided {
                numCosets = numC,
                numGens = n,
                image = img,
                invImage = invImg
              }
            end
        end
    end

  fun traceInternal (tbl : tc_table, startC : int, w : word) : int option =
    let
      val m = #numCosets tbl
      val n = #numGens tbl
      val raw = FG.toRaw w
      val len = Vector.length raw
      fun go (i, c) =
        if i >= len then SOME c
        else
          let
            val x = Vector.sub (raw, i)
          in
            if x > 0 andalso x <= n then
              let val nxt = Vector.sub (Vector.sub (#image tbl, c), x - 1)
              in if nxt < 0 then NONE else go (i + 1, nxt) end
            else if x < 0 andalso ~x <= n then
              let val nxt = Vector.sub (Vector.sub (#invImage tbl, c), ~x - 1)
              in if nxt < 0 then NONE else go (i + 1, nxt) end
            else NONE
          end
    in
      if startC < 0 orelse startC >= m then NONE
      else go (0, startC)
    end

  (* BFS Schreier transversal and tree-edge mask from coset 0. *)
  fun schreierTree (fg : FG.t, tbl : tc_table) : {
    reps : word vector,
    isTreeEdge : bool vector vector
  } =
    let
      val m = #numCosets tbl
      val n = #numGens tbl
      val visited = Array.array (m, false)
      val repsArr = Array.array (m, FG.identity fg)
      val treeArr = Array.tabulate (m, fn _ => Array.array (n, false))
      val () = Array.update (visited, 0, true)

      fun bfs q =
        case Queue.dequeue q of
          NONE => ()
        | SOME (c, q1) =>
            let
              val repC = Array.sub (repsArr, c)
              fun scanG (gIdx, qa) =
                if gIdx >= n then qa
                else
                  let
                    val d1 = Vector.sub (Vector.sub (#image tbl, c), gIdx)
                    val qa1 =
                      if not (Array.sub (visited, d1)) then
                        (Array.update (visited, d1, true);
                         Array.update (repsArr, d1,
                           FG.mul (repC, FG.generator (fg, gIdx + 1)));
                         Array.update (Array.sub (treeArr, c), gIdx, true);
                         Queue.enqueue (qa, d1))
                      else qa
                    val d2 = Vector.sub (Vector.sub (#invImage tbl, c), gIdx)
                    val qa2 =
                      if not (Array.sub (visited, d2)) then
                        (Array.update (visited, d2, true);
                         Array.update (repsArr, d2,
                           FG.mul (repC, FG.inv (FG.generator (fg, gIdx + 1))));
                         (* Reverse of d2 --(+g)--> c is c --(~g)--> d2 *)
                         Array.update (Array.sub (treeArr, d2), gIdx, true);
                         Queue.enqueue (qa1, d2))
                      else qa1
                  in
                    scanG (gIdx + 1, qa2)
                  end
              val q2 = scanG (0, q1)
            in
              bfs q2
            end

      val () = bfs (Queue.enqueue (Queue.empty, 0))
    in
      {
        reps = Vector.tabulate (m, fn i => Array.sub (repsArr, i)),
        isTreeEdge = Vector.tabulate (m, fn c =>
          Vector.tabulate (n, fn gIdx => Array.sub (Array.sub (treeArr, c), gIdx)))
      }
    end

  (* ---- Reidemeister-Schreier subgroup rewriting ---- *)

  fun rewriteSubgroup (bdg : budget) (g : t, subGens : word list) : (tietze_result, int) E.decision =
    let
      val fg = #fg g
      val validSub = List.map (fn h => validateWord ("FpGroup.rewriteSubgroup", fg, h)) subGens
    in
      case runInternalTC (bdg, g, validSub) of
        E.Undetermined u => E.Undetermined u
      | E.Decided tbl =>
          let
            val m = #numCosets tbl
            val n = #numGens tbl
            val {reps, isTreeEdge} = schreierTree (fg, tbl)
            val genIdArr = Array.tabulate (m, fn _ => Array.array (n, 0))

            fun assignIds (c, gIdx, nextId, wordsAcc) =
              if c >= m then (nextId - 1, Vector.fromList (List.rev wordsAcc))
              else if gIdx >= n then assignIds (c + 1, 0, nextId, wordsAcc)
              else if Vector.sub (Vector.sub (isTreeEdge, c), gIdx) then
                assignIds (c, gIdx + 1, nextId, wordsAcc)
              else
                let
                  val d = Vector.sub (Vector.sub (#image tbl, c), gIdx)
                  val sWord =
                    FG.mul (FG.mul (Vector.sub (reps, c), FG.generator (fg, gIdx + 1)),
                            FG.inv (Vector.sub (reps, d)))
                  val () = Array.update (Array.sub (genIdArr, c), gIdx, nextId)
                in
                  assignIds (c, gIdx + 1, nextId + 1, sWord :: wordsAcc)
                end

            val (numSchreier, schreierWords) = assignIds (0, 0, 1, [])
            val hRawFg = FG.make numSchreier

            (* Reidemeister rewriting function tau(startCoset, w) *)
            fun tau (startC : int, w : word) : word =
              let
                val raw = FG.toRaw w
                val len = Vector.length raw
                fun walk (i, c, acc) =
                  if i >= len then FG.fromRaw (hRawFg, Vector.fromList (List.rev acc))
                  else
                    let
                      val x = Vector.sub (raw, i)
                    in
                      if x > 0 then
                        let
                          val gIdx = x - 1
                          val nxt = Vector.sub (Vector.sub (#image tbl, c), gIdx)
                          val sid = Array.sub (Array.sub (genIdArr, c), gIdx)
                        in
                          if sid = 0 then walk (i + 1, nxt, acc)
                          else walk (i + 1, nxt, sid :: acc)
                        end
                      else
                        let
                          val gIdx = ~x - 1
                          val nxt = Vector.sub (Vector.sub (#invImage tbl, c), gIdx)
                          val sid = Array.sub (Array.sub (genIdArr, nxt), gIdx)
                        in
                          if sid = 0 then walk (i + 1, nxt, acc)
                          else walk (i + 1, nxt, (~sid) :: acc)
                        end
                    end
              in
                walk (0, startC, [])
              end

            val rawRels =
              let
                fun collectC (c, acc) =
                  if c >= m then List.rev acc
                  else
                    let
                      val acc' =
                        List.foldl
                          (fn (r, a) =>
                            let val tr = tau (c, r)
                            in if FG.isIdentity tr then a else tr :: a end)
                          acc (#rels g)
                    in
                      collectC (c + 1, acc')
                    end
              in
                collectC (0, [])
              end

            val hRaw : t = {fg = hRawFg, rels = rawRels}
            val simp = simplify bdg hRaw
            val gCtx = FG.groupCtx fg

            fun forward (w : word) : word =
              let
                val wv = validateWord ("FpGroup.rewriteSubgroup.forward", fg, w)
              in
                case traceInternal (tbl, 0, wv) of
                  SOME 0 => (#forward simp) (tau (0, wv))
                | _ =>
                    E.raiseError
                      (E.Domain, "FpGroup.rewriteSubgroup.forward",
                       "word does not belong to the finite-index subgroup")
              end

            fun backward (u : word) : word =
              let
                val uRaw = (#backward simp) u
              in
                FG.evalIn gCtx (uRaw, schreierWords)
              end
          in
            E.Decided {
              group = #group simp,
              forward = forward,
              backward = backward
            }
          end
    end

  (* ---- Semi-decidable triviality, order, and regular permutation rep ---- *)

  fun isTrivial (bdg : budget) (g : t) : (bool, string) E.decision =
    let
      val ab = abelianInvariants g
    in
      if AG.freeRank ab > 0 orelse not (List.null (AG.invariants ab)) then
        E.Decided false
      else
        let
          val simp = #group (simplify bdg g)
        in
          if numGenerators simp = 0 then
            E.Decided true
          else
            case runInternalTC (bdg, simp, []) of
              E.Decided tbl => E.Decided (#numCosets tbl = 1)
            | E.Undetermined {reason, ...} =>
                E.Undetermined {reason = reason, partial = toString simp}
        end
    end

  fun order (bdg : budget) (g : t) : (IntInf.int, int) E.decision =
    case runInternalTC (bdg, g, []) of
      E.Undetermined u => E.Undetermined u
    | E.Decided tbl => E.Decided (IntInf.fromInt (#numCosets tbl))

  fun toPermGroup (bdg : budget) (g : t) : ({group : perm_group, hom : (word, Perm.t) MM.hom}, int) E.decision =
    case runInternalTC (bdg, g, []) of
      E.Undetermined u => E.Undetermined u
    | E.Decided tbl =>
        let
          val fg = #fg g
          val m = #numCosets tbl
          val n = #numGens tbl
          val genPerms =
            Vector.tabulate (n, fn gIdx =>
              Perm.fromImages (Vector.tabulate (m, fn c =>
                Vector.sub (Vector.sub (#image tbl, c), gIdx) + 1)))
          val genPermList = Vector.foldr (op ::) [] genPerms
          val pg = PG.fromGens bdg (m, genPermList)
          val {reps, ...} = schreierTree (fg, tbl)
          val pCtx = Perm.groupCtx m

          fun applyHom (w : word) : Perm.t =
            let
              val wv = validateWord ("FpGroup.toPermGroup.hom", fg, w)
            in
              FG.evalIn pCtx (wv, genPerms)
            end

          fun preimageHom (p : Perm.t) : word option =
            if Perm.degree p <> m orelse not (PG.member (pg, p)) then NONE
            else SOME (Vector.sub (reps, Perm.apply (p, 1) - 1))

          val mp =
            MM.totalMap {
              domainName = toString g,
              codomainName = "PermGroup(" ^ Int.toString m ^ ")",
              apply = applyHom,
              preimageOpt = SOME preimageHom
            }
          val h =
            MM.makeHom {
              kind = MM.GroupHom,
              map = mp,
              isInjectiveOpt = SOME true,
              isSurjectiveOpt = SOME true,
              kernelGensOpt = SOME [],
              imageGensOpt = SOME genPermList
            }
        in
          E.Decided {group = pg, hom = h}
        end
end
