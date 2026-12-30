(* Automorphism groups (`H74`) for finite permutation, soluble PC, and abelian
   groups via Hillar-Rhea abelian matrix generators, Eick-Leedham-Green-O'Brien
   p-group lifting, Cannon-Holt radical lifting, and centralizer-orbit-reduced
   invariant search.

   Zero hidden `ref` caches. Right-action convention throughout:
   `compose (f, h)(x) = h (f x)` and `innerAutomorphism (aut, g)(x) = g^-1 * x * g`.

   Implements: AUTO_GROUP where type perm_group = PermGroup.t and type pc_group = PcGroup.t and type pc_elt = PcGroup.elt *)
structure AutoGroup :>
  AUTO_GROUP
    where type perm_group = PermGroup.t
    and type pc_group = PcGroup.t
    and type pc_elt = PcGroup.elt =
struct
  structure E = MathError
  structure MM = MathMap
  structure AG = AbelianGroup
  structure PG = PermGroup
  structure PB = PermBacktrack
  structure PS = PermSubgroups
  structure PC = PcGroup
  structure PCC = PcCollector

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
  type pc_elt = PC.elt

  type 'g auto = {
    domainName : string,
    groupGens : 'g vector,
    genImages : 'g vector,
    invGenImages : 'g vector,
    fwd : 'g -> 'g,
    bwd : 'g -> 'g,
    eqElem : 'g * 'g -> bool,
    cmpElem : 'g * 'g -> order,
    rebuild : 'g vector -> ('g -> 'g)
  }

  type 'g perm_rep_data = {
    permGroup : PG.t,
    innPermGroup : PG.t,
    toPerm : 'g auto -> Perm.t,
    fromPerm : Perm.t -> 'g auto
  }

  type 'g t = {
    domainName : string,
    groupOrder : IntInf.int,
    groupGens : 'g vector,
    groupCtx : 'g RingCtx.group_ctx,
    autOrder : IntInf.int,
    innOrder : IntInf.int,
    gens : 'g auto list,
    innGens : 'g auto list,
    idAuto : 'g auto,
    mkInner : 'g -> 'g auto,
    findInner : 'g auto -> 'g option,
    permData : 'g perm_rep_data
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Small purely functional balanced map (AVL) ---- *)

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

  (* ---- Generic comparators and integer utilities ---- *)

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
                | c => c
          in
            go 0
          end
      | c => c
    end

  fun cmpIntInfVec (a : IntInf.int vector, b : IntInf.int vector) : order =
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
                case IntInf.compare (Vector.sub (a, i), Vector.sub (b, i)) of
                  EQUAL => go (i + 1)
                | c => c
          in
            go 0
          end
      | c => c
    end

  fun cmpList (cmp : 'a * 'a -> order) (xs : 'a list, ys : 'a list) : order =
    case (xs, ys) of
      ([], []) => EQUAL
    | ([], _) => LESS
    | (_, []) => GREATER
    | (x :: xr, y :: yr) =>
        (case cmp (x, y) of
           EQUAL => cmpList cmp (xr, yr)
         | c => c)

  fun cmpPair (c1 : 'a * 'a -> order, c2 : 'b * 'b -> order) ((a1, b1), (a2, b2)) : order =
    case c1 (a1, a2) of
      EQUAL => c2 (b1, b2)
    | c => c

  fun cmpPerm (p : Perm.t, q : Perm.t) : order =
    cmpIntVec (Perm.toImages p, Perm.toImages q)

  fun cmpPcElt (a : PC.elt, b : PC.elt) : order =
    cmpIntVec (PC.exponents a, PC.exponents b)

  fun cmpAbElt (a : AG.elt, b : AG.elt) : order =
    cmpIntInfVec (AG.toCoords a, AG.toCoords b)

  fun mergeSort (cmp : 'a * 'a -> order) (xs : 'a list) : 'a list =
    let
      fun merge ([], ys) = ys
        | merge (xs, []) = xs
        | merge (x :: xr, y :: yr) =
            case cmp (x, y) of
              GREATER => y :: merge (x :: xr, yr)
            | _ => x :: merge (xr, y :: yr)
      fun split ([], a, b) = (a, b)
        | split ([x], a, b) = (x :: a, b)
        | split (x :: y :: rest, a, b) = split (rest, x :: a, y :: b)
      fun sort [] = []
        | sort [x] = [x]
        | sort ys =
            let val (l, r) = split (ys, [], []) in
              merge (sort l, sort r)
            end
    in
      sort xs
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

  fun modPos (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val r = IntInf.rem (a, m) in
      if IntInf.< (r, zeroI) then IntInf.+ (r, m) else r
    end

  fun powModInf (b : IntInf.int, e : IntInf.int, m : IntInf.int) : IntInf.int =
    let
      fun go (base, exp, acc) =
        if IntInf.<= (exp, zeroI) then acc
        else if IntInf.rem (exp, twoI) = oneI then
          go (modPos (IntInf.* (base, base), m), IntInf.quot (exp, twoI), modPos (IntInf.* (acc, base), m))
        else
          go (modPos (IntInf.* (base, base), m), IntInf.quot (exp, twoI), acc)
    in
      go (modPos (b, m), e, oneI)
    end

  fun invModInf (a : IntInf.int, m : IntInf.int) : IntInf.int =
    let val {g, u, ...} = FactorInt.gcdExt (modPos (a, m), m) in
      if g <> oneI then
        E.raiseError (E.Domain, "AutoGroup.invModInf", "element not invertible modulo modulus")
      else
        modPos (u, m)
    end

  fun primRootOddPrimePower (p : IntInf.int, a : int) : IntInf.int =
    let
      val pm1 = IntInf.- (p, oneI)
      val facs = #factors (FactorInt.factorInt pm1)
      val p2 = IntInf.* (p, p)
      fun isPrimModP g =
        List.all (fn (q, _) => powModInf (g, IntInf.quot (pm1, q), p) <> oneI) facs
      fun findG g =
        if isPrimModP g then g else findG (IntInf.+ (g, oneI))
      val g0 = findG twoI
    in
      if a <= 1 then g0
      else if powModInf (g0, pm1, p2) = oneI then IntInf.+ (g0, p)
      else g0
    end

  fun unitGensPrimePower (p : IntInf.int, a : int) : IntInf.int list =
    if p = twoI then
      if a <= 1 then []
      else if a = 2 then [IntInf.fromInt 3]
      else [IntInf.- (powInf (twoI, a), oneI), IntInf.fromInt 5]
    else
      [primRootOddPrimePower (p, a)]

  (* ---- Core automorphism operations ---- *)

  fun apply (f : 'g auto, x : 'g) : 'g = #fwd f x

  fun applyInv (f : 'g auto, y : 'g) : 'g = #bwd f y

  fun sameGenVec (eq : 'g * 'g -> bool, v1 : 'g vector, v2 : 'g vector) : bool =
    let
      val n = Vector.length v1
    in
      n = Vector.length v2
      andalso
      let
        fun go i =
          if i >= n then true
          else eq (Vector.sub (v1, i), Vector.sub (v2, i)) andalso go (i + 1)
      in
        go 0
      end
    end

  fun equalAuto (f : 'g auto, h : 'g auto) : bool =
    let
      val eq = #eqElem f
    in
      if sameGenVec (eq, #groupGens f, #groupGens h) then
        sameGenVec (eq, #genImages f, #genImages h)
      else
        let
          val gs1 = #groupGens f
          val gs2 = #groupGens h
          val ok1 = Vector.all (fn g => eq (#fwd f g, #fwd h g)) gs1
          val ok2 = Vector.all (fn g => eq (#fwd f g, #fwd h g)) gs2
        in
          ok1 andalso ok2
        end
    end

  fun inv (f : 'g auto) : 'g auto =
    {
      domainName = #domainName f,
      groupGens = #groupGens f,
      genImages = #invGenImages f,
      invGenImages = #genImages f,
      fwd = #bwd f,
      bwd = #fwd f,
      eqElem = #eqElem f,
      cmpElem = #cmpElem f,
      rebuild = #rebuild f
    }

  fun compose (f : 'g auto, h : 'g auto) : 'g auto =
    let
      val eq = #eqElem f
      val gs = #groupGens f
      val newImgs =
        if sameGenVec (eq, gs, #groupGens h) then
          Vector.map (#fwd h) (#genImages f)
        else
          Vector.map (fn g => #fwd h (#fwd f g)) gs
      val newInvImgs =
        if sameGenVec (eq, gs, #groupGens h) then
          Vector.map (#bwd f) (#invGenImages h)
        else
          Vector.map (fn g => #bwd f (#bwd h g)) gs
      val reb = #rebuild f
    in
      {
        domainName = #domainName f,
        groupGens = gs,
        genImages = newImgs,
        invGenImages = newInvImgs,
        fwd = reb newImgs,
        bwd = reb newInvImgs,
        eqElem = eq,
        cmpElem = #cmpElem f,
        rebuild = reb
      }
    end

  fun identityOfAuto (f : 'g auto) : 'g auto =
    {
      domainName = #domainName f,
      groupGens = #groupGens f,
      genImages = #groupGens f,
      invGenImages = #groupGens f,
      fwd = fn x => x,
      bwd = fn x => x,
      eqElem = #eqElem f,
      cmpElem = #cmpElem f,
      rebuild = #rebuild f
    }

  fun pow (f : 'g auto, k : IntInf.int) : 'g auto =
    if k = zeroI then identityOfAuto f
    else if IntInf.< (k, zeroI) then pow (inv f, IntInf.~ k)
    else
      let
        fun go (base, exp, accOpt) =
          if exp = zeroI then
            (case accOpt of SOME a => a | NONE => identityOfAuto f)
          else
            let
              val acc' =
                if IntInf.rem (exp, twoI) = oneI then
                  (case accOpt of
                     NONE => SOME base
                   | SOME a => SOME (compose (a, base)))
                else accOpt
              val q = IntInf.quot (exp, twoI)
            in
              if q = zeroI then
                (case acc' of SOME a => a | NONE => identityOfAuto f)
              else
                go (compose (base, base), q, acc')
            end
      in
        go (f, k, NONE)
      end

  fun toMathIso (f : 'g auto) : ('g, 'g) MM.iso =
    let
      val fwdHom =
        MM.makeHom {
          kind = MM.GroupHom,
          map = MM.totalMap {
            domainName = #domainName f,
            codomainName = #domainName f,
            apply = #fwd f,
            preimageOpt = SOME (fn y => SOME (#bwd f y))
          },
          isInjectiveOpt = SOME true,
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [],
          imageGensOpt = SOME (Vector.foldr (op ::) [] (#genImages f))
        }
      val bwdHom =
        MM.makeHom {
          kind = MM.GroupHom,
          map = MM.totalMap {
            domainName = #domainName f,
            codomainName = #domainName f,
            apply = #bwd f,
            preimageOpt = SOME (fn x => SOME (#fwd f x))
          },
          isInjectiveOpt = SOME true,
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [],
          imageGensOpt = SOME (Vector.foldr (op ::) [] (#invGenImages f))
        }
    in
      MM.makeIso (fwdHom, bwdHom)
    end

  (* ---- Inspection on `'g t` ---- *)

  fun order (aut : 'g t) : IntInf.int = #autOrder aut

  fun outerOrder (aut : 'g t) : IntInf.int = IntInf.quot (#autOrder aut, #innOrder aut)

  fun generators (aut : 'g t) : 'g auto list = #gens aut

  fun innerGenerators (aut : 'g t) : 'g auto list = #innGens aut

  fun identity (aut : 'g t) : 'g auto = #idAuto aut

  fun isInner (aut : 'g t, f : 'g auto) : 'g option = #findInner aut f

  fun innerAutomorphism (aut : 'g t, g : 'g) : 'g auto = #mkInner aut g

  fun groupCtx (aut : 'g t) : 'g auto RingCtx.group_ctx =
    let
      val pd = #permData aut
      val pg = #permGroup pd
      val toP = #toPerm pd
      val fromP = #fromPerm pd
      val idA = #idAuto aut
    in
      {
        name = "Aut(" ^ #domainName aut ^ ")",
        isAbelian = PG.isAbelian pg,
        identity = idA,
        isIdentity = fn f => equalAuto (f, idA),
        equal = equalAuto,
        compare = fn (f, h) => cmpPerm (toP f, toP h),
        toString = fn f => "Auto(" ^ #domainName f ^ ")",
        mul = compose,
        inv = inv,
        pow = pow,
        orderOpt = SOME (#autOrder aut),
        randomOpt = SOME (fn rng =>
          let val (p, rng') = PG.random (pg, rng) in
            (fromP p, rng')
          end)
      }
    end

  fun permRep (_ : budget) (aut : 'g t) : {permGroup : perm_group, iso : ('g auto, Perm.t) MM.iso} =
    let
      val pd = #permData aut
      val pg = #permGroup pd
      val toP = #toPerm pd
      val fromP = #fromPerm pd
      val autName = "Aut(" ^ #domainName aut ^ ")"
      val permName = "PermGroup(deg=" ^ Int.toString (PG.degree pg) ^ ")"
      val fwdHom =
        MM.makeHom {
          kind = MM.GroupHom,
          map = MM.totalMap {
            domainName = autName,
            codomainName = permName,
            apply = toP,
            preimageOpt = SOME (fn p => if PG.member (pg, p) then SOME (fromP p) else NONE)
          },
          isInjectiveOpt = SOME true,
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [],
          imageGensOpt = SOME (List.map toP (#gens aut))
        }
      val bwdHom =
        MM.makeHom {
          kind = MM.GroupHom,
          map = MM.partialMap {
            domainName = permName,
            codomainName = autName,
            applyOpt = fn p => if PG.member (pg, p) then SOME (fromP p) else NONE,
            preimageOpt = SOME (fn f => SOME (toP f))
          },
          isInjectiveOpt = SOME true,
          isSurjectiveOpt = SOME true,
          kernelGensOpt = SOME [],
          imageGensOpt = SOME (#gens aut)
        }
    in
      {permGroup = pg, iso = MM.makeIso (fwdHom, bwdHom)}
    end

  fun outerGroup (bdg : budget) (aut : 'g t)
      : {permGroup : perm_group, hom : ('g auto, Perm.t) MM.hom} =
    let
      val pd = #permData aut
      val pg = #permGroup pd
      val innPg = #innPermGroup pd
      val {quot, hom = qHom} = PG.quotient bdg (pg, innPg)
      val {iso = repIso, ...} = permRep bdg aut
      val fullHom = MM.composeHom (#forward repIso, qHom)
    in
      {permGroup = quot, hom = fullHom}
    end

  (* ---- Faithful permutation representation + Inn(G) shadow lift builder ---- *)

  fun buildAutBundle
      (bdg : budget)
      {domainName : string,
       groupOrder : IntInf.int,
       groupGens : 'g vector,
       groupCtx : 'g RingCtx.group_ctx,
       idAuto : 'g auto,
       autGens : 'g auto list,
       innGenPairs : ('g * 'g auto) list,
       seedDomain : 'g list,
       rebuild : 'g vector -> ('g -> 'g)} : 'g t =
    let
      val eqG = #equal groupCtx
      val cmpG = #compare groupCtx
      val mulG = #mul groupCtx
      val invG = #inv groupCtx
      val idG = #identity groupCtx
      val allGens =
        List.filter (fn f => not (equalAuto (f, idAuto)))
          (List.map #2 innGenPairs @ autGens)
      val allGensAndInvs =
        List.foldr (fn (f, acc) => f :: inv f :: acc) [] allGens

      (* Build Aut(G)-invariant domain Omega containing groupGens (so action is faithful). *)
      val initialSeeds =
        let
          fun addUniq ([], t, acc) = (t, acc)
            | addUniq (x :: xs, t, acc) =
                case avlFind cmpG (t, x) of
                  SOME _ => addUniq (xs, t, acc)
                | NONE => addUniq (xs, avlInsert cmpG (t, x, ()), x :: acc)
          val gList = Vector.foldr (op ::) [] groupGens
          val (t1, a1) = addUniq (gList, Leaf, [])
          val (_, a2) = addUniq (seedDomain, t1, a1)
        in
          List.rev a2
        end

      val (omegaVec, omegaMap) =
        if null initialSeeds then
          (Vector.fromList [idG], avlInsert cmpG (Leaf, idG, 1))
        else
          let
            fun initMap ([], idx, m, revL) = (idx, m, revL)
              | initMap (x :: xs, idx, m, revL) =
                  initMap (xs, idx + 1, avlInsert cmpG (m, x, idx), x :: revL)
            val (n0, m0, r0) = initMap (initialSeeds, 1, Leaf, [])
            fun bfs ([], _, curIdx, m, revL) = (Vector.fromList (List.rev revL), m)
              | bfs (x :: qs, back, curIdx, m, revL) =
                  let
                    fun step ([], bk, ci, mm, rl) =
                          (case qs of
                             [] => bfs (List.rev bk, [], ci, mm, rl)
                           | _ => bfs (qs, bk, ci, mm, rl))
                      | step (f :: fs, bk, ci, mm, rl) =
                          let val y = apply (f, x) in
                            case avlFind cmpG (mm, y) of
                              SOME _ => step (fs, bk, ci, mm, rl)
                            | NONE =>
                                (GroupBudget.checkCosets (bdg, "AutoGroup.buildAutBundle", ci);
                                 step (fs, y :: bk, ci + 1, avlInsert cmpG (mm, y, ci), y :: rl))
                          end
                  in
                    step (allGensAndInvs, back, curIdx, m, revL)
                  end
          in
            bfs (initialSeeds, [], n0, m0, r0)
          end

      val omegaDeg = Vector.length omegaVec
      val genPosVec =
        Vector.map
          (fn g =>
            case avlFind cmpG (omegaMap, g) of
              SOME idx => idx
            | NONE => E.raiseError (E.Domain, "AutoGroup.buildAutBundle", "generator missing from domain"))
          groupGens

      fun autoToPerm (f : 'g auto) : Perm.t =
        Perm.fromImages
          (Vector.tabulate (omegaDeg, fn i =>
            let val img = apply (f, Vector.sub (omegaVec, i)) in
              case avlFind cmpG (omegaMap, img) of
                SOME idx => idx
              | NONE => E.raiseError (E.Domain, "AutoGroup.permRep", "automorphism does not preserve domain")
            end))

      fun permToAuto (p : Perm.t) : 'g auto =
        let
          val pInv = Perm.inv p
          val imgs = Vector.map (fn pos => Vector.sub (omegaVec, Perm.apply (p, pos) - 1)) genPosVec
          val invImgs = Vector.map (fn pos => Vector.sub (omegaVec, Perm.apply (pInv, pos) - 1)) genPosVec
        in
          {
            domainName = domainName,
            groupGens = groupGens,
            genImages = imgs,
            invGenImages = invImgs,
            fwd = rebuild imgs,
            bwd = rebuild invImgs,
            eqElem = eqG,
            cmpElem = cmpG,
            rebuild = rebuild
          }
        end

      val innPermPairs = List.map (fn (g, f) => (g, autoToPerm f)) innGenPairs
      val innPermGens = List.filter (fn p => not (Perm.isIdentity p)) (List.map #2 innPermPairs)
      val innPg =
        if null innPermGens then PG.trivial omegaDeg
        else PG.fromGens bdg (omegaDeg, innPermGens)

      (* Deduplicate aut generators while building full PermGroup for Aut(G). *)
      val (autPg, cleanAutGens) =
        let
          fun addGen (f, (curPg, acc)) =
            let val p = autoToPerm f in
              if PG.member (curPg, p) then (curPg, acc)
              else
                let val curPg' = PG.fromGens bdg (omegaDeg, p :: PG.generators curPg) in
                  (curPg', f :: acc)
                end
            end
          val (pg1, g1) =
            List.foldl (fn ((_, f), st) => addGen (f, st)) (PG.trivial omegaDeg, []) innGenPairs
          val (pg2, g2) =
            List.foldl addGen (pg1, g1) autGens
        in
          (pg2, List.rev g2)
        end

      val cleanInnGens =
        let
          fun addInn ((_, f), (curPg, acc)) =
            let val p = autoToPerm f in
              if PG.member (curPg, p) then (curPg, acc)
              else
                let val curPg' = PG.fromGens bdg (omegaDeg, p :: PG.generators curPg) in
                  (curPg', f :: acc)
                end
            end
          val (_, res) = List.foldl addInn (PG.trivial omegaDeg, []) innGenPairs
        in
          List.rev res
        end

      (* Shadow BSGS on innPg mapping each permutation in Inn(G) back to an exact conjugating g in G. *)
      type lift_level = {
        basePt : int,
        gens : (Perm.t * 'g) list,
        orbit : int vector,
        parent : int vector,
        edge : (Perm.t * 'g) option vector
      }

      fun buildLiftLevel (bp : int, pgens : (Perm.t * 'g) list) : lift_level =
        let
          val parArr = Array.array (omegaDeg, 0)
          val edgeArr : (Perm.t * 'g) option array = Array.array (omegaDeg, NONE)
          val orbArr = Array.array (omegaDeg, 0)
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

      fun liftCosetRep (lev : lift_level, pt : int) : (Perm.t * 'g) option =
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
          in
            SOME (List.foldl
              (fn ((ep, eg), (ap, ag)) => (Perm.compose (ap, ep), mulG (ag, eg)))
              (Perm.identity omegaDeg, idG)
              (trace (pt, [])))
          end

      fun siftLift (levs : lift_level vector, startIdx : int, x : Perm.t, xg : 'g) : Perm.t * 'g =
        let
          val k = Vector.length levs
          fun go (i, curP, curG) =
            if Perm.isIdentity curP orelse i >= k then (curP, curG)
            else
              let
                val lev = Vector.sub (levs, i)
                val imgPt = Perm.apply (curP, #basePt lev)
              in
                if imgPt = #basePt lev then go (i + 1, curP, curG)
                else
                  case liftCosetRep (lev, imgPt) of
                    NONE => (curP, curG)
                  | SOME (u, ug) =>
                      go (i + 1, Perm.compose (curP, Perm.inv u), mulG (curG, invG ug))
              end
        in
          go (startIdx, x, xg)
        end

      fun firstMoved (p : Perm.t) : int option =
        let
          val v = Perm.toImages p
          fun go i =
            if i >= omegaDeg then NONE
            else if Vector.sub (v, i) <> i + 1 then SOME (i + 1)
            else go (i + 1)
        in
          go 0
        end

      fun insertLift (levs : lift_level vector, startIdx : int, s : Perm.t, sg : 'g) : lift_level vector * int =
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
                   | SOME bp => [buildLiftLevel (bp, [(s, sg)])])
                else []
            | upd (i, lev :: rest) =
                if i < startIdx orelse i > stopIdx then lev :: upd (i + 1, rest)
                else buildLiftLevel (#basePt lev, (s, sg) :: #gens lev) :: upd (i + 1, rest)
          val levs' = Vector.fromList (upd (0, listL))
          val touched = if stopIdx = k then Vector.length levs' - 1 else stopIdx
        in
          (levs', touched)
        end

      val innLiftChain =
        let
          val init =
            List.foldl
              (fn ((g, p), levs) =>
                let val (remP, remG) = siftLift (levs, 0, p, g) in
                  if Perm.isIdentity remP then levs
                  else #1 (insertLift (levs, 0, remP, remG))
                end)
              (Vector.fromList [])
              innPermPairs
          fun complete (i, levs) =
            if i < 0 then levs
            else
              let
                val lev = Vector.sub (levs, i)
                val orb = #orbit lev
                val oLen = Vector.length orb
                val pgens = #gens lev
                fun scanOrb oIdx =
                  if oIdx >= oLen then NONE
                  else
                    let
                      val pt = Vector.sub (orb, oIdx)
                      val (u, ug) =
                        case liftCosetRep (lev, pt) of
                          SOME r => r
                        | NONE => (Perm.identity omegaDeg, idG)
                      fun scanG [] = scanOrb (oIdx + 1)
                        | scanG ((s, sg) :: rest) =
                            let
                              val pt' = Perm.apply (s, pt)
                              val (u', u'g) =
                                case liftCosetRep (lev, pt') of
                                  SOME r => r
                                | NONE => (Perm.identity omegaDeg, idG)
                              val sp = Perm.compose (Perm.compose (u, s), Perm.inv u')
                              val sg' = mulG (mulG (ug, sg), invG u'g)
                              val (remP, remG) = siftLift (levs, i + 1, sp, sg')
                            in
                              if Perm.isIdentity remP then scanG rest
                              else SOME (remP, remG)
                            end
                    in
                      scanG pgens
                    end
              in
                case scanOrb 0 of
                  NONE => complete (i - 1, levs)
                | SOME (np, ng) =>
                    let val (levs', touched) = insertLift (levs, i + 1, np, ng) in
                      complete (touched, levs')
                    end
              end
        in
          complete (Vector.length init - 1, init)
        end

      fun mkInner (g : 'g) : 'g auto =
        let
          val gInv = invG g
          fun conjFwd x = mulG (mulG (gInv, x), g)
          fun conjBwd y = mulG (mulG (g, y), gInv)
          val imgs = Vector.map conjFwd groupGens
          val invImgs = Vector.map conjBwd groupGens
        in
          {
            domainName = domainName,
            groupGens = groupGens,
            genImages = imgs,
            invGenImages = invImgs,
            fwd = conjFwd,
            bwd = conjBwd,
            eqElem = eqG,
            cmpElem = cmpG,
            rebuild = rebuild
          }
        end

      fun findInner (f : 'g auto) : 'g option =
        let
          val pOpt = (SOME (autoToPerm f)) handle E.Error _ => NONE
        in
          case pOpt of
            NONE => NONE
          | SOME p =>
              if not (PG.member (innPg, p)) then NONE
              else
                let
                  val k = Vector.length innLiftChain
                  fun go (i, curP, accG) =
                    if i >= k then
                      if Perm.isIdentity curP then SOME accG else NONE
                    else
                      let
                        val lev = Vector.sub (innLiftChain, i)
                        val pt = Perm.apply (curP, #basePt lev)
                      in
                        if pt = #basePt lev then go (i + 1, curP, accG)
                        else
                          case liftCosetRep (lev, pt) of
                            NONE => NONE
                          | SOME (u, ug) =>
                              go (i + 1, Perm.compose (curP, Perm.inv u), mulG (ug, accG))
                      end
                in
                  case go (0, p, idG) of
                    SOME g => if equalAuto (mkInner g, f) then SOME g else NONE
                  | NONE => NONE
                end
        end
    in
      {
        domainName = domainName,
        groupOrder = groupOrder,
        groupGens = groupGens,
        groupCtx = groupCtx,
        autOrder = PG.order autPg,
        innOrder = PG.order innPg,
        gens = cleanAutGens,
        innGens = cleanInnGens,
        idAuto = idAuto,
        mkInner = mkInner,
        findInner = findInner,
        permData = {
          permGroup = autPg,
          innPermGroup = innPg,
          toPerm = autoToPerm,
          fromPerm = permToAuto
        }
      }
    end

  (* ---- Shared SLP Shadow-BSGS for fast flat PermGroup automorphism evaluation & verification ---- *)

  datatype slp_op =
      SOpId
    | SOpGen of int
    | SOpInv of int
    | SOpMul of int * int

  type perm_slp_env = {
    degree : int,
    gens : Perm.t vector,
    ops : slp_op vector,
    relNodes : int list,
    levels : {
      basePt : int,
      sgNodes : int vector,
      sgPerms : Perm.t vector,
      parent : int vector,
      edgeIdx : int vector
    } vector
  }

  fun buildPermSlpEnv (bdg : budget, deg : int, gensList : Perm.t list) : perm_slp_env =
    let
      val gensVec = Vector.fromList gensList
      val r = Vector.length gensVec
      val maxSteps = #maxIters (#math bdg)

      (* Functional growable op list stored in reverse with current length. *)
      type dag_state = {len : int, revOps : slp_op list}

      fun initDag () : dag_state =
        let
          fun addG (i, st : dag_state) =
            if i >= r then st
            else addG (i + 1, {len = #len st + 1, revOps = SOpGen i :: #revOps st})
        in
          addG (0, {len = 1, revOps = [SOpId]})
        end

      fun addOp (st : dag_state, opn : slp_op) : dag_state * int =
        let val idx = #len st in
          ({len = idx + 1, revOps = opn :: #revOps st}, idx)
        end

      fun mkInv (st, a) =
        if a = 0 then (st, 0) else addOp (st, SOpInv a)

      fun mkMul (st, a, b) =
        if a = 0 then (st, b)
        else if b = 0 then (st, a)
        else addOp (st, SOpMul (a, b))

      type slev = {
        basePt : int,
        gens : (Perm.t * int) list,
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
                  | step ((s, sn) :: rest, t) =
                      let val nxt = Perm.apply (s, pt) in
                        if Array.sub (parArr, nxt - 1) = 0 then
                          (Array.update (parArr, nxt - 1, pt);
                           Array.update (edgeArr, nxt - 1, SOME (s, sn));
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

      fun cosetRep (st : dag_state, lev : slev, pt : int) : (dag_state * Perm.t * int) option =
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
            val (st', rp, rn) =
              List.foldl
                (fn ((ep, en), (s, ap, an)) =>
                  let val (s', an') = mkMul (s, an, en) in
                    (s', Perm.compose (ap, ep), an')
                  end)
                (st, Perm.identity deg, 0)
                path
          in
            SOME (st', rp, rn)
          end

      fun sift (st : dag_state, levs : slev vector, startIdx : int, x : Perm.t, xn : int)
          : dag_state * Perm.t * int =
        let
          val k = Vector.length levs
          fun go (s, i, curP, curN) =
            if Perm.isIdentity curP orelse i >= k then (s, curP, curN)
            else
              let
                val lev = Vector.sub (levs, i)
                val imgPt = Perm.apply (curP, #basePt lev)
              in
                if imgPt = #basePt lev then go (s, i + 1, curP, curN)
                else
                  case cosetRep (s, lev, imgPt) of
                    NONE => (s, curP, curN)
                  | SOME (s1, u, un) =>
                      let
                        val (s2, unInv) = mkInv (s1, un)
                        val (s3, nextN) = mkMul (s2, curN, unInv)
                      in
                        go (s3, i + 1, Perm.compose (curP, Perm.inv u), nextN)
                      end
              end
        in
          go (st, startIdx, x, xn)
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

      fun insertLev (levs : slev vector, startIdx : int, s : Perm.t, sn : int) : slev vector * int =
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
                   | SOME bp => [buildLev (bp, [(s, sn)])])
                else []
            | upd (i, lev :: rest) =
                if i < startIdx orelse i > stopIdx then lev :: upd (i + 1, rest)
                else buildLev (#basePt lev, (s, sn) :: #gens lev) :: upd (i + 1, rest)
          val levs' = Vector.fromList (upd (0, listL))
          val touched = if stopIdx = k then Vector.length levs' - 1 else stopIdx
        in
          (levs', touched)
        end

      val (st0, initLevs, initRels) =
        let
          fun addG (i, st, levs, rels) =
            if i >= r then (st, levs, rels)
            else
              let
                val p = Vector.sub (gensVec, i)
                val gn = i + 1
                val (st1, remP, remN) = sift (st, levs, 0, p, gn)
              in
                if Perm.isIdentity remP then
                  let val rels' = if remN = 0 then rels else remN :: rels in
                    addG (i + 1, st1, levs, rels')
                  end
                else
                  let val (levs', _) = insertLev (levs, 0, remP, remN) in
                    addG (i + 1, st1, levs', rels)
                  end
              end
        in
          addG (0, initDag (), Vector.fromList [], [])
        end

      fun complete (i, st, levs, rels, steps) =
        if i < 0 then (st, levs, rels)
        else if steps > maxSteps then
          E.raiseError (E.Budget, "AutoGroup.buildPermSlpEnv", "BSGS shadow construction exceeded budget")
        else
          let
            val lev = Vector.sub (levs, i)
            val orb = #orbit lev
            val oLen = Vector.length orb
            val pgens = #gens lev
            fun scanOrb (oIdx, s, rls, cnt) =
              if oIdx >= oLen then (NONE, s, rls, cnt)
              else
                let
                  val pt = Vector.sub (orb, oIdx)
                  val (s1, u, un) =
                    case cosetRep (s, lev, pt) of
                      SOME r => r
                    | NONE => (s, Perm.identity deg, 0)
                  fun scanG ([], sc, rl, c) = scanOrb (oIdx + 1, sc, rl, c)
                    | scanG ((g, gn) :: rest, sc, rl, c) =
                        let
                          val pt' = Perm.apply (g, pt)
                          val (sc1, u', u'n) =
                            case cosetRep (sc, lev, pt') of
                              SOME r => r
                            | NONE => (sc, Perm.identity deg, 0)
                          val sgP = Perm.compose (Perm.compose (u, g), Perm.inv u')
                          val (sc2, ugn) = mkMul (sc1, un, gn)
                          val (sc3, u'Inv) = mkInv (sc2, u'n)
                          val (sc4, sgN) = mkMul (sc3, ugn, u'Inv)
                          val (sc5, remP, remN) = sift (sc4, levs, i + 1, sgP, sgN)
                        in
                          if Perm.isIdentity remP then
                            let
                              (* Skip trivial tree-edge relations where u * g = u' literally. *)
                              val rl' =
                                if remN = 0 orelse Perm.isIdentity sgP andalso Vector.sub (#parent lev, pt' - 1) = pt then rl
                                else remN :: rl
                            in
                              scanG (rest, sc5, rl', c + 1)
                            end
                          else
                            (SOME (remP, remN), sc5, rl, c + 1)
                        end
                in
                  scanG (pgens, s1, rls, cnt)
                end
            val (foundOpt, st', rels', steps') = scanOrb (0, st, rels, steps)
          in
            case foundOpt of
              NONE => complete (i - 1, st', levs, rels', steps')
            | SOME (np, nn) =>
                let val (levs', touched) = insertLev (levs, i + 1, np, nn) in
                  complete (touched, st', levs', rels', steps')
                end
          end

      val (finalDag, finalLevs, finalRels) =
        complete (Vector.length initLevs - 1, st0, initLevs, initRels, 0)

      val opsVec = Vector.fromList (List.rev (#revOps finalDag))

      (* Convert levels into compact indexed form for O(base_len * tree_depth) sifting. *)
      fun packLev (lev : slev) =
        let
          val sgVec = Vector.fromList (#gens lev)
          val sgPerms = Vector.map #1 sgVec
          val sgNodes = Vector.map #2 sgVec
          fun findSgIdx (p : Perm.t, nd : int) =
            let
              val m = Vector.length sgVec
              fun go j =
                if j >= m then ~1
                else if Vector.sub (sgNodes, j) = nd andalso Vector.sub (sgPerms, j) = p then j
                else go (j + 1)
            in
              go 0
            end
          val edgeIdx =
            Vector.map
              (fn NONE => ~1
                | SOME (p, nd) => findSgIdx (p, nd))
              (#edge lev)
        in
          {basePt = #basePt lev,
           sgNodes = sgNodes,
           sgPerms = sgPerms,
           parent = #parent lev,
           edgeIdx = edgeIdx}
        end
    in
      {degree = deg,
       gens = gensVec,
       ops = opsVec,
       relNodes = finalRels,
       levels = Vector.map packLev finalLevs}
    end

  fun evalSlpOps (deg : int, ops : slp_op vector, imgs : Perm.t vector) : Perm.t vector =
    let
      val n = Vector.length ops
      val idP = Perm.identity deg
      val arr = Array.array (n, idP)
      fun go i =
        if i >= n then ()
        else
          let
            val v =
              case Vector.sub (ops, i) of
                SOpId => idP
              | SOpGen g => Vector.sub (imgs, g)
              | SOpInv a => Perm.inv (Array.sub (arr, a))
              | SOpMul (a, b) => Perm.compose (Array.sub (arr, a), Array.sub (arr, b))
          in
            Array.update (arr, i, v);
            go (i + 1)
          end
      val () = go 0
    in
      Array.vector arr
    end

  fun verifyPermSlpImages (env : perm_slp_env, imgs : Perm.t vector) : Perm.t vector option =
    let
      val vals = evalSlpOps (#degree env, #ops env, imgs)
      val ok = List.all (fn idx => Perm.isIdentity (Vector.sub (vals, idx))) (#relNodes env)
    in
      if ok then SOME vals else NONE
    end

  fun permEvaluatorFromVals (env : perm_slp_env, vals : Perm.t vector) : Perm.t -> Perm.t =
    let
      val deg = #degree env
      val idP = Perm.identity deg
      val levs = #levels env
      val k = Vector.length levs
      val sgImgs =
        Vector.map (fn lev => Vector.map (fn nd => Vector.sub (vals, nd)) (#sgNodes lev)) levs
    in
      fn x =>
        if Perm.degree x <> deg then
          E.raiseError (E.DimensionMismatch, "AutoGroup.apply", "permutation degree mismatch")
        else
          let
            fun go (i, cur, acc) =
              if i >= k then
                if Perm.isIdentity cur then acc
                else E.raiseError (E.Domain, "AutoGroup.apply", "permutation does not lie in group")
              else
                let
                  val lev = Vector.sub (levs, i)
                  val pt = Perm.apply (cur, #basePt lev)
                in
                  if pt = #basePt lev then go (i + 1, cur, acc)
                  else
                    let
                      val par = #parent lev
                    in
                      if Vector.sub (par, pt - 1) = 0 then
                        E.raiseError (E.Domain, "AutoGroup.apply", "permutation does not lie in group")
                      else
                        let
                          val eIdx = #edgeIdx lev
                          val sgP = #sgPerms lev
                          val sgI = Vector.sub (sgImgs, i)
                          fun trace (c, accPath) =
                            let val p = Vector.sub (par, c - 1) in
                              if p = ~1 then accPath
                              else trace (p, Vector.sub (eIdx, c - 1) :: accPath)
                            end
                          val (u, uImg) =
                            List.foldl
                              (fn (j, (ap, ai)) =>
                                (Perm.compose (ap, Vector.sub (sgP, j)),
                                 Perm.compose (ai, Vector.sub (sgI, j))))
                              (idP, idP)
                              (trace (pt, []))
                        in
                          go (i + 1, Perm.compose (cur, Perm.inv u), Perm.compose (uImg, acc))
                        end
                    end
                end
          in
            go (0, x, idP)
          end
    end

  fun permRebuild (env : perm_slp_env) (imgs : Perm.t vector) : Perm.t -> Perm.t =
    permEvaluatorFromVals (env, evalSlpOps (#degree env, #ops env, imgs))

  (* ---- Engine 1: Exact finite abelian group automorphism group (Hillar-Rhea / Ranum) ---- *)

  fun autAbelianGroup (bdg : budget) (a : AG.t) : AG.elt t =
    if not (AG.isFinite a) then
      E.raiseError (E.Domain, "AutoGroup.autAbelianGroup", "abelian group must be finite")
    else
      let
        val ordA = AG.order a
        val aCtx = AG.groupCtx a
        val domName = "AbelianGroup(order=" ^ IntInf.toString ordA ^ ")"
        val zeroA = AG.zero a
      in
        if ordA = oneI then
          let
            val reb = fn _ => fn x => x
            val idAuto : AG.elt auto = {
              domainName = domName,
              groupGens = Vector.fromList [],
              genImages = Vector.fromList [],
              invGenImages = Vector.fromList [],
              fwd = fn x => x,
              bwd = fn x => x,
              eqElem = op =,
              cmpElem = cmpAbElt,
              rebuild = reb
            }
          in
            buildAutBundle bdg {
              domainName = domName,
              groupOrder = oneI,
              groupGens = Vector.fromList [],
              groupCtx = aCtx,
              idAuto = idAuto,
              autGens = [],
              innGenPairs = [],
              seedDomain = [],
              rebuild = reb
            }
          end
        else
          let
            (* Canonical invariants [d_1, ..., d_m] -> decompose each d_i into prime powers. *)
            val primDecomp = GroupOps.abelianPrimaryDecomposition a
            (* Build an explicit primary basis of A: list of (p, e, p^e, elem in A) grouped by p. *)
            val primBlocks : (IntInf.int * (int * IntInf.int * AG.elt) list) list =
              List.map
                (fn (p, pSub, incl) =>
                  let
                    val pGens = GroupOps.abelianGenerators pSub
                    val pInvs = AG.invariants pSub
                    fun pairUp ([], []) = []
                      | pairUp (g :: gs, d :: ds) =
                          let
                            val e =
                              case Prime.isPrimePower d of
                                SOME (_, exp) => exp
                              | NONE => 1
                          in
                            (e, d, MM.applyHom (incl, g)) :: pairUp (gs, ds)
                          end
                      | pairUp _ = []
                    val sorted =
                      mergeSort (fn ((e1, _, _), (e2, _, _)) => Int.compare (e1, e2)) (pairUp (pGens, pInvs))
                  in
                    (p, sorted)
                  end)
                primDecomp

            (* Flatten primary basis into canonical generating set of A for automorphisms. *)
            val basisList : (IntInf.int * int * IntInf.int * AG.elt) list =
              List.concat
                (List.map (fn (p, items) => List.map (fn (e, pe, el) => (p, e, pe, el)) items) primBlocks)
            val basisVec = Vector.fromList basisList
            val kBasis = Vector.length basisVec
            val groupGens = Vector.map #4 basisVec

            (* Decompose any x in A into coordinates along basisVec using CRT on each coordinate of A!
               Even cleaner: build isomorphism A <-> direct sum of Z/pe Z via IntMat / CRT. *)
            val invsA = AG.invariants a
            val rA = List.length invsA
            (* Express each basis element's coordinate vector in A; since basisVec is a Z-basis of A,
               solve x = sum c_i * b_i in A via primary CRT projection on each coordinate of A! *)
            val invsVec = Vector.fromList invsA
            (* For each prime p, compute the canonical CRT projection A -> A_p! *)
            val projToBasis : AG.elt -> IntInf.int vector =
              let
                (* Each primary summand A_p has invariants [p^{e_1}, ..., p^{e_s}].
                   Using the inclusion matrix from basisVec into A (mod invsA), we can express
                   each canonical generator e_j of A as a linear combination of basisVec! *)
                val canGensA = GroupOps.abelianGenerators a
                (* Wait: for each canonical generator g_j of A of order d_j = prod p^{a_{j,p}},
                   its p-part is (d_j / p^{a_{j,p}}) * u_p * g_j where u_p = (d_j/p^a)^{-1} mod p^a!
                   And in A_p, each basis element b_i has exact order p^{e_i} matching the primary
                   factorization of invsA! Better yet: map directly via AbelianGroup.fromRelations! *)
                val relRows =
                  Vector.tabulate (kBasis, fn i =>
                    let val (_, _, pe, _) = Vector.sub (basisVec, i) in
                      Vector.tabulate (kBasis, fn j => if i = j then pe else zeroI)
                    end)
                (* Also we know each b_i in A has exact coordinates in invsA, and A is generated
                   by canGensA. Find exact basisVec coords for each canGen_j by solving in A_p! *)
                fun findCoordsForGen (g : AG.elt, ordG : IntInf.int) : IntInf.int vector =
                  let
                    val res = Array.array (kBasis, zeroI)
                    (* For each prime block p with basis indices idx0..idx0+s-1: *)
                    fun fillBlocks (offset, []) = ()
                      | fillBlocks (offset, (p, items) :: rest) =
                          let
                            val s = List.length items
                            val pPowMax =
                              List.foldl (fn ((_, pe, _), m) => if IntInf.> (pe, m) then pe else m) oneI items
                            (* Project g onto its p-primary part: g_p = (ordG / p^v) * inv * g *)
                            fun stripP (n, acc) =
                              if IntInf.rem (n, p) = zeroI then stripP (IntInf.quot (n, p), IntInf.* (acc, p))
                              else (n, acc)
                            val (coprimePart, pPart) = stripP (ordG, oneI)
                            val () =
                              if pPart = oneI then ()
                              else
                                let
                                  val mult = IntInf.* (coprimePart, invModInf (coprimePart, pPart))
                                  val gp = AG.scale (a, mult, g)
                                  val gpCoords = AG.toCoords gp
                                  (* Solve sum_{t=0}^{s-1} c_t * coords(b_{offset+t}) == gpCoords (mod invsVec) *)
                                  (* Modulo pPowMax on every coordinate where p | d_j: *)
                                  val matRows =
                                    Vector.tabulate (s, fn t =>
                                      let val (_, _, _, bt) = Vector.sub (basisVec, offset + t) in
                                        AG.toCoords bt
                                      end)
                                  val rhsVec = gpCoords
                                  val modVec = invsVec
                                  val solOpt = MatCtx.solveMod (IntMat.fromRows matRows, modVec, rhsVec, false)
                                in
                                  case solOpt of
                                    SOME (sol, _) =>
                                      let
                                        fun upd t =
                                          if t >= s then ()
                                          else
                                            let val (_, pe, _) = List.nth (items, t) in
                                              Array.update (res, offset + t, modPos (Vector.sub (sol, t), pe));
                                              upd (t + 1)
                                            end
                                      in
                                        upd 0
                                      end
                                  | NONE =>
                                      E.raiseError (E.Domain, "AutoGroup.autAbelianGroup", "failed primary basis decomposition")
                                end
                          in
                            fillBlocks (offset + s, rest)
                          end
                    val () = fillBlocks (0, primBlocks)
                  in
                    Array.vector res
                  end
                val canToBasis =
                  Vector.tabulate (rA, fn j =>
                    findCoordsForGen (List.nth (canGensA, j), Vector.sub (invsVec, j)))
              in
                fn x =>
                  let
                    val cs = AG.toCoords x
                    val acc = Array.array (kBasis, zeroI)
                    fun loopJ j =
                      if j >= rA then ()
                      else
                        let
                          val cj = Vector.sub (cs, j)
                          val row = Vector.sub (canToBasis, j)
                          fun loopI i =
                            if i >= kBasis then ()
                            else
                              (Array.update (acc, i, IntInf.+ (Array.sub (acc, i), IntInf.* (cj, Vector.sub (row, i))));
                               loopI (i + 1))
                        in
                          if cj <> zeroI then loopI 0 else ();
                          loopJ (j + 1)
                        end
                    val () = loopJ 0
                  in
                    Vector.tabulate (kBasis, fn i =>
                      let val (_, _, pe, _) = Vector.sub (basisVec, i) in
                        modPos (Array.sub (acc, i), pe)
                      end)
                  end
              end

            fun rebuildAb (imgs : AG.elt vector) : AG.elt -> AG.elt =
              fn x =>
                let
                  val coords = projToBasis x
                  fun go (i, acc) =
                    if i >= kBasis then acc
                    else
                      let val ci = Vector.sub (coords, i) in
                        if ci = zeroI then go (i + 1, acc)
                        else go (i + 1, AG.add (a, acc, AG.scale (a, ci, Vector.sub (imgs, i))))
                      end
                in
                  go (0, zeroA)
                end

            fun mkAbAuto (imgs : AG.elt vector, invImgs : AG.elt vector) : AG.elt auto =
              {
                domainName = domName,
                groupGens = groupGens,
                genImages = imgs,
                invGenImages = invImgs,
                fwd = rebuildAb imgs,
                bwd = rebuildAb invImgs,
                eqElem = op =,
                cmpElem = cmpAbElt,
                rebuild = rebuildAb
              }

            val idAuto = mkAbAuto (groupGens, groupGens)

            (* Construct Hillar-Rhea / Ranum generating automorphisms for each p-primary block. *)
            fun buildBlockGens (offset : int, p : IntInf.int, items : (int * IntInf.int * AG.elt) list)
                : AG.elt auto list =
              let
                val s = List.length items
                (* Group consecutive items with equal exponent e into homogeneous sub-blocks. *)
                fun groupExp (idx, [], cur) = List.rev cur
                  | groupExp (idx, (e, pe, _) :: rest, []) = groupExp (idx + 1, rest, [(e, pe, [idx])])
                  | groupExp (idx, (e, pe, _) :: rest, (e0, pe0, idxs) :: cr) =
                      if e = e0 then groupExp (idx + 1, rest, (e0, pe0, idxs @ [idx]) :: cr)
                      else groupExp (idx + 1, rest, (e, pe, [idx]) :: (e0, pe0, idxs) :: cr)
                val hBlocks = groupExp (offset, items, [])

                fun mkScale (i : int, pe : IntInf.int, u : IntInf.int) : AG.elt auto =
                  let
                    val uInv = invModInf (u, pe)
                    val imgs = Vector.tabulate (kBasis, fn j =>
                      if j = i then AG.scale (a, u, Vector.sub (groupGens, j))
                      else Vector.sub (groupGens, j))
                    val invImgs = Vector.tabulate (kBasis, fn j =>
                      if j = i then AG.scale (a, uInv, Vector.sub (groupGens, j))
                      else Vector.sub (groupGens, j))
                  in
                    mkAbAuto (imgs, invImgs)
                  end

                fun mkTransv (i : int, j : int, coeff : IntInf.int) : AG.elt auto =
                  let
                    val gi = Vector.sub (groupGens, i)
                    val gj = Vector.sub (groupGens, j)
                    val delta = AG.scale (a, coeff, gj)
                    val imgs = Vector.tabulate (kBasis, fn t =>
                      if t = i then AG.add (a, gi, delta) else Vector.sub (groupGens, t))
                    val invImgs = Vector.tabulate (kBasis, fn t =>
                      if t = i then AG.sub (a, gi, delta) else Vector.sub (groupGens, t))
                  in
                    mkAbAuto (imgs, invImgs)
                  end

                fun mkSwap (i : int, j : int) : AG.elt auto =
                  let
                    val imgs = Vector.tabulate (kBasis, fn t =>
                      if t = i then Vector.sub (groupGens, j)
                      else if t = j then Vector.sub (groupGens, i)
                      else Vector.sub (groupGens, t))
                  in
                    mkAbAuto (imgs, imgs)
                  end

                fun mkCycle (idxs : int list) : AG.elt auto =
                  let
                    val m = List.length idxs
                    val iv = Vector.fromList idxs
                    fun nextOf t =
                      let
                        fun go q =
                          if q >= m then t
                          else if Vector.sub (iv, q) = t then Vector.sub (iv, (q + 1) mod m)
                          else go (q + 1)
                      in
                        go 0
                      end
                    fun prevOf t =
                      let
                        fun go q =
                          if q >= m then t
                          else if Vector.sub (iv, q) = t then Vector.sub (iv, (q + m - 1) mod m)
                          else go (q + 1)
                      in
                        go 0
                      end
                    val imgs = Vector.tabulate (kBasis, fn t => Vector.sub (groupGens, nextOf t))
                    val invImgs = Vector.tabulate (kBasis, fn t => Vector.sub (groupGens, prevOf t))
                  in
                    mkAbAuto (imgs, invImgs)
                  end

                (* 1. Diagonal GL(m_r, Z/p^{e_r}Z) generators for each homogeneous block *)
                val diagGens =
                  List.concat
                    (List.map
                      (fn (e, pe, idxs) =>
                        let
                          val i0 = List.hd idxs
                          val m = List.length idxs
                          val uGens = List.map (fn u => mkScale (i0, pe, u)) (unitGensPrimePower (p, e))
                          val symGens =
                            if m <= 1 then []
                            else if m = 2 then
                              let val i1 = List.nth (idxs, 1) in
                                [mkTransv (i0, i1, oneI), mkSwap (i0, i1)]
                              end
                            else
                              let val i1 = List.nth (idxs, 1) in
                                [mkTransv (i0, i1, oneI), mkSwap (i0, i1), mkCycle idxs]
                              end
                        in
                          uGens @ symGens
                        end)
                      hBlocks)

                (* 2. Off-diagonal unipotent generators between distinct homogeneous blocks *)
                val offGens =
                  List.concat
                    (List.map
                      (fn (e1, _, idxs1) =>
                        let val i1 = List.hd idxs1 in
                          List.foldr
                            (fn ((e2, _, idxs2), acc) =>
                              if e1 = e2 then acc
                              else
                                let
                                  val i2 = List.hd idxs2
                                  val shift = if e2 > e1 then powInf (p, e2 - e1) else oneI
                                in
                                  mkTransv (i1, i2, shift) :: acc
                                end)
                            [] hBlocks
                        end)
                      hBlocks)
              in
                diagGens @ offGens
              end

            val allAutGens =
              let
                fun go (_, []) = []
                  | go (off, (p, items) :: rest) =
                      buildBlockGens (off, p, items) @ go (off + List.length items, rest)
              in
                go (0, primBlocks)
              end
          in
            buildAutBundle bdg {
              domainName = domName,
              groupOrder = ordA,
              groupGens = groupGens,
              groupCtx = aCtx,
              idAuto = idAuto,
              autGens = allAutGens,
              innGenPairs = [],
              seedDomain = [],
              rebuild = rebuildAb
            }
          end
      end

  (* ---- Transport an automorphism group across an exact group isomorphism ---- *)

  fun transportAut
      (bdg : budget)
      {srcName : string,
       srcOrder : IntInf.int,
       srcGens : 'a vector,
       srcCtx : 'a RingCtx.group_ctx,
       srcRebuild : 'a vector -> ('a -> 'a),
       iso : ('a, 'b) MM.iso,
       dstAut : 'b t,
       seedDomain : 'a list} : 'a t =
    let
      val eqA = #equal srcCtx
      val cmpA = #compare srcCtx
      val mulA = #mul srcCtx
      val invA = #inv srcCtx
      val toB = fn x => MM.applyHom (#forward iso, x)
      val toA = fn y => MM.applyHom (#backward iso, y)

      fun pullAuto (f : 'b auto) : 'a auto =
        let
          val imgs = Vector.map (fn g => toA (apply (f, toB g))) srcGens
          val invImgs = Vector.map (fn g => toA (applyInv (f, toB g))) srcGens
        in
          {
            domainName = srcName,
            groupGens = srcGens,
            genImages = imgs,
            invGenImages = invImgs,
            fwd = srcRebuild imgs,
            bwd = srcRebuild invImgs,
            eqElem = eqA,
            cmpElem = cmpA,
            rebuild = srcRebuild
          }
        end

      val idAuto : 'a auto = {
        domainName = srcName,
        groupGens = srcGens,
        genImages = srcGens,
        invGenImages = srcGens,
        fwd = fn x => x,
        bwd = fn x => x,
        eqElem = eqA,
        cmpElem = cmpA,
        rebuild = srcRebuild
      }

      fun mkInnerSrc (g : 'a) : 'a auto =
        let
          val gInv = invA g
          fun cf x = mulA (mulA (gInv, x), g)
          fun cb y = mulA (mulA (g, y), gInv)
          val imgs = Vector.map cf srcGens
          val invImgs = Vector.map cb srcGens
        in
          {
            domainName = srcName,
            groupGens = srcGens,
            genImages = imgs,
            invGenImages = invImgs,
            fwd = cf,
            bwd = cb,
            eqElem = eqA,
            cmpElem = cmpA,
            rebuild = srcRebuild
          }
        end

      val autGens = List.map pullAuto (generators dstAut)
      val innPairs =
        Vector.foldr (fn (g, acc) => (g, mkInnerSrc g) :: acc) [] srcGens
    in
      buildAutBundle bdg {
        domainName = srcName,
        groupOrder = srcOrder,
        groupGens = srcGens,
        groupCtx = srcCtx,
        idAuto = idAuto,
        autGens = autGens,
        innGenPairs = innPairs,
        seedDomain = seedDomain,
        rebuild = srcRebuild
      }
    end

  (* ---- PC Group flat evaluator helper ---- *)

  fun pcRebuild (g : PC.t) (imgs : PC.elt vector) : PC.elt -> PC.elt =
    let
      val n = PC.numPcGens g
      val idG = PC.identity g
    in
      fn x =>
        let
          val exps = PC.exponents x
          fun go (i, acc) =
            if i >= n then acc
            else
              let val e = Vector.sub (exps, i) in
                if e = 0 then go (i + 1, acc)
                else go (i + 1, PC.mul (g, acc, PC.pow (g, Vector.sub (imgs, i), IntInf.fromInt e)))
              end
        in
          go (0, idG)
        end
    end

  (* ---- Engine 2: Eick-Leedham-Green-O'Brien p-Group Automorphism Lifting (`AutPGrp`) ---- *)

  fun autPGroupElgo (bdg : budget) (g : PC.t, p : IntInf.int) : PC.elt t option =
    let
      val pInt = IntInf.toInt p
      val ff = FiniteField.init (p, 1)
      val fCtx = FiniteField.fieldCtx ff
      val rCtx = #ring fCtx
      val zeroF = #zero rCtx
      val oneF = #one rCtx

      val series = PC.pCentralSeries (g, p)
      val depth = List.length series - 1
    in
      if depth <= 1 then NONE
      else
        let
          (* Q_1 = G / P_1 = G / Phi(G) is elementary abelian of rank d. *)
          val p1 = List.nth (series, 1)
          val {quot = q1, hom = pi1} = PC.quotient (g, p1)
          val d = PC.numPcGens q1
          val q1Gens = PC.pcGens q1

          (* Compute |GL(d, p)| to ensure the base step fits comfortably inside budget. *)
          val glOrder =
            let
              val pd = powInf (p, d)
              fun go (i, acc) =
                if i >= d then acc
                else go (i + 1, IntInf.* (acc, IntInf.- (pd, powInf (p, i))))
            in
              go (0, oneI)
            end
        in
          if IntInf.> (glOrder, IntInf.fromInt (#maxCosets bdg * 16)) orelse d <= 0 then NONE
          else
            let
              (* Preimages x_0, ..., x_{d-1} in G of the Frattini basis of Q_1. *)
              val gFratGens =
                Vector.tabulate (d, fn i =>
                  case MM.preimageHom (pi1, List.nth (q1Gens, i)) of
                    SOME x => x
                  | NONE => E.raiseError (E.Domain, "AutoGroup.autPGroupElgo", "missing Frattini preimage"))

              (* Quotients Q_k = G / P_k for k = 1..depth (with Q_depth = G). *)
              val quotList : (PC.t * (PC.elt, PC.elt) MM.hom) list =
                let
                  fun mkK k =
                    if k > depth then []
                    else if k = depth then
                      let
                        val idH = MM.identityHom (MM.GroupHom, "PcGroup")
                      in
                        [(g, idH)]
                      end
                    else
                      let val {quot, hom} = PC.quotient (g, List.nth (series, k)) in
                        (quot, hom) :: mkK (k + 1)
                      end
                in
                  mkK 1
                end
              val quotVec = Vector.fromList quotList

              (* Express every PC generator of Q_k as an exact word in the d Frattini generators
                 using subgroup-closure BFS in Q_k (exact and fast since |Q_k| is a finite p-group). *)
              datatype pc_word_step =
                  WGen of int
                | WMul of int * int

              (* Build SLP words for PC generators of Q_k in terms of images of gFratGens. *)
              fun buildFratWords (qk : PC.t, pik : (PC.elt, PC.elt) MM.hom)
                  : (int * pc_word_step vector * int vector) option =
                let
                  val fratK = Vector.map (fn x => MM.applyHom (pik, x)) gFratGens
                  val nk = PC.numPcGens qk
                  val pcGs = Vector.fromList (PC.pcGens qk)
                  val qOrd = PC.order qk
                in
                  if IntInf.> (qOrd, IntInf.fromInt (#maxCosets bdg)) then NONE
                  else
                    let
                      (* BFS from generators fratK to reach all elements of qk with short SLP nodes. *)
                      fun initNodes (i, mp, qRev, stepsRev) =
                        if i >= d then (mp, List.rev qRev, stepsRev, d)
                        else
                          let val e = Vector.sub (fratK, i) in
                            case avlFind cmpPcElt (mp, e) of
                              SOME _ => initNodes (i + 1, mp, qRev, stepsRev)
                            | NONE =>
                                initNodes (i + 1, avlInsert cmpPcElt (mp, e, i), (e, i) :: qRev, WGen i :: stepsRev)
                          end
                      val (m0, q0, s0, nNodes0) = initNodes (0, Leaf, [], [])
                      fun allFound mp =
                        Vector.all (fn x => Option.isSome (avlFind cmpPcElt (mp, x))) pcGs
                      fun bfs ([], [], mp, stepsRev, _) = (mp, stepsRev)
                        | bfs ([], bk, mp, stepsRev, nn) = bfs (List.rev bk, [], mp, stepsRev, nn)
                        | bfs ((cur, cIdx) :: qs, bk, mp, stepsRev, nn) =
                            if allFound mp then (mp, stepsRev)
                            else
                              let
                                fun step (j, b, m, sr, nCur) =
                                  if j >= d then bfs (qs, b, m, sr, nCur)
                                  else
                                    let val nxt = PC.mul (qk, cur, Vector.sub (fratK, j)) in
                                      case avlFind cmpPcElt (m, nxt) of
                                        SOME _ => step (j + 1, b, m, sr, nCur)
                                      | NONE =>
                                          step (j + 1, (nxt, nCur) :: b,
                                                avlInsert cmpPcElt (m, nxt, nCur),
                                                WMul (cIdx, j) :: sr, nCur + 1)
                                    end
                              in
                                step (0, bk, mp, stepsRev, nn)
                              end
                      val (finalMap, stepsRev) = bfs (q0, [], m0, s0, nNodes0)
                      val stepsVec = Vector.fromList (List.rev stepsRev)
                      val pcNodeIdxs =
                        Vector.map
                          (fn x =>
                            case avlFind cmpPcElt (finalMap, x) of
                              SOME idx => idx
                            | NONE => E.raiseError (E.Domain, "AutoGroup.autPGroupElgo", "Frattini gens failed to generate Q_k"))
                          pcGs
                    in
                      SOME (nk, stepsVec, pcNodeIdxs)
                    end
                end

              fun evalPcSlp (qk : PC.t, steps : pc_word_step vector, fratImgs : PC.elt vector) : PC.elt vector =
                let
                  val len = Vector.length steps
                  val idQ = PC.identity qk
                  val arr = Array.array (len, idQ)
                  fun go i =
                    if i >= len then ()
                    else
                      let
                        val v =
                          case Vector.sub (steps, i) of
                            WGen j => Vector.sub (fratImgs, j)
                          | WMul (a, j) => PC.mul (qk, Array.sub (arr, a), Vector.sub (fratImgs, j))
                      in
                        Array.update (arr, i, v);
                        go (i + 1)
                      end
                  val () = go 0
                in
                  Array.vector arr
                end

              fun evalPcWord (qk : PC.t, hs : PC.elt vector, w : PCC.word) : PC.elt =
                List.foldl
                  (fn ((idx, exp), acc) =>
                    PC.mul (qk, acc, PC.pow (qk, Vector.sub (hs, idx), IntInf.fromInt exp)))
                  (PC.identity qk)
                  w

              (* Canonical matrix comparator for left-kernel RREF keys over F_p. *)
              fun cmpFpMat (m1 : FiniteField.elt MatCtx.mat, m2 : FiniteField.elt MatCtx.mat) : order =
                let
                  val r1 = Vector.length m1
                  val r2 = Vector.length m2
                in
                  case Int.compare (r1, r2) of
                    EQUAL =>
                      let
                        fun goR i =
                          if i >= r1 then EQUAL
                          else
                            let
                              val row1 = Vector.sub (m1, i)
                              val row2 = Vector.sub (m2, i)
                              val c = Vector.length row1
                              fun goC j =
                                if j >= c then goR (i + 1)
                                else
                                  case #compare rCtx (Vector.sub (row1, j), Vector.sub (row2, j)) of
                                    EQUAL => goC (j + 1)
                                  | ord => ord
                            in
                              goC 0
                            end
                      in
                        goR 0
                      end
                  | ord => ord
                end

              (* Base step k = 1: Aut(Q_1) = GL(d, p) acting on Q_1. *)
              val abQ1 = AG.fromInvariants (0, List.tabulate (d, fn _ => p))
              val autAbQ1 = autAbelianGroup bdg abQ1
              val abGensQ1 = GroupOps.abelianGenerators abQ1
              (* Isomorphism Q_1 <-> abQ1 via canonical exponent vectors! *)
              fun q1ToAb (x : PC.elt) : AG.elt =
                AG.fromCoords (abQ1, Vector.map IntInf.fromInt (PC.exponents x))
              fun abToQ1 (y : AG.elt) : PC.elt =
                PC.fromExponents (q1, Vector.map IntInf.toInt (AG.toCoords y))

              (* Represent each automorphism of Q_k simply by its images on the d Frattini generators! *)
              (* Composition in right-action order: given a_imgs = a(x) and b_imgs = b(x),
                 evaluate b on a(x) using the PC-exponent evaluator of Q_k! *)
              type frat_aut = PC.elt vector  (* images of frat_0..frat_{d-1} in Q_k *)

              fun liftStep (k : int, prevAutGens : frat_aut list) : frat_aut list option =
                let
                  val (qk, pik) = Vector.sub (quotVec, k - 1)
                  val (qk1, pik1) = Vector.sub (quotVec, k)
                  val nk = PC.numPcGens qk
                  val nk1 = PC.numPcGens qk1
                  val m = nk1 - nk  (* dim of M = P_k / P_{k+1} *)
                  val colK = PC.collector qk
                  val relOrdsK = PCC.relOrders colK
                  val fratK = Vector.map (fn x => MM.applyHom (pik, x)) gFratGens
                  val fratK1 = Vector.map (fn x => MM.applyHom (pik1, x)) gFratGens
                in
                  case (buildFratWords (qk, pik), buildFratWords (qk1, pik1)) of
                    (SOME (_, stepsK, pcNodesK), SOME (_, stepsK1, pcNodesK1)) =>
                      let
                        (* Lift map pi_{k+1 -> k}: evaluate word in fratK1 -> fratK, or lift via preimages! *)
                        val {quot = qkViaK1, hom = projK1ToK} =
                          let
                            val pkInK1 =
                              PC.subgroup (qk1,
                                List.map (fn x => MM.applyHom (pik1, x)) (PC.pcGens (List.nth (series, k))))
                          in
                            PC.quotient (qk1, pkInK1)
                          end
                        (* Map between qk and qkViaK1 via images of fratK / fratK1:
                           even simpler: any element x in qk has exponent vector e = exponents x in [0..p-1]^nk,
                           and its lift to qk1 is simply eval(pcWord_0^{e_0} ... pcWord_{nk-1}^{e_{nk-1}}) in qk1! *)
                        val pcImgsInK1 =
                          let val vals = evalPcSlp (qk1, stepsK, fratK1) in
                            Vector.map (fn nd => Vector.sub (vals, nd)) pcNodesK
                          end
                        fun liftElem (x : PC.elt) : PC.elt =
                          let
                            val exps = PC.exponents x
                            fun go (i, acc) =
                              if i >= nk then acc
                              else
                                let val e = Vector.sub (exps, i) in
                                  if e = 0 then go (i + 1, acc)
                                  else go (i + 1, PC.mul (qk1, acc, PC.pow (qk1, Vector.sub (pcImgsInK1, i), IntInf.fromInt e)))
                                end
                          in
                            go (0, PC.identity qk1)
                          end

                        (* Basis of central kernel M = ker(qk1 -> qk) as elements of qk1.
                           Notice M = subgroup generated by image of P_k in qk1! *)
                        val mSub =
                          PC.subgroup (qk1,
                            List.map (fn x => MM.applyHom (pik1, x)) (PC.pcGens (List.nth (series, k))))
                        val mBasis = Vector.fromList (PC.igs (qk1, PC.pcGens mSub))
                        val mDim = Vector.length mBasis

                        (* Express any element u in M as an F_p row vector of length mDim using IGS sifting! *)
                        val mDepths = Vector.map (fn b => PCC.depth (PC.exponents b)) mBasis
                        val mLeadExps = Vector.map (fn b => PCC.leadingExp (PC.exponents b)) mBasis
                        fun mToRow (u : PC.elt) : FiniteField.elt vector =
                          let
                            val arr = Array.array (mDim, zeroF)
                            fun siftM (i, cur) =
                              if i >= mDim then ()
                              else
                                let
                                  val dp = Vector.sub (mDepths, i)
                                  val c = Vector.sub (PC.exponents cur, dp)
                                in
                                  if c = 0 then siftM (i + 1, cur)
                                  else
                                    let
                                      val lead = Vector.sub (mLeadExps, i)
                                      val leadInv = IntInf.toInt (invModInf (IntInf.fromInt lead, p))
                                      val q = (c * leadInv) mod pInt
                                      val () = Array.update (arr, i, FiniteField.ofInt (ff, IntInf.fromInt q))
                                      val cur' = PC.mul (qk1, cur, PC.pow (qk1, Vector.sub (mBasis, i), IntInf.fromInt (~q)))
                                    in
                                      siftM (i + 1, cur')
                                    end
                                end
                            val () = siftM (0, u)
                          in
                            Array.vector arr
                          end

                        (* Defining PC relations of Q_k: power relations g_i^p = u_i and
                           conjugate relations g_a^-1 g_b g_a = v_{b,a} (a < b). *)
                        val pcGsK = Vector.fromList (PC.pcGens qk)
                        val relRhs : (int * int * PC.elt) list =
                          let
                            fun pows i =
                              if i >= nk then []
                              else
                                let
                                  val gi = Vector.sub (pcGsK, i)
                                  val pi = Vector.sub (relOrdsK, i)
                                  val rhs = PC.pow (qk, gi, IntInf.fromInt pi)
                                in
                                  (i, ~1, rhs) :: pows (i + 1)
                                end
                            fun conjs (a, b) =
                              if a >= nk then []
                              else if b >= nk then conjs (a + 1, a + 2)
                              else
                                let
                                  val ga = Vector.sub (pcGsK, a)
                                  val gb = Vector.sub (pcGsK, b)
                                  val rhs = PC.conjugate (qk, gb, ga)
                                in
                                  (a, b, rhs) :: conjs (a, b + 1)
                                end
                          in
                            pows 0 @ conjs (0, 1)
                          end

                        fun evalTailMatrix (aFrat : frat_aut) : FiniteField.elt MatCtx.mat =
                          let
                            val ys = Vector.map liftElem aFrat
                            val slpVals = evalPcSlp (qk1, stepsK, ys)
                            val hs = Vector.map (fn nd => Vector.sub (slpVals, nd)) pcNodesK
                            fun evalRhs (x : PC.elt) : PC.elt =
                              let
                                val exps = PC.exponents x
                                fun go (i, acc) =
                                  if i >= nk then acc
                                  else
                                    let val e = Vector.sub (exps, i) in
                                      if e = 0 then go (i + 1, acc)
                                      else go (i + 1, PC.mul (qk1, acc, PC.pow (qk1, Vector.sub (hs, i), IntInf.fromInt e)))
                                    end
                              in
                                go (0, PC.identity qk1)
                              end
                            val rows =
                              List.map
                                (fn (i, j, rhs) =>
                                  let
                                    val lhs =
                                      if j = ~1 then
                                        PC.pow (qk1, Vector.sub (hs, i), IntInf.fromInt (Vector.sub (relOrdsK, i)))
                                      else
                                        PC.conjugate (qk1, Vector.sub (hs, j), Vector.sub (hs, i))
                                    val tail = PC.mul (qk1, lhs, PC.inv (qk1, evalRhs rhs))
                                  in
                                    mToRow tail
                                  end)
                                relRhs
                          in
                            Vector.fromList rows
                          end

                        fun kernelKey (aFrat : frat_aut) : FiniteField.elt MatCtx.mat =
                          let
                            val tMat = evalTailMatrix aFrat
                            val kMat = MatCtx.ker fCtx tMat
                          in
                            if Vector.length kMat = 0 then kMat
                            else #echelon (MatCtx.echelonForm fCtx kMat)
                          end

                        (* Compose two frat_auts on Q_k (right-action: (a * b)(x) = b(a(x))). *)
                        fun evalFratAut (bFrat : frat_aut) : PC.elt -> PC.elt =
                          let
                            val slpVals = evalPcSlp (qk, stepsK, bFrat)
                            val pcImgs = Vector.map (fn nd => Vector.sub (slpVals, nd)) pcNodesK
                          in
                            pcRebuild qk pcImgs
                          end

                        fun compFrat (aFrat : frat_aut, bFrat : frat_aut) : frat_aut =
                          let val evalB = evalFratAut bFrat in
                            Vector.map evalB aFrat
                          end

                        fun invFrat (aFrat : frat_aut) : frat_aut =
                          let
                            (* Repeatedly square/multiply until order, or solve via PC hom inverse. *)
                            fun findInv (cur, prev) =
                              if cmpList cmpPcElt (Vector.foldr (op ::) [] cur, Vector.foldr (op ::) [] fratK) = EQUAL then
                                prev
                              else
                                findInv (compFrat (cur, aFrat), cur)
                          in
                            findInv (aFrat, fratK)
                          end

                        val prevGensWithInvs =
                          List.foldr (fn (a, acc) => a :: invFrat a :: acc) [] prevAutGens

                        (* Left-coset BFS on Aut(Q_k) by kernelKey(a) -> Schreier generators of liftable L! *)
                        val idKey = kernelKey fratK
                        val maxCos = #maxCosets bdg

                        fun bfsCosets ([], [], _, _, liftAcc) = SOME liftAcc
                          | bfsCosets ([], bk, seen, cnt, liftAcc) = bfsCosets (List.rev bk, [], seen, cnt, liftAcc)
                          | bfsCosets (rep :: qs, bk, seen, cnt, liftAcc) =
                              let
                                fun step ([], b2, s2, c2, la2) = bfsCosets (qs, b2, s2, c2, la2)
                                  | step (gen :: gs, b2, s2, c2, la2) =
                                      let
                                        (* Left multiplication gen * rep preserves left cosets of L! *)
                                        val cand = compFrat (gen, rep)
                                        val key = kernelKey cand
                                      in
                                        case avlFind cmpFpMat (s2, key) of
                                          SOME oldRep =>
                                            let
                                              (* Schreier generator: oldRep^-1 * gen * rep lies in L! *)
                                              val sch = compFrat (invFrat oldRep, cand)
                                            in
                                              step (gs, b2, s2, c2, sch :: la2)
                                            end
                                        | NONE =>
                                            if c2 >= maxCos then NONE
                                            else
                                              step (gs, cand :: b2, avlInsert cmpFpMat (s2, key, cand), c2 + 1, la2)
                                      end
                              in
                                step (prevGensWithInvs, bk, seen, cnt, liftAcc)
                              end

                        val liftGensKOpt = bfsCosets ([fratK], [], avlInsert cmpFpMat (Leaf, idKey, fratK), 1, [])
                      in
                        case liftGensKOpt of
                          NONE => NONE
                        | SOME liftGensK =>
                            let
                              (* Verify each lifted generator on Q_{k+1} via PC relation check & deduplicate. *)
                              fun verifyLift (aFrat : frat_aut) : frat_aut =
                                Vector.map liftElem aFrat
                              val liftedRaw = List.map verifyLift liftGensK
                              (* Add the mDim * d central kernel automorphisms x_i |-> x_i * m_j! *)
                              val kerGens =
                                let
                                  fun mkI i =
                                    if i >= d then []
                                    else
                                      let
                                        fun mkJ j =
                                          if j >= mDim then mkI (i + 1)
                                          else
                                            let
                                              val mj = Vector.sub (mBasis, j)
                                              val v = Vector.tabulate (d, fn t =>
                                                if t = i then PC.mul (qk1, Vector.sub (fratK1, t), mj)
                                                else Vector.sub (fratK1, t))
                                            in
                                              v :: mkJ (j + 1)
                                            end
                                      in
                                        mkJ 0
                                      end
                                in
                                  mkI 0
                                end
                              (* Deduplicate liftedRaw + kerGens against fratK1 (identity). *)
                              fun eqFrat (u, v) =
                                cmpList cmpPcElt (Vector.foldr (op ::) [] u, Vector.foldr (op ::) [] v) = EQUAL
                              val allNext =
                                List.foldr
                                  (fn (x, acc) =>
                                    if eqFrat (x, fratK1) orelse List.exists (fn y => eqFrat (x, y)) acc then acc
                                    else x :: acc)
                                  [] (liftedRaw @ kerGens)
                              (* Verify every generator actually induces a valid automorphism of Q_{k+1}
                                 (guards against any subtle collector presentation edge cases). *)
                              val qk1Ctx = PC.groupCtx qk1
                              val allValid =
                                List.all
                                  (fn fVec =>
                                    let
                                      val slpV = evalPcSlp (qk1, stepsK1, fVec)
                                      val pcImgs = Vector.foldr (op ::) [] (Vector.map (fn nd => Vector.sub (slpV, nd)) pcNodesK1)
                                    in
                                      (ignore (PC.homFromImages (qk1, qk1Ctx, pcImgs)); true)
                                      handle E.Error _ => false
                                    end)
                                  allNext
                            in
                              if not allValid then NONE
                              else SOME allNext
                            end
                      end
                  | _ => NONE
                end

              (* Initial Frattini generators of Aut(Q_1). *)
              val initFratGens : frat_aut list =
                List.map
                  (fn f =>
                    Vector.tabulate (d, fn i =>
                      abToQ1 (apply (f, q1ToAb (MM.applyHom (pi1, Vector.sub (gFratGens, i)))))))
                  (generators autAbQ1)

              fun runSteps (k, curGens) =
                if k >= depth then SOME curGens
                else
                  case liftStep (k, curGens) of
                    NONE => NONE
                  | SOME nextGens => runSteps (k + 1, nextGens)
            in
              case runSteps (1, initFratGens) of
                NONE => NONE
              | SOME finalFratGens =>
                  (case buildFratWords (g, MM.identityHom (MM.GroupHom, "PcGroup")) of
                     NONE => NONE
                   | SOME (_, stepsG, pcNodesG) =>
                       let
                         val gCtx = PC.groupCtx g
                         val pcGs = Vector.fromList (PC.pcGens g)
                         val reb = pcRebuild g
                         val domName = "PcGroup(order=" ^ IntInf.toString (PC.order g) ^ ")"

                         fun fratToPcAuto (fVec : frat_aut) : PC.elt auto =
                           let
                             val slpV = evalPcSlp (g, stepsG, fVec)
                             val imgs = Vector.map (fn nd => Vector.sub (slpV, nd)) pcNodesG
                             val fwd = reb imgs
                             (* Compute inverse images by repeated application until identity or hom inverse. *)
                             fun invImgsOf () =
                               let
                                 val k = Vector.length pcGs
                                 fun go (curImgs, prevImgs) =
                                   if sameGenVec (op =, curImgs, pcGs) then prevImgs
                                   else go (Vector.map fwd curImgs, curImgs)
                               in
                                 go (imgs, pcGs)
                               end
                             val invImgs = invImgsOf ()
                           in
                             {
                               domainName = domName,
                               groupGens = pcGs,
                               genImages = imgs,
                               invGenImages = invImgs,
                               fwd = fwd,
                               bwd = reb invImgs,
                               eqElem = op =,
                               cmpElem = cmpPcElt,
                               rebuild = reb
                             }
                           end

                         val idAuto : PC.elt auto = {
                           domainName = domName,
                           groupGens = pcGs,
                           genImages = pcGs,
                           invGenImages = pcGs,
                           fwd = fn x => x,
                           bwd = fn x => x,
                           eqElem = op =,
                           cmpElem = cmpPcElt,
                           rebuild = reb
                         }

                         fun mkInnerPc (x : PC.elt) : PC.elt auto =
                           let
                             fun cf y = PC.conjugate (g, y, x)
                             val xInv = PC.inv (g, x)
                             fun cb y = PC.conjugate (g, y, xInv)
                             val imgs = Vector.map cf pcGs
                             val invImgs = Vector.map cb pcGs
                           in
                             {
                               domainName = domName,
                               groupGens = pcGs,
                               genImages = imgs,
                               invGenImages = invImgs,
                               fwd = cf,
                               bwd = cb,
                               eqElem = op =,
                               cmpElem = cmpPcElt,
                               rebuild = reb
                             }
                           end

                         val autAutos = List.map fratToPcAuto finalFratGens
                         val innPairs = List.map (fn x => (x, mkInnerPc x)) (PC.pcGens g)
                       in
                         SOME (buildAutBundle bdg {
                           domainName = domName,
                           groupOrder = PC.order g,
                           groupGens = pcGs,
                           groupCtx = gCtx,
                           idAuto = idAuto,
                           autGens = autAutos,
                           innGenPairs = innPairs,
                           seedDomain = [],
                           rebuild = reb
                         })
                       end)
            end
        end
    end

  (* ---- Engine 3: Centralizer-Orbit-Reduced Invariant Search for PermGroup ---- *)

  fun expandConjClass (gGens : Perm.t list, rep : Perm.t) : Perm.t list =
    let
      fun bfs ([], [], vis, acc) = acc
        | bfs ([], bk, vis, acc) = bfs (List.rev bk, [], vis, acc)
        | bfs (cur :: qs, bk, vis, acc) =
            let
              fun step ([], b2, v2, a2) = bfs (qs, b2, v2, a2)
                | step (s :: ss, b2, v2, a2) =
                    let val nxt = Perm.conjugate (cur, s) in
                      case avlFind cmpPerm (v2, nxt) of
                        SOME _ => step (ss, b2, v2, a2)
                      | NONE => step (ss, nxt :: b2, avlInsert cmpPerm (v2, nxt, ()), nxt :: a2)
                    end
            in
              step (gGens, bk, vis, acc)
            end
    in
      bfs ([rep], [], avlInsert cmpPerm (Leaf, rep, ()), [rep])
    end

  fun autPermSearch (bdg : budget) (g : PG.t) : Perm.t t =
    let
      val deg = PG.degree g
      val ordG = PG.order g
      val gGens = PG.generators g
      val gCtx = PG.groupCtx g
      val domName = "PermGroup(deg=" ^ Int.toString deg ^ ",order=" ^ IntInf.toString ordG ^ ")"
      val ccs = PS.conjugacyClasses bdg g
      val derived = PS.derivedSubgroup bdg g
      val center = PB.center bdg g
      val radical = PS.solvableRadical bdg g
      val socle = PS.socle bdg g
      val cMap = PS.classMap bdg (g, ccs)
      val ccsVec = Vector.fromList ccs

      (* Automorphism-invariant signature for each conjugacy class. *)
      type class_sig = {
        elemOrd : IntInf.int,
        classLen : IntInf.int,
        centAbelian : bool,
        centDerivedOrd : IntInf.int,
        centCenterOrd : IntInf.int,
        inDerived : bool,
        inCenter : bool,
        inRadical : bool,
        inSocle : bool,
        powLens : IntInf.int list
      }

      fun boolCmp (false, true) = LESS
        | boolCmp (true, false) = GREATER
        | boolCmp _ = EQUAL

      fun cmpClassSig (s1 : class_sig, s2 : class_sig) : order =
        case IntInf.compare (#elemOrd s1, #elemOrd s2) of
          EQUAL =>
            (case IntInf.compare (#classLen s1, #classLen s2) of
               EQUAL =>
                 (case boolCmp (#centAbelian s1, #centAbelian s2) of
                    EQUAL =>
                      (case IntInf.compare (#centDerivedOrd s1, #centDerivedOrd s2) of
                         EQUAL =>
                           (case IntInf.compare (#centCenterOrd s1, #centCenterOrd s2) of
                              EQUAL =>
                                (case boolCmp (#inDerived s1, #inDerived s2) of
                                   EQUAL =>
                                     (case boolCmp (#inCenter s1, #inCenter s2) of
                                        EQUAL =>
                                          (case boolCmp (#inRadical s1, #inRadical s2) of
                                             EQUAL =>
                                               (case boolCmp (#inSocle s1, #inSocle s2) of
                                                  EQUAL => cmpList IntInf.compare (#powLens s1, #powLens s2)
                                                | c => c)
                                           | c => c)
                                      | c => c)
                                 | c => c)
                            | c => c)
                       | c => c)
                  | c => c)
             | c => c)
        | c => c

      fun computeSig (c : PS.conj_class) : class_sig =
        let
          val rep = #rep c
          val eOrd = #order c
          val cent = #centralizer c
          val pFacs = if eOrd = oneI then [] else #factors (FactorInt.factorInt eOrd)
          val pLens =
            List.map
              (fn (p, _) =>
                let val rp = Perm.pow (rep, p) in
                  #length (Vector.sub (ccsVec, cMap rp))
                end)
              pFacs
        in
          {
            elemOrd = eOrd,
            classLen = #length c,
            centAbelian = PG.isAbelian cent,
            centDerivedOrd = PG.order (PS.derivedSubgroup bdg cent),
            centCenterOrd = PG.order (PB.center bdg cent),
            inDerived = PG.member (derived, rep),
            inCenter = PG.member (center, rep),
            inRadical = PG.member (radical, rep),
            inSocle = PG.member (socle, rep),
            powLens = pLens
          }
        end

      val sigVec = Vector.map computeSig ccsVec
      val numClasses = Vector.length ccsVec

      fun matchingClasses (cIdx : int) : int list =
        let
          val target = Vector.sub (sigVec, cIdx)
          fun go i =
            if i >= numClasses then []
            else if cmpClassSig (Vector.sub (sigVec, i), target) = EQUAL then i :: go (i + 1)
            else go (i + 1)
        in
          go 0
        end

      val matchVec = Vector.tabulate (numClasses, matchingClasses)
      val poolSizeVec =
        Vector.tabulate (numClasses, fn i =>
          List.foldl (fn (j, acc) => IntInf.+ (acc, #length (Vector.sub (ccsVec, j)))) zeroI (Vector.sub (matchVec, i)))

      (* Pick a small generating set X = [x_0, ..., x_{r-1}] minimizing search branching. *)
      val nonTrivClasses =
        mergeSort
          (fn (i, j) =>
            case IntInf.compare (Vector.sub (poolSizeVec, i), Vector.sub (poolSizeVec, j)) of
              EQUAL => IntInf.compare (#length (Vector.sub (ccsVec, i)), #length (Vector.sub (ccsVec, j)))
            | c => c)
          (List.filter (fn i => #order (Vector.sub (ccsVec, i)) <> oneI) (List.tabulate (numClasses, fn i => i)))

      (* Search first for a 2-generator pair (x_0, x_1) with minimum estimated cost. *)
      val bestPairOpt : (Perm.t * Perm.t * IntInf.int) option =
        let
          val firstPool =
            let
              fun take (_, []) = []
                | take (0, _) = []
                | take (k, x :: xs) = x :: take (k - 1, xs)
            in
              take (8, nonTrivClasses)
            end
          fun tryFirst ([], best) = best
            | tryFirst (i :: is, best) =
                let
                  val ci = Vector.sub (ccsVec, i)
                  val x1 = #rep ci
                  val c1Ord = PG.order (#centralizer ci)
                  val m1Count = IntInf.fromInt (List.length (Vector.sub (matchVec, i)))
                  fun trySecond ([], b) = tryFirst (is, b)
                    | trySecond (j :: js, b) =
                        let
                          val estCost = IntInf.quot (IntInf.* (m1Count, Vector.sub (poolSizeVec, j)), c1Ord)
                          val skip =
                            case b of
                              SOME (_, _, bc) => IntInf.>= (estCost, bc)
                            | NONE => false
                        in
                          if skip then trySecond (js, b)
                          else
                            let
                              val cj = Vector.sub (ccsVec, j)
                              val rj = #rep cj
                              (* Test rep and up to 16 conjugates of rj to see if <x1, x2> = g. *)
                              fun tryConjs (_, [], _) = NONE
                                | tryConjs (0, _, _) = NONE
                                | tryConjs (lim, y :: ys, seen) =
                                    if PG.order (PG.fromGens bdg (deg, [x1, y])) = ordG then SOME y
                                    else
                                      let
                                        fun addCs ([], q, s) = (q, s)
                                          | addCs (sGen :: sRest, q, s) =
                                              let val z = Perm.conjugate (y, sGen) in
                                                case avlFind cmpPerm (s, z) of
                                                  SOME _ => addCs (sRest, q, s)
                                                | NONE => addCs (sRest, q @ [z], avlInsert cmpPerm (s, z, ()))
                                              end
                                        val (ys', seen') = addCs (gGens, ys, seen)
                                      in
                                        tryConjs (lim - 1, ys', seen')
                                      end
                            in
                              case tryConjs (20, [rj], avlInsert cmpPerm (Leaf, rj, ())) of
                                SOME x2 => trySecond (js, SOME (x1, x2, estCost))
                              | NONE => trySecond (js, b)
                            end
                        end
                in
                  trySecond (nonTrivClasses, best)
                end
        in
          tryFirst (firstPool, NONE)
        end

      val chosenGens : Perm.t list =
        case bestPairOpt of
          SOME (x1, x2, _) => [x1, x2]
        | NONE =>
            (* Greedy extension from smallest-pool classes until full group is generated. *)
            let
              fun extend (curSub, accRev, []) =
                    (* Fallback: add any remaining original generators if needed *)
                    let
                      fun addOrig (sub, acc, []) = List.rev acc
                        | addOrig (sub, acc, x :: xs) =
                            if PG.member (sub, x) then addOrig (sub, acc, xs)
                            else
                              let val sub' = PG.fromGens bdg (deg, x :: PG.generators sub) in
                                addOrig (sub', x :: acc, xs)
                              end
                    in
                      addOrig (curSub, accRev, gGens)
                    end
                | extend (curSub, accRev, ci :: rest) =
                    if PG.order curSub = ordG then List.rev accRev
                    else
                      let
                        val rep = #rep (Vector.sub (ccsVec, ci))
                        val candOpt =
                          if not (PG.member (curSub, rep)) then SOME rep
                          else
                            List.find (fn y => not (PG.member (curSub, y))) (expandConjClass (gGens, rep))
                      in
                        case candOpt of
                          NONE => extend (curSub, accRev, rest)
                        | SOME x =>
                            let val sub' = PG.fromGens bdg (deg, x :: PG.generators curSub) in
                              extend (sub', x :: accRev, rest)
                            end
                      end
            in
              extend (PG.trivial deg, [], nonTrivClasses)
            end

      val xVec = Vector.fromList chosenGens
      val r = Vector.length xVec
      val slpEnv = buildPermSlpEnv (bdg, deg, chosenGens)
      val reb = permRebuild slpEnv

      val xClassIdx = Vector.map cMap xVec
      val subOrdVec =
        let
          fun go (i, cur) =
            if i >= r then []
            else
              let val cur' = PG.fromGens bdg (deg, Vector.sub (xVec, i) :: PG.generators cur) in
                PG.order cur' :: go (i + 1, cur')
              end
        in
          Vector.fromList (go (0, PG.trivial deg))
        end

      (* Pairwise invariants of chosenGens. *)
      val pairOrdProd =
        Vector.tabulate (r, fn i =>
          Vector.tabulate (r, fn j => Perm.order (Perm.compose (Vector.sub (xVec, i), Vector.sub (xVec, j)))))
      val pairOrdInv =
        Vector.tabulate (r, fn i =>
          Vector.tabulate (r, fn j => Perm.order (Perm.compose (Vector.sub (xVec, i), Perm.inv (Vector.sub (xVec, j))))))
      val pairOrdComm =
        Vector.tabulate (r, fn i =>
          Vector.tabulate (r, fn j => Perm.order (Perm.commutator (Vector.sub (xVec, i), Vector.sub (xVec, j)))))

      (* Pre-expand candidate pools for i >= 1. *)
      val classElemsCache =
        Vector.tabulate (r, fn i =>
          let val ms = Vector.sub (matchVec, Vector.sub (xClassIdx, i)) in
            if i = 0 then List.map (fn j => #rep (Vector.sub (ccsVec, j))) ms
            else List.concat (List.map (fn j => expandConjClass (gGens, #rep (Vector.sub (ccsVec, j)))) ms)
          end)

      (* Deduplicate passing candidates by conjugation orbits of centralizer C. *)
      fun dedupByCentralizer (cent : PG.t, cands : Perm.t list) : Perm.t list =
        if PG.isTrivial cent then cands
        else
          let
            val cGens = PG.generators cent
            fun go ([], _, repsRev) = List.rev repsRev
              | go (y :: ys, vis, repsRev) =
                  case avlFind cmpPerm (vis, y) of
                    SOME _ => go (ys, vis, repsRev)
                  | NONE =>
                      let
                        val orb = expandConjClass (cGens, y)
                        val vis' = List.foldl (fn (z, m) => avlInsert cmpPerm (m, z, ())) vis orb
                      in
                        go (ys, vis', y :: repsRev)
                      end
          in
            go (cands, Leaf, [])
          end

      (* Centralizer-orbit-reduced DFS finding coset reps of Aut(G) / Inn(G). *)
      fun dfs (i : int, ysRev : Perm.t list, curSub : PG.t, curCent : PG.t, found : Perm.t vector list, nodes : int)
          : Perm.t vector list * int =
        let
          val nodes' = nodes + 1
          val () = GroupBudget.checkBacktrackNodes (bdg, "AutoGroup.autPermGroup", nodes')
        in
          if i >= r then
            let val imgs = Vector.fromList (List.rev ysRev) in
              case verifyPermSlpImages (slpEnv, imgs) of
                SOME _ => (imgs :: found, nodes')
              | NONE => (found, nodes')
            end
          else
            let
              val ys = Vector.fromList (List.rev ysRev)
              val targetSubOrd = Vector.sub (subOrdVec, i)
              fun passPairwise (yi : Perm.t) : bool =
                let
                  fun chk j =
                    if j >= i then true
                    else
                      let val yj = Vector.sub (ys, j) in
                        Perm.order (Perm.compose (yj, yi)) = Vector.sub (Vector.sub (pairOrdProd, j), i)
                        andalso Perm.order (Perm.compose (yj, Perm.inv yi)) = Vector.sub (Vector.sub (pairOrdInv, j), i)
                        andalso Perm.order (Perm.commutator (yj, yi)) = Vector.sub (Vector.sub (pairOrdComm, j), i)
                        andalso chk (j + 1)
                      end
                in
                  chk 0
                end
              val rawCands = Vector.sub (classElemsCache, i)
              val filtered =
                if i = 0 then rawCands
                else
                  List.filter
                    (fn yi => not (PG.member (curSub, yi)) andalso passPairwise yi)
                    rawCands
              val orbReps =
                if i = 0 then filtered
                else dedupByCentralizer (curCent, filtered)

              fun tryReps ([], accFound, nds) = (accFound, nds)
                | tryReps (yi :: rest, accFound, nds) =
                    let
                      val sub' = PG.fromGens bdg (deg, yi :: PG.generators curSub)
                    in
                      if PG.order sub' <> targetSubOrd then
                        tryReps (rest, accFound, nds)
                      else
                        let
                          val cent' =
                            if i + 1 >= r then curCent
                            else if i = 0 then #centralizer (Vector.sub (ccsVec, cMap yi))
                            else PB.centralizerElem bdg (curCent, yi)
                          val (accFound', nds') =
                            dfs (i + 1, yi :: ysRev, sub', cent', accFound, nds)
                        in
                          tryReps (rest, accFound', nds')
                        end
                    end
            in
              tryReps (orbReps, found, nodes')
            end
        end

      val (foundImgVecs, _) = dfs (0, [], PG.trivial deg, g, [], 0)

      fun mkPermAutoFromImgs (imgs : Perm.t vector) : Perm.t auto =
        let
          val vals =
            case verifyPermSlpImages (slpEnv, imgs) of
              SOME v => v
            | NONE => E.raiseError (E.Domain, "AutoGroup.autPermGroup", "invalid automorphism image")
          val fwd = permEvaluatorFromVals (slpEnv, vals)
          (* Build inverse images via shadow-BSGS homomorphism on imgs -> chosenGens. *)
          val imgGrp = PG.fromGens bdg (deg, Vector.foldr (op ::) [] imgs)
          val invHom = PG.homFromImages bdg (imgGrp, gCtx, chosenGens)
          val invImgs = Vector.map (fn x => MM.applyHom (invHom, x)) xVec
          val bwd = reb invImgs
        in
          {
            domainName = domName,
            groupGens = xVec,
            genImages = imgs,
            invGenImages = invImgs,
            fwd = fwd,
            bwd = bwd,
            eqElem = op =,
            cmpElem = cmpPerm,
            rebuild = reb
          }
        end

      val idAuto : Perm.t auto = {
        domainName = domName,
        groupGens = xVec,
        genImages = xVec,
        invGenImages = xVec,
        fwd = fn x => x,
        bwd = fn x => x,
        eqElem = op =,
        cmpElem = cmpPerm,
        rebuild = reb
      }

      fun mkInnerPerm (c : Perm.t) : Perm.t auto =
        let
          val cInv = Perm.inv c
          fun cf x = Perm.conjugate (x, c)
          fun cb y = Perm.conjugate (y, cInv)
          val imgs = Vector.map cf xVec
          val invImgs = Vector.map cb xVec
        in
          {
            domainName = domName,
            groupGens = xVec,
            genImages = imgs,
            invGenImages = invImgs,
            fwd = cf,
            bwd = cb,
            eqElem = op =,
            cmpElem = cmpPerm,
            rebuild = reb
          }
        end

      (* Choose smallest-class seed domain containing generators for compact faithful permRep! *)
      val seedDomain =
        case nonTrivClasses of
          ci :: _ => [#rep (Vector.sub (ccsVec, ci))]
        | [] => []

      val innPairs = List.map (fn x => (x, mkInnerPerm x)) chosenGens
      val foundAutos = List.map mkPermAutoFromImgs foundImgVecs
    in
      buildAutBundle bdg {
        domainName = domName,
        groupOrder = ordG,
        groupGens = xVec,
        groupCtx = gCtx,
        idAuto = idAuto,
        autGens = foundAutos,
        innGenPairs = innPairs,
        seedDomain = seedDomain,
        rebuild = reb
      }
    end

  (* ---- Engine 4: Cannon-Holt Soluble Radical Layer Lifting (H^1 + Compatible Matrices) ---- *)

  fun autPermGroup (bdg : budget) (g : perm_group) : Perm.t t =
    let
      val deg = PG.degree g
      val ordG = PG.order g
      val gCtx = PG.groupCtx g
      val domName = "PermGroup(deg=" ^ Int.toString deg ^ ",order=" ^ IntInf.toString ordG ^ ")"
    in
      if ordG = oneI then
        let
          val reb = fn _ => fn x => x
          val idAuto : Perm.t auto = {
            domainName = domName,
            groupGens = Vector.fromList [],
            genImages = Vector.fromList [],
            invGenImages = Vector.fromList [],
            fwd = fn x => x,
            bwd = fn x => x,
            eqElem = op =,
            cmpElem = cmpPerm,
            rebuild = reb
          }
        in
          buildAutBundle bdg {
            domainName = domName,
            groupOrder = oneI,
            groupGens = Vector.fromList [],
            groupCtx = gCtx,
            idAuto = idAuto,
            autGens = [],
            innGenPairs = [],
            seedDomain = [],
            rebuild = reb
          }
        end
      else if PG.isAbelian g then
        let
          val {quot = ab, hom = toAb} = PS.abelianQuotient bdg g
          val autAb = autAbelianGroup bdg ab
          val abGens = GroupOps.abelianGenerators ab
          val abGenPreimages : Perm.t list =
            let
              val {group = pcG, iso = permToPc} = PC.fromPermGroup bdg g
              fun findPre (ag : AG.elt) : Perm.t =
                case MM.preimageHom (toAb, ag) of
                  SOME p => p
                | NONE =>
                    let
                      val pcGs = PC.pcGens pcG
                      val permGs = List.map (fn e => MM.applyHom (#backward permToPc, e)) pcGs
                      val imgRows = Vector.fromList (List.map (fn p => AG.toCoords (MM.applyHom (toAb, p))) permGs)
                      val invs = Vector.fromList (AG.invariants ab)
                      val rhs = AG.toCoords ag
                    in
                      case MatCtx.solveMod (IntMat.fromRows imgRows, invs, rhs, false) of
                        SOME (sol, _) =>
                          let
                            fun prod (i, [], acc) = acc
                              | prod (i, p :: ps, acc) =
                                  prod (i + 1, ps, Perm.compose (acc, Perm.pow (p, Vector.sub (sol, i))))
                          in
                            prod (0, permGs, Perm.identity deg)
                          end
                      | NONE =>
                          E.raiseError (E.Domain, "AutoGroup.autPermGroup", "abelian preimage failed")
                    end
            in
              List.map findPre abGens
            end
          val preVec = Vector.fromList abGenPreimages
          val fromAb = GroupOps.abelianHomToGroup (ab, gCtx, abGenPreimages)
          val iso = MM.makeIso (toAb, fromAb)
          val slpEnv = buildPermSlpEnv (bdg, deg, abGenPreimages)
        in
          transportAut bdg {
            srcName = domName,
            srcOrder = ordG,
            srcGens = preVec,
            srcCtx = gCtx,
            srcRebuild = permRebuild slpEnv,
            iso = iso,
            dstAut = autAb,
            seedDomain = []
          }
        end
      else
        case Prime.isPrimePower ordG of
          SOME (p, _) =>
            let
              val {group = pcG, iso = permToPc} = PC.fromPermGroup bdg g
            in
              case autPGroupElgo bdg (pcG, p) of
                SOME autPc =>
                  let
                    val permGens = List.map (fn e => MM.applyHom (#backward permToPc, e)) (PC.pcGens pcG)
                    val slpEnv = buildPermSlpEnv (bdg, deg, permGens)
                  in
                    transportAut bdg {
                      srcName = domName,
                      srcOrder = ordG,
                      srcGens = Vector.fromList permGens,
                      srcCtx = gCtx,
                      srcRebuild = permRebuild slpEnv,
                      iso = permToPc,
                      dstAut = autPc,
                      seedDomain = []
                    }
                  end
              | NONE => autPermSearch bdg g
            end
        | NONE =>
            if IntInf.>= (ordG, IntInf.fromInt 120) then
              (case autRadicalLift bdg g of
                 SOME autG => autG
               | NONE => autPermSearch bdg g)
            else autPermSearch bdg g
    end

  and autRadicalLift (bdg : budget) (g : perm_group) : Perm.t t option =
    let
      val deg = PG.degree g
      val ordG = PG.order g
      val fit = PS.fittingSubgroup bdg g
      val fitOrd = PG.order fit
    in
      if fitOrd = oneI orelse fitOrd = ordG then NONE
      else
        let
          val facs = #factors (FactorInt.factorInt fitOrd)
          val (p, _) = List.last facs
          val opG = PS.pCore bdg (g, p)
          val zOp = PB.center bdg opG
          val nSub =
            if PS.isElementaryAbelian bdg zOp then zOp
            else if IntInf.<= (PG.order zOp, IntInf.fromInt 256) then
              let
                val els = PG.elements bdg zOp
                val pElts = List.filter (fn x => Perm.order x = p) els
              in
                if null pElts then PG.trivial deg else PG.fromGens bdg (deg, pElts)
              end
            else PG.trivial deg
          val nOrd = PG.order nSub
        in
          if nOrd = oneI orelse nOrd = ordG orelse not (PS.isElementaryAbelian bdg nSub) then NONE
          else
            let
              val qOrd = IntInf.quot (ordG, nOrd)
              val {group = nPc, iso = nIso} = PC.fromPermGroup bdg nSub
              val d = PC.numPcGens nPc
              val pInt = IntInf.toInt p
              val ff = FiniteField.init (p, 1)
              val fCtx = FiniteField.fieldCtx ff
              val rCtx = #ring fCtx
              val zeroF = #zero rCtx
              val oneF = #one rCtx
              val nBasis = Vector.fromList (List.map (fn e => MM.applyHom (#backward nIso, e)) (PC.pcGens nPc))
              val idDeg = Perm.identity deg

              fun nToVec (x : Perm.t) : FiniteField.elt vector =
                let val ex = PC.exponents (MM.applyHom (#forward nIso, x)) in
                  Vector.tabulate (d, fn i => FiniteField.ofInt (ff, IntInf.fromInt (Vector.sub (ex, i))))
                end

              fun fpToInt (a : FiniteField.elt) : int =
                let val cs = FiniteField.toCoeffs (ff, a) in
                  if Vector.length cs = 0 then 0 else IntInf.toInt (Vector.sub (cs, 0))
                end

              fun vecToN (v : FiniteField.elt vector) : Perm.t =
                let
                  fun go (i, acc) =
                    if i >= d then acc
                    else
                      let val c = fpToInt (Vector.sub (v, i)) in
                        if c = 0 then go (i + 1, acc)
                        else go (i + 1, Perm.compose (acc, Perm.pow (Vector.sub (nBasis, i), IntInf.fromInt c)))
                      end
                in
                  go (0, idDeg)
                end

              fun actMatOf (x : Perm.t) : FiniteField.elt MatCtx.mat =
                Vector.tabulate (d, fn i => nToVec (Perm.conjugate (Vector.sub (nBasis, i), x)))

              val {quot = qGrp, hom = pi} = PG.quotient bdg (g, nSub)
              val qDeg = PG.degree qGrp
              val qGensList = PG.generators qGrp
              val qGensVec = Vector.fromList qGensList
              val r = Vector.length qGensVec

              (* Shadow-BSGS lift map Q -> G so any q in Q lifts cleanly to an element of G! *)
              type qlift_lev = {
                basePt : int,
                gens : (Perm.t * Perm.t) list,
                orbit : int vector,
                parent : int vector,
                edge : (Perm.t * Perm.t) option vector
              }
              fun bQLev (bp, pgs) : qlift_lev =
                let
                  val parArr = Array.array (qDeg, 0)
                  val edgeArr : (Perm.t * Perm.t) option array = Array.array (qDeg, NONE)
                  val orbArr = Array.array (qDeg, 0)
                  val () = Array.update (parArr, bp - 1, ~1)
                  val () = Array.update (orbArr, 0, bp)
                  fun bfs (hd, tl) =
                    if hd >= tl then tl
                    else
                      let
                        val pt = Array.sub (orbArr, hd)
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
                        bfs (hd + 1, step (pgs, tl))
                      end
                  val len = bfs (0, 1)
                in
                  {basePt = bp, gens = pgs, orbit = Vector.tabulate (len, fn i => Array.sub (orbArr, i)),
                   parent = Array.vector parArr, edge = Array.vector edgeArr}
                end
              fun qRep (lev : qlift_lev, pt : int) =
                if Vector.sub (#parent lev, pt - 1) = 0 then NONE
                else
                  let
                    fun tr (c, acc) =
                      let val pr = Vector.sub (#parent lev, c - 1) in
                        if pr = ~1 then acc
                        else case Vector.sub (#edge lev, c - 1) of SOME e => tr (pr, e :: acc) | NONE => acc
                      end
                  in
                    SOME (List.foldl (fn ((ep, eg), (ap, ag)) => (Perm.compose (ap, ep), Perm.compose (ag, eg)))
                            (Perm.identity qDeg, idDeg) (tr (pt, [])))
                  end
              fun qSift (levs, si, x, xg) =
                let
                  val k = Vector.length levs
                  fun go (i, cp, cg) =
                    if Perm.isIdentity cp orelse i >= k then (cp, cg)
                    else
                      let val lv = Vector.sub (levs, i) val pt = Perm.apply (cp, #basePt lv) in
                        if pt = #basePt lv then go (i + 1, cp, cg)
                        else case qRep (lv, pt) of
                          NONE => (cp, cg)
                        | SOME (u, ug) => go (i + 1, Perm.compose (cp, Perm.inv u), Perm.compose (cg, Perm.inv ug))
                      end
                in
                  go (si, x, xg)
                end
              fun qFm x =
                let val v = Perm.toImages x fun go i = if i >= qDeg then NONE else if Vector.sub (v, i) <> i + 1 then SOME (i + 1) else go (i + 1) in go 0 end
              fun qIns (levs, si, s, sg) =
                let
                  val k = Vector.length levs
                  fun fe i = if i >= k then k else if Perm.apply (s, #basePt (Vector.sub (levs, i))) = #basePt (Vector.sub (levs, i)) then fe (i + 1) else i
                  val st = fe si
                  fun upd (i, []) = if st = k then (case qFm s of NONE => [] | SOME bp => [bQLev (bp, [(s, sg)])]) else []
                    | upd (i, lv :: rs) = if i < si orelse i > st then lv :: upd (i + 1, rs) else bQLev (#basePt lv, (s, sg) :: #gens lv) :: upd (i + 1, rs)
                  val lv' = Vector.fromList (upd (0, Vector.foldr (op ::) [] levs))
                in
                  (lv', if st = k then Vector.length lv' - 1 else st)
                end
              val qLiftChain =
                let
                  val pairs = List.map (fn gx => (MM.applyHom (pi, gx), gx)) (PG.generators g)
                  val init =
                    List.foldl
                      (fn ((qp, gx), lvs) =>
                        let val (rp, rg) = qSift (lvs, 0, qp, gx) in
                          if Perm.isIdentity rp then lvs else #1 (qIns (lvs, 0, rp, rg))
                        end)
                      (Vector.fromList []) pairs
                  fun comp (i, lvs) =
                    if i < 0 then lvs
                    else
                      let
                        val lv = Vector.sub (lvs, i)
                        val orb = #orbit lv
                        val oLen = Vector.length orb
                        fun scanO oi =
                          if oi >= oLen then NONE
                          else
                            let
                              val pt = Vector.sub (orb, oi)
                              val (u, ug) = case qRep (lv, pt) of SOME r => r | NONE => (Perm.identity qDeg, idDeg)
                              fun scanG [] = scanO (oi + 1)
                                | scanG ((s, sg) :: rs) =
                                    let
                                      val pt' = Perm.apply (s, pt)
                                      val (u', u'g) = case qRep (lv, pt') of SOME r => r | NONE => (Perm.identity qDeg, idDeg)
                                      val (rp, rg) = qSift (lvs, i + 1, Perm.compose (Perm.compose (u, s), Perm.inv u'),
                                                            Perm.compose (Perm.compose (ug, sg), Perm.inv u'g))
                                    in
                                      if Perm.isIdentity rp then scanG rs else SOME (rp, rg)
                                    end
                            in
                              scanG (#gens lv)
                            end
                      in
                        case scanO 0 of
                          NONE => comp (i - 1, lvs)
                        | SOME (np, ng) => let val (lvs', t) = qIns (lvs, i + 1, np, ng) in comp (t, lvs') end
                      end
                in
                  comp (Vector.length init - 1, init)
                end

              fun liftQ (qElem : Perm.t) : Perm.t =
                let
                  val k = Vector.length qLiftChain
                  fun go (i, cp, acc) =
                    if i >= k then acc
                    else
                      let val lv = Vector.sub (qLiftChain, i) val pt = Perm.apply (cp, #basePt lv) in
                        if pt = #basePt lv then go (i + 1, cp, acc)
                        else case qRep (lv, pt) of
                          NONE => E.raiseError (E.Domain, "AutoGroup.autRadicalLift", "Q lift failed")
                        | SOME (u, ug) => go (i + 1, Perm.compose (cp, Perm.inv u), Perm.compose (ug, acc))
                      end
                in
                  go (0, qElem, idDeg)
                end

              val xVec = Vector.map liftQ qGensVec
              val qSlpEnv = buildPermSlpEnv (bdg, qDeg, qGensList)
              val opsQ = #ops qSlpEnv
              val relNodesQ = Vector.fromList (#relNodes qSlpEnv)
              val nRels = Vector.length relNodesQ

              val idMatD =
                Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => if i = j then oneF else zeroF))
              val zeroMatD =
                Vector.tabulate (d, fn _ => Vector.tabulate (d, fn _ => zeroF))

              (* SLP Fox differentiation on opsQ for given action matrices `mats` (length r)! *)
              fun evalSlpFox (mats : FiniteField.elt MatCtx.mat vector)
                  : FiniteField.elt MatCtx.mat vector vector =
                let
                  val nOps = Vector.length opsQ
                  val invs = Vector.map (fn m => Option.valOf (MatCtx.invOpt fCtx m)) mats
                  val valArr = Array.array (nOps, idMatD)
                  val derArr = Array.array (nOps, Vector.tabulate (r, fn _ => zeroMatD))
                  fun go i =
                    if i >= nOps then ()
                    else
                      let
                        val (vm, ds) =
                          case Vector.sub (opsQ, i) of
                            SOpId => (idMatD, Vector.tabulate (r, fn _ => zeroMatD))
                          | SOpGen j =>
                              (Vector.sub (mats, j),
                               Vector.tabulate (r, fn k => if k = j then idMatD else zeroMatD))
                          | SOpMul (a, b) =>
                              let
                                val va = Array.sub (valArr, a)
                                val vb = Array.sub (valArr, b)
                                val da = Array.sub (derArr, a)
                                val db = Array.sub (derArr, b)
                              in
                                (MatCtx.mul rCtx (va, vb),
                                 Vector.tabulate (r, fn k =>
                                   MatCtx.add rCtx (MatCtx.mul rCtx (Vector.sub (da, k), vb), Vector.sub (db, k))))
                              end
                          | SOpInv a =>
                              let
                                val va = Array.sub (valArr, a)
                                val vaInv = Option.valOf (MatCtx.invOpt fCtx va)
                                val da = Array.sub (derArr, a)
                              in
                                (vaInv,
                                 Vector.tabulate (r, fn k =>
                                   MatCtx.subMat rCtx (zeroMatD, MatCtx.mul rCtx (Vector.sub (da, k), vaInv))))
                              end
                      in
                        Array.update (valArr, i, vm);
                        Array.update (derArr, i, ds);
                        go (i + 1)
                      end
                  val () = go 0
                in
                  Vector.map (fn nd => Array.sub (derArr, nd)) relNodesQ
                end

              val matsM = Vector.map actMatOf xVec
              val foxM = evalSlpFox matsM
              val xSlpVals = evalSlpOps (deg, opsQ, xVec)
              val tailsT = Vector.map (fn nd => nToVec (Vector.sub (xSlpVals, nd))) relNodesQ

              (* Compute Aut(Q) recursively and check Out(Q) size *)
              val autQ = autPermGroup bdg qGrp
              val outOrdQ = outerOrder autQ
            in
              if IntInf.> (outOrdQ, IntInf.fromInt 128) then NONE
              else
                let
                  val {permGroup = autQPg, iso = autQIso} = permRep bdg autQ
                  val {permGroup = outQPg, hom = outQHom} = outerGroup bdg autQ
                  (* Extract one Aut(Q) coset representative per element of Out(Q) via BFS on autQ generators! *)
                  val outReps : (Perm.t auto * bool) list =
                    let
                      val autQGens = generators autQ
                      val autQGensInvs = List.foldr (fn (a, acc) => a :: inv a :: acc) [] autQGens
                      val idQAut = identity autQ
                      val idOut = Perm.identity (PG.degree outQPg)
                      fun bfs ([], [], _, acc) = List.rev acc
                        | bfs ([], bk, seen, acc) = bfs (List.rev bk, [], seen, acc)
                        | bfs (cur :: qs, bk, seen, acc) =
                            let
                              fun step ([], b2, s2, a2) = bfs (qs, b2, s2, a2)
                                | step (gen :: gs, b2, s2, a2) =
                                    let
                                      val nxt = compose (cur, gen)
                                      val outP = MM.applyHom (outQHom, nxt)
                                    in
                                      case avlFind cmpPerm (s2, outP) of
                                        SOME _ => step (gs, b2, s2, a2)
                                      | NONE =>
                                          step (gs, nxt :: b2, avlInsert cmpPerm (s2, outP, ()), (nxt, false) :: a2)
                                    end
                            in
                              step (autQGensInvs, bk, seen, acc)
                            end
                    in
                      bfs ([idQAut], [], avlInsert cmpPerm (Leaf, idOut, ()), [(idQAut, true)])
                    end

                  (* Build combined generating set of G: xVec @ nBasis, and its SLP verifier! *)
                  val allGGens = Vector.foldr (op ::) (Vector.foldr (op ::) [] nBasis) xVec
                  val allGVec = Vector.fromList allGGens
                  val gSlpEnv = buildPermSlpEnv (bdg, deg, allGGens)
                  val gCtx = PG.groupCtx g
                  val rebG = permRebuild gSlpEnv
                  val domName = "PermGroup(deg=" ^ Int.toString deg ^ ",order=" ^ IntInf.toString ordG ^ ")"

                  fun buildVerifiedAuto (imgs : Perm.t vector) : Perm.t auto option =
                    case verifyPermSlpImages (gSlpEnv, imgs) of
                      NONE => NONE
                    | SOME vals =>
                        let
                          val imgSub = PG.fromGens bdg (deg, Vector.foldr (op ::) [] imgs)
                        in
                          if PG.order imgSub <> ordG then NONE
                          else
                            let
                              val fwd = permEvaluatorFromVals (gSlpEnv, vals)
                              val invHom = PG.homFromImages bdg (imgSub, gCtx, allGGens)
                              val invImgs = Vector.map (fn x => MM.applyHom (invHom, x)) allGVec
                            in
                              SOME {
                                domainName = domName,
                                groupGens = allGVec,
                                genImages = imgs,
                                invGenImages = invImgs,
                                fwd = fwd,
                                bwd = rebG invImgs,
                                eqElem = op =,
                                cmpElem = cmpPerm,
                                rebuild = rebG
                              }
                            end
                        end

                  (* 1. Z^1(Q, N) kernel automorphisms: x_i |-> x_i * vecToN(u_i), n_a |-> n_a *)
                  val z1Autos : Perm.t auto list =
                    let
                      val dFox =
                        Vector.tabulate (r * d, fn row =>
                          let val gIdx = row div d val rl = row mod d in
                            Vector.tabulate (nRels * d, fn col =>
                              let val kIdx = col div d val cl = col mod d in
                                Vector.sub (Vector.sub (Vector.sub (Vector.sub (foxM, kIdx), gIdx), rl), cl)
                              end)
                          end)
                      val z1Basis =
                        if nRels = 0 then Vector.tabulate (r * d, fn i =>
                          Vector.tabulate (r * d, fn j => if i = j then oneF else zeroF))
                        else MatCtx.ker fCtx dFox
                    in
                      Vector.foldr
                        (fn (uFull, acc) =>
                          let
                            val xImgs = Vector.tabulate (r, fn i =>
                              let val ui = Vector.tabulate (d, fn c => Vector.sub (uFull, i * d + c)) in
                                Perm.compose (Vector.sub (xVec, i), vecToN ui)
                              end)
                            val fullImgs = Vector.concat [xImgs, nBasis]
                          in
                            case buildVerifiedAuto fullImgs of
                              SOME a => a :: acc
                            | NONE => acc
                          end)
                        [] z1Basis
                    end

                  (* 2. Lift each Out(Q) coset rep via simultaneous (B, U) linear system over F_p! *)
                  val fpElems = List.tabulate (pInt, fn c => FiniteField.ofInt (ff, IntInf.fromInt c))
                  val d2 = d * d
                  val nVars = d2 + r * d

                  fun liftOutRep (barAlpha : Perm.t auto, isIdRep : bool) : Perm.t auto list =
                    let
                      val yVec = Vector.map (fn qg => liftQ (apply (barAlpha, qg))) qGensVec
                      val matsM' = Vector.map actMatOf yVec
                      val foxM' = evalSlpFox matsM'
                      val ySlpVals = evalSlpOps (deg, opsQ, yVec)
                      val tailsS = Vector.map (fn nd => nToVec (Vector.sub (ySlpVals, nd))) relNodesQ

                      val nCompatCols = r * d2
                      val nLiftCols = nRels * d
                      val totalCols = nCompatCols + nLiftCols

                      (* Row vector v = [B (length d^2) || U (length r*d)] satisfies v * A_sys = rhs! *)
                      val aSys =
                        Vector.tabulate (nVars, fn rowIdx =>
                          Vector.tabulate (totalCols, fn colIdx =>
                            if colIdx < nCompatCols then
                              if rowIdx >= d2 then zeroF
                              else
                                let
                                  val bp = rowIdx div d
                                  val bq = rowIdx mod d
                                  val gIdx = colIdx div d2
                                  val rem = colIdx mod d2
                                  val mr = rem div d
                                  val mc = rem mod d
                                  val mg = Vector.sub (matsM, gIdx)
                                  val mg' = Vector.sub (matsM', gIdx)
                                  val t1 = if bq = mc then Vector.sub (Vector.sub (mg, mr), bp) else zeroF
                                  val t2 = if bp = mr then Vector.sub (Vector.sub (mg', bq), mc) else zeroF
                                in
                                  #sub rCtx (t1, t2)
                                end
                            else
                              let
                                val lCol = colIdx - nCompatCols
                                val kIdx = lCol div d
                                val cl = lCol mod d
                              in
                                if rowIdx < d2 then
                                  (* -t_k * B at column cl: rowIdx = (bp, bq) contributes -t_k[bp] when bq = cl *)
                                  let val bp = rowIdx div d val bq = rowIdx mod d in
                                    if bq = cl then #neg rCtx (Vector.sub (Vector.sub (tailsT, kIdx), bp))
                                    else zeroF
                                  end
                                else
                                  (* sum_i u_i * D'_{k,i} *)
                                  let
                                    val uIdx = rowIdx - d2
                                    val gIdx = uIdx div d
                                    val rl = uIdx mod d
                                  in
                                    Vector.sub (Vector.sub (Vector.sub (Vector.sub (foxM', kIdx), gIdx), rl), cl)
                                  end
                              end))

                      val rhsRow =
                        Vector.tabulate (totalCols, fn colIdx =>
                          if colIdx < nCompatCols then zeroF
                          else
                            let val lCol = colIdx - nCompatCols in
                              #neg rCtx (Vector.sub (Vector.sub (tailsS, lCol div d), lCol mod d))
                            end)

                      val partOpt =
                        if totalCols = 0 then SOME (Vector.tabulate (nVars, fn _ => zeroF))
                        else
                          case MatCtx.inverseImage fCtx (aSys, Vector.fromList [rhsRow]) of
                            NONE => NONE
                          | SOME solMat => SOME (Vector.sub (solMat, 0))
                    in
                      case partOpt of
                        NONE => []
                      | SOME v0 =>
                          let
                            val kerMat =
                              if totalCols = 0 then
                                Vector.tabulate (nVars, fn i => Vector.tabulate (nVars, fn j => if i = j then oneF else zeroF))
                              else MatCtx.ker fCtx aSys
                            (* Filter kernel basis to rows having non-zero B-part (since B=0 part is Z^1, already handled!). *)
                            val kerB =
                              Vector.foldr
                                (fn (row, acc) =>
                                  let
                                    fun hasNzB i =
                                      if i >= d2 then false
                                      else not (#isZero rCtx (Vector.sub (row, i))) orelse hasNzB (i + 1)
                                  in
                                    if hasNzB 0 then row :: acc else acc
                                  end)
                                [] kerMat
                            val kerBVec = Vector.fromList kerB
                            val kDim = Vector.length kerBVec

                            fun extractB (v : FiniteField.elt vector) : FiniteField.elt MatCtx.mat =
                              Vector.tabulate (d, fn i => Vector.tabulate (d, fn j => Vector.sub (v, i * d + j)))

                            fun vToAuto (v : FiniteField.elt vector) : Perm.t auto option =
                              let
                                val bMat = extractB v
                              in
                                if #isZero rCtx (MatCtx.det fCtx bMat) then NONE
                                else
                                  let
                                    val xImgs = Vector.tabulate (r, fn i =>
                                      let val ui = Vector.tabulate (d, fn c => Vector.sub (v, d2 + i * d + c)) in
                                        Perm.compose (Vector.sub (yVec, i), vecToN ui)
                                      end)
                                    val nImgs = Vector.tabulate (d, fn i => vecToN (Vector.sub (bMat, i)))
                                  in
                                    buildVerifiedAuto (Vector.concat [xImgs, nImgs])
                                  end
                              end

                            fun searchComb (i, curV, cnt, acc) =
                              if cnt >= 512 orelse (not isIdRep andalso not (null acc)) then (cnt, acc)
                              else if i >= kDim then
                                (case vToAuto curV of
                                   SOME a => (cnt + 1, a :: acc)
                                 | NONE => (cnt + 1, acc))
                              else
                                let
                                  val ki = Vector.sub (kerBVec, i)
                                  fun tryC ([], c, a) = (c, a)
                                    | tryC (s :: ss, c, a) =
                                        if c >= 512 orelse (not isIdRep andalso not (null a)) then (c, a)
                                        else
                                          let
                                            val nxtV =
                                              if #isZero rCtx s then curV
                                              else Vector.tabulate (nVars, fn t =>
                                                #add rCtx (Vector.sub (curV, t), #mul rCtx (s, Vector.sub (ki, t))))
                                            val (c', a') = searchComb (i + 1, nxtV, c, a)
                                          in
                                            tryC (ss, c', a')
                                          end
                                in
                                  tryC (fpElems, cnt, acc)
                                end
                          in
                            #2 (searchComb (0, v0, 0, []))
                          end
                    end

                  val liftedAutos = List.concat (List.map liftOutRep outReps)
                  val idAuto : Perm.t auto = {
                    domainName = domName,
                    groupGens = allGVec,
                    genImages = allGVec,
                    invGenImages = allGVec,
                    fwd = fn x => x,
                    bwd = fn x => x,
                    eqElem = op =,
                    cmpElem = cmpPerm,
                    rebuild = rebG
                  }
                  fun mkInn (c : Perm.t) : Perm.t auto =
                    let
                      val cInv = Perm.inv c
                      fun cf x = Perm.conjugate (x, c)
                      fun cb y = Perm.conjugate (y, cInv)
                      val imgs = Vector.map cf allGVec
                      val invImgs = Vector.map cb allGVec
                    in
                      {
                        domainName = domName,
                        groupGens = allGVec,
                        genImages = imgs,
                        invGenImages = invImgs,
                        fwd = cf,
                        bwd = cb,
                        eqElem = op =,
                        cmpElem = cmpPerm,
                        rebuild = rebG
                      }
                    end
                  val innPairs = List.map (fn x => (x, mkInn x)) allGGens
                in
                  SOME (buildAutBundle bdg {
                    domainName = domName,
                    groupOrder = ordG,
                    groupGens = allGVec,
                    groupCtx = gCtx,
                    idAuto = idAuto,
                    autGens = z1Autos @ liftedAutos,
                    innGenPairs = innPairs,
                    seedDomain = [],
                    rebuild = rebG
                  })
                end
            end
        end
    end

  fun autPcGroup (bdg : budget) (g : pc_group) : pc_elt t =
    let
      val ordG = PC.order g
      val gCtx = PC.groupCtx g
      val pcGs = Vector.fromList (PC.pcGens g)
      val reb = pcRebuild g
      val domName = "PcGroup(order=" ^ IntInf.toString ordG ^ ")"
    in
      if ordG = oneI then
        let
          val idAuto : PC.elt auto = {
            domainName = domName,
            groupGens = pcGs,
            genImages = pcGs,
            invGenImages = pcGs,
            fwd = fn x => x,
            bwd = fn x => x,
            eqElem = op =,
            cmpElem = cmpPcElt,
            rebuild = reb
          }
        in
          buildAutBundle bdg {
            domainName = domName,
            groupOrder = oneI,
            groupGens = pcGs,
            groupCtx = gCtx,
            idAuto = idAuto,
            autGens = [],
            innGenPairs = [],
            seedDomain = [],
            rebuild = reb
          }
        end
      else if PC.isAbelian g then
        let
          val {quot = ab, hom = toAb} = PC.abelianQuotient g
          val autAb = autAbelianGroup bdg ab
          val abGens = GroupOps.abelianGenerators ab
          val pcList = PC.pcGens g
          val imgRows = Vector.fromList (List.map (fn e => AG.toCoords (MM.applyHom (toAb, e))) pcList)
          val invs = Vector.fromList (AG.invariants ab)
          fun findPre (ag : AG.elt) : PC.elt =
            case MatCtx.solveMod (IntMat.fromRows imgRows, invs, AG.toCoords ag, false) of
              SOME (sol, _) =>
                let
                  fun prod (i, [], acc) = acc
                    | prod (i, e :: es, acc) =
                        prod (i + 1, es, PC.mul (g, acc, PC.pow (g, e, Vector.sub (sol, i))))
                in
                  prod (0, pcList, PC.identity g)
                end
            | NONE => E.raiseError (E.Domain, "AutoGroup.autPcGroup", "abelian preimage failed")
          val preList = List.map findPre abGens
          val fromAb = GroupOps.abelianHomToGroup (ab, gCtx, preList)
          val iso = MM.makeIso (toAb, fromAb)
        in
          transportAut bdg {
            srcName = domName,
            srcOrder = ordG,
            srcGens = pcGs,
            srcCtx = gCtx,
            srcRebuild = reb,
            iso = iso,
            dstAut = autAb,
            seedDomain = []
          }
        end
      else
        case PC.isPGroup g of
          SOME (p, _) =>
            (case autPGroupElgo bdg (g, p) of
               SOME autPc => autPc
             | NONE =>
                 let
                   val {group = pg, iso = pcToPerm} = PC.toPermGroup bdg g
                   val autPg = autPermGroup bdg pg
                 in
                   transportAut bdg {
                     srcName = domName,
                     srcOrder = ordG,
                     srcGens = pcGs,
                     srcCtx = gCtx,
                     srcRebuild = reb,
                     iso = pcToPerm,
                     dstAut = autPg,
                     seedDomain = []
                   }
                 end)
        | NONE =>
            let
              val {group = pg, iso = pcToPerm} = PC.toPermGroup bdg g
              val autPg = autPermGroup bdg pg
            in
              transportAut bdg {
                srcName = domName,
                srcOrder = ordG,
                srcGens = pcGs,
                srcCtx = gCtx,
                srcRebuild = reb,
                iso = pcToPerm,
                dstAut = autPg,
                seedDomain = []
              }
            end
    end

  (* ---- Holomorph G :| Aut(G) as permutation group on |G| points ---- *)

  fun holomorphPerm (bdg : budget) (g : perm_group)
      : {holomorph : perm_group, embedding : (Perm.t, Perm.t) MM.hom} =
    let
      val degG = PG.degree g
      val ordG = PG.order g
      val () =
        if IntInf.> (ordG, IntInf.fromInt (#maxCosets bdg)) then
          E.raiseError (E.Budget, "AutoGroup.holomorphPerm", "group order exceeds maxCosets")
        else ()
      val idG = Perm.identity degG
      val rawElems = PG.elements bdg g
      (* Place identity at index 0 (point 1) so preimage of embedding is O(1). *)
      val elemsList = idG :: List.filter (fn x => x <> idG) rawElems
      val elemsVec = Vector.fromList elemsList
      val n = Vector.length elemsVec
      val elemMap =
        let
          fun ins (i, m) =
            if i >= n then m
            else ins (i + 1, avlInsert cmpPerm (m, Vector.sub (elemsVec, i), i + 1))
        in
          ins (0, Leaf)
        end
      fun idxOf x =
        case avlFind cmpPerm (elemMap, x) of
          SOME i => i
        | NONE => E.raiseError (E.Domain, "AutoGroup.holomorphPerm", "element outside group")

      (* Right regular representation rho : G -> S_n, g_i |-> g_i * x *)
      fun regPerm (x : Perm.t) : Perm.t =
        Perm.fromImages
          (Vector.tabulate (n, fn i => idxOf (Perm.compose (Vector.sub (elemsVec, i), x))))

      val autG = autPermGroup bdg g
      (* Automorphism action theta : Aut(G) -> S_n, g_i |-> f(g_i) *)
      fun autPerm (f : Perm.t auto) : Perm.t =
        Perm.fromImages
          (Vector.tabulate (n, fn i => idxOf (apply (f, Vector.sub (elemsVec, i)))))

      val regGens = List.map regPerm (PG.generators g)
      val autGensP = List.map autPerm (generators autG)
      val hol =
        if n <= 1 then PG.trivial 1
        else PG.fromGens bdg (n, regGens @ autGensP)
      val regImgGrp =
        if n <= 1 then PG.trivial 1
        else PG.fromGens bdg (n, regGens)

      val embHom =
        MM.makeHom {
          kind = MM.GroupHom,
          map = MM.partialMap {
            domainName = "PermGroup(deg=" ^ Int.toString degG ^ ")",
            codomainName = "Holomorph(deg=" ^ Int.toString n ^ ")",
            applyOpt = fn x => if PG.member (g, x) then SOME (regPerm x) else NONE,
            preimageOpt = SOME (fn p =>
              if PG.member (regImgGrp, p) then
                SOME (Vector.sub (elemsVec, Perm.apply (p, 1) - 1))
              else NONE)
          },
          isInjectiveOpt = SOME true,
          isSurjectiveOpt = SOME (order autG = oneI),
          kernelGensOpt = SOME [],
          imageGensOpt = SOME regGens
        }
    in
      {holomorph = hol, embedding = embHom}
    end
end
