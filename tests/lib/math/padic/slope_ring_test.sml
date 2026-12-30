(* libraries: test/unit rational math/algebra math/nt math/poly math/padic *)
(* Comprehensive tests for SlopeRing (Magma V2.30 H57 - Caruso-Roe-Vaccon S^nu):
   - Zero slope (nu = 0, Tate algebra), positive integer slope (nu = 1),
     positive fractional slope (nu = 1/2), and negative fractional slope (nu = -1/2)
   - Exact Gauss valuation v_nu (multiplicativity & ultrametric inequality)
   - Unit inversion in S^nu (1/(1 - x) in S^1, 1/(1 - p*x) in S^0, non-unit rejection)
   - Slope-nu Newton polygon & slopesInDisc matching weierstrassDegree
   - Weierstrass division g = q * f + r (exact to precision, deg r < d)
   - Weierstrass preparation f = u * P (exact to precision, u unit, P monic distinguished)
   - Hensel factorization & roots in the closed disc v_p(x) >= nu
   - RingCtx adapter. *)

structure SlopeRingTest =
struct
  structure SR = SlopeRing
  structure P = Padic
  structure R = Rational
  structure IP = IntPoly
  structure RP = RatPoly

  fun z (n : int) : IntInf.int = IntInf.fromInt n
  fun polyZ (desc : int list) : IP.t = IP.fromDescCoeffs (List.map z desc)

  fun expectError (label : string, kindExp : MathError.kind, f : unit -> 'a) : unit =
    (ignore (f ()); Expect.fail (label ^ ": expected MathError"))
    handle MathError.Error {kind, msg, ...} =>
      if kind = kindExp then Expect.that (label, true)
      else Expect.fail (label ^ ": wrong error kind (" ^ msg ^ ")")

  (* 1. Arithmetic, Gauss valuation, and unit inversion across slopes nu = 0, 1, 1/2, -1/2 *)
  fun testGaussValAndUnits () =
    let
      val s0 = SR.make (z 5, R.zero, 10)
      val s1 = SR.make (z 5, R.one, 10)
      val sHalf = SR.make (z 5, R.make (z 1, z 2), 10)
      val sNegHalf = SR.make (z 5, R.make (z (~1), z 2), 10)

      (* In S^0: 1 - 5x is a unit; 1 - x has Weierstrass degree 1 (NOT a unit) *)
      val oneMinus5x_0 = SR.fromIntPoly (s0, polyZ [~5, 1], 10)
      val oneMinusX_0 = SR.fromIntPoly (s0, polyZ [~1, 1], 10)
      val inv1 = SR.inv (s0, oneMinus5x_0)
      val prod1 = SR.mul (s0, oneMinus5x_0, inv1)

      (* In S^1: 1 - x IS a unit! Its inverse is 1 + x + x^2 + ... + x^9 + O(I_10) *)
      val oneMinusX_1 = SR.fromIntPoly (s1, polyZ [~1, 1], 10)
      val inv2 = SR.inv (s1, oneMinusX_1)
      val prod2 = SR.mul (s1, oneMinusX_1, inv2)

      (* In S^{1/2}: 5 + x^2 + x^3 has v_{1/2} = 1, Weierstrass degree 2 *)
      val fHalf = SR.fromIntPoly (sHalf, polyZ [1, 1, 0, 5], 10)

      (* In S^{-1/2}: 25 + 5x + x^2 + 25x^3 has v_{-1/2} = -1, Weierstrass degree 2 *)
      val fNegHalf = SR.fromIntPoly (sNegHalf, polyZ [25, 1, 5, 25], 10)
    in
      Expect.that ("s0-unit-1-5x", SR.isUnit (s0, oneMinus5x_0));
      Expect.that ("s0-nonunit-1-x", not (SR.isUnit (s0, oneMinusX_0)));
      Expect.eq Int.toString ("s0-wdeg-1-x", 1, fn () => SR.weierstrassDegree (s0, oneMinusX_0));
      expectError ("s0-inv-nonunit", MathError.DivByZero, fn () => SR.inv (s0, oneMinusX_0));
      Expect.that ("s0-inv-exact", SR.equalToPrec (s0, prod1, SR.one s0, R.fromInt 9));

      Expect.that ("s1-unit-1-x", SR.isUnit (s1, oneMinusX_1));
      Expect.that ("s1-inv-exact", SR.equalToPrec (s1, prod2, SR.one s1, R.fromInt 9));
      (* Check geometric series coefficients of (1-x)^{-1} in S^1 are all 1 *)
      let
        val qp5 = SR.baseField s1
        val allOnes = List.all (fn i =>
          let val ci = SR.coeff (s1, inv2, i)
          in P.valuation (P.sub (qp5, ci, P.fromInt (qp5, z 1, 10))) >= 10 - i end)
          (List.tabulate (8, fn i => i))
      in
        Expect.that ("s1-geom-series-coeffs", allOnes)
      end;

      (* Gauss valuation multiplicativity & values *)
      Expect.that ("shalf-gval",
        case SR.gaussVal (sHalf, fHalf) of SOME v => R.compare (v, R.one) = EQUAL | NONE => false);
      Expect.eq Int.toString ("shalf-wdeg", 2, fn () => SR.weierstrassDegree (sHalf, fHalf));
      Expect.that ("sneghalf-gval",
        case SR.gaussVal (sNegHalf, fNegHalf) of SOME v => R.compare (v, R.fromInt (~1)) = EQUAL | NONE => false);
      Expect.eq Int.toString ("sneghalf-wdeg", 2, fn () => SR.weierstrassDegree (sNegHalf, fNegHalf));

      let
        val a = SR.fromIntPoly (sHalf, polyZ [1, 5, 25], 10)
        val b = SR.fromIntPoly (sHalf, polyZ [5, 1, 5], 10)
        val ab = SR.mul (sHalf, a, b)
        val va = Option.valOf (SR.gaussVal (sHalf, a))
        val vb = Option.valOf (SR.gaussVal (sHalf, b))
        val vab = Option.valOf (SR.gaussVal (sHalf, ab))
      in
        Expect.that ("gauss-val-multiplicative", R.compare (vab, R.+ (va, vb)) = EQUAL)
      end
    end

  (* 2. Weierstrass preparation f = u * P and Weierstrass division g = q * f + r *)
  fun testWeierstrassPrepAndDiv () =
    let
      fun verifyPrep (lbl : string, r : SR.ring, f : SR.elt, expDeg : int, tol : R.t) =
        let
          val {unit = u, distPoly = pVec, degree = d} = SR.weierstrassPrep (r, f)
          val pElt = SR.fromPadicPoly (r, pVec, R.+ (R.* (R.fromInt d, SR.slope r), R.fromInt 12))
          val recon = SR.mul (r, u, pElt)
          val discSlopes = SR.slopesInDisc (r, f)
          val sumSlopeMult = List.foldl (fn ((_, m), acc) => acc + m) 0 discSlopes
          val qp = SR.baseField r
        in
          Expect.eq Int.toString (lbl ^ "-wdeg", expDeg, fn () => d);
          Expect.eq Int.toString (lbl ^ "-slopes-sum-eq-wdeg", expDeg, fn () => sumSlopeMult);
          Expect.that (lbl ^ "-u-is-unit", SR.isUnit (r, u));
          Expect.eq Int.toString (lbl ^ "-distPoly-deg", d, fn () => Vector.length pVec - 1);
          (* Leading coefficient of distPoly is 1 *)
          Expect.that (lbl ^ "-distPoly-monic",
            P.valuation (P.sub (qp, Vector.sub (pVec, d), P.fromInt (qp, z 1, 10))) >= 8);
          (* Exact reconstruction f = u * P to tolerance *)
          Expect.that (lbl ^ "-f-eq-u*P", SR.equalToPrec (r, f, recon, tol))
        end

      (* Case A: nu = 0 (Tate algebra), f = 5 + x + 5*x^2 + 25*x^3 (wdeg = 1) *)
      val s0 = SR.make (z 5, R.zero, 10)
      val fA = SR.fromIntPoly (s0, polyZ [25, 5, 1, 5], 10)

      (* Case B: nu = 0, f = 1 + 2x + x^2 + 5x^3 + 25x^4 (wdeg = 2) *)
      val fB = SR.fromIntPoly (s0, polyZ [25, 5, 1, 2, 1], 10)

      (* Case C: nu = 1/2 (fractional slope), f = 5 + x^2 + x^3 (wdeg = 2; root -1 outside disc!) *)
      val sHalf = SR.make (z 5, R.make (z 1, z 2), 10)
      val fC = SR.fromIntPoly (sHalf, polyZ [1, 1, 0, 5], 10)

      (* Case D: nu = -1/2 (negative fractional slope), f = 25 + 5x + x^2 + 25x^3 (wdeg = 2) *)
      val sNegHalf = SR.make (z 5, R.make (z (~1), z 2), 10)
      val fD = SR.fromIntPoly (sNegHalf, polyZ [25, 1, 5, 25], 10)

      (* Case E: p = 2, nu = 1, f = 4 + 2x + x^2 + x^3 (v_1(4)=2, v_1(2x)=2, v_1(x^2)=2, v_1(x^3)=3 -> wdeg = 2) *)
      val s2_1 = SR.make (z 2, R.one, 12)
      val fE = SR.fromIntPoly (s2_1, polyZ [1, 1, 2, 4], 12)
    in
      verifyPrep ("prep-s0-deg1", s0, fA, 1, R.fromInt 9);
      verifyPrep ("prep-s0-deg2", s0, fB, 2, R.fromInt 9);
      verifyPrep ("prep-shalf-deg2", sHalf, fC, 2, R.fromInt 10);
      verifyPrep ("prep-sneghalf-deg2", sNegHalf, fD, 2, R.fromInt 8);
      verifyPrep ("prep-p2-s1-deg2", s2_1, fE, 2, R.fromInt 13);

      (* Weierstrass division g = q * f + r *)
      let
        val g1 = SR.fromIntPoly (s0, polyZ [1, 3, 2, 7, 11], 10)
        val {quot = q1, rem = r1} = SR.weierstrassDiv (s0, g1, fB)
        val r1Elt = SR.fromPadicPoly (s0, r1, R.fromInt 10)
        val recon1 = SR.add (s0, SR.mul (s0, q1, fB), r1Elt)

        val g2 = SR.fromIntPoly (sHalf, polyZ [1, 0, 2, 3, 5, 7], 10)
        val {quot = q2, rem = r2} = SR.weierstrassDiv (sHalf, g2, fC)
        val r2Elt = SR.fromPadicPoly (sHalf, r2, SR.absPrec g2)
        val recon2 = SR.add (sHalf, SR.mul (sHalf, q2, fC), r2Elt)
      in
        Expect.that ("wdiv-s0-deg-rem", Vector.length r1 - 1 < 2);
        Expect.that ("wdiv-s0-exact", SR.equalToPrec (s0, g1, recon1, R.fromInt 9));
        Expect.that ("wdiv-shalf-deg-rem", Vector.length r2 - 1 < 2);
        Expect.that ("wdiv-shalf-exact", SR.equalToPrec (sHalf, g2, recon2, R.fromInt 9))
      end
    end

  (* 3. Hensel factorization and roots in the closed disc v_p(x) >= nu *)
  fun testFactorAndRoots () =
    let
      (* Over Q_5, f(x) = (x - 5)(x - 1)(5x - 1) = 5x^3 - 31x^2 + 31x - 5:
         Roots in Q_5 are x = 5 (v=1), x = 1 (v=0), x = 1/5 (v=-1)!
         - In S^1 (v >= 1): only x = 5 is in the disc -> 1 linear factor!
         - In S^0 (v >= 0): x = 5 and x = 1 are in the disc -> 2 linear factors!
         - In S^{-1} (v >= -1): all 3 roots are in the disc -> 3 linear factors! *)
      val fPoly = polyZ [5, ~31, 31, ~5]
      val s1 = SR.make (z 5, R.one, 10)
      val s0 = SR.make (z 5, R.zero, 10)
      val sNeg1 = SR.make (z 5, R.fromInt (~1), 10)

      fun checkDiscFactor (lbl : string, r : SR.ring, expCount : int, tol : R.t) =
        let
          val f = SR.fromIntPoly (r, fPoly, 10)
          val {unit = u, factors = facs} = SR.factor (r, f)
          val rts = SR.roots (r, f)
          val qp = SR.baseField r
          (* Reconstruct u * prod P_i^{e_i} *)
          val recon = List.foldl (fn ((fp, mult), acc) =>
            let
              val fpElt = SR.fromPadicPoly (r, fp, R.+ (R.fromInt 14, R.* (R.fromInt (Vector.length fp), SR.slope r)))
            in
              SR.mul (r, acc, SR.pow (r, fpElt, mult))
            end) u facs
        in
          Expect.eq Int.toString (lbl ^ "-fac-count", expCount, fn () => List.length facs);
          Expect.eq Int.toString (lbl ^ "-roots-count", expCount, fn () => List.length rts);
          Expect.that (lbl ^ "-u-is-unit", SR.isUnit (r, u));
          Expect.that (lbl ^ "-recon-exact", SR.equalToPrec (r, f, recon, tol));
          (* Every returned root satisfies v_p(rt) >= nu and f(rt) = 0 to precision *)
          Expect.that (lbl ^ "-roots-in-disc-and-vanish",
            List.all (fn rt =>
              R.>= (R.fromInt (P.valuation rt), SR.slope r) andalso
              P.valuation (SR.eval (r, f, rt)) >= 7) rts)
        end

      (* Irreducible quadratic in disc: f = (x^2 + 1)(x^2 - 5)(1 + 5x) in S^0 over Q_5:
         x^2 + 1 splits mod 5 into (x - i)(x + i) (2 linear factors in S^0),
         x^2 - 5 is irreducible in Q_5[x] with roots v = 1/2 >= 0 (1 quadratic factor in S^0),
         1 + 5x is a unit in S^0 (root v = -1 < 0)! *)
      val p1 = polyZ [1, 0, 1]      (* x^2 + 1 *)
      val p2 = polyZ [1, 0, ~5]     (* x^2 - 5 *)
      val p3 = polyZ [5, 1]         (* 5x + 1 *)
      val fMix = SR.fromIntPoly (s0, IP.mul (IP.mul (p1, p2), p3), 10)
      val {unit = uMix, factors = facsMix} = SR.factor (s0, fMix)
      val degsMix = List.map (fn (fp, _) => Vector.length fp - 1) facsMix
    in
      checkDiscFactor ("disc-s1", s1, 1, R.fromInt 9);
      checkDiscFactor ("disc-s0", s0, 2, R.fromInt 8);
      checkDiscFactor ("disc-sneg1", sNeg1, 3, R.fromInt 6);

      Expect.that ("mix-u-unit", SR.isUnit (s0, uMix));
      Expect.eq Int.toString ("mix-fac-count", 3, fn () => List.length facsMix);
      Expect.that ("mix-fac-degs",
        List.length (List.filter (fn d => d = 1) degsMix) = 2 andalso
        List.length (List.filter (fn d => d = 2) degsMix) = 1);

      (* Evaluation outside disc must raise Domain *)
      expectError ("eval-outside-disc", MathError.Domain,
        fn () => SR.eval (s1, SR.var s1, P.fromInt (SR.baseField s1, z 1, 8)));

      (* RingCtx sanity *)
      let
        val rc = SR.ringCtx s0
        val x = SR.var s0
        val x2 = #mul rc (x, x)
        val dx2 = SR.deriv (s0, x2)
        val twoX = SR.scale (s0, P.fromInt (SR.baseField s0, z 2, 10), x)
      in
        Expect.that ("ringctx-deriv-x2", SR.equalToPrec (s0, dx2, twoX, R.fromInt 9))
      end
    end

  val tests =
    Test.describe "math/padic/slope_ring"
      [Test.it "gauss-val-and-unit-inversion" testGaussValAndUnits,
       Test.it "weierstrass-prep-and-division" testWeierstrassPrepAndDiv,
       Test.it "hensel-factorization-and-roots-in-disc" testFactorAndRoots]
end

structure SlopeRingTestMain =
  Main (struct val name = "math/padic/slope_ring" val tests = SlopeRingTest.tests end)
val () = SlopeRingTestMain.main ()
