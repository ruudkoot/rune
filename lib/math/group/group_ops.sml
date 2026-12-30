(* Generic right-action group operations over `RingCtx.group_ctx` (`H64`) and
   general homomorphism bridges for `AbelianGroup` (`H77`).

   Implements: GROUP_OPS *)
structure GroupOps :> GROUP_OPS =
struct
  type budget = GroupBudget.t

  type 'g subgroup_witness = {
    gens : 'g list,
    orderOpt : IntInf.int option
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1

  (* ---- Polymorphic persistent AVL map parameterized by runtime comparator ---- *)

  datatype ('k, 'v) avl =
      Leaf
    | Node of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun height Leaf = 0
    | height (Node (h, _, _, _, _)) = h

  fun mkNode (k, v, l, r) =
    let
      val hl = height l
      val hr = height r
      val h = (if hl > hr then hl else hr) + 1
    in
      Node (h, k, v, l, r)
    end

  fun rotRight (Node (_, k, v, Node (_, lk, lv, ll, lr), r)) =
        mkNode (lk, lv, ll, mkNode (k, v, lr, r))
    | rotRight t = t

  fun rotLeft (Node (_, k, v, l, Node (_, rk, rv, rl, rr))) =
        mkNode (rk, rv, mkNode (k, v, l, rl), rr)
    | rotLeft t = t

  fun balance (k, v, l, r) =
    let
      val hl = height l
      val hr = height r
    in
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
      else
        mkNode (k, v, l, r)
    end

  fun avlFind (cmp : 'k * 'k -> order) (t : ('k, 'v) avl, key : 'k) : 'v option =
    case t of
      Leaf => NONE
    | Node (_, k, v, l, r) =>
        case cmp (key, k) of
          EQUAL => SOME v
        | LESS => avlFind cmp (l, key)
        | GREATER => avlFind cmp (r, key)

  fun avlInsertKeepFirst (cmp : 'k * 'k -> order) (t : ('k, 'v) avl, key : 'k, value : 'v) : ('k, 'v) avl * bool =
    case t of
      Leaf => (Node (1, key, value, Leaf, Leaf), true)
    | Node (_, k, v, l, r) =>
        case cmp (key, k) of
          EQUAL => (t, false)
        | LESS =>
            let val (l', added) = avlInsertKeepFirst cmp (l, key, value) in
              if added then (balance (k, v, l', r), true) else (t, false)
            end
        | GREATER =>
            let val (r', added) = avlInsertKeepFirst cmp (r, key, value) in
              if added then (balance (k, v, l, r'), true) else (t, false)
            end

  fun avlKeys (t : ('k, 'v) avl) : 'k list =
    let
      fun go (Leaf, acc) = acc
        | go (Node (_, k, _, l, r), acc) = go (l, k :: go (r, acc))
    in
      go (t, [])
    end

  fun powInf (b : IntInf.int, e : int) : IntInf.int =
    let
      fun go (base, exp, acc) =
        if exp <= 0 then acc
        else if exp mod 2 = 1 then go (IntInf.* (base, base), exp div 2, IntInf.* (acc, base))
        else go (IntInf.* (base, base), exp div 2, acc)
    in
      go (b, e, oneI)
    end

  fun isqrtInt (n : int) : int =
    if n <= 0 then 0
    else
      let
        fun go x =
          let val x' = (x + n div x) div 2 in
            if x' >= x then x else go x'
          end
      in
        go n
      end

  (* ---- Right-action generic group arithmetic (`H64`) ---- *)

  fun conjugate (ctx : 'g RingCtx.group_ctx) (x : 'g, g : 'g) : 'g =
    #mul ctx (#mul ctx (#inv ctx g, x), g)

  fun commutator (ctx : 'g RingCtx.group_ctx) (x : 'g, y : 'g) : 'g =
    #mul ctx (#mul ctx (#inv ctx x, #inv ctx y), #mul ctx (x, y))

  fun commutatorList (ctx : 'g RingCtx.group_ctx) (xs : 'g list) : 'g =
    case xs of
      a :: b :: rest =>
        List.foldl (fn (z, acc) => commutator ctx (acc, z)) (commutator ctx (a, b)) rest
    | _ =>
        MathError.raiseError
          (MathError.Domain, "GroupOps.commutatorList",
           "commutatorList requires at least two elements")

  fun prod (ctx : 'g RingCtx.group_ctx) (xs : 'g list) : 'g =
    List.foldl (fn (x, acc) => #mul ctx (acc, x)) (#identity ctx) xs

  fun evalWord (ctx : 'g RingCtx.group_ctx) (gens : 'g vector, word : int vector) : 'g =
    let
      val ng = Vector.length gens
      val nw = Vector.length word
      fun step (i : int, acc : 'g) : 'g =
        if i >= nw then acc
        else
          let
            val w = Vector.sub (word, i)
          in
            if w = 0 then
              MathError.raiseError
                (MathError.Domain, "GroupOps.evalWord", "word entry 0 is invalid (1-based indexing)")
            else if w > 0 then
              if w > ng then
                MathError.raiseError
                  (MathError.Domain, "GroupOps.evalWord",
                   "generator index " ^ Int.toString w ^ " exceeds rank " ^ Int.toString ng)
              else
                step (i + 1, #mul ctx (acc, Vector.sub (gens, w - 1)))
            else
              let val idx = ~w in
                if idx > ng then
                  MathError.raiseError
                    (MathError.Domain, "GroupOps.evalWord",
                     "inverse generator index " ^ Int.toString w ^ " exceeds rank " ^ Int.toString ng)
                else
                  step (i + 1, #mul ctx (acc, #inv ctx (Vector.sub (gens, idx - 1))))
              end
          end
    in
      step (0, #identity ctx)
    end

  fun elemOrderFactored (ctx : 'g RingCtx.group_ctx) (x : 'g, factors : (IntInf.int * int) list) : IntInf.int =
    let
      fun validateAndProd ([], acc) = acc
        | validateAndProd ((p, e) :: rest, acc) =
            if IntInf.< (p, IntInf.fromInt 2) orelse e < 0 then
              MathError.raiseError
                (MathError.Domain, "GroupOps.elemOrderFactored",
                 "invalid prime-power factor")
            else if e = 0 then
              validateAndProd (rest, acc)
            else
              validateAndProd (rest, IntInf.* (acc, powInf (p, e)))
      val mult = validateAndProd (factors, oneI)
    in
      if not (#isIdentity ctx (#pow ctx (x, mult))) then
        MathError.raiseError
          (MathError.Domain, "GroupOps.elemOrderFactored",
           "supplied factored multiple does not annihilate element")
      else if #isIdentity ctx x then
        oneI
      else
        let
          fun stripPrime ((p, e), ord) =
            if e <= 0 then ord
            else
              let
                val pe = powInf (p, e)
                val q = IntInf.quot (ord, pe)
                val y0 = #pow ctx (x, q)
                fun climb (y, curOrd, steps) =
                  if #isIdentity ctx y orelse steps >= e then curOrd
                  else climb (#pow ctx (y, p), IntInf.* (curOrd, p), steps + 1)
              in
                climb (y0, q, 0)
              end
        in
          List.foldl stripPrime mult factors
        end
    end

  fun elemOrderWithMultiple (ctx : 'g RingCtx.group_ctx) (x : 'g, mult : IntInf.int) : IntInf.int =
    if IntInf.<= (mult, zeroI) then
      MathError.raiseError
        (MathError.Domain, "GroupOps.elemOrderWithMultiple",
         "order multiple must be positive")
    else if not (#isIdentity ctx (#pow ctx (x, mult))) then
      MathError.raiseError
        (MathError.Domain, "GroupOps.elemOrderWithMultiple",
         "element raised to multiple is not the identity")
    else if #isIdentity ctx x then
      oneI
    else
      let
        val facs = #factors (FactorInt.factorInt mult)
      in
        elemOrderFactored ctx (x, facs)
      end

  fun elemOrder (bdg : budget) (ctx : 'g RingCtx.group_ctx) (x : 'g) : IntInf.int option =
    if #isIdentity ctx x then SOME oneI
    else
      case #orderOpt ctx of
        SOME ord =>
          if IntInf.> (ord, zeroI) then SOME (elemOrderWithMultiple ctx (x, ord))
          else NONE
      | NONE =>
          let
            val limit = Int.min (#maxCosets bdg, #maxIters (#math bdg))
          in
            if limit <= 0 then NONE
            else
              let
                val m = isqrtInt limit + 1
                val cmp = #compare ctx
                (* Baby steps: x^0, x^1, ..., x^(m-1) *)
                fun baby (j : int, cur : 'g, tbl : ('g, int) avl) : (IntInf.int option * ('g, int) avl * 'g) =
                  if j >= m then (NONE, tbl, cur)
                  else if j > 0 andalso #isIdentity ctx cur then (SOME (IntInf.fromInt j), tbl, cur)
                  else
                    let val (tbl', _) = avlInsertKeepFirst cmp (tbl, cur, j) in
                      baby (j + 1, #mul ctx (cur, x), tbl')
                    end
                val (earlyOpt, babyTbl, xm) = baby (0, #identity ctx, Leaf)
              in
                case earlyOpt of
                  SOME ord => SOME ord
                | NONE =>
                    let
                      val limitInf = IntInf.fromInt limit
                      val mInf = IntInf.fromInt m
                      (* Giant steps: x^(i*m) for i = 1..m *)
                      fun giant (i : int, cur : 'g) : IntInf.int option =
                        if i > m then NONE
                        else
                          case avlFind cmp (babyTbl, cur) of
                            SOME j =>
                              let val cand = IntInf.- (IntInf.* (IntInf.fromInt i, mInf), IntInf.fromInt j) in
                                if IntInf.<= (cand, limitInf) then SOME cand else NONE
                              end
                          | NONE =>
                              giant (i + 1, #mul ctx (cur, xm))
                    in
                      giant (1, xm)
                    end
              end
          end

  fun closure (bdg : budget) (ctx : 'g RingCtx.group_ctx) (gens : 'g list)
      : ('g list, 'g list) MathError.decision =
    let
      val limit = #maxCosets bdg
      val cmp = #compare ctx
      val allGens =
        let
          fun addGen (g, acc) =
            if #isIdentity ctx g then acc
            else
              let val gi = #inv ctx g in
                if #equal ctx (g, gi) then g :: acc
                else g :: gi :: acc
              end
        in
          List.foldl addGen [] gens
        end
    in
      if limit < 1 then
        MathError.Undetermined {reason = "closure budget maxCosets < 1", partial = []}
      else
        let
          val id = #identity ctx
          val (initSet, _) = avlInsertKeepFirst cmp (Leaf, id, ())
          fun bfs (front : 'g list, back : 'g list, seen : ('g, unit) avl, count : int)
              : ('g list, 'g list) MathError.decision =
            case (front, back) of
              ([], []) => MathError.Decided (avlKeys seen)
            | ([], _) => bfs (List.rev back, [], seen, count)
            | (cur :: rest, _) =>
                let
                  fun expand ([], bk, sn, cnt) = bfs (rest, bk, sn, cnt)
                    | expand (g :: gs, bk, sn, cnt) =
                        let
                          val nxt = #mul ctx (cur, g)
                          val (sn', added) = avlInsertKeepFirst cmp (sn, nxt, ())
                        in
                          if not added then expand (gs, bk, sn, cnt)
                          else if cnt + 1 > limit then
                            MathError.Undetermined
                              {reason = "closure exceeded maxCosets budget (" ^ Int.toString limit ^ ")",
                               partial = avlKeys sn}
                          else
                            expand (gs, nxt :: bk, sn', cnt + 1)
                        end
                in
                  expand (allGens, back, seen, count)
                end
        in
          bfs ([id], [], initSet, 1)
        end
    end

  fun orbit (bdg : budget) (act : 'pt * 'g -> 'pt, cmp : 'pt * 'pt -> order)
      (gens : 'g list, pt : 'pt) : ('pt list, 'pt list) MathError.decision =
    let
      val limit = #maxCosets bdg
    in
      if limit < 1 then
        MathError.Undetermined {reason = "orbit budget maxCosets < 1", partial = []}
      else
        let
          val (initSet, _) = avlInsertKeepFirst cmp (Leaf, pt, ())
          fun bfs (front : 'pt list, back : 'pt list, seen : ('pt, unit) avl, count : int)
              : ('pt list, 'pt list) MathError.decision =
            case (front, back) of
              ([], []) => MathError.Decided (avlKeys seen)
            | ([], _) => bfs (List.rev back, [], seen, count)
            | (cur :: rest, _) =>
                let
                  fun expand ([], bk, sn, cnt) = bfs (rest, bk, sn, cnt)
                    | expand (g :: gs, bk, sn, cnt) =
                        let
                          val nxt = act (cur, g)
                          val (sn', added) = avlInsertKeepFirst cmp (sn, nxt, ())
                        in
                          if not added then expand (gs, bk, sn, cnt)
                          else if cnt + 1 > limit then
                            MathError.Undetermined
                              {reason = "orbit exceeded maxCosets budget (" ^ Int.toString limit ^ ")",
                               partial = avlKeys sn}
                          else
                            expand (gs, nxt :: bk, sn', cnt + 1)
                        end
                in
                  expand (gens, back, seen, count)
                end
        in
          bfs ([pt], [], initSet, 1)
        end
    end

  fun isHomomorphism (src : 'a RingCtx.group_ctx, dst : 'b RingCtx.group_ctx)
      (h : ('a, 'b) MathMap.hom, sample : 'a list) : bool =
    let
      val f = #applyOpt (#map h)
      val idOk =
        case f (#identity src) of
          NONE => false
        | SOME y => #isIdentity dst y
    in
      idOk andalso
      List.all
        (fn x =>
          case f x of
            NONE => false
          | SOME fx =>
              List.all
                (fn y =>
                  case (f y, f (#mul src (x, y))) of
                    (SOME fy, SOME fxy) => #equal dst (fxy, #mul dst (fx, fy))
                  | _ => false)
                sample)
        sample
    end

  fun verifyGroupAxioms (ctx : 'g RingCtx.group_ctx, sample : 'g list) : bool =
    let
      val id = #identity ctx
      val eq = #equal ctx
      val mul = #mul ctx
      val inv = #inv ctx
      val idBasic = #isIdentity ctx id andalso eq (inv id, id)
      val unaryOk =
        List.all
          (fn x =>
            eq (mul (id, x), x)
            andalso eq (mul (x, id), x)
            andalso eq (mul (x, inv x), id)
            andalso eq (mul (inv x, x), id)
            andalso eq (x, x))
          sample
      val abelianOk =
        if not (#isAbelian ctx) then true
        else
          List.all
            (fn x => List.all (fn y => eq (mul (x, y), mul (y, x))) sample)
            sample
      val assocOk =
        List.all
          (fn x =>
            List.all
              (fn y =>
                let val xy = mul (x, y) in
                  List.all
                    (fn z => eq (mul (xy, z), mul (x, mul (y, z))))
                    sample
                end)
              sample)
          sample
    in
      idBasic andalso unaryOk andalso abelianOk andalso assocOk
    end

  fun directProductCtx (c1 : 'a RingCtx.group_ctx, c2 : 'b RingCtx.group_ctx)
      : ('a * 'b) RingCtx.group_ctx =
    let
      val orderOpt =
        case (#orderOpt c1, #orderOpt c2) of
          (SOME o1, SOME o2) => SOME (IntInf.* (o1, o2))
        | _ => NONE
      val randomOpt =
        case (#randomOpt c1, #randomOpt c2) of
          (SOME r1, SOME r2) =>
            SOME (fn rng =>
              let
                val (a, rng1) = r1 rng
                val (b, rng2) = r2 rng1
              in
                ((a, b), rng2)
              end)
        | _ => NONE
    in
      {
        name = #name c1 ^ " x " ^ #name c2,
        isAbelian = #isAbelian c1 andalso #isAbelian c2,
        identity = (#identity c1, #identity c2),
        isIdentity = fn (a, b) => #isIdentity c1 a andalso #isIdentity c2 b,
        equal = fn ((a1, b1), (a2, b2)) => #equal c1 (a1, a2) andalso #equal c2 (b1, b2),
        compare = fn ((a1, b1), (a2, b2)) =>
          case #compare c1 (a1, a2) of
            EQUAL => #compare c2 (b1, b2)
          | ord => ord,
        toString = fn (a, b) => "(" ^ #toString c1 a ^ ", " ^ #toString c2 b ^ ")",
        mul = fn ((a1, b1), (a2, b2)) => (#mul c1 (a1, a2), #mul c2 (b1, b2)),
        inv = fn (a, b) => (#inv c1 a, #inv c2 b),
        pow = fn ((a, b), k) => (#pow c1 (a, k), #pow c2 (b, k)),
        orderOpt = orderOpt,
        randomOpt = randomOpt
      }
    end

  fun semidirectProductCtx
      (nCtx : 'n RingCtx.group_ctx,
       hCtx : 'h RingCtx.group_ctx,
       act : 'n * 'h -> 'n) : ('n * 'h) RingCtx.group_ctx =
    let
      val id = (#identity nCtx, #identity hCtx)
      fun mul ((n1, h1), (n2, h2)) =
        (#mul nCtx (n1, act (n2, #inv hCtx h1)), #mul hCtx (h1, h2))
      fun inv (n, h) =
        (act (#inv nCtx n, h), #inv hCtx h)
      fun pow (x, k : IntInf.int) =
        let
          fun binPow (base, e, acc) =
            if e = zeroI then acc
            else
              let
                val acc' = if IntInf.andb (e, oneI) <> zeroI then mul (acc, base) else acc
                val e' = IntInf.~>> (e, 0w1)
              in
                if e' = zeroI then acc'
                else binPow (mul (base, base), e', acc')
              end
        in
          if IntInf.< (k, zeroI) then binPow (inv x, IntInf.~ k, id)
          else binPow (x, k, id)
        end
      val orderOpt =
        case (#orderOpt nCtx, #orderOpt hCtx) of
          (SOME o1, SOME o2) => SOME (IntInf.* (o1, o2))
        | _ => NONE
      val randomOpt =
        case (#randomOpt nCtx, #randomOpt hCtx) of
          (SOME r1, SOME r2) =>
            SOME (fn rng =>
              let
                val (a, rng1) = r1 rng
                val (b, rng2) = r2 rng1
              in
                ((a, b), rng2)
              end)
        | _ => NONE
      val isAb =
        case (#orderOpt nCtx, #orderOpt hCtx) of
          (SOME o1, _) => o1 = oneI andalso #isAbelian hCtx
        | (_, SOME o2) => o2 = oneI andalso #isAbelian nCtx
        | _ => false
    in
      {
        name = #name nCtx ^ " :| " ^ #name hCtx,
        isAbelian = isAb,
        identity = id,
        isIdentity = fn (a, b) => #isIdentity nCtx a andalso #isIdentity hCtx b,
        equal = fn ((a1, b1), (a2, b2)) => #equal nCtx (a1, a2) andalso #equal hCtx (b1, b2),
        compare = fn ((a1, b1), (a2, b2)) =>
          case #compare nCtx (a1, a2) of
            EQUAL => #compare hCtx (b1, b2)
          | ord => ord,
        toString = fn (a, b) => "(" ^ #toString nCtx a ^ ", " ^ #toString hCtx b ^ ")",
        mul = mul,
        inv = inv,
        pow = pow,
        orderOpt = orderOpt,
        randomOpt = randomOpt
      }
    end

  (* ---- Abelian group bridges (`H77`) ---- *)

  fun abelianToGroupCtx (g : AbelianGroup.t) : AbelianGroup.elt RingCtx.group_ctx =
    AbelianGroup.groupCtx g

  fun abelianGenerators (g : AbelianGroup.t) : AbelianGroup.elt list =
    let
      val r = AbelianGroup.freeRank g
      val invs = AbelianGroup.invariants g
      val m = r + List.length invs
    in
      List.tabulate (m, fn i =>
        AbelianGroup.fromCoords
          (g, Vector.tabulate (m, fn j => if i = j then oneI else zeroI)))
    end

  fun abelianHomToGroup
      (src : AbelianGroup.t, dst : 'g RingCtx.group_ctx, genImages : 'g list)
      : (AbelianGroup.elt, 'g) MathMap.hom =
    let
      val r = AbelianGroup.freeRank src
      val invs = AbelianGroup.invariants src
      val m = r + List.length invs
      val imgs = Vector.fromList genImages
      val () =
        if Vector.length imgs <> m then
          MathError.raiseError
            (MathError.Domain, "GroupOps.abelianHomToGroup",
             "expected " ^ Int.toString m ^ " generator images, got " ^ Int.toString (Vector.length imgs))
        else ()
      fun checkComm i =
        if i >= m then ()
        else
          let
            val gi = Vector.sub (imgs, i)
            fun checkJ j =
              if j >= m then ()
              else
                let val gj = Vector.sub (imgs, j) in
                  if not (#equal dst (#mul dst (gi, gj), #mul dst (gj, gi))) then
                    MathError.raiseError
                      (MathError.Domain, "GroupOps.abelianHomToGroup",
                       "generator images do not commute pairwise")
                  else checkJ (j + 1)
                end
          in
            checkJ (i + 1);
            checkComm (i + 1)
          end
      val () = checkComm 0
      fun checkTorsion (idx, []) = ()
        | checkTorsion (idx, d :: ds) =
            let val gi = Vector.sub (imgs, idx) in
              if not (#isIdentity dst (#pow dst (gi, d))) then
                MathError.raiseError
                  (MathError.Domain, "GroupOps.abelianHomToGroup",
                   "generator image violates torsion relation of order " ^ IntInf.toString d)
              else checkTorsion (idx + 1, ds)
            end
      val () = checkTorsion (r, invs)
      fun applyFn (x : AbelianGroup.elt) : 'g =
        let
          val cs = AbelianGroup.toCoords x
          fun fold (i, acc) =
            if i >= m then acc
            else
              let val c = Vector.sub (cs, i) in
                if c = zeroI then fold (i + 1, acc)
                else fold (i + 1, #mul dst (acc, #pow dst (Vector.sub (imgs, i), c)))
              end
        in
          if Vector.length cs <> m then
            MathError.raiseError
              (MathError.Domain, "GroupOps.abelianHomToGroup",
               "element coordinate length does not match source abelian group")
          else
            fold (0, #identity dst)
        end
    in
      MathMap.makeHom {
        kind = MathMap.GroupHom,
        map = MathMap.totalMap {
          domainName = "AbelianGroup",
          codomainName = #name dst,
          apply = applyFn,
          preimageOpt = NONE
        },
        isInjectiveOpt = NONE,
        isSurjectiveOpt = NONE,
        kernelGensOpt = NONE,
        imageGensOpt = SOME genImages
      }
    end

  fun groupHomToAbelian
      (src : 'g RingCtx.group_ctx,
       dst : AbelianGroup.t,
       applyFn : 'g -> AbelianGroup.elt,
       sampleGens : 'g list)
      : ('g, AbelianGroup.elt) MathMap.hom =
    let
      val z = AbelianGroup.zero dst
      val () =
        if applyFn (#identity src) <> z then
          MathError.raiseError
            (MathError.Domain, "GroupOps.groupHomToAbelian",
             "map does not send identity to zero")
        else ()
      val ok =
        List.all
          (fn x =>
            let
              val fx = applyFn x
              val invOk = applyFn (#inv src x) = AbelianGroup.neg (dst, fx)
            in
              invOk andalso
              List.all
                (fn y =>
                  applyFn (#mul src (x, y)) = AbelianGroup.add (dst, fx, applyFn y))
                sampleGens
            end)
          sampleGens
      val () =
        if not ok then
          MathError.raiseError
            (MathError.Domain, "GroupOps.groupHomToAbelian",
             "map failed homomorphism check on sample generators")
        else ()
    in
      MathMap.makeHom {
        kind = MathMap.GroupHom,
        map = MathMap.totalMap {
          domainName = #name src,
          codomainName = "AbelianGroup",
          apply = applyFn,
          preimageOpt = NONE
        },
        isInjectiveOpt = NONE,
        isSurjectiveOpt = NONE,
        kernelGensOpt = NONE,
        imageGensOpt = SOME (List.map applyFn sampleGens)
      }
    end

  fun abelianIsIsomorphic (g1 : AbelianGroup.t, g2 : AbelianGroup.t)
      : (AbelianGroup.elt, AbelianGroup.elt) MathMap.iso option =
    if AbelianGroup.freeRank g1 = AbelianGroup.freeRank g2
       andalso AbelianGroup.invariants g1 = AbelianGroup.invariants g2 then
      let
        fun fwdFn x = AbelianGroup.fromCoords (g2, AbelianGroup.toCoords x)
        fun bwdFn y = AbelianGroup.fromCoords (g1, AbelianGroup.toCoords y)
        val fwd =
          MathMap.makeHom {
            kind = MathMap.GroupHom,
            map = MathMap.totalMap {
              domainName = "AbelianGroup",
              codomainName = "AbelianGroup",
              apply = fwdFn,
              preimageOpt = SOME (fn y => SOME (bwdFn y))
            },
            isInjectiveOpt = SOME true,
            isSurjectiveOpt = SOME true,
            kernelGensOpt = SOME [],
            imageGensOpt = SOME (abelianGenerators g2)
          }
        val bwd =
          MathMap.makeHom {
            kind = MathMap.GroupHom,
            map = MathMap.totalMap {
              domainName = "AbelianGroup",
              codomainName = "AbelianGroup",
              apply = bwdFn,
              preimageOpt = SOME (fn x => SOME (fwdFn x))
            },
            isInjectiveOpt = SOME true,
            isSurjectiveOpt = SOME true,
            kernelGensOpt = SOME [],
            imageGensOpt = SOME (abelianGenerators g1)
          }
      in
        SOME (MathMap.makeIso (fwd, bwd))
      end
    else
      NONE

  fun abelianSylowSubgroup (g : AbelianGroup.t, p : IntInf.int)
      : {sub : AbelianGroup.t, inclusion : (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom} =
    if not (Prime.isPrime p) then
      MathError.raiseError
        (MathError.NotPrime, "GroupOps.abelianSylowSubgroup",
         "modulus " ^ IntInf.toString p ^ " is not prime")
    else if not (AbelianGroup.isFinite g) then
      MathError.raiseError
        (MathError.Domain, "GroupOps.abelianSylowSubgroup",
         "Sylow subgroup requires a finite abelian group")
    else
      let
        val invs = AbelianGroup.invariants g
        val gens = abelianGenerators g
        fun stripP (d : IntInf.int) : IntInf.int * int =
          let
            fun go (cur, e) =
              let val (q, r) = IntInf.quotRem (cur, p) in
                if r = zeroI then go (q, e + 1) else (cur, e)
              end
          in
            go (d, 0)
          end
        fun collect ([], [], acc) = List.rev acc
          | collect (d :: ds, e :: es, acc) =
              let val (coprimePart, expP) = stripP d in
                if expP > 0 then
                  collect (ds, es, AbelianGroup.scale (g, coprimePart, e) :: acc)
                else
                  collect (ds, es, acc)
              end
          | collect _ = []
        val pGens = collect (invs, gens, [])
      in
        AbelianGroup.subgroup (g, pGens)
      end

  fun abelianPrimaryDecomposition (g : AbelianGroup.t)
      : (IntInf.int * AbelianGroup.t * (AbelianGroup.elt, AbelianGroup.elt) MathMap.hom) list =
    if not (AbelianGroup.isFinite g) then
      MathError.raiseError
        (MathError.Domain, "GroupOps.abelianPrimaryDecomposition",
         "primary decomposition requires a finite abelian group")
    else
      let
        val ord = AbelianGroup.order g
      in
        if ord = oneI then []
        else
          let
            val facs = #factors (FactorInt.factorInt ord)
          in
            List.map
              (fn (p, _) =>
                let val {sub, inclusion} = abelianSylowSubgroup (g, p) in
                  (p, sub, inclusion)
                end)
              facs
          end
      end

  fun abelianExponent (g : AbelianGroup.t) : IntInf.int option =
    if not (AbelianGroup.isFinite g) then NONE
    else
      case AbelianGroup.invariants g of
        [] => SOME oneI
      | invs => SOME (List.last invs)
end
