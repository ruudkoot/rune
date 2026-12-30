(* libraries: test/unit test/property collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/group *)
(* QuickCheck property laws for `lib/math/group` across all core Pillar 1 engines:
   1. PermGroup & Bsgs: BSGS sifting decomposition, orbit-stabilizer theorem,
      random membership, and right-action commutator/conjugate laws.
   2. PcGroup: collector group axioms, canonical exponent round-trip, subgroup
      Lagrange divisibility, and soluble perm-to-PC isomorphism laws.
   3. GpcGroup: infinite polycyclic collector laws, power law, exponent round-trip,
      and mixed torsion-tail nilpotent centralizer commutation.
   4. MatGroupFF: composition-tree constructive membership (`elementToSlp`)
      round-trip, random element membership, and order divisibility over F_q.
   5. FreeGroup: free reduction idempotence, group laws, conjugacy witness
      verification, and Stallings subgroup membership & pullback intersection.
   6. BraidGroup: Artin/BKL Garside normal-form round-trip, braid relations,
      `inducedPerm` homomorphism, and Burau / Lawrence-Krammer homomorphisms.
   7. RwsMonoid & RwsGroup: confluent normal-form idempotence, congruence
      compatibility, defining-relation collapse, and inverse cancellation.
   8. FpSemigroup: transformation associativity, idempotent law, Green's
      L/R/H/D partition invariants, and Schutzenberger group order equality.

   Pure SML '97; zero mutable refs, strictly ASCII, 16 MiB fixed-heap safe. *)
structure GroupPropsTests =
struct
  structure RC = RingCtx
  structure FF = FiniteField
  structure MC = MatCtx

  val bdg : GroupBudget.t = GroupBudget.strict16MiB
  fun z (n : int) : IntInf.int = IntInf.fromInt n
  val zeroI : IntInf.int = z 0
  val oneI : IntInf.int = z 1

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 48,
        maxDiscards = cases * 5,
        maxShrinks = 100,
        exhaustiveBelow = 0,
        smallScope = 24
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun matEq (rCtx : 'a RC.ring_ctx) (a : 'a MC.mat, b : 'a MC.mat) : bool =
    Vector.length a = Vector.length b
    andalso
    let
      val rows = Vector.length a
      fun goR i =
        if i >= rows then true
        else
          let
            val ra = Vector.sub (a, i)
            val rb = Vector.sub (b, i)
            val cols = Vector.length ra
            fun goC j =
              j >= cols
              orelse (#equal rCtx (Vector.sub (ra, j), Vector.sub (rb, j)) andalso goC (j + 1))
          in
            cols = Vector.length rb andalso goC 0 andalso goR (i + 1)
          end
    in
      goR 0
    end

  (* ---- 1. PermGroup & Bsgs Laws ---- *)
  fun lawPermGroupAndBsgs () =
    let
      val s5 = PermGroup.sym 5
      val a5 = PermGroup.alt 5
      val d6 = PermGroup.dihedral 6
      val gs = Vector.fromList [s5, a5, d6]
      val gen = Gen.triple (Gen.intRange (0, 2), Gen.intRange (1, 10000), Gen.intRange (1, 10000))
      fun show (gi, s1, s2) =
        "g=" ^ Int.toString gi ^ ",seeds=(" ^ Int.toString s1 ^ "," ^ Int.toString s2 ^ ")"
    in
      runProp ("group-perm-bsgs-laws", 35,
        Prop.forAllGen (gen, show) (fn (gi, s1, s2) =>
          let
            val g = Vector.sub (gs, gi)
            val deg = PermGroup.degree g
            val chain = PermGroup.bsgs g
            val ctx = PermGroup.groupCtx g
            val (x, rng1) = PermGroup.random (g, Random.fromSeed (Word64.fromInt s1))
            val (y, rng2) = PermGroup.random (g, rng1)
            val (w, _) = PermGroup.random (g, Random.fromSeed (Word64.fromInt s2))
            val memOk = PermGroup.member (g, x) andalso PermGroup.member (g, y)
                        andalso PermGroup.member (g, Perm.compose (x, y))
            val {remainder, word} = Bsgs.sift (chain, x)
            val recon = List.foldl (fn (u, acc) => Perm.compose (acc, u)) (Perm.identity deg) word
            val siftOk = Perm.isIdentity remainder andalso recon = x
            val pt = (s1 mod deg) + 1
            val orb = PermGroup.orbit (g, pt)
            val stab = PermGroup.stabilizer bdg (g, pt)
            val orbStabOk =
              IntInf.* (IntInf.fromInt (List.length orb), PermGroup.order stab) = PermGroup.order g
            val conj = GroupOps.conjugate ctx (x, y)
            val comm = GroupOps.commutator ctx (x, y)
            val conjOk =
              conj = Perm.compose (Perm.compose (Perm.inv y, x), y)
              andalso Perm.order conj = Perm.order x
              andalso comm = Perm.compose (Perm.compose (Perm.inv x, Perm.inv y), Perm.compose (x, y))
            val assocOk = Perm.compose (Perm.compose (x, y), w) = Perm.compose (x, Perm.compose (y, w))
          in
            Prop.holds (memOk andalso siftOk andalso orbStabOk andalso conjOk andalso assocOk)
          end))
    end

  (* ---- 2. PcGroup Laws ---- *)
  fun lawPcGroup () =
    let
      val s4Perm = PermGroup.sym 4
      val {group = s4Pc, iso = s4Iso} = PcGroup.fromPermGroup bdg s4Perm
      val d8Pc = PcGroup.dihedral 4
      val q8Pc = PcGroup.extraspecial (z 2, 1, ~1)
      val pcs = Vector.fromList [s4Pc, d8Pc, q8Pc]
      val gen = Gen.triple (Gen.intRange (0, 2), Gen.intRange (1, 10000), Gen.intRange (~6, 6))
      fun show (gi, sd, k) =
        "pc=" ^ Int.toString gi ^ ",seed=" ^ Int.toString sd ^ ",k=" ^ Int.toString k
    in
      runProp ("group-pc-collector-laws", 35,
        Prop.forAllGen (gen, show) (fn (gi, sd, k) =>
          let
            val g = Vector.sub (pcs, gi)
            val (a, r1) = PcGroup.random (g, Random.fromSeed (Word64.fromInt sd))
            val (b, r2) = PcGroup.random (g, r1)
            val (c, _) = PcGroup.random (g, r2)
            val idG = PcGroup.identity g
            val assocOk =
              PcGroup.mul (g, PcGroup.mul (g, a, b), c) =
              PcGroup.mul (g, a, PcGroup.mul (g, b, c))
            val invOk =
              PcGroup.mul (g, a, PcGroup.inv (g, a)) = idG
              andalso PcGroup.mul (g, PcGroup.inv (g, a), a) = idG
            val expRoundTrip = PcGroup.fromExponents (g, PcGroup.exponents a) = a
            val powLaw =
              PcGroup.mul (g, PcGroup.pow (g, a, z k), PcGroup.pow (g, a, z (1 - k))) = a
            val ordA = PcGroup.elemOrder (g, a)
            val lagrangeA =
              IntInf.rem (PcGroup.order g, ordA) = zeroI
              andalso PcGroup.pow (g, a, ordA) = idG
            val sub = PcGroup.subgroup (g, [a, b])
            val subOk =
              PcGroup.member (sub, a) andalso PcGroup.member (sub, b)
              andalso IntInf.* (PcGroup.order sub, PcGroup.index (g, sub)) = PcGroup.order g
            val isoOk =
              if gi <> 0 then true
              else
                let
                  val p = MathMap.applyHom (#backward s4Iso, a)
                  val q = MathMap.applyHom (#backward s4Iso, b)
                in
                  MathMap.applyHom (#forward s4Iso, Perm.compose (p, q)) = PcGroup.mul (s4Pc, a, b)
                end
          in
            Prop.holds (assocOk andalso invOk andalso expRoundTrip andalso powLaw
                        andalso lagrangeA andalso subOk andalso isoOk)
          end))
    end

  (* ---- 3. GpcGroup Laws (Heisenberg, D_inf, and Mixed Torsion-Tail Nilpotent) ---- *)
  fun lawGpcGroup () =
    let
      val h3 = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [NONE, NONE, NONE],
        powers = [],
        conjugates = [(1, 0, [(1, z 1), (2, z 1)])],
        invConjugates = []
      }
      val mtt = GpcGroup.fromPresentation bdg {
        relOrders = Vector.fromList [SOME (z 2), SOME (z 2), NONE, NONE, NONE],
        powers = [(0, [(1, z 1)]), (1, [(2, z 1)])],
        conjugates = [
          (3, 0, [(3, z 1), (4, z 1)]),
          (3, 1, [(3, z 1), (4, z 2)]),
          (3, 2, [(3, z 1), (4, z 4)])
        ],
        invConjugates = []
      }
      val mttG3 = List.nth (GpcGroup.generators mtt, 3)
      val mttCentG3 = GpcGroup.centralizerElem bdg (mtt, mttG3)
      val mttCentGens = GpcGroup.generators mttCentG3
      val genE = Gen.intRange (~3, 3)
      val gen = Gen.pair (Gen.triple (genE, genE, genE), Gen.triple (genE, genE, genE))
      fun show ((a0, a1, a2), (b0, b1, b2)) =
        "(" ^ Int.toString a0 ^ "," ^ Int.toString a1 ^ "," ^ Int.toString a2 ^ ");(" ^
        Int.toString b0 ^ "," ^ Int.toString b1 ^ "," ^ Int.toString b2 ^ ")"
    in
      runProp ("group-gpc-polycyclic-laws", 30,
        Prop.forAllGen (gen, show) (fn ((a0, a1, a2), (b0, b1, b2)) =>
          let
            val u = GpcGroup.fromExponents (h3, Vector.fromList [z a0, z a1, z a2])
            val v = GpcGroup.fromExponents (h3, Vector.fromList [z b0, z b1, z b2])
            val w = GpcGroup.fromExponents (h3, Vector.fromList [z (a0 - b0), z (a1 + b1), z a2])
            val idH = GpcGroup.identity h3
            val assocOk =
              GpcGroup.mul bdg (h3, GpcGroup.mul bdg (h3, u, v), w) =
              GpcGroup.mul bdg (h3, u, GpcGroup.mul bdg (h3, v, w))
            val invOk =
              GpcGroup.mul bdg (h3, u, GpcGroup.inv bdg (h3, u)) = idH
              andalso GpcGroup.mul bdg (h3, GpcGroup.inv bdg (h3, u), u) = idH
            val powOk =
              GpcGroup.mul bdg (h3, GpcGroup.pow bdg (h3, u, z 2), GpcGroup.pow bdg (h3, u, z ~2)) = idH
            val expOk = GpcGroup.fromExponents (h3, GpcGroup.exponents u) = u
            val mU = GpcGroup.fromExponents (mtt, Vector.fromList [z (Int.abs a0 mod 2), z (Int.abs a1 mod 2), z a2, z b0, z b1])
            val mV = GpcGroup.fromExponents (mtt, Vector.fromList [z (Int.abs b0 mod 2), z (Int.abs b1 mod 2), z b2, z a0, z a1])
            val mInvOk = GpcGroup.mul bdg (mtt, mU, GpcGroup.inv bdg (mtt, mU)) = GpcGroup.identity mtt
            val mMulInvOk =
              GpcGroup.inv bdg (mtt, GpcGroup.mul bdg (mtt, mU, mV)) =
              GpcGroup.mul bdg (mtt, GpcGroup.inv bdg (mtt, mV), GpcGroup.inv bdg (mtt, mU))
            val centOk =
              List.all (fn c => GpcGroup.commutator bdg (mtt, mttG3, c) = GpcGroup.identity mtt) mttCentGens
          in
            Prop.holds (assocOk andalso invOk andalso powOk andalso expOk
                        andalso mInvOk andalso mMulInvOk andalso centOk)
          end))
    end

  (* ---- 4. MatGroupFF Composition-Tree & SLP Round-Trip Laws ---- *)
  fun lawMatGroupFF () =
    let
      val ff2 = FF.finiteFieldCtx (FF.init (z 2, 1))
      val ff3 = FF.finiteFieldCtx (FF.init (z 3, 1))
      val gl32 = MatGroupFF.fromGensDet bdg ff2 (3, MatGroup.generators (MatGroup.gl (ff2, 3)))
      val sl23 = MatGroupFF.fromGensDet bdg ff3 (2, MatGroup.generators (MatGroup.sl (ff3, 2)))
      val gen = Gen.pair (Gen.intRange (0, 1), Gen.intRange (1, 10000))
      fun show (gi, sd) = "matff=" ^ Int.toString gi ^ ",seed=" ^ Int.toString sd
    in
      runProp ("group-matff-comptree-slp", 25,
        Prop.forAllGen (gen, show) (fn (gi, sd) =>
          if gi = 0 then
            let
              val rCtx = #ring (#field ff2)
              val gCtx = MatGroupFF.groupCtx gl32
              val genVec = Vector.fromList (MatGroupFF.generators gl32)
              val (m1, r1) = MatGroupFF.random (gl32, Random.fromSeed (Word64.fromInt sd))
              val (m2, _) = MatGroupFF.random (gl32, r1)
              val prod = MC.mul rCtx (m1, m2)
              val ordM = MatGroupFF.elemOrder (gl32, m1)
              val slpOk =
                case MatGroupFF.elementToSlp (gl32, prod) of
                  NONE => false
                | SOME s => matEq rCtx (SlpGroup.evaluate gCtx (s, genVec), prod)
            in
              Prop.holds (MatGroupFF.member (gl32, prod)
                          andalso IntInf.rem (MatGroupFF.order gl32, ordM) = zeroI
                          andalso slpOk)
            end
          else
            let
              val rCtx = #ring (#field ff3)
              val gCtx = MatGroupFF.groupCtx sl23
              val genVec = Vector.fromList (MatGroupFF.generators sl23)
              val (m1, r1) = MatGroupFF.random (sl23, Random.fromSeed (Word64.fromInt sd))
              val (m2, _) = MatGroupFF.random (sl23, r1)
              val prod = MC.mul rCtx (m1, m2)
              val ordM = MatGroupFF.elemOrder (sl23, m1)
              val slpOk =
                case MatGroupFF.elementToSlp (sl23, prod) of
                  NONE => false
                | SOME s => matEq rCtx (SlpGroup.evaluate gCtx (s, genVec), prod)
            in
              Prop.holds (MatGroupFF.member (sl23, prod)
                          andalso IntInf.rem (MatGroupFF.order sl23, ordM) = zeroI
                          andalso slpOk)
            end))
    end

  (* ---- 5. FreeGroup & Stallings Folding Laws ---- *)
  fun lawFreeGroup () =
    let
      val f2 = FreeGroup.make 2
      val x = FreeGroup.generator (f2, 1)
      val y = FreeGroup.generator (f2, 2)
      val h1 = FreeGroup.subgroupFromGens bdg (f2, [FreeGroup.mul (x, x), y, FreeGroup.mul (x, FreeGroup.mul (y, FreeGroup.inv x))])
      val h2 = FreeGroup.subgroupFromGens bdg (f2, [x, FreeGroup.mul (y, y), FreeGroup.mul (y, FreeGroup.mul (x, FreeGroup.inv y))])
      val h12 = FreeGroup.subgroupIntersect bdg (h1, h2)
      val genLit = Gen.map (fn k => if k >= 0 then k + 1 else k) (Gen.intRange (~2, 1))
      val genWord = Gen.listOf (Gen.intRange (0, 8)) genLit
      val gen = Gen.triple (genWord, genWord, genWord)
      fun show (u, v, c) =
        "lens=(" ^ Int.toString (List.length u) ^ "," ^ Int.toString (List.length v) ^ "," ^ Int.toString (List.length c) ^ ")"
    in
      runProp ("group-free-stallings-laws", 40,
        Prop.forAllGen (gen, show) (fn (rawU, rawV, rawC) =>
          let
            val u = FreeGroup.fromRaw (f2, Vector.fromList rawU)
            val v = FreeGroup.fromRaw (f2, Vector.fromList rawV)
            val c = FreeGroup.fromRaw (f2, Vector.fromList rawC)
            val idF = FreeGroup.identity f2
            val redIdem = FreeGroup.fromRaw (f2, FreeGroup.toRaw u) = u
            val assocOk = FreeGroup.mul (FreeGroup.mul (u, v), c) = FreeGroup.mul (u, FreeGroup.mul (v, c))
            val invOk =
              FreeGroup.mul (u, FreeGroup.inv u) = idF
              andalso FreeGroup.inv (FreeGroup.mul (u, v)) = FreeGroup.mul (FreeGroup.inv v, FreeGroup.inv u)
            val conjU = FreeGroup.conjugate (u, c)
            val conjOk =
              case FreeGroup.isConjugate (u, conjU) of
                NONE => false
              | SOME w => FreeGroup.conjugate (u, w) = conjU
            val expOk =
              FreeGroup.exponentSum (FreeGroup.mul (u, v), 1) =
              IntInf.+ (FreeGroup.exponentSum (u, 1), FreeGroup.exponentSum (v, 1))
            val interOk =
              FreeGroup.subgroupMember (h12, u) =
              (FreeGroup.subgroupMember (h1, u) andalso FreeGroup.subgroupMember (h2, u))
          in
            Prop.holds (redIdem andalso assocOk andalso invOk andalso conjOk andalso expOk andalso interOk)
          end))
    end

  (* ---- 6. BraidGroup Garside Normal Form & Representations ---- *)
  fun lawBraidGroup () =
    let
      val b4 = BraidGroup.make (4, BraidGroup.Artin)
      val b4Bkl = BraidGroup.make (4, BraidGroup.Bkl)
      val ff7 = FF.finiteFieldCtx (FF.init (z 7, 1))
      val f7R = #ring (#field ff7)
      val qVal = FF.ofInt (FF.init (z 7, 1), z 2)
      val tVal = FF.ofInt (FF.init (z 7, 1), z 3)
      val genLit = Gen.map (fn k => if k >= 0 then k + 1 else k) (Gen.intRange (~3, 2))
      val genWord = Gen.listOf (Gen.intRange (0, 6)) genLit
      val gen = Gen.pair (genWord, genWord)
      fun show (w1, w2) = "lens=(" ^ Int.toString (List.length w1) ^ "," ^ Int.toString (List.length w2) ^ ")"
    in
      runProp ("group-braid-garside-reps", 25,
        Prop.forAllGen (gen, show) (fn (raw1, raw2) =>
          let
            val w1 = Vector.fromList raw1
            val w2 = Vector.fromList raw2
            val a = BraidGroup.fromArtinWord (b4, w1)
            val b = BraidGroup.fromArtinWord (b4, w2)
            val ab = BraidGroup.mul (b4, a, b)
            val rtOk = BraidGroup.fromArtinWord (b4, BraidGroup.toArtinWord (b4, a)) = a
            val invOk = BraidGroup.mul (b4, a, BraidGroup.inv (b4, a)) = BraidGroup.identity b4
            val nfOk =
              BraidGroup.supremum (b4, a) - BraidGroup.infimum (b4, a) = BraidGroup.canonicalLength (b4, a)
              andalso BraidGroup.canonicalLength (b4, a) >= 0
            val permHomOk =
              BraidGroup.inducedPerm (b4, ab) =
              Perm.compose (BraidGroup.inducedPerm (b4, a), BraidGroup.inducedPerm (b4, b))
            val aBkl = BraidGroup.fromArtinWord (b4Bkl, w1)
            val bBkl = BraidGroup.fromArtinWord (b4Bkl, w2)
            val bklOk =
              BraidGroup.mul (b4Bkl, aBkl, BraidGroup.inv (b4Bkl, aBkl)) = BraidGroup.identity b4Bkl
              andalso BraidGroup.inducedPerm (b4Bkl, BraidGroup.mul (b4Bkl, aBkl, bBkl)) =
                      BraidGroup.inducedPerm (b4, ab)
            val burA = BraidGroup.burauAt {reduced = true} f7R (b4, a, tVal)
            val burB = BraidGroup.burauAt {reduced = true} f7R (b4, b, tVal)
            val burAB = BraidGroup.burauAt {reduced = true} f7R (b4, ab, tVal)
            val burauOk = matEq f7R (MC.mul f7R (burA, burB), burAB)
            val lkA = BraidGroup.lawrenceKrammerAt f7R (b4, a, qVal, tVal)
            val lkB = BraidGroup.lawrenceKrammerAt f7R (b4, b, qVal, tVal)
            val lkAB = BraidGroup.lawrenceKrammerAt f7R (b4, ab, qVal, tVal)
            val lkOk = matEq f7R (MC.mul f7R (lkA, lkB), lkAB)
          in
            Prop.holds (rtOk andalso invOk andalso nfOk andalso permHomOk andalso bklOk
                        andalso burauOk andalso lkOk)
          end))
    end

  (* ---- 7. RwsMonoid & RwsGroup Confluence Laws ---- *)
  fun lawRwsMonoidAndGroup () =
    let
      (* Confluent monoid: bicyclic monoid <a, b | a*b = 1> *)
      val bicycInit = RwsMonoid.fromRelations (2, RwsMonoid.ShortLex,
        [(Vector.fromList [1, 2], Vector.fromList [])])
      val bicyc =
        case RwsMonoid.knuthBendix bdg bicycInit of
          MathError.Decided r => r
        | MathError.Undetermined _ => raise Fail "bicyclic monoid KB failed"
      (* Confluent group: S_3 = <a, b | a^2, b^3, (ab)^2> *)
      val fpS3 = FpGroup.fromRelators (2, [
        Vector.fromList [1, 1],
        Vector.fromList [2, 2, 2],
        Vector.fromList [1, 2, 1, 2]
      ])
      val rwsS3 =
        case RwsGroup.knuthBendix bdg (RwsGroup.fromFpGroup (fpS3, RwsGroup.ShortLex)) of
          MathError.Decided r => r
        | MathError.Undetermined _ => raise Fail "S3 RwsGroup KB failed"
      val genPos = Gen.listOf (Gen.intRange (0, 7)) (Gen.intRange (1, 2))
      val genSigned = Gen.listOf (Gen.intRange (0, 7))
        (Gen.map (fn k => if k >= 0 then k + 1 else k) (Gen.intRange (~2, 1)))
      val gen = Gen.pair (Gen.pair (genPos, genPos), Gen.pair (genSigned, genSigned))
      fun show ((m1, m2), (g1, g2)) =
        "mon=(" ^ Int.toString (List.length m1) ^ "," ^ Int.toString (List.length m2) ^ "),grp=(" ^
        Int.toString (List.length g1) ^ "," ^ Int.toString (List.length g2) ^ ")"
    in
      runProp ("group-rws-monoid-and-group", 35,
        Prop.forAllGen (gen, show) (fn ((m1, m2), (g1, g2)) =>
          let
            val mu = Vector.fromList m1
            val mv = Vector.fromList m2
            val rmu = RwsMonoid.reduce (bicyc, mu)
            val rmv = RwsMonoid.reduce (bicyc, mv)
            val monIdem = RwsMonoid.reduce (bicyc, rmu) = rmu
            val monCong =
              RwsMonoid.reduce (bicyc, Vector.concat [mu, mv]) =
              RwsMonoid.mul (bicyc, rmu, rmv)
            val gu = Vector.fromList g1
            val gv = Vector.fromList g2
            val rgu = RwsGroup.reduce (rwsS3, gu)
            val rgv = RwsGroup.reduce (rwsS3, gv)
            val grpIdem = RwsGroup.reduce (rwsS3, rgu) = rgu
            val grpCong =
              RwsGroup.reduce (rwsS3, Vector.concat [gu, gv]) =
              RwsGroup.mul (rwsS3, rgu, rgv)
            val grpInv =
              Vector.length (RwsGroup.mul (rwsS3, gu, RwsGroup.inv (rwsS3, gu))) = 0
          in
            Prop.holds (monIdem andalso monCong andalso grpIdem andalso grpCong andalso grpInv)
          end))
    end

  (* ---- 8. FpSemigroup & Green's Relations Laws ---- *)
  fun lawFpSemigroup () =
    let
      (* Full transformation monoid T_3 of order 27 *)
      val t3 =
        case FpSemigroup.fromTransformations bdg (3, [
          Vector.fromList [1, 2, 0],
          Vector.fromList [1, 0, 2],
          Vector.fromList [0, 0, 2]
        ]) of
          MathError.Decided s => s
        | MathError.Undetermined _ => raise Fail "T_3 closure failed"
      val elems = Vector.fromList (FpSemigroup.transElements t3)
      val nElts = Vector.length elems
      val greens = FpSemigroup.greenRelations bdg t3
      val idems = FpSemigroup.idempotents t3
      val idemOk = List.all (fn e => FpSemigroup.transMul (e, e) = e) idems
      val dSum =
        List.foldl (fn (dc, acc) =>
          acc + List.length (#lClasses dc) * List.length (#rClasses dc) * (#hClassSize dc))
          0 (#dClasses greens)
      val schutzOk =
        List.all (fn dc =>
          PermGroup.order (#schutzenberger dc) = IntInf.fromInt (#hClassSize dc))
          (#dClasses greens)
      val gen = Gen.triple (Gen.intRange (0, nElts - 1), Gen.intRange (0, nElts - 1), Gen.intRange (0, nElts - 1))
      fun show (i, j, k) =
        "(" ^ Int.toString i ^ "," ^ Int.toString j ^ "," ^ Int.toString k ^ ")"
    in
      runProp ("group-fp-semigroup-greens", 35,
        Prop.forAllGen (gen, show) (fn (i, j, k) =>
          let
            val a = Vector.sub (elems, i)
            val b = Vector.sub (elems, j)
            val c = Vector.sub (elems, k)
            val ab = FpSemigroup.transMul (a, b)
            val assocOk = FpSemigroup.transMul (ab, c) = FpSemigroup.transMul (a, FpSemigroup.transMul (b, c))
            val closedOk = FpSemigroup.transMember (t3, ab)
            val hCls = FpSemigroup.hClass (t3, a)
            val schutzA = FpSemigroup.schutzenbergerGroup bdg (t3, a)
            val hSchutzOk =
              PermGroup.order schutzA = IntInf.fromInt (List.length (#elements hCls))
          in
            Prop.holds (idemOk andalso dSum = nElts andalso schutzOk
                        andalso assocOk andalso closedOk andalso hSchutzOk)
          end))
    end

  val tests =
    Test.describe "math/group/props"
      [Test.it "law-perm-group-and-bsgs" lawPermGroupAndBsgs,
       Test.it "law-pc-group" lawPcGroup,
       Test.it "law-gpc-group" lawGpcGroup,
       Test.it "law-mat-group-ff" lawMatGroupFF,
       Test.it "law-free-group" lawFreeGroup,
       Test.it "law-braid-group" lawBraidGroup,
       Test.it "law-rws-monoid-and-group" lawRwsMonoidAndGroup,
       Test.it "law-fp-semigroup" lawFpSemigroup]
end

structure GroupPropsTestsMain =
  Main (struct val name = "math/group/props" val tests = GroupPropsTests.tests end)
val () = GroupPropsTestsMain.main ()
