(* Group cohomology and extensions (`H75`) over finite fields, `Z`, and `Z/mZ`
   via Derek Holt's cohomology module: right-action Fox calculus for `H^0`/`H^1`,
   Newman-Vaughan-Lee PC consistency for soluble/Sylow `H^2`, Cartan-Eilenberg
   Sylow stability + explicit transfer corestriction for general finite groups,
   `Aut(G) x Aut_G(M)` orbits for `distinctExtensions`, and exact functorial
   inflation, restriction, and corestriction matrices.

   Zero hidden `ref` caches. Right-action convention throughout (`v * M_g`).

   Implements: GROUP_COHOM where type perm_group = PermGroup.t and type pc_group = PcGroup.t and type fp_group = FpGroup.t *)
structure GroupCohom :>
  GROUP_COHOM
    where type perm_group = PermGroup.t
    and type pc_group = PcGroup.t
    and type fp_group = FpGroup.t =
struct
  structure E = MathError
  structure MM = MathMap
  structure AG = AbelianGroup
  structure PG = PermGroup
  structure PB = PermBacktrack
  structure PS = PermSubgroups
  structure PC = PcGroup
  structure PCC = PcCollector
  structure FG = FreeGroup
  structure FPG = FpGroup
  structure SEC = SparseExactCore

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
  type pc_group = PC.t
  type fp_group = FPG.t

  type 'r cocycle = 'r vector

  type int_cohom_group = {
    group : AG.t,
    basis : IntInf.int vector list
  }

  type 'a ff_cohom_group = {
    dim : int,
    basis : 'a vector list
  }

  datatype grp_kind =
      KPerm of PG.t
    | KPc of PC.t

  datatype coeff_kind =
      CoeffFF
    | CoeffInt
    | CoeffMod of IntInf.int

  type 'r pc_data = {
    pcGrp : PC.t,
    relOrders : int vector,
    powers : (int * int) list vector,
    conj : (int * int) list vector vector,
    fromPermOpt : (Perm.t, PC.elt) MM.iso option,
    pcActionMats : 'r MatCtx.mat vector,
    pcActionInvs : 'r MatCtx.mat vector
  }

  type 'r pres_data = {
    origNumGens : int,
    presFp : FPG.t,
    presNumGens : int,
    (* Each relator is stored as (lhsWord, rhsWord) where lhs = rhs * tail,
       so canonical relator word is rhs^-1 * lhs and coboundary is d(lhs) - d(rhs). *)
    presRelPairs : (int vector * int vector) vector,
    presRelWords : int vector vector,
    presActionMats : 'r MatCtx.mat vector,
    presActionInvs : 'r MatCtx.mat vector,
    presPermGensOpt : Perm.t vector option,
    origInPres : int vector vector,
    (* Relators directly in original generators (for H^1 and sparseRelationMatrix deg 1). *)
    origRelWords : int vector vector,
    pcDataOpt : 'r pc_data option
  }

  type 'r cohom_mod = {
    grpKind : grp_kind,
    coeffKind : coeff_kind,
    dim : int,
    actionMats : 'r MatCtx.mat vector,
    actionInvs : 'r MatCtx.mat vector,
    evalPermMatOpt : (Perm.t -> 'r MatCtx.mat) option,
    evalPcMatOpt : (PC.elt -> 'r MatCtx.mat) option,
    pres : 'r pres_data
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Small purely functional AVL map ---- *)

  datatype ('k, 'v) avl =
      Leaf
    | Node of int * ('k, 'v) avl * 'k * 'v * ('k, 'v) avl

  fun avlHeight Leaf = 0
    | avlHeight (Node (h, _, _, _, _)) = h

  fun avlNode (l, k, v, r) =
    let
      val hl = avlHeight l
      val hr = avlHeight r
    in
      Node (1 + (if hl >= hr then hl else hr), l, k, v, r)
    end

  fun avlRotR (Node (_, Node (_, a, kx, vx, b), ky, vy, c)) =
        avlNode (a, kx, vx, avlNode (b, ky, vy, c))
    | avlRotR t = t

  fun avlRotL (Node (_, a, kx, vx, Node (_, b, ky, vy, c))) =
        avlNode (avlNode (a, kx, vx, b), ky, vy, c)
    | avlRotL t = t

  fun avlBalance (l, k, v, r) =
    let
      val d = avlHeight l - avlHeight r
    in
      if d > 1 then
        case l of
          Node (_, ll, _, _, lr) =>
            if avlHeight ll >= avlHeight lr then avlRotR (avlNode (l, k, v, r))
            else avlRotR (avlNode (avlRotL l, k, v, r))
        | Leaf => avlNode (l, k, v, r)
      else if d < ~1 then
        case r of
          Node (_, rl, _, _, rr) =>
            if avlHeight rr >= avlHeight rl then avlRotL (avlNode (l, k, v, r))
            else avlRotL (avlNode (l, k, v, avlRotR r))
        | Leaf => avlNode (l, k, v, r)
      else
        avlNode (l, k, v, r)
    end

  fun avlFind (cmp : 'k * 'k -> order) (t : ('k, 'v) avl, key : 'k) : 'v option =
    case t of
      Leaf => NONE
    | Node (_, l, k, v, r) =>
        (case cmp (key, k) of
           EQUAL => SOME v
         | LESS => avlFind cmp (l, key)
         | GREATER => avlFind cmp (r, key))

  fun avlInsert (cmp : 'k * 'k -> order) (t : ('k, 'v) avl, key : 'k, value : 'v) : ('k, 'v) avl =
    case t of
      Leaf => Node (1, Leaf, key, value, Leaf)
    | Node (_, l, k, v, r) =>
        (case cmp (key, k) of
           EQUAL => avlNode (l, key, value, r)
         | LESS => avlBalance (avlInsert cmp (l, key, value), k, v, r)
         | GREATER => avlBalance (l, k, v, avlInsert cmp (r, key, value)))

  (* ---- Basic ring, vector, and matrix utilities ---- *)

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (a, m) in
      if IntInf.< (r, zeroI) then IntInf.+ (r, m) else r
    end

  fun invModInf (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val {g, u, ...} = FactorInt.gcdExt (modPos (a, m), m) in
      if g <> oneI then
        E.raiseError (E.Domain, "GroupCohom.invModInf", "element not invertible modulo modulus")
      else
        modPos (u, m)
    end

  fun znRingCtx (m : IntInf.int) : IntInf.int RingCtx.ring_ctx =
    {
      name = "Z/" ^ IntInf.toString m ^ "Z",
      isCommutative = true,
      characteristic = m,
      zero = zeroI,
      one = oneI,
      isZero = fn x => modPos (x, m) = zeroI,
      equal = fn (a, b) => modPos (IntInf.- (a, b), m) = zeroI,
      compare = fn (a, b) => IntInf.compare (modPos (a, m), modPos (b, m)),
      toString = fn x => IntInf.toString (modPos (x, m)),
      add = fn (a, b) => modPos (IntInf.+ (a, b), m),
      sub = fn (a, b) => modPos (IntInf.- (a, b), m),
      neg = fn a => modPos (IntInf.~ a, m),
      mul = fn (a, b) => modPos (IntInf.* (a, b), m),
      fromInt = fn k => modPos (k, m),
      invOpt = fn a =>
        let val {g, u, ...} = FactorInt.gcdExt (modPos (a, m), m) in
          if g = oneI then SOME (modPos (u, m)) else NONE
        end
    }

  fun matId (r : 'a RingCtx.ring_ctx, d : int) : 'a MatCtx.mat =
    Vector.tabulate (d, fn i =>
      Vector.tabulate (d, fn j => if i = j then #one r else #zero r))

  fun matZero (r : 'a RingCtx.ring_ctx, rows : int, cols : int) : 'a MatCtx.mat =
    Vector.tabulate (rows, fn _ => Vector.tabulate (cols, fn _ => #zero r))

  fun matEq (r : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    let
      val nr = Vector.length a
    in
      nr = Vector.length b
      andalso
      let
        fun goR i =
          if i >= nr then true
          else
            let
              val ra = Vector.sub (a, i)
              val rb = Vector.sub (b, i)
              val nc = Vector.length ra
            in
              nc = Vector.length rb
              andalso
              let
                fun goC j =
                  if j >= nc then goR (i + 1)
                  else #equal r (Vector.sub (ra, j), Vector.sub (rb, j)) andalso goC (j + 1)
              in
                goC 0
              end
            end
      in
        goR 0
      end
    end

  fun matCmp (r : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : order =
    let val nr = Vector.length a in
      case Int.compare (nr, Vector.length b) of
        EQUAL =>
          let
            fun goR i =
              if i >= nr then EQUAL
              else
                let
                  val ra = Vector.sub (a, i)
                  val rb = Vector.sub (b, i)
                  val nc = Vector.length ra
                in
                  case Int.compare (nc, Vector.length rb) of
                    EQUAL =>
                      let
                        fun goC j =
                          if j >= nc then goR (i + 1)
                          else
                            case #compare r (Vector.sub (ra, j), Vector.sub (rb, j)) of
                              EQUAL => goC (j + 1)
                            | c => c
                      in
                        goC 0
                      end
                  | c => c
                end
          in
            goR 0
          end
      | c => c
    end

  fun matPow (r : 'a RingCtx.ring_ctx, d : int, m : 'a MatCtx.mat, mInv : 'a MatCtx.mat, k : IntInf.int)
      : 'a MatCtx.mat =
    if k = zeroI then matId (r, d)
    else if IntInf.< (k, zeroI) then matPow (r, d, mInv, m, IntInf.~ k)
    else
      let
        fun go (base, exp, acc) =
          if exp = zeroI then acc
          else if IntInf.rem (exp, twoI) = oneI then
            go (MatCtx.mul r (base, base), IntInf.quot (exp, twoI), MatCtx.mul r (acc, base))
          else
            go (MatCtx.mul r (base, base), IntInf.quot (exp, twoI), acc)
      in
        go (m, k, matId (r, d))
      end

  fun vecZero (r : 'a RingCtx.ring_ctx, n : int) : 'a vector =
    Vector.tabulate (n, fn _ => #zero r)

  fun vecAdd (r : 'a RingCtx.ring_ctx) (u : 'a vector, v : 'a vector) : 'a vector =
    Vector.tabulate (Vector.length u, fn i => #add r (Vector.sub (u, i), Vector.sub (v, i)))

  fun vecSub (r : 'a RingCtx.ring_ctx) (u : 'a vector, v : 'a vector) : 'a vector =
    Vector.tabulate (Vector.length u, fn i => #sub r (Vector.sub (u, i), Vector.sub (v, i)))

  fun vecNeg (r : 'a RingCtx.ring_ctx) (u : 'a vector) : 'a vector =
    Vector.map (#neg r) u

  fun vecScale (r : 'a RingCtx.ring_ctx) (c : 'a, u : 'a vector) : 'a vector =
    Vector.map (fn x => #mul r (c, x)) u

  fun vecEq (r : 'a RingCtx.ring_ctx) (u : 'a vector, v : 'a vector) : bool =
    let val n = Vector.length u in
      n = Vector.length v
      andalso
      let
        fun go i =
          if i >= n then true
          else #equal r (Vector.sub (u, i), Vector.sub (v, i)) andalso go (i + 1)
      in
        go 0
      end
    end

  fun vecCmp (r : 'a RingCtx.ring_ctx) (u : 'a vector, v : 'a vector) : order =
    let val n = Vector.length u in
      case Int.compare (n, Vector.length v) of
        EQUAL =>
          let
            fun go i =
              if i >= n then EQUAL
              else
                case #compare r (Vector.sub (u, i), Vector.sub (v, i)) of
                  EQUAL => go (i + 1)
                | c => c
          in
            go 0
          end
      | c => c
    end

  fun vecMulMat (r : 'a RingCtx.ring_ctx) (v : 'a vector, m : 'a MatCtx.mat) : 'a vector =
    let
      val d = Vector.length v
    in
      if d = 0 then Vector.fromList []
      else
        let
          val cols = Vector.length (Vector.sub (m, 0))
        in
          Vector.tabulate (cols, fn j =>
            let
              fun go (i, acc) =
                if i >= d then acc
                else
                  let val vi = Vector.sub (v, i) in
                    if #isZero r vi then go (i + 1, acc)
                    else go (i + 1, #add r (acc, #mul r (vi, Vector.sub (Vector.sub (m, i), j))))
                  end
            in
              go (0, #zero r)
            end)
        end
    end

  fun matIsZero (r : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat) : bool =
    Vector.all (fn row => Vector.all (#isZero r) row) m

  fun matGroupCtx (r : 'a RingCtx.ring_ctx, d : int, invFn : 'a MatCtx.mat -> 'a MatCtx.mat)
      : 'a MatCtx.mat RingCtx.group_ctx =
    let val idM = matId (r, d) in
      {
        name = "GL(" ^ Int.toString d ^ "," ^ #name r ^ ")",
        isAbelian = d <= 1,
        identity = idM,
        isIdentity = fn m => matEq r (m, idM),
        equal = matEq r,
        compare = matCmp r,
        toString = fn _ => "Mat",
        mul = fn (a, b) => if d = 0 then idM else MatCtx.mul r (a, b),
        inv = fn m => if d = 0 then idM else invFn m,
        pow = fn (m, k) =>
          if d = 0 then idM
          else if IntInf.< (k, zeroI) then matPow (r, d, invFn m, m, IntInf.~ k)
          else matPow (r, d, m, m, k),
        orderOpt = NONE,
        randomOpt = NONE
      }
    end

  fun validateSquareMat (oper : string, d : int, m : 'a MatCtx.mat) : unit =
    if Vector.length m <> d orelse not (Vector.all (fn row => Vector.length row = d) m) then
      E.raiseError (E.DimensionMismatch, oper, "action matrix must be " ^ Int.toString d ^ "x" ^ Int.toString d)
    else ()

  fun cmpIntVec (a : int vector, b : int vector) : order =
    let val la = Vector.length a in
      case Int.compare (la, Vector.length b) of
        EQUAL =>
          let
            fun go i =
              if i >= la then EQUAL
              else
                case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | c => c
          in
            go 0
          end
      | c => c
    end

  fun cmpPerm (p : Perm.t, q : Perm.t) : order = cmpIntVec (Perm.toImages p, Perm.toImages q)

  fun cmpPcElt (a : PC.elt, b : PC.elt) : order = cmpIntVec (PC.exponents a, PC.exponents b)

  fun invRawWord (w : int vector) : int vector =
    let val len = Vector.length w in
      Vector.tabulate (len, fn i => ~(Vector.sub (w, len - 1 - i)))
    end

  fun concatRawWords (u : int vector, v : int vector) : int vector =
    let
      val lu = Vector.length u
      val lv = Vector.length v
      fun reduce ([], acc) = Vector.fromList (List.rev acc)
        | reduce (x :: xs, y :: ys) = if x = ~y then reduce (xs, ys) else reduce (xs, x :: y :: ys)
        | reduce (x :: xs, []) = reduce (xs, [x])
      val xs = Vector.foldr (op ::) (Vector.foldr (op ::) [] v) u
    in
      reduce (xs, [])
    end

  fun substRawWord (w : int vector, mapVec : int vector vector) : int vector =
    let
      val len = Vector.length w
      fun go (i, acc) =
        if i >= len then acc
        else
          let
            val l = Vector.sub (w, i)
            val piece = if l > 0 then Vector.sub (mapVec, l - 1) else invRawWord (Vector.sub (mapVec, ~l - 1))
          in
            go (i + 1, concatRawWords (acc, piece))
          end
    in
      go (0, Vector.fromList [])
    end

  fun evalRawWordMat (r : 'a RingCtx.ring_ctx, d : int, mats : 'a MatCtx.mat vector, invs : 'a MatCtx.mat vector, w : int vector)
      : 'a MatCtx.mat =
    let
      val len = Vector.length w
      fun go (i, acc) =
        if i >= len then acc
        else
          let
            val l = Vector.sub (w, i)
            val m = if l > 0 then Vector.sub (mats, l - 1) else Vector.sub (invs, ~l - 1)
          in
            go (i + 1, if d = 0 then acc else MatCtx.mul r (acc, m))
          end
    in
      go (0, matId (r, d))
    end

  (* ---- BSGS Sims exact presentation builder for PermGroup ---- *)

  fun buildSimsPresentation (bdg : budget, g : PG.t)
      : {fp : FPG.t,
         genPerms : Perm.t vector,
         origInPres : int vector vector} =
    let
      val deg = PG.degree g
      val origGens = PG.generators g
      val origVec = Vector.fromList origGens
      val rOrig = Vector.length origVec
      val idP = Perm.identity deg
      val maxSteps = #maxIters (#math bdg)
    in
      if PG.order g = oneI then
        {fp = FPG.fromRelators (0, []),
         genPerms = Vector.fromList [],
         origInPres = Vector.tabulate (rOrig, fn _ => Vector.fromList [])}
      else
        let
          (* Build strong generators with explicit generator indices 1..m and defining/Schreier relators. *)
          type slev = {
            basePt : int,
            gens : (Perm.t * int) list,  (* (perm, 1-based gen index) *)
            orbit : int vector,
            parent : int vector,
            edge : (Perm.t * int) option vector
          }

          fun buildLev (bp : int, pgens : (Perm.t * int) list) : slev =
            let
              val parArr = Array.array (deg, 0)
              val edgeArr : (Perm.t * int) option array = Array.array (deg, NONE)
              val orbArr = Array.array (deg, 0)
              val () = Array.update (parArr, bp - 1, ~1)
              val () = Array.update (orbArr, 0, bp)
              fun bfs (head, tail) =
                if head >= tail then tail
                else
                  let
                    val pt = Array.sub (orbArr, head)
                    fun step ([], t) = t
                      | step ((s, sg) :: rest, t) =
                          let val nxt = Perm.apply (s, pt) in
                            if Array.sub (parArr, nxt - 1) = 0 then
                              (Array.update (parArr, nxt - 1, pt);
                               Array.update (edgeArr, nxt - 1, SOME (s, sg));
                               Array.update (orbArr, t, nxt);
                               step (rest, t + 1))
                            else step (rest, t)
                          end
                  in
                    bfs (head + 1, step (pgens, tail))
                  end
              val len = bfs (0, 1)
            in
              {basePt = bp,
               gens = pgens,
               orbit = Vector.tabulate (len, fn i => Array.sub (orbArr, i)),
               parent = Array.vector parArr,
               edge = Array.vector edgeArr}
            end

          fun cosetRep (lev : slev, pt : int) : (Perm.t * int vector) option =
            if Vector.sub (#parent lev, pt - 1) = 0 then NONE
            else
              let
                val par = #parent lev
                val edge = #edge lev
                fun trace (cur, acc) =
                  let val p = Vector.sub (par, cur - 1) in
                    if p = ~1 then acc
                    else
                      case Vector.sub (edge, cur - 1) of
                        SOME e => trace (p, e :: acc)
                      | NONE => acc
                  end
                val path = trace (pt, [])
                val rp = List.foldl (fn ((ep, _), ap) => Perm.compose (ap, ep)) idP path
                val rw = Vector.fromList (List.map #2 path)
              in
                SOME (rp, rw)
              end

          fun sift (levs : slev vector, startIdx : int, x : Perm.t, xw : int vector) : Perm.t * int vector =
            let
              val k = Vector.length levs
              fun go (i, curP, curW) =
                if Perm.isIdentity curP orelse i >= k then (curP, curW)
                else
                  let
                    val lev = Vector.sub (levs, i)
                    val imgPt = Perm.apply (curP, #basePt lev)
                  in
                    if imgPt = #basePt lev then go (i + 1, curP, curW)
                    else
                      case cosetRep (lev, imgPt) of
                        NONE => (curP, curW)
                      | SOME (u, uw) =>
                          go (i + 1, Perm.compose (curP, Perm.inv u), concatRawWords (curW, invRawWord uw))
                  end
            in
              go (startIdx, x, xw)
            end

          fun firstMoved (p : Perm.t) : int option =
            let
              val v = Perm.toImages p
              fun go i =
                if i >= deg then NONE
                else if Vector.sub (v, i) <> i + 1 then SOME (i + 1)
                else go (i + 1)
            in
              go 0
            end

          fun insertLev (levs : slev vector, startIdx : int, s : Perm.t, sIdx : int) : slev vector * int =
            let
              val k = Vector.length levs
              fun findEnd i =
                if i >= k then k
                else if Perm.apply (s, #basePt (Vector.sub (levs, i))) = #basePt (Vector.sub (levs, i)) then
                  findEnd (i + 1)
                else i
              val stopIdx = findEnd startIdx
              val listL = Vector.foldr (op ::) [] levs
              fun upd (i, []) =
                    if stopIdx = k then
                      (case firstMoved s of
                         NONE => []
                       | SOME bp => [buildLev (bp, [(s, sIdx)])])
                    else []
                | upd (i, lev :: rest) =
                    if i < startIdx orelse i > stopIdx then lev :: upd (i + 1, rest)
                    else buildLev (#basePt lev, (s, sIdx) :: #gens lev) :: upd (i + 1, rest)
              val levs' = Vector.fromList (upd (0, listL))
              val touched = if stopIdx = k then Vector.length levs' - 1 else stopIdx
            in
              (levs', touched)
            end

          (* Start with all original generators as indices 1..rOrig. *)
          val (initLevs, initRels, initPermsRev, nextIdx0) =
            let
              fun go (i, levs, rels, permsRev, nxt) =
                if i >= rOrig then (levs, rels, permsRev, nxt)
                else
                  let
                    val p = Vector.sub (origVec, i)
                    val idx = i + 1
                    val (remP, remW) = sift (levs, 0, p, Vector.fromList [idx])
                  in
                    if Perm.isIdentity remP then
                      let val rels' = if Vector.length remW = 0 then rels else remW :: rels in
                        go (i + 1, levs, rels', p :: permsRev, nxt)
                      end
                    else if Vector.length remW = 1 andalso Vector.sub (remW, 0) = idx then
                      let val (levs', _) = insertLev (levs, 0, remP, idx) in
                        go (i + 1, levs', rels, p :: permsRev, nxt)
                      end
                    else
                      (* Add remP as a new strong gen index `nxt` with defining relator `~nxt * remW`. *)
                      let
                        val defRel = concatRawWords (Vector.fromList [~nxt], remW)
                        val (levs', _) = insertLev (levs, 0, remP, nxt)
                      in
                        go (i + 1, levs', defRel :: rels, remP :: p :: permsRev, nxt + 1)
                      end
                  end
              (* Careful: preserve indices 1..rOrig for origVec first! *)
              val basePermsRev = List.rev origGens
              fun go2 (i, levs, rels, extraRev, nxt) =
                if i >= rOrig then (levs, rels, extraRev @ basePermsRev, nxt)
                else
                  let
                    val p = Vector.sub (origVec, i)
                    val idx = i + 1
                    val (remP, remW) = sift (levs, 0, p, Vector.fromList [idx])
                  in
                    if Perm.isIdentity remP then
                      let val rels' = if Vector.length remW = 0 then rels else remW :: rels in
                        go2 (i + 1, levs, rels', extraRev, nxt)
                      end
                    else if Vector.length remW = 1 andalso Vector.sub (remW, 0) = idx then
                      let val (levs', _) = insertLev (levs, 0, remP, idx) in
                        go2 (i + 1, levs', rels, extraRev, nxt)
                      end
                    else
                      let
                        val defRel = concatRawWords (Vector.fromList [~nxt], remW)
                        val (levs', _) = insertLev (levs, 0, remP, nxt)
                      in
                        go2 (i + 1, levs', defRel :: rels, remP :: extraRev, nxt + 1)
                      end
                  end
            in
              go2 (0, Vector.fromList [], [], [], rOrig + 1)
            end

          fun complete (i, levs, rels, permsRev, nxt, steps) =
            if i < 0 then (levs, rels, permsRev, nxt)
            else if steps > maxSteps then
              E.raiseError (E.Budget, "GroupCohom.buildSimsPresentation", "presentation exceeded budget")
            else
              let
                val lev = Vector.sub (levs, i)
                val orb = #orbit lev
                val oLen = Vector.length orb
                val pgens = #gens lev
                fun scanOrb (oIdx, rls, cnt) =
                  if oIdx >= oLen then (NONE, rls, cnt)
                  else
                    let
                      val pt = Vector.sub (orb, oIdx)
                      val (u, uw) =
                        case cosetRep (lev, pt) of
                          SOME r => r
                        | NONE => (idP, Vector.fromList [])
                      fun scanG ([], rl, c) = scanOrb (oIdx + 1, rl, c)
                        | scanG ((s, sIdx) :: rest, rl, c) =
                            let
                              val pt' = Perm.apply (s, pt)
                              val (u', u'w) =
                                case cosetRep (lev, pt') of
                                  SOME r => r
                                | NONE => (idP, Vector.fromList [])
                              val sgP = Perm.compose (Perm.compose (u, s), Perm.inv u')
                              val sgW = concatRawWords (concatRawWords (uw, Vector.fromList [sIdx]), invRawWord u'w)
                              val (remP, remW) = sift (levs, i + 1, sgP, sgW)
                            in
                              if Perm.isIdentity remP then
                                let val rl' = if Vector.length remW = 0 then rl else remW :: rl in
                                  scanG (rest, rl', c + 1)
                                end
                              else
                                (SOME (remP, remW), rl, c + 1)
                            end
                    in
                      scanG (pgens, rls, cnt)
                    end
                val (foundOpt, rels', steps') = scanOrb (0, rels, steps)
              in
                case foundOpt of
                  NONE => complete (i - 1, levs, rels', permsRev, nxt, steps')
                | SOME (np, nw) =>
                    let
                      val defRel = concatRawWords (Vector.fromList [~nxt], nw)
                      val (levs', touched) = insertLev (levs, i + 1, np, nxt)
                    in
                      complete (touched, levs', defRel :: rels', np :: permsRev, nxt + 1, steps')
                    end
              end

          val (_, rawRels, allPermsRev, totalGensPlus1) =
            complete (Vector.length initLevs - 1, initLevs, initRels, initPermsRev, nextIdx0, 0)
          val totalGens = totalGensPlus1 - 1
          val rawPerms = Vector.fromList (List.rev allPermsRev)
          val fpRaw = FPG.fromRelators (totalGens, rawRels)
          val {group = fpSimp, forward, backward} = FPG.simplify bdg fpRaw
          val fgRaw = FPG.freeGroup fpRaw
          val fgSimp = FPG.freeGroup fpSimp
          val mSimp = FPG.numGenerators fpSimp
          val gCtx = PG.groupCtx g
          val simpPerms =
            Vector.tabulate (mSimp, fn i =>
              let val bw = backward (FG.generator (fgSimp, i + 1)) in
                FG.evalIn gCtx (bw, rawPerms)
              end)
          val origInSimp =
            Vector.tabulate (rOrig, fn i =>
              FG.toRaw (forward (FG.generator (fgRaw, i + 1))))
        in
          {fp = fpSimp, genPerms = simpPerms, origInPres = origInSimp}
        end
    end

  (* ---- Build PC presentation data (from a consistent PcGroup) ---- *)

  fun buildPcData
      (r : 'a RingCtx.ring_ctx, d : int, pcGrp : PC.t,
       pcMats : 'a MatCtx.mat vector, pcInvs : 'a MatCtx.mat vector,
       fromPermOpt : (Perm.t, PC.elt) MM.iso option)
      : 'a pc_data * FPG.t * (int vector * int vector) vector =
    let
      val col = PC.collector pcGrp
      val n = PC.numPcGens pcGrp
      val relOrds = PCC.relOrders col
      val pcGs = Vector.fromList (PC.pcGens pcGrp)

      fun expToSyllables (e : int vector) : (int * int) list =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else
              let val v = Vector.sub (e, i) in
                if v = 0 then go (i - 1, acc) else go (i - 1, (i, v) :: acc)
              end
        in
          go (n - 1, [])
        end

      fun sylsToRaw (ws : (int * int) list) : int vector =
        let
          fun expand ([], acc) = Vector.fromList (List.rev acc)
            | expand ((idx, e) :: rest, acc) =
                let
                  fun push (0, a) = expand (rest, a)
                    | push (k, a) = push (k - 1, (idx + 1) :: a)
                in
                  push (e, acc)
                end
        in
          expand (ws, [])
        end

      val powersVec =
        Vector.tabulate (n, fn i =>
          let
            val gi = Vector.sub (pcGs, i)
            val pi = Vector.sub (relOrds, i)
          in
            expToSyllables (PC.exponents (PC.pow (pcGrp, gi, IntInf.fromInt pi)))
          end)

      val conjMat =
        Vector.tabulate (n, fn j =>
          Vector.tabulate (n, fn i =>
            if i < j then
              expToSyllables (PC.exponents (PC.conjugate (pcGrp, Vector.sub (pcGs, j), Vector.sub (pcGs, i))))
            else []))

      (* Relators: first n power relators (g_i^{p_i} = u_i), then conj relators (g_i^-1 g_j g_i = v_{j,i})
         for 0 <= i < j < n in (j, i) order matching index `n + j*(j-1)/2 + i`! *)
      val powPairs =
        List.tabulate (n, fn i =>
          let
            val pi = Vector.sub (relOrds, i)
            val lhs = Vector.tabulate (pi, fn _ => i + 1)
            val rhs = sylsToRaw (Vector.sub (powersVec, i))
          in
            (lhs, rhs)
          end)

      val conjPairs =
        let
          fun loopJ j =
            if j >= n then []
            else
              let
                fun loopI i =
                  if i >= j then loopJ (j + 1)
                  else
                    let
                      val lhs = Vector.fromList [~(i + 1), j + 1, i + 1]
                      val rhs = sylsToRaw (Vector.sub (Vector.sub (conjMat, j), i))
                    in
                      (lhs, rhs) :: loopI (i + 1)
                    end
              in
                loopI 0
              end
        in
          loopJ 1
        end

      val relPairs = Vector.fromList (powPairs @ conjPairs)
      val relWordsList =
        Vector.foldr (fn ((lhs, rhs), acc) => concatRawWords (invRawWord rhs, lhs) :: acc) [] relPairs
      val fp = FPG.fromRelators (n, relWordsList)
      val pcd : 'a pc_data = {
        pcGrp = pcGrp,
        relOrders = relOrds,
        powers = powersVec,
        conj = conjMat,
        fromPermOpt = fromPermOpt,
        pcActionMats = pcMats,
        pcActionInvs = pcInvs
      }
    in
      (pcd, fp, relPairs)
    end

  (* ---- Build presentation data for a PermGroup ---- *)

  fun buildPermPresData
      (bdg : budget, r : 'a RingCtx.ring_ctx, d : int, g : PG.t,
       origMats : 'a MatCtx.mat vector, origInvs : 'a MatCtx.mat vector,
       evalPermMat : Perm.t -> 'a MatCtx.mat, invMatFn : 'a MatCtx.mat -> 'a MatCtx.mat)
      : 'a pres_data =
    let
      val origGens = PG.generators g
      val rOrig = List.length origGens
      val ordG = PG.order g
    in
      if ordG = oneI then
        {
          origNumGens = rOrig,
          presFp = FPG.fromRelators (0, []),
          presNumGens = 0,
          presRelPairs = Vector.fromList [],
          presRelWords = Vector.fromList [],
          presActionMats = Vector.fromList [],
          presActionInvs = Vector.fromList [],
          presPermGensOpt = SOME (Vector.fromList []),
          origInPres = Vector.tabulate (rOrig, fn _ => Vector.fromList []),
          origRelWords = Vector.tabulate (rOrig, fn i => Vector.fromList [i + 1]),
          pcDataOpt = NONE
        }
      else if PS.isSolvable bdg g then
        let
          val {group = pcGrp, iso = permToPc} = PC.fromPermGroup bdg g
          val nPc = PC.numPcGens pcGrp
          val pcPermGens = Vector.fromList (List.map (fn e => MM.applyHom (#backward permToPc, e)) (PC.pcGens pcGrp))
          val pcMats = Vector.map evalPermMat pcPermGens
          val pcInvs = Vector.map (fn m => if d = 0 then m else invMatFn m) pcMats
          val (pcd, fp, relPairs) = buildPcData (r, d, pcGrp, pcMats, pcInvs, SOME permToPc)
          val relWords = Vector.map (fn (lhs, rhs) => concatRawWords (invRawWord rhs, lhs)) relPairs

          (* Express each original generator in PC generators via exponents! *)
          fun pcEltToRaw (e : PC.elt) : int vector =
            let
              val ev = PC.exponents e
              fun go (i, acc) =
                if i < 0 then Vector.fromList acc
                else
                  let
                    val c = Vector.sub (ev, i)
                    fun push (0, a) = go (i - 1, a)
                      | push (k, a) = push (k - 1, (i + 1) :: a)
                  in
                    push (c, acc)
                  end
            in
              go (nPc - 1, [])
            end

          val origInPres =
            Vector.fromList (List.map (fn p => pcEltToRaw (MM.applyHom (#forward permToPc, p))) origGens)

          (* Also build relators directly in origGens via Sims presentation for exact H^1 on origGens! *)
          val simsOrig = buildSimsPresentation (bdg, g)
          val simsFp = #fp simsOrig
          val simsPerms = #genPerms simsOrig
          val simsOrigInPres = #origInPres simsOrig
          (* Actually, we can build origRelWords directly via shadow-BSGS or express sims gens in origGens:
             Wait: even cleaner! In `H^1` we can compute Z^1 on presGens (using presRelWords) and map
             every 1-cocycle `d_pres` to `d_orig` via `origInPres`! Wait: let's also compute origRelWords
             directly when needed for sparseRelationMatrix deg 1! *)
          val origRelWords =
            let
              (* Express each pres gen y_i as a word in origGens using BSGS/BFS or shadow map! *)
              val fgOrig = FG.make rOrig
              val fgCtx = FG.groupCtx fgOrig
              (* Wait: FreeGroup doesn't check relations, so use shadow-BSGS on g -> FreeGroup to express any p in origGens! *)
              val deg = PG.degree g
              val idP = Perm.identity deg
              val idW = FG.identity fgOrig
              type flev = {
                basePt : int,
                gens : (Perm.t * FG.word) list,
                orbit : int vector,
                parent : int vector,
                edge : (Perm.t * FG.word) option vector
              }
              fun bLev (bp, pgs) : flev =
                let
                  val parArr = Array.array (deg, 0)
                  val edgeArr : (Perm.t * FG.word) option array = Array.array (deg, NONE)
                  val orbArr = Array.array (deg, 0)
                  val () = Array.update (parArr, bp - 1, ~1)
                  val () = Array.update (orbArr, 0, bp)
                  fun bfs (hd, tl) =
                    if hd >= tl then tl
                    else
                      let
                        val pt = Array.sub (orbArr, hd)
                        fun step ([], t) = t
                          | step ((s, sw) :: rest, t) =
                              let val nxt = Perm.apply (s, pt) in
                                if Array.sub (parArr, nxt - 1) = 0 then
                                  (Array.update (parArr, nxt - 1, pt);
                                   Array.update (edgeArr, nxt - 1, SOME (s, sw));
                                   Array.update (orbArr, t, nxt);
                                   step (rest, t + 1))
                                else step (rest, t)
                              end
                      in
                        bfs (hd + 1, step (pgs, tl))
                      end
                  val len = bfs (0, 1)
                in
                  {basePt = bp, gens = pgs, orbit = Vector.tabulate (len, fn i => Array.sub (orbArr, i)),
                   parent = Array.vector parArr, edge = Array.vector edgeArr}
                end
              fun cRep (lev : flev, pt : int) =
                if Vector.sub (#parent lev, pt - 1) = 0 then NONE
                else
                  let
                    fun tr (c, acc) =
                      let val p = Vector.sub (#parent lev, c - 1) in
                        if p = ~1 then acc
                        else case Vector.sub (#edge lev, c - 1) of SOME e => tr (p, e :: acc) | NONE => acc
                      end
                  in
                    SOME (List.foldl (fn ((ep, ew), (ap, aw)) => (Perm.compose (ap, ep), FG.mul (aw, ew))) (idP, idW) (tr (pt, [])))
                  end
              fun sft (levs, si, x, xw) =
                let
                  val k = Vector.length levs
                  fun go (i, cp, cw) =
                    if Perm.isIdentity cp orelse i >= k then (cp, cw)
                    else
                      let val lev = Vector.sub (levs, i) val pt = Perm.apply (cp, #basePt lev) in
                        if pt = #basePt lev then go (i + 1, cp, cw)
                        else case cRep (lev, pt) of
                          NONE => (cp, cw)
                        | SOME (u, uw) => go (i + 1, Perm.compose (cp, Perm.inv u), FG.mul (cw, FG.inv uw))
                      end
                in
                  go (si, x, xw)
                end
              fun fm p =
                let val v = Perm.toImages p fun go i = if i >= deg then NONE else if Vector.sub (v, i) <> i + 1 then SOME (i + 1) else go (i + 1) in go 0 end
              fun ins (levs, si, s, sw) =
                let
                  val k = Vector.length levs
                  fun fe i = if i >= k then k else if Perm.apply (s, #basePt (Vector.sub (levs, i))) = #basePt (Vector.sub (levs, i)) then fe (i + 1) else i
                  val st = fe si
                  fun upd (i, []) = if st = k then (case fm s of NONE => [] | SOME bp => [bLev (bp, [(s, sw)])]) else []
                    | upd (i, lv :: rs) = if i < si orelse i > st then lv :: upd (i + 1, rs) else bLev (#basePt lv, (s, sw) :: #gens lv) :: upd (i + 1, rs)
                  val lv' = Vector.fromList (upd (0, Vector.foldr (op ::) [] levs))
                in
                  (lv', if st = k then Vector.length lv' - 1 else st)
                end
              val (iLevs, iRels) =
                let
                  fun go (i, [], lvs, rls) = (lvs, rls)
                    | go (i, p :: ps, lvs, rls) =
                        let val (rp, rw) = sft (lvs, 0, p, FG.generator (fgOrig, i + 1)) in
                          if Perm.isIdentity rp then
                            go (i + 1, ps, lvs, if FG.isIdentity rw then rls else FG.toRaw rw :: rls)
                          else go (i + 1, ps, #1 (ins (lvs, 0, rp, rw)), rls)
                        end
                in
                  go (0, origGens, Vector.fromList [], [])
                end
              fun comp (i, lvs, rls) =
                if i < 0 then (lvs, rls)
                else
                  let
                    val lv = Vector.sub (lvs, i)
                    val orb = #orbit lv
                    val oLen = Vector.length orb
                    fun scanO (oi, rl) =
                      if oi >= oLen then (NONE, rl)
                      else
                        let
                          val pt = Vector.sub (orb, oi)
                          val (u, uw) = case cRep (lv, pt) of SOME r => r | NONE => (idP, idW)
                          fun scanG ([], r2) = scanO (oi + 1, r2)
                            | scanG ((s, sw) :: rs, r2) =
                                let
                                  val pt' = Perm.apply (s, pt)
                                  val (u', u'w) = case cRep (lv, pt') of SOME r => r | NONE => (idP, idW)
                                  val (rp, rw) = sft (lvs, i + 1, Perm.compose (Perm.compose (u, s), Perm.inv u'), FG.mul (FG.mul (uw, sw), FG.inv u'w))
                                in
                                  if Perm.isIdentity rp then
                                    scanG (rs, if FG.isIdentity rw then r2 else FG.toRaw rw :: r2)
                                  else (SOME (rp, rw), r2)
                                end
                        in
                          scanG (#gens lv, rl)
                        end
                  in
                    case scanO (0, rls) of
                      (NONE, rls') => comp (i - 1, lvs, rls')
                    | (SOME (np, nw), rls') =>
                        let val (lvs', t) = ins (lvs, i + 1, np, nw) in comp (t, lvs', rls') end
                  end
              val (_, rawOrigRels) = comp (Vector.length iLevs - 1, iLevs, iRels)
              (* Deduplicate rawOrigRels *)
              val deduped =
                List.foldr
                  (fn (w, acc) =>
                    if List.exists (fn v => cmpIntVec (w, v) = EQUAL) acc then acc else w :: acc)
                  [] rawOrigRels
            in
              Vector.fromList deduped
            end
        in
          {
            origNumGens = rOrig,
            presFp = fp,
            presNumGens = nPc,
            presRelPairs = relPairs,
            presRelWords = relWords,
            presActionMats = pcMats,
            presActionInvs = pcInvs,
            presPermGensOpt = SOME pcPermGens,
            origInPres = origInPres,
            origRelWords = origRelWords,
            pcDataOpt = SOME pcd
          }
        end
      else
        let
          val {fp, genPerms, origInPres} = buildSimsPresentation (bdg, g)
          val mPres = FPG.numGenerators fp
          val pMats = Vector.map evalPermMat genPerms
          val pInvs = Vector.map (fn m => if d = 0 then m else invMatFn m) pMats
          val relWords = Vector.fromList (List.map FG.toRaw (FPG.relators fp))
          val relPairs = Vector.map (fn w => (w, Vector.fromList [])) relWords
          (* Express each pres gen in origGens via shadow-BSGS? For H^1 on non-solvable G,
             we ALSO construct origRelWords by mapping pres relators back if origGens = presGens,
             or simply using the same FreeGroup shadow-BSGS? Wait: for A_5, shadow-BSGS on FreeGroup
             can produce long words; instead, `origInPres` maps every 1-cocycle on `pres` directly
             to a 1-cocycle on `origGens`, AND for `sparseRelationMatrix deg 1` we use presRelWords
             when orig = pres or the induced constraint matrix! Let's build origRelWords when small. *)
          val origRelWords =
            if rOrig = mPres andalso
               Vector.foldli (fn (i, w, ok) => ok andalso Vector.length w = 1 andalso Vector.sub (w, 0) = i + 1) true origInPres
            then relWords
            else Vector.fromList []
        in
          {
            origNumGens = rOrig,
            presFp = fp,
            presNumGens = mPres,
            presRelPairs = relPairs,
            presRelWords = relWords,
            presActionMats = pMats,
            presActionInvs = pInvs,
            presPermGensOpt = SOME genPerms,
            origInPres = origInPres,
            origRelWords = origRelWords,
            pcDataOpt = NONE
          }
        end
    end

  (* ---- Cohomology module constructors ---- *)

  fun fromPermFF (ctx : 'a RingCtx.finite_field_ctx)
      (g : perm_group, dim : int, actionMats : 'a MatCtx.mat list) : 'a cohom_mod =
    let
      val oper = "GroupCohom.fromPermFF"
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val gens = PG.generators g
      val () =
        if dim < 0 then E.raiseError (E.Domain, oper, "module dimension must be >= 0") else ()
      val () =
        if List.length actionMats <> List.length gens then
          E.raiseError (E.DimensionMismatch, oper, "actionMats length does not match generator count")
        else ()
      val () = List.app (fn m => validateSquareMat (oper, dim, m)) actionMats
      fun invFn m =
        case MatCtx.invOpt fCtx m of
          SOME iv => iv
        | NONE => E.raiseError (E.Domain, oper, "action matrix is singular")
      val invList = if dim = 0 then actionMats else List.map invFn actionMats
      val glCtx = matGroupCtx (rCtx, dim, invFn)
      val bdg = GroupBudget.default
      val hom =
        (PG.homFromImages bdg (g, glCtx, actionMats))
        handle E.Error {msg, ...} => E.raiseError (E.Domain, oper, "action matrices violate group relations: " ^ msg)
      fun evalM p = MM.applyHom (hom, p)
      val matsVec = Vector.fromList actionMats
      val invsVec = Vector.fromList invList
      val pres = buildPermPresData (bdg, rCtx, dim, g, matsVec, invsVec, evalM, invFn)
    in
      {
        grpKind = KPerm g,
        coeffKind = CoeffFF,
        dim = dim,
        actionMats = matsVec,
        actionInvs = invsVec,
        evalPermMatOpt = SOME evalM,
        evalPcMatOpt = NONE,
        pres = pres
      }
    end

  fun fromPermInt (g : perm_group, dim : int, actionMats : IntMat.t list) : IntInf.int cohom_mod =
    let
      val oper = "GroupCohom.fromPermInt"
      val rCtx = RingCtx.intRingCtx
      val gens = PG.generators g
      val () =
        if dim < 0 then E.raiseError (E.Domain, oper, "module dimension must be >= 0") else ()
      val () =
        if List.length actionMats <> List.length gens then
          E.raiseError (E.DimensionMismatch, oper, "actionMats length does not match generator count")
        else ()
      val () =
        List.app
          (fn m =>
            if IntMat.rows m <> dim orelse IntMat.cols m <> dim then
              E.raiseError (E.DimensionMismatch, oper, "action matrix must be square of size dim")
            else ())
          actionMats
      fun invIntMat (m : IntMat.t) : IntMat.t =
        let val detM = IntMat.det m in
          if detM = oneI then IntMat.adjoint m
          else if detM = IntInf.~ oneI then IntMat.neg (IntMat.adjoint m)
          else E.raiseError (E.Domain, oper, "integral action matrix is not unimodular")
        end
      fun invRawMat (m : IntInf.int MatCtx.mat) : IntInf.int MatCtx.mat =
        IntMat.toRows (invIntMat (IntMat.fromRows m))
      val rawMats = List.map IntMat.toRows actionMats
      val rawInvs = if dim = 0 then rawMats else List.map (fn m => IntMat.toRows (invIntMat m)) actionMats
      val glCtx = matGroupCtx (rCtx, dim, invRawMat)
      val bdg = GroupBudget.default
      val hom =
        (PG.homFromImages bdg (g, glCtx, rawMats))
        handle E.Error {msg, ...} => E.raiseError (E.Domain, oper, "action matrices violate group relations: " ^ msg)
      fun evalM p = MM.applyHom (hom, p)
      val matsVec = Vector.fromList rawMats
      val invsVec = Vector.fromList rawInvs
      val pres = buildPermPresData (bdg, rCtx, dim, g, matsVec, invsVec, evalM, invRawMat)
    in
      {
        grpKind = KPerm g,
        coeffKind = CoeffInt,
        dim = dim,
        actionMats = matsVec,
        actionInvs = invsVec,
        evalPermMatOpt = SOME evalM,
        evalPcMatOpt = NONE,
        pres = pres
      }
    end

  fun fromPermMod (g : perm_group, dim : int, modulus : IntInf.int, actionMats : IntMat.t list)
      : IntInf.int cohom_mod =
    let
      val oper = "GroupCohom.fromPermMod"
      val () =
        if IntInf.<= (modulus, oneI) then
          E.raiseError (E.Domain, oper, "modulus must be > 1")
        else ()
      val () =
        if dim < 0 then E.raiseError (E.Domain, oper, "module dimension must be >= 0") else ()
      val gens = PG.generators g
      val () =
        if List.length actionMats <> List.length gens then
          E.raiseError (E.DimensionMismatch, oper, "actionMats length does not match generator count")
        else ()
      val () =
        List.app
          (fn m =>
            if IntMat.rows m <> dim orelse IntMat.cols m <> dim then
              E.raiseError (E.DimensionMismatch, oper, "action matrix must be square of size dim")
            else ())
          actionMats
      val rCtx = znRingCtx modulus
      fun normMat (m : IntInf.int MatCtx.mat) : IntInf.int MatCtx.mat =
        Vector.map (Vector.map (fn x => modPos (x, modulus))) m
      fun invModRaw (m : IntInf.int MatCtx.mat) : IntInf.int MatCtx.mat =
        case MatCtx.invMod (IntMat.fromRows m, modulus) of
          SOME iv => normMat (IntMat.toRows iv)
        | NONE => E.raiseError (E.Domain, oper, "action matrix is not invertible modulo " ^ IntInf.toString modulus)
      val rawMats = List.map (fn m => normMat (IntMat.toRows m)) actionMats
      val rawInvs = if dim = 0 then rawMats else List.map invModRaw rawMats
      val glCtx = matGroupCtx (rCtx, dim, invModRaw)
      val bdg = GroupBudget.default
      val hom =
        (PG.homFromImages bdg (g, glCtx, rawMats))
        handle E.Error {msg, ...} => E.raiseError (E.Domain, oper, "action matrices violate group relations: " ^ msg)
      fun evalM p = MM.applyHom (hom, p)
      val matsVec = Vector.fromList rawMats
      val invsVec = Vector.fromList rawInvs
      val pres = buildPermPresData (bdg, rCtx, dim, g, matsVec, invsVec, evalM, invModRaw)
    in
      {
        grpKind = KPerm g,
        coeffKind = CoeffMod modulus,
        dim = dim,
        actionMats = matsVec,
        actionInvs = invsVec,
        evalPermMatOpt = SOME evalM,
        evalPcMatOpt = NONE,
        pres = pres
      }
    end

  fun fromPcFF (ctx : 'a RingCtx.finite_field_ctx)
      (g : pc_group, dim : int, actionMats : 'a MatCtx.mat list) : 'a cohom_mod =
    let
      val oper = "GroupCohom.fromPcFF"
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val nPc = PC.numPcGens g
      val () =
        if dim < 0 then E.raiseError (E.Domain, oper, "module dimension must be >= 0") else ()
      val () =
        if List.length actionMats <> nPc then
          E.raiseError (E.DimensionMismatch, oper, "actionMats length does not match PC generator count")
        else ()
      val () = List.app (fn m => validateSquareMat (oper, dim, m)) actionMats
      fun invFn m =
        case MatCtx.invOpt fCtx m of
          SOME iv => iv
        | NONE => E.raiseError (E.Domain, oper, "action matrix is singular")
      val invList = if dim = 0 then actionMats else List.map invFn actionMats
      val glCtx = matGroupCtx (rCtx, dim, invFn)
      val hom =
        (PC.homFromImages (g, glCtx, actionMats))
        handle E.Error {msg, ...} => E.raiseError (E.Domain, oper, "action matrices violate PC relations: " ^ msg)
      fun evalM e = MM.applyHom (hom, e)
      val matsVec = Vector.fromList actionMats
      val invsVec = Vector.fromList invList
      val (pcd, fp, relPairs) = buildPcData (rCtx, dim, g, matsVec, invsVec, NONE)
      val relWords = Vector.map (fn (lhs, rhs) => concatRawWords (invRawWord rhs, lhs)) relPairs
      val pres : 'a pres_data = {
        origNumGens = nPc,
        presFp = fp,
        presNumGens = nPc,
        presRelPairs = relPairs,
        presRelWords = relWords,
        presActionMats = matsVec,
        presActionInvs = invsVec,
        presPermGensOpt = NONE,
        origInPres = Vector.tabulate (nPc, fn i => Vector.fromList [i + 1]),
        origRelWords = relWords,
        pcDataOpt = SOME pcd
      }
    in
      {
        grpKind = KPc g,
        coeffKind = CoeffFF,
        dim = dim,
        actionMats = matsVec,
        actionInvs = invsVec,
        evalPermMatOpt = NONE,
        evalPcMatOpt = SOME evalM,
        pres = pres
      }
    end

  fun fromPcInt (g : pc_group, dim : int, actionMats : IntMat.t list) : IntInf.int cohom_mod =
    let
      val oper = "GroupCohom.fromPcInt"
      val rCtx = RingCtx.intRingCtx
      val nPc = PC.numPcGens g
      val () =
        if dim < 0 then E.raiseError (E.Domain, oper, "module dimension must be >= 0") else ()
      val () =
        if List.length actionMats <> nPc then
          E.raiseError (E.DimensionMismatch, oper, "actionMats length does not match PC generator count")
        else ()
      val () =
        List.app
          (fn m =>
            if IntMat.rows m <> dim orelse IntMat.cols m <> dim then
              E.raiseError (E.DimensionMismatch, oper, "action matrix must be square of size dim")
            else ())
          actionMats
      fun invIntMat (m : IntMat.t) : IntMat.t =
        let val detM = IntMat.det m in
          if detM = oneI then IntMat.adjoint m
          else if detM = IntInf.~ oneI then IntMat.neg (IntMat.adjoint m)
          else E.raiseError (E.Domain, oper, "integral action matrix is not unimodular")
        end
      fun invRawMat (m : IntInf.int MatCtx.mat) : IntInf.int MatCtx.mat =
        IntMat.toRows (invIntMat (IntMat.fromRows m))
      val rawMats = List.map IntMat.toRows actionMats
      val rawInvs = if dim = 0 then rawMats else List.map (fn m => IntMat.toRows (invIntMat m)) actionMats
      val glCtx = matGroupCtx (rCtx, dim, invRawMat)
      val hom =
        (PC.homFromImages (g, glCtx, rawMats))
        handle E.Error {msg, ...} => E.raiseError (E.Domain, oper, "action matrices violate PC relations: " ^ msg)
      fun evalM e = MM.applyHom (hom, e)
      val matsVec = Vector.fromList rawMats
      val invsVec = Vector.fromList rawInvs
      val (pcd, fp, relPairs) = buildPcData (rCtx, dim, g, matsVec, invsVec, NONE)
      val relWords = Vector.map (fn (lhs, rhs) => concatRawWords (invRawWord rhs, lhs)) relPairs
      val pres : IntInf.int pres_data = {
        origNumGens = nPc,
        presFp = fp,
        presNumGens = nPc,
        presRelPairs = relPairs,
        presRelWords = relWords,
        presActionMats = matsVec,
        presActionInvs = invsVec,
        presPermGensOpt = NONE,
        origInPres = Vector.tabulate (nPc, fn i => Vector.fromList [i + 1]),
        origRelWords = relWords,
        pcDataOpt = SOME pcd
      }
    in
      {
        grpKind = KPc g,
        coeffKind = CoeffInt,
        dim = dim,
        actionMats = matsVec,
        actionInvs = invsVec,
        evalPermMatOpt = NONE,
        evalPcMatOpt = SOME evalM,
        pres = pres
      }
    end

  fun moduleDim (cm : 'r cohom_mod) : int = #dim cm

  (* ---- Right-action Fox derivatives & coboundary matrices d^0 and d^1 ---- *)

  (* Compute d^0 matrix of size d x (r * d) whose row i is [ (M_0 - I)[i], ..., (M_{r-1} - I)[i] ].
     Left kernel is H^0(G, M); row space is B^1(G, M). *)
  fun buildD0Mat (rCtx : 'a RingCtx.ring_ctx, d : int, mats : 'a MatCtx.mat vector) : 'a MatCtx.mat =
    let
      val numG = Vector.length mats
      val idD = matId (rCtx, d)
      val diffs = Vector.map (fn m => if d = 0 then m else MatCtx.subMat rCtx (m, idD)) mats
    in
      Vector.tabulate (d, fn row =>
        Vector.tabulate (numG * d, fn col =>
          let
            val gIdx = col div d
            val c = col mod d
          in
            Vector.sub (Vector.sub (Vector.sub (diffs, gIdx), row), c)
          end))
    end

  (* Compute right-action Fox derivative blocks d(w)/d(x_i) for word w in signed 1-based letters.
     Returns vector of length numGens where entry i is the d x d matrix sum over occurrences of x_i^{+/-1}.
     Formula: d(l_1 ... l_t) = sum_j d(l_j) * suffix_j, where d(x_i) = I, d(x_i^-1) = -M_i^-1. *)
  fun foxDerivWord (rCtx : 'a RingCtx.ring_ctx, d : int,
                    mats : 'a MatCtx.mat vector, invs : 'a MatCtx.mat vector,
                    w : int vector) : 'a MatCtx.mat vector =
    let
      val numG = Vector.length mats
      val len = Vector.length w
      val idD = matId (rCtx, d)
      val acc = Array.tabulate (numG, fn _ => matZero (rCtx, d, d))
      (* Walk backwards from j = len - 1 down to 0, maintaining suffix product suf = l_{j+1}...l_t. *)
      fun go (j, suf) =
        if j < 0 then ()
        else
          let
            val l = Vector.sub (w, j)
          in
            if l > 0 then
              let
                val idx = l - 1
                val cur = Array.sub (acc, idx)
                val () = if d > 0 then Array.update (acc, idx, MatCtx.add rCtx (cur, suf)) else ()
                val suf' = if d > 0 then MatCtx.mul rCtx (Vector.sub (mats, idx), suf) else suf
              in
                go (j - 1, suf')
              end
            else
              let
                val idx = ~l - 1
                val suf' = if d > 0 then MatCtx.mul rCtx (Vector.sub (invs, idx), suf) else suf
                val cur = Array.sub (acc, idx)
                val () = if d > 0 then Array.update (acc, idx, MatCtx.subMat rCtx (cur, suf')) else ()
              in
                go (j - 1, suf')
              end
          end
      val () = go (len - 1, idD)
    in
      Array.vector acc
    end

  (* For a pair (lhs, rhs) where lhs = rhs * tail, coboundary shift is d(lhs) - d(rhs) = d(rhs^-1 * lhs)!
     Wait: double-check! Since rhs^-1 * lhs = 1 in G, foxDerivWord (rhs^-1 * lhs) equals
     foxDerivWord(lhs) - foxDerivWord(rhs) identically! Using foxDerivPair is even more explicit. *)
  fun foxDerivPair (rCtx : 'a RingCtx.ring_ctx, d : int,
                    mats : 'a MatCtx.mat vector, invs : 'a MatCtx.mat vector,
                    (lhs : int vector, rhs : int vector)) : 'a MatCtx.mat vector =
    let
      val dl = foxDerivWord (rCtx, d, mats, invs, lhs)
      val dr = foxDerivWord (rCtx, d, mats, invs, rhs)
    in
      Vector.tabulate (Vector.length mats, fn i =>
        if d = 0 then Vector.sub (dl, i)
        else MatCtx.subMat rCtx (Vector.sub (dl, i), Vector.sub (dr, i)))
    end

  (* Build d^1 matrix of size (numG * d) x (numRels * d) where row block i, col block k is d(rel_k)/d(x_i). *)
  fun buildD1MatFromPairs (rCtx : 'a RingCtx.ring_ctx, d : int,
                           mats : 'a MatCtx.mat vector, invs : 'a MatCtx.mat vector,
                           relPairs : (int vector * int vector) vector) : 'a MatCtx.mat =
    let
      val numG = Vector.length mats
      val numR = Vector.length relPairs
      val derivs = Vector.map (fn pr => foxDerivPair (rCtx, d, mats, invs, pr)) relPairs
    in
      Vector.tabulate (numG * d, fn row =>
        let
          val gIdx = row div d
          val rLoc = row mod d
        in
          Vector.tabulate (numR * d, fn col =>
            let
              val kIdx = col div d
              val cLoc = col mod d
              val blk = Vector.sub (Vector.sub (derivs, kIdx), gIdx)
            in
              Vector.sub (Vector.sub (blk, rLoc), cLoc)
            end)
        end)
    end

  (* Evaluate a 1-cocycle `z` (on generator vector of length numG, so length z = numG * d)
     at any signed 1-based word `w` using right-action Fox calculus:
     d(w) = sum_i z_i * (d w / d x_i). *)
  fun evalOneCocycleWord (rCtx : 'a RingCtx.ring_ctx, d : int,
                          mats : 'a MatCtx.mat vector, invs : 'a MatCtx.mat vector,
                          z : 'a vector, w : int vector) : 'a vector =
    if d = 0 then Vector.fromList []
    else
      let
        val len = Vector.length w
        fun zOf i = Vector.tabulate (d, fn c => Vector.sub (z, i * d + c))
        fun go (j, acc) =
          if j >= len then acc
          else
            let val l = Vector.sub (w, j) in
              if l > 0 then
                let
                  val idx = l - 1
                  val acc' = vecAdd rCtx (vecMulMat rCtx (acc, Vector.sub (mats, idx)), zOf idx)
                in
                  go (j + 1, acc')
                end
              else
                let
                  val idx = ~l - 1
                  val mInv = Vector.sub (invs, idx)
                  val negZ = vecNeg rCtx (vecMulMat rCtx (zOf idx, mInv))
                  val acc' = vecAdd rCtx (vecMulMat rCtx (acc, mInv), negZ)
                in
                  go (j + 1, acc')
                end
            end
      in
        go (0, vecZero (rCtx, d))
      end

  (* Convert a 1-cocycle on `pres` generators to a 1-cocycle on `orig` generators via `origInPres`. *)
  fun presCocycle1ToOrig (rCtx : 'a RingCtx.ring_ctx, cm : 'a cohom_mod, zPres : 'a vector) : 'a vector =
    let
      val d = #dim cm
      val pr = #pres cm
      val rOrig = #origNumGens pr
      val oip = #origInPres pr
      val pMats = #presActionMats pr
      val pInvs = #presActionInvs pr
    in
      if d = 0 orelse rOrig = 0 then Vector.fromList []
      else
        let
          val blocks = Vector.tabulate (rOrig, fn i =>
            evalOneCocycleWord (rCtx, d, pMats, pInvs, zPres, Vector.sub (oip, i)))
        in
          Vector.tabulate (rOrig * d, fn idx =>
            Vector.sub (Vector.sub (blocks, idx div d), idx mod d))
        end
    end

  (* ---- Symbolic CFTL tail collector for Newman-Vaughan-Lee H^2 on PC groups ---- *)

  (* Tail vector for formal linear combination of s = n + n*(n-1)/2 relator tails,
     each carrying a d x d coefficient matrix over R. *)
  type 'a sym_tail = 'a MatCtx.mat vector

  fun symTailZero (rCtx : 'a RingCtx.ring_ctx, s : int, d : int) : 'a sym_tail =
    Vector.tabulate (s, fn _ => matZero (rCtx, d, d))

  fun symTailUnit (rCtx : 'a RingCtx.ring_ctx, s : int, d : int, idx : int) : 'a sym_tail =
    Vector.tabulate (s, fn k => if k = idx then matId (rCtx, d) else matZero (rCtx, d, d))

  fun symTailAdd (rCtx : 'a RingCtx.ring_ctx, d : int) (t1 : 'a sym_tail, t2 : 'a sym_tail) : 'a sym_tail =
    Vector.tabulate (Vector.length t1, fn k =>
      let
        val m1 = Vector.sub (t1, k)
        val m2 = Vector.sub (t2, k)
      in
        if d = 0 orelse matIsZero rCtx m2 then m1
        else if matIsZero rCtx m1 then m2
        else MatCtx.add rCtx (m1, m2)
      end)

  fun symTailSub (rCtx : 'a RingCtx.ring_ctx, d : int) (t1 : 'a sym_tail, t2 : 'a sym_tail) : 'a sym_tail =
    Vector.tabulate (Vector.length t1, fn k =>
      if d = 0 then Vector.sub (t1, k)
      else MatCtx.subMat rCtx (Vector.sub (t1, k), Vector.sub (t2, k)))

  fun symTailActMat (rCtx : 'a RingCtx.ring_ctx, d : int) (t : 'a sym_tail, m : 'a MatCtx.mat) : 'a sym_tail =
    if d = 0 then t
    else
      Vector.map (fn blk => if matIsZero rCtx blk then blk else MatCtx.mul rCtx (blk, m)) t

  (* Build the exact Newman-Vaughan-Lee consistency matrix A_consist of size (s*d) x (numChecks*d)
     whose left kernel is Z^2_PC(P, M)! *)
  fun buildPcConsistencyMat (rCtx : 'a RingCtx.ring_ctx, d : int, pcd : 'a pc_data) : 'a MatCtx.mat =
    let
      val relOrds = #relOrders pcd
      val powers = #powers pcd
      val conj = #conj pcd
      val mats = #pcActionMats pcd
      val n = Vector.length relOrds
      val s = n + (n * (n - 1)) div 2
      val zTail = symTailZero (rCtx, s, d)
      val zExp = Vector.tabulate (n, fn _ => 0)

      fun powTailIdx i = i
      fun conjTailIdx (j, i) = n + (j * (j - 1)) div 2 + i

      fun setExp (e : int vector, idx : int, v : int) : int vector =
        Vector.tabulate (n, fn k => if k = idx then v else Vector.sub (e, k))

      fun copySyls (e : int vector, ws : (int * int) list) : int vector =
        let
          val arr = Array.tabulate (n, fn k => Vector.sub (e, k))
          val () = List.app (fn (k, c) => Array.update (arr, k, c)) ws
        in
          Array.vector arr
        end

      fun findMaxGt (e : int vector, i : int) : int option =
        let
          fun go j =
            if j <= i then NONE
            else if Vector.sub (e, j) > 0 then SOME j
            else go (j - 1)
        in
          go (n - 1)
        end

      fun collectExpTimesGen (e : int vector, i : int) : int vector * 'a sym_tail =
        case findMaxGt (e, i) of
          NONE =>
            let
              val ei = Vector.sub (e, i) + 1
              val pi = Vector.sub (relOrds, i)
            in
              if ei < pi then (setExp (e, i, ei), zTail)
              else
                (copySyls (setExp (e, i, 0), Vector.sub (powers, i)),
                 symTailUnit (rCtx, s, d, powTailIdx i))
            end
        | SOME j =>
            let
              val e' = setExp (e, j, Vector.sub (e, j) - 1)
              val (e1, t1) = collectExpTimesGen (e', i)
              val vji = Vector.sub (Vector.sub (conj, j), i)
              val (e2, t2) = mulSylWord ((e1, t1), vji)
              val t3 = symTailAdd (rCtx, d) (t2, symTailUnit (rCtx, s, d, conjTailIdx (j, i)))
            in
              (e2, t3)
            end

      and mulGen ((e : int vector, t : 'a sym_tail), i : int) : int vector * 'a sym_tail =
        let
          val (e', tNew) = collectExpTimesGen (e, i)
          val tShifted = symTailActMat (rCtx, d) (t, Vector.sub (mats, i))
        in
          (e', symTailAdd (rCtx, d) (tNew, tShifted))
        end

      and mulSylWord (st : int vector * 'a sym_tail, ws : (int * int) list) : int vector * 'a sym_tail =
        List.foldl
          (fn ((idx, cnt), cur) =>
            let
              fun rep (0, s0) = s0
                | rep (k, s0) = rep (k - 1, mulGen (s0, idx))
            in
              rep (cnt, cur)
            end)
          st ws

      fun mulCollected ((eA, tA), (eB, tB)) =
        let
          fun expToSyls e =
            let
              fun go (k, acc) =
                if k < 0 then acc
                else
                  let val c = Vector.sub (e, k) in
                    if c = 0 then go (k - 1, acc) else go (k - 1, (k, c) :: acc)
                  end
            in
              go (n - 1, [])
            end
          val (eC, tC) = mulSylWord ((eA, tA), expToSyls eB)
        in
          (eC, symTailAdd (rCtx, d) (tC, tB))
        end

      fun genUnit i = (setExp (zExp, i, 1), zTail)
      fun genPow (i, k) = mulSylWord ((zExp, zTail), [(i, k)])

      (* Collect all 4 families of Newman-Vaughan-Lee consistency difference tails. *)
      val diffsRev : 'a sym_tail list =
        let
          (* 1. (g_k g_j) g_i = g_k (g_j g_i) for i < j < k *)
          fun fam1 (i, j, k, acc) =
            if i >= n then acc
            else if j >= n then fam1 (i + 1, i + 2, i + 3, acc)
            else if k >= n then fam1 (i, j + 1, j + 2, acc)
            else
              let
                val (_, tL) = mulGen (mulGen (genUnit k, j), i)
                val (_, tR) = mulCollected (genUnit k, mulGen (genUnit j, i))
                val diff = symTailSub (rCtx, d) (tL, tR)
              in
                fam1 (i, j, k + 1, diff :: acc)
              end
          (* 2. (g_j^{p_j}) g_i = g_j^{p_j - 1} (g_j g_i) for i < j *)
          fun fam2 (i, j, acc) =
            if i >= n then acc
            else if j >= n then fam2 (i + 1, i + 2, acc)
            else
              let
                val pj = Vector.sub (relOrds, j)
                val (_, tL) = mulGen (genPow (j, pj), i)
                val (_, tR) = mulCollected (genPow (j, pj - 1), mulGen (genUnit j, i))
                val diff = symTailSub (rCtx, d) (tL, tR)
              in
                fam2 (i, j + 1, diff :: acc)
              end
          (* 3. g_j (g_i^{p_i}) = (g_j g_i) g_i^{p_i - 1} for i < j *)
          fun fam3 (i, j, acc) =
            if i >= n then acc
            else if j >= n then fam3 (i + 1, i + 2, acc)
            else
              let
                val pi = Vector.sub (relOrds, i)
                val (_, tL) = mulCollected (genUnit j, genPow (i, pi))
                val (_, tR) = mulCollected (mulGen (genUnit j, i), genPow (i, pi - 1))
                val diff = symTailSub (rCtx, d) (tL, tR)
              in
                fam3 (i, j + 1, diff :: acc)
              end
          (* 4. (g_i^{p_i}) g_i = g_i (g_i^{p_i}) for 0 <= i < n *)
          fun fam4 (i, acc) =
            if i >= n then acc
            else
              let
                val pi = Vector.sub (relOrds, i)
                val (_, tL) = mulGen (genPow (i, pi), i)
                val (_, tR) = mulCollected (genUnit i, genPow (i, pi))
                val diff = symTailSub (rCtx, d) (tL, tR)
              in
                fam4 (i + 1, diff :: acc)
              end
          val a1 = fam1 (0, 1, 2, [])
          val a2 = fam2 (0, 1, a1)
          val a3 = fam3 (0, 1, a2)
          val a4 = fam4 (0, a3)
        in
          List.filter (fn st => not (Vector.all (matIsZero rCtx) st)) a4
        end

      val diffsVec = Vector.fromList (List.rev diffsRev)
      val numTests = Vector.length diffsVec
    in
      Vector.tabulate (s * d, fn row =>
        let
          val tailIdx = row div d
          val rLoc = row mod d
        in
          Vector.tabulate (numTests * d, fn col =>
            let
              val testIdx = col div d
              val cLoc = col mod d
              val blk = Vector.sub (Vector.sub (diffsVec, testIdx), tailIdx)
            in
              Vector.sub (Vector.sub (blk, rLoc), cLoc)
            end)
        end)
    end

  (* Evaluate a concrete PC tail vector `c` (length s*d) as an exact normalized bar 2-cocycle
     beta : P x P -> M via CFTL tail collection! *)
  fun pcTailToBar2Cocycle (rCtx : 'a RingCtx.ring_ctx, d : int, pcd : 'a pc_data, tailVec : 'a vector)
      : PC.elt * PC.elt -> 'a vector =
    let
      val relOrds = #relOrders pcd
      val powers = #powers pcd
      val conj = #conj pcd
      val mats = #pcActionMats pcd
      val n = Vector.length relOrds
      val zExp = Vector.tabulate (n, fn _ => 0)
      val zVec = vecZero (rCtx, d)

      fun tailSlice idx =
        if d = 0 then zVec
        else Vector.tabulate (d, fn k => Vector.sub (tailVec, idx * d + k))

      fun powTail i = tailSlice i
      fun conjTail (j, i) = tailSlice (n + (j * (j - 1)) div 2 + i)

      fun setExp (e : int vector, idx : int, v : int) : int vector =
        Vector.tabulate (n, fn k => if k = idx then v else Vector.sub (e, k))

      fun copySyls (e : int vector, ws : (int * int) list) : int vector =
        let
          val arr = Array.tabulate (n, fn k => Vector.sub (e, k))
          val () = List.app (fn (k, c) => Array.update (arr, k, c)) ws
        in
          Array.vector arr
        end

      fun findMaxGt (e : int vector, i : int) : int option =
        let
          fun go j =
            if j <= i then NONE
            else if Vector.sub (e, j) > 0 then SOME j
            else go (j - 1)
        in
          go (n - 1)
        end

      fun collectExpTimesGen (e : int vector, i : int) : int vector * 'a vector =
        case findMaxGt (e, i) of
          NONE =>
            let
              val ei = Vector.sub (e, i) + 1
              val pi = Vector.sub (relOrds, i)
            in
              if ei < pi then (setExp (e, i, ei), zVec)
              else (copySyls (setExp (e, i, 0), Vector.sub (powers, i)), powTail i)
            end
        | SOME j =>
            let
              val e' = setExp (e, j, Vector.sub (e, j) - 1)
              val (e1, t1) = collectExpTimesGen (e', i)
              val vji = Vector.sub (Vector.sub (conj, j), i)
              val (e2, t2) = mulSylWord ((e1, t1), vji)
            in
              (e2, vecAdd rCtx (t2, conjTail (j, i)))
            end

      and mulGen ((e : int vector, t : 'a vector), i : int) : int vector * 'a vector =
        let
          val (e', tNew) = collectExpTimesGen (e, i)
          val tShifted = vecMulMat rCtx (t, Vector.sub (mats, i))
        in
          (e', vecAdd rCtx (tNew, tShifted))
        end

      and mulSylWord (st : int vector * 'a vector, ws : (int * int) list) : int vector * 'a vector =
        List.foldl
          (fn ((idx, cnt), cur) =>
            let
              fun rep (0, s0) = s0
                | rep (k, s0) = rep (k - 1, mulGen (s0, idx))
            in
              rep (cnt, cur)
            end)
          st ws
    in
      fn (x, y) =>
        if d = 0 then zVec
        else
          let
            val ex = PC.exponents x
            val ey = PC.exponents y
            fun expToSyls e =
              let
                fun go (k, acc) =
                  if k < 0 then acc
                  else
                    let val c = Vector.sub (e, k) in
                      if c = 0 then go (k - 1, acc) else go (k - 1, (k, c) :: acc)
                    end
              in
                go (n - 1, [])
              end
            val (_, tail) = mulSylWord ((ex, zVec), expToSyls ey)
          in
            tail
          end
    end

  (* Evaluate a bar 2-cocycle f : G x G -> M on a presentation relator pair (lhs, rhs)
     to produce the exact tail t in M with lhs(tilde) = rhs(tilde) * t! *)
  fun evalBar2OnRelPair
      (rCtx : 'a RingCtx.ring_ctx, d : int,
       gCtx : 'g RingCtx.group_ctx,
       genElems : 'g vector,
       evalMat : 'g -> 'a MatCtx.mat,
       f : 'g * 'g -> 'a vector,
       (lhs : int vector, rhs : int vector)) : 'a vector =
    if d = 0 then Vector.fromList []
    else
      let
        val idG = #identity gCtx
        val mulG = #mul gCtx
        val invG = #inv gCtx
        val zVec = vecZero (rCtx, d)
        fun extMul ((m1, g1), (m2, g2)) =
          (vecAdd rCtx (vecAdd rCtx (vecMulMat rCtx (m1, evalMat g2), m2), f (g1, g2)),
           mulG (g1, g2))
        fun evalWord (w : int vector) : 'a vector * 'g =
          let
            val len = Vector.length w
            fun go (i, cur) =
              if i >= len then cur
              else
                let val l = Vector.sub (w, i) in
                  if l > 0 then
                    go (i + 1, extMul (cur, (zVec, Vector.sub (genElems, l - 1))))
                  else
                    let
                      val gi = Vector.sub (genElems, ~l - 1)
                      val giInv = invG gi
                      (* (0, gi) * (-f(gi, gi^-1), gi^-1) = (0, 1) *)
                      val invPair = (vecNeg rCtx (f (gi, giInv)), giInv)
                    in
                      go (i + 1, extMul (cur, invPair))
                    end
                end
          in
            go (0, (zVec, idG))
          end
        val (mL, _) = evalWord lhs
        val (mR, _) = evalWord rhs
      in
        (* (mL, g) = (mR, g) * (t, 1) => mL = mR + t => t = mL - mR! *)
        vecSub rCtx (mL, mR)
      end

  fun evalBar2OnPres (rCtx : 'a RingCtx.ring_ctx, cm : 'a cohom_mod,
                      fPermOpt : (Perm.t * Perm.t -> 'a vector) option,
                      fPcOpt : (PC.elt * PC.elt -> 'a vector) option) : 'a vector =
    let
      val d = #dim cm
      val pr = #pres cm
      val relPairs = #presRelPairs pr
      val numR = Vector.length relPairs
    in
      if d = 0 orelse numR = 0 then Vector.fromList []
      else
        let
          val tails =
            case (#grpKind cm, fPermOpt, fPcOpt) of
              (KPerm g, SOME fPerm, _) =>
                let
                  val gCtx = PG.groupCtx g
                  val pGens = Option.valOf (#presPermGensOpt pr)
                  val evalM = Option.valOf (#evalPermMatOpt cm)
                in
                  Vector.map (fn pair => evalBar2OnRelPair (rCtx, d, gCtx, pGens, evalM, fPerm, pair)) relPairs
                end
            | (KPc g, _, SOME fPc) =>
                let
                  val gCtx = PC.groupCtx g
                  val pGens = Vector.fromList (PC.pcGens g)
                  val evalM = Option.valOf (#evalPcMatOpt cm)
                in
                  Vector.map (fn pair => evalBar2OnRelPair (rCtx, d, gCtx, pGens, evalM, fPc, pair)) relPairs
                end
            | _ => E.raiseError (E.Domain, "GroupCohom.evalBar2OnPres", "group kind mismatch")
        in
          Vector.tabulate (numR * d, fn idx =>
            Vector.sub (Vector.sub (tails, idx div d), idx mod d))
        end
    end

  (* ---- Field linear algebra helpers: quotient subspace Z / B and projection onto basis ---- *)

  (* Given Z-basis rows (dimZ x N) and B-basis rows (dimB x N) with rowSpace(B) <= rowSpace(Z),
     return complementary basis vectors of Z modulo B (length = dimZ - dimB). *)
  fun quotientBasisFF (fCtx : 'a RingCtx.field_ctx, zRows : 'a MatCtx.mat, bRows : 'a MatCtx.mat)
      : 'a vector list =
    let
      val rCtx = #ring fCtx
      val dimZ = Vector.length zRows
    in
      if dimZ = 0 then []
      else
        let
          val n = Vector.length (Vector.sub (zRows, 0))
          val bEch =
            if Vector.length bRows = 0 then {echelon = Vector.fromList [], pivots = Vector.fromList [], rank = 0}
            else
              let val e = MatCtx.echelonForm fCtx bRows in
                {echelon = Vector.tabulate (#rank e, fn i => Vector.sub (#echelon e, i)),
                 pivots = #pivots e,
                 rank = #rank e}
              end
          (* Incrementally add rows of zRows that are linearly independent modulo current echelon basis. *)
          fun reduceRow (v : 'a vector, basis : (int * 'a vector) list) : (int * 'a vector) option =
            let
              val arr = Array.tabulate (n, fn j => Vector.sub (v, j))
              val () =
                List.app
                  (fn (piv, brow) =>
                    let val factor = Array.sub (arr, piv) in
                      if #isZero rCtx factor then ()
                      else
                        let
                          fun subLoop j =
                            if j >= n then ()
                            else
                              (Array.update (arr, j,
                                 #sub rCtx (Array.sub (arr, j), #mul rCtx (factor, Vector.sub (brow, j))));
                               subLoop (j + 1))
                        in
                          subLoop piv
                        end
                    end)
                  basis
              fun findPiv j =
                if j >= n then NONE
                else if not (#isZero rCtx (Array.sub (arr, j))) then SOME j
                else findPiv (j + 1)
            in
              case findPiv 0 of
                NONE => NONE
              | SOME p =>
                  let
                    val invP = #inv fCtx (Array.sub (arr, p))
                    val norm = Vector.tabulate (n, fn j => #mul rCtx (invP, Array.sub (arr, j)))
                  in
                    SOME (p, norm)
                  end
            end

          val initBasis =
            List.tabulate (#rank bEch, fn i =>
              (Vector.sub (#pivots bEch, i), Vector.sub (#echelon bEch, i)))

          fun go (i, curBasis, chosenRev) =
            if i >= dimZ then List.rev chosenRev
            else
              let val row = Vector.sub (zRows, i) in
                case reduceRow (row, curBasis) of
                  NONE => go (i + 1, curBasis, chosenRev)
                | SOME pivPair => go (i + 1, curBasis @ [pivPair], row :: chosenRev)
              end
        in
          go (0, initBasis, [])
        end
    end

  (* Project a cocycle `z` in Z onto the cohomology basis `hBasis` modulo `bRows`:
     solves `[hBasis; bRows]^T` -> row solve `c * [hBasis; bRows] = z`, returning first `length hBasis` entries! *)
  fun projectToCohomFF (fCtx : 'a RingCtx.field_ctx, hBasis : 'a vector list, bRows : 'a MatCtx.mat, z : 'a vector)
      : 'a vector option =
    let
      val k = List.length hBasis
      val rCtx = #ring fCtx
      val bIndep =
        if Vector.length bRows = 0 then []
        else Vector.foldr (op ::) [] (MatCtx.image fCtx bRows)
      val allRows = hBasis @ bIndep
    in
      if null allRows then
        if Vector.all (#isZero rCtx) z then SOME (Vector.fromList []) else NONE
      else
        let
          val matA = Vector.fromList allRows
          val rhs = Vector.fromList [z]
        in
          case MatCtx.inverseImage fCtx (matA, rhs) of
            NONE => NONE
          | SOME solMat =>
              let val row = Vector.sub (solMat, 0) in
                SOME (Vector.tabulate (k, fn i => Vector.sub (row, i)))
              end
        end
    end

  (* ---- Explicit Transfer (Corestriction) on right cosets H \ G ---- *)

  type 'g coset_decomp = {
    transversals : 'g vector,
    index : int,
    step : 'g * int -> 'g * int  (* given (g, cosetIdx i), returns (h in H, nextCosetIdx j) with t_i * g = h * t_j *)
  }

  fun buildPermCosetDecomp (bdg : budget, g : PG.t, h : PG.t) : Perm.t coset_decomp =
    let
      val {hom, transversals, ...} = PG.actionOnCosets bdg (g, h)
      val m = Vector.length transversals
      (* Ensure coset 0 has transversal 1 (or use whatever coset 0 is -- PG.actionOnCosets puts H = coset 1 -> index 0). *)
      val invTrans = Vector.map Perm.inv transversals
      fun stepFn (x : Perm.t, i : int) : Perm.t * int =
        let
          val imgPerm = MM.applyHom (hom, x)
          val j = Perm.apply (imgPerm, i + 1) - 1
          (* t_i * x = h * t_j => h = t_i * x * t_j^-1 *)
          val hElem = Perm.compose (Perm.compose (Vector.sub (transversals, i), x), Vector.sub (invTrans, j))
        in
          (hElem, j)
        end
    in
      {transversals = transversals, index = m, step = stepFn}
    end

  fun buildPcCosetDecomp (bdg : budget, g : PC.t, h : PC.t) : PC.elt coset_decomp =
    let
      val idxInf = PC.index (g, h)
      val () =
        if IntInf.> (idxInf, IntInf.fromInt (#maxCosets bdg)) then
          E.raiseError (E.Budget, "GroupCohom.corestriction", "subgroup index exceeds maxCosets")
        else ()
      val m = IntInf.toInt idxInf
      val idG = PC.identity g
      val gGens = PC.pcGens g
      (* BFS right cosets H * t_i! *)
      fun findCoset (t, [], _) = NONE
        | findCoset (t, (rep, repInv) :: rest, i) =
            if PC.member (h, PC.mul (g, t, repInv)) then SOME i
            else findCoset (t, rest, i + 1)
      fun bfs ([], [], reps) = Vector.fromList (List.map #1 reps)
        | bfs ([], bk, reps) = bfs (List.rev bk, [], reps)
        | bfs (t :: qs, bk, reps) =
            let
              fun step ([], b2, r2) = bfs (qs, b2, r2)
                | step (s :: ss, b2, r2) =
                    let val cand = PC.mul (g, t, s) in
                      case findCoset (cand, r2, 0) of
                        SOME _ => step (ss, b2, r2)
                      | NONE => step (ss, cand :: b2, r2 @ [(cand, PC.inv (g, cand))])
                    end
            in
              step (gGens, bk, reps)
            end
      val trans = bfs ([idG], [], [(idG, idG)])
      val transInv = Vector.map (fn t => PC.inv (g, t)) trans
      val transLen = Vector.length trans
      fun stepFn (x : PC.elt, i : int) : PC.elt * int =
        let
          val prod = PC.mul (g, Vector.sub (trans, i), x)
          fun findJ j =
            if j >= transLen then E.raiseError (E.Domain, "GroupCohom.buildPcCosetDecomp", "coset lookup failed")
            else
              let val candH = PC.mul (g, prod, Vector.sub (transInv, j)) in
                if PC.member (h, candH) then (candH, j) else findJ (j + 1)
              end
        in
          findJ 0
        end
    in
      {transversals = trans, index = m, step = stepFn}
    end

  fun transferBar2
      (rCtx : 'a RingCtx.ring_ctx, d : int,
       decomp : 'g coset_decomp,
       evalMat : 'g -> 'a MatCtx.mat,
       beta : 'g * 'g -> 'a vector)
      : 'g * 'g -> 'a vector =
    let
      val m = #index decomp
      val trans = #transversals decomp
      val stepFn = #step decomp
      val transMats = Vector.map evalMat trans
      val zVec = vecZero (rCtx, d)
    in
      fn (g1, g2) =>
        if d = 0 then zVec
        else
          let
            fun go (i, acc) =
              if i >= m then acc
              else
                let
                  val (h1, j) = stepFn (g1, i)
                  val (h2, k) = stepFn (g2, j)
                  val term = vecMulMat rCtx (beta (h1, h2), Vector.sub (transMats, k))
                in
                  go (i + 1, vecAdd rCtx (acc, term))
                end
          in
            go (0, zVec)
          end
    end

  (* ---- Core H^0, H^1, H^2 computations over finite fields ---- *)

  fun h0FF (_ : budget) (ctx : 'a RingCtx.finite_field_ctx) (cm : 'a cohom_mod) : 'a ff_cohom_group =
    let
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val d = #dim cm
    in
      if d = 0 then {dim = 0, basis = []}
      else if Vector.length (#actionMats cm) = 0 then
        {dim = d, basis = Vector.foldr (op ::) [] (matId (rCtx, d))}
      else
        let
          val d0 = buildD0Mat (rCtx, d, #actionMats cm)
          val kMat = MatCtx.ker fCtx d0
          val basis = Vector.foldr (op ::) [] kMat
        in
          {dim = List.length basis, basis = basis}
        end
    end

  (* Internal H^1 on `pres` generators (returns basis in pres coords AND coboundary matrix B^1 on pres). *)
  fun h1PresFF (ctx : 'a RingCtx.finite_field_ctx, cm : 'a cohom_mod)
      : {basis : 'a vector list, b1Mat : 'a MatCtx.mat, z1Mat : 'a MatCtx.mat} =
    let
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val d = #dim cm
      val pr = #pres cm
      val mPres = #presNumGens pr
    in
      if d = 0 orelse mPres = 0 then
        {basis = [], b1Mat = Vector.fromList [], z1Mat = Vector.fromList []}
      else
        let
          val b1Mat = buildD0Mat (rCtx, d, #presActionMats pr)
          val d1Mat = buildD1MatFromPairs (rCtx, d, #presActionMats pr, #presActionInvs pr, #presRelPairs pr)
          val z1Mat =
            if Vector.length (#presRelPairs pr) = 0 then matId (rCtx, mPres * d)
            else MatCtx.ker fCtx d1Mat
          val basis = quotientBasisFF (fCtx, z1Mat, b1Mat)
        in
          {basis = basis, b1Mat = b1Mat, z1Mat = z1Mat}
        end
    end

  fun h1FF (_ : budget) (ctx : 'a RingCtx.finite_field_ctx) (cm : 'a cohom_mod) : 'a ff_cohom_group =
    let
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val {basis = presBasis, ...} = h1PresFF (ctx, cm)
      val origBasis = List.map (fn z => presCocycle1ToOrig (rCtx, cm, z)) presBasis
    in
      {dim = List.length origBasis, basis = origBasis}
    end

  (* Compute H^2(G, M) over F_q together with exact bar 2-cocycle evaluators and B^2 matrix! *)
  fun h2FullFF (bdg : budget, ctx : 'a RingCtx.finite_field_ctx, cm : 'a cohom_mod)
      : {dim : int,
         basis : 'a vector list,
         b2Mat : 'a MatCtx.mat,
         barPermOpt : (Perm.t * Perm.t -> 'a vector) list option,
         barPcOpt : (PC.elt * PC.elt -> 'a vector) list option} =
    let
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val d = #dim cm
      val pr = #pres cm
    in
      if d = 0 orelse #presNumGens pr = 0 then
        {dim = 0, basis = [], b2Mat = Vector.fromList [],
         barPermOpt = SOME [], barPcOpt = SOME []}
      else
        let
          val b2Mat = buildD1MatFromPairs (rCtx, d, #presActionMats pr, #presActionInvs pr, #presRelPairs pr)
        in
          case #pcDataOpt pr of
            SOME pcd =>
              (* Exact Newman-Vaughan-Lee PC consistency! *)
              let
                val aConsist = buildPcConsistencyMat (rCtx, d, pcd)
                val nRels = Vector.length (#presRelPairs pr)
                val z2Mat =
                  if Vector.length aConsist = 0 orelse Vector.length (Vector.sub (aConsist, 0)) = 0 then
                    matId (rCtx, nRels * d)
                  else
                    MatCtx.ker fCtx aConsist
                val h2Basis = quotientBasisFF (fCtx, z2Mat, b2Mat)
                val barPcs = List.map (fn c => pcTailToBar2Cocycle (rCtx, d, pcd, c)) h2Basis
                val barPermsOpt =
                  case #fromPermOpt pcd of
                    NONE => NONE
                  | SOME iso =>
                      SOME (List.map (fn fPc =>
                        fn (x, y) => fPc (MM.applyHom (#forward iso, x), MM.applyHom (#forward iso, y))) barPcs)
              in
                {dim = List.length h2Basis,
                 basis = h2Basis,
                 b2Mat = b2Mat,
                 barPermOpt = barPermsOpt,
                 barPcOpt = SOME barPcs}
              end
          | NONE =>
              (* Non-solvable PermGroup: Derek Holt's Sylow p-subgroup + Cartan-Eilenberg Stability + Transfer! *)
              (case #grpKind cm of
                 KPc _ => E.raiseError (E.Domain, "GroupCohom.h2FF", "PC group missing pcData")
               | KPerm g =>
                   let
                     val p = #prime ctx
                     val ordG = PG.order g
                     val evalM = Option.valOf (#evalPermMatOpt cm)
                   in
                     if IntInf.rem (ordG, p) <> zeroI then
                       (* Coprime order => H^2(G, M) = 0 by Maschke / Schur-Zassenhaus! *)
                       {dim = 0, basis = [], b2Mat = b2Mat, barPermOpt = SOME [], barPcOpt = NONE}
                     else
                       let
                         val sylP = PB.sylowSubgroup bdg (g, p)
                         val pMats = List.map evalM (PG.generators sylP)
                         val cmP = fromPermFF ctx (sylP, d, pMats)
                         val h2P = h2FullFF (bdg, ctx, cmP)
                         val dimP = #dim h2P
                       in
                         if dimP = 0 then
                           {dim = 0, basis = [], b2Mat = b2Mat, barPermOpt = SOME [], barPcOpt = NONE}
                         else
                           let
                             val barPList = Option.valOf (#barPermOpt h2P)
                             val barPVec = Vector.fromList barPList
                             (* Cartan-Eilenberg stability over double coset reps D = P \ G / P! *)
                             val dReps = PB.doubleCosetReps bdg (g, sylP, sylP)
                             (* For each x in D, let Q = P cap P^x (where P^x = x^-1 * P * x).
                                Stability equation for beta in H^2(P, M):
                                  res^P_Q(beta)(q1, q2) == res^{P^x}_Q(c_x(beta))(q1, q2) in H^2(Q, M)
                                where c_x(beta)(a, b) = beta(x * a * x^-1, x * b * x^-1) * x!
                                Check right-action conjugation of 2-cocycle!
                                If a, b in P^x = x^-1 P x, then x a x^-1, x b x^-1 in P!
                                Check cocycle identity of f(a, b) = beta(x a x^-1, x b x^-1) * x:
                                  f(a,b)*c + f(ab,c)
                                  = beta(xax^-1, xbx^-1) * x c + beta(xabx^-1, xcx^-1) * x
                                  = beta(xax^-1, xbx^-1) * (xcx^-1) * x + beta(xabx^-1, xcx^-1) * x
                                  = (beta(xax^-1, xbcx^-1) + beta(xbx^-1, xcx^-1)) * x
                                  = f(a, bc) + f(b, c)!! EXACT!! *)
                             fun collectConstraints ([], rowsRev) = rowsRev
                               | collectConstraints (x :: xs, rowsRev) =
                                   if PG.member (sylP, x) then collectConstraints (xs, rowsRev)
                                   else
                                     let
                                       val px = PG.conjugateSubgroup bdg (sylP, x)
                                       val q = PB.intersection bdg (sylP, px)
                                     in
                                       if PG.order q = oneI then collectConstraints (xs, rowsRev)
                                       else
                                         let
                                           val qMats = List.map evalM (PG.generators q)
                                           val cmQ = fromPermFF ctx (q, d, qMats)
                                           val h2Q = h2FullFF (bdg, ctx, cmQ)
                                           val dimQ = #dim h2Q
                                         in
                                           if dimQ = 0 then collectConstraints (xs, rowsRev)
                                           else
                                             let
                                               val xInv = Perm.inv x
                                               val mx = evalM x
                                               (* For each basis element i of H^2(P, M), compute
                                                  diff_i = res(beta_i) - res(c_x(beta_i)) in H^2(Q, M) (row of length dimQ). *)
                                               val diffMat =
                                                 Vector.tabulate (dimP, fn i =>
                                                   let
                                                     val bi = Vector.sub (barPVec, i)
                                                     fun diffBar (a, b) =
                                                       let
                                                         val v1 = bi (a, b)
                                                         val a' = Perm.compose (Perm.compose (x, a), xInv)
                                                         val b' = Perm.compose (Perm.compose (x, b), xInv)
                                                         val v2 = vecMulMat rCtx (bi (a', b'), mx)
                                                       in
                                                         vecSub rCtx (v1, v2)
                                                       end
                                                     val tailQ = evalBar2OnPres (rCtx, cmQ, SOME diffBar, NONE)
                                                   in
                                                     case projectToCohomFF (fCtx, #basis h2Q, #b2Mat h2Q, tailQ) of
                                                       SOME coords => coords
                                                     | NONE =>
                                                         E.raiseError (E.Domain, "GroupCohom.h2FF",
                                                           "Cartan-Eilenberg stability projection failed")
                                                   end)
                                               (* Transpose columns of diffMat as constraints on row vector v in F_q^{dimP}
                                                  such that v * diffMat = 0! *)
                                               val colsAsList =
                                                 List.tabulate (dimQ, fn c =>
                                                   Vector.tabulate (dimP, fn i => Vector.sub (Vector.sub (diffMat, i), c)))
                                             in
                                               collectConstraints (xs, colsAsList @ rowsRev)
                                             end
                                         end
                                     end
                             val constraintCols = collectConstraints (dReps, [])
                             val stableBasis : 'a vector list =
                               if null constraintCols then
                                 Vector.foldr (op ::) [] (matId (rCtx, dimP))
                               else
                                 let
                                   val nCols = List.length constraintCols
                                   val cVec = Vector.fromList constraintCols
                                   val mStab =
                                     Vector.tabulate (dimP, fn i =>
                                       Vector.tabulate (nCols, fn j => Vector.sub (Vector.sub (cVec, j), i)))
                                 in
                                   Vector.foldr (op ::) [] (MatCtx.ker fCtx mStab)
                                 end
                           in
                             if null stableBasis then
                               {dim = 0, basis = [], b2Mat = b2Mat, barPermOpt = SOME [], barPcOpt = NONE}
                             else
                               let
                                 val decomp = buildPermCosetDecomp (bdg, g, sylP)
                                 val idxScalar = #fromInt rCtx (IntInf.fromInt (#index decomp))
                                 val invIdx = #inv fCtx idxScalar
                                 fun liftStable (coeffs : 'a vector) : 'a vector * (Perm.t * Perm.t -> 'a vector) =
                                   let
                                     fun betaP (a, b) =
                                       let
                                         fun go (i, acc) =
                                           if i >= dimP then acc
                                           else
                                             let val ci = Vector.sub (coeffs, i) in
                                               if #isZero rCtx ci then go (i + 1, acc)
                                               else go (i + 1, vecAdd rCtx (acc, vecScale rCtx (ci, Vector.sub (barPVec, i) (a, b))))
                                             end
                                       in
                                         go (0, vecZero (rCtx, d))
                                       end
                                     val rawCor = transferBar2 (rCtx, d, decomp, evalM, betaP)
                                     fun barG (g1, g2) = vecScale rCtx (invIdx, rawCor (g1, g2))
                                     val tailG = evalBar2OnPres (rCtx, cm, SOME barG, NONE)
                                   in
                                     (tailG, barG)
                                   end
                                 val liftedPairs = List.map liftStable stableBasis
                               in
                                 {dim = List.length liftedPairs,
                                  basis = List.map #1 liftedPairs,
                                  b2Mat = b2Mat,
                                  barPermOpt = SOME (List.map #2 liftedPairs),
                                  barPcOpt = NONE}
                               end
                           end
                       end
                   end)
        end
    end

  fun h2FF (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx) (cm : 'a cohom_mod) : 'a ff_cohom_group =
    let val r = h2FullFF (bdg, ctx, cm) in
      {dim = #dim r, basis = #basis r}
    end

  (* ---- Integer and Z/mZ abelian group quotient solver for h0Int / h1Int / h2Int ---- *)

  (* Invert a unimodular integer matrix `v` using row-HNF with transform (`t * v = I`). *)
  fun invUnimodular (v : IntMat.t) : IntMat.t =
    let
      val n = IntMat.rows v
    in
      if n = 0 then v
      else #t (IntMat.hnfWithTransform v)
    end

  (* Solve exact integer matrix C such that C * zMat = bMat where rowSpace(bMat) <= rowSpace(zMat)
     and zMat has linearly independent rows over Q (size kZ x N). *)
  fun expressRowsInZBasis (zMat : IntMat.t, bMat : IntMat.t) : IntMat.t =
    let
      val kZ = IntMat.rows zMat
      val kB = IntMat.rows bMat
    in
      if kB = 0 orelse kZ = 0 then IntMat.zero (kB, kZ)
      else
        let
          val {u, v, d} = IntMat.snfWithTransforms zMat
          (* u * zMat * v = [diag(d_0..d_{kZ-1}) | 0], so bMat * v = C * zMat * v = C * u^-1 * [diag(d) | 0] *)
          val bv = IntMat.mul (bMat, v)
          val divided =
            IntMat.tabulate (kB, kZ, fn (i, j) =>
              let val dj = Vector.sub (d, j) in
                if dj = zeroI then zeroI else IntInf.quot (IntMat.sub (bv, i, j), dj)
              end)
        in
          IntMat.mul (divided, u)
        end
    end

  (* Given Z-basis `zMat` (kZ x N) and B-relations `bMat` (kB x N) inside rowSpace(zMat),
     compute canonical Smith decomposition of Z / B as `int_cohom_group`. *)
  fun quotientZ (zMat : IntMat.t, bMat : IntMat.t) : int_cohom_group =
    let
      val kZ = IntMat.rows zMat
    in
      if kZ = 0 then {group = AG.freeAbelian 0, basis = []}
      else if IntMat.rows bMat = 0 then
        {group = AG.freeAbelian kZ, basis = Vector.foldr (op ::) [] (IntMat.toRows zMat)}
      else
        let
          val cMat = expressRowsInZBasis (zMat, bMat)
          val {v, d, ...} = IntMat.snfWithTransforms cMat
          val vInv = invUnimodular v
          val newBasisMat = IntMat.mul (vInv, zMat)
          val newBasisRows = IntMat.toRows newBasisMat
          val dLen = Vector.length d
          (* Columns j < dLen with d[j] > 1 give torsion Z/d[j]Z; columns j >= dLen or d[j] = 0 give free Z. *)
          fun collect (j, freeRev, torsInvsRev, torsBasisRev) =
            if j >= kZ then
              let
                val freeBasis = List.rev freeRev
                val torsInvs = List.rev torsInvsRev
                val torsBasis = List.rev torsBasisRev
              in
                {group = AG.fromInvariants (List.length freeBasis, torsInvs),
                 basis = freeBasis @ torsBasis}
              end
            else
              let val dj = if j < dLen then Vector.sub (d, j) else zeroI in
                if dj = zeroI then
                  collect (j + 1, Vector.sub (newBasisRows, j) :: freeRev, torsInvsRev, torsBasisRev)
                else if dj = oneI then
                  collect (j + 1, freeRev, torsInvsRev, torsBasisRev)
                else
                  collect (j + 1, freeRev, dj :: torsInvsRev, Vector.sub (newBasisRows, j) :: torsBasisRev)
              end
        in
          collect (0, [], [], [])
        end
    end

  fun stripZeroIntRows (m : IntMat.t) : IntMat.t =
    let
      val rows = IntMat.toRows m
      val nz = Vector.foldr (fn (row, acc) => if Vector.all (fn x => x = zeroI) row then acc else row :: acc) [] rows
    in
      if null nz then IntMat.zero (0, IntMat.cols m)
      else IntMat.fromRows (Vector.fromList nz)
    end

  (* Given D_out (N x M) and D_in (K x N) over Z/mZ, compute {v mod m : v * D_out = 0 mod m} / im_mod(D_in). *)
  fun quotientMod (modulus : IntInf.int, n : int, dOut : IntMat.t, dIn : IntMat.t) : int_cohom_group =
    if n = 0 then {group = AG.freeAbelian 0, basis = []}
    else
      let
        val mId = IntMat.scale (modulus, IntMat.identity n)
        val zRowsMod =
          if IntMat.cols dOut = 0 then IntMat.identity n
          else MatCtx.kerMod (dOut, modulus)
        (* Full-rank integer lattice Z_tilde = HNF([zRowsMod; m * I_n]) *)
        val zStacked =
          if IntMat.rows zRowsMod = 0 then mId
          else IntMat.fromRows (Vector.concat [IntMat.toRows zRowsMod, IntMat.toRows mId])
        val zTilde = stripZeroIntRows (IntMat.hnf zStacked)
        val bStacked =
          if IntMat.rows dIn = 0 then mId
          else IntMat.fromRows (Vector.concat [IntMat.toRows dIn, IntMat.toRows mId])
        val bTilde = stripZeroIntRows (IntMat.hnf bStacked)
        val {group, basis} = quotientZ (zTilde, bTilde)
        val modBasis = List.map (Vector.map (fn x => modPos (x, modulus))) basis
      in
        {group = group, basis = modBasis}
      end

  fun h0Int (_ : budget) (cm : IntInf.int cohom_mod) : int_cohom_group =
    let
      val d = #dim cm
    in
      if d = 0 then {group = AG.freeAbelian 0, basis = []}
      else
        case #coeffKind cm of
          CoeffInt =>
            if Vector.length (#actionMats cm) = 0 then
              {group = AG.freeAbelian d, basis = Vector.foldr (op ::) [] (IntMat.toRows (IntMat.identity d))}
            else
              let
                val d0 = IntMat.fromRows (buildD0Mat (RingCtx.intRingCtx, d, #actionMats cm))
                val kMat = IntMat.kerInt d0
                val basis = Vector.foldr (op ::) [] (IntMat.toRows kMat)
              in
                {group = AG.freeAbelian (List.length basis), basis = basis}
              end
        | CoeffMod m =>
            let
              val rCtx = znRingCtx m
              val d0 =
                if Vector.length (#actionMats cm) = 0 then IntMat.zero (d, 0)
                else IntMat.fromRows (buildD0Mat (rCtx, d, #actionMats cm))
            in
              quotientMod (m, d, d0, IntMat.zero (0, d))
            end
        | CoeffFF => E.raiseError (E.RingMismatch, "GroupCohom.h0Int", "expected integral or modular cohomology module")
    end

  fun h1Int (_ : budget) (cm : IntInf.int cohom_mod) : int_cohom_group =
    let
      val d = #dim cm
      val pr = #pres cm
      val mPres = #presNumGens pr
    in
      if d = 0 orelse mPres = 0 then {group = AG.freeAbelian 0, basis = []}
      else
        case #coeffKind cm of
          CoeffInt =>
            let
              val rCtx = RingCtx.intRingCtx
              val d0 = IntMat.fromRows (buildD0Mat (rCtx, d, #presActionMats pr))
              val d1 =
                if Vector.length (#presRelPairs pr) = 0 then IntMat.zero (mPres * d, 0)
                else IntMat.fromRows (buildD1MatFromPairs (rCtx, d, #presActionMats pr, #presActionInvs pr, #presRelPairs pr))
              val zMat = if IntMat.cols d1 = 0 then IntMat.identity (mPres * d) else IntMat.kerInt d1
              val {group, basis} = quotientZ (zMat, d0)
              val origBasis = List.map (fn z => presCocycle1ToOrig (rCtx, cm, z)) basis
            in
              {group = group, basis = origBasis}
            end
        | CoeffMod m =>
            let
              val rCtx = znRingCtx m
              val d0 = IntMat.fromRows (buildD0Mat (rCtx, d, #presActionMats pr))
              val d1 =
                if Vector.length (#presRelPairs pr) = 0 then IntMat.zero (mPres * d, 0)
                else IntMat.fromRows (buildD1MatFromPairs (rCtx, d, #presActionMats pr, #presActionInvs pr, #presRelPairs pr))
              val {group, basis} = quotientMod (m, mPres * d, d1, d0)
              val origBasis = List.map (fn z => presCocycle1ToOrig (rCtx, cm, z)) basis
            in
              {group = group, basis = origBasis}
            end
        | CoeffFF => E.raiseError (E.RingMismatch, "GroupCohom.h1Int", "expected integral or modular cohomology module")
    end

  (* Internal exact H^2 over Z or Z/mZ for a solvable/PC module, plus helper for projecting any Z^2 vector
     into canonical Smith coordinates of H^2! *)
  fun h2PcIntFull (cm : IntInf.int cohom_mod)
      : {group : AG.t,
         invs : IntInf.int vector,
         basis : IntInf.int vector list,
         project : IntInf.int vector -> IntInf.int vector} =
    let
      val d = #dim cm
      val pr = #pres cm
      val pcd = Option.valOf (#pcDataOpt pr)
      val nRels = Vector.length (#presRelPairs pr)
      val nTot = nRels * d
    in
      if nTot = 0 then
        {group = AG.freeAbelian 0, invs = Vector.fromList [], basis = [],
         project = fn _ => Vector.fromList []}
      else
        case #coeffKind cm of
          CoeffInt =>
            let
              val rCtx = RingCtx.intRingCtx
              val d1 = IntMat.fromRows (buildD1MatFromPairs (rCtx, d, #presActionMats pr, #presActionInvs pr, #presRelPairs pr))
              val aConsistRaw = buildPcConsistencyMat (rCtx, d, pcd)
              val zMat =
                if Vector.length aConsistRaw = 0 orelse Vector.length (Vector.sub (aConsistRaw, 0)) = 0 then
                  IntMat.identity nTot
                else
                  IntMat.kerInt (IntMat.fromRows aConsistRaw)
              val kZ = IntMat.rows zMat
              val cMat = expressRowsInZBasis (zMat, d1)
              val {v, d = dVec, ...} = IntMat.snfWithTransforms cMat
              val vInv = invUnimodular v
              val newBasisMat = IntMat.mul (vInv, zMat)
              val newBasisRows = IntMat.toRows newBasisMat
              val dLen = Vector.length dVec
              (* Track surviving indices where d_j = 0 or d_j > 1 *)
              val kept : (int * IntInf.int) list =
                let
                  fun go j =
                    if j >= kZ then []
                    else
                      let val dj = if j < dLen then Vector.sub (dVec, j) else zeroI in
                        if dj = oneI then go (j + 1)
                        else (j, dj) :: go (j + 1)
                      end
                in
                  go 0
                end
              val freeList = List.filter (fn (_, dj) => dj = zeroI) kept
              val torsList = List.filter (fn (_, dj) => IntInf.> (dj, oneI)) kept
              val ordered = freeList @ torsList
              val grp = AG.fromInvariants (List.length freeList, List.map #2 torsList)
              val basis = List.map (fn (j, _) => Vector.sub (newBasisRows, j)) ordered
              val invsVec = Vector.fromList (List.map #2 ordered)
              fun projFn (z : IntInf.int vector) : IntInf.int vector =
                let
                  val zRow = IntMat.fromRows (Vector.fromList [z])
                  val coordsInNew = IntMat.mul (expressRowsInZBasis (zMat, zRow), v)
                in
                  Vector.fromList
                    (List.map (fn (j, dj) =>
                      let val c = IntMat.sub (coordsInNew, 0, j) in
                        if dj = zeroI then c else modPos (c, dj)
                      end) ordered)
                end
            in
              {group = grp, invs = invsVec, basis = basis, project = projFn}
            end
        | CoeffMod m =>
            let
              val rCtx = znRingCtx m
              val d1 = IntMat.fromRows (buildD1MatFromPairs (rCtx, d, #presActionMats pr, #presActionInvs pr, #presRelPairs pr))
              val aConsistRaw = buildPcConsistencyMat (rCtx, d, pcd)
              val aMat =
                if Vector.length aConsistRaw = 0 orelse Vector.length (Vector.sub (aConsistRaw, 0)) = 0 then
                  IntMat.zero (nTot, 0)
                else IntMat.fromRows aConsistRaw
              val mId = IntMat.scale (m, IntMat.identity nTot)
              val zRowsMod = if IntMat.cols aMat = 0 then IntMat.identity nTot else MatCtx.kerMod (aMat, m)
              val zStacked =
                if IntMat.rows zRowsMod = 0 then mId
                else IntMat.fromRows (Vector.concat [IntMat.toRows zRowsMod, IntMat.toRows mId])
              val zTilde = stripZeroIntRows (IntMat.hnf zStacked)
              val bStacked =
                if IntMat.rows d1 = 0 then mId
                else IntMat.fromRows (Vector.concat [IntMat.toRows d1, IntMat.toRows mId])
              val bTilde = stripZeroIntRows (IntMat.hnf bStacked)
              val kZ = IntMat.rows zTilde
              val cMat = expressRowsInZBasis (zTilde, bTilde)
              val {v, d = dVec, ...} = IntMat.snfWithTransforms cMat
              val vInv = invUnimodular v
              val newBasisMat = IntMat.mul (vInv, zTilde)
              val newBasisRows = IntMat.toRows newBasisMat
              val dLen = Vector.length dVec
              val ordered =
                let
                  fun go j =
                    if j >= kZ then []
                    else
                      let val dj = if j < dLen then Vector.sub (dVec, j) else zeroI in
                        if dj = oneI then go (j + 1) else (j, dj) :: go (j + 1)
                      end
                in
                  go 0
                end
              val grp = AG.fromInvariants (0, List.map #2 ordered)
              val basis = List.map (fn (j, _) => Vector.map (fn x => modPos (x, m)) (Vector.sub (newBasisRows, j))) ordered
              val invsVec = Vector.fromList (List.map #2 ordered)
              fun projFn (z : IntInf.int vector) : IntInf.int vector =
                let
                  val zRow = IntMat.fromRows (Vector.fromList [z])
                  val coordsInNew = IntMat.mul (expressRowsInZBasis (zTilde, zRow), v)
                in
                  Vector.fromList
                    (List.map (fn (j, dj) => modPos (IntMat.sub (coordsInNew, 0, j), dj)) ordered)
                end
            in
              {group = grp, invs = invsVec, basis = basis, project = projFn}
            end
        | CoeffFF => E.raiseError (E.RingMismatch, "GroupCohom.h2Int", "expected integral or modular module")
    end

  fun h2Int (bdg : budget) (cm : IntInf.int cohom_mod) : int_cohom_group =
    let
      val d = #dim cm
      val pr = #pres cm
    in
      if d = 0 orelse #presNumGens pr = 0 then {group = AG.freeAbelian 0, basis = []}
      else
        case #pcDataOpt pr of
          SOME _ =>
            let val r = h2PcIntFull cm in
              {group = #group r, basis = #basis r}
            end
        | NONE =>
            (* Non-solvable PermGroup over Z or Z/mZ: Sylow p-primary Cartan-Eilenberg stability! *)
            (case #grpKind cm of
               KPc _ => E.raiseError (E.Domain, "GroupCohom.h2Int", "PC group missing pcData")
             | KPerm g =>
                 let
                   val rCtx =
                     case #coeffKind cm of
                       CoeffInt => RingCtx.intRingCtx
                     | CoeffMod m => znRingCtx m
                     | CoeffFF => E.raiseError (E.RingMismatch, "GroupCohom.h2Int", "expected Z or Z/mZ module")
                   val evalM = Option.valOf (#evalPermMatOpt cm)
                   val ordG = PG.order g
                   val primeFacs = #factors (FactorInt.factorInt ordG)

                   fun mkSubMod (subG : PG.t) : IntInf.int cohom_mod =
                     let val ms = List.map (fn p => IntMat.fromRows (evalM p)) (PG.generators subG) in
                       case #coeffKind cm of
                         CoeffInt => fromPermInt (subG, d, ms)
                       | CoeffMod m => fromPermMod (subG, d, m, ms)
                       | CoeffFF => E.raiseError (E.RingMismatch, "GroupCohom.h2Int", "unexpected FF")
                     end

                   (* For each prime p | |G|, find the p-primary stable subgroup of H^2(P, M)
                      and lift its basis generators via corestriction! *)
                   fun computePrimeComp (p : IntInf.int) : (IntInf.int * IntInf.int vector) list =
                     let
                       val sylP = PB.sylowSubgroup bdg (g, p)
                       val cmP = mkSubMod sylP
                       val h2P = h2PcIntFull cmP
                       val invsP = #invs h2P
                       val kP = Vector.length invsP
                     in
                       if kP = 0 then []
                       else
                         let
                           val pcdP = Option.valOf (#pcDataOpt (#pres cmP))
                           val isoP = Option.valOf (#fromPermOpt pcdP)
                           val barPVec =
                             Vector.fromList
                               (List.map (fn c =>
                                 let val fPc = pcTailToBar2Cocycle (rCtx, d, pcdP, c) in
                                   fn (x, y) => fPc (MM.applyHom (#forward isoP, x), MM.applyHom (#forward isoP, y))
                                 end) (#basis h2P))
                           val dReps = PB.doubleCosetReps bdg (g, sylP, sylP)

                           (* Collect stability linear equations modulo Q-invariants:
                              each equation is (coeffVec of length kP, modulus qMod). *)
                           fun collectEqs ([], acc) = acc
                             | collectEqs (x :: xs, acc) =
                                 if PG.member (sylP, x) then collectEqs (xs, acc)
                                 else
                                   let
                                     val px = PG.conjugateSubgroup bdg (sylP, x)
                                     val q = PB.intersection bdg (sylP, px)
                                   in
                                     if PG.order q = oneI then collectEqs (xs, acc)
                                     else
                                       let
                                         val cmQ = mkSubMod q
                                         val h2Q = h2PcIntFull cmQ
                                         val invsQ = #invs h2Q
                                         val kQ = Vector.length invsQ
                                       in
                                         if kQ = 0 then collectEqs (xs, acc)
                                         else
                                           let
                                             val xInv = Perm.inv x
                                             val mx = evalM x
                                             val diffs =
                                               Vector.tabulate (kP, fn i =>
                                                 let
                                                   val bi = Vector.sub (barPVec, i)
                                                   fun diffBar (a, b) =
                                                     let
                                                       val v1 = bi (a, b)
                                                       val a' = Perm.compose (Perm.compose (x, a), xInv)
                                                       val b' = Perm.compose (Perm.compose (x, b), xInv)
                                                       val v2 = vecMulMat rCtx (bi (a', b'), mx)
                                                     in
                                                       vecSub rCtx (v1, v2)
                                                     end
                                                   val tailQ = evalBar2OnPres (rCtx, cmQ, SOME diffBar, NONE)
                                                 in
                                                   #project h2Q tailQ
                                                 end)
                                             val eqs =
                                               List.tabulate (kQ, fn c =>
                                                 (Vector.tabulate (kP, fn i => Vector.sub (Vector.sub (diffs, i), c)),
                                                  Vector.sub (invsQ, c)))
                                           in
                                             collectEqs (xs, eqs @ acc)
                                           end
                                       end
                                   end

                           val stabEqs = collectEqs (dReps, [])
                           (* Solve for the sublattice L <= Z^{kP} containing diag(invsP) satisfying
                              v * coeffVec == 0 (mod qMod) for all (coeffVec, qMod) in stabEqs! *)
                           val diagP = IntMat.diagonal invsP
                           val stabLat =
                             if null stabEqs then IntMat.identity kP
                             else
                               let
                                 (* Wait: v * c_j + y_j * q_j = 0! Stack [C; diag(q)] and take left kerInt,
                                    projecting onto first kP coords, then HNF with diagP! *)
                                 val nEq = List.length stabEqs
                                 val eqVec = Vector.fromList stabEqs
                                 val bigMat =
                                   IntMat.tabulate (kP + nEq, nEq, fn (row, col) =>
                                     let val (cv, qm) = Vector.sub (eqVec, col) in
                                       if row < kP then Vector.sub (cv, row)
                                       else if row - kP = col then qm
                                       else zeroI
                                     end)
                                 val kBig = IntMat.kerInt bigMat
                                 val projRows =
                                   Vector.tabulate (IntMat.rows kBig, fn r =>
                                     Vector.tabulate (kP, fn c => IntMat.sub (kBig, r, c)))
                                 val stacked =
                                   IntMat.fromRows (Vector.concat [projRows, IntMat.toRows diagP])
                               in
                                 stripZeroIntRows (IntMat.hnf stacked)
                               end
                           (* Quotient stabLat / diagP gives exact p-primary component! *)
                           val {group = pGrp, basis = pCoordBasis} = quotientZ (stabLat, diagP)
                           val pInvs = AG.invariants pGrp
                         in
                           if null pInvs then []
                           else
                             let
                               val decomp = buildPermCosetDecomp (bdg, g, sylP)
                               val idxI = IntInf.fromInt (#index decomp)
                               fun liftItem (invOrd : IntInf.int, coeffs : IntInf.int vector) =
                                 let
                                   val invIdx = invModInf (idxI, invOrd)
                                   fun betaP (a, b) =
                                     let
                                       fun go (i, acc) =
                                         if i >= kP then acc
                                         else
                                           let val ci = Vector.sub (coeffs, i) in
                                             if ci = zeroI then go (i + 1, acc)
                                             else go (i + 1, vecAdd rCtx (acc, vecScale rCtx (ci, Vector.sub (barPVec, i) (a, b))))
                                           end
                                     in
                                       go (0, vecZero (rCtx, d))
                                     end
                                   val rawCor = transferBar2 (rCtx, d, decomp, evalM, betaP)
                                   fun barG (g1, g2) = vecScale rCtx (invIdx, rawCor (g1, g2))
                                   val tailG = evalBar2OnPres (rCtx, cm, SOME barG, NONE)
                                 in
                                   (invOrd, tailG)
                                 end
                               fun zip ([], []) = []
                                 | zip (o1 :: os, b1 :: bs) = liftItem (o1, b1) :: zip (os, bs)
                                 | zip _ = []
                             in
                               zip (pInvs, pCoordBasis)
                             end
                         end
                     end

                   val allItems = List.concat (List.map (fn (p, _) => computePrimeComp p) primeFacs)
                   val allInvs = List.map #1 allItems
                   val allBasis = List.map #2 allItems
                 in
                   {group = AG.fromInvariants (0, allInvs), basis = allBasis}
                 end)
    end

  (* ---- Direct cocycle verification ---- *)

  fun verifyOneCocycle (ctx : 'a RingCtx.finite_field_ctx) (cm : 'a cohom_mod * 'a cocycle) : bool =
    let
      val (m, z) = cm
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val d = #dim m
      val pr = #pres m
      val rOrig = #origNumGens pr
    in
      if Vector.length z <> rOrig * d then false
      else if d = 0 orelse rOrig = 0 then true
      else
        let
          (* Direct check via the (d+1)x(d+1) affine matrix representation!
             (M_g  0) (M_h  0) = (M_g M_h        0)
             (z(g) 1) (z(h) 1)   (z(g)*M_h+z(h)  1)
             So z is a genuine 1-cocycle iff x_i |-> [[M_i, 0], [z_i, 1]] is a group homomorphism! *)
          fun mkAffine (matM : 'a MatCtx.mat, zi : 'a vector) : 'a MatCtx.mat =
            Vector.tabulate (d + 1, fn row =>
              Vector.tabulate (d + 1, fn col =>
                if row < d andalso col < d then Vector.sub (Vector.sub (matM, row), col)
                else if row < d then #zero rCtx
                else if col < d then Vector.sub (zi, col)
                else #one rCtx))
          val affMats =
            List.tabulate (rOrig, fn i =>
              let val zi = Vector.tabulate (d, fn c => Vector.sub (z, i * d + c)) in
                mkAffine (Vector.sub (#actionMats m, i), zi)
              end)
          fun invAff matA =
            case MatCtx.invOpt fCtx matA of
              SOME iv => iv
            | NONE => E.raiseError (E.Domain, "GroupCohom.verifyOneCocycle", "singular affine matrix")
          val glCtx = matGroupCtx (rCtx, d + 1, invAff)
          val bdg = GroupBudget.default
        in
          case #grpKind m of
            KPerm g =>
              ((ignore (PG.homFromImages bdg (g, glCtx, affMats)); true)
               handle E.Error _ => false)
          | KPc g =>
              ((ignore (PC.homFromImages (g, glCtx, affMats)); true)
               handle E.Error _ => false)
        end
    end

  fun verifyTwoCocycle (ctx : 'a RingCtx.finite_field_ctx) (cm : 'a cohom_mod * 'a cocycle) : bool =
    let
      val (m, z) = cm
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val d = #dim m
      val pr = #pres m
      val nRels = Vector.length (#presRelPairs pr)
    in
      if Vector.length z <> nRels * d then false
      else if d = 0 orelse nRels = 0 then true
      else
        case #pcDataOpt pr of
          SOME pcd =>
            let
              val aConsist = buildPcConsistencyMat (rCtx, d, pcd)
            in
              if Vector.length aConsist = 0 orelse Vector.length (Vector.sub (aConsist, 0)) = 0 then
                true
              else
                let val res = vecMulMat rCtx (z, aConsist) in
                  Vector.all (#isZero rCtx) res
                end
            end
        | NONE =>
            let
              val bdg = GroupBudget.default
              val h2 = h2FullFF (bdg, ctx, m)
            in
              Option.isSome (projectToCohomFF (fCtx, #basis h2, #b2Mat h2, z))
            end
    end

  (* ---- F_p expansion of finite field elements for FpGroup extensions ---- *)

  fun buildFpBasisDecomp (ctx : 'a RingCtx.finite_field_ctx)
      : {p : int, f : int,
         toFpCoords : 'a -> int vector,
         actionMatToFp : int * 'a MatCtx.mat -> int vector vector} =
    let
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val pInf = #prime ctx
      val p = IntInf.toInt pInf
      val f = #degree ctx
      val alpha = #primRoot ctx
      (* Basis powers [1, alpha, ..., alpha^{f-1}] *)
      val basisPows =
        let
          fun go (i, cur) =
            if i >= f then []
            else cur :: go (i + 1, #mul rCtx (cur, alpha))
        in
          Vector.fromList (go (0, #one rCtx))
        end
      (* Build lookup table of all p^f elements -> F_p coordinate vector of length f! *)
      val fpMap : ('a, int vector) avl =
        let
          fun enum (pos, accElem, coordsRev, mp) =
            if pos >= f then
              avlInsert (#compare rCtx) (mp, accElem, Vector.fromList (List.rev coordsRev))
            else
              let
                val bPow = Vector.sub (basisPows, pos)
                fun loopC (c, mCur) =
                  if c >= p then mCur
                  else
                    let
                      val term = #mul rCtx (#fromInt rCtx (IntInf.fromInt c), bPow)
                      val m' = enum (pos + 1, #add rCtx (accElem, term), c :: coordsRev, mCur)
                    in
                      loopC (c + 1, m')
                    end
              in
                loopC (0, mp)
              end
        in
          enum (0, #zero rCtx, [], Leaf)
        end
      fun toFpCoords (x : 'a) : int vector =
        case avlFind (#compare rCtx) (fpMap, x) of
          SOME v => v
        | NONE => E.raiseError (E.Domain, "GroupCohom.extension", "finite field element lookup failed")
      fun actionMatToFp (d : int, matM : 'a MatCtx.mat) : int vector vector =
        Vector.tabulate (d * f, fn row =>
          let
            val i = row div f
            val a = row mod f
            val ba = Vector.sub (basisPows, a)
            val mRow = Vector.sub (matM, i)
            val blocks = Vector.tabulate (d, fn j => toFpCoords (#mul rCtx (ba, Vector.sub (mRow, j))))
          in
            Vector.tabulate (d * f, fn col =>
              Vector.sub (Vector.sub (blocks, col div f), col mod f))
          end)
    in
      {p = p, f = f, toFpCoords = toFpCoords, actionMatToFp = actionMatToFp}
    end

  (* ---- Group Extensions: splitExtension, extension, extensions, distinctExtensions ---- *)

  fun buildExtensionFp (ctx : 'a RingCtx.finite_field_ctx, cm : 'a cohom_mod, tailVec : 'a vector) : fp_group =
    let
      val d = #dim cm
      val pr = #pres cm
      val r = #presNumGens pr
      val {p, f, toFpCoords, actionMatToFp} = buildFpBasisDecomp ctx
      val df = d * f
      val totalGens = r + df
      (* Generators 1..r are lifts of G's presentation generators;
         generators r+1..r+df are the F_p basis of M! *)
      fun mGen idx = r + idx + 1

      fun fpVecToRawWord (v : int vector) : int vector =
        let
          fun go (k, acc) =
            if k < 0 then Vector.fromList acc
            else
              let
                val c = Vector.sub (v, k)
                fun push (0, a) = go (k - 1, a)
                  | push (t, a) = push (t - 1, mGen k :: a)
              in
                push (c, acc)
              end
        in
          go (df - 1, [])
        end

      fun elemVecToFp (v : 'a vector) : int vector =
        let
          val blocks = Vector.tabulate (d, fn i => toFpCoords (Vector.sub (v, i)))
        in
          Vector.tabulate (df, fn col => Vector.sub (Vector.sub (blocks, col div f), col mod f))
        end

      (* 1. Elementary abelian p-group relators on M: m_a^p = 1 and [m_a, m_b] = 1 *)
      val mPowRels =
        List.tabulate (df, fn a => Vector.tabulate (p, fn _ => mGen a))
      val mCommRels =
        let
          fun loopA a =
            if a >= df then []
            else
              let
                fun loopB b =
                  if b >= df then loopA (a + 1)
                  else
                    Vector.fromList [~(mGen a), ~(mGen b), mGen a, mGen b] :: loopB (b + 1)
              in
                loopB (a + 1)
              end
        in
          loopA 0
        end

      (* 2. Conjugation action relators: g_i^-1 * m_a * g_i = m_a * M_i *)
      val conjRels =
        let
          val pMats = #presActionMats pr
          fun loopI i =
            if i >= r then []
            else
              let
                val fpMat = actionMatToFp (d, Vector.sub (pMats, i))
                fun loopA a =
                  if a >= df then loopI (i + 1)
                  else
                    let
                      val imgW = fpVecToRawWord (Vector.sub (fpMat, a))
                      val lhs = Vector.fromList [~(i + 1), mGen a, i + 1]
                      val rel = concatRawWords (invRawWord imgW, lhs)
                    in
                      rel :: loopA (a + 1)
                    end
              in
                loopA 0
              end
        in
          loopI 0
        end

      (* 3. Twisted G relators: rhs^-1 * lhs = tail_k  ==>  tail_k^-1 * rhs^-1 * lhs = 1 *)
      val relPairs = #presRelPairs pr
      val nRels = Vector.length relPairs
      val twistedRels =
        List.tabulate (nRels, fn k =>
          let
            val (lhs, rhs) = Vector.sub (relPairs, k)
            val baseRel = concatRawWords (invRawWord rhs, lhs)
            val tVec = Vector.tabulate (d, fn c => Vector.sub (tailVec, k * d + c))
            val tWord = fpVecToRawWord (elemVecToFp tVec)
          in
            concatRawWords (invRawWord tWord, baseRel)
          end)
    in
      FPG.fromRelators (totalGens, mPowRels @ mCommRels @ conjRels @ twistedRels)
    end

  fun splitExtension (_ : budget) (ctx : 'a RingCtx.finite_field_ctx) (cm : 'a cohom_mod) : fp_group =
    let
      val rCtx = #ring (#field ctx)
      val d = #dim cm
      val nRels = Vector.length (#presRelPairs (#pres cm))
    in
      buildExtensionFp (ctx, cm, vecZero (rCtx, nRels * d))
    end

  fun extension (_ : budget) (ctx : 'a RingCtx.finite_field_ctx) (cm : 'a cohom_mod, c : 'a cocycle) : fp_group =
    if not (verifyTwoCocycle ctx (cm, c)) then
      E.raiseError (E.Domain, "GroupCohom.extension", "vector is not a valid 2-cocycle")
    else
      buildExtensionFp (ctx, cm, c)

  fun listFieldElements (ctx : 'a RingCtx.finite_field_ctx) : 'a list =
    let
      val rCtx = #ring (#field ctx)
      val p = IntInf.toInt (#prime ctx)
      val f = #degree ctx
      val alpha = #primRoot ctx
      val pows =
        let
          fun go (i, cur) = if i >= f then [] else cur :: go (i + 1, #mul rCtx (cur, alpha))
        in
          Vector.fromList (go (0, #one rCtx))
        end
      fun enum (pos, acc) =
        if pos >= f then [acc]
        else
          let
            val bp = Vector.sub (pows, pos)
            fun loopC c =
              if c >= p then []
              else
                let val term = #mul rCtx (#fromInt rCtx (IntInf.fromInt c), bp) in
                  enum (pos + 1, #add rCtx (acc, term)) @ loopC (c + 1)
                end
          in
            loopC 0
          end
    in
      enum (0, #zero rCtx)
    end

  fun enumVectorSpace (bdg : budget, oper : string, ctx : 'a RingCtx.finite_field_ctx, dim : int) : 'a vector list =
    let
      val q = #order ctx
      val maxSub = IntInf.fromInt (#maxSubgroups bdg)
      fun checkSize (0, acc) = acc
        | checkSize (k, acc) =
            let val acc' = IntInf.* (acc, q) in
              if IntInf.> (acc', maxSub) then
                E.raiseError (E.Budget, oper, "|H^2| exceeds maxSubgroups budget")
              else checkSize (k - 1, acc')
            end
      val _ = checkSize (dim, oneI)
      val elems = listFieldElements ctx
      fun build 0 = [[]]
        | build k =
            let val sub = build (k - 1) in
              List.concat (List.map (fn a => List.map (fn rest => a :: rest) sub) elems)
            end
    in
      List.map Vector.fromList (build dim)
    end

  fun linCombCocycles (rCtx : 'a RingCtx.ring_ctx, len : int, basis : 'a vector vector, coords : 'a vector) : 'a vector =
    let
      val k = Vector.length basis
      fun go (i, acc) =
        if i >= k then acc
        else
          let val ci = Vector.sub (coords, i) in
            if #isZero rCtx ci then go (i + 1, acc)
            else go (i + 1, vecAdd rCtx (acc, vecScale rCtx (ci, Vector.sub (basis, i))))
          end
    in
      go (0, vecZero (rCtx, len))
    end

  fun extensions (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx) (cm : 'a cohom_mod) : fp_group list =
    let
      val rCtx = #ring (#field ctx)
      val h2 = h2FullFF (bdg, ctx, cm)
      val k = #dim h2
      val d = #dim cm
      val nRels = Vector.length (#presRelPairs (#pres cm))
      val tailLen = nRels * d
      val basisVec = Vector.fromList (#basis h2)
      val allCoords = enumVectorSpace (bdg, "GroupCohom.extensions", ctx, k)
    in
      List.map (fn coords => buildExtensionFp (ctx, cm, linCombCocycles (rCtx, tailLen, basisVec, coords))) allCoords
    end

  (* Enumerate invertible matrices in a linear intertwining space spanned by `matsBasis` (small dim). *)
  fun findCompatibleInvertible (fCtx : 'a RingCtx.field_ctx, ctx : 'a RingCtx.finite_field_ctx,
                                d : int, basisMats : 'a MatCtx.mat list) : 'a MatCtx.mat list =
    let
      val rCtx = #ring fCtx
      val k = List.length basisMats
    in
      if k = 0 orelse d = 0 then []
      else
        let
          val elems = listFieldElements ctx
          val q = #order ctx
          val bVec = Vector.fromList basisMats
          (* Enumerate up to 512 combinations to collect invertible generators / witness *)
          fun comb (i, curMat, count, found) =
            if count >= 512 then (count, found)
            else if i >= k then
              let val isInv = not (#isZero rCtx (MatCtx.det fCtx curMat)) in
                (count + 1, if isInv then curMat :: found else found)
              end
            else
              let
                val bi = Vector.sub (bVec, i)
                fun tryEl ([], cnt, fnd) = (cnt, fnd)
                  | tryEl (a :: rest, cnt, fnd) =
                      let
                        val nextMat =
                          if #isZero rCtx a then curMat
                          else
                            let
                              val scaled = Vector.map (Vector.map (fn x => #mul rCtx (a, x))) bi
                            in
                              MatCtx.add rCtx (curMat, scaled)
                            end
                        val (cnt', fnd') = comb (i + 1, nextMat, cnt, fnd)
                      in
                        tryEl (rest, cnt', fnd')
                      end
              in
                tryEl (elems, count, found)
              end
          val (_, res) = comb (0, matZero (rCtx, d, d), 0, [])
        in
          res
        end
    end

  (* Solve linear intertwining space {B in Mat_{d x d}(F_q) : M_i * B = B * M'_i for all i}. *)
  fun solveIntertwiners (fCtx : 'a RingCtx.field_ctx, d : int,
                         leftMats : 'a MatCtx.mat vector, rightMats : 'a MatCtx.mat vector)
      : 'a MatCtx.mat list =
    let
      val rCtx = #ring fCtx
      val mCount = Vector.length leftMats
      val d2 = d * d
    in
      if d = 0 then []
      else if mCount = 0 then
        List.tabulate (d2, fn idx =>
          Vector.tabulate (d, fn r => Vector.tabulate (d, fn c =>
            if r * d + c = idx then #one rCtx else #zero rCtx)))
      else
        let
          (* Row vector v of length d^2 represents B with B_{p,q} = v[p*d + q].
             For each generator k and entry (r, c):
               (M_k * B - B * M'_k)_{r, c} = sum_t M_k[r,t] B[t,c] - sum_t B[r,t] M'_k[t,c] = 0. *)
          val nCols = mCount * d2
          val sysMat =
            Vector.tabulate (d2, fn rowIdx =>
              let
                val p = rowIdx div d
                val q = rowIdx mod d
              in
                Vector.tabulate (nCols, fn colIdx =>
                  let
                    val k = colIdx div d2
                    val rem = colIdx mod d2
                    val r = rem div d
                    val c = rem mod d
                    val mk = Vector.sub (leftMats, k)
                    val mk' = Vector.sub (rightMats, k)
                    val t1 = if q = c then Vector.sub (Vector.sub (mk, r), p) else #zero rCtx
                    val t2 = if p = r then Vector.sub (Vector.sub (mk', q), c) else #zero rCtx
                  in
                    #sub rCtx (t1, t2)
                  end)
              end)
          val kMat = MatCtx.ker fCtx sysMat
        in
          Vector.foldr
            (fn (vec, acc) =>
              Vector.tabulate (d, fn r => Vector.tabulate (d, fn c => Vector.sub (vec, r * d + c))) :: acc)
            [] kMat
        end
    end

  fun distinctExtensions (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx) (cm : 'a cohom_mod) : fp_group list =
    let
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val d = #dim cm
      val pr = #pres cm
      val nRels = Vector.length (#presRelPairs pr)
      val tailLen = nRels * d
      val h2 = h2FullFF (bdg, ctx, cm)
      val k = #dim h2
      val basisVec = Vector.fromList (#basis h2)
      val allCoords = enumVectorSpace (bdg, "GroupCohom.distinctExtensions", ctx, k)
    in
      if k = 0 then [splitExtension bdg ctx cm]
      else
        let
          (* Compute matrices on H^2(G, M) induced by compatible pairs (alpha, B) in Aut(G) x GL(d, F_q)! *)
          val idD = matId (rCtx, d)
          val isTrivialMod = Vector.all (fn m => matEq rCtx (m, idD)) (#actionMats cm)

          (* 1. Module automorphisms Aut_G(M) = {B in GL(d, F_q) : M_i * B = B * M_i} *)
          val modAutMats : 'a MatCtx.mat list =
            if isTrivialMod then
              (* Explicit generators of GL(d, F_q) *)
              let
                val prim = #primRoot ctx
                val scaleGen =
                  if #equal rCtx (prim, #one rCtx) then []
                  else [Vector.tabulate (d, fn r => Vector.tabulate (d, fn c =>
                    if r = 0 andalso c = 0 then prim
                    else if r = c then #one rCtx
                    else #zero rCtx))]
                val transvSwap =
                  if d <= 1 then []
                  else
                    let
                      val tr = Vector.tabulate (d, fn r => Vector.tabulate (d, fn c =>
                        if r = c orelse (r = 0 andalso c = 1) then #one rCtx else #zero rCtx))
                      val sw = Vector.tabulate (d, fn r => Vector.tabulate (d, fn c =>
                        if (r = 0 andalso c = 1) orelse (r = 1 andalso c = 0) orelse (r >= 2 andalso r = c) then #one rCtx
                        else #zero rCtx))
                      val cyc =
                        if d <= 2 then []
                        else [Vector.tabulate (d, fn r => Vector.tabulate (d, fn c =>
                          if c = (r + 1) mod d then #one rCtx else #zero rCtx))]
                    in
                      tr :: sw :: cyc
                    end
              in
                scaleGen @ transvSwap
              end
            else
              let
                val endoBasis = solveIntertwiners (fCtx, d, #actionMats cm, #actionMats cm)
              in
                findCompatibleInvertible (fCtx, ctx, d, endoBasis)
              end

          (* Induced k x k action matrix on H^2 from compatible pair (alphaInv, B). *)
          fun inducedMatPerm (alphaInvOpt : (Perm.t -> Perm.t) option, bMat : 'a MatCtx.mat) : 'a MatCtx.mat =
            let
              val barList = Option.valOf (#barPermOpt h2)
              val barVec = Vector.fromList barList
            in
              Vector.tabulate (k, fn i =>
                let
                  val fi = Vector.sub (barVec, i)
                  fun fAct (x, y) =
                    case alphaInvOpt of
                      NONE => vecMulMat rCtx (fi (x, y), bMat)
                    | SOME aInv => vecMulMat rCtx (fi (aInv x, aInv y), bMat)
                  val tailAct = evalBar2OnPres (rCtx, cm, SOME fAct, NONE)
                in
                  case projectToCohomFF (fCtx, #basis h2, #b2Mat h2, tailAct) of
                    SOME coords => coords
                  | NONE => E.raiseError (E.Domain, "GroupCohom.distinctExtensions", "action failed to preserve H^2")
                end)
            end

          fun inducedMatPc (alphaInvOpt : (PC.elt -> PC.elt) option, bMat : 'a MatCtx.mat) : 'a MatCtx.mat =
            let
              val barList = Option.valOf (#barPcOpt h2)
              val barVec = Vector.fromList barList
            in
              Vector.tabulate (k, fn i =>
                let
                  val fi = Vector.sub (barVec, i)
                  fun fAct (x, y) =
                    case alphaInvOpt of
                      NONE => vecMulMat rCtx (fi (x, y), bMat)
                    | SOME aInv => vecMulMat rCtx (fi (aInv x, aInv y), bMat)
                  val tailAct = evalBar2OnPres (rCtx, cm, NONE, SOME fAct)
                in
                  case projectToCohomFF (fCtx, #basis h2, #b2Mat h2, tailAct) of
                    SOME coords => coords
                  | NONE => E.raiseError (E.Domain, "GroupCohom.distinctExtensions", "action failed to preserve H^2")
                end)
            end

          val actMats : 'a MatCtx.mat list =
            case #grpKind cm of
              KPerm g =>
                let
                  val autG = AutoGroup.autPermGroup bdg g
                  val evalM = Option.valOf (#evalPermMatOpt cm)
                  val gGensVec = Vector.fromList (PG.generators g)
                  val mAct = List.map (fn bm => inducedMatPerm (NONE, bm)) modAutMats
                  val autAct =
                    if isTrivialMod then
                      List.map (fn a => inducedMatPerm (SOME (fn x => AutoGroup.applyInv (a, x)), idD))
                        (AutoGroup.generators autG)
                    else
                      let
                        val autToCheck =
                          if IntInf.<= (AutoGroup.order autG, IntInf.fromInt 128) then
                            let
                              val {permGroup = autPg, iso = autIso} = AutoGroup.permRep bdg autG
                              val ps = PG.elements bdg autPg
                            in
                              List.map (fn p => MM.applyHom (#backward autIso, p)) ps
                            end
                          else AutoGroup.generators autG
                        fun compatFor (a : Perm.t AutoGroup.auto) : 'a MatCtx.mat list =
                          let
                            val twistedMats = Vector.map (fn x => evalM (AutoGroup.apply (a, x))) gGensVec
                            val interBasis = solveIntertwiners (fCtx, d, #actionMats cm, twistedMats)
                          in
                            case findCompatibleInvertible (fCtx, ctx, d, interBasis) of
                              [] => []
                            | b :: _ => [inducedMatPerm (SOME (fn x => AutoGroup.applyInv (a, x)), b)]
                          end
                      in
                        List.concat (List.map compatFor autToCheck)
                      end
                in
                  mAct @ autAct
                end
            | KPc g =>
                let
                  val autG = AutoGroup.autPcGroup bdg g
                  val evalM = Option.valOf (#evalPcMatOpt cm)
                  val gGensVec = Vector.fromList (PC.pcGens g)
                  val mAct = List.map (fn bm => inducedMatPc (NONE, bm)) modAutMats
                  val autAct =
                    if isTrivialMod then
                      List.map (fn a => inducedMatPc (SOME (fn x => AutoGroup.applyInv (a, x)), idD))
                        (AutoGroup.generators autG)
                    else
                      let
                        val autGens = AutoGroup.generators autG
                        fun compatFor (a : PC.elt AutoGroup.auto) : 'a MatCtx.mat list =
                          let
                            val twistedMats = Vector.map (fn x => evalM (AutoGroup.apply (a, x))) gGensVec
                            val interBasis = solveIntertwiners (fCtx, d, #actionMats cm, twistedMats)
                          in
                            case findCompatibleInvertible (fCtx, ctx, d, interBasis) of
                              [] => []
                            | b :: _ => [inducedMatPc (SOME (fn x => AutoGroup.applyInv (a, x)), b)]
                          end
                      in
                        List.concat (List.map compatFor autGens)
                      end
                in
                  mAct @ autAct
                end

          val actMatsWithInvs =
            List.foldr (fn (m, acc) =>
              case MatCtx.invOpt fCtx m of SOME iv => m :: iv :: acc | NONE => m :: acc) [] actMats

          (* Partition allCoords into orbits under actMatsWithInvs! *)
          fun partitionOrbits ([], _, repsRev) = List.rev repsRev
            | partitionOrbits (v :: vs, vis, repsRev) =
                case avlFind (vecCmp rCtx) (vis, v) of
                  SOME _ => partitionOrbits (vs, vis, repsRev)
                | NONE =>
                    let
                      fun bfs ([], [], mp) = mp
                        | bfs ([], bk, mp) = bfs (List.rev bk, [], mp)
                        | bfs (u :: qs, bk, mp) =
                            let
                              fun step ([], b2, m2) = bfs (qs, b2, m2)
                                | step (matA :: ms, b2, m2) =
                                    let val w = vecMulMat rCtx (u, matA) in
                                      case avlFind (vecCmp rCtx) (m2, w) of
                                        SOME _ => step (ms, b2, m2)
                                      | NONE => step (ms, w :: b2, avlInsert (vecCmp rCtx) (m2, w, ()))
                                    end
                            in
                              step (actMatsWithInvs, bk, mp)
                            end
                      val vis' = bfs ([v], [], avlInsert (vecCmp rCtx) (vis, v, ()))
                    in
                      partitionOrbits (vs, vis', v :: repsRev)
                    end

          val orbitReps = partitionOrbits (allCoords, Leaf, [])
        in
          List.map (fn coords => buildExtensionFp (ctx, cm, linCombCocycles (rCtx, tailLen, basisVec, coords))) orbitReps
        end
    end

  (* ---- Functorial Maps: restriction, corestriction, inflation ---- *)

  (* Build exact 1-cocycle evaluator G -> M from a 1-cocycle on `origGens` using (d+1)x(d+1) affine rep! *)
  fun buildOneCocycleEvalPerm (bdg : budget, ctx : 'a RingCtx.finite_field_ctx,
                               cm : 'a cohom_mod, g : PG.t, zOrig : 'a vector) : Perm.t -> 'a vector =
    let
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val d = #dim cm
      val rOrig = #origNumGens (#pres cm)
    in
      if d = 0 then (fn _ => Vector.fromList [])
      else
        let
          fun mkAffine (matM : 'a MatCtx.mat, zi : 'a vector) : 'a MatCtx.mat =
            Vector.tabulate (d + 1, fn row =>
              Vector.tabulate (d + 1, fn col =>
                if row < d andalso col < d then Vector.sub (Vector.sub (matM, row), col)
                else if row < d then #zero rCtx
                else if col < d then Vector.sub (zi, col)
                else #one rCtx))
          val affMats =
            List.tabulate (rOrig, fn i =>
              let val zi = Vector.tabulate (d, fn c => Vector.sub (zOrig, i * d + c)) in
                mkAffine (Vector.sub (#actionMats cm, i), zi)
              end)
          fun invAff matA = Option.valOf (MatCtx.invOpt fCtx matA)
          val glCtx = matGroupCtx (rCtx, d + 1, invAff)
          val hom = PG.homFromImages bdg (g, glCtx, affMats)
        in
          fn x =>
            let val m = MM.applyHom (hom, x) in
              Vector.tabulate (d, fn c => Vector.sub (Vector.sub (m, d), c))
            end
        end
    end

  fun buildOneCocycleEvalPc (ctx : 'a RingCtx.finite_field_ctx,
                             cm : 'a cohom_mod, g : PC.t, zOrig : 'a vector) : PC.elt -> 'a vector =
    let
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val d = #dim cm
      val nPc = PC.numPcGens g
    in
      if d = 0 then (fn _ => Vector.fromList [])
      else
        let
          fun mkAffine (matM : 'a MatCtx.mat, zi : 'a vector) : 'a MatCtx.mat =
            Vector.tabulate (d + 1, fn row =>
              Vector.tabulate (d + 1, fn col =>
                if row < d andalso col < d then Vector.sub (Vector.sub (matM, row), col)
                else if row < d then #zero rCtx
                else if col < d then Vector.sub (zi, col)
                else #one rCtx))
          val affMats =
            List.tabulate (nPc, fn i =>
              let val zi = Vector.tabulate (d, fn c => Vector.sub (zOrig, i * d + c)) in
                mkAffine (Vector.sub (#actionMats cm, i), zi)
              end)
          fun invAff matA = Option.valOf (MatCtx.invOpt fCtx matA)
          val glCtx = matGroupCtx (rCtx, d + 1, invAff)
          val hom = PC.homFromImages (g, glCtx, affMats)
        in
          fn x =>
            let val m = MM.applyHom (hom, x) in
              Vector.tabulate (d, fn c => Vector.sub (Vector.sub (m, d), c))
            end
        end
    end

  (* Project an original-generator 1-cocycle onto `h1FF` basis (by converting via pres or directly). *)
  fun projectOneCocycleOrigFF (bdg : budget, ctx : 'a RingCtx.finite_field_ctx,
                               cm : 'a cohom_mod, h1OrigBasis : 'a vector list, zOrig : 'a vector)
      : 'a vector =
    let
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val d = #dim cm
      val b1Orig = buildD0Mat (rCtx, d, #actionMats cm)
    in
      case projectToCohomFF (fCtx, h1OrigBasis, b1Orig, zOrig) of
        SOME coords => coords
      | NONE => E.raiseError (E.Domain, "GroupCohom.projectOneCocycle", "1-cocycle projection failed")
    end

  fun restriction (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      {fullMod : 'a cohom_mod, subMod : 'a cohom_mod, degree : int} : 'a MatCtx.mat =
    let
      val oper = "GroupCohom.restriction"
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val d = #dim fullMod
      val () =
        if d <> #dim subMod then E.raiseError (E.DimensionMismatch, oper, "module dimensions differ") else ()
      val () =
        if degree < 0 orelse degree > 2 then E.raiseError (E.Domain, oper, "degree must be 0, 1, or 2") else ()
    in
      case (#grpKind fullMod, #grpKind subMod) of
        (KPerm g, KPerm h) =>
          let
            val () =
              if not (PG.isSubgroup (h, g)) then
                E.raiseError (E.Domain, oper, "subMod group is not a subgroup of fullMod group")
              else ()
            val evalG = Option.valOf (#evalPermMatOpt fullMod)
            val hGens = PG.generators h
            val () =
              let
                fun chk (i, []) = ()
                  | chk (i, x :: xs) =
                      if not (matEq rCtx (evalG x, Vector.sub (#actionMats subMod, i))) then
                        E.raiseError (E.Domain, oper, "action matrices on subgroup do not match parent module")
                      else chk (i + 1, xs)
              in
                chk (0, hGens)
              end
          in
            if degree = 0 then
              let
                val h0G = h0FF bdg ctx fullMod
                val h0H = h0FF bdg ctx subMod
              in
                if #dim h0G = 0 then matZero (rCtx, 0, #dim h0H)
                else
                  Vector.fromList
                    (List.map (fn v =>
                      Option.valOf (projectToCohomFF (fCtx, #basis h0H, Vector.fromList [], v))) (#basis h0G))
              end
            else if degree = 1 then
              let
                val h1G = h1FF bdg ctx fullMod
                val h1H = h1FF bdg ctx subMod
              in
                if #dim h1G = 0 then matZero (rCtx, 0, #dim h1H)
                else
                  Vector.fromList
                    (List.map (fn zG =>
                      let
                        val evalZ = buildOneCocycleEvalPerm (bdg, ctx, fullMod, g, zG)
                        val blocks = Vector.fromList (List.map evalZ hGens)
                        val zH = Vector.tabulate (List.length hGens * d, fn idx =>
                          Vector.sub (Vector.sub (blocks, idx div d), idx mod d))
                      in
                        projectOneCocycleOrigFF (bdg, ctx, subMod, #basis h1H, zH)
                      end) (#basis h1G))
              end
            else
              let
                val h2G = h2FullFF (bdg, ctx, fullMod)
                val h2H = h2FullFF (bdg, ctx, subMod)
              in
                if #dim h2G = 0 then matZero (rCtx, 0, #dim h2H)
                else
                  let val barGList = Option.valOf (#barPermOpt h2G) in
                    Vector.fromList
                      (List.map (fn fG =>
                        let val tailH = evalBar2OnPres (rCtx, subMod, SOME fG, NONE) in
                          Option.valOf (projectToCohomFF (fCtx, #basis h2H, #b2Mat h2H, tailH))
                        end) barGList)
                  end
              end
          end
      | (KPc g, KPc h) =>
          let
            val () =
              if not (PC.isSubgroup (h, g)) then
                E.raiseError (E.Domain, oper, "subMod PC group is not a subgroup of fullMod PC group")
              else ()
            val evalG = Option.valOf (#evalPcMatOpt fullMod)
            val hGens = PC.pcGens h
            val () =
              let
                fun chk (i, []) = ()
                  | chk (i, x :: xs) =
                      if not (matEq rCtx (evalG x, Vector.sub (#actionMats subMod, i))) then
                        E.raiseError (E.Domain, oper, "action matrices on PC subgroup do not match parent module")
                      else chk (i + 1, xs)
              in
                chk (0, hGens)
              end
          in
            if degree = 0 then
              let
                val h0G = h0FF bdg ctx fullMod
                val h0H = h0FF bdg ctx subMod
              in
                if #dim h0G = 0 then matZero (rCtx, 0, #dim h0H)
                else
                  Vector.fromList
                    (List.map (fn v =>
                      Option.valOf (projectToCohomFF (fCtx, #basis h0H, Vector.fromList [], v))) (#basis h0G))
              end
            else if degree = 1 then
              let
                val h1G = h1FF bdg ctx fullMod
                val h1H = h1FF bdg ctx subMod
              in
                if #dim h1G = 0 then matZero (rCtx, 0, #dim h1H)
                else
                  Vector.fromList
                    (List.map (fn zG =>
                      let
                        val evalZ = buildOneCocycleEvalPc (ctx, fullMod, g, zG)
                        val blocks = Vector.fromList (List.map evalZ hGens)
                        val zH = Vector.tabulate (List.length hGens * d, fn idx =>
                          Vector.sub (Vector.sub (blocks, idx div d), idx mod d))
                      in
                        projectOneCocycleOrigFF (bdg, ctx, subMod, #basis h1H, zH)
                      end) (#basis h1G))
              end
            else
              let
                val h2G = h2FullFF (bdg, ctx, fullMod)
                val h2H = h2FullFF (bdg, ctx, subMod)
              in
                if #dim h2G = 0 then matZero (rCtx, 0, #dim h2H)
                else
                  let val barGList = Option.valOf (#barPcOpt h2G) in
                    Vector.fromList
                      (List.map (fn fG =>
                        let val tailH = evalBar2OnPres (rCtx, subMod, NONE, SOME fG) in
                          Option.valOf (projectToCohomFF (fCtx, #basis h2H, #b2Mat h2H, tailH))
                        end) barGList)
                  end
              end
          end
      | _ => E.raiseError (E.Domain, oper, "fullMod and subMod must share group representation kind")
    end

  fun corestriction (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      {subMod : 'a cohom_mod, fullMod : 'a cohom_mod, degree : int} : 'a MatCtx.mat =
    let
      val oper = "GroupCohom.corestriction"
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val d = #dim fullMod
      val () =
        if d <> #dim subMod then E.raiseError (E.DimensionMismatch, oper, "module dimensions differ") else ()
      val () =
        if degree < 0 orelse degree > 2 then E.raiseError (E.Domain, oper, "degree must be 0, 1, or 2") else ()
    in
      case (#grpKind fullMod, #grpKind subMod) of
        (KPerm g, KPerm h) =>
          let
            val () =
              if not (PG.isSubgroup (h, g)) then
                E.raiseError (E.Domain, oper, "subMod group is not a subgroup of fullMod group")
              else ()
            val evalG = Option.valOf (#evalPermMatOpt fullMod)
            val decomp = buildPermCosetDecomp (bdg, g, h)
            val m = #index decomp
            val trans = #transversals decomp
            val transMats = Vector.map evalG trans
            val stepFn = #step decomp
            val gGens = PG.generators g
          in
            if degree = 0 then
              let
                val h0H = h0FF bdg ctx subMod
                val h0G = h0FF bdg ctx fullMod
              in
                if #dim h0H = 0 then matZero (rCtx, 0, #dim h0G)
                else
                  Vector.fromList
                    (List.map (fn v =>
                      let
                        fun sumTr (i, acc) =
                          if i >= m then acc
                          else sumTr (i + 1, vecAdd rCtx (acc, vecMulMat rCtx (v, Vector.sub (transMats, i))))
                        val trV = sumTr (0, vecZero (rCtx, d))
                      in
                        Option.valOf (projectToCohomFF (fCtx, #basis h0G, Vector.fromList [], trV))
                      end) (#basis h0H))
              end
            else if degree = 1 then
              let
                val h1H = h1FF bdg ctx subMod
                val h1G = h1FF bdg ctx fullMod
              in
                if #dim h1H = 0 then matZero (rCtx, 0, #dim h1G)
                else
                  Vector.fromList
                    (List.map (fn zH =>
                      let
                        val evalZH = buildOneCocycleEvalPerm (bdg, ctx, subMod, h, zH)
                        fun corOnElem x =
                          let
                            fun go (i, acc) =
                              if i >= m then acc
                              else
                                let
                                  val (hElem, j) = stepFn (x, i)
                                  val term = vecMulMat rCtx (evalZH hElem, Vector.sub (transMats, j))
                                in
                                  go (i + 1, vecAdd rCtx (acc, term))
                                end
                          in
                            go (0, vecZero (rCtx, d))
                          end
                        val blocks = Vector.fromList (List.map corOnElem gGens)
                        val zG = Vector.tabulate (List.length gGens * d, fn idx =>
                          Vector.sub (Vector.sub (blocks, idx div d), idx mod d))
                      in
                        projectOneCocycleOrigFF (bdg, ctx, fullMod, #basis h1G, zG)
                      end) (#basis h1H))
              end
            else
              let
                val h2H = h2FullFF (bdg, ctx, subMod)
                val h2G = h2FullFF (bdg, ctx, fullMod)
              in
                if #dim h2H = 0 then matZero (rCtx, 0, #dim h2G)
                else
                  let val barHList = Option.valOf (#barPermOpt h2H) in
                    Vector.fromList
                      (List.map (fn fH =>
                        let
                          val fG = transferBar2 (rCtx, d, decomp, evalG, fH)
                          val tailG = evalBar2OnPres (rCtx, fullMod, SOME fG, NONE)
                        in
                          Option.valOf (projectToCohomFF (fCtx, #basis h2G, #b2Mat h2G, tailG))
                        end) barHList)
                  end
              end
          end
      | (KPc g, KPc h) =>
          let
            val () =
              if not (PC.isSubgroup (h, g)) then
                E.raiseError (E.Domain, oper, "subMod PC group is not a subgroup of fullMod PC group")
              else ()
            val evalG = Option.valOf (#evalPcMatOpt fullMod)
            val decomp = buildPcCosetDecomp (bdg, g, h)
            val m = #index decomp
            val trans = #transversals decomp
            val transMats = Vector.map evalG trans
            val stepFn = #step decomp
            val gGens = PC.pcGens g
          in
            if degree = 0 then
              let
                val h0H = h0FF bdg ctx subMod
                val h0G = h0FF bdg ctx fullMod
              in
                if #dim h0H = 0 then matZero (rCtx, 0, #dim h0G)
                else
                  Vector.fromList
                    (List.map (fn v =>
                      let
                        fun sumTr (i, acc) =
                          if i >= m then acc
                          else sumTr (i + 1, vecAdd rCtx (acc, vecMulMat rCtx (v, Vector.sub (transMats, i))))
                        val trV = sumTr (0, vecZero (rCtx, d))
                      in
                        Option.valOf (projectToCohomFF (fCtx, #basis h0G, Vector.fromList [], trV))
                      end) (#basis h0H))
              end
            else if degree = 1 then
              let
                val h1H = h1FF bdg ctx subMod
                val h1G = h1FF bdg ctx fullMod
              in
                if #dim h1H = 0 then matZero (rCtx, 0, #dim h1G)
                else
                  Vector.fromList
                    (List.map (fn zH =>
                      let
                        val evalZH = buildOneCocycleEvalPc (ctx, subMod, h, zH)
                        fun corOnElem x =
                          let
                            fun go (i, acc) =
                              if i >= m then acc
                              else
                                let
                                  val (hElem, j) = stepFn (x, i)
                                  val term = vecMulMat rCtx (evalZH hElem, Vector.sub (transMats, j))
                                in
                                  go (i + 1, vecAdd rCtx (acc, term))
                                end
                          in
                            go (0, vecZero (rCtx, d))
                          end
                        val blocks = Vector.fromList (List.map corOnElem gGens)
                        val zG = Vector.tabulate (List.length gGens * d, fn idx =>
                          Vector.sub (Vector.sub (blocks, idx div d), idx mod d))
                      in
                        projectOneCocycleOrigFF (bdg, ctx, fullMod, #basis h1G, zG)
                      end) (#basis h1H))
              end
            else
              let
                val h2H = h2FullFF (bdg, ctx, subMod)
                val h2G = h2FullFF (bdg, ctx, fullMod)
              in
                if #dim h2H = 0 then matZero (rCtx, 0, #dim h2G)
                else
                  let val barHList = Option.valOf (#barPcOpt h2H) in
                    Vector.fromList
                      (List.map (fn fH =>
                        let
                          val fG = transferBar2 (rCtx, d, decomp, evalG, fH)
                          val tailG = evalBar2OnPres (rCtx, fullMod, NONE, SOME fG)
                        in
                          Option.valOf (projectToCohomFF (fCtx, #basis h2G, #b2Mat h2G, tailG))
                        end) barHList)
                  end
              end
          end
      | _ => E.raiseError (E.Domain, oper, "subMod and fullMod must share group representation kind")
    end

  (* Solve G-equivariant module embedding E : M_Q -> M_G^N (matrix dQ x dG of full row rank dQ)
     such that M_Q(pi(g_i)) * E = E * M_G(g_i) for all i and E * (M_G(n) - I) = 0 for all n in N. *)
  fun findModuleEmbedding
      (fCtx : 'a RingCtx.field_ctx, ctx : 'a RingCtx.finite_field_ctx,
       dQ : int, dG : int,
       qMatsOnGGens : 'a MatCtx.mat vector,
       gMats : 'a MatCtx.mat vector,
       kerMats : 'a MatCtx.mat list) : 'a MatCtx.mat option =
    let
      val rCtx = #ring fCtx
    in
      if dQ = 0 then SOME (matZero (rCtx, 0, dG))
      else if dQ > dG then NONE
      else if dQ = dG andalso
              Vector.foldli (fn (i, mq, ok) => ok andalso matEq rCtx (mq, Vector.sub (gMats, i))) true qMatsOnGGens andalso
              List.all (fn mn => matEq rCtx (mn, matId (rCtx, dG))) kerMats
      then SOME (matId (rCtx, dG))
      else
        let
          val nVars = dQ * dG
          val mCount = Vector.length gMats
          val kCount = List.length kerMats
          val kerVec = Vector.fromList kerMats
          val idDG = matId (rCtx, dG)
          val totalCols = (mCount + kCount) * nVars
          val sysMat =
            Vector.tabulate (nVars, fn rowIdx =>
              let
                val p = rowIdx div dG
                val q = rowIdx mod dG
              in
                Vector.tabulate (totalCols, fn colIdx =>
                  let
                    val blk = colIdx div nVars
                    val rem = colIdx mod nVars
                    val r = rem div dG
                    val c = rem mod dG
                  in
                    if blk < mCount then
                      let
                        val mq = Vector.sub (qMatsOnGGens, blk)
                        val mg = Vector.sub (gMats, blk)
                        val t1 = if q = c then Vector.sub (Vector.sub (mq, r), p) else #zero rCtx
                        val t2 = if p = r then Vector.sub (Vector.sub (mg, q), c) else #zero rCtx
                      in
                        #sub rCtx (t1, t2)
                      end
                    else
                      let
                        val mn = MatCtx.subMat rCtx (Vector.sub (kerVec, blk - mCount), idDG)
                      in
                        if p = r then Vector.sub (Vector.sub (mn, q), c) else #zero rCtx
                      end
                  end)
              end)
          val kMat = MatCtx.ker fCtx sysMat
          val basisMats =
            Vector.foldr
              (fn (vec, acc) =>
                Vector.tabulate (dQ, fn r => Vector.tabulate (dG, fn c => Vector.sub (vec, r * dG + c))) :: acc)
              [] kMat
          fun findFullRank [] = NONE
            | findFullRank (m :: ms) =
                if MatCtx.rank fCtx m = dQ then SOME m else findFullRank ms
        in
          case findFullRank basisMats of
            SOME e => SOME e
          | NONE =>
              (* Search small linear combinations of basisMats for a rank-dQ embedding. *)
              let
                val bVec = Vector.fromList basisMats
                val nb = Vector.length bVec
                val elems = listFieldElements ctx
                fun search (i, cur, cnt) =
                  if cnt >= 256 then (NONE, cnt)
                  else if i >= nb then
                    if MatCtx.rank fCtx cur = dQ then (SOME cur, cnt + 1) else (NONE, cnt + 1)
                  else
                    let
                      val bi = Vector.sub (bVec, i)
                      fun loop ([], c) = (NONE, c)
                        | loop (a :: rest, c) =
                            let
                              val nxt =
                                if #isZero rCtx a then cur
                                else MatCtx.add rCtx (cur, Vector.map (Vector.map (fn x => #mul rCtx (a, x))) bi)
                            in
                              case search (i + 1, nxt, c) of
                                (SOME e, c') => (SOME e, c')
                              | (NONE, c') => loop (rest, c')
                            end
                    in
                      loop (elems, cnt)
                    end
              in
                #1 (search (0, matZero (rCtx, dQ, dG), 0))
              end
        end
    end

  fun inflation (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      {quotMod : 'a cohom_mod, fullMod : 'a cohom_mod, degree : int} : 'a MatCtx.mat =
    let
      val oper = "GroupCohom.inflation"
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val dQ = #dim quotMod
      val dG = #dim fullMod
      val () =
        if degree < 0 orelse degree > 2 then E.raiseError (E.Domain, oper, "degree must be 0, 1, or 2") else ()
      val () =
        if dQ > dG then E.raiseError (E.DimensionMismatch, oper, "quotMod dimension exceeds fullMod dimension") else ()
    in
      case (#grpKind fullMod, #grpKind quotMod) of
        (KPerm g, KPerm q) =>
          let
            val ordG = PG.order g
            val ordQ = PG.order q
            val () =
              if IntInf.rem (ordG, ordQ) <> zeroI then
                E.raiseError (E.Domain, oper, "|Q| does not divide |G|")
              else ()
            val ordN = IntInf.quot (ordG, ordQ)
            val evalG = Option.valOf (#evalPermMatOpt fullMod)
            val evalQ = Option.valOf (#evalPermMatOpt quotMod)
            val gGens = PG.generators g
            val qGens = PG.generators q
            val qCtx = PG.groupCtx q

            (* Discover surjective homomorphism pi : G ->> Q and module embedding E : M_Q -> M_G^N! *)
            fun tryDirectHom () : ((Perm.t, Perm.t) MM.hom * 'a MatCtx.mat) option =
              if List.length gGens <> List.length qGens then NONE
              else
                let
                  val piOpt = (SOME (PG.homFromImages bdg (g, qCtx, qGens))) handle E.Error _ => NONE
                in
                  case piOpt of
                    NONE => NONE
                  | SOME pi =>
                      let
                        val kerN = PG.homKernel bdg (g, pi, op =)
                      in
                        if PG.order kerN <> ordN then NONE
                        else
                          let
                            val qMatsOnG = Vector.fromList (List.map (fn x => evalQ (MM.applyHom (pi, x))) gGens)
                            val kerMats = List.map evalG (PG.generators kerN)
                          in
                            case findModuleEmbedding (fCtx, ctx, dQ, dG, qMatsOnG, #actionMats fullMod, kerMats) of
                              SOME eMat => SOME (pi, eMat)
                            | NONE => NONE
                          end
                      end
                end

            fun searchNormal () : ((Perm.t, Perm.t) MM.hom * 'a MatCtx.mat) option =
              let
                val norms = PS.normalSubgroups bdg g
                fun tryNorm [] = NONE
                  | tryNorm (sc :: rest) =
                      if #order sc <> ordN then tryNorm rest
                      else
                        let
                          val kerN = #subgroup sc
                          val {quot = gModN, hom = qHom} = PG.quotient bdg (g, kerN)
                        in
                          case PS.isIsomorphic bdg (gModN, q) of
                            NONE => tryNorm rest
                          | SOME iso =>
                              let
                                val pi = MM.composeHom (qHom, #forward iso)
                                val qMatsOnG = Vector.fromList (List.map (fn x => evalQ (MM.applyHom (pi, x))) gGens)
                                val kerMats = List.map evalG (PG.generators kerN)
                              in
                                case findModuleEmbedding (fCtx, ctx, dQ, dG, qMatsOnG, #actionMats fullMod, kerMats) of
                                  SOME eMat => SOME (pi, eMat)
                                | NONE => tryNorm rest
                              end
                        end
              in
                tryNorm norms
              end

            val (pi, eMat) =
              case tryDirectHom () of
                SOME r => r
              | NONE =>
                  (case searchNormal () of
                     SOME r => r
                   | NONE => E.raiseError (E.Domain, oper, "no compatible quotient homomorphism G ->> Q found"))
          in
            if degree = 0 then
              let
                val h0Q = h0FF bdg ctx quotMod
                val h0G = h0FF bdg ctx fullMod
              in
                if #dim h0Q = 0 then matZero (rCtx, 0, #dim h0G)
                else
                  Vector.fromList
                    (List.map (fn v =>
                      let val vG = vecMulMat rCtx (v, eMat) in
                        Option.valOf (projectToCohomFF (fCtx, #basis h0G, Vector.fromList [], vG))
                      end) (#basis h0Q))
              end
            else if degree = 1 then
              let
                val h1Q = h1FF bdg ctx quotMod
                val h1G = h1FF bdg ctx fullMod
              in
                if #dim h1Q = 0 then matZero (rCtx, 0, #dim h1G)
                else
                  Vector.fromList
                    (List.map (fn zQ =>
                      let
                        val evalZQ = buildOneCocycleEvalPerm (bdg, ctx, quotMod, q, zQ)
                        val blocks = Vector.fromList (List.map (fn x => vecMulMat rCtx (evalZQ (MM.applyHom (pi, x)), eMat)) gGens)
                        val zG = Vector.tabulate (List.length gGens * dG, fn idx =>
                          Vector.sub (Vector.sub (blocks, idx div dG), idx mod dG))
                      in
                        projectOneCocycleOrigFF (bdg, ctx, fullMod, #basis h1G, zG)
                      end) (#basis h1Q))
              end
            else
              let
                val h2Q = h2FullFF (bdg, ctx, quotMod)
                val h2G = h2FullFF (bdg, ctx, fullMod)
              in
                if #dim h2Q = 0 then matZero (rCtx, 0, #dim h2G)
                else
                  let val barQList = Option.valOf (#barPermOpt h2Q) in
                    Vector.fromList
                      (List.map (fn fQ =>
                        let
                          fun fG (g1, g2) =
                            vecMulMat rCtx (fQ (MM.applyHom (pi, g1), MM.applyHom (pi, g2)), eMat)
                          val tailG = evalBar2OnPres (rCtx, fullMod, SOME fG, NONE)
                        in
                          Option.valOf (projectToCohomFF (fCtx, #basis h2G, #b2Mat h2G, tailG))
                        end) barQList)
                  end
              end
          end
      | (KPc g, KPc q) =>
          let
            val ordG = PC.order g
            val ordQ = PC.order q
            val () =
              if IntInf.rem (ordG, ordQ) <> zeroI then
                E.raiseError (E.Domain, oper, "|Q| does not divide |G|")
              else ()
            val ordN = IntInf.quot (ordG, ordQ)
            val evalG = Option.valOf (#evalPcMatOpt fullMod)
            val evalQ = Option.valOf (#evalPcMatOpt quotMod)
            val gGens = PC.pcGens g
            val norms = PC.normalSubgroups bdg g
            fun tryNorm [] = NONE
              | tryNorm (sc :: rest) =
                  if #order sc <> ordN then tryNorm rest
                  else
                    let
                      val kerN = #subgroup sc
                      val {quot = gModN, hom = qHom} = PC.quotient (g, kerN)
                    in
                      case PC.isIsomorphic bdg (gModN, q) of
                        NONE => tryNorm rest
                      | SOME iso =>
                          let
                            val pi = MM.composeHom (qHom, #forward iso)
                            val qMatsOnG = Vector.fromList (List.map (fn x => evalQ (MM.applyHom (pi, x))) gGens)
                            val kerMats = List.map evalG (PC.pcGens kerN)
                          in
                            case findModuleEmbedding (fCtx, ctx, dQ, dG, qMatsOnG, #actionMats fullMod, kerMats) of
                              SOME eMat => SOME (pi, eMat)
                            | NONE => tryNorm rest
                          end
                    end
            val (pi, eMat) =
              case tryNorm norms of
                SOME r => r
              | NONE => E.raiseError (E.Domain, oper, "no compatible PC quotient homomorphism G ->> Q found")
          in
            if degree = 0 then
              let
                val h0Q = h0FF bdg ctx quotMod
                val h0G = h0FF bdg ctx fullMod
              in
                if #dim h0Q = 0 then matZero (rCtx, 0, #dim h0G)
                else
                  Vector.fromList
                    (List.map (fn v =>
                      Option.valOf (projectToCohomFF (fCtx, #basis h0G, Vector.fromList [], vecMulMat rCtx (v, eMat)))) (#basis h0Q))
              end
            else if degree = 1 then
              let
                val h1Q = h1FF bdg ctx quotMod
                val h1G = h1FF bdg ctx fullMod
              in
                if #dim h1Q = 0 then matZero (rCtx, 0, #dim h1G)
                else
                  Vector.fromList
                    (List.map (fn zQ =>
                      let
                        val evalZQ = buildOneCocycleEvalPc (ctx, quotMod, q, zQ)
                        val blocks = Vector.fromList (List.map (fn x => vecMulMat rCtx (evalZQ (MM.applyHom (pi, x)), eMat)) gGens)
                        val zG = Vector.tabulate (List.length gGens * dG, fn idx =>
                          Vector.sub (Vector.sub (blocks, idx div dG), idx mod dG))
                      in
                        projectOneCocycleOrigFF (bdg, ctx, fullMod, #basis h1G, zG)
                      end) (#basis h1Q))
              end
            else
              let
                val h2Q = h2FullFF (bdg, ctx, quotMod)
                val h2G = h2FullFF (bdg, ctx, fullMod)
              in
                if #dim h2Q = 0 then matZero (rCtx, 0, #dim h2G)
                else
                  let val barQList = Option.valOf (#barPcOpt h2Q) in
                    Vector.fromList
                      (List.map (fn fQ =>
                        let
                          fun fG (g1, g2) =
                            vecMulMat rCtx (fQ (MM.applyHom (pi, g1), MM.applyHom (pi, g2)), eMat)
                          val tailG = evalBar2OnPres (rCtx, fullMod, NONE, SOME fG)
                        in
                          Option.valOf (projectToCohomFF (fCtx, #basis h2G, #b2Mat h2G, tailG))
                        end) barQList)
                  end
              end
          end
      | _ => E.raiseError (E.Domain, oper, "quotMod and fullMod must share group representation kind")
    end

  (* ---- Sparse relation matrix export ---- *)

  fun denseToCsr (rCtx : 'a RingCtx.ring_ctx, rows : int, cols : int, mat : 'a MatCtx.mat) : 'a SEC.csr =
    let
      val entries =
        let
          fun loopR (i, acc) =
            if i >= rows then acc
            else
              let
                val row = Vector.sub (mat, i)
                fun loopC (j, a) =
                  if j >= cols then loopR (i + 1, a)
                  else
                    let val v = Vector.sub (row, j) in
                      if #isZero rCtx v then loopC (j + 1, a)
                      else loopC (j + 1, (i, j, v) :: a)
                    end
              in
                loopC (0, acc)
              end
        in
          List.rev (loopR (0, []))
        end
    in
      SEC.fromTriplets rCtx {rows = rows, cols = cols, entries = entries}
    end

  fun sparseRelationMatrix (ctx : 'a RingCtx.finite_field_ctx) (cm : 'a cohom_mod, deg : int) : 'a SEC.csr =
    let
      val oper = "GroupCohom.sparseRelationMatrix"
      val fCtx = #field ctx
      val rCtx = #ring fCtx
      val d = #dim cm
      val pr = #pres cm
    in
      if deg = 0 then
        let
          val m = buildD0Mat (rCtx, d, #actionMats cm)
          val cols = Vector.length (#actionMats cm) * d
        in
          denseToCsr (rCtx, d, cols, m)
        end
      else if deg = 1 then
        let
          val origRels = #origRelWords pr
          val rows = Vector.length (#actionMats cm) * d
        in
          if Vector.length origRels > 0 orelse #presNumGens pr = 0 then
            let
              val pairs = Vector.map (fn w => (w, Vector.fromList [])) origRels
              val m = buildD1MatFromPairs (rCtx, d, #actionMats cm, #actionInvs cm, pairs)
              val cols = Vector.length origRels * d
            in
              denseToCsr (rCtx, rows, cols, m)
            end
          else
            let
              val {z1Mat, ...} = h1PresFF (ctx, cm)
              val z1OrigRows =
                Vector.fromList (List.map (fn z => presCocycle1ToOrig (rCtx, cm, z)) (Vector.foldr (op ::) [] z1Mat))
              val z1Span =
                if Vector.length z1OrigRows = 0 then matZero (rCtx, 0, rows)
                else MatCtx.image fCtx z1OrigRows
              val parityMat =
                if Vector.length z1Span = 0 then matId (rCtx, rows)
                else MatCtx.rightKer fCtx z1Span
              val cols = if Vector.length parityMat = 0 then 0 else Vector.length (Vector.sub (parityMat, 0))
            in
              denseToCsr (rCtx, rows, cols, parityMat)
            end
        end
      else if deg = 2 then
        let
          val nRels = Vector.length (#presRelPairs pr)
          val rows = nRels * d
        in
          case #pcDataOpt pr of
            SOME pcd =>
              let
                val aMat = buildPcConsistencyMat (rCtx, d, pcd)
                val cols = if rows = 0 then 0 else Vector.length (Vector.sub (aMat, 0))
              in
                denseToCsr (rCtx, rows, cols, aMat)
              end
          | NONE =>
              (* Parity-check matrix whose left nullspace is Z^2(G, M) = span(H^2 basis U B^2)! *)
              let
                val h2 = h2FullFF (GroupBudget.default, ctx, cm)
                val z2Rows = Vector.fromList (#basis h2 @ Vector.foldr (op ::) [] (#b2Mat h2))
                val z2Span =
                  if Vector.length z2Rows = 0 then matZero (rCtx, 0, rows)
                  else MatCtx.image fCtx z2Rows
                val parityMat =
                  if Vector.length z2Span = 0 then matId (rCtx, rows)
                  else MatCtx.rightKer fCtx z2Span
                val cols = if Vector.length parityMat = 0 then 0 else Vector.length (Vector.sub (parityMat, 0))
              in
                denseToCsr (rCtx, rows, cols, parityMat)
              end
        end
      else
        E.raiseError (E.Domain, oper, "degree must be 0, 1, or 2")
    end
end
