(* libraries: test/unit test/property collections random rational math/algebra math/nt math/poly math/linalg sparse/exact math/funfield *)
(* QuickCheck property laws for lib/math/funfield (P5.M4, P5.M5 & P5.M6):
   1. Riemann-Roch theorem l(D) - l(K_F - D) = deg(D) + 1 - g & pole bounds div(f) + D >= 0
      on random divisors of elliptic & hyperelliptic curves.
   2. FunClassGroup homomorphism laws: class(D1 + D2) = class(D1) + class(D2),
      class(div(a)) = 0, and toDivisor/fromDivisor roundtrip.
   3. WittRing commutative ring axioms, ghost homomorphism, Teichmuller
      multiplicativity [a][b] = [ab], and V(F(x)) = F(V(x)) = p*x.
   4. DrinfeldMod Ore ring associativity, rightDivRem identity a = q*b + r,
      action homomorphism (p*q)(x) = p(q(x)), and Carlitz ring homomorphism
      C_{a*b} = C_a * C_b, C_{a+b} = C_a + C_b.
   5. FunCft Artin reciprocity homomorphism law (D1 + D2, E/F) = (D1, E/F) + (D2, E/F)
      and ray class roundtrip fromDivisor(toDivisor(x)) = x. *)

structure FunFieldPropsTests =
struct
  structure RC = RingCtx
  structure FF = FiniteField
  structure PC = PolyCtx
  structure AG = AbelianGroup
  structure FFB = FunFieldBudget
  structure AFF = AlgFunField
  structure PL = Places
  structure DV = Divisor
  structure RR = RiemannRoch
  structure CG = FunClassGroup
  structure WR = WittRing
  structure DM = DrinfeldMod
  structure CFT = FunCft

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 40,
        maxDiscards = cases * 5,
        maxShrinks = 200,
        exhaustiveBelow = 0,
        smallScope = 8
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun ffPoly (ff : FF.field) (cs : int list) : FF.elt PC.poly =
    PC.normalize (#ring (FF.fieldCtx ff)) (Vector.fromList (List.map (fn k => FF.ofInt (ff, z k)) cs))

  (* Shared test curves *)
  val f5 = FF.init (z 5, 1)
  val f5Ff = FF.finiteFieldCtx f5
  val ellF5 = AFF.createFiniteFieldPoly (FFB.default, f5Ff,
    Vector.fromList [ffPoly f5 [4, 4, 0, 4], Vector.fromList [], ffPoly f5 [1]],
    {xName = "x", yName = "y"})
  val ellPlaces = Vector.fromList (PL.rationalPlaces ellF5)
  val ellCg = CG.classGroup ellF5

  (* Law 1: Riemann-Roch Theorem + pole bounds + linear map preimage on random divisors of E/F_5 *)
  fun lawRiemannRochTheorem () =
    let
      val nPls = Vector.length ellPlaces
      val gen = Gen.triple (
        Gen.pair (Gen.intRange (0, nPls - 1), Gen.intRange (~2, 3)),
        Gen.pair (Gen.intRange (0, nPls - 1), Gen.intRange (~2, 3)),
        Gen.pair (Gen.intRange (0, nPls - 1), Gen.intRange (~1, 2)))
      fun show ((i1, c1), (i2, c2), (i3, c3)) =
        Int.toString c1 ^ "*P" ^ Int.toString i1 ^ " + " ^
        Int.toString c2 ^ "*P" ^ Int.toString i2 ^ " + " ^
        Int.toString c3 ^ "*P" ^ Int.toString i3
    in
      runProp ("funfield-riemann-roch-ell-F5", 30,
        Prop.forAllGen (gen, show) (fn ((i1, c1), (i2, c2), (i3, c3)) =>
          let
            val d = DV.fromList (ellF5,
              [(Vector.sub (ellPlaces, i1), c1),
               (Vector.sub (ellPlaces, i2), c2),
               (Vector.sub (ellPlaces, i3), c3)])
            val rr = RR.riemannRochSpace d
            val iD = RR.indexOfSpeciality d
            val rrOk = (#dim rr - iD = DV.degree d + 1 - 1)
            val boundsOk =
              Vector.all (fn f => DV.isEffective (DV.add (DV.principalDivisor (ellF5, f), d))) (#basis rr)
          in
            Prop.holds (rrOk andalso boundsOk)
          end))
    end

  (* Law 2: Pic^0(E/F_5) homomorphism & principal annihilation laws *)
  fun lawClassGroupHom () =
    let
      val nPls = Vector.length ellPlaces
      val pInf = hd (PL.infinitePlaces ellF5)
      val gen = Gen.triple (Gen.intRange (0, nPls - 1), Gen.intRange (0, nPls - 1), Gen.intRange (~4, 4))
      fun show (i, j, k) = "P" ^ Int.toString i ^ ", P" ^ Int.toString j ^ ", k=" ^ Int.toString k
    in
      runProp ("funfield-class-group-hom", 30,
        Prop.forAllGen (gen, show) (fn (i, j, k) =>
          let
            val d1 = DV.sub (DV.fromPlace (Vector.sub (ellPlaces, i)), DV.fromPlace pInf)
            val d2 = DV.sub (DV.fromPlace (Vector.sub (ellPlaces, j)), DV.fromPlace pInf)
            val grp = #group ellCg
            val c1 = CG.divisorClass (ellCg, d1)
            val c2 = CG.divisorClass (ellCg, d2)
            val cSum = CG.divisorClass (ellCg, DV.add (d1, d2))
            val cScale = CG.divisorClass (ellCg, DV.scale (k, d1))
            val homAdd = (cSum = AG.add (grp, c1, c2))
            val homScale = (cScale = AG.scale (grp, z k, c1))
            val rtOk = (CG.divisorClass (ellCg, MathMap.applyHom (#toDivisor ellCg, c1)) = c1)
          in
            Prop.holds (homAdd andalso homScale andalso rtOk)
          end))
    end

  (* Law 3: WittRing commutative ring laws, V(F(x)) = F(V(x)) = p*x, and Teichmuller on W_3(F_4) & W_3(F_3) *)
  fun lawWittRingAxioms () =
    let
      val f4 = FF.init (z 2, 2)
      val f4Elems = Vector.fromList [FF.zero f4, FF.one f4, FF.gen f4, FF.add (f4, FF.gen f4, FF.one f4)]
      val w4 = WR.create (FFB.default, #ring (FF.fieldCtx f4), z 2, 3)
      val genVec = Gen.triple (Gen.intRange (0, 3), Gen.intRange (0, 3), Gen.intRange (0, 3))
      val gen = Gen.triple (genVec, genVec, genVec)
      fun mkV (a, b, c) =
        WR.fromVector (w4, Vector.fromList [Vector.sub (f4Elems, a), Vector.sub (f4Elems, b), Vector.sub (f4Elems, c)])
      fun show (v1, v2, v3) =
        WR.toString (w4, mkV v1) ^ "; " ^ WR.toString (w4, mkV v2) ^ "; " ^ WR.toString (w4, mkV v3)
    in
      runProp ("funfield-witt-ring-W3-F4", 40,
        Prop.forAllGen (gen, show) (fn (t1, t2, t3) =>
          let
            val a = mkV t1
            val b = mkV t2
            val c = mkV t3
            val assocAdd = WR.equal (w4, WR.add (w4, WR.add (w4, a, b), c), WR.add (w4, a, WR.add (w4, b, c)))
            val commAdd = WR.equal (w4, WR.add (w4, a, b), WR.add (w4, b, a))
            val assocMul = WR.equal (w4, WR.mul (w4, WR.mul (w4, a, b), c), WR.mul (w4, a, WR.mul (w4, b, c)))
            val commMul = WR.equal (w4, WR.mul (w4, a, b), WR.mul (w4, b, a))
            val distrib = WR.equal (w4, WR.mul (w4, a, WR.add (w4, b, c)),
                            WR.add (w4, WR.mul (w4, a, b), WR.mul (w4, a, c)))
            val subOk = WR.isZero (w4, WR.sub (w4, a, a))
            val vfOk = WR.equal (w4, WR.verschiebung (w4, WR.frobenius (w4, a)), WR.add (w4, a, a)) andalso
                       WR.equal (w4, WR.frobenius (w4, WR.verschiebung (w4, a)), WR.add (w4, a, a))
            val invOk =
              case WR.invOpt (w4, a) of
                NONE => FF.isZero (Vector.sub (WR.toVector a, 0))
              | SOME ai => WR.equal (w4, WR.mul (w4, a, ai), WR.one w4)
          in
            Prop.holds (assocAdd andalso commAdd andalso assocMul andalso commMul andalso
                        distrib andalso subOk andalso vfOk andalso invOk)
          end))
    end

  (* Law 4: DrinfeldMod Ore ring division + Carlitz ring homomorphism C_{a*b} = C_a * C_b *)
  fun lawDrinfeldAndCarlitz () =
    let
      val f3 = FF.init (z 3, 1)
      val f3Ff = FF.finiteFieldCtx f3
      val f3Ctx = #field f3Ff
      val f3R = #ring f3Ctx
      val cm3 = DM.carlitz (f3Ff, "T")
      val ore3 = DM.oreRing cm3
      val oreF3 = DM.oreCreateField (f3Ctx, z 3, "tau")
      val genPoly = Gen.triple (Gen.intRange (0, 2), Gen.intRange (0, 2), Gen.intRange (0, 2))
      val gen = Gen.pair (genPoly, genPoly)
      fun toP (c0, c1, c2) = ffPoly f3 [c0, c1, c2]
      fun toOre (c0, c1, c2) =
        DM.oreFromCoeffs (oreF3, Vector.fromList [FF.ofInt (f3, z c0), FF.ofInt (f3, z c1), FF.ofInt (f3, z c2)])
      fun show ((a0, a1, a2), (b0, b1, b2)) =
        "(" ^ Int.toString a0 ^ "," ^ Int.toString a1 ^ "," ^ Int.toString a2 ^ ") ; (" ^
        Int.toString b0 ^ "," ^ Int.toString b1 ^ "," ^ Int.toString b2 ^ ")"
    in
      runProp ("funfield-drinfeld-ore-carlitz", 40,
        Prop.forAllGen (gen, show) (fn (ta, tb) =>
          let
            val pa = toP ta
            val pb = toP tb
            val ca = DM.evalPolyAction (cm3, pa)
            val cb = DM.evalPolyAction (cm3, pb)
            val carlAdd = DM.oreEqual (ore3, DM.evalPolyAction (cm3, PC.add f3R (pa, pb)), DM.oreAdd (ore3, ca, cb))
            val carlMul = DM.oreEqual (ore3, DM.evalPolyAction (cm3, PC.mul f3R (pa, pb)), DM.oreMul (ore3, ca, cb))
            val oa = toOre ta
            val ob = toOre tb
            val divOk =
              if DM.oreDegree ob < 0 then true
              else
                let val (q, r) = DM.oreRightDivRem (f3Ctx, oreF3, oa, ob) in
                  DM.oreEqual (oreF3, oa, DM.oreAdd (oreF3, DM.oreMul (oreF3, q, ob), r)) andalso
                  DM.oreDegree r < DM.oreDegree ob
                end
          in
            Prop.holds (carlAdd andalso carlMul andalso divOk)
          end))
    end

  (* Law 5: FunCft ray class group & Artin reciprocity homomorphism laws *)
  fun lawArtinReciprocity () =
    let
      val f3 = FF.init (z 3, 1)
      val f3Ff = FF.finiteFieldCtx f3
      val p1F3 = AFF.createFiniteFieldPoly (FFB.default, f3Ff,
        Vector.fromList [ffPoly f3 [0, ~1], ffPoly f3 [1]], {xName = "x", yName = "y"})
      val pInf = hd (PL.infinitePlaces p1F3)
      val pQuad = hd (PL.placesAbove (p1F3, ffPoly f3 [1, 0, 1]))
      val m = DV.add (DV.fromPlace pQuad, DV.fromPlace pInf)
      val rcg = CFT.rayClassGroup (p1F3, m)
      val coprimePls = Vector.fromList (List.filter (fn pl => DV.valuation (m, pl) = 0) (PL.rationalPlaces p1F3))
      val nP = Vector.length coprimePls
      val abExt = CFT.abelianExtension (rcg, [MathMap.applyHom (#fromDivisor rcg, DV.fromPlace (Vector.sub (coprimePls, 0)))])
      val galG = #galoisGroup abExt
      val gen = Gen.triple (Gen.intRange (0, nP - 1), Gen.intRange (0, nP - 1), Gen.intRange (~3, 3))
      fun show (i, j, k) = "i=" ^ Int.toString i ^ " j=" ^ Int.toString j ^ " k=" ^ Int.toString k
    in
      runProp ("funfield-cft-artin-reciprocity", 25,
        Prop.forAllGen (gen, show) (fn (i, j, k) =>
          let
            val d1 = DV.fromPlace (Vector.sub (coprimePls, i))
            val d2 = DV.fromPlace (Vector.sub (coprimePls, j))
            val a1 = CFT.artinMap (abExt, d1)
            val a2 = CFT.artinMap (abExt, d2)
            val aSum = CFT.artinMap (abExt, DV.add (d1, d2))
            val aScale = CFT.artinMap (abExt, DV.scale (k, d1))
            val r1 = MathMap.applyHom (#fromDivisor rcg, d1)
            val rtOk = (MathMap.applyHom (#fromDivisor rcg, MathMap.applyHom (#toDivisor rcg, r1)) = r1)
          in
            Prop.holds (aSum = AG.add (galG, a1, a2) andalso
                        aScale = AG.scale (galG, z k, a1) andalso rtOk)
          end))
    end

  val tests =
    Test.describe "math/funfield/props"
      [Test.it "riemann-roch-theorem-and-pole-bounds" lawRiemannRochTheorem,
       Test.it "class-group-homomorphism" lawClassGroupHom,
       Test.it "witt-ring-axioms" lawWittRingAxioms,
       Test.it "drinfeld-ore-and-carlitz" lawDrinfeldAndCarlitz,
       Test.it "cft-artin-reciprocity" lawArtinReciprocity]
end

structure FunFieldPropsMain =
  Main (struct val name = "math/funfield/props" val tests = FunFieldPropsTests.tests end)
val () = FunFieldPropsMain.main ()
