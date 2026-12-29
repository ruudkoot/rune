(* libraries: test/unit rational random math/algebra *)
(* Pillar 0 (P0.M4) black-box acceptance tests for new lib/math/algebra v2 structures:
   GaloisRing, AlgClosure (immutable D5 splitting), ValRing, and NearField
   (Dickson nearfields + all 7 exceptional Zassenhaus nearfields). *)

structure AlgebraV2StructuresTest =
struct
  structure R = Rational

  fun z (n : int) : IntInf.int = IntInf.fromInt n

  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun zVec (xs : int list) : IntInf.int vector = Vector.fromList (List.map z xs)

  fun qVec (xs : (int * int) list) : R.t vector = Vector.fromList (List.map q xs)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun vecEq (eqElem : 'a * 'a -> bool) (a : 'a vector, b : 'a vector) : bool =
    let
      val na = Vector.length a
    in
      na = Vector.length b andalso
      let
        fun go i =
          if i >= na then true
          else eqElem (Vector.sub (a, i), Vector.sub (b, i)) andalso go (i + 1)
      in
        go 0
      end
    end

  fun qVecEq (a : R.t vector, b : R.t vector) : bool =
    vecEq (fn (x, y) => R.compare (x, y) = EQUAL) (a, b)

  fun qVecShow (v : R.t vector) : string =
    "[" ^ String.concatWith ", "
      (List.tabulate (Vector.length v, fn i => R.toString (Vector.sub (v, i)))) ^ "]"

  fun powIntInf (b : IntInf.int, e : int) : IntInf.int =
    if e <= 0 then z 1 else IntInf.* (b, powIntInf (b, e - 1))

  (* ---- 1. GaloisRing ---- *)
  fun testGaloisRing () =
    let
      fun verifyGaloisRing (tag : string, pInt : int, k : int, rDeg : int) : unit =
        let
          val p = z pInt
          val pk = powIntInf (p, k)
          val ord = powIntInf (pk, rDeg)
          val gr = GaloisRing.init (p, k, rDeg)
          val resF = GaloisRing.residueField gr
          val g = GaloisRing.gen gr
          val u = GaloisRing.add (gr, g, GaloisRing.one gr)
          val nonUnit = GaloisRing.ofInt (gr, p)
          val nonUnitG = GaloisRing.mul (gr, nonUnit, u)
          val qRes = FiniteField.order resF
          val qResM1 = IntInf.- (qRes, z 1)
          val rctx = GaloisRing.ringCtx gr
        in
          Expect.eq IntInf.toString (tag ^ "-prime", p, fn () => GaloisRing.prime gr);
          Expect.eq Int.toString (tag ^ "-precision", k, fn () => GaloisRing.precision gr);
          Expect.eq Int.toString (tag ^ "-degree", rDeg, fn () => GaloisRing.degree gr);
          Expect.eq IntInf.toString (tag ^ "-order", ord, fn () => GaloisRing.order gr);
          Expect.eq Int.toString (tag ^ "-modPoly-deg", rDeg + 1,
            fn () => Vector.length (GaloisRing.modulusPoly gr));
          Expect.eq IntInf.toString (tag ^ "-resField-order", qRes,
            fn () => FiniteField.order resF);

          (* Arithmetic, unit inverses, pow, valuations *)
          Expect.that (tag ^ "-zero-one",
            GaloisRing.isZero (GaloisRing.zero gr)
            andalso not (GaloisRing.isZero (GaloisRing.one gr))
            andalso GaloisRing.isUnit (gr, GaloisRing.one gr)
            andalso not (GaloisRing.isUnit (gr, GaloisRing.zero gr))
            andalso GaloisRing.fromCoeffs (gr, GaloisRing.toCoeffs (gr, u)) = u);
          Expect.that (tag ^ "-u-is-unit-inv",
            GaloisRing.isUnit (gr, u)
            andalso
            (case GaloisRing.invOpt (gr, u) of
               NONE => false
             | SOME uInv =>
                 GaloisRing.mul (gr, u, uInv) = GaloisRing.one gr
                 andalso GaloisRing.mul (gr, uInv, u) = GaloisRing.one gr
                 andalso GaloisRing.pow (gr, u, z ~2) = GaloisRing.mul (gr, uInv, uInv)));
          Expect.that (tag ^ "-nonunit-inv-none",
            not (GaloisRing.isUnit (gr, nonUnit))
            andalso GaloisRing.invOpt (gr, nonUnit) = NONE
            andalso not (GaloisRing.isUnit (gr, nonUnitG))
            andalso GaloisRing.invOpt (gr, nonUnitG) = NONE);
          expectMathError (tag ^ "-pow-neg-nonunit", MathError.DivByZero,
            fn () => GaloisRing.pow (gr, nonUnit, z ~1));
          Expect.that (tag ^ "-valuations",
            GaloisRing.valuation (gr, GaloisRing.zero gr) = NONE
            andalso GaloisRing.valuation (gr, u) = SOME 0
            andalso GaloisRing.valuation (gr, nonUnit) = SOME 1
            andalso GaloisRing.valuation (gr, nonUnitG) = SOME 1
            andalso (if k >= 3 then GaloisRing.valuation (gr, GaloisRing.mul (gr, nonUnit, nonUnit)) = SOME 2
                     else GaloisRing.valuation (gr, GaloisRing.mul (gr, nonUnit, nonUnit)) = NONE));

          (* Teichmuller lift: t^(p^r - 1) = 1 for nonzero y, 0 for 0, and reduces to y *)
          let
            val yZero = FiniteField.zero resF
            val yGen = FiniteField.gen resF
            val yMix = FiniteField.add (resF, yGen, FiniteField.one resF)
            val tZero = GaloisRing.teichmullerLift (gr, yZero)
            val tGen = GaloisRing.teichmullerLift (gr, yGen)
            val tMix = GaloisRing.teichmullerLift (gr, yMix)
          in
            Expect.that (tag ^ "-teichmuller-zero",
              GaloisRing.isZero tZero
              andalso GaloisRing.reduceToResidue (gr, tZero) = yZero);
            Expect.that (tag ^ "-teichmuller-gen",
              GaloisRing.reduceToResidue (gr, tGen) = yGen
              andalso GaloisRing.pow (gr, tGen, qResM1) = GaloisRing.one gr);
            Expect.that (tag ^ "-teichmuller-mix",
              GaloisRing.reduceToResidue (gr, tMix) = yMix
              andalso (if FiniteField.isZero yMix then GaloisRing.isZero tMix
                       else GaloisRing.pow (gr, tMix, qResM1) = GaloisRing.one gr));
            (* On Teichmuller elements, Frobenius is exact p-th power! *)
            Expect.that (tag ^ "-teichmuller-frob-is-pth-power",
              GaloisRing.frobenius (gr, tGen, 1) = GaloisRing.pow (gr, tGen, p))
          end;

          (* Frobenius automorphism: ring hom, order r, negative exponents, matches F_{p^r} mod p *)
          let
            val a = GaloisRing.add (gr, GaloisRing.mul (gr, GaloisRing.ofInt (gr, z 3), g), GaloisRing.one gr)
            val b = GaloisRing.add (gr, GaloisRing.mul (gr, g, g), GaloisRing.ofInt (gr, p))
            val fa = GaloisRing.frobenius (gr, a, 1)
            val fb = GaloisRing.frobenius (gr, b, 1)
          in
            Expect.that (tag ^ "-frobenius-hom",
              GaloisRing.frobenius (gr, GaloisRing.add (gr, a, b), 1) = GaloisRing.add (gr, fa, fb)
              andalso GaloisRing.frobenius (gr, GaloisRing.mul (gr, a, b), 1) = GaloisRing.mul (gr, fa, fb)
              andalso GaloisRing.frobenius (gr, a, 0) = a
              andalso GaloisRing.frobenius (gr, a, rDeg) = a
              andalso GaloisRing.frobenius (gr, a, ~1) = GaloisRing.frobenius (gr, a, rDeg - 1)
              andalso GaloisRing.reduceToResidue (gr, fa)
                      = FiniteField.frobenius (resF, GaloisRing.reduceToResidue (gr, a), 1));

            (* Trace and norm: trace additive, norm multiplicative, agree mod p with FiniteField *)
            let
              val trA = GaloisRing.trace (gr, a)
              val trB = GaloisRing.trace (gr, b)
              val trAB = GaloisRing.trace (gr, GaloisRing.add (gr, a, b))
              val nmA = GaloisRing.norm (gr, a)
              val nmB = GaloisRing.norm (gr, b)
              val nmAB = GaloisRing.norm (gr, GaloisRing.mul (gr, a, b))
            in
              Expect.that (tag ^ "-trace-laws",
                trAB = IntInf.mod (IntInf.+ (trA, trB), pk)
                andalso IntInf.mod (trA, p) = FiniteField.trace (resF, GaloisRing.reduceToResidue (gr, a))
                andalso GaloisRing.trace (gr, GaloisRing.one gr) = IntInf.mod (z rDeg, pk));
              Expect.that (tag ^ "-norm-laws",
                nmAB = IntInf.mod (IntInf.* (nmA, nmB), pk)
                andalso IntInf.mod (nmA, p) = FiniteField.norm (resF, GaloisRing.reduceToResidue (gr, a))
                andalso GaloisRing.norm (gr, GaloisRing.one gr) = z 1
                andalso GaloisRing.norm (gr, GaloisRing.zero gr) = z 0)
            end;

            (* Residue-field reduction homomorphism *)
            Expect.that (tag ^ "-residue-hom",
              GaloisRing.reduceToResidue (gr, GaloisRing.add (gr, a, b))
              = FiniteField.add (resF, GaloisRing.reduceToResidue (gr, a), GaloisRing.reduceToResidue (gr, b))
              andalso GaloisRing.reduceToResidue (gr, GaloisRing.mul (gr, a, b))
              = FiniteField.mul (resF, GaloisRing.reduceToResidue (gr, a), GaloisRing.reduceToResidue (gr, b))
              andalso GaloisRing.reduceToResidue (gr, GaloisRing.one gr) = FiniteField.one resF);

            (* ringCtx and toString *)
            Expect.eq IntInf.toString (tag ^ "-ringCtx-char", pk, fn () => #characteristic rctx);
            Expect.that (tag ^ "-ringCtx-ops",
              #isCommutative rctx
              andalso #equal rctx (RingCtx.pow rctx (u, z ~1), Option.valOf (GaloisRing.invOpt (gr, u)))
              andalso #equal rctx (#sub rctx (a, b), GaloisRing.sub (gr, a, b))
              andalso #equal rctx (#neg rctx a, GaloisRing.neg (gr, a))
              andalso String.size (GaloisRing.toString (gr, "t", a)) > 0)
          end
        end
    in
      verifyGaloisRing ("GR(4,2)", 2, 2, 2);
      verifyGaloisRing ("GR(4,3)", 2, 2, 3);
      verifyGaloisRing ("GR(9,2)", 3, 2, 2);
      verifyGaloisRing ("GR(8,2)", 2, 3, 2);

      (* k = 1 degenerates to F_{p^r}; custom fromPoly; error cases *)
      let
        val grF8 = GaloisRing.init (z 2, 1, 3)
        val grCustom = GaloisRing.fromPoly (z 3, 2, zVec [1, 0, 1]) (* (Z/9Z)[t]/(t^2 + 1) *)
        val t = GaloisRing.gen grCustom
      in
        Expect.eq IntInf.toString ("GR(2,3)-order", z 8, fn () => GaloisRing.order grF8);
        Expect.that ("GR(2,3)-unit", GaloisRing.isUnit (grF8, GaloisRing.gen grF8));
        Expect.that ("GR-custom-t^2=-1",
          GaloisRing.mul (grCustom, t, t) = GaloisRing.ofInt (grCustom, z 8))
      end;

      expectMathError ("GR-not-prime", MathError.NotPrime, fn () => GaloisRing.init (z 4, 2, 2));
      expectMathError ("GR-k0", MathError.Domain, fn () => GaloisRing.init (z 2, 0, 2));
      expectMathError ("GR-r0", MathError.Domain, fn () => GaloisRing.init (z 2, 2, 0));
      expectMathError ("GR-fromPoly-reducible", MathError.NotIrreducible,
        fn () => GaloisRing.fromPoly (z 3, 2, zVec [2, 0, 1])); (* t^2 - 1 mod 3 *)
      expectMathError ("GR-fromPoly-nonunit-lc", MathError.Domain,
        fn () => GaloisRing.fromPoly (z 2, 2, zVec [1, 1, 2]))
    end

  (* ---- 2. AlgClosure (immutable D5 splitting) ---- *)
  fun testAlgClosure () =
    let
      val qCtx = RingCtx.ratFieldCtx
      val bdg = MathBudget.default

      fun evalEltPoly (ac : 'k AlgClosure.closure, poly : 'k AlgClosure.elt vector, x : 'k AlgClosure.elt) : 'k AlgClosure.elt =
        let
          fun go (i, acc) =
            if i < 0 then acc
            else go (i - 1, AlgClosure.add (ac, AlgClosure.mul (ac, acc, x), Vector.sub (poly, i)))
        in
          go (Vector.length poly - 1, AlgClosure.zero ac)
        end

      fun qPoly (ac : R.t AlgClosure.closure, cs : (int * int) list) : R.t AlgClosure.elt vector =
        Vector.fromList (List.map (fn p => AlgClosure.fromBase (ac, q p)) cs)

      val ac0 = AlgClosure.init (bdg, qCtx)
      val (ac1, s2) = AlgClosure.adjoinRoot (ac0, qPoly (ac0, [(~2, 1), (0, 1), (1, 1)])) (* x^2 - 2 *)
      val (ac2, s3) = AlgClosure.adjoinRoot (ac1, qPoly (ac1, [(~3, 1), (0, 1), (1, 1)])) (* x^2 - 3 *)
      val s2PlusS3 = AlgClosure.add (ac2, s2, s3)
    in
      (* Basic inspection and errors *)
      Expect.eq Int.toString ("AC-init-numVars", 0, fn () => AlgClosure.numVars ac0);
      Expect.eq (fn s => s) ("AC-baseField-name", "Q", fn () => #name (#ring (AlgClosure.baseField ac0)));
      expectMathError ("AC-adjoin-const", MathError.Domain,
        fn () => AlgClosure.adjoinRoot (ac0, qPoly (ac0, [(5, 1)])));
      expectMathError ("AC-roots-zero", MathError.Domain,
        fn () => AlgClosure.roots (ac0, Vector.fromList []));
      expectMathError ("AC-inv-zero", MathError.DivByZero,
        fn () => AlgClosure.inv (ac0, AlgClosure.zero ac0));

      (* Arithmetic, equality, Resolved inverse in Q(sqrt(2), sqrt(3)) *)
      let
        val (ac2a, eqSq2) = AlgClosure.equal (ac2, AlgClosure.mul (ac2, s2, s2), AlgClosure.fromBase (ac2, q (2, 1)))
        val (ac2b, eqSq3) = AlgClosure.equal (ac2a, AlgClosure.mul (ac2a, s3, s3), AlgClosure.fromBase (ac2a, q (3, 1)))
        val (ac2c, nzSum) = AlgClosure.isZero (ac2b, s2PlusS3)
      in
        Expect.that ("AC-s2^2=2-and-s3^2=3", eqSq2 andalso eqSq3 andalso not nzSum);
        case AlgClosure.inv (ac2c, s2PlusS3) of
          AlgClosure.Resolved (acInv, invSum) =>
            let
              val prod = AlgClosure.mul (acInv, s2PlusS3, invSum)
              val (_, isOne) = AlgClosure.equal (acInv, prod, AlgClosure.one acInv)
              (* 1 / (sqrt(2) + sqrt(3)) = sqrt(3) - sqrt(2) *)
              val expectedInv = AlgClosure.sub (acInv, s3, s2)
              val (_, matchesExact) = AlgClosure.equal (acInv, invSum, expectedInv)
            in
              Expect.that ("AC-inv-Resolved-exact", isOne andalso matchesExact)
            end
        | AlgClosure.Split _ => Expect.fail "1/(sqrt(2) + sqrt(3)) should resolve without splitting"
      end;

      (* minPoly, absDegree, conjugates for sqrt(2) + sqrt(3): x^4 - 10x^2 + 1 *)
      let
        val (acMp, mp) = AlgClosure.minPoly (ac2, s2PlusS3)
        val (acDeg, deg4) = AlgClosure.absDegree (acMp, s2PlusS3)
        val (_, deg2) = AlgClosure.absDegree (acDeg, s2)
        val (_, deg1) = AlgClosure.absDegree (acDeg, AlgClosure.fromBase (acDeg, q (7, 3)))
        val (acConj, conjs) = AlgClosure.conjugates (acDeg, s2PlusS3)
        val sumConjs = List.foldl (fn (c, acc) => AlgClosure.add (acConj, acc, c)) (AlgClosure.zero acConj) conjs
        val prodConjs = List.foldl (fn (c, acc) => AlgClosure.mul (acConj, acc, c)) (AlgClosure.one acConj) conjs
        val (_, sumIs0) = AlgClosure.isZero (acConj, sumConjs)
        val (_, prodIs1) = AlgClosure.equal (acConj, prodConjs, AlgClosure.one acConj)
        val mpElt = Vector.map (fn c => AlgClosure.fromBase (acConj, c)) mp
        val allAnnihilated =
          List.all
            (fn rt => #2 (AlgClosure.isZero (acConj, evalEltPoly (acConj, mpElt, rt))))
            conjs
      in
        Expect.equal (qVecEq, qVecShow) ("AC-minPoly(s2+s3)",
          qVec [(1, 1), (0, 1), (~10, 1), (0, 1), (1, 1)], fn () => mp);
        Expect.eq Int.toString ("AC-absDegree(s2+s3)", 4, fn () => deg4);
        Expect.eq Int.toString ("AC-absDegree(s2)", 2, fn () => deg2);
        Expect.eq Int.toString ("AC-absDegree(7/3)", 1, fn () => deg1);
        Expect.eq Int.toString ("AC-conjugates-count", 4, fn () => List.length conjs);
        Expect.that ("AC-conjugates-vieta-and-roots",
          sumIs0 andalso prodIs1 andalso allAnnihilated)
      end;

      (* simplify & prune on Q(sqrt(2), sqrt(3)) *)
      let
        val acSimp = AlgClosure.simplify ac2
        val acPruned = AlgClosure.prune acSimp
        val (_, s2SqOk) =
          AlgClosure.equal (acPruned, AlgClosure.mul (acPruned, s2, s2), AlgClosure.fromBase (acPruned, q (2, 1)))
        val (_, s3SqOk) =
          AlgClosure.equal (acPruned, AlgClosure.mul (acPruned, s3, s3), AlgClosure.fromBase (acPruned, q (3, 1)))
        val (_, mpSimp) = AlgClosure.minPoly (acPruned, s2PlusS3)
      in
        Expect.eq Int.toString ("AC-simplify-collapses-to-1-var", 1, fn () => AlgClosure.numVars acSimp);
        Expect.eq Int.toString ("AC-prune-numVars", 1, fn () => AlgClosure.numVars acPruned);
        Expect.that ("AC-simplify-preserves-relations",
          s2SqOk andalso s3SqOk
          andalso qVecEq (mpSimp, qVec [(1, 1), (0, 1), (~10, 1), (0, 1), (1, 1)])
          andalso String.size (AlgClosure.toString (acPruned, s2PlusS3)) > 0)
      end;

      (* roots over Q: reducible (x^2 - 1), (x^2 - 2)(x^2 - 3), and repeated roots (x^2 - 2)^2 *)
      let
        (* x^2 - 1 *)
        val pX2m1 = qPoly (ac0, [(~1, 1), (0, 1), (1, 1)])
        val (acR1, rts1) = AlgClosure.roots (ac0, pX2m1)
        (* (x^2 - 2)(x^2 - 3) = x^4 - 5x^2 + 6 *)
        val pBiq = qPoly (ac0, [(6, 1), (0, 1), (~5, 1), (0, 1), (1, 1)])
        val (acR2, rts2) = AlgClosure.roots (ac0, pBiq)
        (* (x^2 - 2)^2 = x^4 - 4x^2 + 4 *)
        val pRep = qPoly (ac0, [(4, 1), (0, 1), (~4, 1), (0, 1), (1, 1)])
        val (acR3, rts3) = AlgClosure.roots (ac0, pRep)
        val totalMult2 = List.foldl (fn ((_, m), acc) => acc + m) 0 rts2
        val totalMult3 = List.foldl (fn ((_, m), acc) => acc + m) 0 rts3
      in
        Expect.eq Int.toString ("AC-roots(x^2-1)-count", 2, fn () => List.length rts1);
        Expect.that ("AC-roots(x^2-1)-satisfy",
          List.all (fn (rt, m) => m = 1 andalso #2 (AlgClosure.isZero (acR1, evalEltPoly (acR1, pX2m1, rt)))) rts1);
        Expect.eq Int.toString ("AC-roots(biq)-total-mult", 4, fn () => totalMult2);
        Expect.that ("AC-roots(biq)-satisfy",
          List.all (fn (rt, m) => m = 1 andalso #2 (AlgClosure.isZero (acR2, evalEltPoly (acR2, pBiq, rt)))) rts2);
        Expect.eq Int.toString ("AC-roots(rep)-distinct", 2, fn () => List.length rts3);
        Expect.eq Int.toString ("AC-roots(rep)-total-mult", 4, fn () => totalMult3);
        Expect.that ("AC-roots(rep)-mult2",
          List.all (fn (rt, m) => m = 2 andalso #2 (AlgClosure.isZero (acR3, evalEltPoly (acR3, pRep, rt)))) rts3)
      end;

      (* D5 zero-divisor splitting:
         (a) reducible over Q(sqrt(2)): adjoin beta with y^2 - 2 = 0 -> (beta - s2)(beta + s2) = 0,
             so inv(beta - s2) MUST return Split!
         (b) reducible polynomial over Q(sqrt(2)) with non-base coeffs:
             (y - s2)(y - (s2 + 1)) = y^2 - (2*s2 + 1)*y + (2 + s2) -> inv(y - s2) MUST return Split!
         (c) reducible x^2 - 1 and (x^2 - 2)(x^2 - 3) with adjoinRoot resolve cleanly to valid roots! *)
      let
        (* Case (a): second copy of sqrt(2) *)
        val (acDup, beta) = AlgClosure.adjoinRoot (ac1, qPoly (ac1, [(~2, 1), (0, 1), (1, 1)]))
        val diff = AlgClosure.sub (acDup, beta, s2)
        val sumB = AlgClosure.add (acDup, beta, s2)
        val (_, prodIsZero) = AlgClosure.isZero (acDup, AlgClosure.mul (acDup, diff, sumB))

        (* Case (b): (y - s2)(y - (s2 + 1)) = (2 + s2) + (-2*s2 - 1)*y + y^2 *)
        val s2Plus1 = AlgClosure.add (ac1, s2, AlgClosure.one ac1)
        val c0 = AlgClosure.mul (ac1, s2, s2Plus1)
        val c1 = AlgClosure.neg (ac1, AlgClosure.add (ac1, s2, s2Plus1))
        val redPolyOverExt = Vector.fromList [c0, c1, AlgClosure.one ac1]
        val (acExtRed, gamma) = AlgClosure.adjoinRoot (ac1, redPolyOverExt)
        val diffGamma = AlgClosure.sub (acExtRed, gamma, s2)

        (* Case (c): adjoinRoot on reducible base polynomials x^2 - 1 and (x^2 - 2)(x^2 - 3) *)
        val (acX2m1, rX2m1) = AlgClosure.adjoinRoot (ac0, qPoly (ac0, [(~1, 1), (0, 1), (1, 1)]))
        val (acBiqA, rBiqA) = AlgClosure.adjoinRoot (ac0, qPoly (ac0, [(6, 1), (0, 1), (~5, 1), (0, 1), (1, 1)]))
      in
        Expect.that ("AC-D5-zero-divisor-product-zero", prodIsZero);
        (case AlgClosure.inv (acDup, diff) of
           AlgClosure.Split branches =>
             Expect.that ("AC-D5-split-dup-sqrt2-branches",
               not (List.null branches)
               andalso List.all
                 (fn (acB, invDiff) =>
                   #2 (AlgClosure.equal (acB, AlgClosure.mul (acB, diff, invDiff), AlgClosure.one acB))
                   andalso #2 (AlgClosure.equal (acB, beta, AlgClosure.neg (acB, s2))))
                 branches)
         | AlgClosure.Resolved _ => Expect.fail "inv(beta - s2) must Split on zero divisor");

        (case AlgClosure.inv (acExtRed, diffGamma) of
           AlgClosure.Split branches =>
             Expect.that ("AC-D5-split-reducible-over-ext",
               not (List.null branches)
               andalso List.all
                 (fn (acB, invG) =>
                   #2 (AlgClosure.equal (acB, AlgClosure.mul (acB, diffGamma, invG), AlgClosure.one acB))
                   andalso #2 (AlgClosure.equal (acB, gamma, s2Plus1)))
                 branches)
         | AlgClosure.Resolved _ => Expect.fail "inv(gamma - s2) must Split on reducible modulus");

        Expect.that ("AC-adjoin-reducible-x2-1",
          #2 (AlgClosure.isZero (acX2m1, evalEltPoly (acX2m1, qPoly (acX2m1, [(~1, 1), (0, 1), (1, 1)]), rX2m1))));
        Expect.that ("AC-adjoin-reducible-biq",
          #2 (AlgClosure.isZero (acBiqA, evalEltPoly (acBiqA, qPoly (acBiqA, [(6, 1), (0, 1), (~5, 1), (0, 1), (1, 1)]), rBiqA))));

        (* 100% immutability verification: earlier snapshots ac0, ac1, ac2 are completely unaffected! *)
        Expect.eq Int.toString ("AC-immutable-ac0-numVars", 0, fn () => AlgClosure.numVars ac0);
        Expect.eq Int.toString ("AC-immutable-ac1-numVars", 1, fn () => AlgClosure.numVars ac1);
        Expect.eq Int.toString ("AC-immutable-ac2-numVars", 2, fn () => AlgClosure.numVars ac2);
        Expect.eq Int.toString ("AC-immutable-acDup-numVars", 2, fn () => AlgClosure.numVars acDup);
        Expect.that ("AC-immutable-acDup-still-splits",
          case AlgClosure.inv (acDup, diff) of AlgClosure.Split (_ :: _) => true | _ => false)
      end;

      (* Positive characteristic: F_2 and F_5 *)
      let
        val f2Ctx = #field RingCtx.gf2FiniteFieldCtx
        val acF2 = AlgClosure.init (bdg, f2Ctx)
        (* x^3 + x + 1 irreducible over F_2 -> 3 distinct roots *)
        val pF2 = Vector.fromList [AlgClosure.one acF2, AlgClosure.one acF2, AlgClosure.zero acF2, AlgClosure.one acF2]
        val (acF2Split, rtsF2) = AlgClosure.roots (acF2, pF2)
        (* Inseparable x^2 + 1 = (x + 1)^2 over F_2 *)
        val pF2Insep = Vector.fromList [AlgClosure.one acF2, AlgClosure.zero acF2, AlgClosure.one acF2]
        val (acF2Insep, rtsF2Insep) = AlgClosure.roots (acF2, pF2Insep)

        val f5Field = FiniteField.fieldCtx (FiniteField.init (z 5, 1))
        val acF5 = AlgClosure.init (bdg, f5Field)
        fun f5c n = AlgClosure.fromBase (acF5, #fromInt (#ring f5Field) (z n))
        (* x^2 - 2 irreducible over F_5; (x^2 - 2)(x - 1) = x^3 - x^2 - 2x + 2 *)
        val pF5 = Vector.fromList [f5c 2, f5c 3, f5c 4, f5c 1]
        val (acF5Split, rtsF5) = AlgClosure.roots (acF5, pF5)

        val f3Field = FiniteField.fieldCtx (FiniteField.init (z 3, 1))
        val acF3 = AlgClosure.init (bdg, f3Field)
        fun f3c n = AlgClosure.fromBase (acF3, #fromInt (#ring f3Field) (z n))
        (* x^2 + 1 irreducible over F_3 *)
        val pF3 = Vector.fromList [f3c 1, f3c 0, f3c 1]
        val (acF3i, i3) = AlgClosure.adjoinRoot (acF3, pF3)
        val (acF3Deg, degF3) = AlgClosure.absDegree (acF3i, i3)
      in
        Expect.eq Int.toString ("AC-F2-cubic-roots", 3, fn () => List.length rtsF2);
        Expect.that ("AC-F2-cubic-satisfy",
          List.all (fn (rt, m) => m = 1 andalso #2 (AlgClosure.isZero (acF2Split, evalEltPoly (acF2Split, pF2, rt)))) rtsF2);
        Expect.that ("AC-F2-inseparable-mult2",
          case rtsF2Insep of
            [(rt, 2)] => #2 (AlgClosure.equal (acF2Insep, rt, AlgClosure.one acF2Insep))
          | _ => false);
        Expect.eq Int.toString ("AC-F5-roots", 3, fn () => List.length rtsF5);
        Expect.that ("AC-F5-satisfy",
          List.all (fn (rt, m) => m = 1 andalso #2 (AlgClosure.isZero (acF5Split, evalEltPoly (acF5Split, pF5, rt)))) rtsF5);
        Expect.eq Int.toString ("AC-F3-i-absDegree", 2, fn () => degF3);
        Expect.that ("AC-F3-i-inv-Resolved",
          case AlgClosure.inv (acF3Deg, AlgClosure.add (acF3Deg, i3, AlgClosure.one acF3Deg)) of
            AlgClosure.Resolved (acInv, v) =>
              #2 (AlgClosure.equal (acInv, AlgClosure.mul (acInv, AlgClosure.add (acInv, i3, AlgClosure.one acInv), v), AlgClosure.one acInv))
          | AlgClosure.Split _ => false);
        Expect.eq Int.toString ("AC-F2-immutable-init", 0, fn () => AlgClosure.numVars acF2)
      end
    end

  (* ---- 3. ValRing ---- *)
  fun testValRing () =
    let
      (* Z_(2) and Z_(5) *)
      val vr2 = ValRing.ratInit (z 2)
      val vr5 = ValRing.ratInit (z 5)
      val ctx2 = ValRing.ratEuclideanCtx vr2
      val ctx5 = ValRing.ratEuclideanCtx vr5

      fun checkRatEuclidean (tag : string, vr : ValRing.rat_vr, ectx : ValRing.rat_elt RingCtx.euclidean_ctx,
                             a : ValRing.rat_elt, b : ValRing.rat_elt) : unit =
        let
          val rctx = #ring ectx
          val (qv, rv) = ValRing.ratDivRem (vr, a, b)
          val {g, u, v} = #gcdExt ectx (a, b)
          val {unitPart, canonical} = #unitNormal ectx a
        in
          Expect.that (tag ^ "-divRem-law",
            #equal rctx (#add rctx (#mul rctx (qv, b), rv), a)
            andalso
            (case (ValRing.ratValuation (vr, rv), ValRing.ratValuation (vr, b)) of
               (NONE, _) => true
             | (SOME vrR, SOME vrB) => vrR < vrB
             | _ => false));
          Expect.that (tag ^ "-gcdExt-bezout",
            #equal rctx (#add rctx (#mul rctx (u, a), #mul rctx (v, b)), g)
            andalso #equal rctx (g, #gcd ectx (a, b)));
          Expect.that (tag ^ "-unitNormal",
            #equal rctx (#mul rctx (unitPart, canonical), a)
            andalso Option.isSome (#invOpt rctx unitPart))
        end

      (* Function-field valuation rings Q[t]_(t^2 + 1) and Q[t]_(oo) *)
      val qCtx = RingCtx.ratFieldCtx
      val t2Plus1 = qVec [(1, 1), (0, 1), (1, 1)]
      val vrPoly = ValRing.funInitAtPoly (qCtx, t2Plus1)
      val vrInf = ValRing.funInitAtInf qCtx
      val ePoly = ValRing.funEuclideanCtx vrPoly
      val eInf = ValRing.funEuclideanCtx vrInf
      val rPoly = #ring ePoly
      val rInf = #ring eInf

      val oneP = qVec [(1, 1)]
      val tP = qVec [(0, 1), (1, 1)]
      val tPlus1 = qVec [(1, 1), (1, 1)]
      val t2Minus1 = qVec [(~1, 1), (0, 1), (1, 1)]
      val piPoly = ValRing.funUniformizer vrPoly
      val piInf = ValRing.funUniformizer vrInf
    in
      (* Z_(2) and Z_(5) errors and basics *)
      expectMathError ("ValRing.ratInit-4", MathError.NotPrime, fn () => ValRing.ratInit (z 4));
      expectMathError ("ValRing.ratInit-1", MathError.NotPrime, fn () => ValRing.ratInit (z 1));
      Expect.eq IntInf.toString ("Z_(2)-prime", z 2, fn () => ValRing.ratPrime vr2);
      Expect.eq IntInf.toString ("Z_(5)-prime", z 5, fn () => ValRing.ratPrime vr5);
      Expect.that ("Z_(2)-uniformizer",
        ValRing.ratValuation (vr2, ValRing.ratUniformizer vr2) = SOME 1
        andalso R.compare (ValRing.ratToRational (ValRing.ratUniformizer vr2), q (2, 1)) = EQUAL);
      Expect.that ("Z_(5)-uniformizer",
        ValRing.ratValuation (vr5, ValRing.ratUniformizer vr5) = SOME 1
        andalso R.compare (ValRing.ratToRational (ValRing.ratUniformizer vr5), q (5, 1)) = EQUAL);

      expectMathError ("Z_(2)-embed-1/2", MathError.Domain, fn () => ValRing.ratEmbed (vr2, q (1, 2)));
      expectMathError ("Z_(5)-embed-3/10", MathError.Domain, fn () => ValRing.ratEmbed (vr5, q (3, 10)));
      expectMathError ("Z_(2)-divRem-0", MathError.DivByZero,
        fn () => ValRing.ratDivRem (vr2, ValRing.ratEmbed (vr2, q (4, 3)), #zero (#ring ctx2)));

      let
        val a2 = ValRing.ratEmbed (vr2, q (24, 5))   (* v_2 = 3 *)
        val b2 = ValRing.ratEmbed (vr2, q (12, 7))   (* v_2 = 2 *)
        val u2 = ValRing.ratEmbed (vr2, q (3, 5))    (* v_2 = 0, unit *)
        val a5 = ValRing.ratEmbed (vr5, q (75, 4))   (* v_5 = 2 *)
        val b5 = ValRing.ratEmbed (vr5, q (10, 3))   (* v_5 = 1 *)
        val c5 = ValRing.ratEmbed (vr5, q (250, 7))  (* v_5 = 3 *)
      in
        Expect.that ("Z_(2)-valuations",
          ValRing.ratValuation (vr2, #zero (#ring ctx2)) = NONE
          andalso ValRing.ratValuation (vr2, u2) = SOME 0
          andalso ValRing.ratValuation (vr2, b2) = SOME 2
          andalso ValRing.ratValuation (vr2, a2) = SOME 3);
        Expect.that ("Z_(2)-units-exactDiv",
          Option.isSome (#invOpt (#ring ctx2) u2)
          andalso #invOpt (#ring ctx2) b2 = NONE
          andalso Option.isSome (#exactDiv ctx2 (a2, b2))
          andalso #exactDiv ctx2 (b2, a2) = NONE);
        checkRatEuclidean ("Z_(2)-a2-b2", vr2, ctx2, a2, b2);
        checkRatEuclidean ("Z_(2)-b2-a2", vr2, ctx2, b2, a2);
        Expect.that ("Z_(5)-valuations",
          ValRing.ratValuation (vr5, a5) = SOME 2
          andalso ValRing.ratValuation (vr5, b5) = SOME 1
          andalso ValRing.ratValuation (vr5, c5) = SOME 3);
        checkRatEuclidean ("Z_(5)-a5-b5", vr5, ctx5, a5, b5);
        checkRatEuclidean ("Z_(5)-b5-c5", vr5, ctx5, b5, c5);
        Expect.that ("Z_(5)-lcm",
          ValRing.ratValuation (vr5, RingCtx.lcm ctx5 (a5, b5)) = SOME 2)
      end;

      (* Q[t]_(t^2 + 1) *)
      expectMathError ("funInitAtPoly-const", MathError.NotIrreducible,
        fn () => ValRing.funInitAtPoly (qCtx, qVec [(5, 1)]));
      expectMathError ("funInitAtPoly-reducible-t2-1", MathError.NotIrreducible,
        fn () => ValRing.funInitAtPoly (qCtx, t2Minus1));
      expectMathError ("funInitAtPoly-reducible-quartic", MathError.NotIrreducible,
        fn () => ValRing.funInitAtPoly (qCtx, qVec [(2, 1), (0, 1), (3, 1), (0, 1), (1, 1)])); (* (t^2+1)(t^2+2) *)

      let
        val pi2 = #mul rPoly (piPoly, piPoly)
        val unitPoly = (tPlus1, qVec [(2, 1), (1, 1)]) (* (t+1)/(t+2), v = 0 *)
        val el1 = #mul rPoly (piPoly, unitPoly)        (* v = 1 *)
        val el2 = #mul rPoly (pi2, (tP, oneP))         (* v = 2 *)
        val (q12, r12) = #divRem ePoly (el1, el2)
        val (q21, r21) = #divRem ePoly (el2, el1)
        val {g = gP, u = uP, v = vP} = #gcdExt ePoly (el1, el2)
      in
        Expect.that ("Q[t]_(t^2+1)-uniformizer-val",
          ValRing.funValuation (vrPoly, piPoly) = SOME 1
          andalso ValRing.funValuation (vrPoly, #zero rPoly) = NONE
          andalso ValRing.funValuation (vrPoly, unitPoly) = SOME 0
          andalso ValRing.funValuation (vrPoly, el1) = SOME 1
          andalso ValRing.funValuation (vrPoly, el2) = SOME 2);
        expectMathError ("Q[t]_(t^2+1)-neg-val", MathError.Domain,
          fn () => ValRing.funValuation (vrPoly, (oneP, t2Plus1)));
        Expect.that ("Q[t]_(t^2+1)-divRem-1-2",
          #equal rPoly (#add rPoly (#mul rPoly (q12, el2), r12), el1)
          andalso ValRing.funValuation (vrPoly, r12) = SOME 1);
        Expect.that ("Q[t]_(t^2+1)-divRem-2-1",
          #equal rPoly (#add rPoly (#mul rPoly (q21, el1), r21), el2)
          andalso #isZero rPoly r21);
        Expect.that ("Q[t]_(t^2+1)-gcdExt-bezout",
          #equal rPoly (#add rPoly (#mul rPoly (uP, el1), #mul rPoly (vP, el2)), gP)
          andalso #equal rPoly (gP, #gcd ePoly (el1, el2))
          andalso #equal rPoly (gP, piPoly));
        Expect.that ("Q[t]_(t^2+1)-invOpt",
          Option.isSome (#invOpt rPoly unitPoly)
          andalso #invOpt rPoly el1 = NONE)
      end;

      (* Q[t]_(oo) *)
      let
        val unitInf = (tPlus1, qVec [(3, 1), (2, 1)])     (* (t+1)/(2t+3), deg 1 - deg 1 = 0 *)
        val elInf1 = (tPlus1, t2Plus1)                    (* deg 2 - deg 1 = 1 *)
        val elInf3 = (oneP, qVec [(0, 1), (0, 1), (0, 1), (1, 1)]) (* 1/t^3, v_oo = 3 *)
        val (qI, rI) = #divRem eInf (elInf3, elInf1)
        val (qI2, rI2) = #divRem eInf (elInf1, elInf3)
        val {g = gI, u = uI, v = vI} = #gcdExt eInf (elInf1, elInf3)
      in
        Expect.that ("Q[t]_(oo)-uniformizer-val",
          ValRing.funValuation (vrInf, piInf) = SOME 1
          andalso ValRing.funValuation (vrInf, #zero rInf) = NONE
          andalso ValRing.funValuation (vrInf, unitInf) = SOME 0
          andalso ValRing.funValuation (vrInf, elInf1) = SOME 1
          andalso ValRing.funValuation (vrInf, elInf3) = SOME 3);
        expectMathError ("Q[t]_(oo)-neg-val", MathError.Domain,
          fn () => ValRing.funValuation (vrInf, (t2Plus1, tPlus1)));
        Expect.that ("Q[t]_(oo)-divRem-3-1",
          #equal rInf (#add rInf (#mul rInf (qI, elInf1), rI), elInf3)
          andalso #isZero rInf rI);
        Expect.that ("Q[t]_(oo)-divRem-1-3",
          #equal rInf (#add rInf (#mul rInf (qI2, elInf3), rI2), elInf1)
          andalso ValRing.funValuation (vrInf, rI2) = SOME 1);
        Expect.that ("Q[t]_(oo)-gcdExt-bezout",
          #equal rInf (#add rInf (#mul rInf (uI, elInf1), #mul rInf (vI, elInf3)), gI)
          andalso #equal rInf (gI, #gcd eInf (elInf1, elInf3))
          andalso #equal rInf (gI, piInf));
        Expect.that ("Q[t]_(oo)-invOpt-toString",
          Option.isSome (#invOpt rInf unitInf)
          andalso #invOpt rInf elInf1 = NONE
          andalso String.size (#toString rInf elInf1) > 0)
      end
    end

  (* ---- 4. NearField (Dickson + all 7 exceptional Zassenhaus) ---- *)
  fun testNearField () =
    let
      fun verifyExhaustive (tag : string, nf : NearField.t, expectField : bool) : unit =
        let
          val elems = NearField.elements nf
          val z0 = NearField.zero nf
          val o1 = NearField.one nf
          val n = List.length elems
          val ev = Vector.fromList elems
          fun allDistinct i =
            if i >= n then true
            else
              let
                val xi = Vector.sub (ev, i)
                fun checkJ j =
                  if j >= n then true
                  else xi <> Vector.sub (ev, j) andalso checkJ (j + 1)
              in
                checkJ (i + 1) andalso allDistinct (i + 1)
              end
          fun checkUnary i =
            if i >= n then true
            else
              let
                val a = Vector.sub (ev, i)
                val addId = NearField.add (nf, a, z0) = a andalso NearField.add (nf, z0, a) = a
                val addInv = NearField.add (nf, a, NearField.neg (nf, a)) = z0
                             andalso NearField.sub (nf, a, a) = z0
                val mulZero = NearField.mul (nf, a, z0) = z0 andalso NearField.mul (nf, z0, a) = z0
                val mulOne = NearField.mul (nf, a, o1) = a andalso NearField.mul (nf, o1, a) = a
                val mulInv =
                  a = z0 orelse
                  (NearField.mul (nf, a, NearField.inv (nf, a)) = o1
                   andalso NearField.mul (nf, NearField.inv (nf, a), a) = o1)
              in
                addId andalso addInv andalso mulZero andalso mulOne andalso mulInv andalso checkUnary (i + 1)
              end
          val foundLeftFailure = ref false
          fun checkTriples i =
            if i >= n then true
            else
              let
                val a = Vector.sub (ev, i)
                fun loopJ j =
                  if j >= n then true
                  else
                    let
                      val b = Vector.sub (ev, j)
                      val addComm = NearField.add (nf, a, b) = NearField.add (nf, b, a)
                      fun loopK k =
                        if k >= n then true
                        else
                          let
                            val c = Vector.sub (ev, k)
                            val rDist =
                              NearField.mul (nf, NearField.add (nf, a, b), c)
                              = NearField.add (nf, NearField.mul (nf, a, c), NearField.mul (nf, b, c))
                            val mAssoc =
                              NearField.mul (nf, NearField.mul (nf, a, b), c)
                              = NearField.mul (nf, a, NearField.mul (nf, b, c))
                            val lDist =
                              NearField.mul (nf, a, NearField.add (nf, b, c))
                              = NearField.add (nf, NearField.mul (nf, a, b), NearField.mul (nf, a, c))
                            val () = if not lDist then foundLeftFailure := true else ()
                          in
                            rDist andalso mAssoc andalso loopK (k + 1)
                          end
                    in
                      addComm andalso loopK 0 andalso loopJ (j + 1)
                    end
              in
                loopJ 0 andalso checkTriples (i + 1)
              end
        in
          Expect.eq IntInf.toString (tag ^ "-elements-len", NearField.order nf, fn () => z n);
          Expect.that (tag ^ "-elements-distinct", allDistinct 0);
          Expect.that (tag ^ "-unary-axioms", checkUnary 0);
          Expect.that (tag ^ "-exhaustive-right-dist-and-assoc", checkTriples 0);
          Expect.that (tag ^ "-left-dist-flag", (!foundLeftFailure) = (not expectField));
          Expect.that (tag ^ "-isField", NearField.isField nf = expectField)
        end

      fun verifyZassenhaus (idx : int, expectedP : int, expectedOrd : int) : unit =
        let
          val tag = "Zassenhaus(" ^ Int.toString idx ^ ")"
          val nf = NearField.zassenhaus idx
          val z0 = NearField.zero nf
          val o1 = NearField.one nf
          val elems = NearField.elements nf
          val ev = Vector.fromList elems
          val n = Vector.length ev
          val mg = NearField.multGroupCtx nf
          val ordStar = z (expectedOrd - 1)

          (* Verify ALL elements satisfy additive identity/inverse, multiplicative identity/zero, and exact inverse *)
          fun checkAllElems i =
            if i >= n then true
            else
              let
                val a = Vector.sub (ev, i)
                val addOk = NearField.add (nf, a, z0) = a
                            andalso NearField.add (nf, a, NearField.neg (nf, a)) = z0
                val mulOk = NearField.mul (nf, a, z0) = z0
                            andalso NearField.mul (nf, z0, a) = z0
                            andalso NearField.mul (nf, a, o1) = a
                            andalso NearField.mul (nf, o1, a) = a
                val invOk =
                  a = z0 orelse
                  let val ai = NearField.inv (nf, a)
                  in NearField.mul (nf, a, ai) = o1 andalso NearField.mul (nf, ai, a) = o1 end
              in
                addOk andalso mulOk andalso invOk andalso checkAllElems (i + 1)
              end

          (* Deterministic sampled triples for right distributivity, associativity, and left-distributivity failure *)
          fun checkSampled (count : int, rng : Random.gen) : bool =
            if count <= 0 then true
            else
              let
                val (i, rng1) = Random.int (0, n - 1) rng
                val (j, rng2) = Random.int (0, n - 1) rng1
                val (k, rng3) = Random.int (0, n - 1) rng2
                val a = Vector.sub (ev, i)
                val b = Vector.sub (ev, j)
                val c = Vector.sub (ev, k)
                val addComm = NearField.add (nf, a, b) = NearField.add (nf, b, a)
                val addAssoc =
                  NearField.add (nf, NearField.add (nf, a, b), c)
                  = NearField.add (nf, a, NearField.add (nf, b, c))
                val rDist =
                  NearField.mul (nf, NearField.add (nf, a, b), c)
                  = NearField.add (nf, NearField.mul (nf, a, c), NearField.mul (nf, b, c))
                val mAssoc =
                  NearField.mul (nf, NearField.mul (nf, a, b), c)
                  = NearField.mul (nf, a, NearField.mul (nf, b, c))
              in
                addComm andalso addAssoc andalso rDist andalso mAssoc
                andalso checkSampled (count - 1, rng3)
              end

          fun findLeftFail (tries : int, rng : Random.gen) : bool =
            if tries <= 0 then false
            else
              let
                val (i, rng1) = Random.int (1, n - 1) rng
                val (j, rng2) = Random.int (1, n - 1) rng1
                val (k, rng3) = Random.int (1, n - 1) rng2
                val a = Vector.sub (ev, i)
                val b = Vector.sub (ev, j)
                val c = Vector.sub (ev, k)
              in
                if NearField.mul (nf, a, NearField.add (nf, b, c))
                   <> NearField.add (nf, NearField.mul (nf, a, b), NearField.mul (nf, a, c))
                then true
                else findLeftFail (tries - 1, rng3)
              end
        in
          Expect.eq IntInf.toString (tag ^ "-order", z expectedOrd, fn () => NearField.order nf);
          Expect.eq IntInf.toString (tag ^ "-char", z expectedP, fn () => NearField.characteristic nf);
          Expect.eq Int.toString (tag ^ "-elements-count", expectedOrd, fn () => n);
          Expect.that (tag ^ "-not-field", not (NearField.isField nf));
          Expect.eq IntInf.toString (tag ^ "-kernel-order", z expectedP,
            fn () => FiniteField.order (NearField.kernelField nf));
          Expect.that (tag ^ "-all-elements-inverses", checkAllElems 0);
          Expect.that (tag ^ "-right-dist-and-assoc",
            checkSampled (250, Random.fromSeed (Word64.fromInt (1000 + idx))));
          Expect.that (tag ^ "-fails-left-dist",
            findLeftFail (500, Random.fromSeed (Word64.fromInt (2000 + idx))));
          Expect.that (tag ^ "-multGroupCtx",
            not (#isAbelian mg)
            andalso #orderOpt mg = SOME ordStar
            andalso #isIdentity mg (#identity mg)
            andalso
            (case #randomOpt mg of
               NONE => false
             | SOME draw =>
                 let
                   val (g, _) = draw (Random.fromSeed (Word64.fromInt (3000 + idx)))
                 in
                   #isIdentity mg (#pow mg (g, ordStar))
                   andalso #isIdentity mg (#mul mg (g, #inv mg g))
                   andalso String.size (#toString mg g) > 0
                 end))
        end
    in
      (* isDicksonPair valid & invalid *)
      Expect.that ("isDicksonPair-valid",
        NearField.isDicksonPair (z 3, 2)
        andalso NearField.isDicksonPair (z 5, 2)
        andalso NearField.isDicksonPair (z 7, 2)
        andalso NearField.isDicksonPair (z 7, 3)
        andalso NearField.isDicksonPair (z 5, 4)
        andalso NearField.isDicksonPair (z 9, 2)
        andalso NearField.isDicksonPair (z 2, 1)
        andalso NearField.isDicksonPair (z 3, 1));
      Expect.that ("isDicksonPair-invalid",
        not (NearField.isDicksonPair (z 2, 2))
        andalso not (NearField.isDicksonPair (z 3, 4))
        andalso not (NearField.isDicksonPair (z 4, 2))
        andalso not (NearField.isDicksonPair (z 6, 1))
        andalso not (NearField.isDicksonPair (z 3, 0))
        andalso not (NearField.isDicksonPair (z 1, 1)));
      expectMathError ("dickson-invalid-pair", MathError.Domain, fn () => NearField.dickson (z 3, 4));
      expectMathError ("zassenhaus-0", MathError.Domain, fn () => NearField.zassenhaus 0);
      expectMathError ("zassenhaus-8", MathError.Domain, fn () => NearField.zassenhaus 8);

      (* DN(3, 2) of order 9: exhaustive right-nearfield & non-left-distributive + Q_8 multGroup *)
      let
        val dn32 = NearField.dickson (z 3, 2)
        val mg32 = NearField.multGroupCtx dn32
        val nz32 = List.filter (fn x => x <> NearField.zero dn32) (NearField.elements dn32)
        val ord2Cnt = List.length (List.filter (fn x => x <> NearField.one dn32 andalso #isIdentity mg32 (#pow mg32 (x, z 2))) nz32)
        val ord4Cnt = List.length (List.filter (fn x => not (#isIdentity mg32 (#pow mg32 (x, z 2))) andalso #isIdentity mg32 (#pow mg32 (x, z 4))) nz32)
      in
        Expect.eq IntInf.toString ("DN(3,2)-order", z 9, fn () => NearField.order dn32);
        Expect.eq IntInf.toString ("DN(3,2)-char", z 3, fn () => NearField.characteristic dn32);
        Expect.eq IntInf.toString ("DN(3,2)-kernel-order", z 3,
          fn () => FiniteField.order (NearField.kernelField dn32));
        verifyExhaustive ("DN(3,2)", dn32, false);
        expectMathError ("DN(3,2)-inv-0", MathError.DivByZero,
          fn () => NearField.inv (dn32, NearField.zero dn32));
        (* Multiplicative group of DN(3,2) is Q_8: 1 element of order 2, 6 elements of order 4 *)
        Expect.that ("DN(3,2)-multGroup-is-Q8",
          not (#isAbelian mg32)
          andalso #orderOpt mg32 = SOME (z 8)
          andalso ord2Cnt = 1 andalso ord4Cnt = 6)
      end;

      (* DN(5, 1): v = 1 is a genuine field (isField = true, left-distributive) *)
      verifyExhaustive ("DN(5,1)", NearField.dickson (z 5, 1), true);

      (* DN(5, 2) of order 25 *)
      let
        val dn52 = NearField.dickson (z 5, 2)
      in
        Expect.eq IntInf.toString ("DN(5,2)-order", z 25, fn () => NearField.order dn52);
        Expect.eq IntInf.toString ("DN(5,2)-kernel-order", z 5,
          fn () => FiniteField.order (NearField.kernelField dn52));
        Expect.that ("DN(5,2)-not-field", not (NearField.isField dn52))
      end;

      (* All 7 exceptional Zassenhaus nearfields 1..7 *)
      verifyZassenhaus (1, 5, 25);
      verifyZassenhaus (2, 7, 49);
      verifyZassenhaus (3, 11, 121);
      verifyZassenhaus (4, 11, 121);
      verifyZassenhaus (5, 23, 529);
      verifyZassenhaus (6, 29, 841);
      verifyZassenhaus (7, 59, 3481);

      (* Zassenhaus(1) is small enough (order 25) for 100% exhaustive 25^3 verification *)
      verifyExhaustive ("Zassenhaus(1)-exhaustive", NearField.zassenhaus 1, false);

      (* Distinguish the two non-isomorphic Zassenhaus nearfields of order 121 (idx 3 vs idx 4):
         idx 3 has mult group SL(2,3) x C_5 (has elements of order 15);
         idx 4 has mult group SL(2,5) (no elements of order 15). *)
      let
        val z3 = NearField.zassenhaus 3
        val z4 = NearField.zassenhaus 4
        val mg3 = NearField.multGroupCtx z3
        val mg4 = NearField.multGroupCtx z4
        fun hasOrder15 (nf, mg : NearField.elt RingCtx.group_ctx) : bool =
          let val z0 = NearField.zero nf
          in
            List.exists
              (fn x =>
                x <> z0
                andalso #isIdentity mg (#pow mg (x, z 15))
                andalso not (#isIdentity mg (#pow mg (x, z 3)))
                andalso not (#isIdentity mg (#pow mg (x, z 5))))
              (NearField.elements nf)
          end
      in
        Expect.that ("Zassenhaus-3-vs-4-nonisomorphic",
          hasOrder15 (z3, mg3) andalso not (hasOrder15 (z4, mg4)))
      end
    end

  val tests =
    Test.describe "math/algebra/v2_structures"
      [Test.it "galois-ring" testGaloisRing,
       Test.it "alg-closure" testAlgClosure,
       Test.it "val-ring" testValRing,
       Test.it "near-field" testNearField]
end

structure AlgebraV2StructuresTestMain =
  Main (struct val name = "math/algebra/v2_structures" val tests = AlgebraV2StructuresTest.tests end)
val () = AlgebraV2StructuresTestMain.main ()
