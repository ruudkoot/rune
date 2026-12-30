(* Free groups (Magma V2.30 Chapter `H78`) with freely reduced words,
   cyclically reduced conjugacy, Nielsen reduction, and Stallings graph
   foldings.

   Implements: FREE_GROUP *)
structure FreeGroup :> FREE_GROUP =
struct
  structure E = MathError
  structure RC = RingCtx
  structure MM = MathMap

  type budget = {
    math : MathBudget.t,
    maxCosets : int,
    maxBacktrackNodes : int,
    maxRewriteRules : int,
    maxFsaStates : int,
    maxSubgroups : int,
    maxCompTreeDepth : int
  }

  type t = {
    rank : int,
    names : string vector
  }

  type word = int vector

  type subgroup = {
    rank : int,
    numVerts : int,
    outEdges : int IntMap.map vector,
    inEdges : int IntMap.map vector
  }

  structure PairMap = OrdMapFn (struct
    type ord_key = int * int
    fun compare ((a1, b1), (a2, b2)) =
      case Int.compare (a1, a2) of
        EQUAL => Int.compare (b1, b2)
      | ord => ord
  end)

  structure PairSet = OrdSetFn (struct
    type ord_key = int * int
    fun compare ((a1, b1), (a2, b2)) =
      case Int.compare (a1, a2) of
        EQUAL => Int.compare (b1, b2)
      | ord => ord
  end)

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val emptyWord : word = Vector.fromList []

  (* ---- Internal word helpers ---- *)

  fun absInt (x : int) : int = if x < 0 then ~x else x

  fun checkWordInRank (oper : string, r : int, w : word) : unit =
    let
      val len = Vector.length w
      fun go i =
        if i >= len then ()
        else
          let
            val x = Vector.sub (w, i)
          in
            if x = 0 orelse x < ~r orelse x > r then
              E.raiseError
                (E.Domain, oper,
                 "generator letter " ^ Int.toString x
                 ^ " outside range [-" ^ Int.toString r ^ ", " ^ Int.toString r ^ "] \\ {0}")
            else
              go (i + 1)
          end
    in
      go 0
    end

  fun reduceLetters (letters : int vector) : word =
    let
      val len = Vector.length letters
      fun go (i, stk) =
        if i >= len then Vector.fromList (List.rev stk)
        else
          let
            val x = Vector.sub (letters, i)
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

  fun letterOrderKey (x : int) : int =
    if x > 0 then 2 * x - 1 else 2 * (~x)

  fun compareLetter (a : int, b : int) : order =
    Int.compare (letterOrderKey a, letterOrderKey b)

  fun compareWordShortLex (u : word, v : word) : order =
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
                case compareLetter (Vector.sub (u, i), Vector.sub (v, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun compareWordLex (u : word, v : word) : order =
    let
      val lu = Vector.length u
      val lv = Vector.length v
      val m = if lu < lv then lu else lv
      fun go i =
        if i >= m then Int.compare (lu, lv)
        else
          case compareLetter (Vector.sub (u, i), Vector.sub (v, i)) of
            EQUAL => go (i + 1)
          | ord => ord
    in
      go 0
    end

  (* ---- Free group and word construction ---- *)

  fun make (n : int) : t =
    if n < 0 then
      E.raiseError
        (E.Domain, "FreeGroup.make",
         "rank must be >= 0, got " ^ Int.toString n)
    else
      {
        rank = n,
        names = Vector.tabulate (n, fn i => "x" ^ Int.toString (i + 1))
      }

  fun makeNamed (names : string list) : t =
    let
      fun check ([], _, acc) = Vector.fromList (List.rev acc)
        | check (nm :: rest, seen, acc) =
            if String.size nm = 0 then
              E.raiseError
                (E.Domain, "FreeGroup.makeNamed",
                 "generator name must be non-empty")
            else if StringSet.member (seen, nm) then
              E.raiseError
                (E.Domain, "FreeGroup.makeNamed",
                 "duplicate generator name \"" ^ nm ^ "\"")
            else
              check (rest, StringSet.add (seen, nm), nm :: acc)
      val nameVec = check (names, StringSet.empty, [])
    in
      {rank = Vector.length nameVec, names = nameVec}
    end

  fun rank (g : t) : int = #rank g

  fun generatorNames (g : t) : string vector = #names g

  fun identity (_ : t) : word = emptyWord

  fun generator (g : t, i : int) : word =
    if i < 1 orelse i > #rank g then
      E.raiseError
        (E.Domain, "FreeGroup.generator",
         "generator index " ^ Int.toString i
         ^ " out of range 1.." ^ Int.toString (#rank g))
    else
      Vector.fromList [i]

  fun generators (g : t) : word list =
    List.tabulate (#rank g, fn i => Vector.fromList [i + 1])

  fun fromRaw (g : t, letters : int vector) : word =
    let
      val () = checkWordInRank ("FreeGroup.fromRaw", #rank g, letters)
    in
      reduceLetters letters
    end

  fun toRaw (w : word) : int vector = w

  fun length (w : word) : int = Vector.length w

  fun isIdentity (w : word) : bool = Vector.length w = 0

  (* ---- Free group arithmetic, conjugacy, and evaluation ---- *)

  fun mul (u : word, v : word) : word =
    let
      val lu = Vector.length u
      val lv = Vector.length v
      val maxCancel = if lu < lv then lu else lv
      fun findCancel k =
        if k >= maxCancel then k
        else if Vector.sub (u, lu - 1 - k) + Vector.sub (v, k) = 0 then
          findCancel (k + 1)
        else
          k
      val c = findCancel 0
      val keepU = lu - c
      val total = keepU + (lv - c)
    in
      Vector.tabulate (total, fn i =>
        if i < keepU then Vector.sub (u, i)
        else Vector.sub (v, c + (i - keepU)))
    end

  fun inv (w : word) : word =
    let
      val len = Vector.length w
    in
      Vector.tabulate (len, fn i => ~(Vector.sub (w, len - 1 - i)))
    end

  fun cyclicallyReduce (w : word) : {reduced : word, conjugator : word} =
    let
      val len = Vector.length w
      val half = len div 2
      fun findCancel k =
        if k >= half then k
        else if Vector.sub (w, k) + Vector.sub (w, len - 1 - k) = 0 then
          findCancel (k + 1)
        else
          k
      val k = findCancel 0
      val conj = Vector.tabulate (k, fn i => Vector.sub (w, i))
      val red = Vector.tabulate (len - 2 * k, fn i => Vector.sub (w, k + i))
    in
      {reduced = red, conjugator = conj}
    end

  fun pow (w : word, k : IntInf.int) : word =
    if k = zeroI orelse Vector.length w = 0 then emptyWord
    else if IntInf.< (k, zeroI) then pow (inv w, IntInf.~ k)
    else
      let
        val {reduced = r, conjugator = c} = cyclicallyReduce w
        val lr = Vector.length r
        val lc = Vector.length c
      in
        if lr = 0 then emptyWord
        else
          let
            val kInt =
              (IntInf.toInt k)
              handle Overflow =>
                E.raiseError
                  (E.Budget, "FreeGroup.pow",
                   "exponent too large for word materialization")
            val totalInf =
              IntInf.+ (IntInf.fromInt (2 * lc), IntInf.* (k, IntInf.fromInt lr))
            val total =
              (IntInf.toInt totalInf)
              handle Overflow =>
                E.raiseError
                  (E.Budget, "FreeGroup.pow",
                   "resulting word length exceeds maximum vector size")
            val () =
              if total > Vector.maxLen then
                E.raiseError
                  (E.Budget, "FreeGroup.pow",
                   "resulting word length exceeds maximum vector size")
              else ()
            val midEnd = lc + kInt * lr
          in
            Vector.tabulate (total, fn i =>
              if i < lc then Vector.sub (c, i)
              else if i < midEnd then Vector.sub (r, (i - lc) mod lr)
              else ~(Vector.sub (c, total - 1 - i)))
          end
      end

  fun conjugate (u : word, v : word) : word =
    mul (mul (inv v, u), v)

  fun commutator (u : word, v : word) : word =
    mul (mul (inv u, inv v), mul (u, v))

  (* KMP search for exact cyclic shift s in 0..m-1 with ru[(i + s) mod m] = rv[i]. *)
  fun findCyclicShift (ru : word, rv : word) : int option =
    let
      val m = Vector.length rv
    in
      if Vector.length ru <> m then NONE
      else if m = 0 then SOME 0
      else
        let
          val pi = Array.array (m, 0)
          fun buildPi (i, k) =
            if i >= m then ()
            else
              let
                val ch = Vector.sub (rv, i)
                fun back kk =
                  if kk > 0 andalso Vector.sub (rv, kk) <> ch then
                    back (Array.sub (pi, kk - 1))
                  else kk
                val k1 = back k
                val k2 = if Vector.sub (rv, k1) = ch then k1 + 1 else k1
                val () = Array.update (pi, i, k2)
              in
                buildPi (i + 1, k2)
              end
          val () = buildPi (1, 0)

          val limit = 2 * m - 1
          fun search (i, k) =
            if i >= limit then NONE
            else
              let
                val ch = Vector.sub (ru, i mod m)
                fun back kk =
                  if kk > 0 andalso Vector.sub (rv, kk) <> ch then
                    back (Array.sub (pi, kk - 1))
                  else kk
                val k1 = back k
                val k2 = if Vector.sub (rv, k1) = ch then k1 + 1 else k1
              in
                if k2 = m then SOME (i - m + 1)
                else search (i + 1, k2)
              end
        in
          search (0, 0)
        end
    end

  fun isConjugate (u : word, v : word) : word option =
    let
      val {reduced = ru, conjugator = cu} = cyclicallyReduce u
      val {reduced = rv, conjugator = cv} = cyclicallyReduce v
    in
      case findCyclicShift (ru, rv) of
        NONE => NONE
      | SOME s =>
          let
            val p = Vector.tabulate (s, fn i => Vector.sub (ru, i))
            (* c = cu * p * cv^-1 satisfies c^-1 * u * c = v *)
            val c = mul (mul (cu, p), inv cv)
          in
            SOME c
          end
    end

  fun exponentSum (w : word, i : int) : IntInf.int =
    if i < 1 then
      E.raiseError
        (E.Domain, "FreeGroup.exponentSum",
         "generator index must be >= 1, got " ^ Int.toString i)
    else
      let
        val len = Vector.length w
        fun go (k, acc) =
          if k >= len then acc
          else
            let
              val x = Vector.sub (w, k)
            in
              if x = i then go (k + 1, IntInf.+ (acc, oneI))
              else if x = ~i then go (k + 1, IntInf.- (acc, oneI))
              else go (k + 1, acc)
            end
      in
        go (0, zeroI)
      end

  fun toString (g : t, w : word) : string =
    let
      val r = #rank g
      val () = checkWordInRank ("FreeGroup.toString", r, w)
      val len = Vector.length w
      val names = #names g
      fun fmtPower (gen : int, e : int) : string =
        let
          val nm = Vector.sub (names, gen - 1)
        in
          if e = 1 then nm
          else if e < 0 then nm ^ "^-" ^ Int.toString (~e)
          else nm ^ "^" ^ Int.toString e
        end
      fun collectRuns (i, curGen, curExp, acc) =
        if i >= len then
          if curGen = 0 then List.rev acc
          else List.rev (fmtPower (curGen, curExp) :: acc)
        else
          let
            val x = Vector.sub (w, i)
            val gen = absInt x
            val sgn = if x > 0 then 1 else ~1
          in
            if curGen = 0 then
              collectRuns (i + 1, gen, sgn, acc)
            else if curGen = gen then
              collectRuns (i + 1, curGen, curExp + sgn, acc)
            else
              collectRuns (i + 1, gen, sgn, fmtPower (curGen, curExp) :: acc)
          end
    in
      if len = 0 then "1"
      else String.concatWith " * " (collectRuns (0, 0, 0, []))
    end

  fun groupCtx (g : t) : word RC.group_ctx =
    {
      name = "F_" ^ Int.toString (#rank g),
      isAbelian = #rank g <= 1,
      identity = emptyWord,
      isIdentity = isIdentity,
      equal = fn (u, v) => u = v,
      compare = compareWordShortLex,
      toString = fn w => toString (g, w),
      mul = mul,
      inv = inv,
      pow = pow,
      orderOpt = if #rank g = 0 then SOME oneI else NONE,
      randomOpt = NONE
    }

  fun evalIn (ctx : 'g RC.group_ctx) (w : word, images : 'g vector) : 'g =
    let
      val imgLen = Vector.length images
      val wLen = Vector.length w
      val mulG = #mul ctx
      val invG = #inv ctx
      fun go (i, acc) =
        if i >= wLen then acc
        else
          let
            val x = Vector.sub (w, i)
            val idx = absInt x - 1
          in
            if idx < 0 orelse idx >= imgLen then
              E.raiseError
                (E.DimensionMismatch, "FreeGroup.evalIn",
                 "generator index " ^ Int.toString (idx + 1)
                 ^ " exceeds images length " ^ Int.toString imgLen)
            else
              let
                val elem = Vector.sub (images, idx)
                val step = if x > 0 then elem else invG elem
              in
                go (i + 1, mulG (acc, step))
              end
          end
    in
      go (0, #identity ctx)
    end

  fun homFromImages (g : t, dst : 'g RC.group_ctx, images : 'g vector) : (word, 'g) MM.hom =
    if Vector.length images <> #rank g then
      E.raiseError
        (E.DimensionMismatch, "FreeGroup.homFromImages",
         "images vector length " ^ Int.toString (Vector.length images)
         ^ " does not match free group rank " ^ Int.toString (#rank g))
    else
      let
        val r = #rank g
        val m =
          MM.totalMap {
            domainName = "F_" ^ Int.toString r,
            codomainName = #name dst,
            apply = fn w =>
              (checkWordInRank ("FreeGroup.homFromImages", r, w);
               evalIn dst (w, images)),
            preimageOpt = NONE
          }
      in
        MM.makeHom {
          kind = MM.GroupHom,
          map = m,
          isInjectiveOpt = if r = 0 then SOME true else NONE,
          isSurjectiveOpt = NONE,
          kernelGensOpt = if r = 0 then SOME [] else NONE,
          imageGensOpt = SOME (Vector.foldr (op ::) [] images)
        }
      end

  (* ---- Nielsen reduction (Lyndon-Schupp I.2) ---- *)

  fun leftHalf (w : word) : word =
    let
      val h = Vector.length w div 2
    in
      Vector.tabulate (h, fn i => Vector.sub (w, i))
    end

  fun rightHalf (w : word) : word =
    let
      val len = Vector.length w
      val h = len div 2
    in
      Vector.tabulate (h, fn i => ~(Vector.sub (w, len - 1 - i)))
    end

  fun nielsenWeight (w : word) : int * word * word =
    let
      val len = Vector.length w
      val lh = leftHalf w
      val rh = rightHalf w
    in
      case compareWordLex (lh, rh) of
        GREATER => (len, lh, rh)
      | _ => (len, rh, lh)
    end

  fun compareNielsenWeight ((l1, max1, min1), (l2, max2, min2)) : order =
    case Int.compare (l1, l2) of
      EQUAL =>
        (case compareWordLex (max1, max2) of
           EQUAL => compareWordLex (min1, min2)
         | ord => ord)
    | ord => ord

  fun orientCanonical (w : word) : word =
    let
      val iw = inv w
    in
      case compareWordLex (w, iw) of
        GREATER => iw
      | _ => w
    end

  fun nielsenBasis (bdg : budget) (g : t, gens : word list) : word list =
    let
      val r = #rank g
      val () = List.app (fn w => checkWordInRank ("FreeGroup.nielsenBasis", r, w)) gens
      val maxIters = #maxIters (#math bdg)
      val () =
        if maxIters < 0 then
          E.raiseError (E.Budget, "FreeGroup.nielsenBasis", "negative maxIters budget")
        else ()

      val initList =
        List.map orientCanonical (List.filter (fn w => Vector.length w > 0) gens)

      fun tryReduce (arr : word array, m : int, steps : int) : int * bool =
        let
          fun scanI (i, st) =
            if i >= m then (st, false)
            else if st > maxIters then
              E.raiseError
                (E.Budget, "FreeGroup.nielsenBasis",
                 "Nielsen reduction exceeded maxIters budget (" ^ Int.toString maxIters ^ ")")
            else
              let
                val ui = Array.sub (arr, i)
              in
                if Vector.length ui = 0 then scanI (i + 1, st)
                else
                  let
                    val wi = nielsenWeight ui
                    fun scanJ (j, st2) =
                      if j >= m then scanI (i + 1, st2)
                      else if j = i then scanJ (j + 1, st2)
                      else
                        let
                          val uj = Array.sub (arr, j)
                        in
                          if Vector.length uj = 0 then scanJ (j + 1, st2)
                          else
                            let
                              val ujv = inv uj
                              val c1 = mul (ui, uj)
                              val c2 = mul (ui, ujv)
                              val c3 = mul (uj, ui)
                              val c4 = mul (ujv, ui)
                              fun bestCand (cand, best) =
                                let
                                  val wc = nielsenWeight cand
                                in
                                  case best of
                                    NONE =>
                                      (case compareNielsenWeight (wc, wi) of
                                         LESS => SOME (cand, wc)
                                       | _ => NONE)
                                  | SOME (_, wb) =>
                                      (case compareNielsenWeight (wc, wb) of
                                         LESS => SOME (cand, wc)
                                       | _ => best)
                                end
                              val best =
                                bestCand (c4, bestCand (c3, bestCand (c2, bestCand (c1, NONE))))
                            in
                              case best of
                                SOME (better, _) =>
                                  (Array.update (arr, i, orientCanonical better);
                                   (st2 + 1, true))
                              | NONE => scanJ (j + 1, st2 + 1)
                            end
                        end
                  in
                    scanJ (0, st)
                  end
              end
        in
          scanI (0, steps)
        end

      fun compact (arr : word array) : word list =
        let
          val m = Array.length arr
          fun go (i, acc) =
            if i >= m then List.rev acc
            else
              let
                val w = Array.sub (arr, i)
              in
                if Vector.length w = 0 then go (i + 1, acc)
                else go (i + 1, w :: acc)
              end
        in
          go (0, [])
        end

      fun loop (cur : word list, steps : int) : word list =
        let
          val arr = Array.fromList cur
          val m = Array.length arr
          val (steps', changed) = tryReduce (arr, m, steps)
          val next = compact arr
        in
          if changed then loop (next, steps')
          else ListSort.sort compareWordShortLex next
        end
    in
      loop (initList, 0)
    end

  (* ---- Stallings graph folding, trimming, and operations ---- *)

  (* Prune unreachable vertices and degree-1 non-root whiskers, then renumber with root -> 0. *)
  fun trimAndPack
      (r : int,
       numNodes : int,
       root : int,
       outArr : int IntMap.map array,
       inArr : int IntMap.map array) : subgroup =
    let
      (* Step 1: BFS reachability from root *)
      val reach = Array.array (numNodes, false)
      val () = Array.update (reach, root, true)
      fun bfs q =
        case Queue.dequeue q of
          NONE => ()
        | SOME (u, q1) =>
            let
              fun addNeighbors (m, qAcc) =
                IntMap.foldl (fn (v, qa) =>
                  if Array.sub (reach, v) then qa
                  else (Array.update (reach, v, true); Queue.enqueue (qa, v)))
                  qAcc m
              val q2 = addNeighbors (Array.sub (outArr, u), q1)
              val q3 = addNeighbors (Array.sub (inArr, u), q2)
            in
              bfs q3
            end
      val () = bfs (Queue.enqueue (Queue.empty, root))

      (* Step 2: Build pruned adjacency only on reachable vertices *)
      val alive = Array.tabulate (numNodes, fn i => Array.sub (reach, i))
      val outP =
        Array.tabulate (numNodes, fn u =>
          if Array.sub (alive, u) then
            IntMap.filter (fn v => Array.sub (alive, v)) (Array.sub (outArr, u))
          else IntMap.empty)
      val inP =
        Array.tabulate (numNodes, fn u =>
          if Array.sub (alive, u) then
            IntMap.filter (fn v => Array.sub (alive, v)) (Array.sub (inArr, u))
          else IntMap.empty)

      fun deg u = IntMap.size (Array.sub (outP, u)) + IntMap.size (Array.sub (inP, u))

      (* Enqueue all non-root alive vertices with degree <= 1 *)
      val initQ =
        let
          fun go (u, q) =
            if u >= numNodes then q
            else if u <> root andalso Array.sub (alive, u) andalso deg u <= 1 then
              go (u + 1, Queue.enqueue (q, u))
            else
              go (u + 1, q)
        in
          go (0, Queue.empty)
        end

      fun prune q =
        case Queue.dequeue q of
          NONE => ()
        | SOME (u, q1) =>
            if u = root orelse not (Array.sub (alive, u)) orelse deg u > 1 then
              prune q1
            else
              let
                val () = Array.update (alive, u, false)
                val outU = Array.sub (outP, u)
                val inU = Array.sub (inP, u)
                val () = Array.update (outP, u, IntMap.empty)
                val () = Array.update (inP, u, IntMap.empty)
                val q2 =
                  IntMap.foldli (fn (a, v, qa) =>
                    let
                      val () = Array.update (inP, v, IntMap.remove (Array.sub (inP, v), a))
                    in
                      if v <> root andalso Array.sub (alive, v) andalso deg v <= 1 then
                        Queue.enqueue (qa, v)
                      else qa
                    end) q1 outU
                val q3 =
                  IntMap.foldli (fn (a, v, qa) =>
                    let
                      val () = Array.update (outP, v, IntMap.remove (Array.sub (outP, v), a))
                    in
                      if v <> root andalso Array.sub (alive, v) andalso deg v <= 1 then
                        Queue.enqueue (qa, v)
                      else qa
                    end) q2 inU
              in
                prune q3
              end
      val () = prune initQ

      (* Step 3: Dense renumbering with root -> 0 *)
      val remap = Array.array (numNodes, ~1)
      val () = Array.update (remap, root, 0)
      fun assignIds (u, nextId) =
        if u >= numNodes then nextId
        else if u <> root andalso Array.sub (alive, u) then
          (Array.update (remap, u, nextId); assignIds (u + 1, nextId + 1))
        else
          assignIds (u + 1, nextId)
      val finalN = assignIds (0, 1)

      val finalOut = Array.array (finalN, IntMap.empty)
      val finalIn = Array.array (finalN, IntMap.empty)
      fun copyVert u =
        if u >= numNodes then ()
        else
          let
            val nu = Array.sub (remap, u)
          in
            if nu < 0 then copyVert (u + 1)
            else
              let
                val om =
                  IntMap.foldli (fn (a, v, m) =>
                    let val nv = Array.sub (remap, v)
                    in if nv >= 0 then IntMap.insert (m, a, nv) else m end)
                    IntMap.empty (Array.sub (outP, u))
                val im =
                  IntMap.foldli (fn (a, v, m) =>
                    let val nv = Array.sub (remap, v)
                    in if nv >= 0 then IntMap.insert (m, a, nv) else m end)
                    IntMap.empty (Array.sub (inP, u))
                val () = Array.update (finalOut, nu, om)
                val () = Array.update (finalIn, nu, im)
              in
                copyVert (u + 1)
              end
          end
      val () = copyVert 0
    in
      {
        rank = r,
        numVerts = finalN,
        outEdges = Vector.tabulate (finalN, fn i => Array.sub (finalOut, i)),
        inEdges = Vector.tabulate (finalN, fn i => Array.sub (finalIn, i))
      }
    end

  fun subgroupFromGens (bdg : budget) (g : t, gens : word list) : subgroup =
    let
      val r = #rank g
      val () = List.app (fn w => checkWordInRank ("FreeGroup.subgroupFromGens", r, w)) gens
      val maxStates = #maxFsaStates bdg
      val () =
        if maxStates < 1 then
          E.raiseError
            (E.Budget, "FreeGroup.subgroupFromGens",
             "maxFsaStates budget must be >= 1")
        else ()

      (* Build bouquet (rose) of loops for all non-empty words *)
      fun buildRose ([], nextV, edges) = (nextV, edges)
        | buildRose (w :: rest, nextV, edges) =
            let
              val len = Vector.length w
            in
              if len = 0 then buildRose (rest, nextV, edges)
              else
                let
                  val needed = nextV + (len - 1)
                  val () =
                    if needed > maxStates then
                      E.raiseError
                        (E.Budget, "FreeGroup.subgroupFromGens",
                         "rose vertex count " ^ Int.toString needed
                         ^ " exceeds maxFsaStates budget (" ^ Int.toString maxStates ^ ")")
                    else ()
                  fun addPath (i, curV, nv, es) =
                    if i >= len then (nv, es)
                    else
                      let
                        val x = Vector.sub (w, i)
                        val dstV = if i = len - 1 then 0 else nv
                        val nv' = if i = len - 1 then nv else nv + 1
                        val e =
                          if x > 0 then (curV, x, dstV)
                          else (dstV, ~x, curV)
                      in
                        addPath (i + 1, dstV, nv', e :: es)
                      end
                  val (nextV', edges') = addPath (0, 0, nextV, edges)
                in
                  buildRose (rest, nextV', edges')
                end
            end

      val (numV, initEdges) = buildRose (gens, 1, [])

      (* Union-Find with union-by-size *)
      val parent = Array.tabulate (numV, fn i => i)
      val compSize = Array.array (numV, 1)
      fun find x =
        let
          val p = Array.sub (parent, x)
        in
          if p = x then x
          else
            let
              val rt = find p
              val () = Array.update (parent, x, rt)
            in
              rt
            end
        end

      val outAdj : int IntMap.map array = Array.array (numV, IntMap.empty)
      val inAdj : int IntMap.map array = Array.array (numV, IntMap.empty)

      fun foldLoop (merges : (int * int) list, edges : (int * int * int) list) : unit =
        case merges of
          (x, y) :: mRest =>
            let
              val rx = find x
              val ry = find y
            in
              if rx = ry then foldLoop (mRest, edges)
              else
                let
                  val sx = Array.sub (compSize, rx)
                  val sy = Array.sub (compSize, ry)
                  val (keep, drop) = if sx >= sy then (rx, ry) else (ry, rx)
                  (* Detach all incident edges of drop BEFORE updating parent[drop] := keep *)
                  val dropOut = Array.sub (outAdj, drop)
                  val edges1 =
                    IntMap.foldli (fn (a, w, es) =>
                      let
                        val () = Array.update (outAdj, drop, IntMap.remove (Array.sub (outAdj, drop), a))
                        val () = Array.update (inAdj, w, IntMap.remove (Array.sub (inAdj, w), a))
                      in
                        (drop, a, w) :: es
                      end) edges dropOut
                  val dropIn = Array.sub (inAdj, drop)
                  val edges2 =
                    IntMap.foldli (fn (a, w, es) =>
                      let
                        val () = Array.update (inAdj, drop, IntMap.remove (Array.sub (inAdj, drop), a))
                        val () = Array.update (outAdj, w, IntMap.remove (Array.sub (outAdj, w), a))
                      in
                        (w, a, drop) :: es
                      end) edges1 dropIn
                  val () = Array.update (parent, drop, keep)
                  val () = Array.update (compSize, keep, sx + sy)
                in
                  foldLoop (mRest, edges2)
                end
            end
        | [] =>
            (case edges of
               [] => ()
             | (u0, a, v0) :: eRest =>
                 let
                   val u = find u0
                   val v = find v0
                 in
                   case IntMap.find (Array.sub (outAdj, u), a) of
                     SOME v' =>
                       if v' = v then foldLoop ([], eRest)
                       else foldLoop ([(v, v')], eRest)
                   | NONE =>
                       (case IntMap.find (Array.sub (inAdj, v), a) of
                          SOME u' =>
                            if u' = u then foldLoop ([], eRest)
                            else foldLoop ([(u, u')], eRest)
                        | NONE =>
                            (Array.update (outAdj, u, IntMap.insert (Array.sub (outAdj, u), a, v));
                             Array.update (inAdj, v, IntMap.insert (Array.sub (inAdj, v), a, u));
                             foldLoop ([], eRest)))
                 end)

      val () = foldLoop ([], initEdges)
      val root = find 0
    in
      trimAndPack (r, numV, root, outAdj, inAdj)
    end

  fun subgroupRank (h : subgroup) : int =
    let
      val eCount =
        Vector.foldl (fn (m, acc) => acc + IntMap.size m) 0 (#outEdges h)
    in
      eCount - #numVerts h + 1
    end

  fun subgroupBasis (h : subgroup) : word list =
    let
      val nv = #numVerts h
      val outE = #outEdges h
      val inE = #inEdges h

      (* BFS spanning tree from root 0 *)
      val visited = Array.array (nv, false)
      val pathTo = Array.array (nv, emptyWord)
      val () = Array.update (visited, 0, true)

      fun bfs (q, treeEdges) =
        case Queue.dequeue q of
          NONE => treeEdges
        | SOME (u, q1) =>
            let
              val pu = Array.sub (pathTo, u)
              val (q2, te2) =
                IntMap.foldli (fn (a, v, (qa, te)) =>
                  if Array.sub (visited, v) then (qa, te)
                  else
                    (Array.update (visited, v, true);
                     Array.update (pathTo, v, mul (pu, Vector.fromList [a]));
                     (Queue.enqueue (qa, v), PairSet.add (te, (u, a)))))
                  (q1, treeEdges) (Vector.sub (outE, u))
              val (q3, te3) =
                IntMap.foldli (fn (a, v, (qa, te)) =>
                  if Array.sub (visited, v) then (qa, te)
                  else
                    (Array.update (visited, v, true);
                     Array.update (pathTo, v, mul (pu, Vector.fromList [~a]));
                     (Queue.enqueue (qa, v), PairSet.add (te, (v, a)))))
                  (q2, te2) (Vector.sub (inE, u))
            in
              bfs (q3, te3)
            end

      val treeEdges = bfs (Queue.enqueue (Queue.empty, 0), PairSet.empty)

      (* Every directed edge (u, +a, v) not in treeEdges yields path(0->u) * a * path(0->v)^-1 *)
      fun collectBasis (u, acc) =
        if u >= nv then List.rev acc
        else
          let
            val pu = Array.sub (pathTo, u)
            val acc' =
              IntMap.foldli (fn (a, v, bs) =>
                if PairSet.member (treeEdges, (u, a)) then bs
                else
                  let
                    val pv = Array.sub (pathTo, v)
                    val gen = mul (mul (pu, Vector.fromList [a]), inv pv)
                  in
                    gen :: bs
                  end) acc (Vector.sub (outE, u))
          in
            collectBasis (u + 1, acc')
          end
    in
      collectBasis (0, [])
    end

  fun subgroupMember (h : subgroup, w : word) : bool =
    let
      val r = #rank h
      val () = checkWordInRank ("FreeGroup.subgroupMember", r, w)
      val outE = #outEdges h
      val inE = #inEdges h
      val len = Vector.length w
      fun trace (i, cur) =
        if i >= len then cur = 0
        else
          let
            val x = Vector.sub (w, i)
            val nextOpt =
              if x > 0 then IntMap.find (Vector.sub (outE, cur), x)
              else IntMap.find (Vector.sub (inE, cur), ~x)
          in
            case nextOpt of
              NONE => false
            | SOME nxt => trace (i + 1, nxt)
          end
    in
      trace (0, 0)
    end

  fun subgroupIndex (h : subgroup) : IntInf.int option =
    let
      val r = #rank h
      val nv = #numVerts h
      val outE = #outEdges h
      val inE = #inEdges h
      fun allComplete u =
        if u >= nv then true
        else
          IntMap.size (Vector.sub (outE, u)) = r
          andalso IntMap.size (Vector.sub (inE, u)) = r
          andalso allComplete (u + 1)
    in
      if r = 0 then SOME oneI
      else if allComplete 0 then SOME (IntInf.fromInt nv)
      else NONE
    end

  fun subgroupIntersect (bdg : budget) (h1 : subgroup, h2 : subgroup) : subgroup =
    if #rank h1 <> #rank h2 then
      E.raiseError
        (E.DimensionMismatch, "FreeGroup.subgroupIntersect",
         "subgroups belong to free groups of different ranks ("
         ^ Int.toString (#rank h1) ^ " vs " ^ Int.toString (#rank h2) ^ ")")
    else
      let
        val r = #rank h1
        val maxStates = #maxFsaStates bdg
        val () =
          if maxStates < 1 then
            E.raiseError
              (E.Budget, "FreeGroup.subgroupIntersect",
               "maxFsaStates budget must be >= 1")
          else ()
        val out1 = #outEdges h1
        val in1 = #inEdges h1
        val out2 = #outEdges h2
        val in2 = #inEdges h2

        (* BFS on pullback graph starting from (0, 0) *)
        fun bfs (q, idMap, nextId, edges) =
          case Queue.dequeue q of
            NONE => (nextId, edges)
          | SOME ((u1, u2, uid), q1) =>
              let
                fun discover (v1, v2, qa, im, nid) =
                  case PairMap.find (im, (v1, v2)) of
                    SOME vid => (vid, qa, im, nid)
                  | NONE =>
                      let
                        val () =
                          if nid + 1 > maxStates then
                            E.raiseError
                              (E.Budget, "FreeGroup.subgroupIntersect",
                               "pullback graph exceeded maxFsaStates budget ("
                               ^ Int.toString maxStates ^ ")")
                          else ()
                        val vid = nid
                        val im' = PairMap.insert (im, (v1, v2), vid)
                        val qa' = Queue.enqueue (qa, (v1, v2, vid))
                      in
                        (vid, qa', im', nid + 1)
                      end

                val (q2, idMap2, nextId2, edges2) =
                  IntMap.foldli (fn (a, v1, (qa, im, nid, es)) =>
                    case IntMap.find (Vector.sub (out2, u2), a) of
                      NONE => (qa, im, nid, es)
                    | SOME v2 =>
                        let
                          val (vid, qa', im', nid') = discover (v1, v2, qa, im, nid)
                        in
                          (qa', im', nid', (uid, a, vid) :: es)
                        end)
                    (q1, idMap, nextId, edges) (Vector.sub (out1, u1))

                val (q3, idMap3, nextId3, edges3) =
                  IntMap.foldli (fn (a, v1, (qa, im, nid, es)) =>
                    case IntMap.find (Vector.sub (in2, u2), a) of
                      NONE => (qa, im, nid, es)
                    | SOME v2 =>
                        let
                          val (vid, qa', im', nid') = discover (v1, v2, qa, im, nid)
                        in
                          (qa', im', nid', (vid, a, uid) :: es)
                        end)
                    (q2, idMap2, nextId2, edges2) (Vector.sub (in1, u1))
              in
                bfs (q3, idMap3, nextId3, edges3)
              end

        val initMap = PairMap.singleton ((0, 0), 0)
        val initQ = Queue.enqueue (Queue.empty, (0, 0, 0))
        val (numProdV, prodEdges) = bfs (initQ, initMap, 1, [])

        val outArr = Array.array (numProdV, IntMap.empty)
        val inArr = Array.array (numProdV, IntMap.empty)
        val () =
          List.app (fn (u, a, v) =>
            (Array.update (outArr, u, IntMap.insert (Array.sub (outArr, u), a, v));
             Array.update (inArr, v, IntMap.insert (Array.sub (inArr, v), a, u))))
            prodEdges
      in
        trimAndPack (r, numProdV, 0, outArr, inArr)
      end

  fun isFreeAutomorphism (bdg : budget) (g : t, images : word vector) : bool =
    if Vector.length images <> #rank g then
      E.raiseError
        (E.DimensionMismatch, "FreeGroup.isFreeAutomorphism",
         "images vector length " ^ Int.toString (Vector.length images)
         ^ " does not match free group rank " ^ Int.toString (#rank g))
    else
      let
        val h = subgroupFromGens bdg (g, Vector.foldr (op ::) [] images)
      in
        case subgroupIndex h of
          SOME idx => idx = oneI
        | NONE => false
      end
end
