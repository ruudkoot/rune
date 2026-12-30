(* Finite right-action permutation groups (`H65`) with immutable BSGS handles,
   orbits, Atkinson minimal block systems, actions, homomorphisms, and group
   products. Zero mutable `ref` caches.

   Implements: PERM_GROUP where type bsgs = Bsgs.t *)
structure PermGroup :> PERM_GROUP where type bsgs = Bsgs.t =
struct
  type budget = GroupBudget.t
  type bsgs = Bsgs.t

  type t = {
    degree : int,
    gens : Perm.t list,
    bsgs : Bsgs.t,
    provenance : MathError.provenance,
    order : IntInf.int
  }

  type block_system = {
    blocks : int list list,
    blockOf : int vector
  }

  type 'pt gset = {
    points : 'pt vector,
    action : 'pt * Perm.t -> 'pt,
    compare : 'pt * 'pt -> order
  }

  type action_result = {
    image : t,
    hom : (Perm.t, Perm.t) MathMap.hom,
    kernel : t
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Polymorphic AVL map for runtime-compared keys ---- *)

  datatype ('k, 'v) avl =
      Leaf
    | Node of int * 'k * 'v * ('k, 'v) avl * ('k, 'v) avl

  fun height Leaf = 0 | height (Node (h, _, _, _, _)) = h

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

  fun compareIntVec (a : int vector, b : int vector) : order =
    let
      val na = Vector.length a
      val nb = Vector.length b
    in
      case Int.compare (na, nb) of
        EQUAL =>
          let
            fun go i =
              if i >= na then EQUAL
              else
                case Int.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | ord => ord
          in
            go 0
          end
      | ord => ord
    end

  fun compareIntList (xs : int list, ys : int list) : order =
    case (xs, ys) of
      ([], []) => EQUAL
    | ([], _) => LESS
    | (_, []) => GREATER
    | (x :: xt, y :: yt) =>
        case Int.compare (x, y) of
          EQUAL => compareIntList (xt, yt)
        | c => c

  fun factInf (n : int) : IntInf.int =
    let
      fun go (i, acc) =
        if i > n then acc
        else go (i + 1, IntInf.* (acc, IntInf.fromInt i))
    in
      go (2, oneI)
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

  fun dedupGens (gens : Perm.t list) : Perm.t list =
    ListSort.sortUnique comparePerm (List.filter (fn p => not (Perm.isIdentity p)) gens)

  (* ---- Construction and verification ---- *)

  fun fromBsgs (gens : Perm.t list, chain : bsgs, prov : MathError.provenance) : t =
    let
      val n = Bsgs.degree chain
      fun check [] = ()
        | check (g :: gs) =
            if Perm.degree g <> n then
              MathError.raiseError
                (MathError.DimensionMismatch, "PermGroup.fromBsgs",
                 "generator degree does not match BSGS degree")
            else check gs
      val () = check gens
    in
      {degree = n,
       gens = gens,
       bsgs = chain,
       provenance = prov,
       order = Bsgs.order chain}
    end

  fun fromGens (bdg : budget) (n : int, gens : Perm.t list) : t =
    let
      val chain =
        if n <= 64 then
          Bsgs.schreierSims bdg (n, gens)
        else
          let
            val ({value, ...}, _) =
              Bsgs.randomSchreierSims bdg MathError.LasVegas
                {degree = n, gens = gens, knownOrderOpt = NONE, baseHint = []}
                (Random.fromSeed 0wx9E3779B97F4A7C15)
          in
            value
          end
    in
      {degree = n,
       gens = gens,
       bsgs = chain,
       provenance = MathError.Proven,
       order = Bsgs.order chain}
    end

  fun fromGensMode (bdg : budget) (mode : MathError.rand_mode)
      (n : int, gens : Perm.t list, rng : Random.gen) : t * Random.gen =
    let
      val ({value = chain, provenance = prov}, rng') =
        Bsgs.randomSchreierSims bdg mode
          {degree = n, gens = gens, knownOrderOpt = NONE, baseHint = []}
          rng
    in
      ({degree = n,
        gens = gens,
        bsgs = chain,
        provenance = prov,
        order = Bsgs.order chain},
       rng')
    end

  fun fromGensUnverified (bdg : budget) (n : int, gens : Perm.t list, rng : Random.gen) : t * Random.gen =
    fromGensMode bdg
      (MathError.MonteCarlo {errorBound = Rational.make (oneI, IntInf.fromInt 1000000)})
      (n, gens, rng)

  fun verifyBsgs (bdg : budget) (g : t) : t =
    if #provenance g = MathError.Proven then g
    else if Bsgs.simsVerify bdg (#bsgs g) then
      {degree = #degree g,
       gens = #gens g,
       bsgs = #bsgs g,
       provenance = MathError.Proven,
       order = #order g}
    else
      fromGens bdg (#degree g, #gens g)

  (* ---- Standard permutation group constructors ---- *)

  fun trivial (n : int) : t =
    let val ch = Bsgs.trivial n in
      {degree = n, gens = [], bsgs = ch, provenance = MathError.Proven, order = oneI}
    end

  fun sym (n : int) : t =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "PermGroup.sym", "degree must be >= 1")
    else if n = 1 then
      trivial 1
    else if n = 2 then
      fromGens GroupBudget.default (2, [Perm.fromCycles (2, [[1, 2]])])
    else
      let
        val t12 = Perm.fromCycles (n, [[1, 2]])
        val cyc = Perm.fromCycles (n, [List.tabulate (n, fn i => i + 1)])
        val gens = [t12, cyc]
      in
        if n <= 16 then
          fromGens GroupBudget.default (n, gens)
        else
          let
            val ({value = chain, ...}, _) =
              Bsgs.randomSchreierSims GroupBudget.default MathError.LasVegas
                {degree = n, gens = gens, knownOrderOpt = SOME (factInf n), baseHint = []}
                (Random.fromSeed 0wx517CC1B727220A95)
          in
            fromBsgs (gens, chain, MathError.Proven)
          end
      end

  fun alt (n : int) : t =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "PermGroup.alt", "degree must be >= 1")
    else if n <= 2 then
      trivial n
    else if n = 3 then
      fromGens GroupBudget.default (3, [Perm.fromCycles (3, [[1, 2, 3]])])
    else
      let
        val c3 = Perm.fromCycles (n, [[1, 2, 3]])
        val longCyc =
          if n mod 2 = 1 then
            Perm.fromCycles (n, [List.tabulate (n, fn i => i + 1)])
          else
            Perm.fromCycles (n, [List.tabulate (n - 1, fn i => i + 2)])
        val gens = [c3, longCyc]
      in
        if n <= 16 then
          fromGens GroupBudget.default (n, gens)
        else
          let
            val ord = IntInf.quot (factInf n, twoI)
            val ({value = chain, ...}, _) =
              Bsgs.randomSchreierSims GroupBudget.default MathError.LasVegas
                {degree = n, gens = gens, knownOrderOpt = SOME ord, baseHint = []}
                (Random.fromSeed 0wx2545F4914F6CDD1D)
          in
            fromBsgs (gens, chain, MathError.Proven)
          end
      end

  fun cyclic (n : int) : t =
    if n < 1 then
      MathError.raiseError (MathError.Domain, "PermGroup.cyclic", "degree must be >= 1")
    else if n = 1 then
      trivial 1
    else
      fromGens GroupBudget.default (n, [Perm.fromCycles (n, [List.tabulate (n, fn i => i + 1)])])

  fun dihedral (n : int) : t =
    if n < 3 then
      MathError.raiseError (MathError.Domain, "PermGroup.dihedral", "degree must be >= 3")
    else
      let
        val rot = Perm.fromCycles (n, [List.tabulate (n, fn i => i + 1)])
        (* Reflection fixing 1 and swapping i <-> n + 2 - i for 2 <= i <= n *)
        val refl =
          Perm.fromImages
            (Vector.tabulate (n, fn idx =>
              let val i = idx + 1 in
                if i = 1 then 1 else n + 2 - i
              end))
      in
        fromGens GroupBudget.default (n, [rot, refl])
      end

  fun elementaryAbelian (p : int, k : int) : t =
    if not (Prime.isPrime (IntInf.fromInt p)) then
      MathError.raiseError
        (MathError.NotPrime, "PermGroup.elementaryAbelian",
         "base " ^ Int.toString p ^ " is not prime")
    else if k < 0 then
      MathError.raiseError
        (MathError.Domain, "PermGroup.elementaryAbelian",
         "rank must be >= 0, got " ^ Int.toString k)
    else if k = 0 then
      trivial 1
    else
      let
        val nInf = powInf (IntInf.fromInt p, k)
        val () =
          if IntInf.> (nInf, IntInf.fromInt (#maxCosets GroupBudget.default)) then
            MathError.raiseError
              (MathError.Budget, "PermGroup.elementaryAbelian",
               "degree " ^ IntInf.toString nInf ^ " exceeds default budget")
          else ()
        val n = IntInf.toInt nInf
        fun powInt (b, e) = if e <= 0 then 1 else b * powInt (b, e - 1)
        val gens =
          List.tabulate (k, fn coord =>
            let val stride = powInt (p, coord) in
              Perm.fromImages
                (Vector.tabulate (n, fn x =>
                  let
                    val digit = (x div stride) mod p
                    val digit' = (digit + 1) mod p
                    val y = x + (digit' - digit) * stride
                  in
                    y + 1
                  end))
            end)
      in
        fromGens GroupBudget.default (n, gens)
      end

  fun klein4 () : t =
    fromGens GroupBudget.default
      (4, [Perm.fromCycles (4, [[1, 2], [3, 4]]), Perm.fromCycles (4, [[1, 3], [2, 4]])])

  (* ---- Inspection and predicates ---- *)

  fun degree (g : t) : int = #degree g
  fun generators (g : t) : Perm.t list = #gens g
  fun bsgs (g : t) : bsgs = #bsgs g
  fun provenance (g : t) : MathError.provenance = #provenance g
  fun order (g : t) : IntInf.int = #order g
  fun base (g : t) : int list = Bsgs.base (#bsgs g)
  fun strongGens (g : t) : Perm.t list = Bsgs.strongGens (#bsgs g)

  fun isTrivial (g : t) : bool = #order g = oneI

  fun isAbelian (g : t) : bool =
    let
      val gs = Vector.fromList (#gens g)
      val m = Vector.length gs
      fun checkI i =
        if i >= m then true
        else
          let
            val gi = Vector.sub (gs, i)
            fun checkJ j =
              if j >= m then true
              else
                let val gj = Vector.sub (gs, j) in
                  Perm.compose (gi, gj) = Perm.compose (gj, gi)
                  andalso checkJ (j + 1)
                end
          in
            checkJ (i + 1) andalso checkI (i + 1)
          end
    in
      checkI 0
    end

  fun isCyclic (g : t) : bool =
    if isTrivial g then true
    else if not (isAbelian g) then false
    else
      let
        val lcmOrd =
          List.foldl (fn (p, acc) => FactorInt.lcm (acc, Perm.order p)) oneI (#gens g)
      in
        lcmOrd = #order g
      end

  fun groupSupport (g : t) : int list =
    let
      val n = #degree g
      val moved = Array.array (n, false)
      val () =
        List.app
          (fn p =>
            let val v = Perm.toImages p in
              Vector.appi (fn (i, x) => if x <> i + 1 then Array.update (moved, i, true) else ()) v
            end)
          (#gens g)
      fun collect (i, acc) =
        if i < 0 then acc
        else if Array.sub (moved, i) then collect (i - 1, (i + 1) :: acc)
        else collect (i - 1, acc)
    in
      collect (n - 1, [])
    end

  fun isSymmetric (g : t) : bool =
    let val m = List.length (groupSupport g) in
      #order g = factInf m
    end

  fun isAlternating (g : t) : bool =
    let
      val m = List.length (groupSupport g)
      val allEven = List.all (fn p => Perm.sign p = 1) (#gens g)
    in
      allEven andalso
      (if m <= 2 then #order g = oneI
       else #order g = IntInf.quot (factInf m, twoI))
    end

  fun member (g : t, p : Perm.t) : bool =
    Perm.degree p = #degree g andalso Bsgs.member (#bsgs g, p)

  fun isSubgroup (h : t, g : t) : bool =
    #degree h = #degree g
    andalso IntInf.rem (#order g, #order h) = zeroI
    andalso List.all (fn x => member (g, x)) (#gens h)

  fun equal (g : t, h : t) : bool =
    #degree g = #degree h
    andalso #order g = #order h
    andalso isSubgroup (g, h)

  fun isNormal (n : t, g : t) : bool =
    isSubgroup (n, g) andalso
    List.all
      (fn x => List.all (fn y => member (n, Perm.conjugate (x, y))) (#gens g))
      (#gens n)

  fun index (g : t, h : t) : IntInf.int =
    if not (isSubgroup (h, g)) then
      MathError.raiseError (MathError.Domain, "PermGroup.index", "second argument is not a subgroup")
    else
      IntInf.quot (#order g, #order h)

  fun random (g : t, rng : Random.gen) : Perm.t * Random.gen =
    Bsgs.randomElement (#bsgs g, rng)

  fun elements (bdg : budget) (g : t) : Perm.t list =
    Bsgs.elements bdg (#bsgs g)

  fun groupCtx (g : t) : Perm.t RingCtx.group_ctx =
    let
      val baseCtx = Perm.groupCtx (#degree g)
    in
      {
        name = "PermGroup(deg=" ^ Int.toString (#degree g) ^ ", ord=" ^ IntInf.toString (#order g) ^ ")",
        isAbelian = isAbelian g,
        identity = #identity baseCtx,
        isIdentity = #isIdentity baseCtx,
        equal = #equal baseCtx,
        compare = #compare baseCtx,
        toString = #toString baseCtx,
        mul = #mul baseCtx,
        inv = #inv baseCtx,
        pow = #pow baseCtx,
        orderOpt = SOME (#order g),
        randomOpt = SOME (fn rng => random (g, rng))
      }
    end

  (* ---- Orbits, stabilizers, blocks, primitivity ---- *)

  fun orbit (g : t, pt : int) : int list =
    let val n = #degree g in
      if pt < 1 orelse pt > n then
        MathError.raiseError
          (MathError.Domain, "PermGroup.orbit",
           "point " ^ Int.toString pt ^ " out of range 1.." ^ Int.toString n)
      else
        let
          val seen = Array.array (n, false)
          val () = Array.update (seen, pt - 1, true)
          val gens = #gens g
          fun bfs ([], acc) = ListSort.sort Int.compare acc
            | bfs (cur :: qs, acc) =
                let
                  fun step ([], q2, a2) = bfs (q2, a2)
                    | step (s :: ss, q2, a2) =
                        let val nxt = Perm.apply (s, cur) in
                          if Array.sub (seen, nxt - 1) then step (ss, q2, a2)
                          else
                            (Array.update (seen, nxt - 1, true);
                             step (ss, nxt :: q2, nxt :: a2))
                        end
                in
                  step (gens, qs, acc)
                end
        in
          bfs ([pt], [pt])
        end
    end

  fun orbits (g : t) : int list list =
    let
      val n = #degree g
      val seen = Array.array (n, false)
      val gens = #gens g
      fun trace start =
        let
          val () = Array.update (seen, start - 1, true)
          fun bfs ([], acc) = ListSort.sort Int.compare acc
            | bfs (cur :: qs, acc) =
                let
                  fun step ([], q2, a2) = bfs (q2, a2)
                    | step (s :: ss, q2, a2) =
                        let val nxt = Perm.apply (s, cur) in
                          if Array.sub (seen, nxt - 1) then step (ss, q2, a2)
                          else
                            (Array.update (seen, nxt - 1, true);
                             step (ss, nxt :: q2, nxt :: a2))
                        end
                in
                  step (gens, qs, acc)
                end
        in
          bfs ([start], [start])
        end
      fun collect (i, acc) =
        if i > n then List.rev acc
        else if Array.sub (seen, i - 1) then collect (i + 1, acc)
        else collect (i + 1, trace i :: acc)
    in
      collect (1, [])
    end

  fun isTransitive (g : t) : bool =
    #degree g = 0 orelse List.length (orbits g) = 1

  fun stabilizer (bdg : budget) (g : t, pt : int) : t =
    let
      val ch = Bsgs.stabilizer bdg (#bsgs g, pt)
      val sg = Bsgs.strongGens ch
    in
      {degree = #degree g,
       gens = sg,
       bsgs = ch,
       provenance = #provenance g,
       order = Bsgs.order ch}
    end

  fun pointwiseStabilizer (bdg : budget) (g : t, pts : int list) : t =
    let
      val n = #degree g
      val () =
        List.app
          (fn pt =>
            if pt < 1 orelse pt > n then
              MathError.raiseError
                (MathError.Domain, "PermGroup.pointwiseStabilizer",
                 "point " ^ Int.toString pt ^ " out of range 1.." ^ Int.toString n)
            else ())
          pts
      val cleanPts = ListSort.sortUnique Int.compare pts
    in
      List.foldl (fn (pt, cur) => stabilizer bdg (cur, pt)) g cleanPts
    end

  fun transitivity (g : t) : int =
    let val n = #degree g in
      if n = 0 then 0
      else
        let
          fun go (cur : t, pt : int, k : int) : int =
            if pt > n then k
            else
              let val orbLen = List.length (orbit (cur, pt)) in
                if orbLen = n - k then
                  go (stabilizer GroupBudget.default (cur, pt), pt + 1, k + 1)
                else k
              end
        in
          go (g, 1, 0)
        end
    end

  fun isRegular (g : t) : bool =
    if #degree g = 0 then isTrivial g
    else isTransitive g andalso #order g = IntInf.fromInt (#degree g)

  fun isSemiregular (g : t) : bool =
    if #degree g = 0 then isTrivial g
    else List.all (fn orb => IntInf.fromInt (List.length orb) = #order g) (orbits g)

  fun isFrobenius (g : t) : bool =
    if #degree g < 2 orelse not (isTransitive g) then false
    else if IntInf.<= (#order g, IntInf.fromInt (#degree g)) then false
    else
      let
        val h = stabilizer GroupBudget.default (g, 1)
        val hOrd = #order h
        val otherOrbs = List.filter (fn orb => orb <> [1]) (orbits h)
      in
        not (isTrivial h) andalso
        List.all (fn orb => IntInf.fromInt (List.length orb) = hOrd) otherOrbs
      end

  (* Atkinson's algorithm: smallest G-invariant partition merging all points in `seedPts`. *)
  fun blockSystemFromSet (g : t, seedPts : int list) : block_system option =
    let
      val n = #degree g
      val par = Array.tabulate (n, fn i => i)
      val rankArr = Array.array (n, 0)
      fun find x =
        let val p = Array.sub (par, x) in
          if p = x then x
          else
            let val root = find p in
              Array.update (par, x, root);
              root
            end
        end
      (* Returns SOME (oldRoot, newRoot) if two distinct classes merged *)
      fun union (a : int, b : int) : (int * int) option =
        let
          val ra = find a
          val rb = find b
        in
          if ra = rb then NONE
          else
            let
              val rka = Array.sub (rankArr, ra)
              val rkb = Array.sub (rankArr, rb)
            in
              if rka < rkb then
                (Array.update (par, ra, rb); SOME (ra, rb))
              else if rka > rkb then
                (Array.update (par, rb, ra); SOME (rb, ra))
              else
                (Array.update (par, rb, ra);
                 Array.update (rankArr, ra, rka + 1);
                 SOME (rb, ra))
            end
        end
      val gens = #gens g
      val initMerges =
        case seedPts of
          [] => []
        | first :: rest =>
            List.foldl
              (fn (pt, acc) =>
                case union (first - 1, pt - 1) of
                  SOME pair => pair :: acc
                | NONE => acc)
              []
              rest
      fun process ([], []) = ()
        | process ([], back) = process (List.rev back, [])
        | process ((oldR, newR) :: qs, back) =
            let
              fun step ([], bk) = process (qs, bk)
                | step (s :: ss, bk) =
                    let
                      val imgOld = Perm.apply (s, oldR + 1) - 1
                      val imgNew = Perm.apply (s, newR + 1) - 1
                    in
                      case union (imgOld, imgNew) of
                        SOME pair => step (ss, pair :: bk)
                      | NONE => step (ss, bk)
                    end
            in
              step (gens, back)
            end
      val () = process (initMerges, [])
      (* Group points by root *)
      val buckets : int list array = Array.array (n, [])
      fun groupPts i =
        if i < 0 then ()
        else
          let val r = find i in
            Array.update (buckets, r, (i + 1) :: Array.sub (buckets, r));
            groupPts (i - 1)
          end
      val () = groupPts (n - 1)
      fun collectBlocks (i, acc) =
        if i >= n then List.rev acc
        else
          case Array.sub (buckets, i) of
            [] => collectBlocks (i + 1, acc)
          | blk => collectBlocks (i + 1, blk :: acc)
      val rawBlocks = collectBlocks (0, [])
      val numBlocks = List.length rawBlocks
    in
      if numBlocks <= 1 orelse numBlocks >= n then NONE
      else
        let
          val sortedBlocks =
            ListSort.sort
              (fn (b1, b2) => compareIntList (b1, b2))
              rawBlocks
          val blockOfArr = Array.array (n, 0)
          fun assignBlocks (_, []) = ()
            | assignBlocks (bIdx, blk :: blks) =
                (List.app (fn pt => Array.update (blockOfArr, pt - 1, bIdx)) blk;
                 assignBlocks (bIdx + 1, blks))
          val () = assignBlocks (0, sortedBlocks)
        in
          SOME {blocks = sortedBlocks, blockOf = Array.vector blockOfArr}
        end
    end

  fun blockContaining1 (bs : block_system) : int list =
    case #blocks bs of
      b :: _ => b
    | [] => []

  fun isSubsetSorted (xs : int list, ys : int list) : bool =
    case (xs, ys) of
      ([], _) => true
    | (_, []) => false
    | (x :: xt, y :: yt) =>
        if x = y then isSubsetSorted (xt, yt)
        else if x > y then isSubsetSorted (xs, yt)
        else false

  fun minimalBlocks (g : t) : block_system list =
    if not (isTransitive g) then
      MathError.raiseError (MathError.Domain, "PermGroup.minimalBlocks", "group is not transitive")
    else
      let
        val n = #degree g
      in
        if n <= 1 then []
        else
          let
            (* Every minimal nontrivial block system is generated by {1, x} for some x in 2..n *)
            fun collect (x, acc) =
              if x > n then acc
              else
                case blockSystemFromSet (g, [1, x]) of
                  NONE => collect (x + 1, acc)
                | SOME bs => collect (x + 1, bs :: acc)
            val allPair = collect (2, [])
            (* Deduplicate by block containing 1 *)
            val dedup =
              ListSort.sortUnique
                (fn (a, b) => compareIntList (blockContaining1 a, blockContaining1 b))
                allPair
            (* Keep only inclusion-minimal block systems (no strictly finer nontrivial system) *)
            fun isMinimal bs =
              let val b1 = blockContaining1 bs in
                not (List.exists
                  (fn other =>
                    let val ob1 = blockContaining1 other in
                      List.length ob1 < List.length b1 andalso isSubsetSorted (ob1, b1)
                    end)
                  dedup)
              end
          in
            List.filter isMinimal dedup
          end
      end

  fun isPrimitive (g : t) : bool =
    if #degree g = 0 then false
    else if not (isTransitive g) then false
    else if #degree g = 1 then true
    else List.null (minimalBlocks g)

  (* ---- Direct-product BSGS engine for exact action homomorphisms & kernels ---- *)

  fun buildActionHom (bdg : budget) (g : t, domName : string, imgDeg : int, mapPerm : Perm.t -> Perm.t)
      : action_result =
    let
      val n = #degree g
      val imgGens = List.map mapPerm (#gens g)
      val image = fromGens bdg (imgDeg, imgGens)
      (* Embed graph {(mapPerm x, x)} into S_{imgDeg + n} *)
      fun embed (p : Perm.t) : Perm.t =
        let
          val q = mapPerm p
          val vq = Perm.toImages q
          val vp = Perm.toImages p
        in
          Perm.fromImages
            (Vector.tabulate (imgDeg + n, fn i =>
              if i < imgDeg then Vector.sub (vq, i)
              else imgDeg + Vector.sub (vp, i - imgDeg)))
        end
      val tildeGens = List.map embed (#gens g)
      val imgBase = Bsgs.base (#bsgs image)
      val tildeBsgs =
        if imgDeg + n <= 64 then
          let
            val raw = Bsgs.schreierSims bdg (imgDeg + n, tildeGens)
          in
            Bsgs.changeBase bdg (raw, imgBase)
          end
        else
          let
            val ({value, ...}, _) =
              Bsgs.randomSchreierSims bdg MathError.LasVegas
                {degree = imgDeg + n,
                 gens = tildeGens,
                 knownOrderOpt = SOME (#order g),
                 baseHint = imgBase}
                (Random.fromSeed 0wxA5A5A5A55A5A5A5A)
          in
            Bsgs.changeBase bdg (value, imgBase)
          end
      fun restrictToG (tp : Perm.t) : Perm.t =
        let val v = Perm.toImages tp in
          Perm.fromImages (Vector.tabulate (n, fn i => Vector.sub (v, imgDeg + i) - imgDeg))
        end
      fun fixesImage (tp : Perm.t) : bool =
        let
          val v = Perm.toImages tp
          fun go i =
            if i >= imgDeg then true
            else Vector.sub (v, i) = i + 1 andalso go (i + 1)
        in
          go 0
        end
      val kernGens =
        List.map restrictToG (List.filter fixesImage (Bsgs.strongGens tildeBsgs))
      val kernel = fromGens bdg (n, kernGens)
      val imgBaseLen = List.length imgBase
      val idN = Perm.identity n
      fun preimageFn (y : Perm.t) : Perm.t option =
        if Perm.degree y <> imgDeg then NONE
        else
          let
            val vy = Perm.toImages y
            val liftY =
              Perm.fromImages
                (Vector.tabulate (imgDeg + n, fn i =>
                  if i < imgDeg then Vector.sub (vy, i) else i + 1))
            fun siftPrefix (i : int, cur : Perm.t, word : Perm.t) : Perm.t option =
              if i >= imgBaseLen then
                if fixesImage cur then SOME (restrictToG word) else NONE
              else
                let
                  val bp = List.nth (imgBase, i)
                  val imgPt = Perm.apply (cur, bp)
                in
                  case Bsgs.cosetRep (tildeBsgs, i, imgPt) of
                    NONE => NONE
                  | SOME u =>
                      siftPrefix (i + 1, Perm.compose (cur, Perm.inv u), Perm.compose (u, word))
                end
          in
            siftPrefix (0, liftY, Perm.identity (imgDeg + n))
          end
      val hom =
        MathMap.makeHom {
          kind = MathMap.GroupHom,
          map = MathMap.partialMap {
            domainName = domName,
            codomainName = "PermGroup(deg=" ^ Int.toString imgDeg ^ ")",
            applyOpt = fn x => if member (g, x) then SOME (mapPerm x) else NONE,
            preimageOpt = SOME preimageFn
          },
          isInjectiveOpt = SOME (isTrivial kernel),
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME (#gens kernel),
          imageGensOpt = SOME imgGens
        }
    in
      {image = image, hom = hom, kernel = kernel}
    end

  fun actionOnOrbit (bdg : budget) (g : t, orb : int list) : action_result =
    let
      val n = #degree g
      val sorted = ListSort.sortUnique Int.compare orb
      val k = List.length sorted
      val () =
        if k = 0 then
          MathError.raiseError (MathError.Domain, "PermGroup.actionOnOrbit", "orbit set must be nonempty")
        else ()
      val idxOf = Array.array (n, 0)
      val ptsVec = Vector.fromList sorted
      val () =
        Vector.appi
          (fn (i, pt) =>
            if pt < 1 orelse pt > n then
              MathError.raiseError
                (MathError.Domain, "PermGroup.actionOnOrbit",
                 "point " ^ Int.toString pt ^ " out of range 1.." ^ Int.toString n)
            else Array.update (idxOf, pt - 1, i + 1))
          ptsVec
      val () =
        List.app
          (fn s =>
            Vector.app
              (fn pt =>
                if Array.sub (idxOf, Perm.apply (s, pt) - 1) = 0 then
                  MathError.raiseError
                    (MathError.Domain, "PermGroup.actionOnOrbit",
                     "supplied set is not invariant under group action")
                else ())
              ptsVec)
          (#gens g)
      val idxVec = Array.vector idxOf
      fun mapPerm p =
        Perm.fromImages
          (Vector.tabulate (k, fn i =>
            Vector.sub (idxVec, Perm.apply (p, Vector.sub (ptsVec, i)) - 1)))
    in
      buildActionHom bdg (g, "PermGroup", k, mapPerm)
    end

  fun actionOnBlocks (bdg : budget) (g : t, bs : block_system) : action_result =
    let
      val n = #degree g
      val blocks = #blocks bs
      val blockOf = #blockOf bs
      val k = List.length blocks
      val () =
        if k = 0 orelse Vector.length blockOf <> n then
          MathError.raiseError (MathError.Domain, "PermGroup.actionOnBlocks", "invalid block system")
        else ()
      val reps =
        Vector.fromList
          (List.map
            (fn blk =>
              case blk of
                pt :: _ => pt
              | [] => MathError.raiseError (MathError.Domain, "PermGroup.actionOnBlocks", "empty block"))
            blocks)
      (* Verify block system is preserved by all generators *)
      val () =
        List.app
          (fn s =>
            List.app
              (fn blk =>
                case blk of
                  [] => ()
                | first :: rest =>
                    let val targetBlk = Vector.sub (blockOf, Perm.apply (s, first) - 1) in
                      if List.all (fn pt => Vector.sub (blockOf, Perm.apply (s, pt) - 1) = targetBlk) rest then ()
                      else
                        MathError.raiseError
                          (MathError.Domain, "PermGroup.actionOnBlocks",
                           "block system is not preserved by group action")
                    end)
              blocks)
          (#gens g)
      fun mapPerm p =
        Perm.fromImages
          (Vector.tabulate (k, fn i =>
            Vector.sub (blockOf, Perm.apply (p, Vector.sub (reps, i)) - 1) + 1))
    in
      buildActionHom bdg (g, "PermGroup", k, mapPerm)
    end

  fun allBlocks (bdg : budget) (g : t) : block_system list =
    if not (isTransitive g) then
      MathError.raiseError (MathError.Domain, "PermGroup.allBlocks", "group is not transitive")
    else
      let
        val n = #degree g
      in
        if n <= 1 then []
        else
          let
            fun pullback (bs : block_system, coarseBs : block_system) : block_system =
              let
                val blksVec = Vector.fromList (#blocks bs)
                val newBlocks =
                  ListSort.sort compareIntList
                    (List.map
                      (fn cBlk =>
                        ListSort.sort Int.compare
                          (List.foldl
                            (fn (bId, acc) => Vector.sub (blksVec, bId - 1) @ acc)
                            []
                            cBlk))
                      (#blocks coarseBs))
                val bof = Array.array (n, 0)
                fun fill (_, []) = ()
                  | fill (idx, blk :: rest) =
                      (List.app (fn pt => Array.update (bof, pt - 1, idx)) blk;
                       fill (idx + 1, rest))
                val () = fill (0, newBlocks)
              in
                {blocks = newBlocks, blockOf = Array.vector bof}
              end
            val initMins = minimalBlocks g
            fun bfs ([], seenMap, count) =
                  let
                    fun toList (Leaf, acc) = acc
                      | toList (Node (_, _, v, l, r), acc) = toList (l, v :: toList (r, acc))
                  in
                    toList (seenMap, [])
                  end
              | bfs (bs :: qs, seenMap, count) =
                  let
                    val {image = gBar, ...} = actionOnBlocks bdg (g, bs)
                    val nextMins =
                      if #degree gBar <= 1 then []
                      else List.map (fn cbs => pullback (bs, cbs)) (minimalBlocks gBar)
                    fun addAll ([], q2, sm, cnt) = bfs (q2, sm, cnt)
                      | addAll (nb :: nbs, q2, sm, cnt) =
                          let val key = blockContaining1 nb in
                            case avlFind compareIntList (sm, key) of
                              SOME _ => addAll (nbs, q2, sm, cnt)
                            | NONE =>
                                let val cnt' = cnt + 1 in
                                  GroupBudget.checkSubgroups (bdg, "PermGroup.allBlocks", cnt');
                                  addAll (nbs, nb :: q2, avlInsert compareIntList (sm, key, nb), cnt')
                                end
                          end
                  in
                    addAll (nextMins, qs, seenMap, count)
                  end
            val (initMap, initCnt) =
              List.foldl
                (fn (bs, (sm, cnt)) =>
                  let val key = blockContaining1 bs in
                    case avlFind compareIntList (sm, key) of
                      SOME _ => (sm, cnt)
                    | NONE => (avlInsert compareIntList (sm, key, bs), cnt + 1)
                  end)
                (Leaf, 0)
                initMins
          in
            bfs (initMins, initMap, initCnt)
          end
      end

  fun actionOnCosets (bdg : budget) (g : t, h : t) : {
    image : t,
    hom : (Perm.t, Perm.t) MathMap.hom,
    kernel : t,
    transversals : Perm.t vector
  } =
    if not (isSubgroup (h, g)) then
      MathError.raiseError (MathError.Domain, "PermGroup.actionOnCosets", "second argument is not a subgroup")
    else
      let
        val idxInf = index (g, h)
        val () =
          if IntInf.> (idxInf, IntInf.fromInt (#maxCosets bdg)) then
            MathError.raiseError
              (MathError.Budget, "PermGroup.actionOnCosets",
               "coset index " ^ IntInf.toString idxInf
               ^ " exceeds maxCosets budget " ^ Int.toString (#maxCosets bdg))
          else ()
        val idx = IntInf.toInt idxInf
        val n = #degree g
        (* Right-coset invariant: vector of H-orbit ids of q^(w^-1) for q = 1..n *)
        val orbIdArr = Array.array (n, 0)
        val () =
          let
            fun assign (_, []) = ()
              | assign (oid, orb :: orbs) =
                  (List.app (fn pt => Array.update (orbIdArr, pt - 1, oid)) orb;
                   assign (oid + 1, orbs))
          in
            assign (0, orbits h)
          end
        val orbIdVec = Array.vector orbIdArr
        fun cosetSig (w : Perm.t) : int vector =
          let val wInv = Perm.toImages (Perm.inv w) in
            Vector.tabulate (n, fn q => Vector.sub (orbIdVec, Vector.sub (wInv, q) - 1))
          end
        val idP = Perm.identity n
        val gens = #gens g
        (* Enumerate right cosets H\G via BFS with signature bucketing *)
        val repArr = Array.array (idx, idP)
        val () = Array.update (repArr, 0, idP)
        val initBuckets = avlInsert compareIntVec (Leaf, cosetSig idP, [0])
        fun findCoset (buckets, w : Perm.t) : int option =
          case avlFind compareIntVec (buckets, cosetSig w) of
            NONE => NONE
          | SOME cands =>
              let
                fun check [] = NONE
                  | check (c :: cs) =
                      if member (h, Perm.compose (w, Perm.inv (Array.sub (repArr, c)))) then SOME c
                      else check cs
              in
                check cands
              end
        fun bfs (head : int, tail : int, buckets) =
          if head >= tail then buckets
          else
            let
              val r = Array.sub (repArr, head)
              fun step ([], t, bkts) = bfs (head + 1, t, bkts)
                | step (s :: ss, t, bkts) =
                    let val w = Perm.compose (r, s) in
                      case findCoset (bkts, w) of
                        SOME _ => step (ss, t, bkts)
                      | NONE =>
                          let
                            val () = Array.update (repArr, t, w)
                            val sigW = cosetSig w
                            val prevList =
                              case avlFind compareIntVec (bkts, sigW) of
                                SOME xs => xs
                              | NONE => []
                            val bkts' = avlInsert compareIntVec (bkts, sigW, t :: prevList)
                          in
                            step (ss, t + 1, bkts')
                          end
                    end
            in
              step (gens, tail, buckets)
            end
        val finalBuckets = bfs (0, 1, initBuckets)
        val repsVec = Array.vector repArr
        fun mapPerm (p : Perm.t) : Perm.t =
          Perm.fromImages
            (Vector.tabulate (idx, fn i =>
              let val w = Perm.compose (Vector.sub (repsVec, i), p) in
                case findCoset (finalBuckets, w) of
                  SOME j => j + 1
                | NONE =>
                    MathError.raiseError
                      (MathError.Domain, "PermGroup.actionOnCosets",
                       "element does not lie in group for coset action")
              end))
        val {image, hom, kernel} = buildActionHom bdg (g, "PermGroup", idx, mapPerm)
      in
        {image = image, hom = hom, kernel = kernel, transversals = repsVec}
      end

  fun actionOnGSet (bdg : budget) (g : t, gs : 'pt gset) : action_result =
    let
      val pts = #points gs
      val k = Vector.length pts
      val cmp = #compare gs
      val act = #action gs
      val idxMap =
        let
          fun ins (i, m) =
            if i >= k then m
            else ins (i + 1, avlInsert cmp (m, Vector.sub (pts, i), i + 1))
        in
          ins (0, Leaf)
        end
      (* Validate closure on generators *)
      val () =
        List.app
          (fn s =>
            Vector.app
              (fn pt =>
                case avlFind cmp (idxMap, act (pt, s)) of
                  SOME _ => ()
                | NONE =>
                    MathError.raiseError
                      (MathError.Domain, "PermGroup.actionOnGSet",
                       "G-set is not closed under group action"))
              pts)
          (#gens g)
      fun mapPerm p =
        Perm.fromImages
          (Vector.tabulate (k, fn i =>
            case avlFind cmp (idxMap, act (Vector.sub (pts, i), p)) of
              SOME j => j
            | NONE =>
                MathError.raiseError
                  (MathError.Domain, "PermGroup.actionOnGSet",
                   "point image outside G-set")))
    in
      buildActionHom bdg (g, "PermGroup", k, mapPerm)
    end

  fun isoFromFaithfulAction (g : t, {image, hom, kernel} : action_result)
      : {image : t, iso : (Perm.t, Perm.t) MathMap.iso} =
    if not (isTrivial kernel) then
      MathError.raiseError (MathError.Domain, "PermGroup.isoFromFaithfulAction", "action is not faithful")
    else
      let
        val preFn =
          case #preimageOpt (#map hom) of
            SOME f => f
          | NONE => fn _ => NONE
        val bwd =
          MathMap.makeHom {
            kind = MathMap.GroupHom,
            map = MathMap.partialMap {
              domainName = "PermGroup(deg=" ^ Int.toString (#degree image) ^ ")",
              codomainName = "PermGroup(deg=" ^ Int.toString (#degree g) ^ ")",
              applyOpt = preFn,
              preimageOpt = SOME (#applyOpt (#map hom))
            },
            isInjectiveOpt = SOME true,
            isSurjectiveOpt = SOME true,
            kernelGensOpt = SOME [],
            imageGensOpt = SOME (#gens g)
          }
      in
        {image = image, iso = MathMap.makeIso (hom, bwd)}
      end

  fun regularAction (bdg : budget) (g : t) : {image : t, iso : (Perm.t, Perm.t) MathMap.iso} =
    let
      val {image, hom, kernel, ...} = actionOnCosets bdg (g, trivial (#degree g))
    in
      isoFromFaithfulAction (g, {image = image, hom = hom, kernel = kernel})
    end

  fun reduceDegree (bdg : budget) (g : t) : {image : t, iso : (Perm.t, Perm.t) MathMap.iso} =
    let
      val idIso = MathMap.makeIso (MathMap.identityHom (MathMap.GroupHom, "PermGroup"),
                                   MathMap.identityHom (MathMap.GroupHom, "PermGroup"))
      fun improve (cur : t, curIso : (Perm.t, Perm.t) MathMap.iso)
          : {image : t, iso : (Perm.t, Perm.t) MathMap.iso} =
        if isTrivial cur then
          if #degree cur > 1 then
            let val res = actionOnOrbit bdg (cur, [1]) in
              let val {image = im, iso = i2} = isoFromFaithfulAction (cur, res) in
                {image = im, iso = MathMap.composeIso (curIso, i2)}
              end
            end
          else {image = cur, iso = curIso}
        else
          let
            val supp = groupSupport cur
            val (cur1, iso1) =
              if List.length supp > 0 andalso List.length supp < #degree cur then
                let
                  val res = actionOnOrbit bdg (cur, supp)
                  val {image = im, iso = i2} = isoFromFaithfulAction (cur, res)
                in
                  (im, MathMap.composeIso (curIso, i2))
                end
              else (cur, curIso)
            val orbs = orbits cur1
          in
            if List.length orbs > 1 then
              (* Try single faithful orbit of smallest size first, then greedy union of orbits *)
              let
                val sortedOrbs = ListSort.sort (fn (a, b) => Int.compare (List.length a, List.length b)) orbs
                fun findSingle [] = NONE
                  | findSingle (orb :: rest) =
                      let val res = actionOnOrbit bdg (cur1, orb) in
                        if isTrivial (#kernel res) then SOME res
                        else findSingle rest
                      end
              in
                case findSingle sortedOrbs of
                  SOME res =>
                    let val {image = im, iso = i2} = isoFromFaithfulAction (cur1, res) in
                      improve (im, MathMap.composeIso (iso1, i2))
                    end
                | NONE =>
                    (* Greedy minimal subset of orbits with trivial kernel *)
                    let
                      fun greedy ([], chosen) = chosen
                        | greedy (orb :: rest, chosen) =
                            let
                              val chosen' = orb @ chosen
                              val res = actionOnOrbit bdg (cur1, chosen')
                            in
                              if isTrivial (#kernel res) then chosen'
                              else greedy (rest, chosen')
                            end
                      val subset = greedy (List.rev sortedOrbs, [])
                    in
                      if List.length subset < #degree cur1 then
                        let
                          val res = actionOnOrbit bdg (cur1, subset)
                          val {image = im, iso = i2} = isoFromFaithfulAction (cur1, res)
                        in
                          improve (im, MathMap.composeIso (iso1, i2))
                        end
                      else {image = cur1, iso = iso1}
                    end
              end
            else
              (* Transitive: check if any minimal block system gives a faithful smaller-degree action *)
              let
                fun findBlockFaithful [] = NONE
                  | findBlockFaithful (bs :: rest) =
                      let val res = actionOnBlocks bdg (cur1, bs) in
                        if isTrivial (#kernel res) then SOME res
                        else findBlockFaithful rest
                      end
              in
                case findBlockFaithful (minimalBlocks cur1) of
                  SOME res =>
                    let val {image = im, iso = i2} = isoFromFaithfulAction (cur1, res) in
                      improve (im, MathMap.composeIso (iso1, i2))
                    end
                | NONE => {image = cur1, iso = iso1}
              end
          end
    in
      improve (g, idIso)
    end

  (* ---- Subgroups, quotients, products, and homomorphisms ---- *)

  fun subgroup (bdg : budget) (g : t, gens : Perm.t list) : t =
    let
      val () =
        List.app
          (fn p =>
            if not (member (g, p)) then
              MathError.raiseError (MathError.Domain, "PermGroup.subgroup", "generator does not lie in parent group")
            else ())
          gens
    in
      fromGens bdg (#degree g, gens)
    end

  fun conjugateSubgroup (_ : budget) (h : t, x : Perm.t) : t =
    if Perm.degree x <> #degree h then
      MathError.raiseError (MathError.DimensionMismatch, "PermGroup.conjugateSubgroup", "degree mismatch")
    else
      let
        val ch' = Bsgs.conjugateBase (#bsgs h, x)
        val gens' = List.map (fn g => Perm.conjugate (g, x)) (#gens h)
      in
        {degree = #degree h,
         gens = gens',
         bsgs = ch',
         provenance = #provenance h,
         order = #order h}
      end

  fun normalClosure (bdg : budget) (g : t, h : t) : t =
    if #degree g <> #degree h then
      MathError.raiseError (MathError.DimensionMismatch, "PermGroup.normalClosure", "degree mismatch")
    else if isTrivial h then h
    else
      let
        val n = #degree g
        val gGens = #gens g
        fun bfs (cur : t, []) = cur
          | bfs (cur : t, x :: qs) =
              let
                fun conjAll ([], c, q2) = bfs (c, q2)
                  | conjAll (y :: ys, c, q2) =
                      let val z = Perm.conjugate (x, y) in
                        if member (c, z) then conjAll (ys, c, q2)
                        else
                          let val c' = fromGens bdg (n, z :: #gens c) in
                            conjAll (ys, c', z :: q2)
                          end
                      end
              in
                conjAll (gGens, cur, qs)
              end
      in
        bfs (h, #gens h)
      end

  fun commutatorSubgroup (bdg : budget) (h : t, k : t) : t =
    if #degree h <> #degree k then
      MathError.raiseError (MathError.DimensionMismatch, "PermGroup.commutatorSubgroup", "degree mismatch")
    else
      let
        val n = #degree h
        val comms =
          List.foldl
            (fn (x, acc) =>
              List.foldl (fn (y, acc2) => Perm.commutator (x, y) :: acc2) acc (#gens k))
            []
            (#gens h)
        val cleanComms = dedupGens comms
      in
        if List.null cleanComms then trivial n
        else
          let
            val hk = fromGens bdg (n, #gens h @ #gens k)
            val c0 = fromGens bdg (n, cleanComms)
          in
            normalClosure bdg (hk, c0)
          end
      end

  fun quotient (bdg : budget) (g : t, n : t) : {quot : t, hom : (Perm.t, Perm.t) MathMap.hom} =
    if not (isNormal (n, g)) then
      MathError.raiseError (MathError.Domain, "PermGroup.quotient", "subgroup is not normal")
    else if isTrivial n then
      {quot = g, hom = MathMap.identityHom (MathMap.GroupHom, "PermGroup")}
    else if equal (g, n) then
      let
        val q = trivial 1
        val id1 = Perm.identity 1
        val hom =
          MathMap.makeHom {
            kind = MathMap.GroupHom,
            map = MathMap.partialMap {
              domainName = "PermGroup",
              codomainName = "PermGroup(deg=1)",
              applyOpt = fn x => if member (g, x) then SOME id1 else NONE,
              preimageOpt = SOME (fn y => if y = id1 then SOME (Perm.identity (#degree g)) else NONE)
            },
            isInjectiveOpt = SOME (isTrivial g),
            isSurjectiveOpt = SOME true,
            kernelGensOpt = SOME (#gens g),
            imageGensOpt = SOME []
          }
      in
        {quot = q, hom = hom}
      end
    else
      let
        val {image, hom, ...} = actionOnCosets bdg (g, n)
        val {image = redImg, iso} = reduceDegree bdg image
      in
        {quot = redImg, hom = MathMap.composeHom (hom, #forward iso)}
      end

  fun directProduct (bdg : budget) (gs : t list) : {
    group : t,
    embeddings : (Perm.t, Perm.t) MathMap.hom list,
    projections : (Perm.t, Perm.t) MathMap.hom list
  } =
    let
      fun computeOffsets ([], off, acc) = (off, List.rev acc)
        | computeOffsets (g :: rest, off, acc) =
            computeOffsets (rest, off + #degree g, (off, #degree g, g) :: acc)
      val (totalDeg, specs) = computeOffsets (gs, 0, [])
      fun embedPerm (off : int, d : int, p : Perm.t) : Perm.t =
        let val vp = Perm.toImages p in
          Perm.fromImages
            (Vector.tabulate (totalDeg, fn i =>
              if i >= off andalso i < off + d then off + Vector.sub (vp, i - off)
              else i + 1))
        end
      fun projPerm (off : int, d : int, p : Perm.t) : Perm.t =
        let val vp = Perm.toImages p in
          Perm.fromImages (Vector.tabulate (d, fn i => Vector.sub (vp, off + i) - off))
        end
      val allGens =
        List.foldr
          (fn ((off, d, g), acc) =>
            List.map (fn s => embedPerm (off, d, s)) (#gens g) @ acc)
          []
          specs
      val prodGrp = fromGens bdg (totalDeg, allGens)
      val embeddings =
        List.map
          (fn (off, d, g) =>
            MathMap.makeHom {
              kind = MathMap.GroupHom,
              map = MathMap.partialMap {
                domainName = "PermGroup(deg=" ^ Int.toString d ^ ")",
                codomainName = "DirectProduct(deg=" ^ Int.toString totalDeg ^ ")",
                applyOpt = fn x => if member (g, x) then SOME (embedPerm (off, d, x)) else NONE,
                preimageOpt = SOME (fn y =>
                  if member (prodGrp, y) then
                    let
                      val x = projPerm (off, d, y)
                    in
                      if embedPerm (off, d, x) = y then SOME x else NONE
                    end
                  else NONE)
              },
              isInjectiveOpt = SOME true,
              isSurjectiveOpt = SOME (equal (prodGrp, fromGens bdg (totalDeg, List.map (fn s => embedPerm (off, d, s)) (#gens g)))),
              kernelGensOpt = SOME [],
              imageGensOpt = SOME (List.map (fn s => embedPerm (off, d, s)) (#gens g))
            })
          specs
      val projections =
        List.map
          (fn (off, d, g) =>
            MathMap.makeHom {
              kind = MathMap.GroupHom,
              map = MathMap.partialMap {
                domainName = "DirectProduct(deg=" ^ Int.toString totalDeg ^ ")",
                codomainName = "PermGroup(deg=" ^ Int.toString d ^ ")",
                applyOpt = fn y => if member (prodGrp, y) then SOME (projPerm (off, d, y)) else NONE,
                preimageOpt = SOME (fn x => if member (g, x) then SOME (embedPerm (off, d, x)) else NONE)
              },
              isInjectiveOpt = NONE,
              isSurjectiveOpt = SOME true,
              kernelGensOpt = NONE,
              imageGensOpt = SOME (#gens g)
            })
          specs
    in
      {group = prodGrp, embeddings = embeddings, projections = projections}
    end

  fun wreathProduct (bdg : budget) (g : t, h : t) : t =
    let
      val dg = #degree g
      val dh = #degree h
    in
      if dg = 0 orelse dh = 0 then trivial 0
      else
        let
          val degInf = IntInf.* (IntInf.fromInt dg, IntInf.fromInt dh)
          val () =
            if IntInf.> (degInf, IntInf.fromInt (#maxCosets bdg)) then
              MathError.raiseError
                (MathError.Budget, "PermGroup.wreathProduct",
                 "wreath product degree " ^ IntInf.toString degInf ^ " exceeds maxCosets budget")
            else ()
          val totalDeg = dg * dh
          (* Base group copies: one copy per orbit of H suffices *)
          val hOrbitReps = List.map List.hd (orbits h)
          fun baseCopy (j : int, a : Perm.t) : Perm.t =
            let
              val va = Perm.toImages a
              val off = (j - 1) * dg
            in
              Perm.fromImages
                (Vector.tabulate (totalDeg, fn idx =>
                  if idx >= off andalso idx < off + dg then
                    off + Vector.sub (va, idx - off)
                  else idx + 1))
            end
          fun topGen (b : Perm.t) : Perm.t =
            Perm.fromImages
              (Vector.tabulate (totalDeg, fn idx =>
                let
                  val blk = idx div dg + 1
                  val pos = idx mod dg + 1
                  val blk' = Perm.apply (b, blk)
                in
                  (blk' - 1) * dg + pos
                end))
          val baseGens =
            List.foldr
              (fn (j, acc) => List.map (fn a => baseCopy (j, a)) (#gens g) @ acc)
              []
              hOrbitReps
          val topGens = List.map topGen (#gens h)
        in
          fromGens bdg (totalDeg, baseGens @ topGens)
        end
    end

  fun wreathProductProductAction (bdg : budget) (g : t, h : t) : t =
    let
      val dg = #degree g
      val dh = #degree h
    in
      if dh = 0 then trivial 1
      else if dg = 0 then trivial 0
      else
        let
          val degInf = powInf (IntInf.fromInt dg, dh)
          val () =
            if IntInf.> (degInf, IntInf.fromInt (#maxCosets bdg)) then
              MathError.raiseError
                (MathError.Budget, "PermGroup.wreathProductProductAction",
                 "product-action wreath degree " ^ IntInf.toString degInf ^ " exceeds maxCosets budget")
            else ()
          val totalDeg = IntInf.toInt degInf
          val strides =
            let
              val arr = Array.array (dh, 1)
              fun fill i =
                if i >= dh then ()
                else (Array.update (arr, i, Array.sub (arr, i - 1) * dg); fill (i + 1))
              val () = if dh > 1 then fill 1 else ()
            in
              Array.vector arr
            end
          val hOrbitReps = List.map List.hd (orbits h)
          fun baseCopy (j1 : int, a : Perm.t) : Perm.t =
            let
              val stride = Vector.sub (strides, j1 - 1)
              val va = Perm.toImages a
            in
              Perm.fromImages
                (Vector.tabulate (totalDeg, fn x =>
                  let
                    val digit = (x div stride) mod dg
                    val digit' = Vector.sub (va, digit) - 1
                  in
                    x + (digit' - digit) * stride + 1
                  end))
            end
          fun topGen (b : Perm.t) : Perm.t =
            let val bInv = Perm.inv b in
              Perm.fromImages
                (Vector.tabulate (totalDeg, fn x =>
                  (* Output digit at coord k is input digit at coord k^(b^-1) *)
                  let
                    fun build (k, acc) =
                      if k >= dh then acc + 1
                      else
                        let
                          val srcCoord = Perm.apply (bInv, k + 1) - 1
                          val srcDigit = (x div Vector.sub (strides, srcCoord)) mod dg
                        in
                          build (k + 1, acc + srcDigit * Vector.sub (strides, k))
                        end
                  in
                    build (0, 0)
                  end))
            end
          val baseGens =
            List.foldr
              (fn (j, acc) => List.map (fn a => baseCopy (j, a)) (#gens g) @ acc)
              []
              hOrbitReps
          val topGens = List.map topGen (#gens h)
        in
          fromGens bdg (totalDeg, baseGens @ topGens)
        end
    end

  (* Internal lightweight BSGS-aligned intersection helper for non-surjective subdirectProduct. *)
  fun intersectInternal (bdg : budget) (g : t, h : t) : t =
    if isSubgroup (g, h) then g
    else if isSubgroup (h, g) then h
    else
      let
        val n = #degree g
        val baseG = Bsgs.base (#bsgs g)
        val chG = #bsgs g
        val chH = Bsgs.changeBase bdg (#bsgs h, baseG)
        val k = List.length baseG
        val baseVec = Vector.fromList baseG
        fun search (startLevel : int, known : t) : t =
          if startLevel < 0 then known
          else
            let
              val bpStart = Vector.sub (baseVec, startLevel)
              fun dfs (d : int, curG : Perm.t, curH : Perm.t, found : t) : t * bool =
                if d >= k then
                  if member (h, curG) andalso not (member (found, curG)) then
                    (fromGens bdg (n, curG :: #gens found), true)
                  else (found, false)
                else
                  let
                    val bp = Vector.sub (baseVec, d)
                    val orbG = Bsgs.basicOrbit (chG, d)
                    val orbH = Bsgs.basicOrbit (chH, d)
                    (* Candidate images of bp: (orbG^curG) cap (orbH^curH) *)
                    val imgsH = Array.array (n, false)
                    val () = List.app (fn w => Array.update (imgsH, Perm.apply (curH, w) - 1, true)) orbH
                    fun tryPts [] = (found, false)
                      | tryPts (w :: ws) =
                          let val gamma = Perm.apply (curG, w) in
                            if not (Array.sub (imgsH, gamma - 1)) then tryPts ws
                            else if d = startLevel andalso gamma = bpStart then tryPts ws
                            else
                              let
                                val wH = Perm.apply (Perm.inv curH, gamma)
                              in
                                case (Bsgs.cosetRep (chG, d, w), Bsgs.cosetRep (chH, d, wH)) of
                                  (SOME uG, SOME uH) =>
                                    let
                                      val (found', hit) =
                                        dfs (d + 1, Perm.compose (uG, curG), Perm.compose (uH, curH), found)
                                    in
                                      if hit andalso d > startLevel then (found', true)
                                      else if hit then tryPts ws
                                      else tryPts ws
                                    end
                                | _ => tryPts ws
                              end
                          end
                  in
                    tryPts orbG
                  end
              val (known', _) = dfs (startLevel, Perm.identity n, Perm.identity n, known)
            in
              search (startLevel - 1, known')
            end
      in
        search (k - 1, trivial n)
      end

  fun subdirectProduct (bdg : budget)
      (g1 : t, g2 : t, h1 : (Perm.t, Perm.t) MathMap.hom, h2 : (Perm.t, Perm.t) MathMap.hom) : t =
    let
      val n1 = #degree g1
      val n2 = #degree g2
      val m1 = Perm.degree (MathMap.applyHom (h1, Perm.identity n1))
      val m2 = Perm.degree (MathMap.applyHom (h2, Perm.identity n2))
      val () =
        if m1 <> m2 then
          MathError.raiseError
            (MathError.DimensionMismatch, "PermGroup.subdirectProduct",
             "homomorphism codomain degrees differ: " ^ Int.toString m1 ^ " vs " ^ Int.toString m2)
        else ()
      val act1 = buildActionHom bdg (g1, "G1", m1, fn x => MathMap.applyHom (h1, x))
      val act2 = buildActionHom bdg (g2, "G2", m2, fn y => MathMap.applyHom (h2, y))
      val commonImg = intersectInternal bdg (#image act1, #image act2)
      val totalDeg = n1 + n2
      fun pairPerm (p1 : Perm.t, p2 : Perm.t) : Perm.t =
        let
          val v1 = Perm.toImages p1
          val v2 = Perm.toImages p2
        in
          Perm.fromImages
            (Vector.tabulate (totalDeg, fn i =>
              if i < n1 then Vector.sub (v1, i)
              else n1 + Vector.sub (v2, i - n1)))
        end
      val id1 = Perm.identity n1
      val id2 = Perm.identity n2
      val k1Gens = List.map (fn k => pairPerm (k, id2)) (#gens (#kernel act1))
      val k2Gens = List.map (fn k => pairPerm (id1, k)) (#gens (#kernel act2))
      val diagGens =
        List.map
          (fn z =>
            case (MathMap.preimageHom (#hom act1, z), MathMap.preimageHom (#hom act2, z)) of
              (SOME x, SOME y) => pairPerm (x, y)
            | _ =>
                MathError.raiseError
                  (MathError.Domain, "PermGroup.subdirectProduct",
                   "failed to lift common image generator"))
          (#gens commonImg)
    in
      fromGens bdg (totalDeg, k1Gens @ k2Gens @ diagGens)
    end

  fun semidirectProduct (bdg : budget) (nGrp : t, hGrp : t, act : Perm.t * Perm.t -> Perm.t) : t =
    let
      val nOrd = #order nGrp
      val dh = #degree hGrp
      val totalInf = IntInf.+ (nOrd, IntInf.fromInt dh)
      val () =
        if IntInf.> (totalInf, IntInf.fromInt (#maxCosets bdg)) then
          MathError.raiseError
            (MathError.Budget, "PermGroup.semidirectProduct",
             "semidirect permutation degree " ^ IntInf.toString totalInf ^ " exceeds maxCosets budget")
        else ()
      (* Validate automorphism and right-action axioms on generators *)
      val () =
        List.app
          (fn y =>
            List.app
              (fn x =>
                let val xy = act (x, y) in
                  if not (member (nGrp, xy)) then
                    MathError.raiseError
                      (MathError.Domain, "PermGroup.semidirectProduct",
                       "action does not preserve normal subgroup N")
                  else ()
                end)
              (#gens nGrp))
          (#gens hGrp)
      val () =
        List.app
          (fn y =>
            List.app
              (fn x1 =>
                List.app
                  (fn x2 =>
                    if act (Perm.compose (x1, x2), y) <> Perm.compose (act (x1, y), act (x2, y)) then
                      MathError.raiseError
                        (MathError.Domain, "PermGroup.semidirectProduct",
                         "action is not an automorphism of N")
                    else ())
                  (#gens nGrp))
              (#gens nGrp))
          (#gens hGrp)
      val () =
        List.app
          (fn y1 =>
            List.app
              (fn y2 =>
                List.app
                  (fn x =>
                    if act (act (x, y1), y2) <> act (x, Perm.compose (y1, y2)) then
                      MathError.raiseError
                        (MathError.Domain, "PermGroup.semidirectProduct",
                         "action does not satisfy right-action law (x^y1)^y2 = x^(y1*y2)")
                    else ())
                  (#gens nGrp))
              (#gens hGrp))
          (#gens hGrp)
      val nElems = Vector.fromList (elements bdg nGrp)
      val kN = Vector.length nElems
      val elemMap =
        let
          fun ins (i, m) =
            if i >= kN then m
            else ins (i + 1, avlInsert comparePerm (m, Vector.sub (nElems, i), i + 1))
        in
          ins (0, Leaf)
        end
      fun idxOfElem e =
        case avlFind comparePerm (elemMap, e) of
          SOME i => i
        | NONE =>
            MathError.raiseError
              (MathError.Domain, "PermGroup.semidirectProduct",
               "element outside N during action construction")
      val totalDeg = kN + dh
      (* (x, 1) acts on N by right multiplication u |-> u * x, trivially on H *)
      fun nGenPerm (x : Perm.t) : Perm.t =
        Perm.fromImages
          (Vector.tabulate (totalDeg, fn i =>
            if i < kN then idxOfElem (Perm.compose (Vector.sub (nElems, i), x))
            else i + 1))
      (* (1, y) acts on N by u |-> act(u, y) and on H's points by y *)
      fun hGenPerm (y : Perm.t) : Perm.t =
        let val vy = Perm.toImages y in
          Perm.fromImages
            (Vector.tabulate (totalDeg, fn i =>
              if i < kN then idxOfElem (act (Vector.sub (nElems, i), y))
              else kN + Vector.sub (vy, i - kN)))
        end
      val allGens =
        List.map nGenPerm (#gens nGrp) @ List.map hGenPerm (#gens hGrp)
    in
      fromGens bdg (totalDeg, allGens)
    end

  (* ---- General homomorphisms via Shadow-BSGS Schreier-Sims verification ---- *)

  fun homFromImages (bdg : budget) (g : t, dst : 'g RingCtx.group_ctx, images : 'g list)
      : (Perm.t, 'g) MathMap.hom =
    let
      val gens = #gens g
      val () =
        if List.length images <> List.length gens then
          MathError.raiseError
            (MathError.Domain, "PermGroup.homFromImages",
             "number of images does not match number of generators")
        else ()
      val n = #degree g
      val idDst = #identity dst
      val mulDst = #mul dst
      val invDst = #inv dst
      val isIdDst = #isIdentity dst
      val maxSteps = #maxIters (#math bdg)

      type 'a slevel = {
        basePt : int,
        gens : (Perm.t * 'a) list,
        orbit : int vector,
        parent : int vector,
        edge : (Perm.t * 'a) option vector
      }

      fun buildSLevel (bp : int, pgens : (Perm.t * 'g) list) : 'g slevel =
        let
          val parArr = Array.array (n, 0)
          val edgeArr : (Perm.t * 'g) option array = Array.array (n, NONE)
          val orbArr = Array.array (n, 0)
          val () = Array.update (parArr, bp - 1, ~1)
          val () = Array.update (orbArr, 0, bp)
          fun bfs (head, tail) =
            if head >= tail then tail
            else
              let
                val pt = Array.sub (orbArr, head)
                fun step ([], t) = t
                  | step ((s, sImg) :: rest, t) =
                      let val nxt = Perm.apply (s, pt) in
                        if Array.sub (parArr, nxt - 1) = 0 then
                          (Array.update (parArr, nxt - 1, pt);
                           Array.update (edgeArr, nxt - 1, SOME (s, sImg));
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

      fun sCosetRep (lev : 'g slevel, pt : int) : (Perm.t * 'g) option =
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
          in
            SOME (List.foldl
              (fn ((ep, ei), (ap, ai)) => (Perm.compose (ap, ep), mulDst (ai, ei)))
              (Perm.identity n, idDst)
              path)
          end

      fun siftShadow (levs : 'g slevel vector, startIdx : int, x : Perm.t, xImg : 'g)
          : Perm.t * 'g =
        let
          val k = Vector.length levs
          fun go (i, curP, curI) =
            if Perm.isIdentity curP orelse i >= k then (curP, curI)
            else
              let
                val lev = Vector.sub (levs, i)
                val imgPt = Perm.apply (curP, #basePt lev)
              in
                if imgPt = #basePt lev then go (i + 1, curP, curI)
                else
                  case sCosetRep (lev, imgPt) of
                    NONE => (curP, curI)
                  | SOME (u, uImg) =>
                      go (i + 1, Perm.compose (curP, Perm.inv u), mulDst (curI, invDst uImg))
              end
        in
          go (startIdx, x, xImg)
        end

      fun firstMovedPt (p : Perm.t) : int option =
        let
          val v = Perm.toImages p
          fun go i =
            if i >= n then NONE
            else if Vector.sub (v, i) <> i + 1 then SOME (i + 1)
            else go (i + 1)
        in
          go 0
        end

      fun insertShadow (levs : 'g slevel vector, startIdx : int, s : Perm.t, sImg : 'g)
          : 'g slevel vector * int =
        let
          val k = Vector.length levs
          fun findEnd i =
            if i >= k then k
            else if Perm.apply (s, #basePt (Vector.sub (levs, i))) = #basePt (Vector.sub (levs, i)) then
              findEnd (i + 1)
            else i
          val stopIdx = findEnd startIdx
          val listL = Vector.foldr op:: [] levs
          fun upd (i, []) =
                if stopIdx = k then
                  (case firstMovedPt s of
                     NONE => []
                   | SOME bp => [buildSLevel (bp, [(s, sImg)])])
                else []
            | upd (i, lev :: rest) =
                if i < startIdx orelse i > stopIdx then lev :: upd (i + 1, rest)
                else buildSLevel (#basePt lev, (s, sImg) :: #gens lev) :: upd (i + 1, rest)
          val levs' = Vector.fromList (upd (0, listL))
          val touched = if stopIdx = k then Vector.length levs' - 1 else stopIdx
        in
          (levs', touched)
        end

      fun addPair (levs, p, pImg) =
        let val (remP, remI) = siftShadow (levs, 0, p, pImg) in
          if Perm.isIdentity remP then
            if isIdDst remI then levs
            else
              MathError.raiseError
                (MathError.Domain, "PermGroup.homFromImages",
                 "generator images violate group relation")
          else
            #1 (insertShadow (levs, 0, remP, remI))
        end

      fun zipPairs ([], []) = []
        | zipPairs (a :: xs, b :: ys) = (a, b) :: zipPairs (xs, ys)
        | zipPairs _ = []

      val initShadow =
        List.foldl (fn ((p, pImg), levs) => addPair (levs, p, pImg)) (Vector.fromList []) (zipPairs (gens, images))

      fun complete (i : int, levs : 'g slevel vector, steps : int) : 'g slevel vector =
        if i < 0 then levs
        else if steps > maxSteps then
          MathError.raiseError (MathError.Budget, "PermGroup.homFromImages", "homomorphism verification exceeded budget")
        else
          let
            val lev = Vector.sub (levs, i)
            val orb = #orbit lev
            val orbLen = Vector.length orb
            val pgens = #gens lev
            fun scanOrb (oIdx, st) =
              if oIdx >= orbLen then (NONE, st)
              else
                let
                  val pt = Vector.sub (orb, oIdx)
                  val (u, uImg) =
                    case sCosetRep (lev, pt) of
                      SOME r => r
                    | NONE => (Perm.identity n, idDst)
                  fun scanG ([], sCount) = scanOrb (oIdx + 1, sCount)
                    | scanG ((s, sImg) :: rest, sCount) =
                        let
                          val pt' = Perm.apply (s, pt)
                          val (u', u'Img) =
                            case sCosetRep (lev, pt') of
                              SOME r => r
                            | NONE => (Perm.identity n, idDst)
                          val sg = Perm.compose (Perm.compose (u, s), Perm.inv u')
                          val sgImg = mulDst (mulDst (uImg, sImg), invDst u'Img)
                          val (remP, remI) = siftShadow (levs, i + 1, sg, sgImg)
                        in
                          if Perm.isIdentity remP then
                            if isIdDst remI then scanG (rest, sCount + 1)
                            else
                              MathError.raiseError
                                (MathError.Domain, "PermGroup.homFromImages",
                                 "generator images do not extend to a homomorphism")
                          else
                            (SOME (remP, remI), sCount + 1)
                        end
                in
                  scanG (pgens, st)
                end
            val (foundOpt, steps') = scanOrb (0, steps)
          in
            case foundOpt of
              NONE => complete (i - 1, levs, steps')
            | SOME (newP, newI) =>
                let val (levs', touched) = insertShadow (levs, i + 1, newP, newI) in
                  complete (touched, levs', steps')
                end
          end

      val shadowChain = complete (Vector.length initShadow - 1, initShadow, 0)
      val kChain = Vector.length shadowChain

      fun evalOpt (x : Perm.t) : 'g option =
        if Perm.degree x <> n then NONE
        else
          let
            fun go (i, cur, accImg) =
              if i >= kChain then
                if Perm.isIdentity cur then SOME accImg else NONE
              else
                let
                  val lev = Vector.sub (shadowChain, i)
                  val pt = Perm.apply (cur, #basePt lev)
                in
                  if pt = #basePt lev then go (i + 1, cur, accImg)
                  else
                    case sCosetRep (lev, pt) of
                      NONE => NONE
                    | SOME (u, uImg) =>
                        go (i + 1, Perm.compose (cur, Perm.inv u), mulDst (uImg, accImg))
                end
          in
            go (0, x, idDst)
          end
    in
      MathMap.makeHom {
        kind = MathMap.GroupHom,
        map = MathMap.partialMap {
          domainName = "PermGroup(deg=" ^ Int.toString n ^ ")",
          codomainName = #name dst,
          applyOpt = evalOpt,
          preimageOpt = NONE
        },
        isInjectiveOpt = NONE,
        isSurjectiveOpt = NONE,
        kernelGensOpt = NONE,
        imageGensOpt = SOME images
      }
    end

  fun homKernel (bdg : budget)
      (g : t, hom : (Perm.t, 'g) MathMap.hom, eqDst : 'g * 'g -> bool) : t =
    let
      val n = #degree g
      val idN = Perm.identity n
      val idDst = MathMap.applyHom (hom, idN)
      val gens = #gens g
      val maxCos = #maxCosets bdg
      (* BFS over cosets of ker(hom) in g; Schreier generators r * s * r'^-1 generate ker(hom)! *)
      fun findRep ([], _) = NONE
        | findRep ((r, img) :: rest, targetImg) =
            if eqDst (img, targetImg) then SOME r else findRep (rest, targetImg)
      fun bfs ([], _, _, kern) = kern
        | bfs (r :: qs, cosets, cosCount, kern) =
            let
              fun step ([], q2, cs, cnt, kGrp) = bfs (q2, cs, cnt, kGrp)
                | step (s :: ss, q2, cs, cnt, kGrp) =
                    let
                      val w = Perm.compose (r, s)
                      val imgW = MathMap.applyHom (hom, w)
                    in
                      case findRep (cs, imgW) of
                        SOME r' =>
                          let val kElem = Perm.compose (w, Perm.inv r') in
                            if member (kGrp, kElem) then step (ss, q2, cs, cnt, kGrp)
                            else step (ss, q2, cs, cnt, fromGens bdg (n, kElem :: #gens kGrp))
                          end
                      | NONE =>
                          let val cnt' = cnt + 1 in
                            GroupBudget.checkCosets (bdg, "PermGroup.homKernel", cnt');
                            step (ss, w :: q2, (w, imgW) :: cs, cnt', kGrp)
                          end
                    end
            in
              step (gens, qs, cosets, cosCount, kern)
            end
    in
      bfs ([idN], [(idN, idDst)], 1, trivial n)
    end
end
