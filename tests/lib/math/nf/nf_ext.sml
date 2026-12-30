(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg math/realinf math/nf *)
(* Pillar 5 acceptance tests for NfExt (Magma V2.30 H36-H37, H39, H41, H43). *)

structure NfExtTest =
struct
  structure R = Rational
  structure RB = RealBall
  structure CB = ComplexBall
  structure NE = NfExt

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun descPoly (cs : int list) : IntPoly.t = IntPoly.fromDescCoeffs (List.map z cs)

  fun intInfListStr (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": wrong error kind (" ^ MathError.kindToString kind ^ ": " ^ msg ^ ")", false)

  fun testEmbeddingsCompositaTowers () =
    let
      val kSq2 = Nf.init {poly = descPoly [1, 0, ~2], prec = 128, partialMaxOrder = false}
      val kSq3 = Nf.init {poly = descPoly [1, 0, ~3], prec = 128, partialMaxOrder = false}
      val kZ8 = Nf.init {poly = SpecialPoly.cyclo 8, prec = 128, partialMaxOrder = false}

      (* Q(sqrt(2)) embeds into Q(zeta_8) in 2 ways; Q(sqrt(3)) does not *)
      val embs = NE.embeddings (kSq2, kZ8)
      val () = Expect.eq Int.toString ("embs-sq2-z8-count", 2, fn () => List.length embs)
      val sq2Elt = Nf.algToBasis (kSq2, RatPoly.x)
      val () = List.app (fn h =>
        let
          val img = MathMap.applyHom (h, sq2Elt)
          val sq = Nf.eltMul (kZ8, img, img)
        in
          Expect.that ("emb-sq2-squares-to-2", sq = Nf.algToBasis (kZ8, RatPoly.const (R.fromInt 2)));
          Expect.that ("emb-sq2-preimage", MathMap.preimageHom (h, img) = SOME sq2Elt)
        end) embs
      val () = Expect.that ("isSubfield-sq2-z8", Option.isSome (NE.isSubfield (kSq2, kZ8)))
      val () = Expect.that ("isSubfield-sq3-z8-none", not (Option.isSome (NE.isSubfield (kSq3, kZ8))))

      (* Automorphisms of Q(zeta_8): 4 bijections *)
      val autos = NE.automorphisms kZ8
      val () = Expect.eq Int.toString ("autos-z8-count", 4, fn () => List.length autos)
      val samples = [Nf.zero kZ8, Nf.one kZ8, Nf.algToBasis (kZ8, RatPoly.x)]
      val () = List.app (fn iso =>
        Expect.that ("auto-iso-verify", MathMap.verifyIsoOn (op =, op =) (iso, samples, samples))) autos

      (* Isomorphism between Q[x]/(x^2 - 2) and Q[x]/(x^2 - 8) *)
      val kSq8 = Nf.init {poly = descPoly [1, 0, ~8], prec = 128, partialMaxOrder = false}
      val () =
        case NE.isIsomorphic (kSq2, kSq8) of
          SOME iso =>
            Expect.that ("isom-sq2-sq8",
              MathMap.verifyIsoOn (op =, op =)
                (iso, [Nf.one kSq2, sq2Elt], [Nf.one kSq8, Nf.algToBasis (kSq8, RatPoly.x)]))
        | NONE => Expect.that ("isom-sq2-sq8-missing", false)

      (* Compositum of Q(sqrt(2)) and Q(sqrt(3)) has degree 4 *)
      val comps = NE.compositum (kSq2, kSq3, 128)
      val () = Expect.eq Int.toString ("comp-count", 1, fn () => List.length comps)
      val c0 = List.hd comps
      val () = Expect.eq Int.toString ("comp-deg", 4, fn () => Nf.degree (#field c0))
      val im2 = MathMap.applyHom (#emb1 c0, sq2Elt)
      val im3 = MathMap.applyHom (#emb2 c0, Nf.algToBasis (kSq3, RatPoly.x))
      val () = Expect.that ("comp-emb1-sq",
        Nf.eltMul (#field c0, im2, im2) = Nf.algToBasis (#field c0, RatPoly.const (R.fromInt 2)))
      val () = Expect.that ("comp-emb2-sq",
        Nf.eltMul (#field c0, im3, im3) = Nf.algToBasis (#field c0, RatPoly.const (R.fromInt 3)))

      (* Relative tower Q(sqrt(2))(sqrt(3)) / Q(sqrt(2)) *)
      val relPoly = Vector.fromList [Nf.algToBasis (kSq2, RatPoly.const (R.fromInt ~3)),
                                     Nf.zero kSq2, Nf.one kSq2]
      val tw = NE.relativeTower (kSq2, relPoly)
      val () = Expect.eq Int.toString ("tower-reldeg", 2, fn () => #relDegree tw)
      val () = Expect.eq Int.toString ("tower-absdeg", 4, fn () => #absDegree tw)
      val lifted = MathMap.applyHom (#baseEmbed tw, sq2Elt)
      val () = Expect.that ("tower-preimage", MathMap.preimageHom (#baseEmbed tw, lifted) = SOME sq2Elt)
      val () = Expect.that ("tower-rel-roundtrip", #relToAbs tw (#absToRel tw lifted) = lifted)
    in
      ()
    end

  fun testQuadraticCfUnitsAndNormEquations () =
    let
      (* 1. Periodic continued fractions *)
      val cf5 = NE.quadContinuedFraction (z 5)
      val () = Expect.eq intInfListStr ("cf5-pre", [], fn () => #preperiod cf5)
      val () = Expect.eq intInfListStr ("cf5-per", [z 1], fn () => #period cf5)

      val cf8 = NE.quadContinuedFraction (z 8)
      val () = Expect.eq intInfListStr ("cf8-pre", [z 1], fn () => #preperiod cf8)
      val () = Expect.eq intInfListStr ("cf8-per", [z 2], fn () => #period cf8)

      val cf12 = NE.quadContinuedFraction (z 12)
      val () = Expect.eq intInfListStr ("cf12-pre", [z 1], fn () => #preperiod cf12)
      val () = Expect.eq intInfListStr ("cf12-per", [z 1, z 2], fn () => #period cf12)

      val cf28 = NE.quadContinuedFraction (z 28)
      val () = Expect.eq intInfListStr ("cf28-pre", [z 2], fn () => #preperiod cf28)
      val () = Expect.eq intInfListStr ("cf28-per", [z 1, z 1, z 1, z 4], fn () => #period cf28)

      (* 2. Fundamental units via CF *)
      val u5 = NE.quadFundamentalUnit (z 5, 128)
      val () = Expect.eq IntInf.toString ("u5-a", z 0, fn () => #a u5)
      val () = Expect.eq IntInf.toString ("u5-b", z 1, fn () => #b u5)
      val () = Expect.eq Int.toString ("u5-norm", ~1, fn () => #norm u5)

      val u12 = NE.quadFundamentalUnit (z 12, 128)
      val () = Expect.eq IntInf.toString ("u12-a", z 2, fn () => #a u12)
      val () = Expect.eq IntInf.toString ("u12-b", z 1, fn () => #b u12)
      val () = Expect.eq Int.toString ("u12-norm", 1, fn () => #norm u12)

      val u28 = NE.quadFundamentalUnit (z 28, 128)
      val () = Expect.eq IntInf.toString ("u28-a", z 8, fn () => #a u28)
      val () = Expect.eq IntInf.toString ("u28-b", z 3, fn () => #b u28)
      val () = Expect.eq Int.toString ("u28-norm", 1, fn () => #norm u28)

      (* 3. Quadratic norm equations *)
      val {field = kI, solutions = solsI5} = NE.quadNormEquation (z ~4, z 5, 128)
      val () = Expect.eq Int.toString ("norm-Z[i]-5-count", 2, fn () => List.length solsI5)
      val () = Expect.that ("norm-Z[i]-5-exact",
        List.all (fn x => Nf.eltNorm (kI, x) = R.fromInt 5) solsI5)

      val {solutions = solsI3, ...} = NE.quadNormEquation (z ~4, z 3, 128)
      val () = Expect.eq Int.toString ("norm-Z[i]-3-none", 0, fn () => List.length solsI3)

      val {field = k2, solutions = sols2Neg7} = NE.quadNormEquation (z 8, z ~7, 128)
      val () = Expect.that ("norm-Z[sqrt2]-neg7-nonempty", not (List.null sols2Neg7))
      val () = Expect.that ("norm-Z[sqrt2]-neg7-exact",
        List.all (fn x => Nf.eltNorm (k2, x) = R.fromInt ~7) sols2Neg7)

      val {field = k5, solutions = sols5Six} = NE.quadNormEquation (z ~20, z 6, 128)
      val () = Expect.that ("norm-Z[sqrt-5]-6-nonempty", not (List.null sols5Six))
      val () = Expect.that ("norm-Z[sqrt-5]-6-exact",
        List.all (fn x => Nf.eltNorm (k5, x) = R.fromInt 6) sols5Six)

      val {solutions = sols5Two, ...} = NE.quadNormEquation (z ~20, z 2, 128)
      val () = Expect.eq Int.toString ("norm-Z[sqrt-5]-2-none", 0, fn () => List.length sols5Two)
    in
      ()
    end

  fun testSUnitGroup () =
    let
      (* 1. Q(sqrt(-5)) with S = {P_2}: free rank 1, torsion order 2 *)
      val bnf5 = Bnf.certify (Bnf.init {poly = descPoly [1, 0, 5], prec = 128, tech = NONE})
      val k5 = Bnf.nf bnf5
      val p2 = List.hd (Ideal.primeDec (k5, z 2, NONE))
      val su5 = NE.sUnitGroup (bnf5, [p2])
      val () = Expect.eq Int.toString ("su5-freerank", 1, fn () => AbelianGroup.freeRank (#group su5))
      val () = Expect.eq Int.toString ("su5-tors", 2, fn () => #torsionOrder su5)
      val negTwo = Nf.algToBasis (k5, RatPoly.const (R.fromInt ~2))
      val () =
        case #toCoords su5 negTwo of
          SOME cs => Expect.that ("su5-roundtrip-neg2", #fromCoords su5 cs = negTwo)
        | NONE => Expect.that ("su5-neg2-must-be-sunit", false)
      val three = Nf.algToBasis (k5, RatPoly.const (R.fromInt 3))
      val () = Expect.that ("su5-3-not-sunit", not (Option.isSome (#toCoords su5 three)))

      (* 2. Q(sqrt(2)) with S = {(sqrt(2))}: free rank 2, torsion order 2 *)
      val bnf2 = Bnf.certify (Bnf.init {poly = descPoly [1, 0, ~2], prec = 128, tech = NONE})
      val k2 = Bnf.nf bnf2
      val p2r = List.hd (Ideal.primeDec (k2, z 2, NONE))
      val su2 = NE.sUnitGroup (bnf2, [p2r])
      val () = Expect.eq Int.toString ("su2-freerank", 2, fn () => AbelianGroup.freeRank (#group su2))
      val cTest = Vector.fromList [z 3, z ~2, z 1]
      val gElt = AbelianGroup.fromCoords (#group su2, cTest)
      val xVal = MathMap.applyHom (#hom su2, gElt)
      val () = Expect.that ("su2-hom-preimage", MathMap.preimageHom (#hom su2, xVal) = SOME gElt)
    in
      ()
    end

  fun testAbelianExtAndCharacters () =
    let
      (* 1. Hilbert class field of Q(sqrt(-23)): degree 3, cyclic Galois group C_3 *)
      val bnf23 = Bnf.certify (Bnf.init {poly = descPoly [1, 0, 23], prec = 128, tech = NONE})
      val k23 = Bnf.nf bnf23
      val bnr23 = Bnr.init (bnf23, (Ideal.fromInt (k23, z 1), Vector.fromList []), true)
      val ab23 = NE.abelianExtension (bnr23, NONE)
      val () = Expect.eq IntInf.toString ("ab23-deg", z 3, fn () => #degree ab23)
      val () = Expect.eq IntInf.toString ("ab23-gal-order", z 3, fn () => AbelianGroup.order (#galoisGroup ab23))
      val pr2 = Ideal.fromPrime (k23, List.hd (Ideal.primeDec (k23, z 2, NONE)))
      val pr3 = Ideal.fromPrime (k23, List.hd (Ideal.primeDec (k23, z 3, NONE)))
      val a2 = #artinMap ab23 pr2
      val a3 = #artinMap ab23 pr3
      val a6 = #artinMap ab23 (Ideal.mul (k23, pr2, pr3))
      val () = Expect.that ("ab23-artin-hom", a6 = AbelianGroup.add (#galoisGroup ab23, a2, a3))
      val () = Expect.that ("ab23-artin-princ-zero",
        #artinMap ab23 (Ideal.fromInt (k23, z 5)) = AbelianGroup.zero (#galoisGroup ab23))

      (* 2. Dirichlet characters mod 12: 4 chars, conductors [1, 3, 4, 12], 1 primitive *)
      val dg12 = NE.dirichletGroup (z 12)
      val chars12 = NE.dirichletElements dg12
      val () = Expect.eq Int.toString ("dir12-count", 4, fn () => List.length chars12)
      val prims12 = List.filter (fn c => NE.dirichletIsPrimitive (dg12, c)) chars12
      val () = Expect.eq Int.toString ("dir12-prim-count", 1, fn () => List.length prims12)
      val chiPrim = List.hd prims12
      val () = Expect.eq IntInf.toString ("dir12-prim-cond", z 12, fn () => NE.dirichletConductor (dg12, chiPrim))
      val () = Expect.eq IntInf.toString ("dir12-prim-ord", z 2, fn () => NE.dirichletOrder (dg12, chiPrim))
      (* Orthogonality: sum_{a in {1,5,7,11}} chiPrim(a) = 0 *)
      val sumPrim = List.foldl (fn (a, acc) => CB.add 128 (acc, NE.dirichletEval 128 (dg12, chiPrim, z a)))
        CB.zero [1, 5, 7, 11]
      val () = Expect.that ("dir12-ortho", CB.containsZero sumPrim)
      val () = Expect.that ("dir12-noncoprime-none",
        not (Option.isSome (NE.dirichletEvalRat (dg12, chiPrim, z 6))))

      (* 3. Finite-order Hecke characters on Cl(Q(sqrt(-5))): 2 characters *)
      val bnf5 = Bnf.certify (Bnf.init {poly = descPoly [1, 0, 5], prec = 128, tech = NONE})
      val k5 = Bnf.nf bnf5
      val hg5 = NE.heckeGroup (bnf5, (Ideal.fromInt (k5, z 1), Vector.fromList []))
      val hChars = NE.heckeElements hg5
      val () = Expect.eq Int.toString ("hecke5-count", 2, fn () => List.length hChars)
      val nonTriv = Option.valOf (List.find (fn c => NE.heckeOrder (hg5, c) = z 2) hChars)
      val p2k5 = Ideal.fromPrime (k5, List.hd (Ideal.primeDec (k5, z 2, NONE)))
      val () = Expect.that ("hecke5-p2-val-half",
        NE.heckeEvalRat (hg5, nonTriv, p2k5) = SOME (R.make (z 1, z 2)))
      val evBall = NE.heckeEval 128 (hg5, nonTriv, p2k5)
      val () = Expect.that ("hecke5-p2-ball-neg1",
        RB.overlaps (CB.re evBall, RB.fromInt ~1) andalso RB.containsZero (CB.im evBall))
    in
      ()
    end

  fun testErrors () =
    let
      val () = expectMathError ("cf-neg", MathError.Domain, fn () => NE.quadContinuedFraction (z ~5))
      val () = expectMathError ("cf-sq", MathError.Domain, fn () => NE.quadContinuedFraction (z 9))
      val () = expectMathError ("norm-nonfund", MathError.Domain, fn () => NE.quadNormEquation (z 16, z 1, 64))
      val () = expectMathError ("dir-zero", MathError.Domain, fn () => NE.dirichletGroup (z 0))
    in
      ()
    end

  val tests =
    Test.describe "math/nf/nf_ext"
      [Test.it "embeddings-composita-towers" testEmbeddingsCompositaTowers,
       Test.it "quadratic-cf-units-norm-eq" testQuadraticCfUnitsAndNormEquations,
       Test.it "s-unit-group" testSUnitGroup,
       Test.it "abelian-ext-and-characters" testAbelianExtAndCharacters,
       Test.it "errors" testErrors]
end

structure NfExtTestMain =
  Main (struct val name = "math/nf/nf_ext" val tests = NfExtTest.tests end)
val () = NfExtTestMain.main ()
