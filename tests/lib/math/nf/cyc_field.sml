(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg math/realinf math/nf *)
(* Pillar 5 acceptance tests for CycField (Magma V2.30 H38) cross-checked against GAP 4.12.1 and PARI/GP. *)

structure CycFieldTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure CF = CycField

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int, d : int) : R.t = R.make (z n, z d)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": wrong error kind (" ^ MathError.kindToString kind ^ ": " ^ msg ^ ")", false)

  fun cbOverlaps (a : CB.t, b : CB.t) : bool =
    RB.overlaps (CB.re a, CB.re b) andalso RB.overlaps (CB.im a, CB.im b)

  fun testBasicInvariants () =
    let
      val cases = [(1, 1, 1), (2, 1, 1), (3, 3, 2), (4, 4, 2), (5, 5, 4),
                   (6, 3, 2), (7, 7, 6), (8, 8, 4), (9, 9, 6), (12, 12, 4), (15, 15, 8)]
      val () = List.app (fn (m, expCond, expDeg) =>
        let
          val cf = CF.init m
          val tag = "cf-" ^ Int.toString m
        in
          Expect.eq Int.toString (tag ^ "-order", m, fn () => CF.order cf);
          Expect.eq Int.toString (tag ^ "-cond", expCond, fn () => CF.fieldConductor cf);
          Expect.eq Int.toString (tag ^ "-deg", expDeg, fn () => CF.degree cf);
          Expect.that (tag ^ "-poly", CF.cycloPoly cf = SpecialPoly.cyclo m);
          Expect.that (tag ^ "-zeta-pow-m", CF.equal (CF.zetaPow (cf, m), CF.one cf));
          Expect.that (tag ^ "-zeta-pow-neg",
            CF.equal (CF.mul (cf, CF.zeta cf, CF.zetaPow (cf, ~1)), CF.one cf))
        end) cases
    in
      ()
    end

  fun testArithmeticAndCtx () =
    let
      val cf12 = CF.init 12
      val a = CF.fromSparse (cf12, [(0, q (2, 3)), (1, q (~1, 2)), (5, q (3, 4)), (~3, q (1, 5))])
      val b = CF.fromSparse (cf12, [(0, q (1, 7)), (2, q (5, 3)), (7, q (~2, 1))])
      val c = CF.fromSparse (cf12, [(1, q (1, 1)), (3, q (~1, 3))])
      val spA = CF.toSparse a
      val aRt = CF.fromSparse (cf12, spA)
      val () = Expect.that ("sparse-roundtrip", CF.equal (a, aRt))
      val () = Expect.that ("add-comm", CF.equal (CF.add (cf12, a, b), CF.add (cf12, b, a)))
      val () = Expect.that ("mul-comm", CF.equal (CF.mul (cf12, a, b), CF.mul (cf12, b, a)))
      val () = Expect.that ("distrib",
        CF.equal (CF.mul (cf12, a, CF.add (cf12, b, c)),
                  CF.add (cf12, CF.mul (cf12, a, b), CF.mul (cf12, a, c))))
      val aInv = CF.inv (cf12, a)
      val () = Expect.that ("inv-exact", CF.equal (CF.mul (cf12, a, aInv), CF.one cf12))
      val () = Expect.that ("div-exact", CF.equal (CF.mul (cf12, CF.divF (cf12, b, a), a), b))
      val () = Expect.that ("pow-neg",
        CF.equal (CF.mul (cf12, CF.pow (cf12, a, z 3), CF.pow (cf12, a, z ~3)), CF.one cf12))

      (* RingCtx.field_ctx adapter *)
      val fctx = CF.fieldCtx cf12
      val rctx = #ring fctx
      val () = Expect.that ("ctx-inv", #equal rctx (#mul rctx (a, #inv fctx a), #one rctx))
      val () = Expect.that ("ctx-divF", #equal rctx (#divF fctx (b, a), CF.divF (cf12, b, a)))
    in
      ()
    end

  fun testConductorGapCrossCheck () =
    (* All expected values cross-checked directly against live GAP 4.12.1 *)
    let
      fun checkCond (tag : string, cf : CF.field, x : CF.elt, expCond : int) =
        let
          val c = CF.conductor (cf, x)
          val (cfMin, xMin) = CF.minimizeConductor (cf, x)
          val lifted = CF.embedElem (cfMin, cf, xMin)
        in
          Expect.eq Int.toString (tag ^ "-cond", expCond, fn () => c);
          Expect.eq Int.toString (tag ^ "-min-order", expCond, fn () => CF.order cfMin);
          Expect.that (tag ^ "-lift-roundtrip", CF.equal (lifted, x))
        end

      val cf6 = CF.init 6
      val cf8 = CF.init 8
      val cf12 = CF.init 12
      val cf15 = CF.init 15
      val cf7 = CF.init 7

      val () = checkCond ("E6", cf6, CF.zeta cf6, 3)
      val () = checkCond ("E12^4", cf12, CF.zetaPow (cf12, 4), 3)
      val () = checkCond ("E12^3", cf12, CF.zetaPow (cf12, 3), 4)
      val () = checkCond ("E12+E12^-1", cf12, CF.add (cf12, CF.zeta cf12, CF.zetaPow (cf12, ~1)), 12)
      val () = checkCond ("E8+E8^-1", cf8, CF.add (cf8, CF.zeta cf8, CF.zetaPow (cf8, ~1)), 8)
      val () = checkCond ("E8-E8^-1", cf8, CF.sub (cf8, CF.zeta cf8, CF.zetaPow (cf8, ~1)), 8)
      val () = checkCond ("E15+E15^4", cf15, CF.add (cf15, CF.zeta cf15, CF.zetaPow (cf15, 4)), 15)
      val () = checkCond ("E12+E12^5", cf12, CF.add (cf12, CF.zeta cf12, CF.zetaPow (cf12, 5)), 4)
      val () = checkCond ("rat-in-cf12", cf12, CF.fromRat (cf12, q (3, 5)), 1)
      (* Quadratic Gauss sum in Q(zeta_7): zeta_7 + zeta_7^2 + zeta_7^4 *)
      val gauss7 = CF.fromSparse (cf7, [(1, R.one), (2, R.one), (4, R.one)])
      val () = checkCond ("gauss7", cf7, gauss7, 7)
      val mpGauss7 = CF.minPoly (cf7, gauss7)
      val expMp7 = RatPoly.fromCoeffs (Vector.fromList [R.fromInt 2, R.fromInt 1, R.fromInt 1])
      val () = Expect.that ("gauss7-minpoly", mpGauss7 = expMp7)
    in
      ()
    end

  fun testGaloisConjugationNormTrace () =
    let
      val cf12 = CF.init 12
      val a = CF.fromSparse (cf12, [(0, q (1, 2)), (1, q (1, 1)), (2, q (~1, 3))])
      val b = CF.fromSparse (cf12, [(1, q (2, 1)), (3, q (1, 1))])
      val exps = CF.galoisGroupExps cf12
      val () = Expect.eq Int.toString ("gal-size-12", 4, fn () => List.length exps)

      (* Homomorphism laws and group composition *)
      val () = List.app (fn k =>
        let
          val h = CF.galoisAutHom (cf12, k)
          val sa = MathMap.applyHom (h, a)
          val sb = MathMap.applyHom (h, b)
          val sab = MathMap.applyHom (h, CF.mul (cf12, a, b))
        in
          Expect.that ("gal-mul-" ^ Int.toString k, CF.equal (sab, CF.mul (cf12, sa, sb)));
          Expect.that ("gal-preimage-" ^ Int.toString k,
            MathMap.preimageHom (h, sa) = SOME a)
        end) exps

      (* Complex conjugation and isReal *)
      val realPart = CF.add (cf12, a, CF.complexConjugate (cf12, a))
      val () = Expect.that ("conj-isReal", CF.isReal (cf12, realPart))
      val () = Expect.that ("zeta-not-real", not (CF.isReal (cf12, CF.zeta cf12)))
      val () = Expect.that ("conj-involution",
        CF.equal (CF.complexConjugate (cf12, CF.complexConjugate (cf12, a)), a))

      (* Trace = sum of conjugates, Norm = product of conjugates *)
      val conjs = List.map (fn k => CF.galoisAut (cf12, k) a) exps
      val sumConjs = List.foldl (fn (x, acc) => CF.add (cf12, x, acc)) (CF.zero cf12) conjs
      val prodConjs = List.foldl (fn (x, acc) => CF.mul (cf12, x, acc)) (CF.one cf12) conjs
      val () = Expect.that ("trace-eq-sum-conjs",
        CF.toRationalOpt (cf12, sumConjs) = SOME (CF.trace (cf12, a)))
      val () = Expect.that ("norm-eq-prod-conjs",
        CF.toRationalOpt (cf12, prodConjs) = SOME (CF.norm (cf12, a)))

      (* Minimal polynomial annihilates a *)
      val mp = CF.minPoly (cf12, a)
      val dMp = RatPoly.degree mp
      fun evalAtA i acc =
        if i < 0 then acc
        else evalAtA (i - 1) (CF.add (cf12, CF.mul (cf12, acc, a), CF.fromRat (cf12, RatPoly.coeff (mp, i))))
      val () = Expect.that ("minpoly-annihilates", CF.isZero (evalAtA dMp (CF.zero cf12)))
    in
      ()
    end

  fun testRealSubfieldEmbedComplexNf () =
    let
      (* Real subfield of Q(zeta_7) has degree 3: x^3 + x^2 - 2x - 1 *)
      val cf7 = CF.init 7
      val rs7 = CF.realSubfield (cf7, 128)
      val expPoly7 = IntPoly.fromDescCoeffs [z 1, z 1, z ~2, z ~1]
      val () = Expect.eq Int.toString ("real7-deg", 3, fn () => Nf.degree (#nf rs7))
      val () = Expect.that ("real7-poly", #poly rs7 = expPoly7)
      val genNf = Nf.algToBasis (#nf rs7, RatPoly.x)
      val imgGen = MathMap.applyHom (#embed rs7, genNf)
      val () = Expect.that ("real7-embed-gen", CF.equal (imgGen, #generator rs7))
      val () = Expect.that ("real7-embed-is-real", CF.isReal (cf7, imgGen))
      val () = Expect.that ("real7-preimage-hit", MathMap.preimageHom (#embed rs7, imgGen) = SOME genNf)
      val () = Expect.that ("real7-preimage-miss", MathMap.preimageHom (#embed rs7, CF.zeta cf7) = NONE)

      (* Embeddings Q(zeta_3) -> Q(zeta_12), Q(zeta_6) -> Q(zeta_3), Q(zeta_6) -> Q(zeta_12) *)
      val cf3 = CF.init 3
      val cf6 = CF.init 6
      val cf12 = CF.init 12
      val emb3to12 = CF.embedInHigher (cf3, cf12)
      val z3In12 = MathMap.applyHom (emb3to12, CF.zeta cf3)
      val () = Expect.that ("emb3to12-zeta", CF.equal (z3In12, CF.zetaPow (cf12, 4)))
      val () = Expect.that ("emb3to12-preimage", MathMap.preimageHom (emb3to12, z3In12) = SOME (CF.zeta cf3))
      val emb6to3 = CF.embedInHigher (cf6, cf3)
      val z6In3 = MathMap.applyHom (emb6to3, CF.zeta cf6)
      val () = Expect.that ("emb6to3-order6", CF.equal (CF.pow (cf3, z6In3, z 6), CF.one cf3))
      val () = Expect.that ("emb6to3-cubed-neg1", CF.equal (CF.pow (cf3, z6In3, z 3), CF.fromInt (cf3, z ~1)))

      (* Certified ComplexBall embeddings *)
      val cf4 = CF.init 4
      val iBall = CF.complexEmbedding 128 (cf4, 1, CF.zeta cf4)
      val () = Expect.that ("cb-i", cbOverlaps (iBall, CB.i))
      val sqrt3Elt = CF.add (cf12, CF.zeta cf12, CF.zetaPow (cf12, ~1))
      val sqrt3Ball = CF.complexEmbedding 128 (cf12, 1, sqrt3Elt)
      val () = Expect.that ("cb-sqrt3-sq", cbOverlaps (CB.sqr 128 sqrt3Ball, CB.fromInt 3))
      val allEmb = CF.allComplexEmbeddings 128 (cf12, CF.add (cf12, CF.one cf12, CF.zeta cf12))
      val sumBall = List.foldl (fn ((_, b), acc) => CB.add 128 (acc, b)) CB.zero allEmb
      val prodBall = List.foldl (fn ((_, b), acc) => CB.mul 128 (acc, b)) CB.one allEmb
      val trExact = CF.trace (cf12, CF.add (cf12, CF.one cf12, CF.zeta cf12))
      val nmExact = CF.norm (cf12, CF.add (cf12, CF.one cf12, CF.zeta cf12))
      val () = Expect.that ("cb-trace-match", cbOverlaps (sumBall, CB.fromRational 128 trExact))
      val () = Expect.that ("cb-norm-match", cbOverlaps (prodBall, CB.fromRational 128 nmExact))

      (* Bridge to Nf.t *)
      val {nf = nf12, iso = iso12} = CF.toNf (cf12, 128)
      val samplesC = [CF.zero cf12, CF.one cf12, CF.zeta cf12, sqrt3Elt]
      val samplesN = [Nf.zero nf12, Nf.one nf12, Nf.algToBasis (nf12, RatPoly.x)]
      val () = Expect.that ("toNf-iso",
        MathMap.verifyIsoOn (CF.equal, fn (x, y) => x = y) (iso12, samplesC, samplesN))
    in
      ()
    end

  fun testErrors () =
    let
      val cf12 = CF.init 12
      val cf5 = CF.init 5
      val () = expectMathError ("init-zero", MathError.Domain, fn () => CF.init 0)
      val () = expectMathError ("init-neg", MathError.Domain, fn () => CF.init ~4)
      val () = expectMathError ("inv-zero", MathError.DivByZero, fn () => CF.inv (cf12, CF.zero cf12))
      val () = expectMathError ("gal-not-coprime", MathError.Domain, fn () => CF.galoisAut (cf12, 2))
      val () = expectMathError ("embed-incompat", MathError.Domain, fn () => CF.embedInHigher (cf5, cf12))
      val () = expectMathError ("cb-not-coprime", MathError.Domain,
                 fn () => CF.complexEmbedding 64 (cf12, 4, CF.zeta cf12))
    in
      ()
    end

  val tests =
    Test.describe "math/nf/cyc_field"
      [Test.it "basic-invariants" testBasicInvariants,
       Test.it "arithmetic-and-ctx" testArithmeticAndCtx,
       Test.it "conductor-gap-crosscheck" testConductorGapCrossCheck,
       Test.it "galois-conjugation-norm-trace" testGaloisConjugationNormTrace,
       Test.it "real-subfield-embed-complex-nf" testRealSubfieldEmbedComplexNf,
       Test.it "errors" testErrors]
end

structure CycFieldTestMain =
  Main (struct val name = "math/nf/cyc_field" val tests = CycFieldTest.tests end)
val () = CycFieldTestMain.main ()
