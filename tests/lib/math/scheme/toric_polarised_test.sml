(* libraries: test/unit rational random collections math/algebra math/nt math/poly math/realinf math/linalg sparse/exact math/commalg math/funfield math/polytope *)
(* Comprehensive unit, mathematical self-verifier, and Polymake 4.11 oracle
   tests for `SchemeBudget`, `PolarisedVar` (H128), and `ToricVar` (H129). *)

structure ToricPolarisedTest =
struct
  structure R = Rational
  structure P = IntPoly
  structure C = Cone
  structure Poly = Polytope
  structure SB = SchemeBudget
  structure PV = PolarisedVar
  structure TV = ToricVar

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun q (n : int) : R.t = R.fromInt n
  fun qf (a : int, b : int) : R.t = R.make (z a, z b)
  fun iv (xs : int list) : IntInf.int vector = Vector.fromList (List.map z xs)
  fun sv (xs : string list) : string vector = Vector.fromList xs

  fun expectMathError (label : string, expected : MathError.kind, f : unit -> 'a) : unit =
    Expect.raises
      (label,
       fn MathError.Error {kind, ...} => kind = expected | _ => false,
       f)

  fun intListShow (xs : int list) : string =
    "[" ^ String.concatWith ", " (List.map Int.toString xs) ^ "]"

  fun zListShow (xs : IntInf.int list) : string =
    "[" ^ String.concatWith ", " (List.map IntInf.toString xs) ^ "]"

  fun polyFromInts (cs : int list) : P.t =
    P.fromCoeffs (Vector.fromList (List.map z cs))

  fun binom2 (n : int) : int = ((n + 2) * (n + 1)) div 2

  (* ---- 1. SchemeBudget tests ---- *)
  fun testSchemeBudget () =
    let
      val d = SB.default
      val s = SB.strict16MiB
      val fm = SB.fromMathBudget MathBudget.strict16MiB
      val ca = SB.toCommAlgBudget s
      val pb = SB.toPolytopeBudget s
      val ff = SB.toFunFieldBudget s
      val gb = SB.toGroebnerBudget s
      val badBdg : SB.t = {
        math = MathBudget.default,
        maxAmbientDim = ~1,
        maxDegree = 10,
        maxBasisSize = 10,
        maxBlowupSteps = 10,
        maxTwistRange = 10,
        maxPoints = 10,
        maxPrecisionBits = 10,
        maxQuadratureNodes = 10,
        maxFanCones = 10
      }
    in
      SB.validate (d, "test");
      SB.validate (s, "test");
      SB.validate (fm, "test");
      Expect.eq Bool.toString ("strict-ambient-le-default", true, fn () => #maxAmbientDim s <= #maxAmbientDim d);
      Expect.eq Bool.toString ("toCommAlg-pos", true, fn () => #maxSPolys ca > 0 andalso #maxBasisSize ca = #maxBasisSize s);
      Expect.eq Bool.toString ("toPolytope-pos", true, fn () => #maxLatticePoints pb = #maxPoints s);
      Expect.eq Bool.toString ("toFunField-pos", true, fn () => #maxPolyDegree ff = #maxDegree s);
      Expect.eq Bool.toString ("toGroebner-pos", true, fn () => #maxBasisSize gb = #maxBasisSize s);
      SB.checkAmbientDim (s, "test", 0);
      SB.checkAmbientDim (s, "test", #maxAmbientDim s);
      SB.checkDegree (s, "test", 0);
      SB.checkBlowupSteps (s, "test", 0);
      SB.checkTwistRange (s, "test", 0);
      SB.checkPoints (s, "test", 0);
      SB.checkPrecisionBits (s, "test", 1);
      SB.checkFanCones (s, "test", 0);
      expectMathError ("validate-neg", MathError.Domain, fn () => SB.validate (badBdg, "test"));
      expectMathError ("ambient-neg", MathError.Domain, fn () => SB.checkAmbientDim (s, "test", ~1));
      expectMathError ("ambient-over", MathError.Budget, fn () => SB.checkAmbientDim (s, "test", #maxAmbientDim s + 1));
      expectMathError ("degree-over", MathError.Budget, fn () => SB.checkDegree (s, "test", #maxDegree s + 1));
      expectMathError ("blowup-over", MathError.Budget, fn () => SB.checkBlowupSteps (s, "test", #maxBlowupSteps s + 1));
      expectMathError ("twist-over", MathError.Budget, fn () => SB.checkTwistRange (s, "test", #maxTwistRange s + 1));
      expectMathError ("points-over", MathError.Budget, fn () => SB.checkPoints (s, "test", #maxPoints s + 1));
      expectMathError ("prec-zero", MathError.Domain, fn () => SB.checkPrecisionBits (s, "test", 0));
      expectMathError ("prec-over", MathError.Budget, fn () => SB.checkPrecisionBits (s, "test", #maxPrecisionBits s + 1));
      expectMathError ("fanCones-over", MathError.Budget, fn () => SB.checkFanCones (s, "test", #maxFanCones s + 1))
    end

  (* ---- 2. PolarisedVar: Baskets, Reid-Tai, and Orbifold Corrections ---- *)
  fun testPolarisedBaskets () =
    let
      val p2_11 = PV.pointSingularity (2, [1, 1])
      val p3_12 = PV.pointSingularity (3, [2, 1])
      val p5_23 = PV.pointSingularity (5, [2, 3])
      val p11_56 = PV.pointSingularity (11, [6, 5])
      val p2_111 = PV.pointSingularity (2, [1, 1, 1])
      val p3_112 = PV.pointSingularity (3, [1, 1, 2])
      val p3_111 = PV.pointSingularity (3, [1, 1, 1])
      val p4_111 = PV.pointSingularity (4, [1, 1, 1])
      val p5_123 = PV.pointSingularity (5, [1, 2, 3])
      val p5_134 = PV.pointSingularity (5, [1, 3, 4])
      val p3_11 = PV.pointSingularity (3, [1, 1])

      val bDup = PV.basketFromPoints [(3, [2, 1]), (2, [1, 1]), (3, [1, 2])]
      val bNonGor = PV.basketFromPoints [(2, [1, 1, 1])]
      val bCurve = PV.basketAddCurve (PV.emptyBasket, {index = 2, weights = [1, 1], degree = q 1, normalNum = 0})
    in
      Expect.eq intListShow ("pt-sorted", [1, 2], fn () => #weights p3_12);
      Expect.eq Int.toString ("basket-merged-len", 2, fn () => List.length (#points bDup));
      Expect.eq Int.toString ("basket-merged-mult", 2, fn () => #multiplicity (List.nth (#points bDup, 1)));
      Expect.eq Int.toString ("basket-empty-idx", 1, fn () => PV.basketIndex PV.emptyBasket);
      Expect.eq Int.toString ("basket-idx-6", 6, fn () => PV.basketIndex bDup);
      Expect.eq Bool.toString ("basket-gor-k3", true, fn () => PV.isGorensteinBasket bDup);
      Expect.eq Bool.toString ("basket-non-gor-fano", false, fn () => PV.isGorensteinBasket bNonGor);
      Expect.eq Bool.toString ("basket-curve-gor", true, fn () => PV.isGorensteinBasket bCurve);
      Expect.eq Int.toString ("basket-curve-idx", 2, fn () => PV.basketIndex bCurve);

      (* Reid-Tai terminality and canonicity *)
      Expect.eq Bool.toString ("1/2(1,1)-canon", true, fn () => PV.isCanonicalPoint p2_11);
      Expect.eq Bool.toString ("1/2(1,1)-not-term", false, fn () => PV.isTerminalPoint p2_11);
      Expect.eq Bool.toString ("1/11(5,6)-canon", true, fn () => PV.isCanonicalPoint p11_56);
      Expect.eq Bool.toString ("1/3(1,1)-not-canon", false, fn () => PV.isCanonicalPoint p3_11);
      Expect.eq Bool.toString ("1/2(1,1,1)-term", true, fn () => PV.isTerminalPoint p2_111);
      Expect.eq Bool.toString ("1/3(1,1,2)-term", true, fn () => PV.isTerminalPoint p3_112);
      Expect.eq Bool.toString ("1/5(1,2,3)-term", true, fn () => PV.isTerminalPoint p5_123);
      Expect.eq Bool.toString ("1/5(1,3,4)-term", true, fn () => PV.isTerminalPoint p5_134);
      Expect.eq Bool.toString ("1/3(1,1,1)-canon", true, fn () => PV.isCanonicalPoint p3_111);
      Expect.eq Bool.toString ("1/3(1,1,1)-not-term", false, fn () => PV.isTerminalPoint p3_111);
      Expect.eq Bool.toString ("1/4(1,1,1)-not-canon", false, fn () => PV.isCanonicalPoint p4_111);

      (* Exact rational orbifold corrections *)
      Expect.eq R.toString ("orb-1/2(1,1)-0", q 0, fn () => PV.orbifoldCorrection (p2_11, 0, 0));
      Expect.eq R.toString ("orb-1/2(1,1)-1", qf (~1, 4), fn () => PV.orbifoldCorrection (p2_11, 0, 1));
      Expect.eq R.toString ("orb-1/3(1,2)-1", qf (~1, 3), fn () => PV.orbifoldCorrection (p3_12, 0, 1));
      Expect.eq R.toString ("orb-1/5(2,3)-1", qf (~3, 5), fn () => PV.orbifoldCorrection (p5_23, 0, 1));
      Expect.eq R.toString ("orb-1/5(2,3)-2", qf (~2, 5), fn () => PV.orbifoldCorrection (p5_23, 0, 2));
      Expect.eq R.toString ("orb-1/2(1,1,1)-1", qf (~1, 8), fn () => PV.orbifoldCorrection (p2_111, ~1, 1));
      Expect.eq R.toString ("orb-1/3(1,1,2)-1", qf (~1, 9), fn () => PV.orbifoldCorrection (p3_112, ~1, 1));
      Expect.eq R.toString ("orb-1/3(1,1,2)-2", qf (~2, 9), fn () => PV.orbifoldCorrection (p3_112, ~1, 2));
      Expect.eq R.toString ("orb-1/5(1,2,3)-1", qf (~1, 5), fn () => PV.orbifoldCorrection (p5_123, ~1, 1));
      Expect.eq R.toString ("orb-1/5(1,2,3)-4", qf (~2, 5), fn () => PV.orbifoldCorrection (p5_123, ~1, 4));

      (* Validation errors *)
      expectMathError ("pt-r1", MathError.Domain, fn () => PV.pointSingularity (1, [1, 1]));
      expectMathError ("pt-empty", MathError.Domain, fn () => PV.pointSingularity (2, []));
      expectMathError ("pt-nonpos", MathError.Domain, fn () => PV.pointSingularity (3, [1, 0]));
      expectMathError ("pt-nonfaithful", MathError.Domain, fn () => PV.pointSingularity (4, [2, 2]))
    end

  (* ---- 3. PolarisedVar: K3, Fano 3-fold, Calabi-Yau 3-fold, and Graded Ring Families ---- *)
  fun testPolarisedVarieties () =
    let
      val bdg = SB.strict16MiB

      (* Smooth quartic K3 X_4 in P^3: g = 3, empty basket *)
      val hsK3_4 = PV.k3HilbertSeries bdg {genus = 3, basket = PV.emptyBasket}
      val numK3_4 = PV.hilbertNumerator (hsK3_4, [1, 1, 1, 1])
      val coeffsK3_4 = PV.hilbertCoeffs bdg (hsK3_4, 6)
      val vK3_4 = PV.create bdg {
        family = PV.K3Surface, dim = 2, canonicalWeight = 0,
        weights = [1, 1, 1, 1], hilbert = hsK3_4, basket = PV.emptyBasket
      }

      (* Smooth sextic K3 X_6 in P(1,1,1,3): g = 2, empty basket *)
      val hsK3_6 = PV.k3HilbertSeries bdg {genus = 2, basket = PV.emptyBasket}
      val numK3_6 = PV.hilbertNumerator (hsK3_6, [1, 1, 1, 3])
      val vK3_6 = PV.create bdg {
        family = PV.K3Surface, dim = 2, canonicalWeight = 0,
        weights = [1, 1, 1, 3], hilbert = hsK3_6, basket = PV.emptyBasket
      }

      (* Reid's famous K3 #95 X_66 in P(5,6,22,33): g = -1, basket 1/2(1,1), 1/3(1,2), 1/5(2,3), 1/11(5,6) *)
      val b66 = PV.basketFromPoints [(2, [1, 1]), (3, [1, 2]), (5, [2, 3]), (11, [5, 6])]
      val hsK3_66 = PV.k3HilbertSeries SB.default {genus = ~1, basket = b66}
      val gensK3_66 = PV.findFirstGenerators SB.default (hsK3_66, 70)
      val numK3_66 = PV.hilbertNumerator (hsK3_66, [5, 6, 22, 33])
      val vK3_66 = PV.create SB.default {
        family = PV.K3Surface, dim = 2, canonicalWeight = 0,
        weights = [5, 6, 22, 33], hilbert = hsK3_66, basket = b66
      }

      (* Smooth cubic Fano 3-fold X_3 in P^4: index 2, -K^3 = 24, H^3 = 3 *)
      val hsFano3 = PV.fanoThreefoldHilbertSeries bdg {
        fanoIndex = 2, initialGenera = [z 1, z 5], basket = PV.emptyBasket
      }
      val vFano3 = PV.create bdg {
        family = PV.FanoThreefold, dim = 3, canonicalWeight = ~2,
        weights = [1, 1, 1, 1, 1], hilbert = hsFano3, basket = PV.emptyBasket
      }

      (* Singular Fano 3-fold X_5 in P(1,1,1,1,2): index 1, basket 1/2(1,1,1), -K^3 = 5/2 *)
      val bFano5 = PV.basketFromPoints [(2, [1, 1, 1])]
      val hsFano5 = PV.fanoThreefoldHilbertSeries bdg {
        fanoIndex = 1, initialGenera = [z 1, z 4], basket = bFano5
      }
      val vFano5 = PV.create bdg {
        family = PV.FanoThreefold, dim = 3, canonicalWeight = ~1,
        weights = [1, 1, 1, 1, 2], hilbert = hsFano5, basket = bFano5
      }

      (* Singular Fano 3-fold X_7 in P(1,1,1,2,3): index 1, basket 1/2(1,1,1) + 1/3(1,1,2) *)
      val bFano7 = PV.basketFromPoints [(2, [1, 1, 1]), (3, [1, 1, 2])]
      val hsFano7 = PV.fanoThreefoldHilbertSeries bdg {
        fanoIndex = 1, initialGenera = [z 1, z 3], basket = bFano7
      }
      val vFano7 = PV.create bdg {
        family = PV.FanoThreefold, dim = 3, canonicalWeight = ~1,
        weights = [1, 1, 1, 2, 3], hilbert = hsFano7, basket = bFano7
      }

      (* Calabi-Yau 3-fold X_6 in P(1,1,1,1,2): D^3 = 3, c2.D = 42 *)
      val hsCY6 = PV.calabiYauThreefoldHilbertSeries bdg {
        h0 = 1, degree = q 3, c2DotD = q 42, basket = PV.emptyBasket
      }
      val vCY6 = PV.create bdg {
        family = PV.CalabiYauThreefold, dim = 3, canonicalWeight = 0,
        weights = [1, 1, 1, 1, 2], hilbert = hsCY6, basket = PV.emptyBasket
      }

      (* Singular Calabi-Yau 3-fold X_9 in P(1,1,1,3,3): D^3 = 1, c2.D = 30, 3 x 1/3(1,1,1) *)
      val bCY9 = PV.basketFromPoints [(3, [1, 1, 1]), (3, [1, 1, 1]), (3, [1, 1, 1])]
      val hsCY9 = PV.calabiYauThreefoldHilbertSeries bdg {
        h0 = 3, degree = q 1, c2DotD = q 30, basket = bCY9
      }
      val vCY9 = PV.create bdg {
        family = PV.CalabiYauThreefold, dim = 3, canonicalWeight = 0,
        weights = [1, 1, 1, 3, 3], hilbert = hsCY9, basket = bCY9
      }

      (* Canonical plane quartic curve X_4 in P^2: dim = 1, k = 1, g = 3 *)
      val hsCurve4 = PV.hilbertSeriesFromData bdg {
        dim = 1, canonicalWeight = 1, initialGenera = [z 1, z 3], basket = PV.emptyBasket
      }
      val vCurve4 = PV.create bdg {
        family = PV.CanonicalCurve, dim = 1, canonicalWeight = 1,
        weights = [1, 1, 1], hilbert = hsCurve4, basket = PV.emptyBasket
      }

      (* Non-Gorenstein series *)
      val nonGorHs : PV.hilbert_series = {numerator = polyFromInts [1, 2], weights = [1, 1]}
    in
      (* X_4 in P^3 *)
      Expect.eq Bool.toString ("k3-4-num", true, fn () => numK3_4 = polyFromInts [1, 0, 0, 0, ~1]);
      Expect.eq zListShow ("k3-4-coeffs", [z 1, z 4, z 10, z 20, z 34, z 52, z 74],
        fn () => Vector.foldr op :: [] coeffsK3_4);
      Expect.eq Bool.toString ("k3-4-gor", true, fn () => PV.isGorensteinSeries hsK3_4);
      Expect.eq intListShow ("k3-4-gens", [1, 1, 1, 1], fn () => PV.findFirstGenerators bdg (hsK3_4, 10));
      Expect.eq R.toString ("k3-4-deg", q 4, fn () => PV.degree vK3_4);
      Expect.eq Int.toString ("k3-4-codim", 1, fn () => PV.codimension vK3_4);
      Expect.eq intListShow ("k3-4-eqs", [4], fn () => PV.expectedEquationDegrees vK3_4);
      Expect.eq Bool.toString ("k3-4-consist", true, fn () => PV.checkHilbertConsistency bdg (vK3_4, 12));

      (* X_6 in P(1,1,1,3) *)
      Expect.eq Bool.toString ("k3-6-num", true, fn () => numK3_6 = polyFromInts [1, 0, 0, 0, 0, 0, ~1]);
      Expect.eq intListShow ("k3-6-gens", [1, 1, 1, 3], fn () => PV.findFirstGenerators bdg (hsK3_6, 12));
      Expect.eq R.toString ("k3-6-deg", q 2, fn () => PV.degree vK3_6);
      Expect.eq intListShow ("k3-6-eqs", [6], fn () => PV.expectedEquationDegrees vK3_6);
      Expect.eq Bool.toString ("k3-6-consist", true, fn () => PV.checkHilbertConsistency bdg (vK3_6, 12));

      (* Reid's famous K3 #95 X_66 in P(5,6,22,33) *)
      Expect.eq intListShow ("k3-66-gens", [5, 6, 22, 33], fn () => gensK3_66);
      Expect.eq Int.toString ("k3-66-num-deg", 66, fn () => P.degree numK3_66);
      Expect.eq Bool.toString ("k3-66-num-exact", true,
        fn () => IntInf.compare (P.coeff (numK3_66, 0), z 1) = EQUAL
                 andalso IntInf.compare (P.coeff (numK3_66, 66), z ~1) = EQUAL
                 andalso P.eval (numK3_66, z 1) = z 0);
      Expect.eq R.toString ("k3-66-deg", qf (1, 330), fn () => PV.degree vK3_66);
      Expect.eq intListShow ("k3-66-eqs", [66], fn () => PV.expectedEquationDegrees vK3_66);
      Expect.eq Bool.toString ("k3-66-gor", true, fn () => PV.isGorensteinSeries hsK3_66);
      Expect.eq Bool.toString ("k3-66-consist", true, fn () => PV.checkHilbertConsistency SB.default (vK3_66, 40));

      (* Smooth cubic Fano 3-fold X_3 in P^4 *)
      Expect.eq intListShow ("fano3-gens", [1, 1, 1, 1, 1], fn () => PV.findFirstGenerators bdg (hsFano3, 10));
      Expect.eq R.toString ("fano3-H3", q 3, fn () => PV.degree vFano3);
      (* (-K_X)^3 = f^3 * H^3 = 8 * 3 = 24 *)
      Expect.eq R.toString ("fano3-negK3", q 24, fn () => R.* (q 8, PV.degree vFano3));
      Expect.eq intListShow ("fano3-eqs", [3], fn () => PV.expectedEquationDegrees vFano3);
      Expect.eq Bool.toString ("fano3-consist", true, fn () => PV.checkHilbertConsistency bdg (vFano3, 12));

      (* Singular Fano 3-folds X_5 in P(1,1,1,1,2) and X_7 in P(1,1,1,2,3) *)
      Expect.eq intListShow ("fano5-gens", [1, 1, 1, 1, 2], fn () => PV.findFirstGenerators bdg (hsFano5, 10));
      Expect.eq R.toString ("fano5-deg", qf (5, 2), fn () => PV.degree vFano5);
      Expect.eq intListShow ("fano5-eqs", [5], fn () => PV.expectedEquationDegrees vFano5);
      Expect.eq Bool.toString ("fano5-consist", true, fn () => PV.checkHilbertConsistency bdg (vFano5, 12));

      Expect.eq intListShow ("fano7-gens", [1, 1, 1, 2, 3], fn () => PV.findFirstGenerators bdg (hsFano7, 12));
      Expect.eq R.toString ("fano7-deg", qf (7, 6), fn () => PV.degree vFano7);
      Expect.eq intListShow ("fano7-eqs", [7], fn () => PV.expectedEquationDegrees vFano7);
      Expect.eq Bool.toString ("fano7-consist", true, fn () => PV.checkHilbertConsistency bdg (vFano7, 14));

      (* Calabi-Yau 3-folds X_6 in P(1,1,1,1,2) and X_9 in P(1,1,1,3,3) *)
      Expect.eq intListShow ("cy6-gens", [1, 1, 1, 1, 2], fn () => PV.findFirstGenerators bdg (hsCY6, 12));
      Expect.eq R.toString ("cy6-deg", q 3, fn () => PV.degree vCY6);
      Expect.eq intListShow ("cy6-eqs", [6], fn () => PV.expectedEquationDegrees vCY6);
      Expect.eq Bool.toString ("cy6-consist", true, fn () => PV.checkHilbertConsistency bdg (vCY6, 12));

      Expect.eq intListShow ("cy9-gens", [1, 1, 1, 3, 3], fn () => PV.findFirstGenerators bdg (hsCY9, 14));
      Expect.eq R.toString ("cy9-deg", q 1, fn () => PV.degree vCY9);
      Expect.eq intListShow ("cy9-eqs", [9], fn () => PV.expectedEquationDegrees vCY9);
      Expect.eq Bool.toString ("cy9-consist", true, fn () => PV.checkHilbertConsistency bdg (vCY9, 14));

      (* Canonical curve X_4 in P^2 *)
      Expect.eq intListShow ("curve4-gens", [1, 1, 1], fn () => PV.findFirstGenerators bdg (hsCurve4, 10));
      Expect.eq R.toString ("curve4-deg", q 4, fn () => PV.degree vCurve4);
      Expect.eq intListShow ("curve4-eqs", [4], fn () => PV.expectedEquationDegrees vCurve4);
      Expect.eq Bool.toString ("curve4-consist", true, fn () => PV.checkHilbertConsistency bdg (vCurve4, 10));

      (* Non-Gorenstein check *)
      Expect.eq Bool.toString ("non-gor-false", false, fn () => PV.isGorensteinSeries nonGorHs);

      (* Built-in family databases: verify ALL 95 Reid K3s + codim 2..4 + all Fano + all CY3 *)
      let
        val k3Codim1 = PV.k3Families SB.default {maxCodimension = 1, maxGenus = 6}
        val k3s = PV.k3Families SB.default {maxCodimension = 4, maxGenus = 6}
        val fanos1 = PV.fanoThreefoldFamilies SB.default {fanoIndex = 1, maxCodimension = 3}
        val fanos2 = PV.fanoThreefoldFamilies SB.default {fanoIndex = 2, maxCodimension = 3}
        val fanos3 = PV.fanoThreefoldFamilies SB.default {fanoIndex = 3, maxCodimension = 2}
        val fanos4 = PV.fanoThreefoldFamilies SB.default {fanoIndex = 4, maxCodimension = 1}
        val cys = PV.calabiYauFamilies SB.default {maxCodimension = 4}
        fun checkFamily (dim : int, k : int, chkDeg : int) (e : PV.graded_ring_family) : unit =
          let
            val v = PV.create SB.default {
              family = #family e, dim = dim, canonicalWeight = k,
              weights = #weights e, hilbert = #hilbert e, basket = #basket e
            }
          in
            Expect.eq Bool.toString ("fam-gor-" ^ #name e, true, fn () => PV.isGorensteinSeries (#hilbert e));
            Expect.eq intListShow ("fam-eqs-" ^ #name e, #equationDegrees e, fn () => PV.expectedEquationDegrees v);
            Expect.eq Bool.toString ("fam-consist-" ^ #name e, true,
              fn () => PV.checkHilbertConsistency SB.default (v, chkDeg))
          end
      in
        Expect.eq Int.toString ("reid-95-k3-count", 95, fn () => List.length k3Codim1);
        Expect.eq Int.toString ("total-k3-fams-count", 100, fn () => List.length k3s);
        Expect.eq Bool.toString ("fano1-fams-nonempty", true, fn () => List.length fanos1 >= 7);
        Expect.eq Bool.toString ("fano2-fams-nonempty", true, fn () => List.length fanos2 >= 5);
        Expect.eq Bool.toString ("cy-fams-nonempty", true, fn () => List.length cys >= 8);
        List.app (checkFamily (2, 0, 16)) k3s;
        List.app (checkFamily (3, ~1, 20)) fanos1;
        List.app (checkFamily (3, ~2, 20)) fanos2;
        List.app (checkFamily (3, ~3, 20)) fanos3;
        List.app (checkFamily (3, ~4, 20)) fanos4;
        List.app (checkFamily (3, 0, 20)) cys
      end;

      (* Curve singularity in CY3 orbifold Hilbert series: X_12 in P(1,1,2,2,6) has curve of A_1
         singularities along P(2,2,6) of orbifold degree 1, D^3 = 1/2, orbifold c2.D = 49/2. *)
      let
        val bCrv = PV.basketAddCurve (PV.emptyBasket,
          {index = 2, weights = [1, 1], degree = q 1, normalNum = 0})
        val hsCrv = PV.calabiYauThreefoldHilbertSeries bdg {
          h0 = 2, degree = qf (1, 2), c2DotD = qf (49, 2), basket = bCrv
        }
        val numCrv = PV.hilbertNumerator (hsCrv, [1, 1, 2, 2, 6])
      in
        Expect.eq Bool.toString ("cy-curve-gor", true, fn () => PV.isGorensteinSeries hsCrv);
        Expect.eq intListShow ("cy-curve-gens", [1, 1, 2, 2, 6],
          fn () => PV.findFirstGenerators bdg (hsCrv, 14));
        Expect.eq Int.toString ("cy-curve-num-deg", 12, fn () => P.degree numCrv);
        Expect.eq IntInf.toString ("cy-curve-P1", z 2, fn () => Vector.sub (PV.hilbertCoeffs bdg (hsCrv, 4), 1));
        Expect.eq IntInf.toString ("cy-curve-P2", z 5, fn () => Vector.sub (PV.hilbertCoeffs bdg (hsCrv, 4), 2));
        Expect.eq IntInf.toString ("cy-curve-P3", z 8, fn () => Vector.sub (PV.hilbertCoeffs bdg (hsCrv, 4), 3))
      end;

      (* Invalid inputs *)
      expectMathError ("k3-bad-genus", MathError.Domain,
        fn () => PV.k3HilbertSeries bdg {genus = ~2, basket = PV.emptyBasket});
      expectMathError ("fano-nonterminal", MathError.Domain,
        fn () => PV.fanoThreefoldHilbertSeries bdg {
          fanoIndex = 1, initialGenera = [z 1, z 4],
          basket = PV.basketFromPoints [(3, [1, 1, 1])]
        })
    end

  (* ---- 4. ToricVar: P^2, P^1 x P^1, Hirzebruch F_0..F_3, P(1,1,2) & Polymake 4.11 Oracle ---- *)
  fun testToricCore () =
    let
      val bdg = SB.strict16MiB
      val p2 = TV.projectiveSpace 2
      val p1 = TV.projectiveSpace 1
      val p1xp1 = TV.product (p1, p1)
      val p112 = TV.weightedProjectiveSpace (Vector.fromList [1, 1, 2])
      val f0 = TV.hirzebruchSurface 0
      val f1 = TV.hirzebruchSurface 1
      val f2 = TV.hirzebruchSurface 2
      val f3 = TV.hirzebruchSurface 3

      val p2Pic = TV.picardInfo p2
      val p2Cox = TV.coxRing p2
      val hP2 = TV.rayDivisor (p2, 0)
      val antiKP2 = TV.anticanonicalDivisor p2

      val p1xp1Pic = TV.picardInfo p1xp1

      (* Weighted projective plane P(1,1,2) *)
      val p112Pic = TV.picardInfo p112
      val (resP112, piP112) = TV.resolution bdg p112
      (* Find a non-Cartier ray divisor on P(1,1,2) *)
      val nonCartIdx =
        case List.find (fn i => not (TV.isCartier (TV.rayDivisor (p112, i)))) [0, 1, 2] of
          SOME i => i
        | NONE => ~1
      val dNonCart = TV.rayDivisor (p112, nonCartIdx)
    in
      (* P^2 *)
      Expect.eq Int.toString ("p2-dim", 2, fn () => TV.dimension p2);
      Expect.eq Bool.toString ("p2-smooth", true, fn () => TV.isSmooth p2);
      Expect.eq Bool.toString ("p2-simp", true, fn () => TV.isSimplicial p2);
      Expect.eq Bool.toString ("p2-complete", true, fn () => TV.isComplete p2);
      Expect.eq Bool.toString ("p2-proj", true, fn () => TV.isProjective bdg p2);
      Expect.eq Bool.toString ("p2-fano", true, fn () => TV.isFano bdg p2);
      Expect.eq Bool.toString ("p2-weakfano", true, fn () => TV.isWeakFano bdg p2);
      Expect.eq Bool.toString ("p2-gor", true, fn () => TV.isGorenstein p2);
      Expect.eq Bool.toString ("p2-not-affine", false, fn () => TV.isAffine p2);
      Expect.eq Int.toString ("p2-euler", 3, fn () => TV.eulerCharacteristic p2);
      Expect.eq intListShow ("p2-betti", [1, 1, 1], fn () => TV.bettiNumbers p2);
      Expect.eq Int.toString ("p2-cl-rank", 1, fn () => #classRank p2Pic);
      Expect.eq Int.toString ("p2-pic-rank", 1, fn () => #picardRank p2Pic);
      Expect.eq zListShow ("p2-cl-tors", [], fn () => AbelianGroup.invariants (#classGroup p2Pic));
      Expect.eq Int.toString ("p2-cox-vars", 3, fn () => Vector.length (#vars (#ringSpec p2Cox)));
      Expect.eq Int.toString ("p2-irrel-gens", 3, fn () => List.length (#irrelevantIdealGens p2Cox));
      Expect.eq Int.toString ("p2-mori-dim", 1, fn () => C.dimension (TV.moriCone bdg p2));
      Expect.eq Int.toString ("p2-nef-dim", 1, fn () => C.dimension (TV.nefCone bdg p2));
      Expect.eq Bool.toString ("p2-mori-dual-nef", true, fn () => C.dual (TV.nefCone bdg p2) = TV.moriCone bdg p2);

      (* P^2 Riemann-Roch dim H^0(O(d)) = binom(d+2, 2) and self-intersection d^2 *)
      List.app (fn d =>
        let val dH = TV.scaleDivisor (z d, hP2)
        in
          Expect.eq Int.toString ("p2-h0-" ^ Int.toString d, binom2 d, fn () => TV.riemannRochDim bdg dH);
          Expect.eq R.toString ("p2-d2-" ^ Int.toString d, q (d * d), fn () => TV.selfIntersection bdg dH)
        end)
        [0, 1, 2, 3, 4];
      Expect.eq R.toString ("p2-negK2", q 9, fn () => TV.selfIntersection bdg antiKP2);
      Expect.eq Int.toString ("p2-h0-negK", 10, fn () => TV.riemannRochDim bdg antiKP2);
      Expect.eq Bool.toString ("p2-D0-lin-equiv-D1", true,
        fn () => Option.isSome (TV.isLinearlyEquivalent (TV.rayDivisor (p2, 0), TV.rayDivisor (p2, 1))));

      (* P^1 x P^1 *)
      Expect.eq Int.toString ("p1xp1-dim", 2, fn () => TV.dimension p1xp1);
      Expect.eq Bool.toString ("p1xp1-smooth", true, fn () => TV.isSmooth p1xp1);
      Expect.eq Bool.toString ("p1xp1-fano", true, fn () => TV.isFano bdg p1xp1);
      Expect.eq Int.toString ("p1xp1-cl-rank", 2, fn () => #classRank p1xp1Pic);
      Expect.eq Int.toString ("p1xp1-pic-rank", 2, fn () => #picardRank p1xp1Pic);
      Expect.eq R.toString ("p1xp1-negK2", q 8, fn () => TV.selfIntersection bdg (TV.anticanonicalDivisor p1xp1));
      Expect.eq Int.toString ("p1xp1-h0-negK", 9, fn () => TV.riemannRochDim bdg (TV.anticanonicalDivisor p1xp1));

      (* Hirzebruch surfaces F_0, F_1, F_2, F_3 cross-checked against Polymake 4.11 *)
      List.app (fn (name, surf, expFano, expWeakFano) =>
        let
          val nef = TV.nefCone bdg surf
          val mori = TV.moriCone bdg surf
          val eff = TV.effectiveCone bdg surf
          val pi = TV.picardInfo surf
        in
          Expect.eq Bool.toString (name ^ "-smooth", true, fn () => TV.isSmooth surf);
          Expect.eq Bool.toString (name ^ "-complete", true, fn () => TV.isComplete surf);
          Expect.eq Bool.toString (name ^ "-proj", true, fn () => TV.isProjective bdg surf);
          Expect.eq Bool.toString (name ^ "-gor", true, fn () => TV.isGorenstein surf);
          Expect.eq Bool.toString (name ^ "-fano", expFano, fn () => TV.isFano bdg surf);
          Expect.eq Bool.toString (name ^ "-weakfano", expWeakFano, fn () => TV.isWeakFano bdg surf);
          Expect.eq Int.toString (name ^ "-pic-rank", 2, fn () => #picardRank pi);
          Expect.eq Int.toString (name ^ "-euler", 4, fn () => TV.eulerCharacteristic surf);
          Expect.eq intListShow (name ^ "-betti", [1, 2, 1], fn () => TV.bettiNumbers surf);
          Expect.eq Int.toString (name ^ "-nef-rays", 2, fn () => List.length (C.minimalRays nef));
          Expect.eq Int.toString (name ^ "-mori-rays", 2, fn () => List.length (C.minimalRays mori));
          Expect.eq Bool.toString (name ^ "-nef-sub-eff", true, fn () => C.isSubcone (nef, eff));
          Expect.eq Bool.toString (name ^ "-mori-dual", true, fn () => C.dual nef = mori)
        end)
        [("F0", f0, true, true),
         ("F1", f1, true, true),
         ("F2", f2, false, true),
         ("F3", f3, false, false)];
      Expect.eq R.toString ("F2-negK2", q 8, fn () => TV.selfIntersection bdg (TV.anticanonicalDivisor f2));

      (* Weighted projective plane P(1,1,2) and its crepant resolution -> F_2 *)
      Expect.eq Bool.toString ("p112-simp", true, fn () => TV.isSimplicial p112);
      Expect.eq Bool.toString ("p112-not-smooth", false, fn () => TV.isSmooth p112);
      Expect.eq Bool.toString ("p112-complete", true, fn () => TV.isComplete p112);
      Expect.eq Bool.toString ("p112-proj", true, fn () => TV.isProjective bdg p112);
      Expect.eq Bool.toString ("p112-fano", true, fn () => TV.isFano bdg p112);
      Expect.eq Bool.toString ("p112-gor", true, fn () => TV.isGorenstein p112);
      Expect.eq Int.toString ("p112-cl-rank", 1, fn () => #classRank p112Pic);
      Expect.eq Int.toString ("p112-pic-rank", 1, fn () => #picardRank p112Pic);
      Expect.eq Bool.toString ("p112-found-noncart", true, fn () => nonCartIdx >= 0);
      Expect.eq Bool.toString ("p112-qcart", true, fn () => TV.isQCartier dNonCart);
      Expect.eq (fn SOME r => IntInf.toString r | NONE => "NONE")
        ("p112-cart-idx-2", SOME (z 2), fn () => TV.cartierIndex dNonCart);
      Expect.eq Bool.toString ("p112-2D-cartier", true,
        fn () => TV.isCartier (TV.scaleDivisor (z 2, dNonCart)));
      Expect.eq R.toString ("p112-D2-half", qf (1, 2), fn () => TV.selfIntersection bdg dNonCart);
      Expect.eq R.toString ("p112-negK2", q 8, fn () => TV.selfIntersection bdg (TV.anticanonicalDivisor p112));
      (* Resolution of P(1,1,2) is smooth F_2! *)
      Expect.eq Bool.toString ("res-p112-smooth", true, fn () => TV.isSmooth resP112);
      Expect.eq Int.toString ("res-p112-rays", 4, fn () => List.length (TV.rays resP112));
      Expect.eq Bool.toString ("res-p112-weakfano", true, fn () => TV.isWeakFano bdg resP112);
      Expect.eq Bool.toString ("res-p112-not-fano", false, fn () => TV.isFano bdg resP112);
      Expect.eq Bool.toString ("res-p112-birat", true, fn () => TV.isBirationalMap piP112);
      Expect.eq Bool.toString ("res-p112-proper", true, fn () => TV.isProperMap piP112);
      (* Crepant pullback: pi^*(-K_{P(1,1,2)}) = -K_{F_2} *)
      let
        val pulled = TV.pullbackDivisor (piP112, TV.anticanonicalDivisor p112)
        val antiKRes = TV.anticanonicalDivisor resP112
      in
        Expect.eq Bool.toString ("res-p112-crepant", true,
          fn () => TV.divisorCoeffs pulled = TV.divisorCoeffs antiKRes)
      end
    end

  (* ---- 5. All 16 2D Reflexive Fano Toric Surfaces ---- *)
  fun testReflexiveFano16 () =
    let
      val bdg = SB.strict16MiB
      fun testOne k =
        if k > 16 then ()
        else
          let
            val p = Poly.reflexivePolygon k
            val nV = List.length (Poly.vertices p)
            val x = TV.fromFanoPolytope (p, Vector.tabulate (nV, fn i => "x" ^ Int.toString i))
            val antiK = TV.anticanonicalDivisor x
            val secP = TV.sectionPolytope bdg antiK
            val dualP = Poly.polar p
            val (resX, pi) = TV.resolution bdg x
            val pulled = TV.pullbackDivisor (pi, antiK)
            val lbl = "refl-" ^ Int.toString k
          in
            Expect.eq Bool.toString (lbl ^ "-complete", true, fn () => TV.isComplete x);
            Expect.eq Bool.toString (lbl ^ "-proj", true, fn () => TV.isProjective bdg x);
            Expect.eq Bool.toString (lbl ^ "-fano", true, fn () => TV.isFano bdg x);
            Expect.eq Bool.toString (lbl ^ "-gor", true, fn () => TV.isGorenstein x);
            Expect.eq Bool.toString (lbl ^ "-secP-eq-dual", true, fn () => secP = dualP);
            Expect.eq Int.toString (lbl ^ "-h0-eq-dual-pts", List.length (Poly.points dualP),
              fn () => TV.riemannRochDim bdg antiK);
            Expect.eq R.toString (lbl ^ "-negK2-eq-dual-vol", Poly.normalizedVolume dualP,
              fn () => TV.selfIntersection bdg antiK);
            Expect.eq Bool.toString (lbl ^ "-res-smooth", true, fn () => TV.isSmooth resX);
            Expect.eq Bool.toString (lbl ^ "-res-crepant", true,
              fn () => TV.divisorCoeffs pulled = TV.divisorCoeffs (TV.anticanonicalDivisor resX));
            testOne (k + 1)
          end
    in
      testOne 1
    end

  (* ---- 6. Affine, Non-Simplicial, Blowup, Maps, Hook, and Projective Embedding ---- *)
  fun testToricAdvanced () =
    let
      val bdg = SB.strict16MiB

      (* Affine A_1 surface singularity: Cl = Z/2Z, Pic = 0 *)
      val cA1 = C.fromIntRays (2, [iv [1, 0], iv [1, 2]])
      val xA1 = TV.fromCone (cA1, sv ["u", "v"])
      val piA1 = TV.picardInfo xA1
      val (resA1, mapA1) = TV.resolution bdg xA1

      (* 3D non-simplicial quadric cone (square pyramid): Cl = Z, Pic = 0, not Q-factorial *)
      val cPyr = C.fromIntRays (3, [iv [0, 0, 1], iv [1, 0, 1], iv [0, 1, 1], iv [1, 1, 1]])
      val xPyr = TV.fromCone (cPyr, sv ["a", "b", "c", "d"])
      val piPyr = TV.picardInfo xPyr
      val (resPyr, mapPyr) = TV.resolution bdg xPyr

      (* Blowup of P^2 at a torus-fixed point -> F_1, discrepancy K_{Bl} = pi^* K + E *)
      val p2 = TV.projectiveSpace 2
      val (blP2, piBl) = TV.blowupRay bdg (p2, iv [1, 1])
      val pulledK = TV.pullbackDivisor (piBl, TV.canonicalDivisor p2)
      val diffK = TV.subDivisor (TV.canonicalDivisor blP2, pulledK)

      (* Open inclusion A^2 -> P^2 (non-proper, birational) and composition *)
      val a2 = TV.fromCone (C.positiveOrthant 2, sv ["u", "v"])
      val incA2 = TV.toricMap (a2, p2, IntMat.identity 2)
      val idP2 = TV.toricMap (p2, p2, IntMat.identity 2)
      val compMap = TV.composeToricMap (incA2, idP2)

      (* fromPolytope & fromPolytopeHook *)
      val xSimp = TV.fromPolytope (Poly.simplex 2, sv ["a", "b", "c"])
      fun sampleHook (2, 1) = SOME (Vector.fromList [iv [1, 0], iv [0, 1], iv [~1, ~1]])
        | sampleHook _ = NONE
      val hookHit = TV.fromPolytopeHook sampleHook (2, 1)
      val hookMiss = TV.fromPolytopeHook sampleHook (2, 99)

      (* Projective toric embeddings via toProjectiveScheme *)
      val p1xp1 = TV.hirzebruchSurface 0
      val dSegre = TV.addDivisor (TV.rayDivisor (p1xp1, 0), TV.rayDivisor (p1xp1, 1))
      val segreDec = TV.toProjectiveScheme bdg RingCtx.ratFieldCtx dSegre
      val p2Dec = TV.toProjectiveScheme bdg RingCtx.ratFieldCtx (TV.rayDivisor (p2, 0))
      val veroneseDec = TV.toProjectiveScheme bdg RingCtx.ratFieldCtx (TV.scaleDivisor (z 2, TV.rayDivisor (p2, 0)))
    in
      (* Affine A_1 *)
      Expect.eq Bool.toString ("a1-affine", true, fn () => TV.isAffine xA1);
      Expect.eq Bool.toString ("a1-not-smooth", false, fn () => TV.isSmooth xA1);
      Expect.eq Bool.toString ("a1-gor", true, fn () => TV.isGorenstein xA1);
      Expect.eq Int.toString ("a1-cl-free", 0, fn () => #classRank piA1);
      Expect.eq zListShow ("a1-cl-tors", [z 2], fn () => AbelianGroup.invariants (#classGroup piA1));
      Expect.eq Int.toString ("a1-pic-free", 0, fn () => #picardRank piA1);
      Expect.eq zListShow ("a1-pic-tors", [], fn () => AbelianGroup.invariants (#picardGroup piA1));
      Expect.eq Bool.toString ("a1-res-smooth", true, fn () => TV.isSmooth resA1);
      Expect.eq Bool.toString ("a1-res-proper", true, fn () => TV.isProperMap mapA1);
      Expect.eq Bool.toString ("a1-res-birat", true, fn () => TV.isBirationalMap mapA1);
      expectMathError ("a1-unbounded-secPoly", MathError.Domain,
        fn () => TV.sectionPolytope bdg (TV.zeroDivisor xA1));

      (* 3D non-simplicial quadric cone *)
      Expect.eq Bool.toString ("pyr-not-simp", false, fn () => TV.isSimplicial xPyr);
      Expect.eq Bool.toString ("pyr-gor", true, fn () => TV.isGorenstein xPyr);
      Expect.eq Int.toString ("pyr-cl-rank", 1, fn () => #classRank piPyr);
      Expect.eq Int.toString ("pyr-pic-rank", 0, fn () => #picardRank piPyr);
      Expect.eq Bool.toString ("pyr-D0-not-qcart", false, fn () => TV.isQCartier (TV.rayDivisor (xPyr, 0)));
      Expect.eq Bool.toString ("pyr-res-smooth", true, fn () => TV.isSmooth resPyr);
      Expect.eq Bool.toString ("pyr-res-proper", true, fn () => TV.isProperMap mapPyr);

      (* Blowup P^2 -> F_1 discrepancy check *)
      Expect.eq Bool.toString ("bl-p2-smooth", true, fn () => TV.isSmooth blP2);
      Expect.eq Bool.toString ("bl-p2-fano", true, fn () => TV.isFano bdg blP2);
      Expect.eq Bool.toString ("bl-p2-proper", true, fn () => TV.isProperMap piBl);
      Expect.eq Bool.toString ("bl-p2-birat", true, fn () => TV.isBirationalMap piBl);
      (* K_{Bl} - pi^* K_{P^2} = +E (effective with single 1 on exceptional ray) *)
      Expect.eq Bool.toString ("bl-p2-discrepancy-eff", true, fn () => TV.isEffective diffK);
      Expect.eq IntInf.toString ("bl-p2-discrepancy-sum", z 1,
        fn () => Vector.foldl IntInf.+ (z 0) (TV.divisorCoeffs diffK));

      (* Maps & hooks *)
      Expect.eq Bool.toString ("incA2-birat", true, fn () => TV.isBirationalMap incA2);
      Expect.eq Bool.toString ("incA2-not-proper", false, fn () => TV.isProperMap incA2);
      Expect.eq Bool.toString ("comp-birat", true, fn () => TV.isBirationalMap compMap);
      Expect.eq Bool.toString ("fromPoly-simplex-fano", true, fn () => TV.isFano bdg xSimp);
      Expect.eq Bool.toString ("hook-hit-some", true, fn () => Option.isSome hookHit);
      Expect.eq Bool.toString ("hook-hit-fano", true, fn () => TV.isFano bdg (Option.valOf hookHit));
      Expect.eq Bool.toString ("hook-miss-none", true, fn () => not (Option.isSome hookMiss));

      (* Projective embeddings *)
      Expect.eq Bool.toString ("segre-decided", true,
        fn () => case segreDec of MathError.Decided _ => true | _ => false);
      Expect.eq Bool.toString ("p2-emb-decided", true,
        fn () => case p2Dec of MathError.Decided _ => true | _ => false);
      Expect.eq Bool.toString ("veronese-decided", true,
        fn () => case veroneseDec of MathError.Decided _ => true | _ => false)
    end

  (* ---- 7. 3D Toric Varieties (Oda non-projective 3-fold, P(1,1,2,3)) & Budget Bombs ---- *)
  fun testToric3DAndBombs () =
    let
      val bdg = SB.strict16MiB

      (* Oda's famous 7-ray smooth complete NON-projective 3-fold (verified against Polymake 4.11) *)
      val r0 = iv [1, 0, 0]
      val r1 = iv [0, 1, 0]
      val r2 = iv [0, 0, 1]
      val r3 = iv [~1, ~1, ~1]
      val r4 = iv [0, ~1, ~1]
      val r5 = iv [~1, 0, ~1]
      val r6 = iv [~1, ~1, 0]
      val odaCones = [
        C.fromIntRays (3, [r0, r1, r2]),
        C.fromIntRays (3, [r0, r1, r5]),
        C.fromIntRays (3, [r0, r5, r4]),
        C.fromIntRays (3, [r1, r2, r6]),
        C.fromIntRays (3, [r1, r6, r5]),
        C.fromIntRays (3, [r2, r0, r4]),
        C.fromIntRays (3, [r2, r4, r6]),
        C.fromIntRays (3, [r3, r4, r5]),
        C.fromIntRays (3, [r3, r5, r6]),
        C.fromIntRays (3, [r3, r6, r4])
      ]
      val oda = TV.fromFan (C.fan (3, odaCones), sv ["x0", "x1", "x2", "x3", "x4", "x5", "x6"])
      val odaPic = TV.picardInfo oda
      val odaNef = TV.nefCone bdg oda

      (* 3D weighted projective space P(1,1,2,3) and its smooth 3D toric resolution *)
      val p1123 = TV.weightedProjectiveSpace (Vector.fromList [1, 1, 2, 3])
      val (res1123, pi1123) = TV.resolution bdg p1123

      (* Tight budget bomb tests *)
      val tinyBdg : SB.t = {
        math = MathBudget.strict16MiB,
        maxAmbientDim = 4,
        maxDegree = 5,
        maxBasisSize = 3,
        maxBlowupSteps = 1,
        maxTwistRange = 4,
        maxPoints = 4,
        maxPrecisionBits = 32,
        maxQuadratureNodes = 16,
        maxFanCones = 3
      }
      val hsK3_4 = PV.k3HilbertSeries bdg {genus = 3, basket = PV.emptyBasket}
      val p2 = TV.projectiveSpace 2
      val bigSingCone = C.fromIntRays (2, [iv [1, 0], iv [1, 100]])
      val xBigSing = TV.fromCone (bigSingCone, sv ["u", "v"])
    in
      (* Oda non-projective 3-fold (Polymake 4.11: DIM=3 SMOOTH=true COMPLETE=true PROJECTIVE=false NEF_DIM=2) *)
      Expect.eq Int.toString ("oda-dim", 3, fn () => TV.dimension oda);
      Expect.eq Bool.toString ("oda-smooth", true, fn () => TV.isSmooth oda);
      Expect.eq Bool.toString ("oda-simp", true, fn () => TV.isSimplicial oda);
      Expect.eq Bool.toString ("oda-complete", true, fn () => TV.isComplete oda);
      Expect.eq Bool.toString ("oda-non-projective", false, fn () => TV.isProjective bdg oda);
      Expect.eq Bool.toString ("oda-not-fano", false, fn () => TV.isFano bdg oda);
      Expect.eq Bool.toString ("oda-gor", true, fn () => TV.isGorenstein oda);
      Expect.eq Int.toString ("oda-pic-rank", 4, fn () => #picardRank odaPic);
      Expect.eq Int.toString ("oda-nef-dim", 2, fn () => C.dimension odaNef);
      Expect.eq Int.toString ("oda-euler", 10, fn () => TV.eulerCharacteristic oda);
      Expect.eq intListShow ("oda-betti", [1, 4, 4, 1], fn () => TV.bettiNumbers oda);

      (* P(1,1,2,3) 3D toric resolution *)
      Expect.eq Int.toString ("p1123-dim", 3, fn () => TV.dimension p1123);
      Expect.eq Bool.toString ("p1123-simp", true, fn () => TV.isSimplicial p1123);
      Expect.eq Bool.toString ("p1123-not-smooth", false, fn () => TV.isSmooth p1123);
      Expect.eq Bool.toString ("p1123-complete", true, fn () => TV.isComplete p1123);
      Expect.eq Bool.toString ("p1123-proj", true, fn () => TV.isProjective bdg p1123);
      Expect.eq Bool.toString ("p1123-fano", true, fn () => TV.isFano bdg p1123);
      Expect.eq Bool.toString ("res1123-smooth", true, fn () => TV.isSmooth res1123);
      Expect.eq Bool.toString ("res1123-complete", true, fn () => TV.isComplete res1123);
      Expect.eq Bool.toString ("res1123-birat", true, fn () => TV.isBirationalMap pi1123);
      Expect.eq Bool.toString ("res1123-proper", true, fn () => TV.isProperMap pi1123);

      (* Budget bomb bounds *)
      expectMathError ("bomb-hilb-deg", MathError.Budget,
        fn () => PV.hilbertCoeffs tinyBdg (hsK3_4, 10));
      expectMathError ("bomb-find-gens", MathError.Budget,
        fn () => PV.findFirstGenerators tinyBdg (hsK3_4, 4));
      expectMathError ("bomb-rr-points", MathError.Budget,
        fn () => TV.riemannRochBasis tinyBdg (TV.scaleDivisor (z 3, TV.rayDivisor (p2, 0))));
      expectMathError ("bomb-res-blowups", MathError.Budget,
        fn () => TV.resolution tinyBdg xBigSing)
    end

  val () = (
    testSchemeBudget ();
    testPolarisedBaskets ();
    testPolarisedVarieties ();
    testToricCore ();
    testReflexiveFano16 ();
    testToricAdvanced ();
    testToric3DAndBombs ();
    print "PASS: ToricPolarisedTest (SchemeBudget, PolarisedVar H128 [all 95 Reid K3 + Fano + CY3], ToricVar H129 [P^2, F_0..F_3, P(1,1,2), 16 reflexive, Oda 3-fold, P(1,1,2,3)])\n"
  )
end
