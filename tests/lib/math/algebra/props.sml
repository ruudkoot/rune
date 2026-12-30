(* libraries: test/unit test/property rational random math/algebra math/nt *)
(* QuickCheck property laws for lib/math/algebra v2:
   1. RingCtx / FieldCtx ring and field axioms across Z_p, Z/nZ, F_q, and Q.
   2. Perm right-action composition, composeLeft, inverse, conjugation, pow, and sign homomorphism.
   3. Group Lagrange invariants for Perm and AbelianGroup (ascending invariants + row-HNF).
   4. FiniteField Frobenius / Fermat identity x^q = x.
   5. Comb.stirling1 / stirling2 orthogonality identities.
   6. IntRing / FactorInt gcd and gcdExt Bezout identity a*u + b*v = g.
   7. GaloisRing ring axioms, Frobenius hom, residue reduction, and Teichmuller lifts.
   8. ValRing Z_(p) ultrametric valuation and Euclidean divRem / gcdExt laws.
   9. NearField right-distributivity and multiplicative group axioms across Dickson and Zassenhaus. *)
structure AlgebraPropsTests =
struct
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun runProp (name : string, cases : int, prop : Prop.prop) : unit =
    let
      val cfg : Check.config = {
        seed = #seed Check.default,
        tests = cases,
        maxSize = 100,
        maxDiscards = cases * 5,
        maxShrinks = 2000,
        exhaustiveBelow = 0,
        smallScope = 32
      }
      val res = Check.check cfg name prop
    in
      if Check.passed res then ()
      else Expect.fail (Check.report name res)
    end

  fun checkRingAxioms (ctx : 'a RingCtx.ring_ctx, a : 'a, b : 'a, c : 'a) : bool =
    let
      val eq = #equal ctx
      val add = #add ctx
      val sub = #sub ctx
      val neg = #neg ctx
      val mul = #mul ctx
      val z0 = #zero ctx
      val z1 = #one ctx
      val addAssoc = eq (add (add (a, b), c), add (a, add (b, c)))
      val addComm = eq (add (a, b), add (b, a))
      val addId = eq (add (a, z0), a) andalso eq (add (z0, a), a)
      val addInv = eq (add (a, neg a), z0) andalso eq (sub (a, a), z0)
      val mulAssoc = eq (mul (mul (a, b), c), mul (a, mul (b, c)))
      val mulId = eq (mul (a, z1), a) andalso eq (mul (z1, a), a)
      val mulComm = if #isCommutative ctx then eq (mul (a, b), mul (b, a)) else true
      val distribL = eq (mul (a, add (b, c)), add (mul (a, b), mul (a, c)))
      val distribR = eq (mul (add (a, b), c), add (mul (a, c), mul (b, c)))
    in
      addAssoc andalso addComm andalso addId andalso addInv andalso
      mulAssoc andalso mulId andalso mulComm andalso distribL andalso distribR
    end

  fun checkFieldAxioms (fctx : 'a RingCtx.field_ctx, a : 'a, b : 'a, c : 'a) : bool =
    let
      val rctx = #ring fctx
      val eq = #equal rctx
      val isZero = #isZero rctx
      val mul = #mul rctx
      val inv = #inv fctx
      val divF = #divF fctx
      val invOk =
        isZero a orelse
        (eq (mul (a, inv a), #one rctx) andalso eq (mul (inv a, a), #one rctx))
      val divOk =
        isZero b orelse eq (divF (a, b), mul (a, inv b))
    in
      checkRingAxioms (rctx, a, b, c) andalso invOk andalso divOk
    end

  (* Law 1a: Zn ring and Z_p field axioms *)
  fun lawZnAndPrimeFieldAxioms () =
    let
      val primes = Vector.fromList [2, 3, 5, 7, 11, 13, 97, 1009]
      val gen = Gen.pair (
        Gen.pair (Gen.elements primes, Gen.intRange (1, 100)),
        Gen.triple (Gen.intRange (~5000, 5000), Gen.intRange (~5000, 5000), Gen.intRange (~5000, 5000))
      )
      fun show ((p, m), (a, b, c)) =
        "p=" ^ Int.toString p ^ " m=" ^ Int.toString m ^
        " (" ^ Int.toString a ^ "," ^ Int.toString b ^ "," ^ Int.toString c ^ ")"
    in
      runProp ("algebra-zn-zp-axioms", 100,
        Prop.forAllGen (gen, show) (fn ((p, m), (a, b, c)) =>
          let
            val rp = Zn.make (z p)
            val fctx = Option.valOf (Zn.fieldCtxOpt rp)
            val ap = Zn.ofInt (rp, z a)
            val bp = Zn.ofInt (rp, z b)
            val cp = Zn.ofInt (rp, z c)
            val rm = Zn.make (z m)
            val rctx = Zn.ringCtx rm
            val am = Zn.ofInt (rm, z a)
            val bm = Zn.ofInt (rm, z b)
            val cm = Zn.ofInt (rm, z c)
          in
            Prop.holds (checkFieldAxioms (fctx, ap, bp, cp) andalso
                        checkRingAxioms (rctx, am, bm, cm))
          end))
    end

  (* Law 1b: FiniteField F_q and Q field axioms *)
  fun lawFiniteAndRatFieldAxioms () =
    let
      val params = Vector.fromList [(2, 1), (2, 2), (2, 3), (3, 2), (5, 2), (7, 2)]
      val genCoeff = Gen.listOf (Gen.return 3) (Gen.intRange (~10, 10))
      val gen = Gen.pair (
        Gen.elements params,
        Gen.triple (
          Gen.pair (genCoeff, Gen.intRange (~50, 50)),
          Gen.pair (genCoeff, Gen.intRange (~50, 50)),
          Gen.pair (genCoeff, Gen.intRange (1, 50))
        )
      )
      fun show ((p, d), _) = "F_(" ^ Int.toString p ^ "^" ^ Int.toString d ^ ")"
    in
      runProp ("algebra-fq-q-axioms", 80,
        Prop.forAllGen (gen, show) (fn ((p, d), ((cs1, r1), (cs2, r2), (cs3, r3))) =>
          let
            val ff = FiniteField.init (z p, d)
            val fctx = FiniteField.fieldCtx ff
            fun mkElt cs = FiniteField.fromCoeffs (ff, Vector.fromList (List.map z cs))
            val fa = mkElt cs1
            val fb = mkElt cs2
            val fc = mkElt cs3
            val qctx = RingCtx.ratFieldCtx
            val qa = R.make (z r1, z (Int.abs r3 + 1))
            val qb = R.make (z r2, z (Int.abs r1 + 1))
            val qc = R.make (z r3, z (Int.abs r2 + 1))
          in
            Prop.holds (checkFieldAxioms (fctx, fa, fb, fc) andalso
                        checkFieldAxioms (qctx, qa, qb, qc))
          end))
    end

  (* Law 2: Perm composition associativity, inverse, and sign homomorphism *)
  fun lawPermGroupAxioms () =
    let
      fun factInf n =
        let fun go (i, acc) = if i > n then acc else go (i + 1, IntInf.* (acc, z i))
        in go (2, z 1) end
      val gen = Gen.pair (
        Gen.intRange (0, 8),
        Gen.triple (Gen.intRange (0, 40319), Gen.intRange (0, 40319), Gen.intRange (0, 40319))
      )
      fun show (n, (k1, k2, k3)) =
        "n=" ^ Int.toString n ^ " (" ^ Int.toString k1 ^ "," ^ Int.toString k2 ^ "," ^ Int.toString k3 ^ ")"
    in
      runProp ("algebra-perm-axioms", 100,
        Prop.forAllGen (gen, show) (fn (n, (k1, k2, k3)) =>
          let
            val nf = factInf n
            val a = Perm.numToPerm (n, IntInf.rem (z k1, nf))
            val b = Perm.numToPerm (n, IntInf.rem (z k2, nf))
            val c = Perm.numToPerm (n, IntInf.rem (z k3, nf))
            val id = Perm.identity n
            val ab = Perm.compose (a, b)
            val assoc = Perm.compose (ab, c) = Perm.compose (a, Perm.compose (b, c))
            val invOk = Perm.compose (a, Perm.inv a) = id andalso Perm.compose (Perm.inv a, a) = id
            val signOk = Perm.sign ab = Perm.sign a * Perm.sign b
            val rankOk = Perm.numToPerm (n, Perm.permToNum a) = a
            val rightActionOk =
              List.all
                (fn i => Perm.apply (ab, i) = Perm.apply (b, Perm.apply (a, i)))
                (List.tabulate (n, fn i => i + 1))
            val leftSwapOk = Perm.composeLeft (a, b) = Perm.compose (b, a)
            val conjOrderOk = Perm.order (Perm.conjugate (a, b)) = Perm.order a
            val powNegOk = Perm.pow (a, z ~1) = Perm.inv a
          in
            Prop.holds (assoc andalso invOk andalso signOk andalso rankOk
                        andalso rightActionOk andalso leftSwapOk andalso conjOrderOk andalso powNegOk)
          end))
    end

  (* Law 3: Lagrange theorem for Perm and AbelianGroup *)
  fun lawGroupLagrange () =
    let
      fun factInf n =
        let fun go (i, acc) = if i > n then acc else go (i + 1, IntInf.* (acc, z i))
        in go (2, z 1) end
      fun permPow (p : Perm.t, k : IntInf.int) : Perm.t =
        let
          val id = Perm.identity (Perm.degree p)
          fun go (e, base, acc) =
            if e <= z 0 then acc
            else
              let
                val acc' = if IntInf.rem (e, z 2) = z 1 then Perm.compose (acc, base) else acc
              in
                go (IntInf.quot (e, z 2), Perm.compose (base, base), acc')
              end
        in
          go (k, p, id)
        end
      val cycChoices = Vector.fromList [[6], [2, 4], [3, 3], [2, 6], [2, 2, 2], [12], [3, 6]]
      val gen = Gen.triple (
        Gen.intRange (1, 7),
        Gen.intRange (0, 5039),
        Gen.pair (Gen.elements cycChoices, Gen.triple (Gen.intRange (0, 11), Gen.intRange (0, 11), Gen.intRange (0, 11)))
      )
      fun show (n, k, (cs, _)) =
        "S_" ^ Int.toString n ^ " k=" ^ Int.toString k ^ " cyc=[" ^
        String.concatWith "," (List.map Int.toString cs) ^ "]"
    in
      runProp ("algebra-group-lagrange", 60,
        Prop.forAllGen (gen, show) (fn (n, k, (cs, (e0, e1, e2))) =>
          let
            val nf = factInf n
            val p = Perm.numToPerm (n, IntInf.rem (z k, nf))
            val ordP = Perm.order p
            val permDivides = IntInf.rem (nf, ordP) = z 0
            val permPowId = permPow (p, ordP) = Perm.identity n
            val g = AbelianGroup.fromInvariants (0, List.map z cs)
            val ordG = AbelianGroup.order g
            val sgs = AbelianGroup.subgroupList {bound = NONE, exactIndex = false} g
            val subsOk =
              List.all
                (fn sg =>
                  case #index sg of
                    SOME idx => IntInf.rem (ordG, idx) = z 0
                  | NONE => false)
                sgs
            val rawEs = [e0, e1, e2]
            val cExps = List.tabulate (List.length (AbelianGroup.invariants g), fn i =>
              z (List.nth (rawEs, i mod 3)))
            val cOrd = AbelianGroup.charOrder (g, cExps)
            val charOk = IntInf.rem (ordG, cOrd) = z 0 andalso
                         #index (AbelianGroup.charKer (g, cExps)) = SOME cOrd
          in
            Prop.holds (permDivides andalso permPowId andalso subsOk andalso charOk)
          end))
    end

  (* Law 4: FiniteField x^q = x and Frobenius identity *)
  fun lawFiniteFieldFermat () =
    let
      val params = Vector.fromList [(2, 1), (2, 3), (2, 4), (3, 2), (3, 3), (5, 2), (7, 2), (11, 1)]
      val gen = Gen.pair (
        Gen.elements params,
        Gen.listOf (Gen.return 4) (Gen.intRange (~20, 20))
      )
      fun show ((p, d), cs) =
        "F_(" ^ Int.toString p ^ "^" ^ Int.toString d ^ ") cs=[" ^
        String.concatWith "," (List.map Int.toString cs) ^ "]"
    in
      runProp ("algebra-ff-fermat", 80,
        Prop.forAllGen (gen, show) (fn ((p, d), cs) =>
          let
            val ff = FiniteField.init (z p, d)
            val x = FiniteField.fromCoeffs (ff, Vector.fromList (List.map z cs))
            val q = FiniteField.order ff
            val xq = FiniteField.pow (ff, x, q)
            val frob = FiniteField.frobenius (ff, x, d)
            val nonzeroOk =
              FiniteField.isZero x orelse
              (FiniteField.pow (ff, x, IntInf.- (q, z 1)) = FiniteField.one ff andalso
               IntInf.rem (IntInf.- (q, z 1), FiniteField.elemOrder (ff, x, NONE)) = z 0)
          in
            Prop.holds (xq = x andalso frob = x andalso nonzeroOk)
          end))
    end

  (* Law 5: Comb.stirling1 / stirling2 orthogonality *)
  fun lawStirlingOrthogonality () =
    let
      val gen = Gen.pair (Gen.intRange (0, 12), Gen.intRange (0, 12))
      fun show (n, k) = "n=" ^ Int.toString n ^ " k=" ^ Int.toString k
    in
      runProp ("algebra-stirling-orthogonality", 80,
        Prop.forAllGen (gen, show) (fn (n0, k0) =>
          let
            val n = Int.max (n0, k0)
            val k = Int.min (n0, k0)
            val expected = if n = k then z 1 else z 0
            fun sum12 (j, acc) =
              if j > n then acc
              else
                let val term = IntInf.* (Comb.stirling1 (n, j), Comb.stirling2 (j, k))
                in sum12 (j + 1, IntInf.+ (acc, term)) end
            fun sum21 (j, acc) =
              if j > n then acc
              else
                let val term = IntInf.* (Comb.stirling2 (n, j), Comb.stirling1 (j, k))
                in sum21 (j + 1, IntInf.+ (acc, term)) end
          in
            Prop.holds (sum12 (k, z 0) = expected andalso sum21 (k, z 0) = expected)
          end))
    end

  (* Law 6: IntRing / FactorInt gcd and gcdExt Bezout identity *)
  fun lawIntBezout () =
    let
      val gen = Gen.pair (Gen.intInf, Gen.intInf)
      fun show (a, b) = "a=" ^ IntInf.toString a ^ " b=" ^ IntInf.toString b
    in
      runProp ("algebra-int-bezout", 120,
        Prop.forAllGen (gen, show) (fn (a, b) =>
          let
            val {g, u, v} = MathAlg.IntRing.gcdExt (a, b)
            val {g = g2, u = u2, v = v2} = FactorInt.gcdExt (a, b)
            val gDirect = FactorInt.gcd (a, b)
            val bez1 = IntInf.+ (IntInf.* (u, a), IntInf.* (v, b)) = g
            val bez2 = IntInf.+ (IntInf.* (u2, a), IntInf.* (v2, b)) = g2
            val divOk =
              if g = z 0 then a = z 0 andalso b = z 0
              else g > z 0 andalso IntInf.rem (a, g) = z 0 andalso IntInf.rem (b, g) = z 0
          in
            Prop.holds (g = g2 andalso g = gDirect andalso bez1 andalso bez2 andalso divOk)
          end))
    end

  (* Law 7: GaloisRing ring axioms, Frobenius hom, residue reduction, and Teichmuller lifts *)
  fun lawGaloisRingAxioms () =
    let
      val rings = Vector.fromList [
        GaloisRing.init (z 2, 2, 2),
        GaloisRing.init (z 2, 2, 3),
        GaloisRing.init (z 3, 2, 2),
        GaloisRing.init (z 2, 3, 2)
      ]
      val genCs = Gen.listOf (Gen.return 3) (Gen.intRange (~10, 10))
      val gen = Gen.pair (Gen.elements rings, Gen.triple (genCs, genCs, genCs))
      fun show (gr, _) =
        "GR(" ^ IntInf.toString (GaloisRing.prime gr) ^ "^"
        ^ Int.toString (GaloisRing.precision gr) ^ "," ^ Int.toString (GaloisRing.degree gr) ^ ")"
    in
      runProp ("algebra-galois-ring-axioms", 60,
        Prop.forAllGen (gen, show) (fn (gr, (cs1, cs2, cs3)) =>
          let
            val rctx = GaloisRing.ringCtx gr
            val resF = GaloisRing.residueField gr
            fun mk cs = GaloisRing.fromCoeffs (gr, Vector.fromList (List.map z cs))
            val a = mk cs1
            val b = mk cs2
            val c = mk cs3
            val ringOk = checkRingAxioms (rctx, a, b, c)
            val frobAddOk =
              GaloisRing.frobenius (gr, GaloisRing.add (gr, a, b), 1)
              = GaloisRing.add (gr, GaloisRing.frobenius (gr, a, 1), GaloisRing.frobenius (gr, b, 1))
            val frobMulOk =
              GaloisRing.frobenius (gr, GaloisRing.mul (gr, a, b), 1)
              = GaloisRing.mul (gr, GaloisRing.frobenius (gr, a, 1), GaloisRing.frobenius (gr, b, 1))
            val frobOrderOk = GaloisRing.frobenius (gr, a, GaloisRing.degree gr) = a
            val redA = GaloisRing.reduceToResidue (gr, a)
            val redB = GaloisRing.reduceToResidue (gr, b)
            val redHomOk =
              GaloisRing.reduceToResidue (gr, GaloisRing.add (gr, a, b)) = FiniteField.add (resF, redA, redB)
              andalso GaloisRing.reduceToResidue (gr, GaloisRing.mul (gr, a, b)) = FiniteField.mul (resF, redA, redB)
            val teich = GaloisRing.teichmullerLift (gr, redA)
            val qm1 = IntInf.- (FiniteField.order resF, z 1)
            val teichOk =
              GaloisRing.reduceToResidue (gr, teich) = redA
              andalso (if FiniteField.isZero redA then GaloisRing.isZero teich
                       else GaloisRing.pow (gr, teich, qm1) = GaloisRing.one gr)
          in
            Prop.holds (ringOk andalso frobAddOk andalso frobMulOk andalso frobOrderOk
                        andalso redHomOk andalso teichOk)
          end))
    end

  (* Law 8: ValRing Z_(p) Euclidean and ultrametric laws *)
  fun lawValRingEuclidean () =
    let
      val primes = Vector.fromList [2, 3, 5, 7]
      val gen = Gen.pair (
        Gen.elements primes,
        Gen.pair (
          Gen.pair (Gen.intRange (~200, 200), Gen.intRange (1, 40)),
          Gen.pair (Gen.intRange (~200, 200), Gen.intRange (1, 40))
        )
      )
      fun show (p, ((n1, d1), (n2, d2))) =
        "p=" ^ Int.toString p ^ " " ^ Int.toString n1 ^ "/" ^ Int.toString d1
        ^ " , " ^ Int.toString n2 ^ "/" ^ Int.toString d2
      fun stripP (d, p) =
        if d mod p = 0 then stripP (d div p, p) else d
    in
      runProp ("algebra-valring-euclidean", 80,
        Prop.forAllGen (gen, show) (fn (pInt, ((n1, d1), (n2, d2))) =>
          let
            val vr = ValRing.ratInit (z pInt)
            val ectx = ValRing.ratEuclideanCtx vr
            val rctx = #ring ectx
            val a = ValRing.ratEmbed (vr, R.make (z n1, z (stripP (d1, pInt))))
            val b = ValRing.ratEmbed (vr, R.make (z n2, z (stripP (d2, pInt))))
            val va = ValRing.ratValuation (vr, a)
            val vb = ValRing.ratValuation (vr, b)
            val vSum = ValRing.ratValuation (vr, #add rctx (a, b))
            val vProd = ValRing.ratValuation (vr, #mul rctx (a, b))
            val ultraOk =
              case (va, vb, vSum) of
                (SOME x, SOME y, SOME s) => s >= Int.min (x, y)
              | _ => true
            val prodValOk =
              case (va, vb, vProd) of
                (SOME x, SOME y, SOME pr) => pr = x + y
              | (NONE, _, NONE) => true
              | (_, NONE, NONE) => true
              | _ => false
            val divRemOk =
              if #isZero rctx b then true
              else
                let
                  val (qv, rv) = ValRing.ratDivRem (vr, a, b)
                  val idOk = #equal rctx (#add rctx (#mul rctx (qv, b), rv), a)
                  val normOk =
                    case (ValRing.ratValuation (vr, rv), vb) of
                      (NONE, _) => true
                    | (SOME vrR, SOME vrB) => vrR < vrB
                    | _ => false
                in
                  idOk andalso normOk
                end
            val {g, u, v} = #gcdExt ectx (a, b)
            val bezOk =
              #equal rctx (#add rctx (#mul rctx (u, a), #mul rctx (v, b)), g)
              andalso #equal rctx (g, #gcd ectx (a, b))
          in
            Prop.holds (ultraOk andalso prodValOk andalso divRemOk andalso bezOk)
          end))
    end

  (* Law 9: NearField right-distributivity and multiplicative group laws *)
  fun lawNearFieldAxioms () =
    let
      val nfs = Vector.fromList [
        NearField.dickson (z 3, 2),
        NearField.dickson (z 5, 2),
        NearField.zassenhaus 1,
        NearField.zassenhaus 2,
        NearField.zassenhaus 3,
        NearField.zassenhaus 4
      ]
      val elemsVec = Vector.map (fn nf => (nf, Vector.fromList (NearField.elements nf))) nfs
      val gen = Gen.pair (
        Gen.intRange (0, Vector.length elemsVec - 1),
        Gen.triple (Gen.intRange (0, 1000), Gen.intRange (0, 1000), Gen.intRange (0, 1000))
      )
      fun show (idx, (i, j, k)) =
        "nf#" ^ Int.toString idx ^ " (" ^ Int.toString i ^ "," ^ Int.toString j ^ "," ^ Int.toString k ^ ")"
    in
      runProp ("algebra-nearfield-axioms", 80,
        Prop.forAllGen (gen, show) (fn (idx, (i, j, k)) =>
          let
            val (nf, ev) = Vector.sub (elemsVec, idx)
            val n = Vector.length ev
            val a = Vector.sub (ev, i mod n)
            val b = Vector.sub (ev, j mod n)
            val c = Vector.sub (ev, k mod n)
            val z0 = NearField.zero nf
            val o1 = NearField.one nf
            val addComm = NearField.add (nf, a, b) = NearField.add (nf, b, a)
            val addAssoc =
              NearField.add (nf, NearField.add (nf, a, b), c)
              = NearField.add (nf, a, NearField.add (nf, b, c))
            val rightDistrib =
              NearField.mul (nf, NearField.add (nf, a, b), c)
              = NearField.add (nf, NearField.mul (nf, a, c), NearField.mul (nf, b, c))
            val mulAssoc =
              NearField.mul (nf, NearField.mul (nf, a, b), c)
              = NearField.mul (nf, a, NearField.mul (nf, b, c))
            val mulId =
              NearField.mul (nf, a, o1) = a andalso NearField.mul (nf, o1, a) = a
            val invOk =
              a = z0 orelse
              (NearField.mul (nf, a, NearField.inv (nf, a)) = o1
               andalso NearField.mul (nf, NearField.inv (nf, a), a) = o1)
          in
            Prop.holds (addComm andalso addAssoc andalso rightDistrib andalso mulAssoc andalso mulId andalso invOk)
          end))
    end

  val tests =
    Test.describe "math/algebra/props"
      [Test.it "law-zn-zp-axioms" lawZnAndPrimeFieldAxioms,
       Test.it "law-fq-q-axioms" lawFiniteAndRatFieldAxioms,
       Test.it "law-perm-axioms" lawPermGroupAxioms,
       Test.it "law-group-lagrange" lawGroupLagrange,
       Test.it "law-ff-fermat" lawFiniteFieldFermat,
       Test.it "law-stirling-orthogonality" lawStirlingOrthogonality,
       Test.it "law-int-bezout" lawIntBezout,
       Test.it "law-galois-ring-axioms" lawGaloisRingAxioms,
       Test.it "law-valring-euclidean" lawValRingEuclidean,
       Test.it "law-nearfield-axioms" lawNearFieldAxioms]
end

structure AlgebraPropsTestsMain =
  Main (struct val name = "math/algebra/props" val tests = AlgebraPropsTests.tests end)
val () = AlgebraPropsTestsMain.main ()
