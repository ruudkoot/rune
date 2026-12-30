(* Aschbacher C1-C8 reductions, constructive classical recognition, and
   immutable Composition Trees (`H67`) over finite fields.

   All randomized geometric probes thread explicit `Random.gen` and honour
   `MathError.rand_mode`, defaulting to verified `MathError.LasVegas` (`Proven`).
   Zero hidden `ref` caches.

   Implements: COMP_TREE where type slp = SlpGroup.slp and type perm_group = PermGroup.t *)
structure CompTree :> COMP_TREE
  where type slp = SlpGroup.slp
    and type perm_group = PermGroup.t =
struct
  type budget = GroupBudget.t
  type slp = SlpGroup.slp
  type perm_group = PermGroup.t

  datatype aschbacher_class =
      C1Reducible
    | C2Imprimitive
    | C3Semilinear
    | C4TensorProduct
    | C5Subfield
    | C6ExtraspecialNorm
    | C7TensorInduced
    | C8Classical
    | C9AlmostSimple
    | SmallLeaf
    | TrivialLeaf

  datatype classical_kind =
      ClassicSL
    | ClassicSp
    | ClassicSU
    | ClassicOmegaPlus
    | ClassicOmegaMinus
    | ClassicOmegaZero

  type 'a recognition = {
    kind : classical_kind,
    degree : int,
    fieldOrder : IntInf.int,
    order : IntInf.int,
    stdGens : 'a MatCtx.mat list,
    toSlp : 'a MatCtx.mat -> slp option
  }

  type leaf_summary = {
    name : string,
    order : IntInf.int,
    classKind : aschbacher_class
  }

  (* Immutable composition tree handle; existential closures avoid SML polymorphic
     recursion across C3 extension-field and C5 subfield changes while keeping zero refs. *)
  type 'a node = {
    degree : int,
    gens : 'a MatCtx.mat vector,
    classKind : aschbacher_class,
    order : IntInf.int,
    depth : int,
    leaves : leaf_summary list,
    toSlp : 'a MatCtx.mat -> slp option,
    sample : Random.gen -> 'a MatCtx.mat * Random.gen,
    verifyNode : budget -> bool
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Polymorphic persistent AVL map ---- *)

  datatype ('k, 'v) avl =
      Leaf
    | Node of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun height Leaf = 0
    | height (Node (h, _, _, _, _)) = h

  fun mkNode (k, v, l, r) =
    let val hl = height l val hr = height r in
      Node ((if hl > hr then hl else hr) + 1, k, v, l, r)
    end

  fun rotRight (Node (_, k, v, Node (_, lk, lv, ll, lr), r)) =
        mkNode (lk, lv, ll, mkNode (k, v, lr, r))
    | rotRight t = t

  fun rotLeft (Node (_, k, v, l, Node (_, rk, rv, rl, rr))) =
        mkNode (rk, rv, mkNode (k, v, l, rl), rr)
    | rotLeft t = t

  fun balance (k, v, l, r) =
    let val hl = height l val hr = height r in
      if hl > hr + 1 then
        case l of
          Node (_, _, _, ll, lr) =>
            if height ll >= height lr then rotRight (mkNode (k, v, l, r))
            else rotRight (mkNode (k, v, rotLeft l, r))
        | Leaf => mkNode (k, v, l, r)
      else if hr > hl + 1 then
        case r of
          Node (_, _, _, rl, rr) =>
            if height rr >= height rl then rotLeft (mkNode (k, v, l, r))
            else rotLeft (mkNode (k, v, l, rotRight r))
        | Leaf => mkNode (k, v, l, r)
      else mkNode (k, v, l, r)
    end

  fun avlFind cmp (t, key) =
    case t of
      Leaf => NONE
    | Node (_, k, v, l, r) =>
        case cmp (key, k) of
          EQUAL => SOME v
        | LESS => avlFind cmp (l, key)
        | GREATER => avlFind cmp (r, key)

  fun avlInsert cmp (t, key, value) =
    case t of
      Leaf => Node (1, key, value, Leaf, Leaf)
    | Node (_, k, v, l, r) =>
        case cmp (key, k) of
          EQUAL => mkNode (k, value, l, r)
        | LESS => balance (k, v, avlInsert cmp (l, key, value), r)
        | GREATER => balance (k, v, l, avlInsert cmp (r, key, value))

  fun avlToList t =
    let
      fun go (Leaf, acc) = acc
        | go (Node (_, k, v, l, r), acc) = go (l, (k, v) :: go (r, acc))
    in
      go (t, [])
    end

  (* ---- Core matrix, vector, and finite-field helpers ---- *)

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, exp, acc) =
        if exp <= 0 then acc
        else if exp mod 2 = 1 then go (IntInf.* (base, base), exp div 2, IntInf.* (acc, base))
        else go (IntInf.* (base, base), exp div 2, acc)
    in
      go (b, e, oneI)
    end

  fun intInfSqrt (n : IntInf.int) : IntInf.int =
    if IntInf.<= (n, zeroI) then zeroI
    else
      let
        fun go x =
          let val x' = IntInf.quot (IntInf.+ (x, IntInf.quot (n, x)), twoI) in
            if IntInf.>= (x', x) then x else go x'
          end
      in
        go n
      end

  fun randomIntInf (lo : IntInf.int, hi : IntInf.int) (rng : Random.gen) : IntInf.int * Random.gen =
    let
      val span = IntInf.+ (IntInf.- (hi, lo), oneI)
    in
      if IntInf.<= (span, oneI) then (lo, rng)
      else
        let
          val bits = MathBits.bitLength (IntInf.- (span, oneI))
          val nWords = (bits + 63) div 64
          val shift64 = IntInf.fromInt 64
          val two64 = powInf (twoI, 64)
          val _ = shift64
          fun drawWords (0, acc, g) = (acc, g)
            | drawWords (k, acc, g) =
                let
                  val (w, g') = Random.word64 g
                  val wI = Word64.toLargeInt w
                in
                  drawWords (k - 1, IntInf.+ (IntInf.* (acc, two64), wI), g')
                end
          val mask = IntInf.- (powInf (twoI, bits), oneI)
          fun reject g =
            let
              val (raw, g') = drawWords (nWords, zeroI, g)
              val cand = IntInf.andb (raw, mask)
            in
              if IntInf.< (cand, span) then (IntInf.+ (lo, cand), g')
              else reject g'
            end
        in
          reject rng
        end
    end

  fun zeroVec (r : 'a RingCtx.ring_ctx) (n : int) : 'a vector =
    Vector.tabulate (n, fn _ => #zero r)

  fun unitVec (r : 'a RingCtx.ring_ctx) (n : int, idx : int) : 'a vector =
    Vector.tabulate (n, fn i => if i = idx then #one r else #zero r)

  fun idMat (r : 'a RingCtx.ring_ctx) (n : int) : 'a MatCtx.mat =
    Vector.tabulate (n, fn i => unitVec r (n, i))

  fun zeroMat (r : 'a RingCtx.ring_ctx) (m : int, n : int) : 'a MatCtx.mat =
    let val z = zeroVec r n in Vector.tabulate (m, fn _ => z) end

  fun scaleMat (r : 'a RingCtx.ring_ctx) (c : 'a, m : 'a MatCtx.mat) : 'a MatCtx.mat =
    Vector.map (fn row => Vector.map (fn x => #mul r (c, x)) row) m

  fun mapMat (f : 'a -> 'b) (m : 'a MatCtx.mat) : 'b MatCtx.mat =
    Vector.map (fn row => Vector.map f row) m

  fun vecEqual (r : 'a RingCtx.ring_ctx) (u : 'a vector, v : 'a vector) : bool =
    let val n = Vector.length u in
      n = Vector.length v andalso
      let
        fun go i =
          if i >= n then true
          else #equal r (Vector.sub (u, i), Vector.sub (v, i)) andalso go (i + 1)
      in
        go 0
      end
    end

  fun vecCompare (r : 'a RingCtx.ring_ctx) (u : 'a vector, v : 'a vector) : order =
    let val nu = Vector.length u val nv = Vector.length v in
      case Int.compare (nu, nv) of
        EQUAL =>
          let
            fun go i =
              if i >= nu then EQUAL
              else
                case #compare r (Vector.sub (u, i), Vector.sub (v, i)) of
                  EQUAL => go (i + 1)
                | c => c
          in
            go 0
          end
      | c => c
    end

  fun matEqual (r : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : bool =
    let val na = Vector.length a in
      na = Vector.length b andalso
      let
        fun go i =
          if i >= na then true
          else vecEqual r (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
      in
        go 0
      end
    end

  fun matCompare (r : 'a RingCtx.ring_ctx) (a : 'a MatCtx.mat, b : 'a MatCtx.mat) : order =
    let val na = Vector.length a val nb = Vector.length b in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun go i =
              if i >= na then EQUAL
              else
                case vecCompare r (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | c => c
          in
            go 0
          end
      | c => c
    end

  fun isIdMat (r : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat) : bool =
    let val d = Vector.length m in
      let
        fun goI i =
          if i >= d then true
          else
            let
              val row = Vector.sub (m, i)
              fun goJ j =
                if j >= d then true
                else
                  let val expected = if i = j then #one r else #zero r in
                    #equal r (Vector.sub (row, j), expected) andalso goJ (j + 1)
                  end
            in
              goJ 0 andalso goI (i + 1)
            end
      in
        goI 0
      end
    end

  fun matGroupCtx (fctx : 'a RingCtx.field_ctx, d : int) : 'a MatCtx.mat RingCtx.group_ctx =
    MatGroup.groupCtx (MatGroup.fromGens (#ring fctx, d, []))

  fun invMatOrFail (fctx : 'a RingCtx.field_ctx) (oper : string, m : 'a MatCtx.mat) : 'a MatCtx.mat =
    if Vector.length m = 0 then m
    else
      case MatCtx.invOpt fctx m of
        SOME iv => iv
      | NONE => MathError.raiseError (MathError.Singular, oper, "matrix is singular")

  fun validateInvertibleGens (oper : string, fctx : 'a RingCtx.field_ctx, deg : int, gens : 'a MatCtx.mat list) : unit =
    let
      val () =
        if deg < 0 then
          MathError.raiseError (MathError.Domain, oper, "degree must be >= 0")
        else ()
      fun chk m =
        let val nr = Vector.length m in
          if deg = 0 then
            if nr = 0 then ()
            else MathError.raiseError (MathError.DimensionMismatch, oper, "expected 0x0 matrix")
          else if nr <> deg orelse Vector.exists (fn row => Vector.length row <> deg) m then
            MathError.raiseError (MathError.DimensionMismatch, oper, "matrix dimension mismatch")
          else
            case MatCtx.invOpt fctx m of
              SOME _ => ()
            | NONE => MathError.raiseError (MathError.Domain, oper, "generator matrix is singular")
        end
    in
      List.app chk gens
    end

  fun isValidMatrix (fctx : 'a RingCtx.field_ctx, deg : int, m : 'a MatCtx.mat) : bool =
    let val nr = Vector.length m in
      if deg = 0 then nr = 0
      else nr = deg andalso Vector.all (fn row => Vector.length row = deg) m
           andalso Option.isSome (MatCtx.invOpt fctx m)
    end

  fun randomFieldElem (ctx : 'a RingCtx.finite_field_ctx) (rng : Random.gen) : 'a * Random.gen =
    case #randomOpt (RingCtx.finiteFieldCaps ctx) of
      SOME draw => draw rng
    | NONE => (#one (#ring (#field ctx)), rng)

  fun evalPolyMat (fctx : 'a RingCtx.field_ctx) (poly : 'a PolyCtx.poly, m : 'a MatCtx.mat) : 'a MatCtx.mat =
    let
      val r = #ring fctx
      val d = Vector.length m
      val deg = PolyCtx.degree poly
    in
      if deg < 0 then zeroMat r (d, d)
      else
        let
          val idM = idMat r d
          fun horner (i, acc) =
            if i < 0 then acc
            else
              let val ci = Vector.sub (poly, i) in
                horner (i - 1, MatCtx.add r (MatCtx.mul r (acc, m), scaleMat r (ci, idM)))
              end
        in
          horner (deg - 1, scaleMat r (Vector.sub (poly, deg), idM))
        end
    end

  fun extractSubmatrix (m : 'a MatCtx.mat, r0 : int, nr : int, c0 : int, nc : int) : 'a MatCtx.mat =
    Vector.tabulate (nr, fn i =>
      let val row = Vector.sub (m, r0 + i) in
        Vector.tabulate (nc, fn j => Vector.sub (row, c0 + j))
      end)

  fun isBlockLowerTriangular (r : 'a RingCtx.ring_ctx) (m : 'a MatCtx.mat, k : int) : bool =
    let val d = Vector.length m in
      let
        fun chkI i =
          if i >= k then true
          else
            let
              val row = Vector.sub (m, i)
              fun chkJ j =
                if j >= d then true
                else #isZero r (Vector.sub (row, j)) andalso chkJ (j + 1)
            in
              chkJ k andalso chkI (i + 1)
            end
      in
        chkI 0
      end
    end

  fun nonPivotColumns (d : int, pivs : int vector) : int vector =
    let
      val isPiv = Array.array (d, false)
      val () = Vector.app (fn p => Array.update (isPiv, p, true)) pivs
      fun collect (j, acc) =
        if j < 0 then Vector.fromList acc
        else if Array.sub (isPiv, j) then collect (j - 1, acc)
        else collect (j - 1, j :: acc)
    in
      collect (d - 1, [])
    end

  (* ---- Finite field discrete logarithm (Pohlig-Hellman + BSGS) ---- *)

  fun ffOrderElem (ctx : 'a RingCtx.finite_field_ctx) (x : 'a) : IntInf.int =
    let
      val r = #ring (#field ctx)
      val qm1 = IntInf.- (#order ctx, oneI)
      val facs = #factors (FactorInt.factorInt qm1)
      fun strip ((p, e), ord) =
        if e <= 0 then ord
        else
          let
            val pe = powInf (p, e)
            val q = IntInf.quot (ord, pe)
            fun lift (cur, remE, curOrd) =
              if #equal r (cur, #one r) then curOrd
              else if remE <= 0 then curOrd
              else lift (RingCtx.pow r (cur, p), remE - 1, IntInf.* (curOrd, p))
          in
            lift (RingCtx.pow r (x, q), e, q)
          end
    in
      if #isZero r x then
        MathError.raiseError (MathError.Domain, "CompTree.ffOrderElem", "zero has no multiplicative order")
      else
        List.foldl strip qm1 facs
    end

  (* Baby-step giant-step in multiplicative group of finite field for prime order p *)
  fun dlogPrimeOrder (ctx : 'a RingCtx.finite_field_ctx)
      (base : 'a, target : 'a, p : IntInf.int) : IntInf.int option =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val m = IntInf.+ (intInfSqrt p, oneI)
      val cmp = #compare r
      fun buildBaby (j, cur, tbl) =
        if IntInf.>= (j, m) then tbl
        else
          let
            val tbl' =
              case avlFind cmp (tbl, cur) of
                SOME _ => tbl
              | NONE => avlInsert cmp (tbl, cur, j)
          in
            buildBaby (IntInf.+ (j, oneI), #mul r (cur, base), tbl')
          end
      val baby = buildBaby (zeroI, #one r, Leaf)
      val baseNegM = RingCtx.pow r (#inv fctx base, m)
      fun searchGiant (i, cur) =
        if IntInf.> (i, m) then NONE
        else
          case avlFind cmp (baby, cur) of
            SOME j =>
              let val ans = IntInf.mod (IntInf.+ (IntInf.* (i, m), j), p) in
                if #equal r (RingCtx.pow r (base, ans), target) then SOME ans else NONE
              end
          | NONE => searchGiant (IntInf.+ (i, oneI), #mul r (cur, baseNegM))
    in
      searchGiant (zeroI, target)
    end

  (* Exact discrete logarithm base^e = target where base has exact order ord. *)
  fun ffDlog (ctx : 'a RingCtx.finite_field_ctx)
      (base : 'a, target : 'a, ord : IntInf.int) : IntInf.int option =
    let
      val fctx = #field ctx
      val r = #ring fctx
    in
      if ord = oneI then
        if #equal r (target, #one r) then SOME zeroI else NONE
      else if not (#equal r (RingCtx.pow r (target, ord), #one r)) then
        NONE
      else
        let
          val facs = #factors (FactorInt.factorInt ord)
          val baseInv = #inv fctx base
          fun solvePrimePower (p : IntInf.int, e : int) : (IntInf.int * IntInf.int) option =
            let
              val pe = powInf (p, e)
              val cof = IntInf.quot (ord, pe)
              val g0 = RingCtx.pow r (base, IntInf.quot (ord, p))
              fun digits (k, xAcc, curPowP) =
                if k >= e then SOME (xAcc, pe)
                else
                  let
                    val adj = #mul r (target, RingCtx.pow r (baseInv, xAcc))
                    val exp = IntInf.quot (ord, IntInf.* (curPowP, p))
                    val h = RingCtx.pow r (adj, exp)
                  in
                    case dlogPrimeOrder ctx (g0, h, p) of
                      NONE => NONE
                    | SOME dk => digits (k + 1, IntInf.+ (xAcc, IntInf.* (dk, curPowP)), IntInf.* (curPowP, p))
                  end
            in
              digits (0, zeroI, oneI)
            end
          fun crt ([], a, m) = SOME (IntInf.mod (a, m))
            | crt ((ai, mi) :: rest, a, m) =
                let
                  val {u, ...} = FactorInt.gcdExt (m, mi)
                  val diff = IntInf.mod (IntInf.- (ai, a), mi)
                  val k = IntInf.mod (IntInf.* (diff, u), mi)
                  val m' = IntInf.* (m, mi)
                  val a' = IntInf.mod (IntInf.+ (a, IntInf.* (m, k)), m')
                in
                  crt (rest, a', m')
                end
          fun collect ([], acc) = crt (List.rev acc, zeroI, oneI)
            | collect (pe :: rest, acc) =
                case solvePrimePower pe of
                  NONE => NONE
                | SOME pair => collect (rest, pair :: acc)
        in
          collect (facs, [])
        end
    end

  (* ---- SLP-tracked BSGS for exact constructive membership in permutation groups ---- *)

  type slp_bsgs_level = {
    basePt : int,
    strong : (Perm.t * slp) list,
    orb : (int, Perm.t * slp) avl,
    orbSize : int
  }

  type slp_bsgs = {
    degree : int,
    rank : int,
    permGroup : perm_group,
    levels : slp_bsgs_level vector
  }

  fun slpMul (a : slp, b : slp) : slp = SlpGroup.compress (SlpGroup.mul (a, b))
  fun slpInv (a : slp) : slp = SlpGroup.compress (SlpGroup.inv a)

  fun buildLevelOrbit (deg : int, rank : int, bPt : int, strong : (Perm.t * slp) list)
      : (int, Perm.t * slp) avl * int =
    let
      val idP = Perm.identity deg
      val idS = SlpGroup.identity (SlpGroup.makeGroup rank)
      val initOrb = avlInsert Int.compare (Leaf, bPt, (idP, idS))
      fun bfs (front, back, orb, cnt) =
        case (front, back) of
          ([], []) => (orb, cnt)
        | ([], _) => bfs (List.rev back, [], orb, cnt)
        | ((pt, u, uSlp) :: rest, _) =>
            let
              fun step ([], bk, o1, c1) = bfs (rest, bk, o1, c1)
                | step ((s, sSlp) :: ss, bk, o1, c1) =
                    let val img = Perm.apply (s, pt) in
                      case avlFind Int.compare (o1, img) of
                        SOME _ => step (ss, bk, o1, c1)
                      | NONE =>
                          let
                            val u' = Perm.compose (u, s)
                            val s' = slpMul (uSlp, sSlp)
                          in
                            step (ss, (img, u', s') :: bk, avlInsert Int.compare (o1, img, (u', s')), c1 + 1)
                          end
                    end
            in
              step (strong, back, orb, cnt)
            end
    in
      bfs ([(bPt, idP, idS)], [], initOrb, 1)
    end

  fun buildSlpBsgs (bdg : budget, deg : int, origRank : int,
                    genPerms : Perm.t vector, genSlps : slp vector) : slp_bsgs =
    let
      val ng = Vector.length genPerms
      val permList = List.tabulate (ng, fn i => Vector.sub (genPerms, i))
      val pg = PermGroup.fromGens bdg (deg, permList)
      val targetOrd = PermGroup.order pg
    in
      if targetOrd = oneI then
        {degree = deg, rank = origRank, permGroup = pg, levels = Vector.fromList []}
      else
        let
          val baseList = PermGroup.base pg
          val baseArr = Array.fromList baseList
          val k = Array.length baseArr
          val strongArr : (Perm.t * slp) list array = Array.array (k, [])
          val orbArr : ((int, Perm.t * slp) avl * int) array =
            Array.tabulate (k, fn i => buildLevelOrbit (deg, origRank, Array.sub (baseArr, i), []))

          fun rebuildLevel i =
            Array.update (orbArr, i,
              buildLevelOrbit (deg, origRank, Array.sub (baseArr, i), Array.sub (strongArr, i)))

          fun chainOrder () =
            let
              fun go (i, acc) =
                if i >= k then acc
                else go (i + 1, IntInf.* (acc, IntInf.fromInt (#2 (Array.sub (orbArr, i)))))
            in
              go (0, oneI)
            end

          fun addStrongUpTo (topLev : int, p : Perm.t, s : slp) : unit =
            let
              fun ins i =
                if i < 0 then ()
                else
                  (Array.update (strongArr, i, (p, s) :: Array.sub (strongArr, i));
                   rebuildLevel i;
                   ins (i - 1))
            in
              ins topLev
            end

          fun firstMovedLevel (p : Perm.t, startLev : int) : int option =
            let
              fun go i =
                if i >= k then NONE
                else if Perm.apply (p, Array.sub (baseArr, i)) <> Array.sub (baseArr, i) then SOME i
                else go (i + 1)
            in
              go startLev
            end

          (* Sift (p, s) from level startLev; returns SOME (lev, remP, remS) if nontrivial remainder. *)
          fun siftFrom (startLev : int, p : Perm.t, s : slp) : (int * Perm.t * slp) option =
            let
              fun go (i, curP, curS) =
                if Perm.isIdentity curP then NONE
                else if i >= k then SOME (k, curP, curS)
                else
                  let
                    val pt = Perm.apply (curP, Array.sub (baseArr, i))
                    val (orb, _) = Array.sub (orbArr, i)
                  in
                    case avlFind Int.compare (orb, pt) of
                      NONE => SOME (i, curP, curS)
                    | SOME (u, uSlp) =>
                        go (i + 1, Perm.compose (curP, Perm.inv u), slpMul (curS, slpInv uSlp))
                  end
            in
              go (startLev, p, s)
            end

          (* Seed with all initial generators *)
          fun seedGen i =
            if i >= ng then ()
            else
              let
                val gp = Vector.sub (genPerms, i)
                val gs = Vector.sub (genSlps, i)
              in
                (case firstMovedLevel (gp, 0) of
                   NONE => ()
                 | SOME lev => addStrongUpTo (lev, gp, gs));
                seedGen (i + 1)
              end
          val () = seedGen 0

          (* Bottom-up Schreier-Sims closure until chainOrder = targetOrd *)
          fun closeLoop () =
            if chainOrder () = targetOrd then ()
            else
              let
                fun scanLevel i =
                  if i < 0 then false
                  else if chainOrder () = targetOrd then false
                  else
                    let
                      val (orb, _) = Array.sub (orbArr, i)
                      val orbList = avlToList orb
                      val gensI = Array.sub (strongArr, i)
                      fun tryPairs [] = scanLevel (i - 1)
                        | tryPairs ((pt, (u, uSlp)) :: restOrb) =
                            let
                              fun tryGens [] = tryPairs restOrb
                                | tryGens ((g, gSlp) :: restG) =
                                    let
                                      val img = Perm.apply (g, pt)
                                      val (v, vSlp) =
                                        case avlFind Int.compare (orb, img) of
                                          SOME pair => pair
                                        | NONE => (Perm.identity deg, SlpGroup.identity (SlpGroup.makeGroup origRank))
                                      val sch = Perm.compose (Perm.compose (u, g), Perm.inv v)
                                    in
                                      if Perm.isIdentity sch then tryGens restG
                                      else
                                        let val schSlp = slpMul (slpMul (uSlp, gSlp), slpInv vSlp) in
                                          case siftFrom (i + 1, sch, schSlp) of
                                            NONE => tryGens restG
                                          | SOME (dropLev, remP, remS) =>
                                              if dropLev < k then
                                                let
                                                  fun insUpTo j =
                                                    if j < i + 1 then ()
                                                    else
                                                      (Array.update (strongArr, j, (remP, remS) :: Array.sub (strongArr, j));
                                                       rebuildLevel j;
                                                       insUpTo (j - 1))
                                                in
                                                  insUpTo dropLev;
                                                  true
                                                end
                                              else tryGens restG
                                        end
                                    end
                            in
                              tryGens gensI
                            end
                    in
                      tryPairs orbList
                    end
              in
                if scanLevel (k - 1) then closeLoop () else ()
              end
          val () = closeLoop ()
          val levels =
            Vector.tabulate (k, fn i =>
              let val (orb, sz) = Array.sub (orbArr, i) in
                {basePt = Array.sub (baseArr, i),
                 strong = Array.sub (strongArr, i),
                 orb = orb,
                 orbSize = sz}
              end)
        in
          {degree = deg, rank = origRank, permGroup = pg, levels = levels}
        end
    end

  fun slpBsgsToSlp (sb : slp_bsgs, p : Perm.t) : slp option =
    let
      val deg = #degree sb
      val k = Vector.length (#levels sb)
      val idS = SlpGroup.identity (SlpGroup.makeGroup (#rank sb))
    in
      if Perm.degree p <> deg then NONE
      else
        let
          fun go (i, curP, factorsRev) =
            if i >= k then
              if Perm.isIdentity curP then
                let
                  val combined =
                    List.foldl (fn (uSlp, acc) => SlpGroup.mul (acc, uSlp)) idS factorsRev
                in
                  SOME (SlpGroup.compress combined)
                end
              else NONE
            else
              let
                val lev = Vector.sub (#levels sb, i)
                val pt = Perm.apply (curP, #basePt lev)
              in
                case avlFind Int.compare (#orb lev, pt) of
                  NONE => NONE
                | SOME (u, uSlp) =>
                    go (i + 1, Perm.compose (curP, Perm.inv u), uSlp :: factorsRev)
              end
        in
          go (0, p, [])
        end
    end

  (* Complete set of sifted Schreier relator SLPs forming a defining presentation of `sb`. *)
  fun slpBsgsRelators (sb : slp_bsgs) : slp list =
    let
      val k = Vector.length (#levels sb)
      val deg = #degree sb
      val idS = SlpGroup.identity (SlpGroup.makeGroup (#rank sb))
      fun collectLevel (i, acc) =
        if i >= k then acc
        else
          let
            val lev = Vector.sub (#levels sb, i)
            val orbList = avlToList (#orb lev)
            fun addPair ((pt, (u, uSlp)), acc1) =
              List.foldl
                (fn ((g, gSlp), acc2) =>
                  let
                    val img = Perm.apply (g, pt)
                    val (v, vSlp) =
                      case avlFind Int.compare (#orb lev, img) of
                        SOME pair => pair
                      | NONE => (Perm.identity deg, idS)
                    val sch = Perm.compose (Perm.compose (u, g), Perm.inv v)
                    val schSlp = slpMul (slpMul (uSlp, gSlp), slpInv vSlp)
                  in
                    case slpBsgsToSlp (sb, sch) of
                      SOME siftedSlp =>
                        let val rel = slpMul (schSlp, slpInv siftedSlp) in
                          rel :: acc2
                        end
                    | NONE => acc2
                  end)
                acc1
                (#strong lev)
          in
            collectLevel (i + 1, List.foldl addPair acc orbList)
          end
    in
      collectLevel (0, [])
    end

  (* ---- Exact classical group orders and spinor / Dickson homomorphisms ---- *)

  fun classicalGroupOrder (kind : classical_kind, d : int, q : IntInf.int) : IntInf.int =
    let
      fun prodEven m =
        let
          fun go (i, acc) =
            if i > m then acc
            else go (i + 1, IntInf.* (acc, IntInf.- (powInf (q, 2 * i), oneI)))
        in
          go (1, oneI)
        end
      val isChar2 = (IntInf.rem (q, twoI) = zeroI)
    in
      case kind of
        ClassicSL =>
          let
            val exp = (d * (d - 1)) div 2
            fun go (i, acc) =
              if i > d then acc
              else go (i + 1, IntInf.* (acc, IntInf.- (powInf (q, i), oneI)))
          in
            go (2, powInf (q, exp))
          end
      | ClassicSp =>
          let val m = d div 2 in
            IntInf.* (powInf (q, m * m), prodEven m)
          end
      | ClassicSU =>
          (* Here q is the base field order of SU(d, q), defined over F_{q^2}! *)
          let
            val exp = (d * (d - 1)) div 2
            fun go (i, acc) =
              if i > d then acc
              else
                let
                  val term =
                    if i mod 2 = 0 then IntInf.- (powInf (q, i), oneI)
                    else IntInf.+ (powInf (q, i), oneI)
                in
                  go (i + 1, IntInf.* (acc, term))
                end
          in
            go (2, powInf (q, exp))
          end
      | ClassicOmegaZero =>
          if d = 1 then oneI
          else
            let
              val m = d div 2
              val spOrd = IntInf.* (powInf (q, m * m), prodEven m)
            in
              if isChar2 then spOrd else IntInf.quot (spOrd, twoI)
            end
      | ClassicOmegaPlus =>
          let
            val m = d div 2
            val goOrd =
              IntInf.* (twoI,
                IntInf.* (powInf (q, m * (m - 1)),
                  IntInf.* (IntInf.- (powInf (q, m), oneI), prodEven (m - 1))))
          in
            if isChar2 then IntInf.quot (goOrd, twoI)
            else IntInf.quot (goOrd, IntInf.fromInt 4)
          end
      | ClassicOmegaMinus =>
          let
            val m = d div 2
            val goOrd =
              IntInf.* (twoI,
                IntInf.* (powInf (q, m * (m - 1)),
                  IntInf.* (IntInf.+ (powInf (q, m), oneI), prodEven (m - 1))))
          in
            if isChar2 then IntInf.quot (goOrd, twoI)
            else IntInf.quot (goOrd, IntInf.fromInt 4)
          end
    end

  fun classicalName (kind : classical_kind, d : int, fieldOrd : IntInf.int) : string =
    let val qStr = IntInf.toString fieldOrd in
      case kind of
        ClassicSL => "SL(" ^ Int.toString d ^ ", " ^ qStr ^ ")"
      | ClassicSp => "Sp(" ^ Int.toString d ^ ", " ^ qStr ^ ")"
      | ClassicSU => "SU(" ^ Int.toString d ^ ", " ^ qStr ^ ")"
      | ClassicOmegaPlus => "Omega+(" ^ Int.toString d ^ ", " ^ qStr ^ ")"
      | ClassicOmegaMinus => "Omega-(" ^ Int.toString d ^ ", " ^ qStr ^ ")"
      | ClassicOmegaZero => "Omega(" ^ Int.toString d ^ ", " ^ qStr ^ ")"
    end

  fun isSquareFinite (ctx : 'a RingCtx.finite_field_ctx) (x : 'a) : bool =
    let val r = #ring (#field ctx) in
      if #isZero r x then true
      else if #prime ctx = twoI then true
      else
        let val e = IntInf.quot (IntInf.- (#order ctx, oneI), twoI) in
          #equal r (RingCtx.pow r (x, e), #one r)
        end
    end

  (* Exact spinor norm in odd characteristic via Cartan-Dieudonne reflection factorization:
     returns true iff g in SO(V, form) has square spinor norm (i.e. lies in Omega). *)
  fun hasSquareSpinorNorm (ctx : 'a RingCtx.finite_field_ctx)
      (form : 'a MatCtx.mat, g0 : 'a MatCtx.mat) : bool =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val d = Vector.length form
      val twoF = #fromInt r twoI
      val inv2 = #inv fctx twoF
      fun evalB (u, v) =
        let
          val uF = MatGroup.actRow r (u, form)
          fun dot (i, acc) =
            if i >= d then acc
            else dot (i + 1, #add r (acc, #mul r (Vector.sub (uF, i), Vector.sub (v, i))))
        in
          dot (0, #zero r)
        end
      fun evalQ v = #mul r (inv2, evalB (v, v))
      fun vecAdd (u, v) = Vector.tabulate (d, fn i => #add r (Vector.sub (u, i), Vector.sub (v, i)))
      fun vecSub (u, v) = Vector.tabulate (d, fn i => #sub r (Vector.sub (u, i), Vector.sub (v, i)))
      fun vecScale (c, v) = Vector.map (fn x => #mul r (c, x)) v
      fun reflectionMat (w : 'a vector, qw : 'a) : 'a MatCtx.mat =
        (* r_w(x) = x - (B(x, w) / Q(w)) * w = x - (2 * B(x, w) / B(w, w)) * w *)
        let
          val invQ = #inv fctx qw
          val fw = MatGroup.actRow r (w, form) (* symmetric form: B(e_i, w) = (w * form)_i *)
        in
          Vector.tabulate (d, fn i =>
            let val coeff = #mul r (Vector.sub (fw, i), invQ) in
              Vector.tabulate (d, fn j =>
                let
                  val base = if i = j then #one r else #zero r
                  val subTerm = #mul r (coeff, Vector.sub (w, j))
                in
                  #sub r (base, subTerm)
                end)
            end)
        end
      (* Build an orthogonal basis of (V, form) *)
      val ps = PolarSpace.orthogonalSymFinite (ctx, form)
      val vs = VecSpace.innerProductSpace (fctx, form)
      val orthB =
        case VecSpace.orthogonalBasis vs of
          SOME b => b
        | NONE => Vector.tabulate (d, fn i => unitVec r (d, i))
      val _ = ps
      fun factorSteps (i : int, g : 'a MatCtx.mat, normProd : 'a) : 'a =
        if i >= d orelse isIdMat r g then normProd
        else
          let
            val v = Vector.sub (orthB, i)
            val gv = MatGroup.actRow r (v, g)
          in
            if vecEqual r (v, gv) then factorSteps (i + 1, g, normProd)
            else
              let
                val diff = vecSub (v, gv)
                val qDiff = evalQ diff
              in
                if not (#isZero r qDiff) then
                  let
                    val rMat = reflectionMat (diff, qDiff)
                    val g' = MatCtx.mul r (g, rMat)
                  in
                    factorSteps (i + 1, g', #mul r (normProd, qDiff))
                  end
                else
                  let
                    val sumV = vecAdd (v, gv)
                    val qSum = evalQ sumV
                    val qv = evalQ v
                    val r1 = reflectionMat (sumV, qSum)
                    val r2 = reflectionMat (v, qv)
                    val g' = MatCtx.mul r (MatCtx.mul r (g, r1), r2)
                  in
                    factorSteps (i + 1, g', #mul r (normProd, #mul r (qSum, qv)))
                  end
              end
          end
      val spNorm = factorSteps (0, g0, #one r)
    in
      isSquareFinite ctx spNorm
    end

  (* Dickson invariant in char 2 for even-dimensional orthogonal groups: 0 iff in Omega. *)
  fun dicksonInvariantChar2 (fctx : 'a RingCtx.field_ctx) (g : 'a MatCtx.mat) : int =
    let
      val r = #ring fctx
      val d = Vector.length g
    in
      MatCtx.rank fctx (MatCtx.subMat r (g, idMat r d)) mod 2
    end

  (* ---- Individual Aschbacher C1-C8 geometric recognizers ---- *)

  fun findC1Reduction (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, deg : int, gens : 'a MatCtx.mat list)
      : 'a MatCtx.mat option * Random.gen =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val () = validateInvertibleGens ("CompTree.findC1Reduction", fctx, deg, gens)
    in
      if deg <= 1 then (NONE, rng)
      else
        let
          val act : 'a SpinBasis.module_action = {dim = deg, gens = gens}
          val ({value, ...}, rng') = SpinBasis.nortonTest bdg ctx MathError.LasVegas (rng, act)
        in
          case value of
            SpinBasis.Irreducible => (NONE, rng')
          | SpinBasis.ProperSubmodule sub =>
              let
                val k = #dim sub
                val subBasis = #basis sub
                val nonPivs = nonPivotColumns (deg, #pivots sub)
                val bMat =
                  Vector.tabulate (deg, fn i =>
                    if i < k then Vector.sub (subBasis, i)
                    else unitVec r (deg, Vector.sub (nonPivs, i - k)))
              in
                (SOME bMat, rng')
              end
        end
    end

  fun findC2Blocks (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, deg : int, gens : 'a MatCtx.mat list)
      : 'a MatCtx.mat list option * Random.gen =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val () = validateInvertibleGens ("CompTree.findC2Blocks", fctx, deg, gens)
    in
      if deg <= 1 orelse List.null gens then (NONE, rng)
      else
        let
          val gensAndInvs =
            List.foldr (fn (g, acc) => g :: invMatOrFail fctx ("CompTree.findC2Blocks", g) :: acc) [] gens
          fun canonicalRref (rows : 'a MatCtx.mat) : 'a MatCtx.mat =
            MatCtx.image fctx rows
          val cmpSub = matCompare r

          (* Given a candidate subspace W of dimension b dividing deg (1 <= b < deg),
             spin W as a subspace under <gens> and verify it forms a direct-sum block system. *)
          fun testBlockSeed (wRaw : 'a MatCtx.mat) : 'a MatCtx.mat list option =
            let
              val w0 = canonicalRref wRaw
              val b = Vector.length w0
            in
              if b <= 0 orelse b >= deg orelse deg mod b <> 0 then NONE
              else
                let
                  val maxBlocks = deg div b
                  fun bfs (front, back, seen, accRev, cnt) =
                    case (front, back) of
                      ([], []) => SOME (List.rev accRev)
                    | ([], _) => bfs (List.rev back, [], seen, accRev, cnt)
                    | (cur :: rest, _) =>
                        let
                          fun step ([], bk, s, ar, c) = bfs (rest, bk, s, ar, c)
                            | step (g :: gs, bk, s, ar, c) =
                                let val img = canonicalRref (MatCtx.mul r (cur, g)) in
                                  case avlFind cmpSub (s, img) of
                                    SOME _ => step (gs, bk, s, ar, c)
                                  | NONE =>
                                      if c >= maxBlocks then NONE
                                      else step (gs, img :: bk, avlInsert cmpSub (s, img, ()), img :: ar, c + 1)
                                end
                        in
                          step (gensAndInvs, back, seen, accRev, cnt)
                        end
                in
                  case bfs ([w0], [], avlInsert cmpSub (Leaf, w0, ()), [w0], 1) of
                    NONE => NONE
                  | SOME blocks =>
                      if List.length blocks <> maxBlocks then NONE
                      else
                        let
                          val stacked =
                            Vector.fromList
                              (List.concat (List.map (fn blk =>
                                List.tabulate (Vector.length blk, fn i => Vector.sub (blk, i))) blocks))
                        in
                          if MatCtx.rank fctx stacked = deg then SOME blocks
                          else NONE
                        end
                end
            end

          (* Candidate 1: standard coordinate blocks for every proper divisor b | deg *)
          fun divisors (b, acc) =
            if b >= deg then List.rev acc
            else if deg mod b = 0 then divisors (b + 1, b :: acc)
            else divisors (b + 1, acc)
          val divs = divisors (1, [])
          fun tryStdBlocks [] = NONE
            | tryStdBlocks (b :: bs) =
                let val seed = Vector.tabulate (b, fn i => unitVec r (deg, i)) in
                  case testBlockSeed seed of
                    SOME blks => SOME blks
                  | NONE => tryStdBlocks bs
                end

          (* Candidate 2: eigenspaces / irreducible factor kernels of elements in <gens> *)
          fun tryElemKernels (m : 'a MatCtx.mat) : 'a MatCtx.mat list option =
            let
              val cp = MatCtx.charPoly fctx m
              val (_, facs) = PolyCtx.factorFiniteField ctx cp
              fun tryFacs [] = NONE
                | tryFacs ((p, _) :: rest) =
                    let
                      val kerRows = MatCtx.ker fctx (evalPolyMat fctx (p, m))
                      val kDim = Vector.length kerRows
                    in
                      if kDim > 0 andalso kDim < deg then
                        (case testBlockSeed kerRows of
                           SOME blks => SOME blks
                         | NONE =>
                             (* Also try 1D lines inside kerRows if kDim > 1 *)
                             let
                               fun tryRows i =
                                 if i >= kDim then NONE
                                 else
                                   case testBlockSeed (Vector.fromList [Vector.sub (kerRows, i)]) of
                                     SOME blks => SOME blks
                                   | NONE => tryRows (i + 1)
                             in
                               case tryRows 0 of
                                 SOME blks => SOME blks
                               | NONE => tryFacs rest
                             end)
                      else tryFacs rest
                    end
            in
              tryFacs facs
            end

          fun tryListElems [] = NONE
            | tryListElems (m :: ms) =
                case tryElemKernels m of
                  SOME blks => SOME blks
                | NONE => tryListElems ms

          (* Candidate 3: Clifford normal-subgroup reduction from commutators & random products *)
          val gCtx = matGroupCtx (fctx, deg)
          val comms =
            let
              fun pairs [] = []
                | pairs (x :: xs) =
                    List.map (fn y => GroupOps.commutator gCtx (x, y)) xs @ pairs xs
            in
              List.filter (fn m => not (isIdMat r m)) (pairs gens)
            end
        in
          case tryStdBlocks divs of
            SOME blks => (SOME blks, rng)
          | NONE =>
              (case tryListElems (gens @ comms) of
                 SOME blks => (SOME blks, rng)
               | NONE =>
                   (* Sample a small number of random elements via Product Replacement and test their eigenspaces
                      and derived/normal-closure submodules *)
                   let
                     val bbg = BlackBoxGroup.make (gCtx, gens)
                     val opts : BlackBoxGroup.pr_opts = {slots = Int.max (6, List.length gens + 2), scrambleSteps = 16, trackSlp = false}
                     val (proc0, rng1) = BlackBoxGroup.initRandomProcess opts (bbg, rng)
                     fun sampleLoop (0, _, g) = (NONE, g)
                       | sampleLoop (k, pr, g) =
                           let val (x, pr', g') = BlackBoxGroup.random (pr, g) in
                             case tryElemKernels x of
                               SOME blks => (SOME blks, g')
                             | NONE =>
                                 let
                                   (* Also try prime-power roots x^(ord/r) and [x, g0] *)
                                   val c = GroupOps.commutator gCtx (x, List.hd gens)
                                 in
                                   case tryElemKernels c of
                                     SOME blks => (SOME blks, g')
                                   | NONE => sampleLoop (k - 1, pr', g')
                                 end
                           end
                     val (res1, rng2) = sampleLoop (12, proc0, rng1)
                   in
                     case res1 of
                       SOME blks => (SOME blks, rng2)
                     | NONE =>
                         (* Clifford test on derived subgroup [G, G] *)
                         if List.null comms then (NONE, rng2)
                         else
                           let
                             val (ncGens, rng3) = BlackBoxGroup.normalClosureSample bdg (bbg, comms, 8, rng2)
                             val actN : 'a SpinBasis.module_action = {dim = deg, gens = ncGens}
                             val ({value = splitN, ...}, rng4) = SpinBasis.nortonTest bdg ctx MathError.LasVegas (rng3, actN)
                           in
                             case splitN of
                               SpinBasis.Irreducible => (NONE, rng4)
                             | SpinBasis.ProperSubmodule subN =>
                                 (case testBlockSeed (#basis subN) of
                                    SOME blks => (SOME blks, rng4)
                                  | NONE => (NONE, rng4))
                           end
                   end)
        end
    end

  (* Check whether mat M lies in the F_q-algebra span {I, F, F^2, ..., F^(e-1)} and return its
     unique coordinate polynomial c_0 + c_1*t + ... + c_{e-1}*t^{e-1}. *)
  fun expressInFieldAlg (fctx : 'a RingCtx.field_ctx)
      (deg : int, e : int, fPowers : 'a MatCtx.mat vector, m : 'a MatCtx.mat) : 'a vector option =
    let
      val flatLen = deg * deg
      fun flatten mat =
        Vector.tabulate (flatLen, fn idx =>
          Vector.sub (Vector.sub (mat, idx div deg), idx mod deg))
      val basisMat = Vector.tabulate (e, fn k => flatten (Vector.sub (fPowers, k)))
      val targetMat = Vector.fromList [flatten m]
    in
      case MatCtx.inverseImage fctx (basisMat, targetMat) of
        NONE => NONE
      | SOME solMat => SOME (Vector.sub (solMat, 0))
    end

  fun findC3Semilinear (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, deg : int, gens : 'a MatCtx.mat list)
      : {extDegree : int, fieldGen : 'a MatCtx.mat} option * Random.gen =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val () = validateInvertibleGens ("CompTree.findC3Semilinear", fctx, deg, gens)
    in
      if deg <= 1 orelse List.null gens then (NONE, rng)
      else
        let
          val act : 'a SpinBasis.module_action = {dim = deg, gens = gens}
          val ({isAbsIrred, fieldDeg, endoGenOpt}, rng1) =
            SpinBasis.isAbsolutelyIrreducible bdg ctx (rng, act)
        in
          if not isAbsIrred andalso fieldDeg > 1 then
            (case endoGenOpt of
               SOME fGen => (SOME {extDegree = fieldDeg, fieldGen = fGen}, rng1)
             | NONE => (NONE, rng1))
          else
            (* Check whether a proper normal subgroup N (e.g. [G, G] or index-r kernel)
               is irreducible over F_q but NOT absolutely irreducible, with its centralizing
               field normalized by all generators of G! *)
            let
              val gCtx = matGroupCtx (fctx, deg)
              val bbg = BlackBoxGroup.make (gCtx, gens)
              val comms =
                let
                  fun pairs [] = []
                    | pairs (x :: xs) =
                        List.map (fn y => GroupOps.commutator gCtx (x, y)) xs @ pairs xs
                in
                  List.filter (fn m => not (isIdMat r m)) (pairs gens)
                end
              fun testNormalSubgroup (subGens : 'a MatCtx.mat list, g : Random.gen)
                  : {extDegree : int, fieldGen : 'a MatCtx.mat} option * Random.gen =
                if List.null subGens then (NONE, g)
                else
                  let
                    val actN : 'a SpinBasis.module_action = {dim = deg, gens = subGens}
                    val ({isAbsIrred = absN, fieldDeg = eN, endoGenOpt = fOpt}, g1) =
                      SpinBasis.isAbsolutelyIrreducible bdg ctx (g, actN)
                  in
                    if not absN andalso eN > 1 andalso deg mod eN = 0 then
                      (case fOpt of
                         NONE => (NONE, g1)
                       | SOME fGen =>
                           let
                             val idM = idMat r deg
                             val fPows =
                               let
                                 fun build (k, cur, acc) =
                                   if k >= eN then Vector.fromList (List.rev acc)
                                   else build (k + 1, MatCtx.mul r (cur, fGen), cur :: acc)
                               in
                                 build (0, idM, [])
                               end
                             fun normalizesField m =
                               let
                                 val mInv = invMatOrFail fctx ("CompTree.findC3Semilinear", m)
                                 val conjF = MatCtx.mul r (MatCtx.mul r (mInv, fGen), m)
                               in
                                 Option.isSome (expressInFieldAlg fctx (deg, eN, fPows, conjF))
                               end
                           in
                             if List.all normalizesField gens then
                               (SOME {extDegree = eN, fieldGen = fGen}, g1)
                             else (NONE, g1)
                           end)
                    else (NONE, g1)
                  end
              (* Prime divisors of deg that could be Galois extension degrees *)
              val primeDivs = List.map (fn (p, _) => IntInf.toInt p) (#factors (FactorInt.factorInt (IntInf.fromInt deg)))
              val (ncComms, rng2) =
                if List.null comms then ([], rng1)
                else BlackBoxGroup.normalClosureSample bdg (bbg, comms, 8, rng1)
              val (resDer, rng3) = testNormalSubgroup (ncComms, rng2)
            in
              case resDer of
                SOME ans => (SOME ans, rng3)
              | NONE =>
                  (* Also try subgroups generated by r-th powers and commutators for prime r | deg *)
                  let
                    val opts : BlackBoxGroup.pr_opts = {slots = Int.max (6, List.length gens + 2), scrambleSteps = 12, trackSlp = false}
                    val (proc0, rng4) = BlackBoxGroup.initRandomProcess opts (bbg, rng3)
                    fun tryPrimes ([], _, g) = (NONE, g)
                      | tryPrimes (pDiv :: ps, pr, g) =
                          let
                            val pI = IntInf.fromInt pDiv
                            fun gather (0, curPr, gr, acc) = (acc, curPr, gr)
                              | gather (k, curPr, gr, acc) =
                                  let
                                    val (x, curPr', gr') = BlackBoxGroup.random (curPr, gr)
                                    val xp = #pow gCtx (x, pI)
                                  in
                                    gather (k - 1, curPr', gr', if isIdMat r xp then acc else xp :: acc)
                                  end
                            val (pows, pr1, g1) = gather (8, pr, g, ncComms)
                            val genPows = List.map (fn m => #pow gCtx (m, pI)) gens @ pows
                            val (res, g2) = testNormalSubgroup (genPows, g1)
                          in
                            case res of
                              SOME ans => (SOME ans, g2)
                            | NONE => tryPrimes (ps, pr1, g2)
                          end
                  in
                    tryPrimes (primeDivs, proc0, rng4)
                  end
            end
        end
    end

  (* Test if matrix M is a Kronecker product A (x) B with A: a x a, B: b x b (deg = a * b),
     returning SOME (A, B) with B normalized so its first nonzero entry is 1. *)
  fun factorKronecker (fctx : 'a RingCtx.field_ctx) (a : int, b : int, m : 'a MatCtx.mat)
      : ('a MatCtx.mat * 'a MatCtx.mat) option =
    let
      val r = #ring fctx
      (* Find first nonzero entry (pI, pJ) inside any b x b block *)
      fun findPivotBlock (bi, bj) =
        if bi >= a then NONE
        else if bj >= a then findPivotBlock (bi + 1, 0)
        else
          let
            fun scan (i, j) =
              if i >= b then NONE
              else if j >= b then scan (i + 1, 0)
              else
                let val v = Vector.sub (Vector.sub (m, bi * b + i), bj * b + j) in
                  if not (#isZero r v) then SOME (bi, bj, i, j, v)
                  else scan (i, j + 1)
                end
          in
            case scan (0, 0) of
              SOME res => SOME res
            | NONE => findPivotBlock (bi, bj + 1)
          end
    in
      case findPivotBlock (0, 0) of
        NONE => NONE
      | SOME (pBi, pBj, pi, pj, pivVal) =>
          let
            val invPiv = #inv fctx pivVal
            val bMat =
              Vector.tabulate (b, fn i =>
                Vector.tabulate (b, fn j =>
                  #mul r (invPiv, Vector.sub (Vector.sub (m, pBi * b + i), pBj * b + j))))
            val aMat =
              Vector.tabulate (a, fn bi =>
                Vector.tabulate (a, fn bj =>
                  Vector.sub (Vector.sub (m, bi * b + pi), bj * b + pj)))
            fun verify (bi, bj, i, j) =
              if bi >= a then true
              else if bj >= a then verify (bi + 1, 0, 0, 0)
              else if i >= b then verify (bi, bj + 1, 0, 0)
              else if j >= b then verify (bi, bj, i + 1, 0)
              else
                let
                  val lhs = Vector.sub (Vector.sub (m, bi * b + i), bj * b + j)
                  val rhs = #mul r (Vector.sub (Vector.sub (aMat, bi), bj),
                                    Vector.sub (Vector.sub (bMat, i), j))
                in
                  #equal r (lhs, rhs) andalso verify (bi, bj, i, j + 1)
                end
          in
            if verify (0, 0, 0, 0) then SOME (aMat, bMat) else NONE
          end
    end

  fun findC4Tensor (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, deg : int, gens : 'a MatCtx.mat list)
      : {dimA : int, dimB : int, basis : 'a MatCtx.mat} option * Random.gen =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val () = validateInvertibleGens ("CompTree.findC4Tensor", fctx, deg, gens)
      fun factorPairs (a, acc) =
        if a * a > deg then List.rev acc
        else if deg mod a = 0 then factorPairs (a + 1, (a, deg div a) :: acc)
        else factorPairs (a + 1, acc)
      val pairs = factorPairs (2, [])
    in
      if List.null pairs orelse List.null gens then (NONE, rng)
      else
        let
          fun checkBasis (a : int, b : int, pMat : 'a MatCtx.mat) : bool =
            case MatCtx.invOpt fctx pMat of
              NONE => false
            | SOME pInv =>
                List.all
                  (fn g =>
                    let val cg = MatCtx.mul r (MatCtx.mul r (pMat, g), pInv) in
                      Option.isSome (factorKronecker fctx (a, b, cg))
                    end)
                  gens
          val idM = idMat r deg
          fun tryDirect [] = NONE
            | tryDirect ((a, b) :: rest) =
                if List.all (fn g => Option.isSome (factorKronecker fctx (a, b, g))) gens then
                  SOME {dimA = a, dimB = b, basis = idM}
                else if a <> b andalso List.all (fn g => Option.isSome (factorKronecker fctx (b, a, g))) gens then
                  SOME {dimA = b, dimB = a, basis = idM}
                else tryDirect rest
        in
          case tryDirect pairs of
            SOME ans => (SOME ans, rng)
          | NONE =>
              (* Search for a normal subgroup N with homogeneous irreducible composition factors
                 V = W_1 (+) ... (+) W_b (all W_j isomorphic of dim a), then align basis via
                 SpinBasis.areIsomorphic so N acts as I_b (x) A_N and G acts as B_G (x) A_G! *)
              let
                val gCtx = matGroupCtx (fctx, deg)
                val bbg = BlackBoxGroup.make (gCtx, gens)
                fun tryAlignFromNormal (nGens : 'a MatCtx.mat list, g : Random.gen)
                    : {dimA : int, dimB : int, basis : 'a MatCtx.mat} option * Random.gen =
                  if List.null nGens then (NONE, g)
                  else
                    let
                      val actN : 'a SpinBasis.module_action = {dim = deg, gens = nGens}
                      val ({basis = csBasis, factors}, g1) = SpinBasis.compositionSeries bdg ctx (g, actN)
                    in
                      case factors of
                        [] => (NONE, g1)
                      | f0 :: restF =>
                          let val dimF = #dim f0 in
                            if dimF < 2 orelse dimF >= deg orelse deg mod dimF <> 0 then (NONE, g1)
                            else if List.length factors <> deg div dimF then (NONE, g1)
                            else if not (List.all (fn fi => #dim fi = dimF) restF) then (NONE, g1)
                            else
                              (* Check all factors are isomorphic to f0 and build block-aligned basis *)
                              let
                                val mult = deg div dimF
                                fun alignAll ([], accRev, gr) = (SOME (List.rev accRev), gr)
                                  | alignAll (fi :: fs, accRev, gr) =
                                      let val (isoOpt, gr') = SpinBasis.areIsomorphic bdg ctx (gr, fi, f0) in
                                        case isoOpt of
                                          NONE => (NONE, gr')
                                        | SOME pIso => alignAll (fs, pIso :: accRev, gr')
                                      end
                                val (isosOpt, g2) = alignAll (restF, [idMat r dimF], g1)
                              in
                                case isosOpt of
                                  NONE => (NONE, g2)
                                | SOME isos =>
                                    let
                                      val diagIso = MatCtx.directSum r isos
                                      val pAligned = MatCtx.mul r (diagIso, csBasis)
                                    in
                                      if checkBasis (mult, dimF, pAligned) then
                                        (SOME {dimA = mult, dimB = dimF, basis = pAligned}, g2)
                                      else
                                        (* Try transpose-shuffle of tensor indices (i, j) <-> (j, i) *)
                                        let
                                          val permShuffle =
                                            Vector.tabulate (deg, fn idx =>
                                              let val i = idx div mult val j = idx mod mult in
                                                Vector.sub (pAligned, j * dimF + i)
                                              end)
                                        in
                                          if checkBasis (dimF, mult, permShuffle) then
                                            (SOME {dimA = dimF, dimB = mult, basis = permShuffle}, g2)
                                          else (NONE, g2)
                                        end
                                    end
                              end
                          end
                    end
                (* Generate candidate normal closures from elements and powers/commutators *)
                val cands =
                  let
                    val comms =
                      List.concat (List.map (fn x => List.map (fn y => GroupOps.commutator gCtx (x, y)) gens) gens)
                    val nonId = List.filter (fn m => not (isIdMat r m)) (gens @ comms)
                  in
                    List.take (nonId, Int.min (6, List.length nonId))
                  end
                fun scan ([], g) = (NONE, g)
                  | scan (x :: xs, g) =
                      let
                        val (nc, g1) = BlackBoxGroup.normalClosureSample bdg (bbg, [x], 6, g)
                        val (res, g2) = tryAlignFromNormal (nc, g1)
                      in
                        case res of
                          SOME ans => (SOME ans, g2)
                        | NONE => scan (xs, g2)
                      end
              in
                scan (cands, rng)
              end
        end
    end

  fun findC5Subfield (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, deg : int, gens : 'a MatCtx.mat list)
      : {subDegree : int, conjMat : 'a MatCtx.mat} option * Random.gen =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val e = #degree ctx
      val p = #prime ctx
      val q = #order ctx
      val () = validateInvertibleGens ("CompTree.findC5Subfield", fctx, deg, gens)
    in
      if e <= 1 orelse deg <= 1 orelse List.null gens then (NONE, rng)
      else
        let
          fun properDivs (s, acc) =
            if s >= e then List.rev acc
            else if e mod s = 0 then properDivs (s + 1, s :: acc)
            else properDivs (s + 1, acc)
          val divs = properDivs (1, [])
          val idM = idMat r deg

          fun isScalarOverSubfield (s : int) (m : 'a MatCtx.mat) : bool =
            let
              fun sigma x = #frobenius ctx (x, s)
              fun findFirstNz (i, j) =
                if i >= deg then NONE
                else if j >= deg then findFirstNz (i + 1, 0)
                else
                  let val v = Vector.sub (Vector.sub (m, i), j) in
                    if not (#isZero r v) then SOME v else findFirstNz (i, j + 1)
                  end
            in
              case findFirstNz (0, 0) of
                NONE => true
              | SOME v0 =>
                  let val invV0 = #inv fctx v0 in
                    Vector.all
                      (fn row =>
                        Vector.all
                          (fn x =>
                            let val y = #mul r (invV0, x) in
                              #equal r (sigma y, y)
                            end)
                          row)
                      m
                  end
            end

          (* Scale matrix m by a scalar alpha so its trace (or first nonzero charPoly coeff) lies in F_{p^s} *)
          fun normalizeForSubfield (s : int) (m : 'a MatCtx.mat) : 'a MatCtx.mat =
            let
              val tr =
                let
                  fun go (i, acc) =
                    if i >= deg then acc
                    else go (i + 1, #add r (acc, Vector.sub (Vector.sub (m, i), i)))
                in
                  go (0, #zero r)
                end
            in
              if not (#isZero r tr) then scaleMat r (#inv fctx tr, m)
              else
                (* Fall back to charPoly nonzero coefficient or matrix entry normalization *)
                let
                  val cp = MatCtx.charPoly fctx m
                  val degP = PolyCtx.degree cp
                  fun findCoeff k =
                    if k < 0 then NONE
                    else
                      let val ck = Vector.sub (cp, k) in
                        if not (#isZero r ck) then SOME (degP - k, ck) else findCoeff (k - 1)
                      end
                in
                  case findCoeff (degP - 1) of
                    SOME (1, c) => scaleMat r (#inv fctx c, m)
                  | _ => m
                end
            end

          (* Solve norm equation beta^((q-1)/(p^s - 1)) = target in F_q^* *)
          fun solveNormSubfield (s : int, target : 'a) : 'a option =
            let
              val qSub = powInf (p, s)
              val subOrd = IntInf.- (qSub, oneI)
              val normExp = IntInf.quot (IntInf.- (q, oneI), subOrd)
              val w = #primRoot ctx
              val wSub = RingCtx.pow r (w, normExp)
            in
              case ffDlog ctx (wSub, target, subOrd) of
                NONE => NONE
              | SOME k => SOME (RingCtx.pow r (w, k))
            end

          fun testSubDegree (s : int, g : Random.gen) : {subDegree : int, conjMat : 'a MatCtx.mat} option * Random.gen =
            if List.all (isScalarOverSubfield s) gens then
              (SOME {subDegree = s, conjMat = idM}, g)
            else
              let
                fun sigma x = #frobenius ctx (x, s)
                val normGens = List.map (normalizeForSubfield s) gens
                val sigGens = List.map (mapMat sigma) normGens
                val actSig : 'a SpinBasis.module_action = {dim = deg, gens = sigGens}
                val actNorm : 'a SpinBasis.module_action = {dim = deg, gens = normGens}
                val (mOpt, g1) = SpinBasis.areIsomorphic bdg ctx (g, actSig, actNorm)
              in
                case mOpt of
                  NONE => (NONE, g1)
                | SOME m0 =>
                    (* Hilbert 90: compute N(m0) = m0 * sigma(m0) * ... * sigma^(r-1)(m0) = c * I *)
                    let
                      val ratio = e div s
                      fun computeNorm (k, curM, prod) =
                        if k >= ratio then prod
                        else computeNorm (k + 1, mapMat sigma curM, MatCtx.mul r (prod, curM))
                      val nMat = computeNorm (0, m0, idM)
                      val c0 = Vector.sub (Vector.sub (nMat, 0), 0)
                      val isScal = matEqual r (nMat, scaleMat r (c0, idM))
                    in
                      if not isScal orelse #isZero r c0 then (NONE, g1)
                      else
                        case solveNormSubfield (s, #inv fctx c0) of
                          NONE => (NONE, g1)
                        | SOME beta =>
                            let
                              val m = scaleMat r (beta, m0)
                              (* Build A_0 = I, A_{j+1} = M * sigma(A_j) for j = 0 .. ratio - 1 *)
                              val aMats =
                                let
                                  fun build (j, curA, acc) =
                                    if j >= ratio then Vector.fromList (List.rev acc)
                                    else build (j + 1, MatCtx.mul r (m, mapMat sigma curA), curA :: acc)
                                in
                                  build (0, idM, [])
                                end
                              fun randomMat gr =
                                let
                                  fun mkRow (0, gr0, acc) = (Vector.fromList (List.rev acc), gr0)
                                    | mkRow (j, gr0, acc) =
                                        let val (x, gr1) = randomFieldElem ctx gr0 in
                                          mkRow (j - 1, gr1, x :: acc)
                                        end
                                  fun mkRows (0, gr0, acc) = (Vector.fromList (List.rev acc), gr0)
                                    | mkRows (i, gr0, acc) =
                                        let val (row, gr1) = mkRow (deg, gr0, []) in
                                          mkRows (i - 1, gr1, row :: acc)
                                        end
                                in
                                  mkRows (deg, gr, [])
                                end
                              fun hilbertSum (xMat : 'a MatCtx.mat) : 'a MatCtx.mat =
                                let
                                  fun loop (j, curX, acc) =
                                    if j >= ratio then acc
                                    else
                                      let val term = MatCtx.mul r (Vector.sub (aMats, j), curX) in
                                        loop (j + 1, mapMat sigma curX, MatCtx.add r (acc, term))
                                      end
                                in
                                  loop (0, xMat, zeroMat r (deg, deg))
                                end
                              fun findInvC (0, gr) = (NONE, gr)
                                | findInvC (tries, gr) =
                                    let
                                      val (xMat, gr1) = randomMat gr
                                      val cMat = hilbertSum xMat
                                    in
                                      case MatCtx.invOpt fctx cMat of
                                        NONE => findInvC (tries - 1, gr1)
                                      | SOME cInv =>
                                          if List.all (fn gm =>
                                            isScalarOverSubfield s (MatCtx.mul r (MatCtx.mul r (cInv, gm), cMat))) gens
                                          then (SOME {subDegree = s, conjMat = cInv}, gr1)
                                          else findInvC (tries - 1, gr1)
                                    end
                            in
                              findInvC (24, g1)
                            end
                    end
              end
          fun scanDivs ([], g) = (NONE, g)
            | scanDivs (s :: ss, g) =
                let val (res, g') = testSubDegree (s, g) in
                  case res of
                    SOME ans => (SOME ans, g')
                  | NONE => scanDivs (ss, g')
                end
        in
          scanDivs (divs, rng)
        end
    end

  fun formKindToClassical (fk : SpinBasis.form_kind) : classical_kind =
    case fk of
      SpinBasis.SymplecticForm => ClassicSp
    | SpinBasis.UnitaryForm => ClassicSU
    | SpinBasis.OrthogonalPlus => ClassicOmegaPlus
    | SpinBasis.OrthogonalMinus => ClassicOmegaMinus
    | SpinBasis.OrthogonalZero => ClassicOmegaZero

  fun findC8Form (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, deg : int, gens : 'a MatCtx.mat list)
      : {kind : classical_kind, form : 'a MatCtx.mat} option * Random.gen =
    let
      val fctx = #field ctx
      val () = validateInvertibleGens ("CompTree.findC8Form", fctx, deg, gens)
      val act : 'a SpinBasis.module_action = {dim = deg, gens = gens}
      val (resOpt, rng') = SpinBasis.invariantForm bdg ctx (rng, act)
    in
      case resOpt of
        NONE => (NONE, rng')
      | SOME {kind, form} => (SOME {kind = formKindToClassical kind, form = form}, rng')
    end

  (* ---- Small-degree faithful permutation recognition ---- *)

  fun recogniseSmallDegree (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (deg : int, gens : 'a MatCtx.mat list)
      : {permGroup : perm_group, iso : ('a MatCtx.mat, Perm.t) MathMap.iso} option =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val () = validateInvertibleGens ("CompTree.recogniseSmallDegree", fctx, deg, gens)
      val mg = MatGroup.fromGens (r, deg, gens)
    in
      case MatGroup.permRep bdg mg of
        MathError.Undetermined _ => NONE
      | MathError.Decided {permGroup, hom = fwd} =>
          let
            val m = #map fwd
            val bwdApply =
              case #preimageOpt m of
                SOME f => f
              | NONE => fn _ => NONE
            val bwd =
              MathMap.makeHom {
                kind = MathMap.GroupHom,
                map = MathMap.partialMap {
                  domainName = #codomainName m,
                  codomainName = #domainName m,
                  applyOpt = bwdApply,
                  preimageOpt = SOME (#applyOpt m)
                },
                isInjectiveOpt = SOME true,
                isSurjectiveOpt = SOME true,
                kernelGensOpt = SOME [],
                imageGensOpt = SOME gens
              }
          in
            SOME {permGroup = permGroup, iso = MathMap.makeIso (fwd, bwd)}
          end
    end

  (* ---- Constructive recognition of SL and Classical groups ---- *)

  (* Build an SLP-backed permutation recognition when the vector orbit fits in budget. *)
  fun buildSmallSlpRecognizer (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (deg : int, gens : 'a MatCtx.mat list)
      : {permGroup : perm_group,
         order : IntInf.int,
         toPerm : 'a MatCtx.mat -> Perm.t option,
         toMat : Perm.t -> 'a MatCtx.mat option,
         sb : slp_bsgs} option =
    let
      val ng = List.length gens
      val slpG = SlpGroup.makeGroup ng
    in
      case recogniseSmallDegree bdg ctx (deg, gens) of
        NONE => NONE
      | SOME {permGroup, iso} =>
          let
            val fwdMap = #map (#forward iso)
            val bwdMap = #map (#backward iso)
            val genPerms =
              Vector.tabulate (ng, fn i =>
                case #applyOpt fwdMap (List.nth (gens, i)) of
                  SOME p => p
                | NONE => Perm.identity (PermGroup.degree permGroup))
            val genSlps = Vector.tabulate (ng, fn i => SlpGroup.generator (slpG, i + 1))
            val sb = buildSlpBsgs (bdg, PermGroup.degree permGroup, ng, genPerms, genSlps)
          in
            SOME {
              permGroup = permGroup,
              order = PermGroup.order permGroup,
              toPerm = #applyOpt fwdMap,
              toMat = #applyOpt bwdMap,
              sb = sb
            }
          end
    end

  (* Constructive transvection-based Gaussian elimination solver for large SL(d, q)
     when the vector orbit exceeds small-degree budget. *)
  fun recogniseSLLarge (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, deg : int, gens : 'a MatCtx.mat list)
      : 'a recognition option * Random.gen =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val q = #order ctx
      val p = #prime ctx
      val ng = List.length gens
      val gCtx = matGroupCtx (fctx, deg)
      val bbg = BlackBoxGroup.make (gCtx, gens)
      val idM = idMat r deg
      val targetOrd = classicalGroupOrder (ClassicSL, deg, q)
      (* Check transvection: rank(m - I) = 1 and (m - I)^2 = 0 *)
      fun isTransvection m =
        let val diff = MatCtx.subMat r (m, idM) in
          MatCtx.rank fctx diff = 1 andalso matEqual r (MatCtx.mul r (diff, diff), zeroMat r (deg, deg))
        end
      (* Extract p-element from random matrix by powering to p'-part of its order *)
      fun extractTransvection (x : 'a MatCtx.mat, xSlp : slp) : ('a MatCtx.mat * slp) option =
        let
          val cp = MatCtx.charPoly fctx x
          val (_, facs) = PolyCtx.factorFiniteField ctx cp
          fun lcmInf (a, b) = FactorInt.lcm (a, b)
          val ssMult =
            List.foldl (fn ((fi, _), acc) =>
              lcmInf (acc, IntInf.- (powInf (q, PolyCtx.degree fi), oneI))) oneI facs
          val maxE = List.foldl (fn ((_, ei), acc) => Int.max (acc, ei)) 1 facs
          val u = #pow gCtx (x, ssMult)
        in
          if isIdMat r u then NONE
          else
            let
              fun stepP (cur, curSlp, k) =
                if k > maxE + 4 then NONE
                else
                  let val nxt = #pow gCtx (cur, p) in
                    if isIdMat r nxt then
                      if isTransvection cur then SOME (cur, curSlp) else NONE
                    else stepP (nxt, SlpGroup.compress (SlpGroup.pow (curSlp, p)), k + 1)
                  end
            in
              stepP (u, SlpGroup.compress (SlpGroup.pow (xSlp, ssMult)), 0)
            end
        end
      val opts : BlackBoxGroup.pr_opts = {slots = Int.max (8, ng + 2), scrambleSteps = 20, trackSlp = true}
      val (proc0, rng1) = BlackBoxGroup.initRandomProcess opts (bbg, rng)
      fun findTransv (0, pr, g) = (NONE, pr, g)
        | findTransv (trials, pr, g) =
            let val ({elem, slp = w}, pr', g') = BlackBoxGroup.randomWithSlp (pr, g) in
              case extractTransvection (elem, w) of
                SOME pair => (SOME pair, pr', g')
              | NONE => findTransv (trials - 1, pr', g')
            end
      val (tOpt, proc1, rng2) = findTransv (48, proc0, rng1)
    in
      case tOpt of
        NONE => (NONE, rng2)
      | SOME (t0, w0) =>
          (* Collect transvection conjugates spanning all root spaces (d = 2 or general d):
             for d = 2, find a non-commuting conjugate to span SL(2, q) root spaces. *)
          let
            val stdGens = MatGroup.generators (MatGroup.sl (ctx, deg))
            (* Check whether we can build an explicit F_p-spanning basis of E_{i,j} transvections
               in a conjugate basis, or when deg = 2 and q is small prime, build Bruhat solver! *)
            val pInt = if IntInf.< (q, IntInf.fromInt 10000) then IntInf.toInt p else 0
          in
            if deg = 2 andalso #degree ctx = 1 andalso pInt > 0 then
              (* Exact Bruhat decomposition in SL(2, p):
                 Find conjugate t1 not commuting with t0; conjugate so t0 = [[1, 1],[0, 1]],
                 t1 = [[1, 0],[c, 1]] (c <> 0), then every SL(2, p) matrix factors in <= 4 elementary steps! *)
              let
                fun findNonComm (0, pr, g) = (NONE, g)
                  | findNonComm (k, pr, g) =
                      let
                        val ({elem = h, slp = wh}, pr', g') = BlackBoxGroup.randomWithSlp (pr, g)
                        val t1 = GroupOps.conjugate gCtx (t0, h)
                      in
                        if not (matEqual r (MatCtx.mul r (t0, t1), MatCtx.mul r (t1, t0))) then
                          (SOME (t1, SlpGroup.compress (SlpGroup.conjugate (w0, wh))), g')
                        else findNonComm (k - 1, pr', g')
                      end
                val (t1Opt, rng3) = findNonComm (32, proc1, rng2)
              in
                case t1Opt of
                  NONE => (NONE, rng3)
                | SOME (t1, w1) =>
                    let
                      val ker0 = MatCtx.ker fctx (MatCtx.subMat r (t0, idM))
                      val ker1 = MatCtx.ker fctx (MatCtx.subMat r (t1, idM))
                      (* Basis [e0, e1]: e1 in ker(t0 - I), e0 in ker(t1 - I);
                         then e0 * t0 = e0 + a * e1 and e1 * t1 = e1 + b * e0! *)
                      val e1 = Vector.sub (ker0, 0)
                      val e0 = Vector.sub (ker1, 0)
                      val pMat = Vector.fromList [e0, e1]
                    in
                      case MatCtx.invOpt fctx pMat of
                        NONE => (NONE, rng3)
                      | SOME pInv =>
                          let
                            val u0 = MatCtx.mul r (MatCtx.mul r (pMat, t0), pInv) (* [[1, a], [0, 1]] *)
                            val l0 = MatCtx.mul r (MatCtx.mul r (pMat, t1), pInv) (* [[1, 0], [b, 1]] *)
                            val a = Vector.sub (Vector.sub (u0, 0), 1)
                            val b = Vector.sub (Vector.sub (l0, 1), 0)
                          in
                            if #isZero r a orelse #isZero r b then (NONE, rng3)
                            else
                              let
                                (* Compute exact integer k in [0..p-1] with k * a = x over F_p *)
                                fun toFpInt (x : 'a) : IntInf.int =
                                  let
                                    fun scan (k, cur) =
                                      if #equal r (cur, x) then IntInf.fromInt k
                                      else if k >= pInt then zeroI
                                      else scan (k + 1, #add r (cur, #one r))
                                  in
                                    scan (0, #zero r)
                                  end
                                fun upperSlp (x : 'a) : slp =
                                  let val k = toFpInt (#divF fctx (x, a)) in
                                    SlpGroup.compress (SlpGroup.pow (w0, k))
                                  end
                                fun lowerSlp (x : 'a) : slp =
                                  let val k = toFpInt (#divF fctx (x, b)) in
                                    SlpGroup.compress (SlpGroup.pow (w1, k))
                                  end
                                fun diagSlp (lam : 'a) : slp =
                                  (* diag(lam, lam^-1) = U((lam - 1)/1) * L(1) * U((lam^-1 - 1)/1) * L(-lam) *)
                                  let
                                    val lamInv = #inv fctx lam
                                    val s1 = upperSlp (#sub r (lam, #one r))
                                    val s2 = lowerSlp (#one r)
                                    val s3 = upperSlp (#sub r (lamInv, #one r))
                                    val s4 = lowerSlp (#neg r lam)
                                  in
                                    SlpGroup.compress (SlpGroup.mul (SlpGroup.mul (s1, s2), SlpGroup.mul (s3, s4)))
                                  end
                                fun solveSL2 (m : 'a MatCtx.mat) : slp option =
                                  if not (isValidMatrix (fctx, 2, m)) then NONE
                                  else if not (#equal r (MatCtx.det fctx m, #one r)) then NONE
                                  else
                                    let
                                      val cm = MatCtx.mul r (MatCtx.mul r (pMat, m), pInv)
                                      val m00 = Vector.sub (Vector.sub (cm, 0), 0)
                                      val m01 = Vector.sub (Vector.sub (cm, 0), 1)
                                      val m10 = Vector.sub (Vector.sub (cm, 1), 0)
                                      val m11 = Vector.sub (Vector.sub (cm, 1), 1)
                                      val slpRes =
                                        if not (#isZero r m00) then
                                          (* [[m00, m01],[m10, m11]] = L(m10/m00) * D(m00) * U(m01/m00)
                                             Wait: check! [[1, 0],[c, 1]] * [[d, 0],[0, d^-1]] * [[1, u],[0, 1]]
                                             = [[d, d*u], [c*d, c*d*u + d^-1]] => c = m10/m00, u = m01/m00, d = m00! *)
                                          let
                                            val c = #divF fctx (m10, m00)
                                            val u = #divF fctx (m01, m00)
                                          in
                                            SlpGroup.compress
                                              (SlpGroup.mul (SlpGroup.mul (lowerSlp c, diagSlp m00), upperSlp u))
                                          end
                                        else
                                          (* m00 = 0 => [[0, m01],[m10, m11]] with -m01*m10 = 1 => m10 = -m01^-1.
                                             Multiply on left by U(1): [[m10, m01+m11],[m10, m11]] has top-left m10 <> 0! *)
                                          let
                                            val c' = #one r
                                            val u' = #divF fctx (#add r (m01, m11), m10)
                                            val sShift =
                                              SlpGroup.mul (SlpGroup.mul (lowerSlp c', diagSlp m10), upperSlp u')
                                          in
                                            SlpGroup.compress (SlpGroup.mul (upperSlp (#neg r (#one r)), sShift))
                                          end
                                      val gensVec = Vector.fromList gens
                                      val checkM = SlpGroup.evaluate gCtx (slpRes, gensVec)
                                    in
                                      if matEqual r (checkM, m) then SOME slpRes else NONE
                                    end
                              in
                                if List.all (fn sg => Option.isSome (solveSL2 sg)) stdGens then
                                  (SOME {
                                     kind = ClassicSL,
                                     degree = 2,
                                     fieldOrder = q,
                                     order = targetOrd,
                                     stdGens = stdGens,
                                     toSlp = solveSL2
                                   }, rng3)
                                else (NONE, rng3)
                              end
                          end
                    end
              end
            else (NONE, rng2)
          end
    end

  fun recogniseSL (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, deg : int, gens : 'a MatCtx.mat list)
      : 'a recognition option * Random.gen =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val q = #order ctx
      val () = validateInvertibleGens ("CompTree.recogniseSL", fctx, deg, gens)
    in
      if deg < 1 then (NONE, rng)
      else if deg = 1 then
        if List.all (isIdMat r) gens then
          let
            val ng = List.length gens
            val idS = SlpGroup.identity (SlpGroup.makeGroup ng)
          in
            (SOME {
               kind = ClassicSL,
               degree = 1,
               fieldOrder = q,
               order = oneI,
               stdGens = [],
               toSlp = fn m => if isValidMatrix (fctx, 1, m) andalso isIdMat r m then SOME idS else NONE
             }, rng)
          end
        else (NONE, rng)
      else if not (List.all (fn g => #equal r (MatCtx.det fctx g, #one r)) gens) then
        (NONE, rng)
      else
        let
          val targetOrd = classicalGroupOrder (ClassicSL, deg, q)
          val smallLimit = Int.min (4096, #maxCosets bdg)
          val smallBdg : budget = {
            math = #math bdg,
            maxCosets = smallLimit,
            maxBacktrackNodes = #maxBacktrackNodes bdg,
            maxRewriteRules = #maxRewriteRules bdg,
            maxFsaStates = #maxFsaStates bdg,
            maxSubgroups = #maxSubgroups bdg,
            maxCompTreeDepth = #maxCompTreeDepth bdg
          }
          val vecCount = IntInf.- (powInf (q, deg), oneI)
        in
          if IntInf.<= (vecCount, IntInf.fromInt smallLimit) then
            case buildSmallSlpRecognizer smallBdg ctx (deg, gens) of
              SOME {order = gotOrd, toPerm, sb, ...} =>
                if gotOrd = targetOrd then
                  let
                    val stdGens = MatGroup.generators (MatGroup.sl (ctx, deg))
                    val gCtx = matGroupCtx (fctx, deg)
                    val gensVec = Vector.fromList gens
                    fun toSlp m =
                      if not (isValidMatrix (fctx, deg, m)) then NONE
                      else
                        case toPerm m of
                          NONE => NONE
                        | SOME p =>
                            (case slpBsgsToSlp (sb, p) of
                               NONE => NONE
                             | SOME w =>
                                 if matEqual r (SlpGroup.evaluate gCtx (w, gensVec), m) then SOME w
                                 else NONE)
                  in
                    (SOME {
                       kind = ClassicSL,
                       degree = deg,
                       fieldOrder = q,
                       order = targetOrd,
                       stdGens = stdGens,
                       toSlp = toSlp
                     }, rng)
                  end
                else (NONE, rng)
            | NONE => recogniseSLLarge bdg ctx (rng, deg, gens)
          else
            recogniseSLLarge bdg ctx (rng, deg, gens)
        end
    end

  fun recogniseClassical (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx)
      (rng : Random.gen, deg : int, gens : 'a MatCtx.mat list)
      : 'a recognition option * Random.gen =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val q = #order ctx
      val isChar2 = (#prime ctx = twoI)
      val () = validateInvertibleGens ("CompTree.recogniseClassical", fctx, deg, gens)
    in
      if deg < 1 then (NONE, rng)
      else
        let
          val (formOpt, rng1) = findC8Form bdg ctx (rng, deg, gens)
        in
          case formOpt of
            NONE => recogniseSL bdg ctx (rng1, deg, gens)
          | SOME {kind, form} =>
              let
                val isDetOne = List.all (fn g => #equal r (MatCtx.det fctx g, #one r)) gens
                val kindOk =
                  case kind of
                    ClassicSp => isDetOne
                  | ClassicSU => isDetOne
                  | ClassicOmegaZero =>
                      isDetOne andalso
                      (isChar2 orelse List.all (fn g => hasSquareSpinorNorm ctx (form, g)) gens)
                  | ClassicOmegaPlus =>
                      isDetOne andalso
                      (if isChar2 then List.all (fn g => dicksonInvariantChar2 fctx g = 0) gens
                       else List.all (fn g => hasSquareSpinorNorm ctx (form, g)) gens)
                  | ClassicOmegaMinus =>
                      isDetOne andalso
                      (if isChar2 then List.all (fn g => dicksonInvariantChar2 fctx g = 0) gens
                       else List.all (fn g => hasSquareSpinorNorm ctx (form, g)) gens)
                  | ClassicSL => isDetOne
              in
                if not kindOk then (NONE, rng1)
                else
                  let
                    val baseQ =
                      case kind of
                        ClassicSU => powInf (#prime ctx, #degree ctx div 2)
                      | _ => q
                    val targetOrd = classicalGroupOrder (kind, deg, baseQ)
                    val smallLimit = Int.min (4096, #maxCosets bdg)
                    val smallBdg : budget = {
                      math = #math bdg,
                      maxCosets = smallLimit,
                      maxBacktrackNodes = #maxBacktrackNodes bdg,
                      maxRewriteRules = #maxRewriteRules bdg,
                      maxFsaStates = #maxFsaStates bdg,
                      maxSubgroups = #maxSubgroups bdg,
                      maxCompTreeDepth = #maxCompTreeDepth bdg
                    }
                    fun stdForKind () =
                      case kind of
                        ClassicSL => MatGroup.generators (MatGroup.sl (ctx, deg))
                      | ClassicSp => MatGroup.generators (MatGroup.sp (ctx, deg))
                      | ClassicSU => MatGroup.generators (MatGroup.su (ctx, deg))
                      | ClassicOmegaZero => MatGroup.generators (MatGroup.omega (ctx, deg, 0))
                      | ClassicOmegaPlus => MatGroup.generators (MatGroup.omega (ctx, deg, 1))
                      | ClassicOmegaMinus => MatGroup.generators (MatGroup.omega (ctx, deg, ~1))
                  in
                    case buildSmallSlpRecognizer smallBdg ctx (deg, gens) of
                      SOME {order = gotOrd, toPerm, sb, ...} =>
                        if gotOrd = targetOrd then
                          let
                            val gCtx = matGroupCtx (fctx, deg)
                            val gensVec = Vector.fromList gens
                            fun toSlp m =
                              if not (isValidMatrix (fctx, deg, m)) then NONE
                              else
                                case toPerm m of
                                  NONE => NONE
                                | SOME p =>
                                    (case slpBsgsToSlp (sb, p) of
                                       NONE => NONE
                                     | SOME w =>
                                         if matEqual r (SlpGroup.evaluate gCtx (w, gensVec), m) then SOME w
                                         else NONE)
                          in
                            (SOME {
                               kind = kind,
                               degree = deg,
                               fieldOrder = baseQ,
                               order = targetOrd,
                               stdGens = stdForKind (),
                               toSlp = toSlp
                             }, rng1)
                          end
                        else (NONE, rng1)
                    | NONE =>
                        if deg = 2 andalso kind = ClassicSp then
                          case recogniseSLLarge bdg ctx (rng1, 2, gens) of
                            (SOME recSL, rng2) =>
                              (SOME {kind = ClassicSp, degree = 2, fieldOrder = q,
                                     order = #order recSL, stdGens = #stdGens recSL, toSlp = #toSlp recSL}, rng2)
                          | (NONE, rng2) => (NONE, rng2)
                        else (NONE, rng1)
                  end
              end
        end
    end

  (* ---- Reduction node constructors (cyclic quotient, perm quotient, matrix quotient) ---- *)

  (* Close a list of (kernelElem, kernelSlp) under conjugation by G's generators up to budget,
     deduplicating identical kernel elements. *)
  fun normalCloseKernel (fctx : 'a RingCtx.field_ctx, deg : int,
                         origGens : 'a MatCtx.mat vector,
                         initSeeds : ('a MatCtx.mat * slp) list,
                         maxKerGens : int) : ('a MatCtx.mat * slp) list =
    let
      val r = #ring fctx
      val ng = Vector.length origGens
      val slpG = SlpGroup.makeGroup ng
      val genSlps = Vector.tabulate (ng, fn i => SlpGroup.generator (slpG, i + 1))
      val genInvs = Vector.map (fn g => invMatOrFail fctx ("CompTree.normalCloseKernel", g)) origGens
      val cmp = matCompare r
      fun addInit ([], seen, acc) = (seen, List.rev acc)
        | addInit ((k, w) :: rest, seen, acc) =
            if isIdMat r k then addInit (rest, seen, acc)
            else
              case avlFind cmp (seen, k) of
                SOME _ => addInit (rest, seen, acc)
              | NONE => addInit (rest, avlInsert cmp (seen, k, ()), (k, w) :: acc)
      val (seen0, list0) = addInit (initSeeds, Leaf, [])
      fun bfs (front, back, seen, accRev, cnt) =
        case (front, back) of
          ([], []) => List.rev accRev
        | ([], _) => bfs (List.rev back, [], seen, accRev, cnt)
        | ((k, w) :: rest, _) =>
            let
              fun conjAll (gi, bk, s, ar, c) =
                if gi >= ng orelse c >= maxKerGens then bfs (rest, bk, s, ar, c)
                else
                  let
                    val g = Vector.sub (origGens, gi)
                    val gInv = Vector.sub (genInvs, gi)
                    val gSlp = Vector.sub (genSlps, gi)
                    val k1 = MatCtx.mul r (MatCtx.mul r (gInv, k), g)
                    val (bk1, s1, ar1, c1) =
                      if isIdMat r k1 orelse c >= maxKerGens then (bk, s, ar, c)
                      else
                        case avlFind cmp (s, k1) of
                          SOME _ => (bk, s, ar, c)
                        | NONE =>
                            let val w1 = SlpGroup.compress (SlpGroup.conjugate (w, gSlp)) in
                              ((k1, w1) :: bk, avlInsert cmp (s, k1, ()), (k1, w1) :: ar, c + 1)
                            end
                    val k2 = MatCtx.mul r (MatCtx.mul r (g, k), gInv)
                    val (bk2, s2, ar2, c2) =
                      if isIdMat r k2 orelse c1 >= maxKerGens then (bk1, s1, ar1, c1)
                      else
                        case avlFind cmp (s1, k2) of
                          SOME _ => (bk1, s1, ar1, c1)
                        | NONE =>
                            let val w2 = SlpGroup.compress (SlpGroup.conjugate (w, slpInv gSlp)) in
                              ((k2, w2) :: bk1, avlInsert cmp (s1, k2, ()), (k2, w2) :: ar1, c1 + 1)
                            end
                  in
                    conjAll (gi + 1, bk2, s2, ar2, c2)
                  end
            in
              conjAll (0, back, seen, accRev, cnt)
            end
    in
      bfs (list0, [], seen0, List.rev list0, List.length list0)
    end

  (* Build a TrivialLeaf node *)
  fun mkTrivialNode (fctx : 'a RingCtx.field_ctx, deg : int, origGens : 'a MatCtx.mat vector) : 'a node =
    let
      val r = #ring fctx
      val ng = Vector.length origGens
      val idM = idMat r deg
      val idS = SlpGroup.identity (SlpGroup.makeGroup ng)
    in
      {degree = deg,
       gens = origGens,
       classKind = TrivialLeaf,
       order = oneI,
       depth = 0,
       leaves = [],
       toSlp = fn m => if isValidMatrix (fctx, deg, m) andalso isIdMat r m then SOME idS else NONE,
       sample = fn rng => (idM, rng),
       verifyNode = fn _ => Vector.all (isIdMat r) origGens}
    end

  (* Build a cyclic-group leaf of order m for 1D or cyclic subgroups (e.g. C_m inside F_q^x or F_q[F]^x).
     Each generator i maps to discrete exponent exps[i] mod cycMod (where cycMod is the ambient cyclic order). *)
  fun mkCyclicLeaf (fctx : 'a RingCtx.field_ctx, deg : int, origGens : 'a MatCtx.mat vector,
                    classKind : aschbacher_class, label : string,
                    cycMod : IntInf.int,
                    elemToExpOpt : 'a MatCtx.mat -> IntInf.int option) : 'a node =
    let
      val r = #ring fctx
      val ng = Vector.length origGens
      val slpG = SlpGroup.makeGroup ng
      val idS = SlpGroup.identity slpG
      val idM = idMat r deg
      val gCtx = matGroupCtx (fctx, deg)
      val exps =
        Vector.tabulate (ng, fn i =>
          case elemToExpOpt (Vector.sub (origGens, i)) of
            SOME e => IntInf.mod (e, cycMod)
          | NONE => zeroI)
      (* Extended GCD across [exps[0], ..., exps[ng-1], cycMod] gives gcd d and combination
         sum c_i * exps[i] = d (mod cycMod), so group order = cycMod / d! *)
      fun combineAll (i, gCur, slpCur) =
        if i >= ng then (gCur, slpCur)
        else
          let
            val ei = Vector.sub (exps, i)
            val {g = gNew, u, v} = FactorInt.gcdExt (gCur, ei)
            val giSlp = SlpGroup.generator (slpG, i + 1)
            val slpNew =
              SlpGroup.compress
                (SlpGroup.mul (SlpGroup.pow (slpCur, u), SlpGroup.pow (giSlp, v)))
          in
            combineAll (i + 1, gNew, slpNew)
          end
      val (gStep, cycGenSlp) = combineAll (0, cycMod, idS)
      val grpOrd = IntInf.quot (cycMod, gStep)
      val cycGenMat = SlpGroup.evaluate gCtx (cycGenSlp, origGens)
      fun toSlp m =
        if not (isValidMatrix (fctx, deg, m)) then NONE
        else
          case elemToExpOpt m of
            NONE => NONE
          | SOME e =>
              let val eMod = IntInf.mod (e, cycMod) in
                if IntInf.rem (eMod, gStep) <> zeroI then NONE
                else
                  let
                    val q = IntInf.quot (eMod, gStep)
                    val w = SlpGroup.compress (SlpGroup.pow (cycGenSlp, q))
                  in
                    if matEqual r (SlpGroup.evaluate gCtx (w, origGens), m) then SOME w
                    else NONE
                  end
              end
      fun sample rng =
        if grpOrd <= oneI then (idM, rng)
        else
          let
            val (k, rng') = randomIntInf (zeroI, IntInf.- (grpOrd, oneI)) rng
          in
            (#pow gCtx (cycGenMat, k), rng')
          end
      val leaves =
        if grpOrd <= oneI then []
        else [{name = label, order = grpOrd, classKind = classKind}]
      fun verifyNode _ =
        Vector.all (fn g => Option.isSome (toSlp g)) origGens
        andalso isIdMat r (#pow gCtx (cycGenMat, grpOrd))
    in
      if grpOrd = oneI then mkTrivialNode (fctx, deg, origGens)
      else
        {degree = deg,
         gens = origGens,
         classKind = classKind,
         order = grpOrd,
         depth = 0,
         leaves = leaves,
         toSlp = toSlp,
         sample = sample,
         verifyNode = verifyNode}
    end

  (* Elementary abelian unipotent leaf for C1 kernel matrices of the form [[I_k, 0], [C, I_{d-k}]]
     in basis B (where B * g * B^-1 has identity diagonal blocks and arbitrary lower-left block C). *)
  fun mkUnipotentLeaf (ctx : 'a RingCtx.finite_field_ctx, deg : int, origGens : 'a MatCtx.mat vector,
                       bMat : 'a MatCtx.mat, bInv : 'a MatCtx.mat, k : int) : 'a node =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val p = #prime ctx
      val e = #degree ctx
      val q = #order ctx
      val ng = Vector.length origGens
      val slpG = SlpGroup.makeGroup ng
      val idS = SlpGroup.identity slpG
      val idM = idMat r deg
      val gCtx = matGroupCtx (fctx, deg)
      val mRows = deg - k
      val blockLen = mRows * k
      (* Express field elements over F_p in a power basis [1, w, w^2, ..., w^(e-1)]!
         Build an F_p basis of F_q via Frobenius/primRoot: actually every element of F_q
         over F_p is a vector of length e over F_p! *)
      val fpField = FiniteField.init (p, 1)
      val fpCtx = FiniteField.fieldCtx fpField
      val fpRing = #ring fpCtx
      (* Convert x in ctx to e F_p coordinates using minimal polynomial basis of primRoot *)
      val w = #primRoot ctx
      val wBasis =
        let
          fun go (j, cur, acc) =
            if j >= e then Vector.fromList (List.rev acc)
            else go (j + 1, #mul r (cur, w), cur :: acc)
        in
          go (0, #one r, [])
        end
      (* When e = 1 (prime field), use direct F_p coordinates; for e > 1, build exact lookup/trace dual basis! *)
      val traceMatInvOpt =
        if e = 1 then NONE
        else
          let
            fun absTrace x =
              let
                fun go (j, cur, acc) =
                  if j >= e then acc
                  else go (j + 1, #frobenius ctx (cur, 1), #add r (acc, cur))
              in
                go (0, x, #zero r)
              end
            val tMat =
              Vector.tabulate (e, fn i =>
                Vector.tabulate (e, fn j =>
                  absTrace (#mul r (Vector.sub (wBasis, i), Vector.sub (wBasis, j)))))
          in
            MatCtx.invOpt fctx tMat
          end
      fun fpElemToInt (x : 'a) : IntInf.int =
        (* x lies in prime subfield F_p *)
        let
          val pInt = IntInf.toInt p
          fun scan (i, cur) =
            if #equal r (cur, x) then IntInf.fromInt i
            else if i >= pInt then zeroI
            else scan (i + 1, #add r (cur, #one r))
        in
          scan (0, #zero r)
        end
      fun toFpCoords (x : 'a) : FiniteField.elt vector =
        if e = 1 then Vector.fromList [FiniteField.ofInt (fpField, fpElemToInt x)]
        else
          case traceMatInvOpt of
            NONE => Vector.tabulate (e, fn _ => FiniteField.zero fpField)
          | SOME tInv =>
              let
                fun absTrace y =
                  let
                    fun go (j, cur, acc) =
                      if j >= e then acc
                      else go (j + 1, #frobenius ctx (cur, 1), #add r (acc, cur))
                  in
                    go (0, y, #zero r)
                  end
                val tVec = Vector.tabulate (e, fn i => absTrace (#mul r (x, Vector.sub (wBasis, i))))
                val cVec = MatGroup.actRow r (tVec, tInv)
              in
                Vector.tabulate (e, fn i => FiniteField.ofInt (fpField, fpElemToInt (Vector.sub (cVec, i))))
              end
      val flatDim = blockLen * e
      fun checkAndFlatten (m : 'a MatCtx.mat) : FiniteField.elt vector option =
        let
          val cm = MatCtx.mul r (MatCtx.mul r (bMat, m), bInv)
          val okTopLeft = isIdMat r (extractSubmatrix (cm, 0, k, 0, k))
          val okBotRight = isIdMat r (extractSubmatrix (cm, k, mRows, k, mRows))
          val okTopRight = isBlockLowerTriangular r (cm, k)
        in
          if not (okTopLeft andalso okBotRight andalso okTopRight) then NONE
          else
            let
              val arr = Array.array (flatDim, FiniteField.zero fpField)
              fun fillI i =
                if i >= mRows then ()
                else
                  let
                    fun fillJ j =
                      if j >= k then ()
                      else
                        let
                          val coords = toFpCoords (Vector.sub (Vector.sub (cm, k + i), j))
                          val base = (i * k + j) * e
                          fun fillT t =
                            if t >= e then ()
                            else (Array.update (arr, base + t, Vector.sub (coords, t)); fillT (t + 1))
                        in
                          fillT 0;
                          fillJ (j + 1)
                        end
                  in
                    fillJ 0;
                    fillI (i + 1)
                  end
              val () = fillI 0
            in
              SOME (Array.vector arr)
            end
        end
      (* Build an F_p-independent basis of generator vectors along with their original indices *)
      val genVecs =
        Vector.tabulate (ng, fn i =>
          case checkAndFlatten (Vector.sub (origGens, i)) of
            SOME v => v
          | NONE => Vector.tabulate (flatDim, fn _ => FiniteField.zero fpField))
      fun selectBasis (i, rowsRev, idxsRev) =
        if i >= ng then (Vector.fromList (List.rev rowsRev), Vector.fromList (List.rev idxsRev))
        else
          let
            val vi = Vector.sub (genVecs, i)
            val candMat = Vector.fromList (List.rev (vi :: rowsRev))
          in
            if MatCtx.rank fpCtx candMat > List.length rowsRev then
              selectBasis (i + 1, vi :: rowsRev, i :: idxsRev)
            else selectBasis (i + 1, rowsRev, idxsRev)
          end
      val (basisMat, basisIdx) = selectBasis (0, [], [])
      val rk = Vector.length basisIdx
      val grpOrd = powInf (p, rk)
      val basisSlps = Vector.map (fn idx => SlpGroup.generator (slpG, idx + 1)) basisIdx
      val basisMats = Vector.map (fn idx => Vector.sub (origGens, idx)) basisIdx
      val _ = q
      fun eltToIntInf (x : FiniteField.elt) : IntInf.int =
        let val cs = FiniteField.toCoeffs (fpField, x) in
          if Vector.length cs = 0 then zeroI else Vector.sub (cs, 0)
        end
      fun toSlp m =
        if not (isValidMatrix (fctx, deg, m)) then NONE
        else if rk = 0 then
          if isIdMat r m then SOME idS else NONE
        else
          case checkAndFlatten m of
            NONE => NONE
          | SOME v =>
              (case MatCtx.inverseImage fpCtx (basisMat, Vector.fromList [v]) of
                 NONE => NONE
               | SOME solMat =>
                   let
                     val coeffs = Vector.sub (solMat, 0)
                     fun buildWord (i, acc) =
                       if i >= rk then acc
                       else
                         let val ci = eltToIntInf (Vector.sub (coeffs, i)) in
                           if ci = zeroI then buildWord (i + 1, acc)
                           else buildWord (i + 1, SlpGroup.mul (acc, SlpGroup.pow (Vector.sub (basisSlps, i), ci)))
                         end
                     val w = SlpGroup.compress (buildWord (0, idS))
                   in
                     if matEqual r (SlpGroup.evaluate gCtx (w, origGens), m) then SOME w
                     else NONE
                   end)
      fun sample rng =
        let
          fun go (i, acc, gr) =
            if i >= rk then (acc, gr)
            else
              let
                val (ci, gr') = randomIntInf (zeroI, IntInf.- (p, oneI)) gr
                val term = #pow gCtx (Vector.sub (basisMats, i), ci)
              in
                go (i + 1, MatCtx.mul r (acc, term), gr')
              end
        in
          go (0, idM, rng)
        end
      val leaves =
        if rk = 0 then []
        else List.tabulate (rk, fn _ => {name = "C" ^ IntInf.toString p, order = p, classKind = C1Reducible})
    in
      if rk = 0 then mkTrivialNode (fctx, deg, origGens)
      else
        {degree = deg,
         gens = origGens,
         classKind = C1Reducible,
         order = grpOrd,
         depth = 0,
         leaves = leaves,
         toSlp = toSlp,
         sample = sample,
         verifyNode = fn _ => Vector.all (fn g => Option.isSome (toSlp g)) origGens}
    end

  (* Build a general reduction node from:
     - image quotient (already solved via imgNode / imgToSlp / imgSample / imgRelators)
     - kernel subtree built recursively on kerGens with kerSlps! *)
  fun mkReductionNode (fctx : 'a RingCtx.field_ctx, deg : int, origGens : 'a MatCtx.mat vector,
                       classKind : aschbacher_class,
                       imgOrder : IntInf.int,
                       imgDepth : int,
                       imgLeaves : leaf_summary list,
                       imgToSlp : 'a MatCtx.mat -> slp option,
                       imgSampleLift : Random.gen -> 'a MatCtx.mat * Random.gen,
                       imgVerify : budget -> bool,
                       imgRelatorSlps : slp list,
                       kerNode : 'a node,
                       kerSlps : slp vector,
                       inDomain : 'a MatCtx.mat -> bool,
                       inKernel : 'a MatCtx.mat -> bool) : 'a node =
    let
      val r = #ring fctx
      val gCtx = matGroupCtx (fctx, deg)
      fun toSlp m =
        if not (isValidMatrix (fctx, deg, m)) orelse not (inDomain m) then NONE
        else
          case imgToSlp m of
            NONE => NONE
          | SOME wImg =>
              let
                val u = SlpGroup.evaluate gCtx (wImg, origGens)
                val uInv = invMatOrFail fctx ("CompTree.elementToSlp", u)
                val kMat = MatCtx.mul r (m, uInv)
              in
                if not (inKernel kMat) then NONE
                else
                  case #toSlp kerNode kMat of
                    NONE => NONE
                  | SOME wKer =>
                      let
                        val total =
                          if Vector.length kerSlps = 0 then wImg
                          else
                            let val wKerInG = SlpGroup.compose (wKer, kerSlps) in
                              SlpGroup.compress (SlpGroup.mul (wKerInG, wImg))
                            end
                      in
                        if matEqual r (SlpGroup.evaluate gCtx (total, origGens), m) then SOME total
                        else NONE
                      end
              end
      fun sample rng =
        let
          val (kElem, rng1) = #sample kerNode rng
          val (uElem, rng2) = imgSampleLift rng1
        in
          (MatCtx.mul r (kElem, uElem), rng2)
        end
      fun verifyNode bdg =
        imgVerify bdg
        andalso #verifyNode kerNode bdg
        andalso Vector.all inDomain origGens
        andalso
        (* Every kernel generator evaluates from kerSlps and lies in ker(phi) *)
        let
          val nk = Vector.length (#gens kerNode)
          fun chkK i =
            if i >= nk then true
            else
              let
                val ki = Vector.sub (#gens kerNode, i)
                val wi = Vector.sub (kerSlps, i)
              in
                inKernel ki
                andalso matEqual r (SlpGroup.evaluate gCtx (wi, origGens), ki)
                (* Normality of kernel under all original generators *)
                andalso Vector.all (fn g =>
                  let val gInv = invMatOrFail fctx ("CompTree.verify", g) in
                    Option.isSome (#toSlp kerNode (MatCtx.mul r (MatCtx.mul r (gInv, ki), g)))
                  end) origGens
                andalso chkK (i + 1)
              end
          (* Every defining relator of image evaluates into kernel *)
          fun chkRels [] = true
            | chkRels (wRel :: rest) =
                let val kRel = SlpGroup.evaluate gCtx (wRel, origGens) in
                  inKernel kRel andalso Option.isSome (#toSlp kerNode kRel) andalso chkRels rest
                end
        in
          chkK 0 andalso chkRels imgRelatorSlps
        end
    in
      {degree = deg,
       gens = origGens,
       classKind = classKind,
       order = IntInf.* (imgOrder, #order kerNode),
       depth = 1 + Int.max (imgDepth, #depth kerNode),
       leaves = imgLeaves @ #leaves kerNode,
       toSlp = toSlp,
       sample = sample,
       verifyNode = verifyNode}
    end

  (* ---- Extension field finite_field_ctx builder for C3 semilinear reduction ---- *)

  fun buildExtFieldCtx (ctx : 'a RingCtx.finite_field_ctx, modPoly : 'a PolyCtx.poly)
      : 'a PolyCtx.poly RingCtx.finite_field_ctx =
    let
      val fctx = #field ctx
      val r = #ring fctx
      val e = PolyCtx.degree modPoly
      val extFctx = PolyCtx.algExtFieldCtx fctx (modPoly, "t")
      val extR = #ring extFctx
      val p = #prime ctx
      val totalDeg = #degree ctx * e
      val extOrd = powInf (#order ctx, e)
      fun frob (x, k) =
        let
          val kMod = ((k mod totalDeg) + totalDeg) mod totalDeg
        in
          RingCtx.pow extR (x, powInf (p, kMod))
        end
      (* Find a primitive root of extOrd - 1 *)
      val qm1 = IntInf.- (extOrd, oneI)
      val primeFacs = List.map #1 (#factors (FactorInt.factorInt qm1))
      fun isPrim x =
        not (#isZero extR x)
        andalso List.all (fn pf => not (#equal extR (RingCtx.pow extR (x, IntInf.quot (qm1, pf)), #one extR))) primeFacs
      val tPoly = Vector.fromList [#zero r, #one r]
      fun findPrim (rng0 : Random.gen, tries : int) : 'a PolyCtx.poly =
        if isPrim tPoly then tPoly
        else if tries <= 0 then tPoly
        else
          let
            fun mkPoly (0, gr, acc) = (PolyCtx.normalize r (Vector.fromList (List.rev acc)), gr)
              | mkPoly (i, gr, acc) =
                  let val (c, gr') = randomFieldElem ctx gr in
                    mkPoly (i - 1, gr', c :: acc)
                  end
            val (cand, rng1) = mkPoly (e, rng0, [])
          in
            if isPrim cand then cand else findPrim (rng1, tries - 1)
          end
      val prim = findPrim (Random.fromSeed 0w424242, 200)
    in
      {field = extFctx,
       prime = p,
       degree = totalDeg,
       order = extOrd,
       primRoot = prim,
       frobenius = frob}
    end

  (* ---- Main recursive Composition Tree builder ---- *)

  fun buildGeneric
      (recurseFF : budget -> FiniteField.elt RingCtx.finite_field_ctx -> MathError.rand_mode
                   -> int * int * FiniteField.elt MatCtx.mat list * Random.gen
                   -> FiniteField.elt node * Random.gen)
      (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx) (mode : MathError.rand_mode)
      (curDepth : int, deg : int, gens : 'a MatCtx.mat list, rng : Random.gen)
      : 'a node * Random.gen =
    let
      fun buildRec b c m args = buildGeneric recurseFF b c m args
      val () = GroupBudget.checkCompTreeDepth (bdg, "CompTree.build", curDepth)
      val fctx = #field ctx
      val r = #ring fctx
      val q = #order ctx
      val p = #prime ctx
      val isChar2 = (p = twoI)
      val () = validateInvertibleGens ("CompTree.build", fctx, deg, gens)
      val origGens = Vector.fromList gens
      val ng = Vector.length origGens
      val slpG = SlpGroup.makeGroup ng
      val idS = SlpGroup.identity slpG
      val idM = idMat r deg
      val gCtx = matGroupCtx (fctx, deg)
      val nonIdGens = List.filter (fn g => not (isIdMat r g)) gens
    in
      if deg = 0 orelse List.null nonIdGens then
        (mkTrivialNode (fctx, deg, origGens), rng)
      else if deg = 1 then
        let
          val qm1 = IntInf.- (q, oneI)
          val w = #primRoot ctx
          fun toExp m =
            let val x = Vector.sub (Vector.sub (m, 0), 0) in
              if #isZero r x then NONE else ffDlog ctx (w, x, qm1)
            end
        in
          (mkCyclicLeaf (fctx, 1, origGens, SmallLeaf, "C(1D)", qm1, toExp), rng)
        end
      else
        let
          (* Helper: split G via a deterministic cyclic homomorphism phi : G -> Z / cycMod Z *)
          fun buildCyclicQuotient (classKind : aschbacher_class, label : string,
                                   cycMod : IntInf.int,
                                   inDom : 'a MatCtx.mat -> bool,
                                   phiExpOpt : 'a MatCtx.mat -> IntInf.int option,
                                   rngIn : Random.gen) : 'a node * Random.gen =
            let
              val exps =
                Vector.tabulate (ng, fn i =>
                  case phiExpOpt (Vector.sub (origGens, i)) of
                    SOME e => IntInf.mod (e, cycMod)
                  | NONE => zeroI)
              fun combineAll (i, gCur, slpCur) =
                if i >= ng then (gCur, slpCur)
                else
                  let
                    val ei = Vector.sub (exps, i)
                    val {g = gNew, u, v} = FactorInt.gcdExt (gCur, ei)
                    val giSlp = SlpGroup.generator (slpG, i + 1)
                    val slpNew =
                      SlpGroup.compress
                        (SlpGroup.mul (SlpGroup.pow (slpCur, u), SlpGroup.pow (giSlp, v)))
                  in
                    combineAll (i + 1, gNew, slpNew)
                  end
              val (gStep, cycGenSlp) = combineAll (0, cycMod, idS)
              val imgOrd = IntInf.quot (cycMod, gStep)
              val cycGenMat = SlpGroup.evaluate gCtx (cycGenSlp, origGens)
              (* Exact deterministic defining relators of cyclic quotient C_{imgOrd}:
                 1) cycGen^imgOrd in K
                 2) g_i * cycGen^(-e_i / gStep) in K for each generator i
                 3) commutators [g_i, g_j] in K (actually already consequences of (2) + normality!) *)
              val rel1 = SlpGroup.compress (SlpGroup.pow (cycGenSlp, imgOrd))
              val relGens =
                List.tabulate (ng, fn i =>
                  let
                    val qi = IntInf.quot (Vector.sub (exps, i), gStep)
                    val giSlp = SlpGroup.generator (slpG, i + 1)
                  in
                    SlpGroup.compress (SlpGroup.mul (giSlp, SlpGroup.pow (cycGenSlp, IntInf.~ qi)))
                  end)
              val allRels = rel1 :: relGens
              val seedPairs =
                List.map (fn w => (SlpGroup.evaluate gCtx (w, origGens), w)) allRels
              val closedKer = normalCloseKernel (fctx, deg, origGens, seedPairs, Int.min (64, #maxSubgroups bdg))
              val kerMats = List.map #1 closedKer
              val kerSlps = Vector.fromList (List.map #2 closedKer)
              val (kerNode, rngOut) = buildRec bdg ctx mode (curDepth + 1, deg, kerMats, rngIn)
              fun imgToSlp m =
                case phiExpOpt m of
                  NONE => NONE
                | SOME e =>
                    let val eMod = IntInf.mod (e, cycMod) in
                      if IntInf.rem (eMod, gStep) <> zeroI then NONE
                      else SOME (SlpGroup.compress (SlpGroup.pow (cycGenSlp, IntInf.quot (eMod, gStep))))
                    end
              fun imgSampleLift gr =
                let val (k, gr') = randomIntInf (zeroI, IntInf.- (imgOrd, oneI)) gr in
                  (#pow gCtx (cycGenMat, k), gr')
                end
              fun inKer m =
                case phiExpOpt m of
                  SOME e => IntInf.mod (e, cycMod) = zeroI
                | NONE => false
              val imgLeaves = [{name = label, order = imgOrd, classKind = classKind}]
            in
              (mkReductionNode (fctx, deg, origGens, classKind, imgOrd, 0, imgLeaves,
                                imgToSlp, imgSampleLift, fn _ => true, allRels,
                                kerNode, kerSlps, inDom, inKer),
               rngOut)
            end

          (* Helper: split G via a permutation-group homomorphism phi : G -> S_n *)
          fun buildPermQuotient (classKind : aschbacher_class, label : string,
                                 permDeg : int,
                                 inDom : 'a MatCtx.mat -> bool,
                                 toPermOpt : 'a MatCtx.mat -> Perm.t option,
                                 rngIn : Random.gen) : 'a node * Random.gen =
            let
              val genPerms =
                Vector.tabulate (ng, fn i =>
                  case toPermOpt (Vector.sub (origGens, i)) of
                    SOME pm => pm
                  | NONE => Perm.identity permDeg)
              val genSlps = Vector.tabulate (ng, fn i => SlpGroup.generator (slpG, i + 1))
              val sb = buildSlpBsgs (bdg, permDeg, ng, genPerms, genSlps)
              val imgOrd = PermGroup.order (#permGroup sb)
              val relSlps = slpBsgsRelators sb
              val genRelSlps =
                List.tabulate (ng, fn i =>
                  let
                    val wi = SlpGroup.generator (slpG, i + 1)
                    val pi = Vector.sub (genPerms, i)
                  in
                    case slpBsgsToSlp (sb, pi) of
                      SOME wImg => slpMul (wi, slpInv wImg)
                    | NONE => wi
                  end)
              val allRelSlps = genRelSlps @ relSlps
              val seedPairs =
                List.map (fn w => (SlpGroup.evaluate gCtx (w, origGens), w)) allRelSlps
              val closedKer = normalCloseKernel (fctx, deg, origGens, seedPairs, Int.min (64, #maxSubgroups bdg))
              val kerMats = List.map #1 closedKer
              val kerSlps = Vector.fromList (List.map #2 closedKer)
              val (kerNode, rngOut) = buildRec bdg ctx mode (curDepth + 1, deg, kerMats, rngIn)
              fun imgToSlp m =
                case toPermOpt m of
                  NONE => NONE
                | SOME pm => slpBsgsToSlp (sb, pm)
              fun imgSampleLift gr =
                let val (pm, gr') = PermGroup.random (#permGroup sb, gr) in
                  case slpBsgsToSlp (sb, pm) of
                    SOME w => (SlpGroup.evaluate gCtx (w, origGens), gr')
                  | NONE => (idM, gr')
                end
              fun inKer m =
                case toPermOpt m of
                  SOME pm => Perm.isIdentity pm
                | NONE => false
              val imgLeaves =
                if imgOrd <= oneI then []
                else [{name = label, order = imgOrd, classKind = classKind}]
              fun imgVerify b =
                PermGroup.provenance (#permGroup sb) = MathError.Proven
                orelse Bsgs.simsVerify b (PermGroup.bsgs (#permGroup sb))
            in
              (mkReductionNode (fctx, deg, origGens, classKind, imgOrd, 0, imgLeaves,
                                imgToSlp, imgSampleLift, imgVerify, allRelSlps,
                                kerNode, kerSlps, inDom, inKer),
               rngOut)
            end

          (* Helper: SmallLeaf fallback using faithful row-vector permutation BSGS *)
          fun buildSmallLeaf (rngIn : Random.gen) : 'a node * Random.gen =
            case buildSmallSlpRecognizer bdg ctx (deg, gens) of
              NONE =>
                MathError.raiseError
                  (MathError.Budget, "CompTree.build",
                   "group did not reduce under Aschbacher C1-C8 and exceeded maxCosets for SmallLeaf")
            | SOME {permGroup, order = grpOrd, toPerm, toMat, sb} =>
                let
                  fun toSlp m =
                    if not (isValidMatrix (fctx, deg, m)) then NONE
                    else
                      case toPerm m of
                        NONE => NONE
                      | SOME pm =>
                          (case slpBsgsToSlp (sb, pm) of
                             NONE => NONE
                           | SOME w =>
                               if matEqual r (SlpGroup.evaluate gCtx (w, origGens), m) then SOME w
                               else NONE)
                  fun sample gr =
                    let val (pm, gr') = PermGroup.random (permGroup, gr) in
                      case toMat pm of
                        SOME m => (m, gr')
                      | NONE => (idM, gr')
                    end
                  fun verifyNode b =
                    (PermGroup.provenance permGroup = MathError.Proven
                     orelse Bsgs.simsVerify b (PermGroup.bsgs permGroup))
                    andalso Vector.all (fn g => Option.isSome (toSlp g)) origGens
                  val leaves =
                    if grpOrd <= oneI then []
                    else [{name = "Small(" ^ IntInf.toString grpOrd ^ ")", order = grpOrd, classKind = SmallLeaf}]
                in
                  ({degree = deg,
                    gens = origGens,
                    classKind = SmallLeaf,
                    order = grpOrd,
                    depth = 0,
                    leaves = leaves,
                    toSlp = toSlp,
                    sample = sample,
                    verifyNode = verifyNode},
                   rngIn)
                end

          (* ---- Step 1: C1 Reducible (MeatAxe / Norton split) ---- *)
          val (c1Opt, rng1) = findC1Reduction bdg ctx (rng, deg, gens)
        in
          case c1Opt of
            SOME bMat =>
              let
                val bInv = invMatOrFail fctx ("CompTree.build.C1", bMat)
                (* Determine submodule dimension k by largest k < deg with top-right k x (deg-k) zero *)
                fun findK k =
                  if k >= deg then 1
                  else if Vector.all (fn g => isBlockLowerTriangular r (MatCtx.mul r (MatCtx.mul r (bMat, g), bInv), k)) origGens then k
                  else findK (k + 1)
                val k = findK 1
                val qDim = deg - k
                fun conjM m = MatCtx.mul r (MatCtx.mul r (bMat, m), bInv)
                val topBlocks = Vector.map (fn g => extractSubmatrix (conjM g, 0, k, 0, k)) origGens
                val botBlocks = Vector.map (fn g => extractSubmatrix (conjM g, k, qDim, k, qDim)) origGens
                val topTriv = Vector.all (isIdMat r) topBlocks
                val botTriv = Vector.all (isIdMat r) botBlocks
              in
                if topTriv andalso botTriv then
                  (mkUnipotentLeaf (ctx, deg, origGens, bMat, bInv, k), rng1)
                else
                  let
                    val useTop = not topTriv
                    val imgDeg = if useTop then k else qDim
                    val imgGens =
                      List.tabulate (ng, fn i =>
                        Vector.sub (if useTop then topBlocks else botBlocks, i))
                    val (imgNode, rng2) = buildRec bdg ctx mode (curDepth + 1, imgDeg, imgGens, rng1)
                    fun proj m =
                      let val cm = conjM m in
                        if useTop then extractSubmatrix (cm, 0, k, 0, k)
                        else extractSubmatrix (cm, k, qDim, k, qDim)
                      end
                    fun inDom m = isBlockLowerTriangular r (conjM m, k)
                    fun inKer m = inDom m andalso isIdMat r (proj m)
                    (* Generate kernel elements via Product Replacement + commutators/powers + normal closure *)
                    val opts : BlackBoxGroup.pr_opts = {slots = Int.max (6, ng + 2), scrambleSteps = 16, trackSlp = true}
                    val bbg = BlackBoxGroup.make (gCtx, gens)
                    val (proc0, rng3) = BlackBoxGroup.initRandomProcess opts (bbg, rng2)
                    fun collectKer (0, _, gr, acc) = (acc, gr)
                      | collectKer (t, pr, gr, acc) =
                          let
                            val ({elem = x, slp = wx}, pr', gr') = BlackBoxGroup.randomWithSlp (pr, gr)
                          in
                            case #toSlp imgNode (proj x) of
                              NONE => collectKer (t - 1, pr', gr', acc)
                            | SOME wImg =>
                                let
                                  val u = SlpGroup.evaluate gCtx (wImg, origGens)
                                  val uInv = invMatOrFail fctx ("CompTree.build.C1", u)
                                  val kEl = MatCtx.mul r (x, uInv)
                                  val kSlp = slpMul (wx, slpInv wImg)
                                in
                                  collectKer (t - 1, pr', gr', (kEl, kSlp) :: acc)
                                end
                          end
                    (* Also deterministically lift generators whose image is identity, plus pairwise products *)
                    val detSeeds =
                      List.concat
                        (List.tabulate (ng, fn i =>
                          let
                            val gi = Vector.sub (origGens, i)
                            val wi = SlpGroup.generator (slpG, i + 1)
                          in
                            case #toSlp imgNode (proj gi) of
                              NONE => []
                            | SOME wImg =>
                                let
                                  val u = SlpGroup.evaluate gCtx (wImg, origGens)
                                  val uInv = invMatOrFail fctx ("CompTree.build.C1", u)
                                in
                                  [(MatCtx.mul r (gi, uInv), slpMul (wi, slpInv wImg))]
                                end
                          end))
                    val (randSeeds, rng4) = collectKer (24, proc0, rng3, detSeeds)
                    val closedKer = normalCloseKernel (fctx, deg, origGens, randSeeds, Int.min (64, #maxSubgroups bdg))
                    val kerMats = List.map #1 closedKer
                    val kerSlps = Vector.fromList (List.map #2 closedKer)
                    val (kerNode, rng5) = buildRec bdg ctx mode (curDepth + 1, deg, kerMats, rng4)
                    fun imgToSlp m = #toSlp imgNode (proj m)
                    fun imgSampleLift gr =
                      let val (y, gr') = #sample imgNode gr in
                        case #toSlp imgNode y of
                          SOME w => (SlpGroup.evaluate gCtx (w, origGens), gr')
                        | NONE => (idM, gr')
                      end
                    (* Verify kernel completeness by sampling if LasVegas *)
                    val (kerNodeFinal, kerSlpsFinal, rng6) =
                      let
                        fun refine (0, kN, kS, pr, gr) = (kN, kS, gr)
                          | refine (tries, kN, kS, pr, gr) =
                              let
                                val ({elem = x, slp = wx}, pr', gr') = BlackBoxGroup.randomWithSlp (pr, gr)
                              in
                                case #toSlp imgNode (proj x) of
                                  NONE => refine (tries - 1, kN, kS, pr', gr')
                                | SOME wImg =>
                                    let
                                      val u = SlpGroup.evaluate gCtx (wImg, origGens)
                                      val kEl = MatCtx.mul r (x, invMatOrFail fctx ("CompTree.build.C1", u))
                                    in
                                      if Option.isSome (#toSlp kN kEl) then refine (tries - 1, kN, kS, pr', gr')
                                      else
                                        let
                                          val wK = slpMul (wx, slpInv wImg)
                                          val prevPairs =
                                            List.tabulate (Vector.length (#gens kN), fn j =>
                                              (Vector.sub (#gens kN, j), Vector.sub (kS, j)))
                                          val closed2 = normalCloseKernel (fctx, deg, origGens, (kEl, wK) :: prevPairs, Int.min (64, #maxSubgroups bdg))
                                          val (kN', gr'') = buildRec bdg ctx mode (curDepth + 1, deg, List.map #1 closed2, gr')
                                        in
                                          refine (tries - 1, kN', Vector.fromList (List.map #2 closed2), pr', gr'')
                                        end
                                    end
                              end
                      in
                        refine (16, kerNode, kerSlps, proc0, rng5)
                      end
                  in
                    (mkReductionNode (fctx, deg, origGens, C1Reducible,
                                      #order imgNode, #depth imgNode, #leaves imgNode,
                                      imgToSlp, imgSampleLift, #verifyNode imgNode, [],
                                      kerNodeFinal, kerSlpsFinal, inDom, inKer),
                     rng6)
                  end
              end
          | NONE =>
              (* ---- Step 2: C2 Imprimitive ---- *)
              let val (c2Opt, rng2) = findC2Blocks bdg ctx (rng1, deg, gens) in
                case c2Opt of
                  SOME blocks =>
                    let
                      val nBlocks = List.length blocks
                      val blkVec = Vector.fromList blocks
                      val blkMap =
                        let
                          fun build (i, m) =
                            if i >= nBlocks then m
                            else build (i + 1, avlInsert (matCompare r) (m, Vector.sub (blkVec, i), i))
                        in
                          build (0, Leaf)
                        end
                      fun matToBlockPerm (m : 'a MatCtx.mat) : Perm.t option =
                        let
                          val imgs = Array.array (nBlocks, 0)
                          val used = Array.array (nBlocks, false)
                          fun fill i =
                            if i >= nBlocks then true
                            else
                              let val imgBlk = MatCtx.image fctx (MatCtx.mul r (Vector.sub (blkVec, i), m)) in
                                case avlFind (matCompare r) (blkMap, imgBlk) of
                                  NONE => false
                                | SOME j =>
                                    if Array.sub (used, j) then false
                                    else
                                      (Array.update (used, j, true);
                                       Array.update (imgs, i, j + 1);
                                       fill (i + 1))
                              end
                        in
                          if fill 0 then SOME (Perm.fromImages (Array.vector imgs))
                          else NONE
                        end
                      fun inDom m = Option.isSome (matToBlockPerm m)
                    in
                      buildPermQuotient (C2Imprimitive, "C2_Perm(" ^ Int.toString nBlocks ^ ")",
                                         nBlocks, inDom, matToBlockPerm, rng2)
                    end
                | NONE =>
                    (* ---- Step 3: C3 Semilinear ---- *)
                    let val (c3Opt, rng3) = findC3Semilinear bdg ctx (rng2, deg, gens) in
                      case c3Opt of
                        SOME {extDegree = e, fieldGen = fGen} =>
                          let
                            val fPows =
                              let
                                fun build (j, cur, acc) =
                                  if j >= e then Vector.fromList (List.rev acc)
                                  else build (j + 1, MatCtx.mul r (cur, fGen), cur :: acc)
                              in
                                build (0, idM, [])
                              end
                            (* Frobenius conjugates of F: F^(q^k) for k = 0 .. e-1 *)
                            val fFrobs =
                              let
                                fun build (j, cur, acc) =
                                  if j >= e then Vector.fromList (List.rev acc)
                                  else build (j + 1, #pow gCtx (cur, q), cur :: acc)
                              in
                                build (0, fGen, [])
                              end
                            fun galoisIdxOpt (m : 'a MatCtx.mat) : IntInf.int option =
                              let
                                val mInv = invMatOrFail fctx ("CompTree.C3", m)
                                val conjF = MatCtx.mul r (MatCtx.mul r (mInv, fGen), m)
                                fun scan j =
                                  if j >= e then NONE
                                  else if matEqual r (conjF, Vector.sub (fFrobs, j)) then SOME (IntInf.fromInt j)
                                  else scan (j + 1)
                              in
                                scan 0
                              end
                            val hasNonTrivGalois =
                              Vector.exists (fn g =>
                                case galoisIdxOpt g of SOME k => k <> zeroI | NONE => false) origGens
                          in
                            if hasNonTrivGalois then
                              buildCyclicQuotient (C3Semilinear, "C3_Gal(" ^ Int.toString e ^ ")",
                                                   IntInf.fromInt e,
                                                   fn m => Option.isSome (galoisIdxOpt m),
                                                   galoisIdxOpt, rng3)
                            else if e = deg then
                              (* 1D over F_{q^d} (Singer subgroup): build extension field and cyclic leaf! *)
                              let
                                val minP = MatCtx.minPoly fctx fGen
                                val extCtx = buildExtFieldCtx (ctx, minP)
                                val extR = #ring (#field extCtx)
                                val extOrdM1 = IntInf.- (#order extCtx, oneI)
                                val prim = #primRoot extCtx
                                fun toExp m =
                                  case expressInFieldAlg fctx (deg, e, fPows, m) of
                                    NONE => NONE
                                  | SOME poly =>
                                      let val normP = PolyCtx.normalize r poly in
                                        if #isZero extR normP then NONE
                                        else ffDlog extCtx (prim, normP, extOrdM1)
                                      end
                              in
                                (mkCyclicLeaf (fctx, deg, origGens, C3Semilinear,
                                               "C3_Singer(q^" ^ Int.toString e ^ ")",
                                               extOrdM1, toExp),
                                 rng3)
                              end
                            else
                              (* Linear over F_{q^e} with strictly smaller dimension d' = deg / e *)
                              let
                                val d' = deg div e
                                val minP = MatCtx.minPoly fctx fGen
                                val extCtx = buildExtFieldCtx (ctx, minP)
                                val extFctx = #field extCtx
                                (* Build an F_{q^e}-basis v_0, ..., v_{d'-1} of V *)
                                fun pickLBasis (coord, chosenRev, spanRows) =
                                  if List.length chosenRev >= d' orelse coord >= deg then
                                    Vector.fromList (List.rev chosenRev)
                                  else
                                    let
                                      val v = unitVec r (deg, coord)
                                      val candMat = Vector.fromList (v :: spanRows)
                                    in
                                      if MatCtx.rank fctx candMat > List.length spanRows then
                                        let
                                          val orbitV = List.tabulate (e, fn j =>
                                            MatGroup.actRow r (v, Vector.sub (fPows, j)))
                                        in
                                          pickLBasis (coord + 1, v :: chosenRev, orbitV @ spanRows)
                                        end
                                      else pickLBasis (coord + 1, chosenRev, spanRows)
                                    end
                                val lBasis = pickLBasis (0, [], [])
                                (* Change-of-basis matrix P whose (i*e + t)-th row is lBasis[i] * F^t *)
                                val pMat =
                                  Vector.tabulate (deg, fn idx =>
                                    MatGroup.actRow r (Vector.sub (lBasis, idx div e), Vector.sub (fPows, idx mod e)))
                                val pInv = invMatOrFail fctx ("CompTree.C3.embed", pMat)
                                fun toExtMatOpt (m : 'a MatCtx.mat) : 'a PolyCtx.poly MatCtx.mat option =
                                  (* Check m commutes with fGen *)
                                  if not (matEqual r (MatCtx.mul r (m, fGen), MatCtx.mul r (fGen, m))) then NONE
                                  else
                                    let
                                      val coords =
                                        Vector.tabulate (d', fn i =>
                                          let
                                            val img = MatGroup.actRow r (Vector.sub (lBasis, i), m)
                                            val cVec = MatGroup.actRow r (img, pInv)
                                          in
                                            Vector.tabulate (d', fn j =>
                                              PolyCtx.normalize r
                                                (Vector.tabulate (e, fn t => Vector.sub (cVec, j * e + t))))
                                          end)
                                    in
                                      SOME coords
                                    end
                                val extGens =
                                  List.tabulate (ng, fn i =>
                                    case toExtMatOpt (Vector.sub (origGens, i)) of
                                      SOME em => em
                                    | NONE => idMat (#ring extFctx) d')
                                (* Convert extCtx matrices to monomorphic FiniteField.elt over F_{p^(degCtx * e)} *)
                                val ffExt = FiniteField.init (p, #degree ctx * e)
                                val ffExtCtx = FiniteField.finiteFieldCtx ffExt
                                val ffExtR = #ring (#field ffExtCtx)
                                val ffPrim = #primRoot ffExtCtx
                                val ffMinP = FiniteField.minPoly (ffExt, ffPrim)
                                val extR = #ring extFctx
                                val extOrdM1 = IntInf.- (#order extCtx, oneI)
                                val liftedMinP = Vector.map (#fromInt extR) ffMinP
                                val rootsInExt = PolyCtx.rootsFiniteField extCtx liftedMinP
                              in
                                case rootsInExt of
                                  [] => buildSmallLeaf rng3
                                | (isoGen, _) :: _ =>
                                    let
                                      fun polyToFFOpt (x : 'a PolyCtx.poly) : FiniteField.elt option =
                                        if #isZero extR x then SOME (#zero ffExtR)
                                        else
                                          case ffDlog extCtx (isoGen, x, extOrdM1) of
                                            NONE => NONE
                                          | SOME k => SOME (RingCtx.pow ffExtR (ffPrim, k))
                                      fun extMatToFFOpt (em : 'a PolyCtx.poly MatCtx.mat) : FiniteField.elt MatCtx.mat option =
                                        let
                                          val rows = Array.array (d', Vector.fromList [])
                                          fun doRow i =
                                            if i >= d' then true
                                            else
                                              let
                                                val row = Vector.sub (em, i)
                                                val out = Array.array (d', #zero ffExtR)
                                                fun doCol j =
                                                  if j >= d' then true
                                                  else
                                                    case polyToFFOpt (Vector.sub (row, j)) of
                                                      NONE => false
                                                    | SOME fx => (Array.update (out, j, fx); doCol (j + 1))
                                              in
                                                if doCol 0 then (Array.update (rows, i, Array.vector out); doRow (i + 1))
                                                else false
                                              end
                                        in
                                          if doRow 0 then SOME (Array.vector rows) else NONE
                                        end
                                      fun toFFMatOpt m =
                                        case toExtMatOpt m of
                                          NONE => NONE
                                        | SOME em => extMatToFFOpt em
                                      val ffGens =
                                        List.map
                                          (fn em =>
                                            case extMatToFFOpt em of
                                              SOME fm => fm
                                            | NONE => idMat ffExtR d')
                                          extGens
                                      val (subNode, rng4) = recurseFF bdg ffExtCtx mode (curDepth + 1, d', ffGens, rng3)
                                      fun toSlp m =
                                        if not (isValidMatrix (fctx, deg, m)) then NONE
                                        else
                                          case toFFMatOpt m of
                                            NONE => NONE
                                          | SOME fm =>
                                              (case #toSlp subNode fm of
                                                 NONE => NONE
                                               | SOME w =>
                                                   if matEqual r (SlpGroup.evaluate gCtx (w, origGens), m) then SOME w
                                                   else NONE)
                                      fun sample gr =
                                        let val (fm, gr') = #sample subNode gr in
                                          case #toSlp subNode fm of
                                            SOME w => (SlpGroup.evaluate gCtx (w, origGens), gr')
                                          | NONE => (idM, gr')
                                        end
                                    in
                                      ({degree = deg,
                                        gens = origGens,
                                        classKind = C3Semilinear,
                                        order = #order subNode,
                                        depth = 1 + #depth subNode,
                                        leaves = #leaves subNode,
                                        toSlp = toSlp,
                                        sample = sample,
                                        verifyNode = fn b =>
                                          #verifyNode subNode b
                                          andalso Vector.all (fn g => Option.isSome (toSlp g)) origGens},
                                       rng4)
                                    end
                              end
                          end
                      | NONE =>
                          (* ---- Step 4: C5 Subfield ---- *)
                          let val (c5Opt, rng4) = findC5Subfield bdg ctx (rng3, deg, gens) in
                            case c5Opt of
                              SOME {subDegree = s, conjMat = uMat} =>
                                let
                                  val uInv = invMatOrFail fctx ("CompTree.C5", uMat)
                                  fun sigma x = #frobenius ctx (x, s)
                                  val qm1 = IntInf.- (q, oneI)
                                  val w = #primRoot ctx
                                  (* Check scalar factor sigma(u*m*u^-1) * (u*m*u^-1)^-1 = (sigma(lam)/lam) * I *)
                                  fun scalRatioOpt (m : 'a MatCtx.mat) : IntInf.int option =
                                    let
                                      val cm = MatCtx.mul r (MatCtx.mul r (uMat, m), uInv)
                                      val cmInv = invMatOrFail fctx ("CompTree.C5", cm)
                                      val prod = MatCtx.mul r (mapMat sigma cm, cmInv)
                                      val c0 = Vector.sub (Vector.sub (prod, 0), 0)
                                    in
                                      if matEqual r (prod, scaleMat r (c0, idM)) then
                                        ffDlog ctx (w, c0, qm1)
                                      else NONE
                                    end
                                  val hasExtScalars =
                                    Vector.exists (fn g =>
                                      case scalRatioOpt g of SOME k => k <> zeroI | NONE => false) origGens
                                in
                                  if hasExtScalars then
                                    buildCyclicQuotient (C5Subfield, "C5_Scal", qm1,
                                                         fn m => Option.isSome (scalRatioOpt m),
                                                         scalRatioOpt, rng4)
                                  else
                                    (* Strictly over subfield F_{p^s}: embed into FiniteField.init(p, s)! *)
                                    let
                                      val subFF = FiniteField.init (p, s)
                                      val subCtx = FiniteField.finiteFieldCtx subFF
                                      val subR = #ring (#field subCtx)
                                      val qSub = #order subCtx
                                      val subOrdM1 = IntInf.- (qSub, oneI)
                                      val normExp = IntInf.quot (qm1, subOrdM1)
                                      (* Generator of F_{p^s}^* inside ctx is w^normExp; align with subCtx primRoot! *)
                                      val wSubInBig = RingCtx.pow r (w, normExp)
                                      val wSubPrim = #primRoot subCtx
                                      (* Match minimal polynomials over F_p so map is a true field isomorphism! *)
                                      val subMinPoly = FiniteField.minPoly (subFF, wSubPrim)
                                      (* Find root of subMinPoly among powers of wSubInBig in ctx *)
                                      fun evalIntPolyInBig (cs : IntInf.int vector, x : 'a) : 'a =
                                        let
                                          val len = Vector.length cs
                                          fun go (i, acc) =
                                            if i < 0 then acc
                                            else go (i - 1, #add r (#mul r (acc, x), #fromInt r (Vector.sub (cs, i))))
                                        in
                                          go (len - 1, #zero r)
                                        end
                                      val qSubInt = IntInf.toInt subOrdM1
                                      fun findIsoGen (k, cur) =
                                        if k > qSubInt then NONE
                                        else if #isZero r (evalIntPolyInBig (subMinPoly, cur)) then SOME cur
                                        else findIsoGen (k + 1, #mul r (cur, wSubInBig))
                                    in
                                      case findIsoGen (1, wSubInBig) of
                                        NONE => buildSmallLeaf rng4
                                      | SOME isoGen =>
                                          let
                                            (* Build exact lookup table from subfield element in ctx -> FiniteField.elt *)
                                            fun toSubElemOpt (x : 'a) : FiniteField.elt option =
                                              if #isZero r x then SOME (#zero subR)
                                              else if not (#equal r (sigma x, x)) then NONE
                                              else
                                                case ffDlog ctx (isoGen, x, subOrdM1) of
                                                  NONE => NONE
                                                | SOME k => SOME (RingCtx.pow subR (wSubPrim, k))
                                            fun toSubMatOpt (m : 'a MatCtx.mat) : FiniteField.elt MatCtx.mat option =
                                              let
                                                val cm = MatCtx.mul r (MatCtx.mul r (uMat, m), uInv)
                                                val rows = Array.array (deg, Vector.fromList [])
                                                fun doRow i =
                                                  if i >= deg then true
                                                  else
                                                    let
                                                      val row = Vector.sub (cm, i)
                                                      val out = Array.array (deg, #zero subR)
                                                      fun doCol j =
                                                        if j >= deg then true
                                                        else
                                                          case toSubElemOpt (Vector.sub (row, j)) of
                                                            NONE => false
                                                          | SOME sx => (Array.update (out, j, sx); doCol (j + 1))
                                                    in
                                                      if doCol 0 then (Array.update (rows, i, Array.vector out); doRow (i + 1))
                                                      else false
                                                    end
                                              in
                                                if doRow 0 then SOME (Array.vector rows) else NONE
                                              end
                                            val subGens =
                                              List.tabulate (ng, fn i =>
                                                case toSubMatOpt (Vector.sub (origGens, i)) of
                                                  SOME sm => sm
                                                | NONE => idMat subR deg)
                                            val (subNode, rng5) = recurseFF bdg subCtx mode (curDepth + 1, deg, subGens, rng4)
                                            fun toSlp m =
                                              if not (isValidMatrix (fctx, deg, m)) then NONE
                                              else
                                                case toSubMatOpt m of
                                                  NONE => NONE
                                                | SOME sm =>
                                                    (case #toSlp subNode sm of
                                                       NONE => NONE
                                                     | SOME w =>
                                                         if matEqual r (SlpGroup.evaluate gCtx (w, origGens), m) then SOME w
                                                         else NONE)
                                            fun sample gr =
                                              let val (sm, gr') = #sample subNode gr in
                                                case #toSlp subNode sm of
                                                  SOME w => (SlpGroup.evaluate gCtx (w, origGens), gr')
                                                | NONE => (idM, gr')
                                              end
                                          in
                                            ({degree = deg,
                                              gens = origGens,
                                              classKind = C5Subfield,
                                              order = #order subNode,
                                              depth = 1 + #depth subNode,
                                              leaves = #leaves subNode,
                                              toSlp = toSlp,
                                              sample = sample,
                                              verifyNode = fn b =>
                                                #verifyNode subNode b
                                                andalso Vector.all (fn g => Option.isSome (toSlp g)) origGens},
                                             rng5)
                                          end
                                    end
                                end
                            | NONE =>
                                (* ---- Step 5: C8 Classical / Determinant / Spinor / Dickson ---- *)
                                let
                                  val (recOpt, rng5) = recogniseClassical bdg ctx (rng4, deg, gens)
                                in
                                  case recOpt of
                                    SOME recC =>
                                      let
                                        val stdGens = #stdGens recC
                                        val toSlp = #toSlp recC
                                        val grpOrd = #order recC
                                        val bbg = BlackBoxGroup.make (gCtx, gens)
                                        val opts : BlackBoxGroup.pr_opts = {slots = Int.max (8, ng + 2), scrambleSteps = 20, trackSlp = false}
                                        val (initPr, rng6) = BlackBoxGroup.initRandomProcess opts (bbg, rng5)
                                        fun sample gr =
                                          let val (x, _, gr') = BlackBoxGroup.random (initPr, gr) in
                                            (x, gr')
                                          end
                                        val leaf = {
                                          name = classicalName (#kind recC, #degree recC, #fieldOrder recC),
                                          order = grpOrd,
                                          classKind = C8Classical
                                        }
                                        fun verifyNode _ =
                                          Vector.all (fn g => Option.isSome (toSlp g)) origGens
                                          andalso List.all (fn sg => Option.isSome (toSlp sg)) stdGens
                                      in
                                        ({degree = deg,
                                          gens = origGens,
                                          classKind = C8Classical,
                                          order = grpOrd,
                                          depth = 0,
                                          leaves = [leaf],
                                          toSlp = toSlp,
                                          sample = sample,
                                          verifyNode = verifyNode},
                                         rng6)
                                      end
                                  | NONE =>
                                      let
                                        (* Check determinant / spinor / Dickson split first! *)
                                        val qm1 = IntInf.- (q, oneI)
                                        val w = #primRoot ctx
                                        val hasNonDetOne =
                                          Vector.exists (fn g => not (#equal r (MatCtx.det fctx g, #one r))) origGens
                                      in
                                        if hasNonDetOne then
                                          buildCyclicQuotient
                                            (C8Classical, "Det", qm1,
                                             fn _ => true,
                                             fn m => ffDlog ctx (w, MatCtx.det fctx m, qm1),
                                             rng5)
                                        else
                                          let val (formOpt, rng6) = findC8Form bdg ctx (rng5, deg, gens) in
                                            case formOpt of
                                              SOME {kind = ClassicOmegaPlus, form} =>
                                                if isChar2 andalso Vector.exists (fn g => dicksonInvariantChar2 fctx g <> 0) origGens then
                                                  buildCyclicQuotient
                                                    (C8Classical, "Dickson", twoI,
                                                     fn _ => true,
                                                     fn m => SOME (IntInf.fromInt (dicksonInvariantChar2 fctx m)),
                                                     rng6)
                                                else if not isChar2 andalso Vector.exists (fn g => not (hasSquareSpinorNorm ctx (form, g))) origGens then
                                                  buildCyclicQuotient
                                                    (C8Classical, "Spinor", twoI,
                                                     fn _ => true,
                                                     fn m => SOME (if hasSquareSpinorNorm ctx (form, m) then zeroI else oneI),
                                                     rng6)
                                                else buildSmallLeaf rng6
                                            | SOME {kind = ClassicOmegaMinus, form} =>
                                                if isChar2 andalso Vector.exists (fn g => dicksonInvariantChar2 fctx g <> 0) origGens then
                                                  buildCyclicQuotient
                                                    (C8Classical, "Dickson", twoI,
                                                     fn _ => true,
                                                     fn m => SOME (IntInf.fromInt (dicksonInvariantChar2 fctx m)),
                                                     rng6)
                                                else if not isChar2 andalso Vector.exists (fn g => not (hasSquareSpinorNorm ctx (form, g))) origGens then
                                                  buildCyclicQuotient
                                                    (C8Classical, "Spinor", twoI,
                                                     fn _ => true,
                                                     fn m => SOME (if hasSquareSpinorNorm ctx (form, m) then zeroI else oneI),
                                                     rng6)
                                                else buildSmallLeaf rng6
                                            | SOME {kind = ClassicOmegaZero, form} =>
                                                if not isChar2 andalso Vector.exists (fn g => not (hasSquareSpinorNorm ctx (form, g))) origGens then
                                                  buildCyclicQuotient
                                                    (C8Classical, "Spinor", twoI,
                                                     fn _ => true,
                                                     fn m => SOME (if hasSquareSpinorNorm ctx (form, m) then zeroI else oneI),
                                                     rng6)
                                                else buildSmallLeaf rng6
                                            | _ =>
                                                (* ---- Step 6: C4 Tensor Product ---- *)
                                                let val (c4Opt, rng7) = findC4Tensor bdg ctx (rng6, deg, gens) in
                                                  case c4Opt of
                                                    SOME {dimA, dimB, basis = pMat} =>
                                                      let
                                                        val pInv = invMatOrFail fctx ("CompTree.C4", pMat)
                                                        val projCount = IntInf.quot (IntInf.- (powInf (q, dimA), oneI), IntInf.- (q, oneI))
                                                      in
                                                        if IntInf.<= (projCount, IntInf.fromInt (Int.min (512, #maxCosets bdg))) then
                                                          (* Projective action of A factor on P^{dimA - 1}(F_q) *)
                                                          let
                                                            fun normProjVec (v : 'a vector) : 'a vector =
                                                              let
                                                                fun findNz i =
                                                                  if i >= dimA then NONE
                                                                  else if not (#isZero r (Vector.sub (v, i))) then SOME (Vector.sub (v, i))
                                                                  else findNz (i + 1)
                                                              in
                                                                case findNz 0 of
                                                                  NONE => v
                                                                | SOME lead =>
                                                                    let val invL = #inv fctx lead in
                                                                      Vector.map (fn x => #mul r (invL, x)) v
                                                                    end
                                                              end
                                                            (* Enumerate projective orbit of e_0 under A_g *)
                                                            val aGens =
                                                              List.mapPartial
                                                                (fn g =>
                                                                  Option.map #1 (factorKronecker fctx (dimA, dimB, MatCtx.mul r (MatCtx.mul r (pMat, g), pInv))))
                                                                gens
                                                            val aGensAndInvs =
                                                              List.foldr (fn (ag, acc) => ag :: invMatOrFail fctx ("CompTree.C4", ag) :: acc) [] aGens
                                                            val cmpV = vecCompare r
                                                            fun spinProj (seeds, seen, ptsRev, cnt) =
                                                              case seeds of
                                                                [] => (seen, Vector.fromList (List.rev ptsRev), cnt)
                                                              | s0 :: restSeeds =>
                                                                  let val ns = normProjVec s0 in
                                                                    case avlFind cmpV (seen, ns) of
                                                                      SOME _ => spinProj (restSeeds, seen, ptsRev, cnt)
                                                                    | NONE =>
                                                                        let
                                                                          fun bfs (front, back, sn, pr, c) =
                                                                            case (front, back) of
                                                                              ([], []) => (sn, pr, c)
                                                                            | ([], _) => bfs (List.rev back, [], sn, pr, c)
                                                                            | (u :: rs, _) =>
                                                                                let
                                                                                  fun step ([], bk, s1, p1, c1) = bfs (rs, bk, s1, p1, c1)
                                                                                    | step (ag :: ags, bk, s1, p1, c1) =
                                                                                        let val w = normProjVec (MatGroup.actRow r (u, ag)) in
                                                                                          case avlFind cmpV (s1, w) of
                                                                                            SOME _ => step (ags, bk, s1, p1, c1)
                                                                                          | NONE =>
                                                                                              step (ags, w :: bk, avlInsert cmpV (s1, w, c1), w :: p1, c1 + 1)
                                                                                        end
                                                                                in
                                                                                  step (aGensAndInvs, back, sn, pr, c)
                                                                                end
                                                                          val (sn', pr', c') = bfs ([ns], [], avlInsert cmpV (seen, ns, cnt), ns :: ptsRev, cnt + 1)
                                                                        in
                                                                          spinProj (restSeeds, sn', pr', c')
                                                                        end
                                                                  end
                                                            val initSeeds = List.tabulate (dimA, fn i => unitVec r (dimA, i))
                                                            val (ptMap, ptsVec, numPts) = spinProj (initSeeds, Leaf, [], 0)
                                                            fun matToProjPerm m =
                                                              case factorKronecker fctx (dimA, dimB, MatCtx.mul r (MatCtx.mul r (pMat, m), pInv)) of
                                                                NONE => NONE
                                                              | SOME (aMat, _) =>
                                                                  let
                                                                    val imgs = Array.array (numPts, 0)
                                                                    val used = Array.array (numPts, false)
                                                                    fun fill i =
                                                                      if i >= numPts then true
                                                                      else
                                                                        let val img = normProjVec (MatGroup.actRow r (Vector.sub (ptsVec, i), aMat)) in
                                                                          case avlFind cmpV (ptMap, img) of
                                                                            NONE => false
                                                                          | SOME j =>
                                                                              if Array.sub (used, j) then false
                                                                              else (Array.update (used, j, true); Array.update (imgs, i, j + 1); fill (i + 1))
                                                                        end
                                                                  in
                                                                    if fill 0 then SOME (Perm.fromImages (Array.vector imgs)) else NONE
                                                                  end
                                                          in
                                                            buildPermQuotient (C4TensorProduct, "C4_Proj(" ^ Int.toString dimA ^ ")",
                                                                               numPts, fn m => Option.isSome (matToProjPerm m),
                                                                               matToProjPerm, rng7)
                                                          end
                                                        else buildSmallLeaf rng7
                                                      end
                                                  | NONE => buildSmallLeaf rng7
                                                end
                                          end
                                      end
                                end
                          end
                    end
              end
        end
    end

  (* ---- Public API ---- *)

  fun buildFF (bdg : budget) (ctx : FiniteField.elt RingCtx.finite_field_ctx) (mode : MathError.rand_mode)
      (args : int * int * FiniteField.elt MatCtx.mat list * Random.gen)
      : FiniteField.elt node * Random.gen =
    buildGeneric buildFF bdg ctx mode args

  fun build (bdg : budget) (ctx : 'a RingCtx.finite_field_ctx) (mode : MathError.rand_mode)
      (deg : int, gens : 'a MatCtx.mat list, rng : Random.gen)
      : 'a node MathError.verified * Random.gen =
    let
      val (tree, rng') = buildGeneric buildFF bdg ctx mode (0, deg, gens, rng)
      val prov =
        case mode of
          MathError.MonteCarlo _ => MathError.Probable
        | MathError.LasVegas =>
            if #verifyNode tree bdg then MathError.Proven
            else MathError.Probable
    in
      ({value = tree, provenance = prov}, rng')
    end

  fun verify (bdg : budget) (_ : 'a RingCtx.finite_field_ctx) (tree : 'a node) : bool =
    #verifyNode tree bdg

  fun order (tree : 'a node) : IntInf.int = #order tree

  fun depth (tree : 'a node) : int = #depth tree

  fun reductionClass (tree : 'a node) : aschbacher_class = #classKind tree

  fun leafFactors (tree : 'a node) : leaf_summary list = #leaves tree

  fun elementToSlp (tree : 'a node, m : 'a MatCtx.mat) : slp option = #toSlp tree m

  fun member (tree : 'a node, m : 'a MatCtx.mat) : bool = Option.isSome (#toSlp tree m)

  fun randomElement (tree : 'a node, rng : Random.gen) : 'a MatCtx.mat * Random.gen =
    #sample tree rng
end
