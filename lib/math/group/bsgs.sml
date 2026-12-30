(* Base and Strong Generating Set (BSGS) engine (`H65`) for finite right-action
   permutation groups on `{1, ..., n}` with deterministic Schreier-Sims,
   randomized Schreier-Sims with shallow Schreier trees, exact Sims verification,
   conjugation + cyclic base-swap base change, exact sifting, and uniform random
   sampling.

   Implements: BSGS *)
structure Bsgs :> BSGS =
struct
  type budget = GroupBudget.t

  type random_opts = {
    degree : int,
    gens : Perm.t list,
    knownOrderOpt : IntInf.int option,
    baseHint : int list
  }

  type sift_result = {
    remainder : Perm.t,
    word : Perm.t list
  }

  (* Single stabilizer chain level:
     `parent[p - 1] = 0` if `p` not in orbit;
     `parent[p - 1] = ~1` if `p = basePt`;
     `parent[p - 1] = prevPt` with `prevPt^(edge[p - 1]) = p`. *)
  type level = {
    basePt : int,
    gens : Perm.t list,
    orbit : int vector,
    parent : int vector,
    edge : Perm.t option vector
  }

  type t = {
    degree : int,
    levels : level vector
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  fun comparePerm (a : Perm.t, b : Perm.t) : order =
    let
      val va = Perm.toImages a
      val vb = Perm.toImages b
      val na = Vector.length va
      val nb = Vector.length vb
    in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun go i =
              if i >= na then EQUAL
              else
                case Int.compare (Vector.sub (va, i), Vector.sub (vb, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun dedupNonIdPerms (gens : Perm.t list) : Perm.t list =
    let
      val nonId = List.filter (fn p => not (Perm.isIdentity p)) gens
    in
      ListSort.sortUnique comparePerm nonId
    end

  fun validateDegreeAndGens (oper : string, n : int, gens : Perm.t list) : unit =
    let
      val () =
        if n < 0 then
          MathError.raiseError
            (MathError.Domain, oper, "degree must be >= 0, got " ^ Int.toString n)
        else ()
      fun check [] = ()
        | check (g :: gs) =
            if Perm.degree g <> n then
              MathError.raiseError
                (MathError.DimensionMismatch, oper,
                 "generator degree " ^ Int.toString (Perm.degree g)
                 ^ " does not match expected degree " ^ Int.toString n)
            else check gs
    in
      check gens
    end

  fun firstMoved (p : Perm.t) : int option =
    let
      val v = Perm.toImages p
      val n = Vector.length v
      fun go i =
        if i >= n then NONE
        else if Vector.sub (v, i) <> i + 1 then SOME (i + 1)
        else go (i + 1)
    in
      go 0
    end

  (* Build a BFS Schreier tree for `basePt` under `gens` (with optional shallow shortcut edges). *)
  fun buildLevel (n : int, basePt : int, gens : Perm.t list, shallow : bool) : level =
    let
      val cleanGens = dedupNonIdPerms gens
      (* For shallow Schreier trees, add power/product shortcut edges to tree BFS only
         (kept separate from stored strong generators `cleanGens`). *)
      val treeEdges =
        if not shallow orelse List.null cleanGens then cleanGens
        else
          let
            val invs = List.map Perm.inv cleanGens
            val sqs = List.map (fn g => Perm.compose (g, g)) cleanGens
            val p4s = List.map (fn g => Perm.compose (g, g)) sqs
          in
            dedupNonIdPerms (cleanGens @ invs @ sqs @ p4s)
          end
      val parentArr = Array.array (n, 0)
      val edgeArr : Perm.t option array = Array.array (n, NONE)
      val orbArr = Array.array (n, 0)
      val () = Array.update (parentArr, basePt - 1, ~1)
      val () = Array.update (orbArr, 0, basePt)
      fun bfs (head : int, tail : int) : int =
        if head >= tail then tail
        else
          let
            val pt = Array.sub (orbArr, head)
            fun step ([], t) = t
              | step (g :: gs, t) =
                  let val nxt = Perm.apply (g, pt) in
                    if Array.sub (parentArr, nxt - 1) = 0 then
                      (Array.update (parentArr, nxt - 1, pt);
                       Array.update (edgeArr, nxt - 1, SOME g);
                       Array.update (orbArr, t, nxt);
                       step (gs, t + 1))
                    else
                      step (gs, t)
                  end
            val tail' = step (treeEdges, tail)
          in
            bfs (head + 1, tail')
          end
      val orbLen = bfs (0, 1)
    in
      {basePt = basePt,
       gens = cleanGens,
       orbit = Vector.tabulate (orbLen, fn i => Array.sub (orbArr, i)),
       parent = Array.vector parentArr,
       edge = Array.vector edgeArr}
    end

  fun levelInOrbit (lev : level, pt : int) : bool =
    Vector.sub (#parent lev, pt - 1) <> 0

  fun levelCosetRep (n : int, lev : level, pt : int) : Perm.t option =
    if pt < 1 orelse pt > n then NONE
    else if Vector.sub (#parent lev, pt - 1) = 0 then NONE
    else
      let
        val par = #parent lev
        val edge = #edge lev
        fun trace (cur : int, acc : Perm.t list) : Perm.t list =
          let val p = Vector.sub (par, cur - 1) in
            if p = ~1 then acc
            else
              case Vector.sub (edge, cur - 1) of
                SOME e => trace (p, e :: acc)
              | NONE => acc
          end
        val path = trace (pt, [])
      in
        SOME (List.foldl (fn (e, acc) => Perm.compose (acc, e)) (Perm.identity n) path)
      end

  (* Fast right-action sifting from `startIdx` downwards:
     strips right coset reps `u` (`x := x * u^-1`) without building word list.
     Returns `(rem, dropLevel)` where `dropLevel` is first level that failed (or `k` if identity). *)
  fun siftRightFrom (n : int, levels : level vector, startIdx : int, x : Perm.t) : Perm.t * int =
    let
      val k = Vector.length levels
      fun go (i : int, cur : Perm.t) : Perm.t * int =
        if Perm.isIdentity cur then (cur, k)
        else if i >= k then (cur, k)
        else
          let
            val lev = Vector.sub (levels, i)
            val img = Perm.apply (cur, #basePt lev)
          in
            if img = #basePt lev then go (i + 1, cur)
            else
              case levelCosetRep (n, lev, img) of
                NONE => (cur, i)
              | SOME u => go (i + 1, Perm.compose (cur, Perm.inv u))
          end
    in
      go (startIdx, x)
    end

  (* ---- Public inspection, sifting, and transversals ---- *)

  fun trivial (n : int) : t =
    if n < 0 then
      MathError.raiseError
        (MathError.Domain, "Bsgs.trivial", "degree must be >= 0, got " ^ Int.toString n)
    else
      {degree = n, levels = Vector.fromList []}

  fun degree (b : t) : int = #degree b

  fun base (b : t) : int list =
    Vector.foldr (fn (lev, acc) => #basePt lev :: acc) [] (#levels b)

  fun strongGens (b : t) : Perm.t list =
    if Vector.length (#levels b) = 0 then []
    else
      let
        val all = Vector.foldl (fn (lev, acc) => #gens lev @ acc) [] (#levels b)
      in
        dedupNonIdPerms all
      end

  fun basicOrbitSizes (b : t) : int list =
    Vector.foldr (fn (lev, acc) => Vector.length (#orbit lev) :: acc) [] (#levels b)

  fun basicOrbit (b : t, idx : int) : int list =
    let val k = Vector.length (#levels b) in
      if idx < 0 orelse idx >= k then
        MathError.raiseError
          (MathError.Domain, "Bsgs.basicOrbit",
           "level " ^ Int.toString idx ^ " out of range 0.." ^ Int.toString (k - 1))
      else
        ListSort.sort Int.compare (Vector.foldr op:: [] (#orbit (Vector.sub (#levels b, idx))))
    end

  fun order (b : t) : IntInf.int =
    Vector.foldl
      (fn (lev, acc) => IntInf.* (acc, IntInf.fromInt (Vector.length (#orbit lev))))
      oneI
      (#levels b)

  fun cosetRep (b : t, idx : int, pt : int) : Perm.t option =
    let val k = Vector.length (#levels b) in
      if idx < 0 orelse idx >= k then
        MathError.raiseError
          (MathError.Domain, "Bsgs.cosetRep",
           "level " ^ Int.toString idx ^ " out of range 0.." ^ Int.toString (k - 1))
      else
        levelCosetRep (#degree b, Vector.sub (#levels b, idx), pt)
    end

  fun transversal (b : t, idx : int) : (int * Perm.t) list =
    let val k = Vector.length (#levels b) in
      if idx < 0 orelse idx >= k then
        MathError.raiseError
          (MathError.Domain, "Bsgs.transversal",
           "level " ^ Int.toString idx ^ " out of range 0.." ^ Int.toString (k - 1))
      else
        let
          val lev = Vector.sub (#levels b, idx)
          val n = #degree b
          val pts = ListSort.sort Int.compare (Vector.foldr op:: [] (#orbit lev))
        in
          List.map
            (fn pt =>
              case levelCosetRep (n, lev, pt) of
                SOME u => (pt, u)
              | NONE => (pt, Perm.identity n))
            pts
        end
    end

  (* Left-sifting `u_{k-1} * ... * u_0 * x = remainder`, yielding
     `word = [u_0^-1, ..., u_{j-1}^-1]` multiplying to `x * remainder^-1`! *)
  fun sift (b : t, p : Perm.t) : sift_result =
    let
      val n = #degree b
    in
      if Perm.degree p <> n then
        MathError.raiseError
          (MathError.DimensionMismatch, "Bsgs.sift",
           "permutation degree " ^ Int.toString (Perm.degree p)
           ^ " does not match BSGS degree " ^ Int.toString n)
      else
        let
          val levels = #levels b
          val k = Vector.length levels
          fun go (i : int, cur : Perm.t, curInv : Perm.t, wordRev : Perm.t list) : sift_result =
            if Perm.isIdentity cur orelse i >= k then
              {remainder = cur, word = List.rev wordRev}
            else
              let
                val lev = Vector.sub (levels, i)
                val bp = #basePt lev
                val prePt = Perm.apply (curInv, bp)
              in
                if prePt = bp then
                  go (i + 1, cur, curInv, wordRev)
                else
                  case levelCosetRep (n, lev, prePt) of
                    NONE => {remainder = cur, word = List.rev wordRev}
                  | SOME u =>
                      let
                        val uInv = Perm.inv u
                        val cur' = Perm.compose (u, cur)
                        val curInv' = Perm.compose (curInv, uInv)
                      in
                        go (i + 1, cur', curInv', uInv :: wordRev)
                      end
              end
        in
          go (0, p, Perm.inv p, [])
        end
    end

  fun member (b : t, p : Perm.t) : bool =
    if Perm.degree p <> #degree b then false
    else
      let val (rem, _) = siftRightFrom (#degree b, #levels b, 0, p) in
        Perm.isIdentity rem
      end

  (* ---- Chain insertion and deterministic Schreier-Sims ---- *)

  fun insertGenAt (n : int, levels : level vector, startIdx : int, g : Perm.t, shallow : bool)
      : level vector * int =
    let
      val k = Vector.length levels
      (* Find the deepest level up to which `g` fixes all preceding base points *)
      fun findEnd i =
        if i >= k then k
        else if Perm.apply (g, #basePt (Vector.sub (levels, i))) = #basePt (Vector.sub (levels, i)) then
          findEnd (i + 1)
        else i
      val stopIdx = findEnd startIdx
      val levelsList = Vector.foldr op:: [] levels
      fun updateLevels (i, []) =
            if stopIdx = k then
              (case firstMoved g of
                 NONE => []
               | SOME bp => [buildLevel (n, bp, [g], shallow)])
            else []
        | updateLevels (i, lev :: rest) =
            if i < startIdx orelse i > stopIdx then
              lev :: updateLevels (i + 1, rest)
            else
              buildLevel (n, #basePt lev, g :: #gens lev, shallow) :: updateLevels (i + 1, rest)
      val newLevels = Vector.fromList (updateLevels (0, levelsList))
      val touched = if stopIdx = k then Vector.length newLevels - 1 else stopIdx
    in
      (newLevels, touched)
    end

  fun buildInitialChain (n : int, baseHint : int list, gens : Perm.t list, shallow : bool) : level vector =
    let
      val cleanGens = dedupNonIdPerms gens
      (* Start with baseHint levels (if any) *)
      fun buildFromHint ([], curGens, accRev) =
            let
              (* Add remaining generators that fix all hint points *)
              fun extend ([], levs) = levs
                | extend (g :: gs, levs) =
                    let
                      val (rem, _) = siftRightFrom (n, levs, 0, g)
                    in
                      if Perm.isIdentity rem then extend (gs, levs)
                      else
                        let val (levs', _) = insertGenAt (n, levs, 0, g, shallow) in
                          extend (gs, levs')
                        end
                    end
            in
              extend (curGens, Vector.fromList (List.rev accRev))
            end
        | buildFromHint (bp :: bps, curGens, accRev) =
            let
              val lev = buildLevel (n, bp, curGens, shallow)
              val nextGens = List.filter (fn g => Perm.apply (g, bp) = bp) curGens
            in
              buildFromHint (bps, nextGens, lev :: accRev)
            end
    in
      if List.null baseHint then
        let
          fun addAll ([], levs) = levs
            | addAll (g :: gs, levs) =
                let val (levs', _) = insertGenAt (n, levs, 0, g, shallow) in
                  addAll (gs, levs')
                end
        in
          addAll (cleanGens, Vector.fromList [])
        end
      else
        buildFromHint (baseHint, cleanGens, [])
    end

  fun stripRedundantLevels (levels : level vector, keepPrefixLen : int) : level vector =
    let
      val k = Vector.length levels
      fun go (i, acc) =
        if i >= k then Vector.fromList (List.rev acc)
        else
          let val lev = Vector.sub (levels, i) in
            if i < keepPrefixLen orelse Vector.length (#orbit lev) > 1 then
              go (i + 1, lev :: acc)
            else
              go (i + 1, acc)
          end
    in
      go (0, [])
    end

  fun schreierSims (bdg : budget) (n : int, gens : Perm.t list) : t =
    let
      val () = validateDegreeAndGens ("Bsgs.schreierSims", n, gens)
      val maxSteps = #maxIters (#math bdg)
      val initLevels = buildInitialChain (n, [], gens, false)
      fun loop (i : int, levels : level vector, steps : int) : level vector =
        if i < 0 then levels
        else if steps > maxSteps then
          MathError.raiseError
            (MathError.Budget, "Bsgs.schreierSims", "Schreier-Sims exceeded maxIters budget")
        else
          let
            val lev = Vector.sub (levels, i)
            val orb = #orbit lev
            val orbLen = Vector.length orb
            val par = #parent lev
            val edge = #edge lev
            val levelGens = #gens lev
            fun scanOrb (oIdx : int, curSteps : int) : (Perm.t * int) option * int =
              if oIdx >= orbLen then (NONE, curSteps)
              else
                let
                  val pt = Vector.sub (orb, oIdx)
                  val u =
                    case levelCosetRep (n, lev, pt) of
                      SOME r => r
                    | NONE => Perm.identity n
                  fun scanGens ([], st) = scanOrb (oIdx + 1, st)
                    | scanGens (g :: gs, st) =
                        let
                          val pt' = Perm.apply (g, pt)
                          (* Skip tree edges directly: u * g = u' *)
                          val isTreeEdge =
                            Vector.sub (par, pt' - 1) = pt andalso
                            (case Vector.sub (edge, pt' - 1) of
                               SOME e => e = g
                             | NONE => false)
                        in
                          if isTreeEdge then scanGens (gs, st)
                          else
                            let
                              val u' =
                                case levelCosetRep (n, lev, pt') of
                                  SOME r => r
                                | NONE => Perm.identity n
                              val sg = Perm.compose (Perm.compose (u, g), Perm.inv u')
                            in
                              if Perm.isIdentity sg then scanGens (gs, st + 1)
                              else
                                let val (rem, _) = siftRightFrom (n, levels, i + 1, sg) in
                                  if Perm.isIdentity rem then scanGens (gs, st + 1)
                                  else (SOME (rem, i + 1), st + 1)
                                end
                            end
                        end
                in
                  scanGens (levelGens, curSteps)
                end
            val (foundOpt, steps') = scanOrb (0, steps)
          in
            case foundOpt of
              NONE => loop (i - 1, levels, steps')
            | SOME (newGen, fromLevel) =>
                let val (levels', touched) = insertGenAt (n, levels, fromLevel, newGen, false) in
                  loop (touched, levels', steps')
                end
          end
      val k = Vector.length initLevels
      val finalLevels = loop (k - 1, initLevels, 0)
    in
      {degree = n, levels = stripRedundantLevels (finalLevels, 0)}
    end

  (* ---- Exact Sims Verification (`simsVerify`) ---- *)

  (* Returns `NONE` iff the chain is unconditionally verified, or `SOME (missingGen, insertLevel)`. *)
  fun simsVerifyFindFailure (bdg : budget) (b : t) : (Perm.t * int) option =
    let
      val n = #degree b
      val levels = #levels b
      val k = Vector.length levels
      val maxSteps = #maxIters (#math bdg)
      (* First verify structural invariants: distinct valid base points, level i gens fix base[0..i-1] *)
      val seenBase = Array.array (n, false)
      fun checkStruct i =
        if i >= k then true
        else
          let
            val lev = Vector.sub (levels, i)
            val bp = #basePt lev
          in
            bp >= 1 andalso bp <= n andalso not (Array.sub (seenBase, bp - 1)) andalso
            (Array.update (seenBase, bp - 1, true);
             List.all
               (fn g =>
                 Perm.degree g = n andalso
                 let
                   fun fixesPrev j =
                     if j >= i then true
                     else Perm.apply (g, #basePt (Vector.sub (levels, j))) = #basePt (Vector.sub (levels, j))
                          andalso fixesPrev (j + 1)
                 in
                   fixesPrev 0
                 end)
               (#gens lev)
             andalso checkStruct (i + 1))
          end
    in
      if not (checkStruct 0) then SOME (Perm.identity n, 0)
      else
        let
          (* Compute orbits of subgroup generated by `hGens` on `orb` (for Sims orbit-representative reduction) *)
          fun orbitRepsOn (orb : int vector, hGens : Perm.t list) : int list =
            if List.null hGens then Vector.foldr op:: [] orb
            else
              let
                val inOrb = Array.array (n, false)
                val visited = Array.array (n, false)
                val () = Vector.app (fn p => Array.update (inOrb, p - 1, true)) orb
                fun markOrbit start =
                  let
                    val () = Array.update (visited, start - 1, true)
                    fun bfs [] = ()
                      | bfs (p :: qs) =
                          let
                            fun step ([], acc) = bfs acc
                              | step (h :: hs, acc) =
                                  let val q = Perm.apply (h, p) in
                                    if Array.sub (inOrb, q - 1) andalso not (Array.sub (visited, q - 1)) then
                                      (Array.update (visited, q - 1, true); step (hs, q :: acc))
                                    else step (hs, acc)
                                  end
                          in
                            step (hGens, qs)
                          end
                  in
                    bfs [start]
                  end
                fun collect (idx, acc) =
                  if idx >= Vector.length orb then List.rev acc
                  else
                    let val p = Vector.sub (orb, idx) in
                      if Array.sub (visited, p - 1) then collect (idx + 1, acc)
                      else (markOrbit p; collect (idx + 1, p :: acc))
                    end
              in
                collect (0, [])
              end

          fun verifyLevel (i : int, steps : int) : (Perm.t * int) option =
            if i < 0 then NONE
            else if steps > maxSteps then
              MathError.raiseError
                (MathError.Budget, "Bsgs.simsVerify", "Sims verification exceeded maxIters budget")
            else
              let
                val lev = Vector.sub (levels, i)
                val bp = #basePt lev
                val orb = #orbit lev
                val par = #parent lev
                val edge = #edge lev
                val levelGens = #gens lev
                val stabGens = List.filter (fn g => Perm.apply (g, bp) = bp) levelGens
                val moveGens = List.filter (fn g => Perm.apply (g, bp) <> bp) levelGens
                val nextGens = if i + 1 < k then #gens (Vector.sub (levels, i + 1)) else []
                (* Ensure every generator of level i fixing bp is in G^(i+1) *)
                fun checkStabInNext [] = NONE
                  | checkStabInNext (g :: gs) =
                      let val (rem, _) = siftRightFrom (n, levels, i + 1, g) in
                        if Perm.isIdentity rem then checkStabInNext gs
                        else SOME (rem, i + 1)
                      end
              in
                case checkStabInNext stabGens of
                  SOME fail => SOME fail
                | NONE =>
                    let
                      fun checkPointGen (pt : int, g : Perm.t) : (Perm.t * int) option =
                        let
                          val pt' = Perm.apply (g, pt)
                          val isTreeEdge =
                            Vector.sub (par, pt' - 1) = pt andalso
                            (case Vector.sub (edge, pt' - 1) of
                               SOME e => e = g
                             | NONE => false)
                        in
                          if isTreeEdge then NONE
                          else
                            case (levelCosetRep (n, lev, pt), levelCosetRep (n, lev, pt')) of
                              (SOME u, SOME u') =>
                                let
                                  val sg = Perm.compose (Perm.compose (u, g), Perm.inv u')
                                  val (rem, _) = siftRightFrom (n, levels, i + 1, sg)
                                in
                                  if Perm.isIdentity rem then NONE else SOME (rem, i + 1)
                                end
                            | _ => SOME (g, i)
                        end
                      (* Step 1: verify all stabilizer generators `nextGens` on all points of `orb` *)
                      fun checkNextGens ([], st) = (NONE, st)
                        | checkNextGens (h :: hs, st) =
                            let
                              fun loopPts (idx, s) =
                                if idx >= Vector.length orb then checkNextGens (hs, s)
                                else
                                  case checkPointGen (Vector.sub (orb, idx), h) of
                                    SOME fail => (SOME fail, s + 1)
                                  | NONE => loopPts (idx + 1, s + 1)
                            in
                              loopPts (0, st)
                            end
                      val (fail1, steps1) = checkNextGens (nextGens, steps)
                    in
                      case fail1 of
                        SOME f => SOME f
                      | NONE =>
                          (* Step 2: for each moving generator g, use Sims orbit reduction under
                             T_g = { h in G^(i+1) : g^-1 * h * g in G^(i+1) }! *)
                          let
                            fun checkMoveGens ([], st) = (NONE, st)
                              | checkMoveGens (g :: gs, st) =
                                  let
                                    val tg =
                                      List.filter
                                        (fn h =>
                                          let
                                            val c = Perm.conjugate (h, g)
                                            val (rem, _) = siftRightFrom (n, levels, i + 1, c)
                                          in
                                            Perm.isIdentity rem
                                          end)
                                        nextGens
                                    val reps = orbitRepsOn (orb, tg)
                                    fun loopReps ([], s) = checkMoveGens (gs, s)
                                      | loopReps (pt :: pts, s) =
                                          case checkPointGen (pt, g) of
                                            SOME fail => (SOME fail, s + 1)
                                          | NONE => loopReps (pts, s + 1)
                                  in
                                    loopReps (reps, st)
                                  end
                            val (fail2, steps2) = checkMoveGens (moveGens, steps1)
                          in
                            case fail2 of
                              SOME f => SOME f
                            | NONE => verifyLevel (i - 1, steps2)
                          end
                    end
              end
        in
          verifyLevel (k - 1, 0)
        end
    end

  fun simsVerify (bdg : budget) (b : t) : bool =
    case simsVerifyFindFailure bdg b of
      NONE => true
    | SOME _ => false

  (* ---- Randomized Schreier-Sims with shallow Schreier trees + Sims Verify ---- *)

  fun validateBaseHint (oper : string, n : int, hint : int list) : int list =
    let
      val seen = Array.array (n, false)
      fun check ([], acc) = List.rev acc
        | check (p :: ps, acc) =
            if p < 1 orelse p > n then
              MathError.raiseError
                (MathError.Domain, oper,
                 "base point " ^ Int.toString p ^ " out of range 1.." ^ Int.toString n)
            else if Array.sub (seen, p - 1) then
              MathError.raiseError
                (MathError.Domain, oper, "duplicate base point " ^ Int.toString p)
            else
              (Array.update (seen, p - 1, true); check (ps, p :: acc))
    in
      check (hint, [])
    end

  fun randomSchreierSims (bdg : budget) (mode : MathError.rand_mode)
      (opts : random_opts) (rng : Random.gen) : t MathError.verified * Random.gen =
    let
      val n = #degree opts
      val gens = #gens opts
      val () = validateDegreeAndGens ("Bsgs.randomSchreierSims", n, gens)
      val hint = validateBaseHint ("Bsgs.randomSchreierSims", n, #baseHint opts)
      val cleanGens = dedupNonIdPerms gens
    in
      if List.null cleanGens then
        let val triv = {degree = n, levels = buildInitialChain (n, hint, [], true)} in
          ({value = triv, provenance = MathError.Proven}, rng)
        end
      else
        let
          val initLevels = buildInitialChain (n, hint, cleanGens, true)
          val gCtx = Perm.groupCtx n
          val bb = BlackBoxGroup.make (gCtx, cleanGens)
          val prOpts : BlackBoxGroup.pr_opts = {slots = Int.max (10, List.length cleanGens + 2), scrambleSteps = 40, trackSlp = false}
          val (proc0, rng0) = BlackBoxGroup.initRandomProcess prOpts (bb, rng)
          val stabWindow =
            case mode of
              MathError.LasVegas => 32
            | MathError.MonteCarlo _ => 48
          val maxDraws = Int.min (20000, #maxIters (#math bdg))
          fun levelsOrder (levs : level vector) : IntInf.int =
            Vector.foldl (fn (l, acc) => IntInf.* (acc, IntInf.fromInt (Vector.length (#orbit l)))) oneI levs
          fun randLoop (levs : level vector, proc, r, misses : int, draws : int) =
            let val curOrd = levelsOrder levs in
              case #knownOrderOpt opts of
                SOME target =>
                  if curOrd = target then (levs, proc, r, true)
                  else if draws >= maxDraws then (levs, proc, r, false)
                  else
                    let
                      val (x, proc', r') = BlackBoxGroup.random (proc, r)
                      val (rem, _) = siftRightFrom (n, levs, 0, x)
                    in
                      if Perm.isIdentity rem then
                        randLoop (levs, proc', r', misses + 1, draws + 1)
                      else
                        let val (levs', _) = insertGenAt (n, levs, 0, rem, true) in
                          randLoop (levs', proc', r', 0, draws + 1)
                        end
                    end
              | NONE =>
                  if misses >= stabWindow orelse draws >= maxDraws then (levs, proc, r, false)
                  else
                    let
                      val (x, proc', r') = BlackBoxGroup.random (proc, r)
                      val (rem, _) = siftRightFrom (n, levs, 0, x)
                    in
                      if Perm.isIdentity rem then
                        randLoop (levs, proc', r', misses + 1, draws + 1)
                      else
                        let val (levs', _) = insertGenAt (n, levs, 0, rem, true) in
                          randLoop (levs', proc', r', 0, draws + 1)
                        end
                    end
            end
          val (levs1, _, rng1, matchedKnown) = randLoop (initLevels, proc0, rng0, 0, 0)
          val cand1 : t = {degree = n, levels = stripRedundantLevels (levs1, List.length hint)}
        in
          if matchedKnown then
            ({value = cand1, provenance = MathError.Proven}, rng1)
          else
            case mode of
              MathError.MonteCarlo _ =>
                ({value = cand1, provenance = MathError.Probable}, rng1)
            | MathError.LasVegas =>
                (* Run exact Sims Verify; if any missing Schreier generator is found, add it and re-verify *)
                let
                  fun verifyLoop (cur : t) : t =
                    case simsVerifyFindFailure bdg cur of
                      NONE => cur
                    | SOME (missing, insLevel) =>
                        if Perm.isIdentity missing then
                          (* Fallback to deterministic completion on structural anomaly *)
                          schreierSims bdg (n, cleanGens)
                        else
                          let
                            val (levs', _) = insertGenAt (n, #levels cur, insLevel, missing, true)
                          in
                            verifyLoop {degree = n, levels = stripRedundantLevels (levs', List.length hint)}
                          end
                  val verified = verifyLoop cand1
                in
                  ({value = verified, provenance = MathError.Proven}, rng1)
                end
        end
    end

  (* ---- Base change (conjugation + adjacent BaseSwap), stabilizer, reduction, sampling ---- *)

  fun conjugateBase (b : t, g : Perm.t) : t =
    let val n = #degree b in
      if Perm.degree g <> n then
        MathError.raiseError
          (MathError.DimensionMismatch, "Bsgs.conjugateBase",
           "conjugator degree " ^ Int.toString (Perm.degree g)
           ^ " does not match BSGS degree " ^ Int.toString n)
      else
        let
          fun conjLevel (lev : level) : level =
            let
              val bp' = Perm.apply (g, #basePt lev)
              val gens' = List.map (fn s => Perm.conjugate (s, g)) (#gens lev)
              val orb' = Vector.map (fn p => Perm.apply (g, p)) (#orbit lev)
              val parArr = Array.array (n, 0)
              val edgeArr : Perm.t option array = Array.array (n, NONE)
              fun fill i =
                if i >= n then ()
                else
                  let
                    val pOld = i + 1
                    val pNew = Perm.apply (g, pOld)
                    val parOld = Vector.sub (#parent lev, i)
                  in
                    if parOld = ~1 then
                      Array.update (parArr, pNew - 1, ~1)
                    else if parOld > 0 then
                      (Array.update (parArr, pNew - 1, Perm.apply (g, parOld));
                       case Vector.sub (#edge lev, i) of
                         SOME e => Array.update (edgeArr, pNew - 1, SOME (Perm.conjugate (e, g)))
                       | NONE => ())
                    else ();
                    fill (i + 1)
                  end
              val () = fill 0
            in
              {basePt = bp',
               gens = gens',
               orbit = orb',
               parent = Array.vector parArr,
               edge = Array.vector edgeArr}
            end
        in
          {degree = n, levels = Vector.map conjLevel (#levels b)}
        end
    end

  (* Swap adjacent levels `m` and `m + 1` in `levels` deterministically (Sims BaseSwap). *)
  fun swapAdjacent (n : int, levels : level vector, m : int) : level vector =
    let
      val k = Vector.length levels
      val levM = Vector.sub (levels, m)
      val levN = Vector.sub (levels, m + 1)
      val bM = #basePt levM
      val bN = #basePt levN
      val dM = Vector.length (#orbit levM)
      val dN = Vector.length (#orbit levN)
      val gensBelow = if m + 2 < k then #gens (Vector.sub (levels, m + 2)) else []
      val levM'0 = buildLevel (n, bN, #gens levM, false)
      val dM' = Vector.length (#orbit levM'0)
      val target = (dM * dN) div dM'
      fun buildH (hGens : Perm.t list, curLevN : level, oIdx : int) : Perm.t list * level =
        if Vector.length (#orbit curLevN) >= target orelse oIdx >= dM then
          (hGens, curLevN)
        else
          let val w = Vector.sub (#orbit levM, oIdx) in
            if levelInOrbit (curLevN, w) then
              buildH (hGens, curLevN, oIdx + 1)
            else
              case levelCosetRep (n, levM, w) of
                NONE => buildH (hGens, curLevN, oIdx + 1)
              | SOME u =>
                  let val gamma = Perm.apply (Perm.inv u, bN) in
                    case levelCosetRep (n, levN, gamma) of
                      NONE => buildH (hGens, curLevN, oIdx + 1)
                    | SOME y =>
                        let
                          val x = Perm.compose (y, u)
                          val hGens' = x :: hGens
                          val curLevN' = buildLevel (n, bM, hGens', false)
                        in
                          buildH (hGens', curLevN', oIdx + 1)
                        end
                  end
          end
      val initLevN' = buildLevel (n, bM, gensBelow, false)
      val (hGens, levN') = buildH (gensBelow, initLevN', 0)
      val levM' = buildLevel (n, bN, hGens @ #gens levM, false)
    in
      Vector.tabulate (k, fn i =>
        if i = m then levM'
        else if i = m + 1 then levN'
        else Vector.sub (levels, i))
    end

  fun changeBase (_ : budget) (b : t, newBase : int list) : t =
    let
      val n = #degree b
      val cleanBase = validateBaseHint ("Bsgs.changeBase", n, newBase)
      val prefixLen = List.length cleanBase
      fun findBasePos (levs : level vector, pt : int) : int option =
        let
          val k = Vector.length levs
          fun go i =
            if i >= k then NONE
            else if #basePt (Vector.sub (levs, i)) = pt then SOME i
            else go (i + 1)
        in
          go 0
        end
      fun bubbleUp (levs : level vector, fromIdx : int, toIdx : int) : level vector =
        if fromIdx <= toIdx then levs
        else bubbleUp (swapAdjacent (n, levs, fromIdx - 1), fromIdx - 1, toIdx)
      fun placeAll (i : int, [], cur : t) : t = cur
        | placeAll (i : int, target :: rest, cur : t) : t =
            let
              val levs = #levels cur
              val k = Vector.length levs
            in
              if i < k andalso #basePt (Vector.sub (levs, i)) = target then
                placeAll (i + 1, rest, cur)
              else if i < k andalso levelInOrbit (Vector.sub (levs, i), target) then
                (* Fast conjugation step: u in G^(i) sends base[i] -> target while fixing base[0..i-1]! *)
                case levelCosetRep (n, Vector.sub (levs, i), target) of
                  SOME u => placeAll (i + 1, rest, conjugateBase (cur, u))
                | NONE => placeAll (i + 1, rest, cur)
              else
                (* Ensure `target` exists in chain (append trivial level at bottom if absent), then bubble up *)
                let
                  val (levsWithTarget, pos) =
                    case findBasePos (levs, target) of
                      SOME j => (levs, j)
                    | NONE =>
                        let
                          val trivLev = buildLevel (n, target, [], false)
                          val ext = Vector.tabulate (k + 1, fn idx =>
                            if idx < k then Vector.sub (levs, idx) else trivLev)
                        in
                          (ext, k)
                        end
                  val levs' = bubbleUp (levsWithTarget, pos, i)
                in
                  placeAll (i + 1, rest, {degree = n, levels = levs'})
                end
            end
      val res = placeAll (0, cleanBase, b)
    in
      {degree = n, levels = stripRedundantLevels (#levels res, prefixLen)}
    end

  fun stabilizer (bdg : budget) (b : t, pt : int) : t =
    let val n = #degree b in
      if pt < 1 orelse pt > n then
        MathError.raiseError
          (MathError.Domain, "Bsgs.stabilizer",
           "point " ^ Int.toString pt ^ " out of range 1.." ^ Int.toString n)
      else
        let
          val ch = changeBase bdg (b, [pt])
          val levs = #levels ch
          val k = Vector.length levs
        in
          if k <= 1 then trivial n
          else
            let val tailLevs = Vector.tabulate (k - 1, fn i => Vector.sub (levs, i + 1)) in
              {degree = n, levels = stripRedundantLevels (tailLevs, 0)}
            end
        end
    end

  fun reduceStrongGens (b : t) : t =
    let
      val n = #degree b
      val levs = #levels b
      val k = Vector.length levs
      val outArr : level array = Array.tabulate (k, fn i => Vector.sub (levs, i))
      fun go (i : int, belowGens : Perm.t list) : unit =
        if i < 0 then ()
        else
          let
            val lev = Vector.sub (levs, i)
            val bp = #basePt lev
            val targetSize = Vector.length (#orbit lev)
            val initLev = buildLevel (n, bp, belowGens, false)
            fun addNeeded (curGens, curLev, []) = (curGens, curLev)
              | addNeeded (curGens, curLev, g :: gs) =
                  if Vector.length (#orbit curLev) >= targetSize then (curGens, curLev)
                  else
                    let val candLev = buildLevel (n, bp, g :: curGens, false) in
                      if Vector.length (#orbit candLev) > Vector.length (#orbit curLev) then
                        addNeeded (g :: curGens, candLev, gs)
                      else
                        addNeeded (curGens, curLev, gs)
                    end
            val (keptGens, keptLev) = addNeeded (belowGens, initLev, #gens lev)
          in
            Array.update (outArr, i, keptLev);
            go (i - 1, keptGens)
          end
      val () = go (k - 1, [])
    in
      {degree = n, levels = Array.vector outArr}
    end

  fun randomElement (b : t, rng : Random.gen) : Perm.t * Random.gen =
    let
      val n = #degree b
      val levs = #levels b
      val k = Vector.length levs
      (* Multiply u_{k-1} * ... * u_0 for exact uniform distribution *)
      fun go (i : int, acc : Perm.t, g : Random.gen) : Perm.t * Random.gen =
        if i < 0 then (acc, g)
        else
          let
            val lev = Vector.sub (levs, i)
            val orb = #orbit lev
            val len = Vector.length orb
            val (idx, g') = if len <= 1 then (0, g) else Random.int (0, len - 1) g
            val pt = Vector.sub (orb, idx)
            val u =
              case levelCosetRep (n, lev, pt) of
                SOME r => r
              | NONE => Perm.identity n
          in
            go (i - 1, Perm.compose (acc, u), g')
          end
    in
      go (k - 1, Perm.identity n, rng)
    end

  fun elements (bdg : budget) (b : t) : Perm.t list =
    let
      val ord = order b
      val limit = IntInf.fromInt (#maxCosets bdg)
    in
      if IntInf.> (ord, limit) then
        MathError.raiseError
          (MathError.Budget, "Bsgs.elements",
           "group order " ^ IntInf.toString ord
           ^ " exceeds maxCosets budget " ^ Int.toString (#maxCosets bdg))
      else
        let
          val n = #degree b
          val levs = #levels b
          val k = Vector.length levs
          fun build (i : int) : Perm.t list =
            if i >= k then [Perm.identity n]
            else
              let
                val subElems = build (i + 1)
                val lev = Vector.sub (levs, i)
                val orb = #orbit lev
                val reps =
                  Vector.foldr
                    (fn (pt, acc) =>
                      case levelCosetRep (n, lev, pt) of
                        SOME u => u :: acc
                      | NONE => acc)
                    []
                    orb
              in
                List.foldl
                  (fn (u, acc) =>
                    List.foldl (fn (s, acc2) => Perm.compose (s, u) :: acc2) acc subElems)
                  []
                  reps
              end
        in
          build 0
        end
    end
end
