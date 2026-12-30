(* Structural series, solvable radical, Fitting and Frattini subgroups, socle,
   chief and composition series with simple group naming, Cannon-Holt-Slattery
   conjugacy classes, Cannon-Cox-Holt normal subgroups, maximal subgroups,
   cyclic-extension subgroup lattice, and exact group isomorphism (`H65`).

   Implements: PERM_SUBGROUPS where type perm_group = PermGroup.t *)
structure PermSubgroups :> PERM_SUBGROUPS where type perm_group = PermGroup.t =
struct
  type budget = GroupBudget.t
  type perm_group = PermGroup.t

  type conj_class = {
    rep : Perm.t,
    order : IntInf.int,
    length : IntInf.int,
    centralizer : perm_group
  }

  type subgroup_class = {
    subgroup : perm_group,
    order : IntInf.int,
    length : IntInf.int
  }

  type comp_factor = {
    order : IntInf.int,
    name : string,
    degree : int
  }

  type subgroup_filter = {
    orderEqual : IntInf.int option,
    orderDividing : IntInf.int option,
    orderMultipleOf : IntInf.int option,
    indexLimit : IntInf.int option
  }

  type lattice_node = {
    id : int,
    subgroup : perm_group,
    order : IntInf.int,
    classLength : IntInf.int,
    parents : int list,
    children : int list
  }

  val zeroI : IntInf.int = IntInf.fromInt 0
  val oneI : IntInf.int = IntInf.fromInt 1
  val twoI : IntInf.int = IntInf.fromInt 2

  (* ---- Comparison and small internal helpers ---- *)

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

  fun compareIntList (xs : int list, ys : int list) : order =
    case (xs, ys) of
      ([], []) => EQUAL
    | ([], _) => LESS
    | (_, []) => GREATER
    | (x :: xt, y :: yt) =>
        case Int.compare (x, y) of
          EQUAL => compareIntList (xt, yt)
        | c => c

  fun cycleShape (p : Perm.t) : int list =
    ListSort.sort Int.compare (List.map List.length (Perm.cycles p))

  fun orbitShape (h : perm_group) : int list =
    ListSort.sort Int.compare (List.map List.length (PermGroup.orbits h))

  fun liftSubgroup (bdg : budget) (g : perm_group, hom : (Perm.t, Perm.t) MathMap.hom,
                                   kernel : perm_group, imgSub : perm_group) : perm_group =
    let
      val preGens =
        List.map
          (fn y =>
            case MathMap.preimageHom (hom, y) of
              SOME x => x
            | NONE =>
                MathError.raiseError
                  (MathError.Domain, "PermSubgroups.liftSubgroup",
                   "quotient homomorphism failed to lift generator"))
          (PermGroup.generators imgSub)
    in
      PermGroup.fromGens bdg (PermGroup.degree g, PermGroup.generators kernel @ preGens)
    end

  structure PermMap = OrdMapFn (struct type ord_key = Perm.t val compare = comparePerm end)

  structure ShapeMap = OrdMapFn (
    struct
      type ord_key = IntInf.int * int list
      fun compare ((o1, s1), (o2, s2)) =
        case IntInf.compare (o1, o2) of
          EQUAL => compareIntList (s1, s2)
        | c => c
    end)

  (* ---- Characteristic series and basic structural predicates ---- *)

  fun derivedSubgroup (bdg : budget) (g : perm_group) : perm_group =
    PermGroup.commutatorSubgroup bdg (g, g)

  fun derivedSeries (bdg : budget) (g : perm_group) : perm_group list =
    let
      fun go (cur, acc) =
        let val nxt = derivedSubgroup bdg cur in
          if PermGroup.equal (nxt, cur) then List.rev (cur :: acc)
          else go (nxt, cur :: acc)
        end
    in
      go (g, [])
    end

  fun lowerCentralSeries (bdg : budget) (g : perm_group) : perm_group list =
    let
      fun go (cur, acc) =
        let val nxt = PermGroup.commutatorSubgroup bdg (cur, g) in
          if PermGroup.equal (nxt, cur) then List.rev (cur :: acc)
          else go (nxt, cur :: acc)
        end
    in
      go (g, [])
    end

  fun upperCentralSeries (bdg : budget) (g : perm_group) : perm_group list =
    let
      val z0 = PermGroup.trivial (PermGroup.degree g)
      fun go (cur, acc) =
        if PermGroup.equal (cur, g) then List.rev (cur :: acc)
        else
          let
            val {quot, hom} = PermGroup.quotient bdg (g, cur)
            val zBar = PermBacktrack.center bdg quot
          in
            if PermGroup.isTrivial zBar then List.rev (cur :: acc)
            else
              let val nxt = liftSubgroup bdg (g, hom, cur, zBar) in
                go (nxt, cur :: acc)
              end
          end
    in
      go (z0, [])
    end

  fun isSolvable (bdg : budget) (g : perm_group) : bool =
    PermGroup.isTrivial (List.last (derivedSeries bdg g))

  fun isNilpotent (bdg : budget) (g : perm_group) : bool =
    PermGroup.isTrivial (List.last (lowerCentralSeries bdg g))

  fun isPerfect (bdg : budget) (g : perm_group) : bool =
    PermGroup.equal (derivedSubgroup bdg g, g)

  fun isElementaryAbelian (_ : budget) (g : perm_group) : bool =
    if PermGroup.isTrivial g then true
    else if not (PermGroup.isAbelian g) then false
    else
      case Prime.isPrimePower (PermGroup.order g) of
        NONE => false
      | SOME (p, _) =>
          List.all (fn x => Perm.isIdentity (Perm.pow (x, p))) (PermGroup.generators g)

  (* ---- Core, p-Core, Fitting, Radical ---- *)

  fun core (bdg : budget) (g : perm_group, h : perm_group) : perm_group =
    if not (PermGroup.isSubgroup (h, g)) then
      MathError.raiseError (MathError.Domain, "PermSubgroups.core", "second argument is not a subgroup")
    else if PermGroup.isNormal (h, g) then h
    else
      let val idx = PermGroup.index (g, h) in
        if IntInf.<= (idx, IntInf.fromInt (Int.min (2048, #maxCosets bdg))) then
          #kernel (PermGroup.actionOnCosets bdg (g, h))
        else
          let
            val gGens = PermGroup.generators g
            fun shrink cur =
              if PermGroup.isTrivial cur then cur
              else
                let
                  fun findShrinking [] = NONE
                    | findShrinking (s :: ss) =
                        let val c = PermGroup.conjugateSubgroup bdg (cur, s) in
                          if PermGroup.equal (c, cur) then findShrinking ss
                          else SOME (PermBacktrack.intersection bdg (cur, c))
                        end
                in
                  case findShrinking gGens of
                    NONE => cur
                  | SOME nxt => shrink nxt
                end
          in
            shrink h
          end
      end

  fun pCore (bdg : budget) (g : perm_group, p : IntInf.int) : perm_group =
    if not (Prime.isPrime p) then
      MathError.raiseError
        (MathError.NotPrime, "PermSubgroups.pCore",
         "argument " ^ IntInf.toString p ^ " is not prime")
    else
      let val syl = PermBacktrack.sylowSubgroup bdg (g, p) in
        core bdg (g, syl)
      end

  fun fittingSubgroup (bdg : budget) (g : perm_group) : perm_group =
    let
      val ord = PermGroup.order g
      val n = PermGroup.degree g
    in
      if ord = oneI then PermGroup.trivial n
      else
        let
          val primes = List.map #1 (#factors (FactorInt.factorInt ord))
          val gens =
            List.foldl
              (fn (p, acc) => PermGroup.generators (pCore bdg (g, p)) @ acc)
              []
              primes
        in
          PermGroup.fromGens bdg (n, gens)
        end
    end

  fun solvableRadical (bdg : budget) (g : perm_group) : perm_group =
    if isSolvable bdg g then g
    else
      let val fit = fittingSubgroup bdg g in
        if PermGroup.isTrivial fit then fit
        else
          let
            val {quot, hom} = PermGroup.quotient bdg (g, fit)
            val radBar = solvableRadical bdg quot
          in
            liftSubgroup bdg (g, hom, fit, radBar)
          end
      end

  (* ---- Abelian quotient `g / g'` ---- *)

  fun abelianQuotient (bdg : budget) (g : perm_group)
      : {quot : AbelianGroup.t, hom : (Perm.t, AbelianGroup.elt) MathMap.hom} =
    let
      val d = derivedSubgroup bdg g
      val {quot = qGrp, hom = qHom} = PermGroup.quotient bdg (g, d)
      val qGens =
        List.filter (fn p => not (Perm.isIdentity p)) (PermGroup.generators qGrp)
      val qDeg = PermGroup.degree qGrp
      val r = List.length qGens
    in
      if r = 0 then
        let
          val abTriv = AbelianGroup.fromInvariants (0, [])
          val z = AbelianGroup.zero abTriv
          val hom =
            MathMap.makeHom {
              kind = MathMap.GroupHom,
              map = MathMap.partialMap {
                domainName = "PermGroup",
                codomainName = "AbelianGroup",
                applyOpt = fn x => if PermGroup.member (g, x) then SOME z else NONE,
                preimageOpt = SOME (fn y => if y = z then SOME (Perm.identity (PermGroup.degree g)) else NONE)
              },
              isInjectiveOpt = SOME (PermGroup.isTrivial g),
              isSurjectiveOpt = SOME true,
              kernelGensOpt = SOME (PermGroup.generators g),
              imageGensOpt = SOME []
            }
        in
          {quot = abTriv, hom = hom}
        end
      else
        let
          (* Build chain H_0 = 1 <= H_1 = <a_0> <= ... <= H_r = qGrp *)
          val aVec = Vector.fromList qGens
          val aInvVec = Vector.map Perm.inv aVec
          val hArr : perm_group array = Array.array (r + 1, PermGroup.trivial qDeg)
          val dArr : IntInf.int array = Array.array (r, oneI)
          fun buildChain i =
            if i >= r then ()
            else
              let
                val prev = Array.sub (hArr, i)
                val next = PermGroup.fromGens bdg (qDeg, Vector.sub (aVec, i) :: PermGroup.generators prev)
                val relOrd = IntInf.quot (PermGroup.order next, PermGroup.order prev)
              in
                Array.update (hArr, i + 1, next);
                Array.update (dArr, i, relOrd);
                buildChain (i + 1)
              end
          val () = buildChain 0
          val hVec = Array.vector hArr
          val dVec = Array.vector dArr

          (* Decompose x in H_k into [e_0, ..., e_{k-1}] with 0 <= e_j < d_j *)
          fun decompose (k : int, x : Perm.t) : IntInf.int list =
            if k <= 0 then []
            else
              let
                val hk1 = Vector.sub (hVec, k - 1)
                val dk = Vector.sub (dVec, k - 1)
                val aiInv = Vector.sub (aInvVec, k - 1)
                fun findExp (e : IntInf.int, cur : Perm.t) : IntInf.int * Perm.t =
                  if PermGroup.member (hk1, cur) then (e, cur)
                  else if IntInf.>= (e, dk) then
                    MathError.raiseError
                      (MathError.Domain, "PermSubgroups.abelianQuotient",
                       "element decomposition failed in abelian quotient")
                  else findExp (IntInf.+ (e, oneI), Perm.compose (cur, aiInv))
                val (ek, rem) = findExp (zeroI, x)
              in
                decompose (k - 1, rem) @ [ek]
              end

          (* Relation matrix: row i expresses a_i^{d_i} = prod_{j<i} a_j^{e_j} *)
          val relRows =
            Vector.tabulate (r, fn i =>
              let
                val di = Vector.sub (dVec, i)
                val pwr = Perm.pow (Vector.sub (aVec, i), di)
                val es = Vector.fromList (decompose (i, pwr))
              in
                Vector.tabulate (r, fn j =>
                  if j < i then IntInf.~ (Vector.sub (es, j))
                  else if j = i then di
                  else zeroI)
              end)
          val {group = abGrp, project, lift} = AbelianGroup.fromRelations (r, relRows)
          fun mapQToAb (q : Perm.t) : AbelianGroup.elt =
            project (Vector.fromList (decompose (r, q)))
          fun liftAbToQ (e : AbelianGroup.elt) : Perm.t =
            let
              val cs = lift e
              fun fold (i, acc) =
                if i >= r then acc
                else
                  let val ci = Vector.sub (cs, i) in
                    if ci = zeroI then fold (i + 1, acc)
                    else fold (i + 1, Perm.compose (acc, Perm.pow (Vector.sub (aVec, i), ci)))
                  end
            in
              fold (0, Perm.identity qDeg)
            end
          val qToAb =
            MathMap.makeHom {
              kind = MathMap.GroupHom,
              map = MathMap.partialMap {
                domainName = "PermGroup",
                codomainName = "AbelianGroup",
                applyOpt = fn q => if PermGroup.member (qGrp, q) then SOME (mapQToAb q) else NONE,
                preimageOpt = SOME (fn e => SOME (liftAbToQ e))
              },
              isInjectiveOpt = SOME true,
              isSurjectiveOpt = SOME true,
              kernelGensOpt = SOME [],
              imageGensOpt = SOME (List.map mapQToAb qGens)
            }
          val combined = MathMap.composeHom (qHom, qToAb)
        in
          {quot = abGrp, hom = combined}
        end
    end

  (* ---- Conjugacy classes (Direct BFS for small groups + Cannon-Holt-Slattery) ---- *)

  fun sortClasses (cs : conj_class list) : conj_class list =
    ListSort.sort
      (fn (a, b) =>
        case IntInf.compare (#order a, #order b) of
          EQUAL =>
            (case IntInf.compare (#length a, #length b) of
               EQUAL => comparePerm (#rep a, #rep b)
             | c => c)
        | c => c)
      cs

  fun conjugacyClasses (bdg : budget) (g : perm_group) : conj_class list =
    let
      val ord = PermGroup.order g
      val n = PermGroup.degree g
      val idP = Perm.identity n
      val gGens = PermGroup.generators g
    in
      if ord = oneI then
        [{rep = idP, order = oneI, length = oneI, centralizer = g}]
      else if IntInf.<= (ord, IntInf.fromInt (Int.min (512, #maxCosets bdg))) then
        (* Fast direct conjugation partition on all elements *)
        let
          val elems = PermGroup.elements bdg g
          fun partition ([], _, classes) = sortClasses classes
            | partition (x :: xs, visited, classes) =
                if PermMap.member (visited, x) then partition (xs, visited, classes)
                else
                  let
                    (* BFS conjugation orbit of x *)
                    fun bfs ([], vis, cnt) = (vis, cnt)
                      | bfs (cur :: qs, vis, cnt) =
                          let
                            fun step ([], q2, v2, c2) = bfs (q2, v2, c2)
                              | step (s :: ss, q2, v2, c2) =
                                  let val nxt = Perm.conjugate (cur, s) in
                                    if PermMap.member (v2, nxt) then step (ss, q2, v2, c2)
                                    else step (ss, nxt :: q2, PermMap.insert (v2, nxt, ()), c2 + 1)
                                  end
                          in
                            step (gGens, qs, vis, cnt)
                          end
                    val vis0 = PermMap.insert (visited, x, ())
                    val (vis1, len) = bfs ([x], vis0, 1)
                    val cent = PermBacktrack.centralizerElem bdg (g, x)
                    val cls : conj_class = {
                      rep = x,
                      order = Perm.order x,
                      length = IntInf.fromInt len,
                      centralizer = cent
                    }
                  in
                    partition (xs, vis1, cls :: classes)
                  end
        in
          partition (elems, PermMap.empty, [])
        end
      else
        (* Cannon-Holt-Slattery: random sampling + power closure + normal-subgroup lifting,
           certified 100% by the exact Class Equation sum |C| = |G|! *)
        let
          val idCls : conj_class = {rep = idP, order = oneI, length = oneI, centralizer = g}
          val initMap = ShapeMap.singleton ((oneI, cycleShape idP), [idCls])
          fun tryAdd (y : Perm.t, buckets : conj_class list ShapeMap.map,
                      covered : IntInf.int, count : int)
              : conj_class list ShapeMap.map * IntInf.int * int =
            if covered >= ord orelse Perm.isIdentity y then (buckets, covered, count)
            else
              let
                val key = (Perm.order y, cycleShape y)
                val existing =
                  case ShapeMap.find (buckets, key) of
                    SOME cs => cs
                  | NONE => []
                val already =
                  List.exists (fn c => PermBacktrack.isConjugate bdg (g, y, #rep c)) existing
              in
                if already then (buckets, covered, count)
                else
                  let
                    val cent = PermBacktrack.centralizerElem bdg (g, y)
                    val len = IntInf.quot (ord, PermGroup.order cent)
                    val cls : conj_class = {rep = y, order = #1 key, length = len, centralizer = cent}
                    val count' = count + 1
                    val () = GroupBudget.checkSubgroups (bdg, "PermSubgroups.conjugacyClasses", count')
                  in
                    (ShapeMap.insert (buckets, key, cls :: existing),
                     IntInf.+ (covered, len),
                     count')
                  end
              end

          fun tryElemAndPowers (x : Perm.t, buckets, covered, count) =
            if covered >= ord orelse Perm.isIdentity x then (buckets, covered, count)
            else
              let
                val ox = Perm.order x
                val (b1, cov1, cnt1) = tryAdd (x, buckets, covered, count)
              in
                if cov1 >= ord then (b1, cov1, cnt1)
                else if IntInf.<= (ox, IntInf.fromInt 16) then
                  let
                    val oxInt = IntInf.toInt ox
                    fun tryP (e, b, cov, cnt) =
                      if e >= oxInt orelse cov >= ord then (b, cov, cnt)
                      else
                        let val (b', cov', cnt') = tryAdd (Perm.pow (x, IntInf.fromInt e), b, cov, cnt) in
                          tryP (e + 1, b', cov', cnt')
                        end
                  in
                    tryP (2, b1, cov1, cnt1)
                  end
                else
                  let
                    val divs = FactorInt.divisors ox
                    fun tryD (i, b, cov, cnt) =
                      if i >= Vector.length divs orelse cov >= ord then (b, cov, cnt)
                      else
                        let val d = Vector.sub (divs, i) in
                          if d = oneI orelse d = ox then tryD (i + 1, b, cov, cnt)
                          else
                            let val (b', cov', cnt') = tryAdd (Perm.pow (x, d), b, cov, cnt) in
                              tryD (i + 1, b', cov', cnt')
                            end
                        end
                  in
                    tryD (0, b1, cov1, cnt1)
                  end
              end

          (* Seed with generators, strong generators, and center elements *)
          val seeds = gGens @ PermGroup.strongGens g
          val (b0, cov0, cnt0) =
            List.foldl (fn (s, (b, c, k)) => tryElemAndPowers (s, b, c, k)) (initMap, oneI, 1) seeds

          (* Random sampling + power closure *)
          val maxSamples = Int.min (12000, #maxIters (#math bdg))
          fun randLoop (0, _, b, cov, cnt) = (b, cov, cnt)
            | randLoop (rem, rng, b, cov, cnt) =
                if cov >= ord then (b, cov, cnt)
                else
                  let
                    val (x, rng') = PermGroup.random (g, rng)
                    val (b', cov', cnt') = tryElemAndPowers (x, b, cov, cnt)
                  in
                    randLoop (rem - 1, rng', b', cov', cnt')
                  end
          val (b1, cov1, cnt1) = randLoop (maxSamples, Random.fromSeed 0wx7F4A7C159E3779B9, b0, cov0, cnt0)

          (* Cannon-Holt-Slattery normal-subgroup lifting fallback if any tiny class was missed *)
          val (bFinal, covFinal, _) =
            if cov1 >= ord then (b1, cov1, cnt1)
            else
              let
                val cent = PermBacktrack.center bdg g
                val (b2, cov2, cnt2) =
                  if IntInf.> (PermGroup.order cent, oneI) andalso IntInf.<= (PermGroup.order cent, IntInf.fromInt 256) then
                    List.foldl
                      (fn (z, (b, c, k)) => tryAdd (z, b, c, k))
                      (b1, cov1, cnt1)
                      (PermGroup.elements bdg cent)
                  else (b1, cov1, cnt1)
                fun tryLiftVia (normSub : perm_group, b, cov, cnt) =
                  if cov >= ord orelse PermGroup.isTrivial normSub orelse PermGroup.equal (normSub, g) then
                    (b, cov, cnt)
                  else if IntInf.> (PermGroup.order normSub, IntInf.fromInt 512) then
                    (b, cov, cnt)
                  else
                    let
                      val {quot = qGrp, hom = qHom} = PermGroup.quotient bdg (g, normSub)
                      val qClasses = conjugacyClasses bdg qGrp
                      val nElems = PermGroup.elements bdg normSub
                    in
                      List.foldl
                        (fn (qc, (bk, cv, ct)) =>
                          if cv >= ord then (bk, cv, ct)
                          else
                            case MathMap.preimageHom (qHom, #rep qc) of
                              NONE => (bk, cv, ct)
                            | SOME liftRep =>
                                List.foldl
                                  (fn (ne, (bk2, cv2, ct2)) =>
                                    tryAdd (Perm.compose (ne, liftRep), bk2, cv2, ct2))
                                  (bk, cv, ct)
                                  nElems)
                        (b, cov, cnt)
                        qClasses
                    end
                val (b3, cov3, cnt3) = tryLiftVia (cent, b2, cov2, cnt2)
                val (b4, cov4, cnt4) =
                  if cov3 >= ord then (b3, cov3, cnt3)
                  else tryLiftVia (fittingSubgroup bdg g, b3, cov3, cnt3)
                val (b5, cov5, cnt5) =
                  if cov4 >= ord then (b4, cov4, cnt4)
                  else tryLiftVia (derivedSubgroup bdg g, b4, cov4, cnt4)
              in
                (b5, cov5, cnt5)
              end
          val allClasses = ShapeMap.foldl (fn (cs, acc) => cs @ acc) [] bFinal
        in
          if covFinal < ord then
            MathError.raiseError
              (MathError.Budget, "PermSubgroups.conjugacyClasses",
               "could not certify complete conjugacy class sum within budget")
          else
            sortClasses allClasses
        end
    end

  fun classMap (bdg : budget) (g : perm_group, classes : conj_class list) : Perm.t -> int =
    let
      val buckets =
        let
          fun addAll (_, [], m) = m
            | addAll (idx, c :: cs, m) =
                let
                  val key = (#order c, cycleShape (#rep c))
                  val prev = case ShapeMap.find (m, key) of SOME xs => xs | NONE => []
                in
                  addAll (idx + 1, cs, ShapeMap.insert (m, key, (idx, #rep c) :: prev))
                end
        in
          addAll (0, classes, ShapeMap.empty)
        end
    in
      fn x =>
        if not (PermGroup.member (g, x)) then
          MathError.raiseError (MathError.Domain, "PermSubgroups.classMap", "element does not lie in group")
        else
          let val key = (Perm.order x, cycleShape x) in
            case ShapeMap.find (buckets, key) of
              NONE =>
                MathError.raiseError (MathError.Domain, "PermSubgroups.classMap", "class list is incomplete")
            | SOME cands =>
                let
                  fun find [] =
                        MathError.raiseError (MathError.Domain, "PermSubgroups.classMap", "class list is incomplete")
                    | find ((idx, rep) :: rest) =
                        if PermBacktrack.isConjugate bdg (g, x, rep) then idx
                        else find rest
                in
                  find cands
                end
          end
    end

  fun exponent (bdg : budget) (g : perm_group) : IntInf.int =
    if PermGroup.isTrivial g then oneI
    else if PermGroup.isAbelian g then
      List.foldl (fn (p, acc) => FactorInt.lcm (acc, Perm.order p)) oneI (PermGroup.generators g)
    else
      List.foldl (fn (c, acc) => FactorInt.lcm (acc, #order c)) oneI (conjugacyClasses bdg g)

  (* ---- Normal subgroups (Cannon-Cox-Holt via principal normal closures), Socle, Chief & Composition Series ---- *)

  fun principalNormalSubgroups (bdg : budget) (g : perm_group) : perm_group list =
    let
      val n = PermGroup.degree g
      val classes = conjugacyClasses bdg g
      fun addUnique (cand : perm_group, acc : perm_group list) : perm_group list =
        if List.exists (fn h => PermGroup.equal (h, cand)) acc then acc
        else cand :: acc
    in
      List.foldl
        (fn (c, acc) =>
          if #order c = oneI then acc
          else
            let
              val cyc = PermGroup.fromGens bdg (n, [#rep c])
              val nc = PermGroup.normalClosure bdg (g, cyc)
            in
              addUnique (nc, acc)
            end)
        []
        classes
    end

  fun minimalNormalSubgroups (bdg : budget) (g : perm_group) : perm_group list =
    if PermGroup.isTrivial g then []
    else
      let
        val principals = principalNormalSubgroups bdg g
        fun isMin m =
          not (List.exists
            (fn other =>
              IntInf.< (PermGroup.order other, PermGroup.order m)
              andalso PermGroup.isSubgroup (other, m))
            principals)
      in
        ListSort.sort
          (fn (a, b) => IntInf.compare (PermGroup.order a, PermGroup.order b))
          (List.filter isMin principals)
      end

  fun normalSubgroups (bdg : budget) (g : perm_group) : subgroup_class list =
    let
      val n = PermGroup.degree g
      val triv = PermGroup.trivial n
    in
      if PermGroup.isTrivial g then
        [{subgroup = triv, order = oneI, length = oneI}]
      else
        let
          val principals = principalNormalSubgroups bdg g
          (* Close {1} U principals under join <N1, N2> = N1 * N2 *)
          fun memberSub (cand, xs) = List.exists (fn h => PermGroup.equal (h, cand)) xs
          fun bfs ([], found, count) = found
            | bfs (cur :: qs, found, count) =
                let
                  fun step ([], q2, f2, c2) = bfs (q2, f2, c2)
                    | step (p :: ps, q2, f2, c2) =
                        if PermGroup.isSubgroup (p, cur) then step (ps, q2, f2, c2)
                        else
                          let
                            val joined = PermGroup.fromGens bdg (n, PermGroup.generators cur @ PermGroup.generators p)
                          in
                            if memberSub (joined, f2) then step (ps, q2, f2, c2)
                            else
                              let val c' = c2 + 1 in
                                GroupBudget.checkSubgroups (bdg, "PermSubgroups.normalSubgroups", c');
                                step (ps, joined :: q2, joined :: f2, c')
                              end
                          end
                in
                  step (principals, qs, found, count)
                end
          val initFound = triv :: principals
          val allNorms = bfs (principals, initFound, List.length initFound)
          val sorted =
            ListSort.sort
              (fn (a, b) => IntInf.compare (PermGroup.order a, PermGroup.order b))
              allNorms
        in
          List.map (fn h => {subgroup = h, order = PermGroup.order h, length = oneI}) sorted
        end
    end

  fun maximalNormalSubgroups (bdg : budget) (g : perm_group) : perm_group list =
    if PermGroup.isTrivial g then []
    else
      let
        val gOrd = PermGroup.order g
        val proper =
          List.filter (fn sc => IntInf.< (#order sc, gOrd)) (normalSubgroups bdg g)
        val subs = List.map #subgroup proper
        fun isMax m =
          not (List.exists
            (fn other =>
              IntInf.> (PermGroup.order other, PermGroup.order m)
              andalso PermGroup.isSubgroup (m, other))
            subs)
      in
        List.filter isMax subs
      end

  fun isSimple (bdg : budget) (g : perm_group) : bool =
    let val ord = PermGroup.order g in
      if IntInf.<= (ord, oneI) then false
      else if PermGroup.isAbelian g then Prime.isPrime ord
      else if not (isPerfect bdg g) then false
      else
        case minimalNormalSubgroups bdg g of
          [m] => PermGroup.equal (m, g)
        | _ => false
    end

  fun socle (bdg : budget) (g : perm_group) : perm_group =
    let
      val mins = minimalNormalSubgroups bdg g
      val gens = List.foldl (fn (m, acc) => PermGroup.generators m @ acc) [] mins
    in
      PermGroup.fromGens bdg (PermGroup.degree g, gens)
    end

  fun socleFactors (bdg : budget) (g : perm_group) : perm_group list =
    let
      val n = PermGroup.degree g
      val mins = minimalNormalSubgroups bdg g
      val soc = socle bdg g
      fun splitMinNormal (m : perm_group) : perm_group list =
        if isSimple bdg m then [m]
        else if PermGroup.isAbelian m then
          (* Elementary abelian p-group: decompose into independent cyclic C_p factors *)
          let
            val mGens = PermGroup.generators m
            fun extract ([], _, factors) = List.rev factors
              | extract (x :: xs, accSub, factors) =
                  if PermGroup.member (accSub, x) then extract (xs, accSub, factors)
                  else
                    let
                      val f = PermGroup.fromGens bdg (n, [x])
                      val acc' = PermGroup.fromGens bdg (n, x :: PermGroup.generators accSub)
                    in
                      extract (xs, acc', f :: factors)
                    end
          in
            extract (mGens, PermGroup.trivial n, [])
          end
        else
          (* Non-abelian minimal normal subgroup M = T_1 x ... x T_r: minimal normal subgroups of M are T_i *)
          minimalNormalSubgroups bdg m
      val rawFactors = List.concat (List.map splitMinNormal mins)
      (* Retain an independent direct-product basis spanning socle(g) *)
      fun pickIndep ([], _, acc) = List.rev acc
        | pickIndep (f :: fs, span, acc) =
            if PermGroup.equal (span, soc) then List.rev acc
            else if PermGroup.isTrivial (PermBacktrack.intersection bdg (span, f)) then
              let val span' = PermGroup.fromGens bdg (n, PermGroup.generators span @ PermGroup.generators f) in
                pickIndep (fs, span', f :: acc)
              end
            else pickIndep (fs, span, acc)
    in
      pickIndep (rawFactors, PermGroup.trivial n, [])
    end

  fun isAlmostSimple (bdg : budget) (g : perm_group) : bool =
    let val s = socle bdg g in
      not (PermGroup.isTrivial s)
      andalso not (PermGroup.isAbelian s)
      andalso isSimple bdg s
      andalso PermGroup.isTrivial (PermBacktrack.centralizerSubgroup bdg (g, s))
    end

  fun chiefSeries (bdg : budget) (g : perm_group) : perm_group list =
    let
      val n = PermGroup.degree g
      val triv = PermGroup.trivial n
      fun ascend (cur : perm_group, acc : perm_group list) : perm_group list =
        if PermGroup.equal (cur, g) then acc
        else
          let
            val {quot, hom} = PermGroup.quotient bdg (g, cur)
            val mBar =
              case minimalNormalSubgroups bdg quot of
                m :: _ => m
              | [] => quot
            val nxt = liftSubgroup bdg (g, hom, cur, mBar)
          in
            ascend (nxt, nxt :: acc)
          end
    in
      ascend (triv, [triv])
    end

  fun compositionSeries (bdg : budget) (g : perm_group) : perm_group list =
    let
      val cs = chiefSeries bdg g
      fun refinePair (top : perm_group, bot : perm_group) : perm_group list =
        let
          val {quot, hom} = PermGroup.quotient bdg (top, bot)
        in
          if isSimple bdg quot then [top]
          else
            let
              val factors = socleFactors bdg quot
              fun buildSteps ([], _, acc) = acc
                | buildSteps ([_], _, acc) = top :: acc
                | buildSteps (f :: fs, curBar, acc) =
                    let
                      val curBar' =
                        PermGroup.fromGens bdg
                          (PermGroup.degree quot,
                           PermGroup.generators curBar @ PermGroup.generators f)
                      val lifted = liftSubgroup bdg (top, hom, bot, curBar')
                    in
                      buildSteps (fs, curBar', lifted :: acc)
                    end
            in
              buildSteps (factors, PermGroup.trivial (PermGroup.degree quot), [])
            end
        end
      fun refineAll [] = []
        | refineAll [x] = [x]
        | refineAll (a :: b :: rest) = refinePair (a, b) @ refineAll (b :: rest)
    in
      refineAll cs
    end

  (* ---- Simple group naming ---- *)

  fun factInf (n : int) : IntInf.int =
    let
      fun go (i, acc) = if i > n then acc else go (i + 1, IntInf.* (acc, IntInf.fromInt i))
    in
      go (2, oneI)
    end

  fun findAltDegree (ord : IntInf.int) : int option =
    let
      val target = IntInf.* (ord, twoI)
      fun go (n, f) =
        if f = target then SOME n
        else if IntInf.> (f, target) then NONE
        else go (n + 1, IntInf.* (f, IntInf.fromInt (n + 1)))
    in
      go (5, factInf 5)
    end

  fun findPsl2Order (ord : IntInf.int) : IntInf.int option =
    let
      (* |PSL(2, q)| = q*(q^2 - 1) / gcd(2, q - 1) for prime power q >= 4 *)
      fun go (q : int) : IntInf.int option =
        let
          val qI = IntInf.fromInt q
          val d = if q mod 2 = 0 then oneI else twoI
          val pslOrd = IntInf.quot (IntInf.* (qI, IntInf.- (IntInf.* (qI, qI), oneI)), d)
        in
          if IntInf.> (pslOrd, ord) then NONE
          else if pslOrd = ord andalso Option.isSome (Prime.isPrimePower qI) then SOME qI
          else go (q + 1)
        end
    in
      go 4
    end

  fun nameSimpleGroup (bdg : budget) (q : perm_group) : string =
    let
      val ord = PermGroup.order q
    in
      if Prime.isPrime ord then "C" ^ IntInf.toString ord
      else if ord = IntInf.fromInt 60 then "A5"
      else if ord = IntInf.fromInt 168 then "PSL(2,7)"
      else if ord = IntInf.fromInt 360 then "A6"
      else if ord = IntInf.fromInt 504 then "PSL(2,8)"
      else if ord = IntInf.fromInt 660 then "PSL(2,11)"
      else if ord = IntInf.fromInt 1092 then "PSL(2,13)"
      else if ord = IntInf.fromInt 2448 then "PSL(2,17)"
      else if ord = IntInf.fromInt 2520 then "A7"
      else if ord = IntInf.fromInt 3420 then "PSL(2,19)"
      else if ord = IntInf.fromInt 4080 then "PSL(2,16)"
      else if ord = IntInf.fromInt 5616 then "PSL(3,3)"
      else if ord = IntInf.fromInt 6048 then "PSU(3,3)"
      else if ord = IntInf.fromInt 6072 then "PSL(2,23)"
      else if ord = IntInf.fromInt 7800 then "PSL(2,25)"
      else if ord = IntInf.fromInt 7920 then "M11"
      else if ord = IntInf.fromInt 9828 then "PSL(2,27)"
      else if ord = IntInf.fromInt 12180 then "PSL(2,29)"
      else if ord = IntInf.fromInt 14880 then "PSL(2,31)"
      else if ord = IntInf.fromInt 20160 then
        (* Distinguish A8 (has element of order 15) vs PSL(3,4) (no element of order 15) *)
        let
          val has15 =
            List.exists (fn c => #order c = IntInf.fromInt 15) (conjugacyClasses bdg q)
        in
          if has15 then "A8" else "PSL(3,4)"
        end
      else if ord = IntInf.fromInt 25920 then "PSp(4,3)"
      else if ord = IntInf.fromInt 29120 then "Sz(8)"
      else if ord = IntInf.fromInt 32736 then "PSL(2,32)"
      else if ord = IntInf.fromInt 62400 then "PSU(3,4)"
      else if ord = IntInf.fromInt 95040 then "M12"
      else if ord = IntInf.fromInt 126000 then "PSU(3,5)"
      else if ord = IntInf.fromInt 175560 then "J1"
      else if ord = IntInf.fromInt 181440 then "A9"
      else if ord = IntInf.fromInt 372000 then "PSL(3,5)"
      else if ord = IntInf.fromInt 443520 then "M22"
      else if ord = IntInf.fromInt 604800 then "J2"
      else if ord = IntInf.fromInt 979200 then "PSp(4,4)"
      else if ord = IntInf.fromInt 1814400 then "A10"
      else
        case findAltDegree ord of
          SOME m => "A" ^ Int.toString m
        | NONE =>
            (case findPsl2Order ord of
               SOME qPow => "PSL(2," ^ IntInf.toString qPow ^ ")"
             | NONE => "Simple(" ^ IntInf.toString ord ^ ")")
    end

  fun chiefFactors (bdg : budget) (g : perm_group) : comp_factor list =
    let
      val cs = chiefSeries bdg g
      fun go [] = []
        | go [_] = []
        | go (a :: b :: rest) =
            let
              val {quot, ...} = PermGroup.quotient bdg (a, b)
              val qOrd = PermGroup.order quot
              val factors = socleFactors bdg quot
              val mult = List.length factors
              val nm =
                case factors of
                  [] => "1"
                | [f] => nameSimpleGroup bdg f
                | f :: _ => nameSimpleGroup bdg f ^ "^" ^ Int.toString mult
            in
              {order = qOrd, name = nm, degree = PermGroup.degree quot} :: go (b :: rest)
            end
    in
      go cs
    end

  fun compositionFactors (bdg : budget) (g : perm_group) : comp_factor list =
    let
      val cs = compositionSeries bdg g
      fun go [] = []
        | go [_] = []
        | go (a :: b :: rest) =
            let
              val {quot, ...} = PermGroup.quotient bdg (a, b)
            in
              {order = PermGroup.order quot,
               name = nameSimpleGroup bdg quot,
               degree = PermGroup.degree quot}
              :: go (b :: rest)
            end
    in
      go cs
    end

  (* ---- Cyclic-extension Subgroup Enumeration & Subgroup Lattice ---- *)

  type internal_sub = {
    subgroup : perm_group,
    normalizer : perm_group,
    order : IntInf.int,
    classLength : IntInf.int,
    isAb : bool,
    isCyc : bool,
    orbShape : int list
  }

  structure IntInfMap = OrdMapFn (struct type ord_key = IntInf.int val compare = IntInf.compare end)

  fun makeInternalSub (bdg : budget) (g : perm_group, h : perm_group) : internal_sub =
    let
      val norm = PermBacktrack.normalizer bdg (g, h)
      val len = IntInf.quot (PermGroup.order g, PermGroup.order norm)
    in
      {subgroup = h,
       normalizer = norm,
       order = PermGroup.order h,
       classLength = len,
       isAb = PermGroup.isAbelian h,
       isCyc = PermGroup.isCyclic h,
       orbShape = orbitShape h}
    end

  fun isAlreadyPresent (bdg : budget) (g : perm_group, cand : internal_sub,
                                       byOrder : internal_sub list IntInfMap.map) : bool =
    case IntInfMap.find (byOrder, #order cand) of
      NONE => false
    | SOME listAtOrd =>
        List.exists
          (fn s =>
            #isAb s = #isAb cand
            andalso #isCyc s = #isCyc cand
            andalso #orbShape s = #orbShape cand
            andalso #classLength s = #classLength cand
            andalso PermBacktrack.isConjugateSubgroup bdg (g, #subgroup cand, #subgroup s))
          listAtOrd

  (* Discover conjugacy classes of nontrivial perfect subgroups of non-solvable `g`. *)
  fun findPerfectSubgroups (bdg : budget) (g : perm_group) : perm_group list =
    if isSolvable bdg g then []
    else
      let
        val n = PermGroup.degree g
        val gOrd = PermGroup.order g
        fun perfectCore h = List.last (derivedSeries bdg h)
        fun addIfNew (h : perm_group, acc : perm_group list) : perm_group list =
          let val p = perfectCore h in
            if PermGroup.isTrivial p then acc
            else if List.exists (fn q => PermGroup.order q = PermGroup.order p
                                         andalso PermBacktrack.isConjugateSubgroup bdg (g, p, q)) acc then acc
            else p :: acc
          end
        (* 1. Perfect cores of all normal subgroups and point/block stabilizers *)
        val norms = List.map #subgroup (normalSubgroups bdg g)
        val acc1 = List.foldl addIfNew [] norms
        val acc2 =
          let
            val stabs = List.map (fn orb => PermGroup.stabilizer bdg (g, List.hd orb)) (PermGroup.orbits g)
          in
            List.foldl addIfNew acc1 stabs
          end
        (* 2. For moderate non-solvable groups, test <a, b>^(oo) with a order-2 rep and b order-3/5 *)
        val acc3 =
          if IntInf.> (gOrd, IntInf.fromInt 1000) then acc2
          else
            let
              val ccs = conjugacyClasses bdg g
              val invReps = List.map #rep (List.filter (fn c => #order c = twoI) ccs)
              val oddReps =
                List.map #rep
                  (List.filter (fn c => #order c = IntInf.fromInt 3 orelse #order c = IntInf.fromInt 5) ccs)
              val elems = PermGroup.elements bdg g
              fun conjOrbit (r : Perm.t) : Perm.t list =
                let
                  val gGens = PermGroup.generators g
                  fun bfs ([], vis) = PermMap.keys vis
                    | bfs (cur :: qs, vis) =
                        let
                          fun step ([], q2, v2) = bfs (q2, v2)
                            | step (s :: ss, q2, v2) =
                                let val nxt = Perm.conjugate (cur, s) in
                                  if PermMap.member (v2, nxt) then step (ss, q2, v2)
                                  else step (ss, nxt :: q2, PermMap.insert (v2, nxt, ()))
                                end
                        in
                          step (gGens, qs, vis)
                        end
                in
                  bfs ([r], PermMap.singleton (r, ()))
                end
              val _ = elems
              val oddElems = List.concat (List.map conjOrbit oddReps)
            in
              List.foldl
                (fn (a, ac) =>
                  let
                    val centA = PermBacktrack.centralizerElem bdg (g, a)
                    val cGens = PermGroup.generators centA
                    (* Take only one rep per C_G(a)-orbit on oddElems! *)
                    fun filterCentOrbs ([], _, reps) = reps
                      | filterCentOrbs (b :: bs, vis, reps) =
                          if PermMap.member (vis, b) then filterCentOrbs (bs, vis, reps)
                          else
                            let
                              fun mark ([], v) = v
                                | mark (cur :: qs, v) =
                                    let
                                      fun step ([], q2, v2) = mark (q2, v2)
                                        | step (s :: ss, q2, v2) =
                                            let val nxt = Perm.conjugate (cur, s) in
                                              if PermMap.member (v2, nxt) then step (ss, q2, v2)
                                              else step (ss, nxt :: q2, PermMap.insert (v2, nxt, ()))
                                            end
                                    in
                                      step (cGens, qs, v)
                                    end
                              val v' = mark ([b], PermMap.insert (vis, b, ()))
                            in
                              filterCentOrbs (bs, v', b :: reps)
                            end
                    val bReps = filterCentOrbs (oddElems, PermMap.empty, [])
                  in
                    List.foldl
                      (fn (b, ac2) =>
                        addIfNew (PermGroup.fromGens bdg (n, [a, b]), ac2))
                      ac
                      bReps
                  end)
                acc2
                invReps
            end
      in
        acc3
      end

  fun enumerateAllSubgroups (bdg : budget) (divFilterOpt : IntInf.int option) (g : perm_group)
      : internal_sub list =
    let
      val n = PermGroup.degree g
      val gOrd = PermGroup.order g
      val trivSub = makeInternalSub bdg (g, PermGroup.trivial n)
      val perfSeeds =
        List.map (fn p => makeInternalSub bdg (g, p)) (findPerfectSubgroups bdg g)
      fun allowedOrder (ord : IntInf.int) : bool =
        case divFilterOpt of
          NONE => true
        | SOME d => IntInf.rem (d, ord) = zeroI

      fun insertSub (s : internal_sub, (byOrd, cnt)) =
        if not (allowedOrder (#order s)) then (byOrd, cnt)
        else if isAlreadyPresent bdg (g, s, byOrd) then (byOrd, cnt)
        else
          let
            val cnt' = cnt + 1
            val () = GroupBudget.checkSubgroups (bdg, "PermSubgroups.subgroups", cnt')
            val prev = case IntInfMap.find (byOrd, #order s) of SOME xs => xs | NONE => []
          in
            (IntInfMap.insert (byOrd, #order s, s :: prev), cnt')
          end

      val (initMap, initCnt) =
        List.foldl insertSub (IntInfMap.empty, 0) (trivSub :: perfSeeds)

      (* Deduplicate prime-order conjugacy classes of Q up to generating the same cyclic subgroup <q> *)
      fun primeCyclicReps (qGrp : perm_group) : Perm.t list =
        let
          val ccs = conjugacyClasses bdg qGrp
          val primeCs = List.filter (fn c => Prime.isPrime (#order c)) ccs
          fun keep ([], acc) = List.rev acc
            | keep (c :: cs, acc) =
                let
                  val p = #order c
                  val r = #rep c
                  val pInt = IntInf.toInt p
                  fun isPowerConj otherRep =
                    let
                      fun check k =
                        if k >= pInt then false
                        else if PermBacktrack.isConjugate bdg (qGrp, r, Perm.pow (otherRep, IntInf.fromInt k)) then true
                        else check (k + 1)
                    in
                      check 1
                    end
                  val dup =
                    List.exists
                      (fn (opOrd, oRep) => opOrd = p andalso isPowerConj oRep)
                      acc
                in
                  if dup then keep (cs, acc)
                  else keep (cs, (p, r) :: acc)
                end
        in
          List.map #2 (keep (primeCs, []))
        end

      (* Process orders strictly in ascending order via a worklist map of unprocessed orders *)
      fun processNext (byOrd : internal_sub list IntInfMap.map, cnt : int,
                       lastOrder : IntInf.int) : internal_sub list IntInfMap.map =
        let
          (* Find smallest order in byOrd strictly greater than lastOrder *)
          val nextOpt =
            IntInfMap.foldli
              (fn (ord, subs, best) =>
                if IntInf.> (ord, lastOrder) then
                  case best of
                    NONE => SOME (ord, subs)
                  | SOME (bOrd, _) => if IntInf.< (ord, bOrd) then SOME (ord, subs) else best
                else best)
              NONE
              byOrd
        in
          case nextOpt of
            NONE => byOrd
          | SOME (curOrd, subsAtOrd) =>
              if curOrd = gOrd then byOrd
              else
                let
                  fun extendOne (m : internal_sub, (bMap, curCnt)) =
                    let
                      val normM = #normalizer m
                      val subM = #subgroup m
                      val mOrd = #order m
                    in
                      if PermGroup.order normM = mOrd then (bMap, curCnt)
                      else
                        let
                          val {quot = qGrp, hom = qHom} = PermGroup.quotient bdg (normM, subM)
                          val pReps = primeCyclicReps qGrp
                        in
                          List.foldl
                            (fn (qRep, (bm, ct)) =>
                              let val nextOrd = IntInf.* (mOrd, Perm.order qRep) in
                                if not (allowedOrder nextOrd) then (bm, ct)
                                else
                                  case MathMap.preimageHom (qHom, qRep) of
                                    NONE => (bm, ct)
                                  | SOME xLift =>
                                      let
                                        val hNew =
                                          PermGroup.fromGens bdg (n, xLift :: PermGroup.generators subM)
                                        val sNew = makeInternalSub bdg (g, hNew)
                                      in
                                        insertSub (sNew, (bm, ct))
                                      end
                              end)
                            (bMap, curCnt)
                            pReps
                        end
                    end
                  val (byOrd', cnt') = List.foldl extendOne (byOrd, cnt) subsAtOrd
                in
                  processNext (byOrd', cnt', curOrd)
                end
        end

      val finalMap = processNext (initMap, initCnt, zeroI)
    in
      IntInfMap.foldri (fn (_, subs, acc) => subs @ acc) [] finalMap
    end

  fun subgroups (bdg : budget) (filt : subgroup_filter) (g : perm_group) : subgroup_class list =
    let
      val gOrd = PermGroup.order g
      val divOpt =
        case (#orderEqual filt, #orderDividing filt) of
          (SOME eqO, SOME divO) =>
            if IntInf.rem (divO, eqO) = zeroI then SOME eqO else SOME zeroI
        | (SOME eqO, NONE) => SOME eqO
        | (NONE, SOME divO) => SOME divO
        | (NONE, NONE) => NONE
    in
      case divOpt of
        SOME d =>
          if IntInf.<= (d, zeroI) then []
          else
            let
              val all = enumerateAllSubgroups bdg (SOME d) g
              fun passes (s : internal_sub) =
                (case #orderEqual filt of NONE => true | SOME eqO => #order s = eqO)
                andalso (case #orderDividing filt of NONE => true | SOME dO => IntInf.rem (dO, #order s) = zeroI)
                andalso (case #orderMultipleOf filt of NONE => true | SOME mO => IntInf.rem (#order s, mO) = zeroI)
                andalso (case #indexLimit filt of NONE => true | SOME lim => IntInf.<= (IntInf.quot (gOrd, #order s), lim))
            in
              List.map (fn s => {subgroup = #subgroup s, order = #order s, length = #classLength s})
                (List.filter passes all)
            end
      | NONE =>
          let
            val all = enumerateAllSubgroups bdg NONE g
            fun passes (s : internal_sub) =
              (case #orderMultipleOf filt of NONE => true | SOME mO => IntInf.rem (#order s, mO) = zeroI)
              andalso (case #indexLimit filt of NONE => true | SOME lim => IntInf.<= (IntInf.quot (gOrd, #order s), lim))
          in
            List.map (fn s => {subgroup = #subgroup s, order = #order s, length = #classLength s})
              (List.filter passes all)
          end
    end

  fun subgroupLattice (bdg : budget) (g : perm_group) : lattice_node vector =
    let
      val subsList = enumerateAllSubgroups bdg NONE g
      val subsVec = Vector.fromList subsList
      val m = Vector.length subsVec
      val gGens = PermGroup.generators g
      val gOrd = PermGroup.order g
      (* Precompute the exact conjugacy orbit of each subgroup class (reused across all j > i!) *)
      fun conjOrbitOfSub (s : internal_sub) : perm_group list =
        if #order s = oneI orelse #order s = gOrd orelse #classLength s = oneI then
          [#subgroup s]
        else
          let
            val targetLen = IntInf.toInt (#classLength s)
            fun bfs ([], found, _) = found
              | bfs (cur :: qs, found, cnt) =
                  if cnt >= targetLen then found
                  else
                    let
                      fun step ([], q2, f2, c2) = bfs (q2, f2, c2)
                        | step (gen :: gs, q2, f2, c2) =
                            if c2 >= targetLen then found
                            else
                              let val nxt = PermGroup.conjugateSubgroup bdg (cur, gen) in
                                if List.exists (fn h => PermGroup.equal (h, nxt)) f2 then
                                  step (gs, q2, f2, c2)
                                else
                                  step (gs, nxt :: q2, nxt :: f2, c2 + 1)
                              end
                    in
                      step (gGens, qs, found, cnt)
                    end
          in
            bfs ([#subgroup s], [#subgroup s], 1)
          end
      val conjOrbits = Vector.tabulate (m, fn i => conjOrbitOfSub (Vector.sub (subsVec, i)))
      (* Inclusion matrix le[i][j] = true iff i < j and H_i is conjugate in G to a subgroup of H_j *)
      val le = Array.tabulate (m, fn _ => Array.array (m, false))
      fun checkInclusion (i : int, j : int) : bool =
        let
          val si = Vector.sub (subsVec, i)
          val sj = Vector.sub (subsVec, j)
        in
          if IntInf.>= (#order si, #order sj) orelse IntInf.rem (#order sj, #order si) <> zeroI then
            false
          else if #order si = oneI orelse #order sj = gOrd then
            true
          else
            let val hj = #subgroup sj in
              List.exists (fn hConj => PermGroup.isSubgroup (hConj, hj)) (Vector.sub (conjOrbits, i))
            end
        end
      fun fillLe i =
        if i >= m then ()
        else
          let
            val row = Array.sub (le, i)
            fun fillJ j =
              if j >= m then ()
              else
                (Array.update (row, j, checkInclusion (i, j));
                 fillJ (j + 1))
          in
            fillJ (i + 1);
            fillLe (i + 1)
          end
      val () = fillLe 0
      (* Transitive reduction for Hasse diagram *)
      fun isDirectEdge (i : int, j : int) : bool =
        Array.sub (Array.sub (le, i), j) andalso
        let
          fun hasMid k =
            if k >= j then false
            else if Array.sub (Array.sub (le, i), k) andalso Array.sub (Array.sub (le, k), j) then true
            else hasMid (k + 1)
        in
          not (hasMid (i + 1))
        end
      val parentsArr : int list array = Array.array (m, [])
      val childrenArr : int list array = Array.array (m, [])
      fun buildEdges i =
        if i >= m then ()
        else
          let
            fun scanJ j =
              if j >= m then ()
              else
                (if isDirectEdge (i, j) then
                   (Array.update (parentsArr, i, j :: Array.sub (parentsArr, i));
                    Array.update (childrenArr, j, i :: Array.sub (childrenArr, j)))
                 else ();
                 scanJ (j + 1))
          in
            scanJ (i + 1);
            buildEdges (i + 1)
          end
      val () = buildEdges 0
    in
      Vector.tabulate (m, fn i =>
        let val s = Vector.sub (subsVec, i) in
          {id = i,
           subgroup = #subgroup s,
           order = #order s,
           classLength = #classLength s,
           parents = ListSort.sort Int.compare (Array.sub (parentsArr, i)),
           children = ListSort.sort Int.compare (Array.sub (childrenArr, i))}
        end)
    end

  fun maximalSubgroups (bdg : budget) (g : perm_group) : subgroup_class list =
    let
      val ord = PermGroup.order g
      val n = PermGroup.degree g
    in
      if ord = oneI then []
      else if Prime.isPrime ord then
        [{subgroup = PermGroup.trivial n, order = oneI, length = oneI}]
      else
        let
          val lattice = subgroupLattice bdg g
          val m = Vector.length lattice
          val top = Vector.sub (lattice, m - 1)
        in
          List.map
            (fn cid =>
              let val nd = Vector.sub (lattice, cid) in
                {subgroup = #subgroup nd, order = #order nd, length = #classLength nd}
              end)
            (#children top)
        end
    end

  fun frattiniSubgroup (bdg : budget) (g : perm_group) : perm_group =
    if PermGroup.isTrivial g then g
    else
      case Prime.isPrimePower (PermGroup.order g) of
        SOME (p, _) =>
          (* Burnside Basis Theorem for p-groups: Phi(G) = G' * G^p *)
          let
            val n = PermGroup.degree g
            val d = derivedSubgroup bdg g
            val pPows = List.map (fn x => Perm.pow (x, p)) (PermGroup.generators g)
            val base = PermGroup.fromGens bdg (n, PermGroup.generators d @ pPows)
          in
            PermGroup.normalClosure bdg (g, base)
          end
      | NONE =>
          let
            val maxs = maximalSubgroups bdg g
            fun intersectAll (cur, []) = cur
              | intersectAll (cur, {subgroup = m, ...} :: rest) =
                  if PermGroup.isTrivial cur then cur
                  else intersectAll (PermBacktrack.intersection bdg (cur, core bdg (g, m)), rest)
          in
            intersectAll (g, maxs)
          end

  (* ---- Exact Group Isomorphism (`isIsomorphic`) ---- *)

  fun isIsomorphic (bdg : budget) (g1 : perm_group, g2 : perm_group)
      : (Perm.t, Perm.t) MathMap.iso option =
    let
      val o1 = PermGroup.order g1
      val o2 = PermGroup.order g2
    in
      if o1 <> o2 then NONE
      else if PermGroup.isAbelian g1 <> PermGroup.isAbelian g2 then NONE
      else if PermGroup.isCyclic g1 <> PermGroup.isCyclic g2 then NONE
      else if o1 = oneI then
        let
          val id1 = Perm.identity (PermGroup.degree g1)
          val id2 = Perm.identity (PermGroup.degree g2)
          val fwd =
            MathMap.makeHom {
              kind = MathMap.GroupHom,
              map = MathMap.partialMap {
                domainName = "PermGroup",
                codomainName = "PermGroup",
                applyOpt = fn x => if x = id1 then SOME id2 else NONE,
                preimageOpt = SOME (fn y => if y = id2 then SOME id1 else NONE)
              },
              isInjectiveOpt = SOME true,
              isSurjectiveOpt = SOME true,
              kernelGensOpt = SOME [],
              imageGensOpt = SOME []
            }
          val bwd =
            MathMap.makeHom {
              kind = MathMap.GroupHom,
              map = MathMap.partialMap {
                domainName = "PermGroup",
                codomainName = "PermGroup",
                applyOpt = fn y => if y = id2 then SOME id1 else NONE,
                preimageOpt = SOME (fn x => if x = id1 then SOME id2 else NONE)
              },
              isInjectiveOpt = SOME true,
              isSurjectiveOpt = SOME true,
              kernelGensOpt = SOME [],
              imageGensOpt = SOME []
            }
        in
          SOME (MathMap.makeIso (fwd, bwd))
        end
      else if PermGroup.isAbelian g1 then
        (* Exact abelian isomorphism via canonical Smith invariants *)
        let
          val {quot = a1, hom = h1} = abelianQuotient bdg g1
          val {quot = a2, hom = h2} = abelianQuotient bdg g2
        in
          case GroupOps.abelianIsIsomorphic (a1, a2) of
            NONE => NONE
          | SOME abIso =>
              let
                fun invHom h =
                  let
                    val m = #map h
                    val pre = case #preimageOpt m of SOME f => f | NONE => fn _ => NONE
                  in
                    MathMap.makeHom {
                      kind = MathMap.GroupHom,
                      map = MathMap.partialMap {
                        domainName = #codomainName m,
                        codomainName = #domainName m,
                        applyOpt = pre,
                        preimageOpt = SOME (#applyOpt m)
                      },
                      isInjectiveOpt = SOME true,
                      isSurjectiveOpt = SOME true,
                      kernelGensOpt = SOME [],
                      imageGensOpt = NONE
                    }
                  end
                val fwd = MathMap.composeHom (MathMap.composeHom (h1, #forward abIso), invHom h2)
                val bwd = MathMap.composeHom (MathMap.composeHom (h2, #backward abIso), invHom h1)
              in
                SOME (MathMap.makeIso (fwd, bwd))
              end
        end
      else
        (* Non-abelian isomorphism search: filter by structural invariants, then backtrack on minimal gens *)
        let
          val ds1 = List.map PermGroup.order (derivedSeries bdg g1)
          val ds2 = List.map PermGroup.order (derivedSeries bdg g2)
        in
          if ds1 <> ds2 then NONE
          else
            let
              val lcs1 = List.map PermGroup.order (lowerCentralSeries bdg g1)
              val lcs2 = List.map PermGroup.order (lowerCentralSeries bdg g2)
            in
              if lcs1 <> lcs2 then NONE
              else
                let
                  val ccs1 = conjugacyClasses bdg g1
                  val ccs2 = conjugacyClasses bdg g2
                  fun classSig cs =
                    ListSort.sort
                      (fn ((oa, la), (ob, lb)) =>
                        case IntInf.compare (oa, ob) of
                          EQUAL => IntInf.compare (la, lb)
                        | c => c)
                      (List.map (fn c => (#order c, #length c)) cs)
                in
                  if classSig ccs1 <> classSig ccs2 then NONE
                  else
                    let
                      val n1 = PermGroup.degree g1
                      val n2 = PermGroup.degree g2
                      (* Choose irredundant generators of g1 from smallest conjugacy classes *)
                      val nonId1 =
                        ListSort.sort
                          (fn (a, b) =>
                            case IntInf.compare (#length a, #length b) of
                              EQUAL => IntInf.compare (#order a, #order b)
                            | c => c)
                          (List.filter (fn c => #order c <> oneI) ccs1)
                      fun pickGens ([], _, acc) = List.rev acc
                        | pickGens (c :: cs, cur, acc) =
                            if PermGroup.order cur = o1 then List.rev acc
                            else if PermGroup.member (cur, #rep c) then pickGens (cs, cur, acc)
                            else
                              let val cur' = PermGroup.fromGens bdg (n1, #rep c :: PermGroup.generators cur) in
                                pickGens (cs, cur', (c, PermGroup.order cur') :: acc)
                              end
                      val chosen1 = pickGens (nonId1, PermGroup.trivial n1, [])
                      (* If nonId1 reps didn't generate g1 (rare), extend from original generators *)
                      val chosenFull =
                        let
                          val baseSub = PermGroup.fromGens bdg (n1, List.map (fn (c, _) => #rep c) chosen1)
                        in
                          if PermGroup.order baseSub = o1 then chosen1
                          else
                            let
                              val cMap1 = classMap bdg (g1, ccs1)
                              val ccs1Vec = Vector.fromList ccs1
                              fun ext ([], _, acc) = acc
                                | ext (x :: xs, cur, acc) =
                                    if PermGroup.order cur = o1 then acc
                                    else if PermGroup.member (cur, x) then ext (xs, cur, acc)
                                    else
                                      let
                                        val ci = Vector.sub (ccs1Vec, cMap1 x)
                                        val cItem : conj_class = {
                                          rep = x,
                                          order = #order ci,
                                          length = #length ci,
                                          centralizer = #centralizer ci
                                        }
                                        val cur' = PermGroup.fromGens bdg (n1, x :: PermGroup.generators cur)
                                      in
                                        ext (xs, cur', acc @ [(cItem, PermGroup.order cur')])
                                      end
                            in
                              ext (PermGroup.generators g1, baseSub, chosen1)
                            end
                        end
                      val xsVec = Vector.fromList (List.map (fn (c, _) => #rep c) chosenFull)
                      val targetSubOrds = Vector.fromList (List.map #2 chosenFull)
                      val kGens = Vector.length xsVec
                      val g2Gens = PermGroup.generators g2
                      fun expandClass (rep : Perm.t) : Perm.t list =
                        let
                          fun bfs ([], vis) = PermMap.keys vis
                            | bfs (cur :: qs, vis) =
                                let
                                  fun step ([], q2, v2) = bfs (q2, v2)
                                    | step (s :: ss, q2, v2) =
                                        let val nxt = Perm.conjugate (cur, s) in
                                          if PermMap.member (v2, nxt) then step (ss, q2, v2)
                                          else step (ss, nxt :: q2, PermMap.insert (v2, nxt, ()))
                                        end
                                in
                                  step (g2Gens, qs, vis)
                                end
                        in
                          bfs ([rep], PermMap.singleton (rep, ()))
                        end
                      fun matchingClasses (c : conj_class) : conj_class list =
                        List.filter (fn c2 => #order c2 = #order c andalso #length c2 = #length c) ccs2
                      val candLists =
                        Vector.tabulate (kGens, fn i =>
                          let val (ci, _) = List.nth (chosenFull, i) in
                            if i = 0 then
                              (* Mod out Inn(g2): only test one rep per matching class for first generator *)
                              List.map #rep (matchingClasses ci)
                            else
                              List.concat (List.map (fn c2 => expandClass (#rep c2)) (matchingClasses ci))
                          end)
                      val g1Min = PermGroup.fromGens bdg (n1, Vector.foldr op:: [] xsVec)
                      val g1Ctx = PermGroup.groupCtx g1
                      val g2Ctx = PermGroup.groupCtx g2
                      fun tryBuildIso (ysList : Perm.t list) : (Perm.t, Perm.t) MathMap.iso option =
                        let
                          val fwd = PermGroup.homFromImages bdg (g1Min, g2Ctx, ysList)
                          val g2Min = PermGroup.fromGens bdg (n2, ysList)
                          val bwd = PermGroup.homFromImages bdg (g2Min, g1Ctx, Vector.foldr op:: [] xsVec)
                        in
                          SOME (MathMap.makeIso (fwd, bwd))
                        end
                        handle MathError.Error _ => NONE

                      fun dfs (i : int, ysRev : Perm.t list, curSub : perm_group, nodes : int)
                          : (Perm.t, Perm.t) MathMap.iso option * int =
                        let
                          val nodes' = nodes + 1
                          val () = GroupBudget.checkBacktrackNodes (bdg, "PermSubgroups.isIsomorphic", nodes')
                        in
                          if i >= kGens then
                            (tryBuildIso (List.rev ysRev), nodes')
                          else
                            let
                              val xi = Vector.sub (xsVec, i)
                              val targetOrd = Vector.sub (targetSubOrds, i)
                              val prevPairs =
                                let
                                  val ys = List.rev ysRev
                                  fun zip (j, []) = []
                                    | zip (j, y :: rest) = (Vector.sub (xsVec, j), y) :: zip (j + 1, rest)
                                in
                                  zip (0, ys)
                                end
                              fun compat (yi : Perm.t) : bool =
                                List.all
                                  (fn (xa, ya) =>
                                    Perm.order (Perm.compose (xa, xi)) = Perm.order (Perm.compose (ya, yi))
                                    andalso Perm.order (Perm.commutator (xa, xi)) = Perm.order (Perm.commutator (ya, yi)))
                                  prevPairs
                              fun tryCands ([], nds) = (NONE, nds)
                                | tryCands (yi :: rest, nds) =
                                    if PermGroup.member (curSub, yi) orelse not (compat yi) then
                                      tryCands (rest, nds)
                                    else
                                      let
                                        val sub' = PermGroup.fromGens bdg (n2, yi :: PermGroup.generators curSub)
                                      in
                                        if PermGroup.order sub' <> targetOrd then
                                          tryCands (rest, nds)
                                        else
                                          let val (res, nds') = dfs (i + 1, yi :: ysRev, sub', nds) in
                                            case res of
                                              SOME iso => (SOME iso, nds')
                                            | NONE => tryCands (rest, nds')
                                          end
                                      end
                            in
                              tryCands (Vector.sub (candLists, i), nodes')
                            end
                        end
                    in
                      #1 (dfs (0, [], PermGroup.trivial n2, 0))
                    end
                end
            end
        end
    end
end
