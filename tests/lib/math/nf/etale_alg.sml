(* libraries: test/unit rational random math/algebra math/nt math/poly math/linalg math/realinf math/nf *)
(* Pillar 5 acceptance tests for EtaleAlg (Magma V2.29 Chapter H42, Marseglia's algorithms). *)

structure EtaleAlgTest =
struct
  structure R = Rational
  structure EA = EtaleAlg

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun descPoly (cs : int list) : IntPoly.t = IntPoly.fromDescCoeffs (List.map z cs)

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.that (label ^ ": did not raise", false))
    handle MathError.Error {kind, msg, ...} =>
      if kind = expected then Expect.that (label, true)
      else Expect.that (label ^ ": wrong error kind (" ^ MathError.kindToString kind ^ ": " ^ msg ^ ")", false)

  fun verifyIcmInvariants (tag : string, ord : EA.order, icm : EA.icm_data) : unit =
    let
      val a = EA.orderAlg ord
      val classes = #classes icm
      val nCls = List.length classes
      val clsVec = Vector.fromList classes
      val () = Expect.eq Int.toString (tag ^ "-icm-size-field", nCls, fn () => #size icm)
      (* 1. Every distinct pair in ICM(O) must be non-isomorphic *)
      fun checkPairs (i, j) =
        if i >= nCls then true
        else if j >= nCls then checkPairs (i + 1, i + 2)
        else
          let
            val i1 = #ideal (Vector.sub (clsVec, i))
            val i2 = #ideal (Vector.sub (clsVec, j))
          in
            case EA.isIsomorphicIdeal (ord, i1, i2) of
              NONE => checkPairs (i, j + 1)
            | SOME _ => false
          end
      val () = Expect.that (tag ^ "-icm-pairwise-nonisom", checkPairs (0, 1))
      (* 2. Every weak equivalence class pair must be non-weakly-equivalent *)
      val wkVec = Vector.fromList (#weakClasses icm)
      val nWk = Vector.length wkVec
      fun checkWeak (i, j) =
        if i >= nWk then true
        else if j >= nWk then checkWeak (i + 1, i + 2)
        else
          if EA.isWeaklyEquivalent (a, Vector.sub (wkVec, i), Vector.sub (wkVec, j)) then false
          else checkWeak (i, j + 1)
      val () = Expect.that (tag ^ "-wkicm-pairwise-distinct", checkWeak (0, 1))
      (* 3. Scaling each ideal by a non-trivial unit u in A^* must be detected as isomorphic with exact witness! *)
      val u = EA.fromCoords (a, Vector.tabulate (EA.dimension a, fn i => R.fromInt (i + 2)))
      val uUnit = if EA.isUnit u then u else EA.fromInt (a, z 5)
      val () = List.app (fn entry =>
        let
          val idl = #ideal entry
          val scaled = EA.idealScale (a, uUnit, idl)
        in
          case EA.isIsomorphicIdeal (ord, idl, scaled) of
            SOME alpha =>
              (Expect.that (tag ^ "-witness-unit", EA.isUnit alpha);
               Expect.that (tag ^ "-witness-exact",
                 EA.idealEqual (EA.idealScale (a, alpha, idl), scaled)))
          | NONE => Expect.that (tag ^ "-scaled-should-be-isom", false)
        end) classes
    in
      ()
    end

  fun testAlgebraBasics () =
    (* A = Q[x]/((x^2 + 1)(x - 1)) = Q(i) x Q *)
    let
      val f = IntPoly.mul (descPoly [1, 0, 1], descPoly [1, ~1])
      val a = EA.fromPoly (f, 128)
      val () = Expect.eq Int.toString ("dim", 3, fn () => EA.dimension a)
      val () = Expect.eq Int.toString ("ncomps", 2, fn () => EA.numComponents a)
      val () = Expect.eq IntInf.toString ("disc", z ~4, fn () => EA.discriminant a)
      val idems = EA.idempotents a
      val () = Expect.eq Int.toString ("idems-count", 2, fn () => List.length idems)
      val e1 = List.nth (idems, 0)
      val e2 = List.nth (idems, 1)
      val () = Expect.that ("idem-e1-sq", EA.equal (EA.mul (a, e1, e1), e1))
      val () = Expect.that ("idem-e2-sq", EA.equal (EA.mul (a, e2, e2), e2))
      val () = Expect.that ("idem-orth", EA.isZero (EA.mul (a, e1, e2)))
      val () = Expect.that ("idem-sum", EA.equal (EA.add (a, e1, e2), EA.one a))
      val () = Expect.that ("idem-not-unit", not (EA.isUnit e1))

      val alpha = Option.valOf (EA.primitiveEltOpt a)
      val u = EA.add (a, alpha, EA.fromInt (a, z 2))
      val () = Expect.that ("u-is-unit", EA.isUnit u)
      val uInv = EA.inv (a, u)
      val () = Expect.that ("u-inv-exact", EA.equal (EA.mul (a, u, uInv), EA.one a))
      (* Trace(alpha) = Tr(i) + Tr(1) = 0 + 1 = 1; Norm(u) = N(2+i) * N(3) = 5 * 3 = 15 *)
      val () = Expect.that ("trace-alpha", EA.trace (a, alpha) = R.one)
      val () = Expect.that ("norm-u", EA.norm (a, u) = R.fromInt 15)
      val () = Expect.that ("charpoly-alpha", EA.charPoly (a, alpha) = RatPoly.fromIntPoly f)
      val () = Expect.that ("minpoly-alpha", EA.minPoly (a, alpha) = RatPoly.fromIntPoly f)

      val eqOrd = EA.equationOrder a
      val () = Expect.eq IntInf.toString ("eqord-index", z 2, fn () => EA.orderIndex eqOrd)
      val () = Expect.eq IntInf.toString ("eqord-disc", z ~16, fn () => EA.orderDisc eqOrd)
      val () = Expect.that ("eqord-isOrder", EA.isOrder (a, RatMat.fromIntMat (EA.orderBasisMat eqOrd)))
      val icmEq = EA.idealClassMonoid eqOrd
      val () = Expect.eq Int.toString ("eqord-overorders", 2, fn () => List.length (#overorders icmEq))
      val () = Expect.eq Int.toString ("eqord-icm-size", 2, fn () => #size icmEq)
      val () = verifyIcmInvariants ("x2p1-xm1", eqOrd, icmEq)
    in
      ()
    end

  fun testQuadraticOrderZSqrtNeg3 () =
    (* Single component Q(zeta_3): order Z[sqrt(-3)] has index 2 in Z[zeta_3], |Pic| = 1, |ICM| = 2 *)
    let
      val a = EA.fromPoly (descPoly [1, 0, 3], 128)
      val ord = EA.equationOrder a
      val () = Expect.eq IntInf.toString ("zsqrt-3-index", z 2, fn () => EA.orderIndex ord)
      val () = Expect.that ("zsqrt-3-gorenstein", EA.isGorenstein ord)
      val () = Expect.that ("zsqrt-3-bass", EA.isBass ord)
      val pic = EA.picardGroup ord
      val () = Expect.eq IntInf.toString ("zsqrt-3-pic", z 1, fn () => AbelianGroup.order (#group pic))
      val icm = EA.idealClassMonoid ord
      val () = Expect.eq Int.toString ("zsqrt-3-overorders", 2, fn () => List.length (#overorders icm))
      val () = Expect.eq Int.toString ("zsqrt-3-wkicm", 2, fn () => List.length (#weakClasses icm))
      val () = Expect.eq Int.toString ("zsqrt-3-icm", 2, fn () => #size icm)
      val () = verifyIcmInvariants ("zsqrt-3", ord, icm)
    in
      ()
    end

  fun testX3Minus1AndNonBassOrder () =
    (* A = Q[x]/(x^3 - 1) = Q x Q(zeta_3) *)
    let
      val a = EA.fromPoly (descPoly [1, 0, 0, ~1], 128)
      val () = Expect.eq Int.toString ("x3m1-dim", 3, fn () => EA.dimension a)
      val () = Expect.eq Int.toString ("x3m1-ncomps", 2, fn () => EA.numComponents a)

      (* 1. Equation order Z[x]/(x^3 - 1): index 3 (prime), Gorenstein & Bass, 2 overorders, |Pic|=1, |ICM|=2 *)
      val eqOrd = EA.equationOrder a
      val () = Expect.eq IntInf.toString ("x3m1-eq-index", z 3, fn () => EA.orderIndex eqOrd)
      val () = Expect.eq IntInf.toString ("x3m1-eq-disc", z ~27, fn () => EA.orderDisc eqOrd)
      val () = Expect.that ("x3m1-eq-gorenstein", EA.isGorenstein eqOrd)
      val () = Expect.that ("x3m1-eq-bass", EA.isBass eqOrd)
      val icmEq = EA.idealClassMonoid eqOrd
      val () = Expect.eq Int.toString ("x3m1-eq-overorders", 2, fn () => List.length (#overorders icmEq))
      val () = Expect.eq Int.toString ("x3m1-eq-icm", 2, fn () => #size icmEq)
      val () = verifyIcmInvariants ("x3m1-eq", eqOrd, icmEq)

      (* 2. Non-Bass, Non-Gorenstein order O' = Z + 3 * O_A (index 9):
            1 maximal order (index 1), 2 intermediate overorders (index 3), 1 order O' (index 9) -> 4 overorders;
            5 weak equivalence classes (including non-invertible trace dual of O') and |ICM(O')| = 5! *)
      val maxBas = EA.orderBasis (EA.maximalOrder a)
      val scaledGens = List.tabulate (Vector.length maxBas, fn i =>
        EA.scale (a, R.fromInt 3, Vector.sub (maxBas, i)))
      val nonBass = EA.orderFromGens (a, scaledGens)
      val () = Expect.eq IntInf.toString ("nonbass-index", z 9, fn () => EA.orderIndex nonBass)
      val () = Expect.that ("nonbass-not-gorenstein", not (EA.isGorenstein nonBass))
      val () = Expect.that ("nonbass-not-bass", not (EA.isBass nonBass))
      val overs = EA.overorders nonBass
      val () = Expect.eq Int.toString ("nonbass-overorders-count", 4, fn () => List.length overs)
      val idx3Count = List.length (List.filter (fn s => EA.orderIndex s = z 3) overs)
      val () = Expect.eq Int.toString ("nonbass-index3-overorders", 2, fn () => idx3Count)
      val icmNB = EA.idealClassMonoid nonBass
      val () = Expect.eq Int.toString ("nonbass-wkicm-size", 5, fn () => List.length (#weakClasses icmNB))
      val () = Expect.eq Int.toString ("nonbass-icm-size", 5, fn () => #size icmNB)
      (* Verify traceDual is a non-invertible ideal with multiplicator ring = nonBass! *)
      val td = EA.traceDual nonBass
      val () = Expect.that ("nonbass-tracedual-not-inv", not (EA.isInvertible (nonBass, td)))
      val () = Expect.that ("nonbass-tracedual-mult-eq-O",
        EA.orderEqual (EA.multiplicatorRing (a, td), nonBass))
      val () = Expect.that ("nonbass-tracedual-in-wkicm",
        List.exists (fn w => EA.isWeaklyEquivalent (a, w, td)) (#weakClasses icmNB))
      val () = verifyIcmInvariants ("nonbass-Z+3OA", nonBass, icmNB)
    in
      ()
    end

  fun testNonTrivialPicardAndSplitNonBass () =
    let
      (* 1. A = Q(sqrt(-5)) x Q with maximal order (|Pic| = 2) and non-Bass order O = Z + 2*O_A *)
      val k5 = Nf.init {poly = descPoly [1, 0, 5], prec = 128, partialMaxOrder = false}
      val kQ = Nf.init {poly = descPoly [1, ~1], prec = 128, partialMaxOrder = false}
      val a5 = EA.fromFields [k5, kQ]
      val maxA5 = EA.maximalOrder a5
      val picMax5 = EA.picardGroup maxA5
      val () = Expect.eq IntInf.toString ("k5xQ-max-pic", z 2, fn () => AbelianGroup.order (#group picMax5))
      val icmMax5 = EA.idealClassMonoid maxA5
      val () = Expect.eq Int.toString ("k5xQ-max-icm", 2, fn () => #size icmMax5)
      val () = verifyIcmInvariants ("k5xQ-max", maxA5, icmMax5)

      (* O = Z + 2*(Z[sqrt(-5)] x Z): index 4, non-Gorenstein, AND non-trivial Picard groups across overorders! *)
      val maxBas5 = EA.orderBasis maxA5
      val ord5Sub = EA.orderFromGens (a5,
        List.tabulate (3, fn i => EA.scale (a5, R.fromInt 2, Vector.sub (maxBas5, i))))
      val () = Expect.eq IntInf.toString ("k5xQ-sub-index", z 4, fn () => EA.orderIndex ord5Sub)
      val () = Expect.that ("k5xQ-sub-not-gorenstein", not (EA.isGorenstein ord5Sub))
      val pic5Sub = EA.picardGroup ord5Sub
      (* Conductor is 2*O_A; (O_A/2O_A)^* = (Z[sqrt(-5)]/(2))^* x (Z/2Z)^* = C_2 x 1 = C_2,
         O_A^* = {+-1} x {+-1} maps trivially mod 2, (O/2O_A)^* = 1, so |Pic(O)| = 2 * |Cl(O_A)| = 4! *)
      val () = Expect.eq IntInf.toString ("k5xQ-sub-pic", z 4, fn () => AbelianGroup.order (#group pic5Sub))
      val icm5Sub = EA.idealClassMonoid ord5Sub
      (* Check ICM size = sum_{S} |WK_S(S)| * |Pic(S)| >= 10, and every pair non-isomorphic + witness exact! *)
      val () = Expect.that ("k5xQ-sub-icm-large", #size icm5Sub >= 10)
      val () = Expect.that ("k5xQ-sub-has-noninv-multO",
        List.exists (fn e =>
          EA.orderEqual (#multiplicatorRing e, ord5Sub) andalso not (#isInvertibleInOrder e)) (#classes icm5Sub))
      val () = verifyIcmInvariants ("k5xQ-Z+2OA", ord5Sub, icm5Sub)

      (* 2. Non-Bass split order Z + 2*(Z x Z x Z) in Q x Q x Q:
            5 overorders (1 of index 1, 3 of index 2, 1 of index 4), non-Gorenstein at index 4! *)
      val aQ3 = EA.fromPoly (descPoly [1, ~6, 11, ~6], 128)
      val basQ3 = EA.orderBasis (EA.maximalOrder aQ3)
      val ordQ3 = EA.orderFromGens (aQ3,
        List.tabulate (3, fn i => EA.scale (aQ3, R.fromInt 2, Vector.sub (basQ3, i))))
      val () = Expect.eq IntInf.toString ("q3-index", z 4, fn () => EA.orderIndex ordQ3)
      val () = Expect.that ("q3-not-gorenstein", not (EA.isGorenstein ordQ3))
      val icmQ3 = EA.idealClassMonoid ordQ3
      val () = Expect.eq Int.toString ("q3-overorders", 5, fn () => List.length (#overorders icmQ3))
      val () = Expect.eq Int.toString ("q3-wkicm", 6, fn () => List.length (#weakClasses icmQ3))
      val () = Expect.eq Int.toString ("q3-icm", 6, fn () => #size icmQ3)
      val () = verifyIcmInvariants ("q3-Z+2Z3", ordQ3, icmQ3)
    in
      ()
    end

  fun testErrors () =
    let
      val () = expectMathError ("not-squarefree", MathError.Domain,
                 fn () => EA.fromPoly (descPoly [1, ~2, 1], 128))
      val () = expectMathError ("empty-fields", MathError.Domain,
                 fn () => EA.fromFields [])
      val a = EA.fromPoly (descPoly [1, 0, ~1], 128)
      val e1 = List.hd (EA.idempotents a)
      val () = expectMathError ("inv-zero-divisor", MathError.DivByZero,
                 fn () => EA.inv (a, e1))
    in
      ()
    end

  val tests =
    Test.describe "math/nf/etale_alg"
      [Test.it "algebra-basics" testAlgebraBasics,
       Test.it "quadratic-order-zsqrt-neg3" testQuadraticOrderZSqrtNeg3,
       Test.it "x3m1-and-nonbass-order" testX3Minus1AndNonBassOrder,
       Test.it "nontrivial-picard-and-split-nonbass" testNonTrivialPicardAndSplitNonBass,
       Test.it "errors" testErrors]
end

structure EtaleAlgTestMain =
  Main (struct val name = "math/nf/etale_alg" val tests = EtaleAlgTest.tests end)
val () = EtaleAlgTestMain.main ()
